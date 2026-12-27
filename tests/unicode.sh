#!/bin/bash
# unicode.sh - run Unicode's own test files for text from right to left and for
# breaking text:  tests/unicode.sh [x86_64|aarch64]
# They are those of ICU 78.3. Needs tools/setup.sh to have been run.
set -eo pipefail
cd "$(dirname "$0")/.."
# the folder upstream is not part of the repository
S=upstream/unicode-tests; ARCH=${1:-x86_64}
mkdir -p "$S"
# only what is not there yet is loaded, but the sums of all files are looked at
while read -r sum f; do
  [ -f "$S/$f" ] || curl -fsSL --retry 5 --retry-all-errors -o "$S/$f" "https://raw.githubusercontent.com/unicode-org/icu/release-78.3/icu4c/source/test/testdata/$f"
  echo "$sum  $S/$f" | sha256sum -c --quiet
done <<'SUMS'
43d471a2632385d49bf73fe724ac9506e153a74c005aa5ee1f18c1feb012a0ab BidiCharacterTest.txt
888bdfc8090652272d1f859cdb00ae659e2dc6c26740be61ef1d03998a687620 BidiTest.txt
e2d134d2c52919bace503ebb6a551c1855fe1a1faec18478c78fff254a1793ec GraphemeBreakTest.txt
e69884e0dde6a8724873f885d68c52dc14518abf9ae4ca9e2283b8773db3b752 LineBreakTest.txt
12cb47d028ded0c1cb8a28558f95479cbcd24559c46977015c82f3b50a1cc6e4 SentenceBreakTest.txt
1de23a75f37904abc7d206239ee8d34f8fdf0fb4ab32a7174dfbabbde25419b2 WordBreakTest.txt
SUMS
# the program is given the folder with the files; one for another processor runs in QEMU
./build.sh linux "$ARCH" tests/unicode_conformance.pas
RUN=
[ "$ARCH" = "$(uname -m)" ] || RUN=qemu-$ARCH-static
$RUN "build/linux-$ARCH/unicode_conformance" "$S"
