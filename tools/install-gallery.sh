#!/bin/sh
# Install or reopen the BioFigure local gallery on macOS.
set -eu

repo=https://github.com/Woyekun-cell/BioFigure.git
dir="$HOME/Desktop/BioFigure"
launcher="$dir/Open BioFigure.command"

if ! command -v git >/dev/null 2>&1; then
    printf '%s\n' 'Install Git from https://git-scm.com/install/mac and try again.' >&2
    exit 1
fi
if [ ! -e "$dir/.git" ]; then
    git clone --depth 1 --filter=blob:none --sparse "$repo" "$dir"
fi
if [ ! -f "$dir/biofigure/bin/biofigure" ]; then
    if [ "$(git -C "$dir" remote get-url origin)" != "$repo" ]; then
        printf 'Check the existing folder at %s before continuing.\n' "$dir" >&2
        exit 1
    fi
    git -C "$dir" sparse-checkout set biofigure
fi
exec sh "$launcher"
