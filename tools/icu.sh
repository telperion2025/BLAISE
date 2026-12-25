#!/bin/bash
# icu.sh - make the tables in src/third_party/icu again, from the data of the
# pinned ICU:  tools/icu.sh [--check]
# With --check it only says whether they are still the same. Needs
# tools/setup.sh to have been run.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
S=upstream/icu-$ICU; D=${BLAISE_FPC:-$HOME/.blaise-fpc}; T=src/third_party/icu
mkdir -p "$S"
while read -r sum f; do
  o=$S/$(basename "$f")
  [ -f "$o" ] || curl -fsSL --retry 5 --retry-all-errors -o "$o" "https://raw.githubusercontent.com/unicode-org/icu/release-$ICU/icu4c/source/data/unidata/$f"
  echo "$sum  $o" | sha256sum -c --quiet
done <<'SUMS'
bccc5a5ca1baea3de767e8266d59ffa13ff99595bea37ca82415851386f57dbd ppucd.txt
a274f51047c087e5190792ec3a3bea9dff6dfd7155f61f88b2c476205f460c92 norm2/nfc.txt
e833f817eaefbb4949620c2f8a4510746eaa48f1ed239cb1d3893af2770dd035 norm2/uts46.txt
SUMS
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
"$D/ppcx64" -n -l- -vew -O2 "-Fu$D/units/x86_64-linux/*" "-FU$W" "-FE$W" tools/icutables.pas
mkdir "$W/new"
"$W/icutables" "$S" "$W/new"
if [ "$1" = --check ]; then
  for f in "$W"/new/*; do cmp "$f" "$T/$(basename "$f")"; done
  echo "The tables are what ICU $ICU gives."
else
  cp "$W"/new/* "$T/"
fi
