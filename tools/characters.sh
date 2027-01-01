#!/bin/bash
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# characters.sh - make the table of blink.character again, from the pinned
# Chromium and the data of its ICU:  tools/characters.sh [--check]
# With --check it only says whether it is still the same. Needs
# tools/setup.sh to have been run.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
S=upstream/icu-$ICU; D=${BLAISE_FPC:-$HOME/.blaise-fpc}; P=third_party/blink/renderer/platform/text
# what is loaded stays there, so that the next run needs no network
mkdir -p "$S"
# one line for each file: the sum that it must have, and its name
while read -r sum f; do
  [ -f "$S/$f" ] || curl -fsSL --retry 5 --retry-all-errors -o "$S/$f" "https://raw.githubusercontent.com/unicode-org/icu/release-$ICU/icu4c/source/data/unidata/$f"
  echo "$sum  $S/$f" | sha256sum -c --quiet
done <<'SUMS'
12cc8267dc33cbd11ed32bcf6fc5dc2ad9c7a77bae1bdfba2f41b1b9b3ead8dd emoji-sequences.txt
5b25441daed2322b068c5e70cda522946a4f0274df864445a1965a92e5fc5cad emoji-zwj-sequences.txt
SUMS
# the two files of Chromium with the ranges of characters
tools/upstream.sh $P/character_property_data.h $P/character_variation_sequences.cc >/dev/null
# all is done in a folder of its own, which goes away in the end, also after a mistake
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
UNITS=-Fusrc/platform/linux
# the compiler wants every folder with units by its name
for d in $(find src -type d -not -path 'src/platform*' | sort); do UNITS="$UNITS -Fu$d -Fi$d"; done
# the program that makes the table; built only here
"$D/ppcx64" -n -l- -vew -O2 "-Fu$D/units/x86_64-linux/*" $UNITS "-FU$W" "-FE$W" tools/characterdata.pas
mkdir "$W/new"
"$W/characterdata" "upstream/$CHROMIUM/$P/character_property_data.h" \
  "upstream/$CHROMIUM/$P/character_variation_sequences.cc" "$S/emoji-sequences.txt" "$S/emoji-zwj-sequences.txt" "$W/new"
# cmp ends the script if they differ
if [ "$1" = --check ]; then
  cmp "$W/new/blink.character_data.inc" "src/$P/blink.character_data.inc"
  echo "The table of characters is what Chromium $CHROMIUM gives."
else
  cp "$W/new/blink.character_data.inc" "src/$P/"
fi
