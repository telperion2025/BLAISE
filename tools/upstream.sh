#!/bin/bash
# upstream.sh - fetch files of the pinned Chromium, to port from or to look
# something up:  tools/upstream.sh base/memory/scoped_refptr.h ...
# They go in upstream/, which is not part of this repository.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
[ $# -gt 0 ] || { echo "usage: upstream.sh path-in-chromium ..." >&2; exit 1; }
for f; do
  o=upstream/$CHROMIUM/$f
  [ -f "$o" ] || curl -fsSL --retry 5 --retry-all-errors --create-dirs -o "$o" "https://raw.githubusercontent.com/chromium/chromium/$CHROMIUM/$f"
  echo "$o"
done
