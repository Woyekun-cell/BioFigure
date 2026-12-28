#!/bin/sh
# Run the batch's deployment verifier in its working directory, then install that release.
# Usage (after an authorized push): sh /path/to/tools/finish_gallery_release.sh ./site sh wait_pages.sh
set -eu
if [ "$#" -lt 2 ]; then
    echo 'Usage: finish_gallery_release.sh SITE VERIFY_COMMAND [ARGS...]' >&2
    exit 2
fi
project=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
site=$(CDPATH='' cd -- "$1" && pwd -P)
shift
"$@"
exec "$project/biofigure/bin/biofigure" gallery-sync --site "$site" --apply
