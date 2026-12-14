#!/bin/bash
set -euo pipefail
umask 077

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
case "${1:-}" in
    '') zsh_only=false ;;
    --zsh-only) zsh_only=true ;;
    *) printf 'Usage: %s [--zsh-only]\n' "$0" >&2; exit 2 ;;
esac

case "$(uname -s)" in
    MINGW*|MSYS*) git_bash=true ;;
    *) git_bash=false ;;
esac

command -v zsh >/dev/null || { printf 'zsh is required\n' >&2; exit 1; }
backup_dir=''

backup_file() {
    local file=$1
    if [[ -e $file || -L $file ]]; then
        if [[ -z $backup_dir ]]; then
            mkdir -p "$HOME/.dotfiles-backups"
            backup_dir=$(mktemp -d "$HOME/.dotfiles-backups/install.XXXXXXXX")
            printf 'Previous files backed up in %s\n' "$backup_dir"
        fi
        cp -pP "$file" "$backup_dir/${file##*/}"
    fi
}

link_file() {
    local source=$1 target=$2
    if [[ -L $target && $source -ef $target ]]; then
        return
    fi
    backup_file "$target"
    ln -sf "$source" "$target"
}

if "$git_bash"; then
    # A source file also works on Windows systems that cannot make native symlinks.
    zshrc=$(mktemp "$HOME/.zshrc.XXXXXXXX")
    printf '# Managed by .dotfiles install.sh\nsource %q\n' "$repo/.zshrc" > "$zshrc"
    if [[ -L $HOME/.zshrc ]] || ! cmp -s "$zshrc" "$HOME/.zshrc"; then
        backup_file "$HOME/.zshrc"
        mv -f "$zshrc" "$HOME/.zshrc"
    else
        rm -f "$zshrc"
    fi

    # Git Bash already sourced its system profile. Skip MSYS global zsh startup files.
    if ! grep -Eq '^[[:space:]]*(if .*;[[:space:]]*then[[:space:]]+)?exec[[:space:]]+([^[:space:]]*/)?zsh([[:space:]]|$)' "$HOME/.bashrc" 2>/dev/null; then
        backup_file "$HOME/.bashrc"
        cat >> "$HOME/.bashrc" <<'BASHRC'

# Git Bash uses zsh for interactive terminals.
if [[ $- == *i* ]] && command -v zsh >/dev/null; then
    exec zsh -ld
fi
BASHRC
    elif grep -Eq '^[[:space:]]*exec[[:space:]]+zsh[[:space:]]*$' "$HOME/.bashrc"; then
        bashrc=$(mktemp "$HOME/.bashrc.XXXXXXXX")
        sed -E 's/^([[:space:]]*exec[[:space:]]+zsh)[[:space:]]*$/\1 -ld/' "$HOME/.bashrc" > "$bashrc"
        backup_file "$HOME/.bashrc"
        mv -f "$bashrc" "$HOME/.bashrc"
    fi
    login_profile="$HOME/.bash_profile"
    for candidate in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
        if [[ -r $candidate ]]; then
            login_profile=$candidate
            break
        fi
    done
    if ! grep -Eq '^[[:space:]]*[^#].*\.bashrc' "$login_profile" 2>/dev/null; then
        backup_file "$login_profile"
        printf '\n%s\n' '[[ -r ~/.bashrc ]] && source ~/.bashrc' >> "$login_profile"
    fi
else
    link_file "$repo/.zshrc" "$HOME/.zshrc"
fi

if "$zsh_only"; then
    exit 0
fi

for package in git curl; do
    command -v "$package" >/dev/null || { printf '%s is required\n' "$package" >&2; exit 1; }
done

zinit_home="${XDG_DATA_HOME:-$HOME/.local/share}/zinit/zinit.git"
if [[ ! -d $zinit_home ]]; then
    bash -c "$(curl -fsSL https://raw.githubusercontent.com/zdharma-continuum/zinit/HEAD/scripts/install.sh)"
fi
if [[ ! -f $HOME/.vim/autoload/plug.vim ]]; then
    curl -fLo "$HOME/.vim/autoload/plug.vim" --create-dirs \
        https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

link_file "$repo/.p10k.zsh" "$HOME/.p10k.zsh"
if "$git_bash"; then
    link_file "$repo/.gitconfig_ese15" "$HOME/.gitconfig"
else
    link_file "$repo/.gitconfig" "$HOME/.gitconfig"
    mkdir -p "$HOME/bin"
    link_file "$repo/jhlee11-gc" "$HOME/bin/jhlee11-gc"
fi
link_file "$repo/.vimrc" "$HOME/.vimrc"
link_file "$repo/.ideavimrc" "$HOME/.ideavimrc"
mkdir -p "$HOME/.config/htop" "$HOME/bin"
link_file "$repo/htoprc" "$HOME/.config/htop/htoprc"
link_file "$repo/ese15-gc" "$HOME/bin/ese15-gc"
printf 'Installation complete\n'
