# Nix 개발 환경

## Home Manager

지원하는 구성은 x86-64 Linux의 `linux`와 Apple Silicon macOS의 `darwin`이다.
두 구성은 같은 잠금 파일에서 gh, jq, git, direnv, ripgrep, mise를 선택한다.
Git Bash는 기존 zsh 초기화 경로를 사용한다.

사용자 설정 디렉터리 아래 `dotfiles/machine.nix`에 계정과 홈 경로를 입력한다.
설정 디렉터리는 `XDG_CONFIG_HOME`을 우선하고 기본값은 `~/.config`다.

```nix
{
  username = "";
  homeDirectory = "";
}
```

Nix가 설치된 터미널에서 운영체제에 맞는 프로필을 빌드한 뒤 활성화한다.

```sh
. "$HOME/.dotfiles/nix/shell/nix-profile.sh"
profile=linux # Apple Silicon에서는 darwin
activation=$(nix build --impure --no-link --print-out-paths --no-write-lock-file \
  "$HOME/.dotfiles/nix#homeConfigurations.$profile.activationPackage") &&
  "$activation/activate"
```

새 zsh에서 도구 버전을 확인한다. 비대화형 셸에서 Nix 프로필이 필요하면
`. "$HOME/.dotfiles/nix/shell/nix-profile.sh"`를 실행한다.
구성을 되돌릴 때는 활성화 전 Home Manager 세대의 `activate`를 실행한다.

## 프로젝트별 도구

`mise.toml`은 기본 런타임 버전을 강제하지 않는 전역 설정 예시다.
필요하면 기존 설정을 백업한 뒤 사용자 mise 설정에 반영한다.
각 클론에 필요한 미추적 설정은 사용자 설정 디렉터리의
`dotfiles/repos/<클론 폴더명>/` 아래에 저장한다. 실제 워크트리와 같은
상대 경로를 쓰고 파일 이름은 `mise.local.toml`로 둔다.

Git 워크트리에서 다음 명령을 실행한다.

```sh
~/.dotfiles/nix/bin/prepare-repo
~/.dotfiles/nix/bin/repo-exec node --version
```

`prepare-repo`는 미추적 보충 설정을 복사하고 공용 Git 제외 목록에 해당
경로를 추가한다. 추적 파일, 다른 내용의 로컬 파일, 연결 경로가 있으면
중단한다. 보충 파일 내용을 바꾸기 전에 기존 템플릿을 그대로 둔 상태에서
해당 워크트리의 `prepare-repo --remove`를 실행한다.

`repo-exec`은 보충 설정을 확인한 뒤 Home Manager의 mise로 명령을 실행한다.
Corepack의 자동 고정은 기본적으로 꺼지고, Linux에 시스템 node-gyp가
없으면 선택된 Node의 npm 배포본에서 실행기를 찾는다.

## 에이전트 CLI 버전 선언

Codex와 Claude Code의 버전은 `nix/agents.toml` 한 파일이 정한다. 플랫폼마다
공식 릴리스 주소와 SHA-256이 들어 있다.

| 플랫폼 | Codex | Claude Code |
| --- | --- | --- |
| `darwin-arm64`, `linux-x64` | GitHub 릴리스의 `codex-package-<target>.tar.gz` | `downloads.claude.ai` 네이티브 빌드 |
| `windows-x64` (Git Bash) | 같은 패키지의 Windows 빌드 | `claude.exe` |

설치 위치는 각 도구의 공식 설치기와 같다. 버전별 디렉터리에 넣은 뒤 링크만
바꾸므로 실행 중인 프로세스는 기존 파일을 계속 쓴다.

| 도구 | 버전별 위치 | 보이는 경로 |
| --- | --- | --- |
| Codex | `~/.codex/packages/standalone/releases/<버전>-<target>`, `current` 링크 | `~/.local/bin/codex` (Windows: `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin` 연결 지점) |
| Claude Code | `~/.local/share/claude/versions/<버전>` | `~/.local/bin/claude` (Windows: `claude.exe` 복사본) |

- Nix 머신: Home Manager가 `agents.toml`의 주소와 해시로 파일을 받고, 활성화
  단계에서 `nix/bin/agents-sync`가 위 위치에 설치한다.
- Git Bash 머신: `nix/bin/agents-sync`를 직접 실행한다. 같은 파일을 읽는다.
- 자동 업데이트는 끈다. 근거는 다음과 같다.
  - Codex: 공식 설치기는 버전을 고정해 설치하면 `auto-update-version` 표식을 지운다.
    예약 업데이트는 이 표식이 현재 선택과 같을 때만 돈다.
    `~/.codex/config.toml`의 최상위에는 `check_for_update_on_startup = false`를 둔다.
  - Claude Code: `~/.claude/settings.json`의 `env`에 `DISABLE_AUTOUPDATER=1`을 둔다.
- 로그인 정보(`auth.json`, 키체인, 자격 증명 파일)는 읽지도 바꾸지도 않는다.

### 머신 목록

명령들은 레포 밖 `${XDG_CONFIG_HOME:-~/.config}/dotfiles/machines.tsv`를 읽는다.
`nix/machines.example.tsv`를 복사해 채운다. 한 줄은 `이름<TAB>명령`이다.
명령은 표준 입력으로 받은 bash 스크립트를 그 머신에서 실행해야 한다.
호스트 이름은 SSH 별칭으로만 쓰고 레포에 넣지 않는다.

### 점검: `machines-doctor`

```sh
~/.dotfiles/nix/bin/machines-doctor            # 표, 불일치가 있으면 종료 코드 1
~/.dotfiles/nix/bin/machines-doctor --markdown --json /tmp/inventory.json
```

머신마다 다음을 선언과 비교한다.

- 관리 경로의 버전
- 로그인 zsh가 고르는 버전
- jevc 러너가 시작할 바이너리의 버전
- 자동 업데이트 설정
- flake 도구(git, gh, jq, direnv, rg, mise)가 Home Manager 프로필에서 오는지와 그 버전

node, pnpm, python, java, go, zsh, nix는 인벤토리로만 보여 준다. 이 도구들의
버전은 레포마다 mise가 정한다. 러너가 설정을 다시 읽기 전이면 `(now X until restart)`로
지금 시작하는 버전도 함께 보인다. 패키지 관리자 사본, 실행 중인 에이전트
프로세스는 notes에 나온다.

### 일괄 업데이트: `agents-update`

```sh
~/.dotfiles/nix/bin/agents-update                      # 최신 릴리스
~/.dotfiles/nix/bin/agents-update --claude-channel stable
~/.dotfiles/nix/bin/agents-update --codex 0.177.4 --claude 2.1.347
```

명령 하나가 다음을 차례로 한다.

1. 최신 릴리스를 확인한다.
2. `agents.toml`을 다시 쓴다.
3. 커밋하고 `main`에 푸시한다. git 명령이 출력에 남는다.
4. 머신마다 `git pull --ff-only`와 `nix/bin/machine-apply`를 실행한다.
5. `machines-doctor`를 실행한다.

`--no-commit`, `--no-push`, `--no-apply`, `--only 이름,이름`으로 단계를 줄인다.

`machine-apply`는 다음 순서로 동작한다.

1. Nix 머신이면 Home Manager를 활성화하고, 아니면 `agents-sync`를 실행한다.
2. jevc 러너 설정(`runner.json`)의 에이전트 경로를 관리 경로로 바꾼다.
   바꾸기 전 설정은 `runner.json.before-agents-*`로 남긴다.
   러너는 다음 시작 때 이 설정을 읽는다.
3. 러너가 다시 시작한 뒤에는 쓰지 않는 npm·Homebrew 사본과 호환 링크를 지운다.
   실행 중인 프로세스가 쓰는 사본은 남긴다.

### 새 머신 추가

1. Nix 머신이면 위의 Home Manager 절차로 프로필을 활성화한다. Git Bash 머신이면
   `.dotfiles`를 받고 `install-windows.sh --zsh-only`를 실행한다.
2. 점검하는 머신의 `machines.tsv`에 한 줄을 추가한다.
3. `agents-update --no-commit --only <이름>`으로 적용하고 doctor 결과를 확인한다.
