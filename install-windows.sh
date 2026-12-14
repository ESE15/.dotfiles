#!/bin/bash
set -euo pipefail

case "$(uname -s)" in
    MINGW*|MSYS*)
        repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
        exec bash "$repo/install.sh" "$@"
        ;;
    *)
        printf 'Run this installer from Git Bash\n' >&2
        exit 1
        ;;
esac
