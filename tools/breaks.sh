#!/bin/bash
# breaks.sh - take the rules and dictionaries for breaking text out of
# Chromium's own data again:  tools/breaks.sh [--check]
# With --check it only says whether they are still the same. Needs
# tools/setup.sh to have been run. Chromium's data is ICU's with changes: other
# rules for words, and shorter dictionaries for Khmer and Lao.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
D=${BLAISE_FPC:-$HOME/.blaise-fpc}; T=src/third_party/icu
F=$(dirname "$(tools/reference.py --browser)")/icudtl.dat
echo "bd8c145abdf3f8383276ce01dfa4ae48709bef9fef1c0711eb7c3fab4f6eb7c2  $F" | sha256sum -c --quiet
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
UNITS=-Fusrc/platform/linux
for d in $(find src -type d -not -path 'src/platform*' | sort); do UNITS="$UNITS -Fu$d -Fi$d"; done
"$D/ppcx64" -n -l- -vew -O2 "-Fu$D/units/x86_64-linux/*" $UNITS "-FU$W" "-FE$W" tools/breakdata.pas
mkdir "$W/new"
"$W/breakdata" "$F" "$W/new"
if [ "$1" = --check ]; then
  for f in "$W"/new/*; do cmp "$f" "$T/$(basename "$f")"; done
  echo "The rules and dictionaries are Chromium's."
else
  cp "$W"/new/* "$T/"
fi
