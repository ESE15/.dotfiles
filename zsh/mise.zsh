# Keep mise's generated hooks for configured directories and explicit mise commands.
_dotfiles_mise_bin=${commands[mise]:-${commands[mise.exe]}}
[[ -n $_dotfiles_mise_bin ]] || return 0
autoload -Uz add-zsh-hook

_dotfiles_mise_home_configured() {
  # An override or inherited activation can change how mise finds config.
  if [[ -n $(typeset +m 'MISE_*' 2>/dev/null) ||
        -d ${XDG_CONFIG_HOME:-$HOME/.config}/mise || -d /etc/mise ||
         -d /usr/local/etc/mise || -d /c/ProgramData/mise ]]; then
    return 0
  fi

  local directory=$HOME
  local -a declarations
  while true; do
    # Git Bash's virtual / is outside mise's native Windows directory chain.
    if [[ $directory == / && $OSTYPE == (msys*|mingw*|cygwin*) ]]; then
      return 1
    fi
    declarations=("$directory"/{mise,.mise}{,.*}.toml(N)
                  "$directory"/{mise,.mise,.config/mise,.config/mise.toml,.tool-versions,.node-version,.nvmrc}(N)
                  "$directory"/.config/mise.*.toml(N))
    (( ${#declarations} )) && return 0
    [[ $directory == ${directory:h} ]] && return 1
    directory=${directory:h}
  done
}

_dotfiles_mise_activate() {
  local activation
  activation=$(command "$_dotfiles_mise_bin" activate zsh) || return
  [[ -n $activation ]] || return 1
  add-zsh-hook -d chpwd _dotfiles_mise_activate
  add-zsh-hook -d precmd _dotfiles_mise_check_home
  eval "$activation"
}

_dotfiles_mise_check_home() {
  if _dotfiles_mise_home_configured; then
    _dotfiles_mise_activate
  fi
}

if [[ $PWD == "$HOME" ]] && ! _dotfiles_mise_home_configured; then
  # A shell starting at an unconfigured home keeps the existing tool paths.
  # The first directory change applies the full mise environment before the next command.
  add-zsh-hook chpwd _dotfiles_mise_activate
  add-zsh-hook precmd _dotfiles_mise_check_home
  mise() {
    _dotfiles_mise_activate || return
    mise "$@"
  }
else
  _dotfiles_mise_activate
fi
