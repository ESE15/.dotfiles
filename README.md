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

Home Manager에서는 패키지를 관리합니다. 이미 쓰던 `.zshrc` 링크가 Home Manager 설정에 있으면 같은 레포 파일을 가리키게 합니다. Home Manager의 별도 zsh 초기화는 끕니다.

## 나머지 설정과 되돌리기

`--zsh-only`를 빼면 기존 전체 설치 방식으로 zinit·vim-plug를 준비하고 Powerlevel10k·Git·Vim·htop 설정을 연결합니다. 기존 링크와 로컬 파일을 먼저 확인한 뒤 실행합니다.

되돌릴 때는 백업에서 이전 `.zshrc`와 변경된 Bash 파일을 복원하고 새 터미널을 엽니다. 이전 `.zshrc`도 링크였다면 Git 커밋까지 확인해 그 파일에 대응하는 레포 버전을 복원합니다.
