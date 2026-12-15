#!/usr/bin/env python3
"""Read-only Datadog access for agent sessions.

Keys come from ~/.env.mcp (or $DOTFILES_ENV_MCP) and only reach the child
process or the request headers. Nothing here prints a key value.

  datadog <pup arguments>   run the pinned pup CLI in read-only mode
  datadog mcp-headers       JSON headers for Claude Code's headersHelper
  datadog mcp-stdio         stdio bridge to the remote MCP server (Codex)
  datadog mcp-url           MCP endpoint for the configured site
  datadog keys sync [--check]  copy this machine's DD_* lines to every machine
                            in machines.tsv and check a read-only call there
  datadog doctor [--live]   check the installation on this machine
                            (nix/bin/machines-doctor shows it for every machine)
"""

import json
import os
import re
import stat
import subprocess
import sys
import threading
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
KEY_NAMES = ("DD_API_KEY", "DD_APP_KEY", "DD_SITE", "DD_ACCESS_TOKEN")
DEFAULT_SITE = "datadoghq.com"
IS_WINDOWS = os.name == "nt"

# pup commands that run local programs, change local agent setup or call
# tools that may write. Key scopes are the main guard; this is a second one.
BLOCKED_COMMANDS = {
    "acp", "alias", "extension", "mcp-gateway", "product-analytics",
    "runbooks", "setup", "skills",
}
READ_METHODS = {"GET", "HEAD"}


def fail(message, code=2):
    sys.stderr.write("datadog: %s\n" % message)
    sys.exit(code)


def env_file():
    path = os.environ.get("DOTFILES_ENV_MCP")
    return path or os.path.join(os.path.expanduser("~"), ".env.mcp")


def load_keys():
    """Return DD_* values from the env file (never from the process env)."""
    keys = {}
    try:
        with open(env_file(), encoding="utf-8") as handle:
            for raw in handle:
                line = raw.strip()
                if line.startswith("export "):
                    line = line[7:].lstrip()
                name, sep, value = line.partition("=")
                name = name.strip()
                if not sep or name not in KEY_NAMES:
                    continue
                value = value.strip()
                if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
                    value = value[1:-1]
                if value:
                    keys[name] = value
    except FileNotFoundError:
        pass
    return keys


def site(keys):
    value = keys.get("DD_SITE", DEFAULT_SITE).strip().lower()
    value = re.sub(r"^https?://", "", value).strip("/")
    if value.startswith(("app.", "api.")):
        value = value.split(".", 1)[1]
    if not re.fullmatch(r"[a-z0-9.-]+", value):
        fail("DD_SITE is not a Datadog site name")
    return value


def mcp_url(keys):
    return "https://mcp.%s/v1/mcp" % site(keys)


def auth_headers(keys):
    if keys.get("DD_ACCESS_TOKEN"):
        return {"Authorization": "Bearer " + keys["DD_ACCESS_TOKEN"]}
    if keys.get("DD_API_KEY") and keys.get("DD_APP_KEY"):
        return {"dd-api-key": keys["DD_API_KEY"], "dd-application-key": keys["DD_APP_KEY"]}
    return {}


def data_dir():
    base = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
    return os.path.join(base, "dotfiles", "datadog")


def read_lock():
    lock = {}
    with open(os.path.join(HERE, "pup.lock"), encoding="utf-8") as handle:
        for raw in handle:
            parts = raw.split()
            if len(parts) == 2 and not parts[0].startswith("#"):
                lock[parts[0]] = parts[1]
    return lock


def pup_path():
    version = read_lock()["version"]
    name = "pup.exe" if IS_WINDOWS else "pup"
    return os.path.join(data_dir(), "pup-" + version, name)


# ---------------------------------------------------------------- pup

def check_pup_args(args):
    command = next((a for a in args if not a.startswith("-")), None)
    if command in BLOCKED_COMMANDS:
        fail("'pup %s' is not available through this read-only wrapper" % command)
    if command == "api":
        method = "GET"
        for index, arg in enumerate(args):
            if arg in ("-X", "--method") and index + 1 < len(args):
                method = args[index + 1]
            elif arg.startswith("--method="):
                method = arg.split("=", 1)[1]
            elif arg.startswith("-X") and len(arg) > 2:
                method = arg[2:]
        if method.upper() not in READ_METHODS:
            fail("'pup api' only allows GET here; use a pup subcommand for searches")


def run_pup(args):
    check_pup_args(args)
    binary = pup_path()
    if not os.path.isfile(binary):
        fail("pup is not installed; run ~/.dotfiles/datadog/install")
    keys = load_keys()
    child = dict(os.environ)
    for name in KEY_NAMES:
        child.pop(name, None)
    child.update(keys)
    child["DD_SITE"] = site(keys)
    child["DD_READ_ONLY"] = "1"
    child["PUP_NO_UPDATE_CHECK"] = "1"
    # Keys come from the env file; skip the OS keychain (absent in SSH sessions).
    child.setdefault("DD_TOKEN_STORAGE", "file")
    argv = [binary, "--read-only"] + list(args)
    if IS_WINDOWS:
        sys.exit(subprocess.call(argv, env=child))
    os.execve(binary, argv, child)


# ---------------------------------------------------------------- mcp

def mcp_headers():
    keys = load_keys()
    json.dump(auth_headers(keys), sys.stdout)
    sys.stdout.write("\n")


class Bridge(object):
    """Newline-delimited JSON-RPC on stdio <-> MCP Streamable HTTP."""

    def __init__(self, url, headers):
        self.url = url
        self.headers = headers
        self.session = None
        self.protocol = None
        self.out_lock = threading.Lock()

    def emit(self, message):
        line = json.dumps(message, separators=(",", ":"))
        with self.out_lock:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()

    def error_reply(self, message, text):
        if isinstance(message, dict) and "id" in message and "method" in message:
            self.emit({"jsonrpc": "2.0", "id": message["id"],
                       "error": {"code": -32000, "message": text}})
        else:
            sys.stderr.write("datadog mcp: %s\n" % text)

    def request(self, body, method="POST"):
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "User-Agent": "dotfiles-datadog-mcp-bridge",
        }
        headers.update(self.headers)
        if self.session:
            headers["Mcp-Session-Id"] = self.session
        if self.protocol:
            headers["MCP-Protocol-Version"] = self.protocol
        data = None if body is None else json.dumps(body).encode("utf-8")
        req = urllib.request.Request(self.url, data=data, headers=headers, method=method)
        return urllib.request.urlopen(req, timeout=300)

    def relay(self, response, message):
        session = response.headers.get("Mcp-Session-Id")
        if session:
            self.session = session
        kind = (response.headers.get("Content-Type") or "").split(";")[0].strip().lower()
        if response.status == 202 or kind == "":
            response.read()
            return
        if kind == "application/json":
            payload = json.loads(response.read().decode("utf-8") or "null")
            for item in payload if isinstance(payload, list) else [payload]:
                self.track(message, item)
                self.emit(item)
            return
        if kind == "text/event-stream":
            data = []
            for raw in response:
                line = raw.decode("utf-8").rstrip("\r\n")
                if line == "":
                    if data:
                        item = json.loads("\n".join(data))
                        self.track(message, item)
                        self.emit(item)
                        data = []
                    continue
                if line.startswith("data:"):
                    data.append(line[5:][1:] if line[5:6] == " " else line[5:])
            if data:
                item = json.loads("\n".join(data))
                self.track(message, item)
                self.emit(item)
            return
        response.read()
        self.error_reply(message, "unexpected response type %s" % kind)

    def track(self, message, item):
        if (isinstance(message, dict) and message.get("method") == "initialize"
                and isinstance(item, dict) and item.get("id") == message.get("id")):
            version = (item.get("result") or {}).get("protocolVersion")
            if version:
                self.protocol = version

    def forward(self, message):
        try:
            with self.request(message) as response:
                self.relay(response, message)
        except urllib.error.HTTPError as error:
            error.read()
            self.error_reply(message, "Datadog MCP returned HTTP %d" % error.code)
        except Exception as error:  # network errors, bad JSON
            self.error_reply(message, "Datadog MCP request failed: %s" % type(error).__name__)

    def close(self):
        if not self.session:
            return
        try:
            self.request(None, method="DELETE").close()
        except Exception:
            pass

    def run(self):
        workers = []
        for raw in iter(sys.stdin.readline, ""):
            raw = raw.strip()
            if not raw:
                continue
            try:
                message = json.loads(raw)
            except ValueError:
                sys.stderr.write("datadog mcp: ignored a line that is not JSON\n")
                continue
            # Keep the handshake and notifications in order; run requests in parallel.
            sequential = (not isinstance(message, dict) or "id" not in message
                          or message.get("method") == "initialize" or self.session is None)
            if sequential:
                self.forward(message)
            else:
                worker = threading.Thread(target=self.forward, args=(message,))
                worker.daemon = True
                worker.start()
                workers.append(worker)
                workers = [w for w in workers if w.is_alive()]
        for worker in workers:
            worker.join(timeout=30)
        self.close()


def mcp_stdio():
    for stream in (sys.stdin, sys.stdout):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", newline="\n")
    keys = load_keys()
    headers = auth_headers(keys)
    if not headers:
        sys.stderr.write("datadog mcp: DD_API_KEY and DD_APP_KEY are missing from %s\n" % env_file())
    Bridge(mcp_url(keys), headers).run()


# ---------------------------------------------------------------- doctor

def find_tool(name):
    """Find claude/codex the way an interactive shell would, without a shell."""
    from shutil import which
    found = which(name)
    if found:
        return found
    home = os.path.expanduser("~")
    for folder in (os.path.join(home, ".local", "bin"), "/opt/homebrew/bin", "/usr/local/bin"):
        for suffix in ("", ".exe", ".cmd"):
            candidate = os.path.join(folder, name + suffix)
            if os.path.isfile(candidate):
                return candidate
    nvm = os.path.join(home, ".nvm", "versions", "node")
    if os.path.isdir(nvm):
        for version in sorted(os.listdir(nvm), reverse=True):
            candidate = os.path.join(nvm, version, "bin", name)
            if os.path.isfile(candidate):
                return candidate
    return None


HERE_SCRIPT_NAME = "datadog.py"


def claude_user_server():
    """The user-scope datadog entry in Claude Code's config (no secrets there)."""
    folder = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~")
    try:
        with open(os.path.join(folder, ".claude.json"), encoding="utf-8") as handle:
            config = json.load(handle)
    except (OSError, ValueError):
        return {}
    return (config.get("mcpServers") or {}).get("datadog") or {}


def quiet(argv, timeout=60, stdin=None):
    try:
        proc = subprocess.run(argv, input=stdin, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              timeout=timeout)
        return proc.returncode, proc.stdout.decode("utf-8", "replace")
    except (OSError, subprocess.TimeoutExpired) as error:
        return 127, type(error).__name__


def doctor(argv):
    """--live also calls Datadog; --records prints TAB records for nix/bin/machine-probe."""
    live = "--live" in argv
    records = "--records" in argv
    results = []

    def report(state, name, detail):
        results.append(state)
        if records:
            print("datadog.%s\t%s %s" % (name, state, detail))
        else:
            print("%-5s datadog %-12s %s" % (state, name, detail))

    lock = read_lock()
    binary = pup_path()
    if os.path.isfile(binary):
        code, out = quiet([binary, "--version"])
        version = out.split()[-1] if code == 0 and out.split() else "?"
        same = version == lock["version"]
        report("ok" if same else "FAIL", "pup",
               version if same else "%s (declared %s)" % (version, lock["version"]))
    else:
        report("FAIL", "pup", "missing; run ~/.dotfiles/datadog/install")

    shim = os.path.join(os.path.expanduser("~"), ".local", "bin", "datadog")
    report("ok" if os.path.isfile(shim) else "FAIL", "shim", shim if os.path.isfile(shim) else "missing")

    path = env_file()
    keys = load_keys()
    if os.path.isfile(path):
        mode = stat.S_IMODE(os.stat(path).st_mode)
        private = IS_WINDOWS or mode & 0o077 == 0
        report("ok" if private else "FAIL", "env-file", "permissions %o" % mode)
    else:
        report("FAIL", "env-file", "missing")
    have = [n for n in ("DD_API_KEY", "DD_APP_KEY", "DD_SITE") if n in keys]
    usable = bool(auth_headers(keys))
    report("ok" if usable and "DD_SITE" in keys else "FAIL", "keys",
           "present: %s" % (", ".join(have) or "none"))

    url = mcp_url(keys)
    if find_tool("claude"):
        server = claude_user_server()
        good = (server.get("url") == url and HERE_SCRIPT_NAME in server.get("headersHelper", "")
                and "mcp-headers" in server.get("headersHelper", ""))
        report("ok" if good else "FAIL", "claude-mcp",
               "registered for %s" % site(keys) if good else "not registered or stale; run ~/.dotfiles/datadog/install")
    else:
        report("skip", "claude-mcp", "claude not found")
    codex = find_tool("codex")
    if codex:
        code, out = quiet([codex, "mcp", "get", "datadog"], timeout=60)
        good = code == 0 and "mcp-stdio" in out
        report("ok" if good else "FAIL", "codex-mcp", "registered" if good else "not registered or stale")
    else:
        report("skip", "codex-mcp", "codex not found")

    if live and usable:
        code, _ = quiet([sys.executable, os.path.abspath(__file__), "api", "v1/validate"])
        report("ok" if code == 0 else "FAIL", "live-api", "key validation %s" % ("passed" if code == 0 else "failed"))
        tools = mcp_tool_count()
        report("ok" if tools > 0 else "FAIL", "live-mcp", "%d tools listed" % tools if tools >= 0 else "connection failed")
    elif live:
        report("skip", "live", "no keys")

    sys.exit(0 if records or "FAIL" not in results else 1)


def mcp_tool_count():
    messages = [
        {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
            "protocolVersion": "2025-06-18", "capabilities": {},
            "clientInfo": {"name": "dotfiles-doctor", "version": "1"}}},
        {"jsonrpc": "2.0", "method": "notifications/initialized"},
        {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
    ]
    stdin = "".join(json.dumps(m) + "\n" for m in messages).encode("utf-8")
    code, out = quiet([sys.executable, os.path.abspath(__file__), "mcp-stdio"], timeout=120, stdin=stdin)
    for line in out.splitlines():
        try:
            item = json.loads(line)
        except ValueError:
            continue
        if item.get("id") == 2:
            return len((item.get("result") or {}).get("tools") or [])
    return -1


def main(argv):
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__.strip())
        return
    command, rest = argv[0], argv[1:]
    if command == "mcp-headers":
        mcp_headers()
    elif command == "mcp-stdio":
        mcp_stdio()
    elif command == "mcp-url":
        print(mcp_url(load_keys()))
    elif command == "doctor":
        doctor(rest)
    elif command == "keys" and rest[:1] == ["sync"]:
        sys.path.insert(0, HERE)
        import keysync
        sys.exit(keysync.main(rest[1:], load_keys))
    else:
        run_pup(argv)


if __name__ == "__main__":
    main(sys.argv[1:])
