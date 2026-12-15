"""`datadog keys sync`: copy this machine's DD_* lines to every machine and verify.

Machines come from the same local file nix/bin/machines-doctor reads
(${XDG_CONFIG_HOME:-~/.config}/dotfiles/machines.tsv, NAME<TAB>COMMAND, where
COMMAND reads a bash script on stdin). Key values travel only inside that
script's stdin; nothing here prints them, their length or a hash of them.
"""

import argparse
import hashlib
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

SYNCED = ("DD_API_KEY", "DD_APP_KEY", "DD_SITE", "DD_ACCESS_TOKEN")
MARKER = "__DOTFILES_DD_KEYS__"

# Runs on each machine (macOS bash 3.2, Linux bash, Git Bash). Placeholders:
# @WRITE@ (1 or 0), @WANT@ (fingerprint of the source lines), @LINES@.
REMOTE = r'''set -u
umask 077
f="$HOME/.env.mcp"
emit() { printf '%s\t%s\n' "$1" "$2"; }
py=''
for c in python3 python /usr/bin/python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import hashlib' >/dev/null 2>&1; then py=$c; break; fi
done
if [ @WRITE@ = 1 ]; then
  tmp="$f.ddsync.$$"
  {
    if [ -f "$f" ]; then
      grep -v -E '^(export[[:space:]]+)?(DD_API_KEY|DD_APP_KEY|DD_SITE|DD_ACCESS_TOKEN)=' "$f"
    fi
    cat <<'@MARKER@'
@LINES@
@MARKER@
  } > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$f" && emit write ok || { rm -f "$tmp"; emit write FAIL; }
fi
if [ -f "$f" ]; then
  for k in DD_API_KEY DD_APP_KEY DD_SITE DD_ACCESS_TOKEN; do emit "count.$k" "$(grep -c "^$k=" "$f")"; done
  case "$(uname -s)" in MINGW*|MSYS*) emit perm windows ;; *) emit perm "$(ls -l "$f" | cut -c1-10)" ;; esac
else
  emit perm missing
fi
[ -n "$py" ] || { emit error "python not found"; emit done yes; exit 0; }
have=$("$py" - "$f" <<'PY'
import hashlib, sys
names = ("DD_API_KEY", "DD_APP_KEY", "DD_SITE", "DD_ACCESS_TOKEN")
lines = []
try:
    with open(sys.argv[1], encoding="utf-8") as handle:
        for raw in handle:
            line = raw.strip()
            if line.startswith("export "):
                line = line[7:].lstrip()
            name, sep, value = line.partition("=")
            if sep and name.strip() in names and value.strip():
                lines.append(name.strip() + "=" + value.strip().strip("'\""))
except OSError:
    pass
print(hashlib.sha256("\n".join(sorted(lines)).encode()).hexdigest())
PY
)
have=$(printf '%s' "$have" | tr -d '\r')
if [ "$have" = '@WANT@' ]; then emit match yes; else emit match no; fi
dd="$HOME/.dotfiles/datadog/datadog.py"
[ -f "$dd" ] || { emit error "~/.dotfiles/datadog missing"; emit done yes; exit 0; }
# DD_SITE decides the Claude MCP URL; re-register when it is stale.
if ! "$py" "$dd" doctor --records </dev/null 2>/dev/null | grep -E -q "^datadog\.claude-mcp$(printf '\t')(ok|skip)"; then
  bash "$HOME/.dotfiles/datadog/install" </dev/null >/dev/null 2>&1 && emit install rerun || emit install FAIL
fi
"$py" "$dd" doctor --live --records </dev/null 2>/dev/null
if "$py" "$dd" monitors list --limit 1 </dev/null >/dev/null 2>"$f.ddsync.err"; then
  emit read.monitors ok
else
  emit read.monitors "FAIL $(grep -E -o 'HTTP [0-9]{3}|status: [0-9]{3}|blocked[^(]*' "$f.ddsync.err" | head -n 1)"
fi
rm -f "$f.ddsync.err"
emit done yes
'''


def machines_file():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "dotfiles", "machines.tsv")


def read_machines(path, only):
    if not os.path.exists(path):
        sys.exit("machines file not found: %s (copy nix/machines.example.tsv)" % path)
    machines = []
    with open(path, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            name, _, command = line.partition("\t")
            if command and (not only or name.strip() in only):
                machines.append((name.strip(), command.strip()))
    return machines


def run(machine, script):
    name, command = machine
    try:
        proc = subprocess.run(command, shell=True, input=script.encode("utf-8"),
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=300)
    except subprocess.TimeoutExpired:
        return name, {"error": ["timed out"]}
    records = {}
    for raw in proc.stdout.decode("utf-8", "replace").splitlines():
        key, sep, value = raw.partition("\t")
        if sep:
            records.setdefault(key.strip(), []).append(value.strip())
    if "done" not in records:
        records.setdefault("error", []).append("unreachable (exit %d)" % proc.returncode)
    return name, records


def cell(records, key, default="-"):
    values = records.get(key)
    return values[0] if values else default


def main(argv, load_keys):
    parser = argparse.ArgumentParser(prog="datadog keys sync", description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="only verify; copy nothing")
    parser.add_argument("--machines-file", default=machines_file())
    parser.add_argument("--only", default="", help="comma-separated machine names")
    args = parser.parse_args(argv)

    keys = load_keys()
    if not (keys.get("DD_ACCESS_TOKEN") or (keys.get("DD_API_KEY") and keys.get("DD_APP_KEY"))):
        sys.exit("datadog keys sync: put DD_API_KEY and DD_APP_KEY (or DD_ACCESS_TOKEN) in this "
                 "machine's ~/.env.mcp first")
    lines = sorted("%s=%s" % (name, keys[name]) for name in SYNCED if name in keys)
    for line in lines:
        if "\n" in line or line == MARKER:
            sys.exit("datadog keys sync: a DD_* line cannot be copied safely")
    want = hashlib.sha256("\n".join(lines).encode()).hexdigest()
    script = (REMOTE.replace("@WRITE@", "0" if args.check else "1")
              .replace("@WANT@", want).replace("@MARKER@", MARKER)
              .replace("@LINES@", "\n".join(lines)))

    machines = read_machines(args.machines_file, set(filter(None, args.only.split(","))))
    if not machines:
        sys.exit("no machines selected")
    print("%s %s to %d machine(s): %s" % (
        "checking" if args.check else "copying", ", ".join(n for n in SYNCED if n in keys),
        len(machines), ", ".join(m[0] for m in machines)))
    with ThreadPoolExecutor(max_workers=len(machines)) as pool:
        results = list(pool.map(lambda m: run(m, script), machines))

    header = ["machine", "API", "APP", "SITE", "same", "perm", "claude mcp", "codex mcp",
              "validate", "mcp tools", "monitors"]
    rows, failed = [], False
    for name, rec in results:
        if "error" in rec:
            rows.append([name] + ["-"] * (len(header) - 2) + [rec["error"][0]])
            failed = True
            continue
        row = [name, cell(rec, "count.DD_API_KEY"), cell(rec, "count.DD_APP_KEY"),
               cell(rec, "count.DD_SITE"), cell(rec, "match"), cell(rec, "perm"),
               cell(rec, "datadog.claude-mcp").split(" ")[0], cell(rec, "datadog.codex-mcp").split(" ")[0],
               cell(rec, "datadog.live-api").split(" ")[0], cell(rec, "datadog.live-mcp"),
               cell(rec, "read.monitors")]
        rows.append(row)
        ok = (rec.get("match") == ["yes"] and cell(rec, "read.monitors") == "ok"
              and cell(rec, "datadog.live-api").startswith("ok")
              and cell(rec, "datadog.live-mcp").startswith("ok")
              and cell(rec, "write", "ok") == "ok")
        failed = failed or not ok
    widths = [max(len(str(r[i])) for r in [header] + rows) for i in range(len(header))]
    fmt = "  ".join("{:<%d}" % w for w in widths)
    print(fmt.format(*header))
    for row in rows:
        print(fmt.format(*row))
    print("all machines can read Datadog" if not failed else "some machines failed; see the table")
    return 1 if failed else 0
