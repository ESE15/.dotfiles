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
