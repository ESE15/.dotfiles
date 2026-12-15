# nvm 0.40.5 resolves the selected Node repeatedly during automatic startup.
# Use nvm's full auto-selection for versions or layouts outside these cases.
if [[ -n $dotfiles_cache_dir ]] && _dotfiles_cached_nvm "$NVM_DIR/nvm.sh" 2>/dev/null; then
  source "$dotfiles_cached_file" --no-use
else
  source "$NVM_DIR/nvm.sh" --no-use
fi

_dotfiles_nvm_path() {
  local list=$1 suffix=$2 version_dir=$3
  local entry="($NVM_DIR/[^/]*|$NVM_DIR/versions/[^/]*/[^/]*)$suffix"
  local MATCH MBEGIN MEND
  local -a match mbegin mend

  # nvm prepends if no managed entry exists or if a system entry is ahead of it.
  if [[ $list =~ "$entry" && ! $list =~ "(^|:)(/usr(/local)?)?$suffix:.*$entry" ]]; then
    REPLY=$(nvm_change_path "$list" "$suffix" "$version_dir")
  else
    REPLY="$version_dir$suffix${list:+:$list}"
  fi
}

_dotfiles_nvm_has_prefix_config() {
  local version_dir=$1 project=$PWD npmrc
  # Defer to nvm's normal validation and diagnostics for any potential conflict.
  [[ -n ${PREFIX-} || -n "${(M)${(k)parameters}:#(#i)npm_config_prefix}" ]] && return 0
  while [[ -n $project && ! -f $project/package.json && ! -d $project/node_modules ]]; do
    project=${project%/*}
  done
  for npmrc in "$version_dir/lib/node_modules/npm/npmrc" "$version_dir/etc/npmrc" "$HOME/.npmrc"; do
    nvm_npmrc_bad_news_bears "$npmrc" && return 0
  done
  [[ $project != "$HOME" ]] && nvm_npmrc_bad_news_bears "$project/.npmrc"
}

_dotfiles_nvm_use_home() {
  setopt localoptions extendedglob
  [[ $NVM_DIR == /Users/[a-zA-Z0-9_.-]##/.nvm && $(nvm --version) == 0.40.5 && ${NVM_SYMLINK_CURRENT-} != true ]] || return 1
  [[ -z ${aliases[node]-} ]] && (( ! $+functions[node] )) || return 1

  local node_path=$(whence -p node)
  local node_root="$NVM_DIR/versions/node"
  local version_dir requested REPLY
  local -a matches

  case $node_path in
    "$node_root"/v[0-9]##.[0-9]##.[0-9]##/bin/node)
      version_dir=${node_path:h:h}
      [[ $(command node --version 2>/dev/null) == "${version_dir:t}" ]] || return 1
      ;;
    "$NVM_DIR"/*)
      return 1
      ;;
    *)
      [[ -r $NVM_DIR/alias/default ]] || return 1
      requested=$(<"$NVM_DIR/alias/default")
      [[ ${requested#v} == [0-9]##(.[0-9]##)(#c0,2) && ! -e $NVM_DIR/alias/$requested ]] || return 1
      requested=v${requested#v}
      matches=("$node_root"/"$requested"(/N) "$node_root"/"$requested".[0-9]##(.[0-9]##)(#c0,1)(/N))
      (( ${#matches} == 1 )) || return 1
      version_dir=${matches[1]}
      [[ ${version_dir:t} == v[0-9]##.[0-9]##.[0-9]## ]] || return 1
      ;;
  esac

  [[ -x $version_dir/bin/node && ! -e $NVM_DIR/alias/${version_dir:t} ]] || return 1
  _dotfiles_nvm_path "$PATH" /bin "$version_dir"
  export PATH="$REPLY"
  if nvm_has manpath; then
    _dotfiles_nvm_path "${MANPATH-}" /share/man "$version_dir"
    export MANPATH="$REPLY"
  fi
  hash -r
  export NVM_BIN="$version_dir/bin"
  export NVM_INC="$version_dir/include/node"
  if _dotfiles_nvm_has_prefix_config "$version_dir"; then
    nvm_die_on_prefix 0 "nvm use --delete-prefix ${version_dir:t} --silent" "$version_dir" || :
  fi
}

_dotfiles_nvm_use_home || nvm_auto use
unset -f _dotfiles_nvm_use_home _dotfiles_nvm_path _dotfiles_nvm_has_prefix_config
