#!/bin/bash
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# setup.sh - build the pinned Free Pascal, once: a compiler for 64-bit Intel
# and a cross compiler for 64-bit ARM, both for Linux. They go in
# ~/.blaise-fpc (or $BLAISE_FPC). tools/fpc.patch says what is changed in it.
# Other systems are named behind it: tools/setup.sh windows macos
# The compiler can write programs for Windows by itself; it only lacks its own library for it. For macOS it also needs
# an assembler and a linker, which are those of LLVM: apt install clang lld llvm
# First install, on Debian or Ubuntu:
#   apt install fpc binutils binutils-aarch64-linux-gnu make curl patch qemu-user-static
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
D=${BLAISE_FPC:-$HOME/.blaise-fpc}
PATCH=$PWD/tools/fpc.patch
# the pinned version and the sum of the patch: if one of them changes, the compiler is built again
WANTED="$FPC_COMMIT $(sha256sum < "$PATCH" | cut -c1-16)"
for other in "$@"; do
  case $other in windows|macos) ;; *) echo "setup.sh: windows or macos?" >&2; exit 1 ;; esac
done
# those that are there already are built again too, if the compiler is
OTHERS=$(printf '%s\n' "$@" $(cat "$D/others" 2>/dev/null) | sort -u | xargs)
if [ "$(cat "$D/commit" 2>/dev/null)" = "$WANTED" ] && [ "$(cat "$D/others" 2>/dev/null)" = "$OTHERS" ]; then echo "Free Pascal is there already: $D"; exit 0; fi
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
# the libraries for the other systems: what the makefiles call the system and the processor, and what the names of the
# assembler and the linker begin with
library() {
  run "Building the library for $1 on $2" make crossinstall OS_TARGET=$1 CPU_TARGET=$2 BINUTILSPREFIX="$3" \
    INSTALL_PREFIX="$W/inst" FPC="$(ls "$W"/inst/lib/fpc/3*/ppcx64)" OVERRIDEVERSIONCHECK=1
}
for other in $OTHERS; do
  case $other in
    windows) library win64 x86_64 ;;
    macos)
      # the tools of LLVM know both processors, but the compiler wants each under a name of its own
      L=$(llvm-config --bindir 2>/dev/null || dirname "$(readlink -f "$(command -v clang)")")
      mkdir -p "$W/darwin"
      for a in x86_64 aarch64; do
        ln -s "$L/clang" "$W/darwin/$a-clang"
        # which of the four linkers it is, it sees by its name
        printf '#!/bin/sh\nexec "%s" "$@"\n' "$L/ld64.lld" > "$W/darwin/$a-ld"
        chmod +x "$W/darwin/$a-ld"
        ln -s "$L/llvm-ar" "$W/darwin/$a-ar"
        ln -s "$L/llvm-strip" "$W/darwin/$a-strip"
        library darwin $a "$W/darwin/$a-"
      done
      ;;
  esac
done
# only now, as all of it has worked, the old one goes
rm -rf "$D"
mkdir -p "$D"
cp -r "$W"/inst/lib/fpc/3*/. "$D/"
[ ! -d "$W/darwin" ] || cp -rP "$W/darwin" "$D/"
# last, so that an installation that was broken off does not count
echo "$OTHERS" > "$D/others"
echo "$WANTED" > "$D/commit"
echo "Ready: ./build.sh"
