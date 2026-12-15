# .dotfiles

macOS, Linux와 Windows Git Bash에서 `.zshrc` 하나를 씁니다. zinit 플러그인과 Powerlevel10k, 이력·별칭·완성의 공통 설정은 레포에 둡니다. Windows 전용 fzf 릴리스와 macOS의 이력·pyenv 동작은 공통 파일에서 운영체제에 따라 고릅니다.

## zsh만 연결

| 환경 | 명령 | 연결 |
| --- | --- | --- |
| macOS, Linux | `bash ~/.dotfiles/install.sh --zsh-only` | `~/.zshrc`를 레포 파일에 링크 |
| Windows Git Bash | `bash ~/.dotfiles/install-windows.sh --zsh-only` | `~/.zshrc`에서 레포 파일을 불러오고 대화형 Git Bash에서 zsh로 전환 |

Windows의 `.zshrc`는 관리자 권한이나 NTFS 심볼릭 링크 없이 작동합니다. PowerShell·OpenSSH의 기본 셸은 별도입니다. Git Bash에 zsh가 설치되어 있어야 합니다. 기존 Bash의 단순한 `exec zsh`는 `exec zsh -ld`로 바꿉니다. 로그인 zsh의 사용자 설정을 읽고, 먼저 로그인한 Git Bash의 시스템 설정은 zsh에서 다시 읽지 않습니다.

교체되는 파일은 `~/.dotfiles-backups/install.*`에 보관합니다. 설치 전 기존 파일의 머신별 경로와 별칭·함수를 `~/.zshrc.local`에 옮깁니다. 그 파일은 레포 밖에 두고, 접근 권한을 본인에게만 부여합니다. 비밀값과 로그인 초기에 필요한 설정도 로컬 파일에 둡니다. 기존 `.zshenv`, `.zprofile`과 Powerlevel10k 개인 설정은 그 위치에서 계속 관리합니다.

## 런타임 순서

공통 설정을 적용한 뒤 `~/.zshrc.local`을 읽습니다. macOS와 Linux에서는 존재하는 Nix 프로필을 불러옵니다. 그 뒤 설치된 mise를 현재 zsh 안에서 활성화합니다. Nix로 설치한 공통 CLI와 레포별 런타임을 함께 쓰면 레포 안의 런타임은 mise가 선택합니다. Windows에서도 Git Bash에서 `mise` 또는 `mise.exe`를 찾으면 같은 zsh 훅을 불러옵니다. `--zsh-only`는 두 도구를 설치하지 않습니다.

mise 설정이 없는 홈 폴더에서 시작하면 첫 디렉터리 이동 또는 `mise` 실행까지 활성화를 미룹니다. 설정이 있는 홈이나 다른 폴더에서 시작하면 즉시 활성화합니다. 실제 활성화는 설치된 mise가 만든 zsh 훅을 사용하므로 레포 진입과 이탈 때 런타임 경로가 갱신됩니다.

Windows Git Bash의 FarmStack에서는 일반 zsh에서 `pnpm install --frozen-lockfile`을 실행합니다. FarmStack의 pnpm 하위 프로세스에만 Windows 호환 실행기를 추가합니다. `node-gyp`는 선택된 Node의 npm 내장 버전을 실행하고 루트 설치 스크립트의 `pnpx husky`는 잠금 파일로 설치된 Husky를 사용합니다. OpenAPI 생성에 필요한 공식 Windows `jq.exe`는 체크섬을 확인한 뒤 `~/.local/share/dotfiles/farmstack/bin/`에 둡니다.

macOS에서는 TTY와 파이프의 zsh 완성 덤프를 따로 둡니다. kubectl 완성과 direnv 훅은 해당 실행 파일의 파일 정보가 바뀌면 다시 생성합니다. macOS 홈에서 nvm 0.40.5가 표준 설치 경로의 현재 Node 또는 단일 기본 버전을 고르는 경우, 그 버전을 바로 활성화합니다. 다른 nvm 설치 구조나 버전 선택은 nvm의 자동 활성화로 처리합니다. 캐시는 사용자 캐시 디렉터리(기본값 `~/.cache/dotfiles/zsh`)에 있고 사용할 수 없으면 원래 초기화 경로를 씁니다.

Codex와 Claude Code의 버전은 `nix/agents.toml`이 네 운영체제 모두에 대해 정합니다. 적용(`nix/bin/agents-update`)과 점검(`nix/bin/machines-doctor`)은 `nix/README.md`에 있습니다.

Home Manager에서는 패키지를 관리합니다. 이미 쓰던 `.zshrc` 링크가 Home Manager 설정에 있으면 같은 레포 파일을 가리키게 합니다. Home Manager의 별도 zsh 초기화는 끕니다.

## Datadog 읽기 접근

에이전트 세션(Claude Code, Codex)과 터미널에서 Datadog을 읽기 전용으로 조회한다. 키는 레포에 두지 않는다.

| 구성 | 위치 | 동작 |
| --- | --- | --- |
| `pup` CLI | `datadog/pup.lock` | 버전·체크섬 고정. `~/.local/share/dotfiles/datadog/`에 설치 |
| `datadog` 명령 | `~/.local/bin/datadog` (Windows는 `datadog.cmd`도) | 키를 읽어 `pup --read-only` 실행. `pup api`는 GET만 허용 |
| Claude Code MCP | 사용자 범위 `datadog` | Datadog 원격 MCP(HTTP). `headersHelper`가 요청 때 키를 읽음 |
| Codex MCP | `~/.codex/config.toml`의 `datadog` | `datadog.py mcp-stdio`(Python 표준 라이브러리 브리지)가 원격 MCP로 전달 |

### 키

`~/.env.mcp`(권한 600, 레포 밖)에 세 줄을 둔다. 셸 환경 변수로 내보내지 않고, `datadog` 명령과 MCP 도우미만 이 파일을 읽는다.

```sh
DD_API_KEY=...
DD_APP_KEY=...        # 읽기 범위만 준 Application Key
DD_SITE=datadoghq.com # 조직의 사이트. 예: datadoghq.eu, us5.datadoghq.com
```

한 머신에 키를 넣은 뒤 그 머신에서 `datadog keys sync`를 실행하면 `machines.tsv`(아래 `machines-doctor`와 같은 파일)의 모든 머신에 DD_* 줄을 복사한다. 이어서 머신마다 키 줄 수, 원본과 같은지, 파일 권한, MCP 등록, 키 검증, MCP 도구 목록, 모니터 1건 조회를 표로 보여 준다. 값은 출력하지 않고 각 머신의 SSH 표준 입력으로만 보낸다. `--check`는 복사 없이 확인만 한다.

`DD_ACCESS_TOKEN`(Personal·Service Access Token)이 있으면 MCP는 그 토큰을 우선 쓴다. Application Key는 필요한 읽기 범위(`monitors_read`, `metrics_read`, `timeseries_query`, `events_read`, `logs_read_data`, `dashboards_read`, `incident_read`, `apm_read` 등)만 준다. 쓰기 차단은 `--read-only`와 키 범위의 두 겹이다.

### 설치와 점검

```sh
bash ~/.dotfiles/datadog/install   # pup 설치, datadog 명령, Claude·Codex MCP 등록 (다시 실행해도 됨)
datadog doctor                     # 버전, 키 유무(값은 출력 안 함), MCP 등록 확인
datadog doctor --live              # 키 검증과 MCP 도구 목록까지
~/.dotfiles/nix/bin/machines-doctor  # 모든 머신 표에 datadog 행(pup, keys, claude mcp, codex mcp)
```

`nix/bin/machine-apply`가 에이전트 CLI를 맞춘 뒤 `datadog/install`을 실행한다. `DD_SITE`를 바꾸면 MCP 주소가 달라지므로 설치를 다시 실행한다. Windows는 Git Bash와 Python 3이 필요하다.

### 사용 예

```sh
datadog monitors get <monitor-id>
datadog monitors list --tags "env:prod" -o table
datadog events list --from 1h
datadog logs search --query "service:web status:error" --from 15m
datadog metrics query --query "avg:system.cpu.user{*}" --from 1h
```

MCP 도구는 Claude Code `/mcp`, `codex mcp list`에서 `datadog`으로 보인다. `pup` 버전을 올릴 때는 릴리스의 체크섬 파일로 `pup.lock`의 네 줄을 함께 바꾸고 각 머신에서 설치를 다시 실행한다.

## 나머지 설정과 되돌리기

`--zsh-only`를 빼면 기존 전체 설치 방식으로 zinit·vim-plug를 준비하고 Powerlevel10k·Git·Vim·htop 설정을 연결합니다. 기존 링크와 로컬 파일을 먼저 확인한 뒤 실행합니다.

되돌릴 때는 백업에서 이전 `.zshrc`와 변경된 Bash 파일을 복원하고 새 터미널을 엽니다. 이전 `.zshrc`도 링크였다면 Git 커밋까지 확인해 그 파일에 대응하는 레포 버전을 복원합니다.
