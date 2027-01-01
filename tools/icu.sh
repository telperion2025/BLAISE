#!/bin/bash
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# icu.sh - make the tables in src/third_party/icu again, from the data of the
# pinned ICU:  tools/icu.sh [--check]
# With --check it only says whether they are still the same. Needs
# tools/setup.sh to have been run.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
S=upstream/icu-$ICU; D=${BLAISE_FPC:-$HOME/.blaise-fpc}; T=src/third_party/icu
# what is loaded stays there, so that the next run needs no network
mkdir -p "$S"
# one line for each file: the sum that it must have, and where it is in ICU's source
while read -r sum f; do
  o=$S/$(basename "$f")
  [ -f "$o" ] || curl -fsSL --retry 5 --retry-all-errors -o "$o" "https://raw.githubusercontent.com/unicode-org/icu/release-$ICU/icu4c/source/$f"
  echo "$sum  $o" | sha256sum -c --quiet
done <<'SUMS'
bccc5a5ca1baea3de767e8266d59ffa13ff99595bea37ca82415851386f57dbd data/unidata/ppucd.txt
a274f51047c087e5190792ec3a3bea9dff6dfd7155f61f88b2c476205f460c92 data/unidata/norm2/nfc.txt
e833f817eaefbb4949620c2f8a4510746eaa48f1ed239cb1d3893af2770dd035 data/unidata/norm2/uts46.txt
c588a09b872baa13c5367cf8f1ea0d5d26fff1e3302b040e847f6b7cb3f91198 data/unidata/norm2/nfkc.txt
911b76cdee1723f681fcee98994bc09b8f32a4b8f4d00461ad0bed810ec86cea common/unicode/uchar.h
12cc8267dc33cbd11ed32bcf6fc5dc2ad9c7a77bae1bdfba2f41b1b9b3ead8dd data/unidata/emoji-sequences.txt
5b25441daed2322b068c5e70cda522946a4f0274df864445a1965a92e5fc5cad data/unidata/emoji-zwj-sequences.txt
293adf40390583c1c5394d3dc1794ed1669e8356cdf292ca5eaac145a2a5d1e0 common/unicode/uscript.h
a356402c1124117ac8035008f75ea376631bfbdfa4abfa1dfd64659cc6662dd8 data/zone/en.txt
dc5006e80d740663584f8dd3e2a55be3dfd1019a74d3d7e9cf15cedd3a53d740 data/misc/metaZones.txt
38b441f390473e353502a3fbd98f46a479fe3aef77d78fb4eef502623db46039 data/misc/timezoneTypes.txt
726b7eecf58a39bc0c9b61ba1b140bbac0f1d3d08d0d89d9d0f26ca27ad0a6a8 data/misc/zoneinfo64.txt
7addd9b95977b860d540d29796a655b8fe7247a0fdf9641f6f759b5442041312 data/misc/windowsZones.txt
SUMS
# all is done in a folder of its own, which goes away in the end, also after a mistake
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
# the program that makes most of the tables; built only here
"$D/ppcx64" -n -l- -vew -O2 "-Fu$D/units/x86_64-linux/*" "-FU$W" "-FE$W" tools/icutables.pas
mkdir "$W/new"
"$W/icutables" "$S" "$W/new"
# those about time zones are made by a script of its own
python3 -I tools/timezones.py "$S" "$W/new"
# what Windows calls the zones belongs to the unit for Windows
place() { if [ "$(basename "$1")" = blaise.windows_zones.inc ]; then echo src/platform/windows; else echo "$T"; fi; }
# cmp ends the script at the first file that differs
if [ "$1" = --check ]; then
  for f in "$W"/new/*; do cmp "$f" "$(place "$f")/$(basename "$f")"; done
  echo "The tables are what ICU $ICU gives."
else
  for f in "$W"/new/*; do cp "$f" "$(place "$f")/"; done
fi
