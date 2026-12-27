#!/bin/bash
# build.sh - compile one program of BLAISE:
#   ./build.sh [linux|gioconda] [x86_64|aarch64] [program.pas]
# Without a program: the tests. It ends up in build/<system>-<processor>/.
# For linux, tools/setup.sh first. For gioconda, GIOCONDA names the folder
# with Gioconda's source, built for that processor; GIOCONDA_FPC is where
# its own tools/setup.sh has put its compiler.
set -eo pipefail
cd "$(dirname "$0")"
OS=${1:-linux}; ARCH=${2:-x86_64}; PROG=${3:-tests/unittests.pas}
O=build/$OS-$ARCH; N=$(basename "$PROG" .pas)
# a program doesn't share its units with others: loading units that were compiled
# for another one can end in "Internal error"
U=$O/o/$N
mkdir -p "$U"
# it is compared with a build of Chromium whose Skia is slightly older: skia.scan says more
[ "$N" != page_picture ] || EXTRA=-dSK_LEGACY_ALPHA_RUNS
UNITS="-Fusrc/platform/$OS -Futests"
# the compiler wants every folder with units by its name
for d in $(find src -type d -not -path 'src/platform*' | sort); do UNITS="$UNITS -Fu$d -Fi$d"; done
case $ARCH in
  # the compiler for this processor, and what the names of its other tools begin with
  x86_64) PC=ppcx64; X=${CROSS_X86:-} ;;
  aarch64) PC=ppcrossa64; X=${CROSS_ARM:-aarch64-linux-gnu-} ;;
  *) echo "build.sh: x86_64 or aarch64?" >&2; exit 1 ;;
esac
case $OS in
  linux)
    D=${BLAISE_FPC:-$HOME/.blaise-fpc}
    [ -x "$D/$PC" ] || { echo "build.sh: run tools/setup.sh first" >&2; exit 1; }
    "$D/$PC" -n -l- -vew -vm6060 -O2 $EXTRA "-XP$X" "-Fu$D/units/$ARCH-linux/*" $UNITS "-FU$U" "-FE$O" "$PROG"
    ;;
  # there is no compiler for Gioconda itself: the one for Linux is told that it is not Linux
  gioconda)
    G=$(realpath "${GIOCONDA:?where is the source of Gioconda?}"); R=$G/build/$ARCH/rtl
    [ -f "$R/system.ppu" ] || { echo "build.sh: build Gioconda for $ARCH first" >&2; exit 1; }
    PC=${GIOCONDA_FPC:-$HOME/.gioconda-fpc}/bin/$PC
    # the lists for the linker from an earlier run
    rm -f "$U"/link*.res
    $PC -n -l- -vew -vm6060 -Tlinux -uLINUX -uUNIX -uHASUNIX -dGIOCONDA -O2 $EXTRA -Xd "-XP$X" -Cn "-Fu$R" $UNITS "-Fu$G/lib" "-Fi$G/sys" "-FU$U" "-FE$U" "$PROG"
    # Gioconda has a linker of its own, and one way for programs to start
    OBJS=$(sed -n '/^INPUT *(/,/^)/p' "$U"/link*.res | grep '\.o$' | grep -v 'prt0\|crti\|crtbegin\|crtend\|crtn' | awk '!seen[$0]++')
    fpc -v0 -O2 "-Fu$G/lib" "-Fi$G/lib" "-FU$O" "-FE$O" "$G/cmd/ld.pas" >/dev/null
    "$O/ld" -Map "$O/$N.map" -o "$O/$N" "$R/crt0.o" $OBJS
    ;;
  *) echo "build.sh: linux or gioconda?" >&2; exit 1 ;;
esac
# the scripts that call this read here where the program is
echo "$O/$N"
