# Keep generated shell code private. Cache trouble falls back to the original setup.
_dotfiles_cache_ready() {
  if [[ ! -d $dotfiles_cache_dir ]]; then
    (umask 077; command mkdir -p -- "$dotfiles_cache_dir") 2>/dev/null || return 1
  fi
  [[ -O $dotfiles_cache_dir && ! -L $dotfiles_cache_dir ]] || return 1
  local -A info
  zmodload -F zsh/stat b:zstat &&
    zstat -H info -- "$dotfiles_cache_dir" 2>/dev/null &&
    (( (info[mode] & 8#022) == 0 ))
}

_dotfiles_cache_key() {
  local -A info
  zmodload -F zsh/stat b:zstat && zstat -H info -- "$1" 2>/dev/null || return 1
  dotfiles_cache_key="${info[device]}-${info[inode]}-${info[size]}-${info[mtime]}-${info[ctime]}"
}

_dotfiles_cached_hook() {
  local name=$1 executable=$2 tmp
  shift 2
  _dotfiles_cache_key "$executable" || return 1
  dotfiles_cached_file="$dotfiles_cache_dir/$name-$dotfiles_cache_key.zsh"
  [[ -s $dotfiles_cached_file && -O $dotfiles_cached_file && ! -L $dotfiles_cached_file ]] && return 0

  tmp=$(command mktemp "$dotfiles_cache_dir/hook.XXXXXXXX" 2>/dev/null) || return 1
  if "$executable" "$@" > "$tmp" && [[ -s $tmp ]] &&
      command mv -f -- "$tmp" "$dotfiles_cached_file" 2>/dev/null; then
    return 0
  fi
  command rm -f -- "$tmp" 2>/dev/null
  return 1
}

_dotfiles_cached_nvm() {
  local script=$1 cache tmp
  _dotfiles_cache_key "$script" || return 1
  cache="$dotfiles_cache_dir/nvm-$dotfiles_shell_mode-$dotfiles_cache_key"
  dotfiles_cached_file="$cache/nvm.sh"
  if [[ -O $cache && ! -L $cache && $dotfiles_cached_file -ef $script &&
      -O $dotfiles_cached_file.zwc && ! -L $dotfiles_cached_file.zwc &&
      -s $dotfiles_cached_file.zwc ]]; then
    return 0
  fi

  tmp=$(command mktemp -d "$dotfiles_cache_dir/nvm.XXXXXXXX") || return 1
  if command ln -s -- "$script" "$tmp/nvm.sh" &&
      zcompile -R "$tmp/nvm.sh.zwc" "$tmp/nvm.sh" &&
      (umask 077; command mkdir -p -- "$cache") &&
      [[ -O $cache && ! -L $cache ]] &&
      command mv -f -- "$tmp/nvm.sh.zwc" "$cache/nvm.sh.zwc" &&
      command mv -f -- "$tmp/nvm.sh" "$cache/nvm.sh"; then
    command rmdir -- "$tmp"
    return 0
  fi
  command rm -f -- "$tmp/nvm.sh" "$tmp/nvm.sh.zwc"
  command rmdir -- "$tmp"
  return 1
}
