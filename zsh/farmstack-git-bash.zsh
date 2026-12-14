_dotfiles_farmstack_bin=${${(%):-%x}:A:h:h}/windows/farmstack-bin

pnpm() {
  local directory=$PWD
  while [[ $directory != ${directory:h} ]]; do
    if [[ -f $directory/nx.json && -f $directory/.husky/post-merge &&
          -f $directory/apps/platform-web/project.json && -d $directory/apps/ops-api ]]; then
      local -x PATH="$_dotfiles_farmstack_bin:$HOME/.local/share/dotfiles/farmstack/bin:$PATH"
      break
    fi
    directory=${directory:h}
  done
  command pnpm "$@"
}
