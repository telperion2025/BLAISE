#!/bin/bash
# setup.sh - build the pinned Free Pascal, once: a compiler for 64-bit Intel
# and a cross compiler for 64-bit ARM, both for Linux. They go in
# ~/.blaise-fpc (or $BLAISE_FPC). tools/fpc.patch says what is changed in it.
# First install, on Debian or Ubuntu:
#   apt install fpc binutils binutils-aarch64-linux-gnu make curl patch qemu-user-static
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
D=${BLAISE_FPC:-$HOME/.blaise-fpc}
PATCH=$PWD/tools/fpc.patch
# the pinned version and the sum of the patch: if one of them changes, the compiler is built again
WANTED="$FPC_COMMIT $(sha256sum < "$PATCH" | cut -c1-16)"
if [ "$(cat "$D/commit" 2>/dev/null)" = "$WANTED" ]; then echo "Free Pascal is there already: $D"; exit 0; fi
# Free Pascal is written in Pascal, so it takes one to build one
command -v ppcx64 >/dev/null || { echo "setup.sh: a released Free Pascal is needed to begin with (apt install fpc)" >&2; exit 1; }
# all is built in a folder of its own, which goes away in the end, also after a mistake
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
# a step whose many lines are only shown, the last 30, if it fails
run() { echo "$1 ..."; shift; "$@" >"$W/log" 2>&1 || { tail -30 "$W/log" >&2; exit 1; }; }

echo "Fetching Free Pascal ..."
curl -fsSL --retry 5 "https://gitlab.com/freepascal.org/fpc/source/-/archive/$FPC_COMMIT/fpc.tar.gz" | tar xz -C "$W" --strip-components=1
patch -s -p1 -d "$W" < "$PATCH"
cd "$W"
# first with the released one, which may be older than the makefiles want
run "Building the compiler for Intel" make all FPC="$(command -v ppcx64)" OVERRIDEVERSIONCHECK=1
# from here on with the new one
run "Installing it" make install INSTALL_PREFIX="$W/inst" FPC="$W/compiler/ppcx64"
run "Building the one for ARM" make crossinstall OS_TARGET=linux CPU_TARGET=aarch64 BINUTILSPREFIX=aarch64-linux-gnu- \
  INSTALL_PREFIX="$W/inst" FPC="$(ls "$W"/inst/lib/fpc/3*/ppcx64)" OVERRIDEVERSIONCHECK=1
# only now, as all of it has worked, the old one goes
rm -rf "$D"
mkdir -p "$D"
cp -r "$W"/inst/lib/fpc/3*/. "$D/"
# last, so that an installation that was broken off does not count
echo "$WANTED" > "$D/commit"
echo "Ready: ./build.sh"
