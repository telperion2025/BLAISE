#!/bin/bash
# setup.sh - build the pinned Free Pascal, once: a compiler for 64-bit Intel
# and a cross compiler for 64-bit ARM, both for Linux. They go in
# ~/.blaise-fpc (or $BLAISE_FPC). tools/fpc.patch says what is changed in it.
# Other systems are named behind it: tools/setup.sh windows macos llvm
# The compiler can write programs for Windows by itself; it only lacks its own library for it. For macOS it also needs
# an assembler and a linker, which are those of LLVM: apt install clang lld llvm
# "llvm" builds a second compiler, which hands its work to LLVM: programs for Linux on 64-bit Intel get much faster, but
# take ten minutes to compile. What is ported stays Pascal, and the ordinary compiler does not need it:
# apt install clang-18 lld-18 llvm-18 libclang-rt-18-dev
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
  case $other in windows|macos|llvm) ;; *) echo "setup.sh: windows, macos or llvm?" >&2; exit 1 ;; esac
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
    llvm)
      # a copy of the source, so that nothing of the two compilers gets mixed up
      V=$W/llvm L=$W/inst-llvm P="$(ls "$W"/inst/lib/fpc/3*/ppcx64)"
      mkdir -p "$V" "$L/rtl" "$L/packages"
      cp -r "$W/compiler" "$W/rtl" "$W/packages" "$V/"
      find "$V" \( -name '*.ppu' -o -name '*.o' \) -delete
      rm -f "$V/compiler/ppcx64"
      run "Building the compiler for LLVM" make -C "$V/compiler" ppcx64 LLVM=1 NOWERROR=1 ALLOW_WARNINGS=1 FPC="$P" PP="$P" \
        OVERRIDEVERSIONCHECK=1 OPT="-n -O2 -Fu$(dirname "$P")/units/x86_64-linux/*"
      cp "$V/compiler/ppcx64" "$L/"
      # building the compiler leaves a library behind that was made in the ordinary way, and that must not be taken for
      # the one of LLVM
      rm -rf "$V/rtl/units"
      # -Clflto: LLVM gets to see the library together with the program, and can put the one into the other
      # -Ur: what is compiled is complete, and is not compiled again because a source seems to be newer
      FLAGS="-Ur -Clv18.0 -O3 -Clflto -XLL"
      run "Building its library" make -C "$V/rtl/linux" all LLVM=1 FPC="$L/ppcx64" PP="$L/ppcx64" OPT="$FLAGS"
      cp -r "$V"/rtl/units/x86_64-linux/. "$L/rtl/"
      # the lines in assembler that start a program speak of the C library, which is not there when LLVM looks at all
      # of it together. So this one is compiled in the ordinary way
      run "Building how programs start" "$L/ppcx64" -n -Ur -Clv18.0 -O3 "-Fu$L/rtl" "-Fi$V/rtl/linux/x86_64" "-Fi$V/rtl/inc" \
        "-Fi$V/rtl/x86_64" "-Fi$V/rtl/linux" "-FU$L/rtl" "$V/rtl/linux/si_c.pp"
      rm -f "$L/rtl/si_c.bc"
      # the few units of the packages that are used
      for unit in rtl-extra/src/unix/sockets.pp rtl-objpas/src/inc/strutils.pp fcl-base/src/contnrs.pp; do
        run "Building $unit" "$L/ppcx64" -n $FLAGS "-Fu$L/rtl" "-Fu$L/packages" "-FU$L/packages" \
          "-Fi$V/packages/rtl-extra/src/inc" "-Fi$V/packages/rtl-extra/src/linux" "-Fi$V/packages/rtl-extra/src/unix" \
          "-Fi$V/packages/rtl-objpas/src/inc" "$V/packages/$unit"
      done
      ;;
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
[ ! -d "$W/inst-llvm" ] || cp -r "$W/inst-llvm" "$D/llvm"
[ ! -d "$W/darwin" ] || cp -rP "$W/darwin" "$D/"
# last, so that an installation that was broken off does not count
echo "$OTHERS" > "$D/others"
echo "$WANTED" > "$D/commit"
echo "Ready: ./build.sh"
