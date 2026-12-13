#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if git config --get core.hooksPath >/dev/null; then
    echo 'Existing custom hooks path. Integrate pre-push manually.' >&2
    exit 1
fi
dest="$(git rev-parse --git-path hooks)/pre-push"
if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ ! -L "$dest" ]] && cmp -s "$dest" pre-push && [[ -x "$dest" ]]; then exit 0; fi
    echo 'Refusing to replace an existing hook' >&2
    exit 1
fi
mkdir -p "$(dirname "$dest")"
install -m 755 pre-push "$dest"
echo 'Installed Token Pulse pre-push checks in this repository'
