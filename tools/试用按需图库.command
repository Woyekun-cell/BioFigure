#!/bin/sh
# Temporary, separate profile for reviewing this worktree on macOS.
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"
export BIOFIGURE_PERSONAL_DB="$root/work/gallery-trial/trial.sqlite"
export BIOFIGURE_UPDATE_CHECK=0
unset BIOFIGURE_GALLERY_DIR
case "${1:-}" in
  --download-all|--index-only)
    exec python3 "$root/biofigure/bin/biofigure" gallery-sync "$1" ;;
  --help)
    echo "双击试用按需图库。终端可加 --index-only 更新索引，或加 --download-all 缓存所有图卡。"
    exit 0 ;;
  "") ;;
  *) echo '可选参数为 --download-all 或 --index-only' >&2; exit 2 ;;
esac
if python3 -c 'import sys, yaml, PIL; sys.exit(sys.version_info < (3, 10))' 2>/dev/null; then
    exec python3 "$root/biofigure/bin/biofigure" gallery-web --port 0 --open
fi
exec sh "$root/biofigure/bin/gallery-local" --port 0 --open
