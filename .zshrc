#vim: sw=2 ts=2

case $OSTYPE in
  darwin*) dotfiles_os=macos ;;
  msys*|mingw*|cygwin*) dotfiles_os=git-bash ;;
  linux*) dotfiles_os=linux ;;
  *) dotfiles_os=other ;;
esac

dotfiles_zsh_dir=${${(%):-%x}:A:h}/zsh
dotfiles_cache_dir=
if [[ $dotfiles_os == macos ]]; then
  dotfiles_cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/zsh"
  source "$dotfiles_zsh_dir/startup-cache.zsh"
  _dotfiles_cache_ready || dotfiles_cache_dir=
fi

#
# zinit
#
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
if [[ -f ${ZINIT_HOME}/zinit.zsh ]]; then
  source "${ZINIT_HOME}/zinit.zsh"
  autoload -Uz _zinit
  (( ${+_comps} )) && _comps[zinit]=_zinit

  # zinit annexes
  zinit for \
    light-mode zdharma-continuum/zinit-annex-bin-gem-node

  # nodenv
  zinit wait"" lucid for \
    atinit'export NODENV_ROOT=$PWD' \
    atclone'NODENV_ROOT=$PWD ./bin/nodenv init - > znodenv.zsh' \
    atpull"%atclone" \
    src"znodenv.zsh" nocompile"!" sbin"bin/nodenv" \
    @nodenv/nodenv
  zinit wait"(( $+commands[nodenv] ))" lucid for \
    as"null" \
    atclone'
      mkdir -p "$(nodenv root)"/plugins
      ln -sf $PWD "$(nodenv root)"/plugins/node-build
    ' \
    atpull"%atclone" \
    @nodenv/node-build

  # pyenv
  dotfiles_pyenv_clone='PYENV_ROOT=$PWD ./bin/pyenv init - > zpyenv.zsh'
  if [[ $dotfiles_os == macos ]]; then
    dotfiles_pyenv_clone='PYENV_ROOT=$PWD ./bin/pyenv init - | grep -v "^command pyenv rehash$" > zpyenv.zsh'
  fi
  zinit wait"" lucid for \
    atinit'export PYENV_ROOT=$PWD' \
    atclone"$dotfiles_pyenv_clone" \
    atpull"%atclone" \
    src"zpyenv.zsh" nocompile"!" sbin"bin/pyenv" \
    pyenv/pyenv
  # pyenv-virtualenv is temporarily disabled due to poor shell performance
  # zinit wait"(( $+commands[pyenv] ))" lucid for \
  #   atclone'
  #     mkdir -p "$(pyenv root)"/plugins
  #     ln -sf $PWD "$(pyenv root)"/plugins/pyenv-virtualenv
  #     ./bin/pyenv-virtualenv-init - > zpyenv-virtualenv.zsh
  #   ' \
  #   atpull"%atclone" \
  #   src"zpyenv-virtualenv.zsh" nocompile"!" \
  #   pyenv/pyenv-virtualenv


  # fzf release names differ under Git Bash.
  dotfiles_fzf=(from"gh-r" sbin"fzf" nocompile junegunn/fzf)
  if [[ $dotfiles_os == git-bash ]]; then
    dotfiles_fzf=(from"gh-r" bpick"*windows*amd64*" sbin"fzf.exe -> fzf" nocompile junegunn/fzf)
  fi
  dotfiles_fzf_keys=()
  if [[ -t 0 && -t 1 ]]; then
    dotfiles_fzf_keys=(https://github.com/junegunn/fzf/raw/master/shell/{"completion","key-bindings"}.zsh)
  fi
  zinit for \
      "${dotfiles_fzf[@]}" "${dotfiles_fzf_keys[@]}" \
      sbin"kubectx;kubens" nocompile ahmetb/kubectx \
      from"gh-r" mv"yq* -> yq" sbin"yq" nocompile mikefarah/yq

  zinit wait"" lucid light-mode for \
    atinit'zicompinit; zicdreplay' zdharma-continuum/fast-syntax-highlighting \
    zsh-users/zsh-autosuggestions \
    zsh-users/zsh-syntax-highlighting \
    zsh-users/zsh-history-substring-search \
    blockf atpull'zinit creinstall -q .' zsh-users/zsh-completions


  # other plugins
  zinit wait"" lucid for \
    as"program" pick"git-select-branch" autoload"git-select-branch" tirr-c/git-select-branch

  if [[ -t 0 && -t 1 ]]; then
    # powerlevel10k
    # Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
    # Initialization code that may require console input (password prompts, [y/n]
    # confirmations, etc.) must go above this block; everything else may go below.
    if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
      source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
    fi

    # To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
    zinit for \
      atload"! [[ ! -f ~/.p10k.zsh ]] | source ~/.p10k.zsh" \
      romkatv/powerlevel10k
  fi
fi

# 
# zsh configuration
#
zstyle ':completion:*' menu select
#zstyle ':autocomplete:*' default-context history-incremental-search-backward
# History file configuration
[ -z "$HISTFILE" ] && HISTFILE="$HOME/.zsh_history"
[ "$HISTSIZE" -lt 50000 ] && HISTSIZE=50000
[ "$SAVEHIST" -lt 10000 ] && SAVEHIST=10000

# term
export TERM="xterm-256color"

#
# Path
#

## ~/.local/bin
if [[ -d ~/.local/bin ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

## ~/.local/lib
if [[ -d ~/.local/lib ]]; then
  export LD_LIBRARY_PATH="$HOME/.local/lib:$LD_LIBRARY_PATH"
fi


## yarn
if [[ -d ~/.yarn ]]; then
  export PATH="$HOME/.yarn/bin:$PATH"
fi

#
# aliases
#

## exa
if (( $+commands[exa] )); then
  alias l='exa -algb --time-style iso --group-directories-first --color=always'
else
  alias l='ls -alh --time-style iso --group-directories-first --color=always'
fi

## vim
if (( $+commands[vim] )); then
  typeset -gx EDITOR=vim
  alias vi='vim'
fi

#
# Completions
#
autoload -U +X bashcompinit && bashcompinit
autoload -Uz compinit
if [[ -n $dotfiles_cache_dir ]]; then
  dotfiles_shell_mode="$ZSH_VERSION-pipe"
  [[ -t 0 && -t 1 ]] && dotfiles_shell_mode="$ZSH_VERSION-tty"
  dotfiles_dump="$dotfiles_cache_dir/zcompdump-$dotfiles_shell_mode"
  if (( $+functions[zicompinit] )) &&
      [[ -z ${ZINIT[ZCOMPDUMP_PATH]} || ${ZINIT[ZCOMPDUMP_PATH]} == "${ZDOTDIR:-$HOME}/.zcompdump" ]]; then
    ZINIT[ZCOMPDUMP_PATH]=$dotfiles_dump
  fi
  compinit -d "$dotfiles_dump"
  unset dotfiles_dump
else
  compinit
fi

## terraform
if (( $+commands[terraform] )); then
  alias tf='terraform'
  complete -o nospace -C $(which terraform) terraform
fi

#
# Useful Scripts
#

# Docker
if hash dockerd 2>/dev/null; then
  # Start Docker daemon automatically when logging in if not running.
  RUNNING=`ps aux | grep dockerd | grep -v grep`
  if [ -z "$RUNNING" ]; then
    sudo dockerd > /dev/null 2>&1 &
    disown
  fi
fi

export NVM_DIR="$HOME/.nvm"
if [[ -s $NVM_DIR/nvm.sh ]]; then
  if [[ $dotfiles_os == macos && $PWD == "$HOME" ]]; then
    source "$dotfiles_zsh_dir/nvm-home.zsh"
  else
    source "$NVM_DIR/nvm.sh"
  fi
fi
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

if [[ $dotfiles_os != git-bash ]] && (( $+commands[yarn] )) && dotfiles_yarn_bin=$(yarn global bin 2>/dev/null) && [[ -n $dotfiles_yarn_bin ]]; then
  path+=("$dotfiles_yarn_bin")
fi

if [[ $dotfiles_os != git-bash ]] && (( $+commands[kubectl] )); then
  if [[ -n $dotfiles_cache_dir ]] && _dotfiles_cached_hook kubectl-completion "$commands[kubectl]" completion zsh; then
    source "$dotfiles_cached_file"
  else
    source <(kubectl completion zsh)
  fi
fi

# zsh 세팅
HISTSIZE=50000
SAVEHIST=50000
setopt INC_APPEND_HISTORY # 명령어 실행할 때마다 히스토리 추가
[[ $dotfiles_os != macos ]] && setopt SHARE_HISTORY # 터미널 간 같은 히스토리 공유
setopt EXTENDED_HISTORY # 타임스탬프 저장


alias kctl='kubectl'
alias k='kubectl'
alias kk='k9s'
alias kn='kubens'
alias kx='kubectx'
alias kgi='k get all,ingress'
alias ls='lsd --no-symlink'
alias ll='lsd -l --no-symlink'
alias lt='lsd --tree --no-symlink'
alias la='ls -la'
alias tf='terraform'
alias curlTime="curl -w \"@$HOME/.dotfiles/benchFormat.txt\" "
[[ $dotfiles_os != macos ]] && alias curl=curlTime
alias dps='docker ps --format "table {{.ID}}\t{{.Image}}\t{{.Status}}\t{{.Names}}"'
alias dpsa='dps -a'
alias clean-branches="git branch -r | awk '{print \$1}' | egrep -v -f /dev/fd/0 <(git branch -vv | grep origin) | awk '{print \$1}' | xargs git branch -D"
alias clean-local-branches="git branch -vv | awk '\$3 !~ /\\[origin/ {print \$1}' | xargs -r git branch -D"
alias branch-clear="clean-branches || clean-local-branches"
alias hist="history -i -50" 

[[ $dotfiles_os == linux && -r ~/.profile ]] && source ~/.profile

# pnpm
export PNPM_HOME="/home/jhlee11/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

export PATH="$HOME/.local/bin:$PATH"
# Windows Codex standalone keeps its visible bin in a junction (nix/bin/agents-sync).
if [[ $dotfiles_os == git-bash && -d $HOME/AppData/Local/Programs/OpenAI/Codex/bin ]]; then
  export PATH="$HOME/AppData/Local/Programs/OpenAI/Codex/bin:$PATH"
fi

saveclip() {
  local name=${1:-clip-$(date +%Y%m%d_%H%M%S).png}
  local win=$(wslpath -w "$PWD/$name")
  powershell.exe -NoProfile -Command "\$img = Get-Clipboard -Format Image; if (-not \$img) { Write-Error '클립보드에 이미지가 없습니다.'; exit 1 }; \$img.Save('$win',[System.Drawing.Imaging.ImageFormat]::Png)" \
    && echo "Saved: $name"
}
export GIT_DISCOVERY_ACROSS_FILESYSTEM=1

if (( $+commands[direnv] )); then
  if [[ -n $dotfiles_cache_dir ]] && _dotfiles_cached_hook direnv-hook "$commands[direnv]" hook zsh; then
    eval "$(<"$dotfiles_cached_file")"
  else
    eval "$(direnv hook zsh)"
  fi
fi

[[ -r ~/.zshrc.local ]] && source ~/.zshrc.local

# Unix Nix installs provide one of these profile scripts.
if [[ $dotfiles_os == linux || $dotfiles_os == macos ]]; then
  source "${dotfiles_zsh_dir:h}/nix/shell/nix-profile.sh"
fi

# Activate last so repo runtimes take precedence over the Nix profile.
if (( $+commands[mise] )) || { [[ $dotfiles_os == git-bash ]] && (( $+commands[mise.exe] )); }; then
  source "$dotfiles_zsh_dir/mise.zsh"
fi
if [[ $dotfiles_os == git-bash ]] && (( $+commands[pnpm] )); then
  source "$dotfiles_zsh_dir/farmstack-git-bash.zsh"
fi

if [[ $dotfiles_os == macos ]]; then
  unset -f _dotfiles_cache_ready _dotfiles_cache_key _dotfiles_cached_hook _dotfiles_cached_nvm
fi
unset dotfiles_cache_dir dotfiles_cached_file dotfiles_cache_key dotfiles_shell_mode
unset dotfiles_os dotfiles_fzf dotfiles_fzf_keys dotfiles_pyenv_clone dotfiles_yarn_bin dotfiles_zsh_dir
