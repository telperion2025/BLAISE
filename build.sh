#!/bin/bash
# build.sh - compile one program of BLAISE:
#   ./build.sh [linux|linux-llvm|gioconda|windows|macos] [x86_64|aarch64] [program.pas]
# Without a program: the tests. It ends up in build/<system>-<processor>/.
# For linux, tools/setup.sh first; for windows, macos and llvm, name them behind it. For gioconda, GIOCONDA names the folder
# with Gioconda's source, built for that processor; GIOCONDA_FPC is where
# its own tools/setup.sh has put its compiler.
# linux-llvm is for 64-bit Intel: the same source, but LLVM writes the code for the processor. That takes ten minutes, and
# the browser is a good deal faster. tools/train.sh makes it faster still, and is best done before.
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
UNITS="-Fusrc/platform/${OS%-llvm} -Fisrc/platform/posix -Futests"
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
  linux-llvm)
    D=${BLAISE_FPC:-$HOME/.blaise-fpc}/llvm
    [ "$ARCH" = x86_64 ] || { echo "build.sh: linux-llvm is only for x86_64" >&2; exit 1; }
    [ -x "$D/$PC" ] || { echo "build.sh: run tools/setup.sh llvm first" >&2; exit 1; }
    BLAISE_CLANG_FLAGS=-Wno-unused-command-line-argument COUNTS=$PWD/$O/blaise.counts
    if [ "$BLAISE_COUNTS" = make ]; then
      # see tools/train.sh. The counters are in the file itself. Which routines are called through pointers isn't noted,
      # as that needs memory of its own
      O=$O/counting U=$O/o; mkdir -p "$U"
      BLAISE_CLANG_FLAGS="$BLAISE_CLANG_FLAGS -fprofile-generate -mllvm -runtime-counter-relocation -mllvm -disable-vp"
      EXTRA="$EXTRA -Fablaise_count -Fl$(clang -print-runtime-dir)"
      # a unit that is loaded before the program must have been compiled already
      export BLAISE_CLANG_FLAGS
      PATH=$PWD/tools/llvm:$PATH "$D/$PC" -n -l- -v0e -O3 -Clv18.0 -Clflto -XLL "-Fu$D/rtl" "-FU$U" tools/llvm/blaise_count.pas
    elif [ -f "$COUNTS" ]; then
      BLAISE_CLANG_FLAGS="$BLAISE_CLANG_FLAGS -fprofile-use=$COUNTS -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date"
    fi
    export BLAISE_CLANG_FLAGS
    # these are only called from routines in assembler, where LLVM doesn't see them, and would be left out
    for s in FILLXXXX_MORETHANTWOXMMS FILLXXXX_REPSTOS MOVE_REPMOVSF MOVE_REPMOVSB \
      'SIGNALTOALIGNEDHANDLEERRORADDRFRAME$LONGINT$POINTER$POINTER'; do EXTRA="$EXTRA -k-u -kSYSTEM_\$\$_$s"; done
    PATH=$PWD/tools/llvm:$PATH "$D/$PC" -n -l- -vew -vm6060 -O3 -Clv18.0 -Clflto -XLL $EXTRA "-Fu$D/rtl" "-Fu$D/packages" \
      "-Fl$(dirname "$(gcc -print-libgcc-file-name)")" $UNITS "-FU$U" "-FE$O" "$PROG"
    ;;
  windows)
    D=${BLAISE_FPC:-$HOME/.blaise-fpc}
    [ -d "$D/units/$ARCH-win64" ] || { echo "build.sh: run tools/setup.sh windows first" >&2; exit 1; }
    # the compiler has its own assembler and linker for it. 8 MB of stack, as on Linux
    "$D/$PC" -n -l- -vew -vm6060 -Twin64 -O2 $EXTRA -CX -XX -k--stack=8388608 "-Fu$D/units/$ARCH-win64/*" $UNITS "-FU$U" "-FE$O" "$PROG"
    N=$N.exe
    ;;
  macos)
    D=${BLAISE_FPC:-$HOME/.blaise-fpc}
    [ -d "$D/units/$ARCH-darwin" ] || { echo "build.sh: run tools/setup.sh macos first" >&2; exit 1; }
    # Its processors are called otherwise there. OS X 10.11 is the oldest system for Intel, and 11 the first for ARM
    case $ARCH in x86_64) M=x86_64 OLDEST=10.11 ;; aarch64) M=arm64 OLDEST=11.0 ;; esac
    # The lowest 4 GB are not for programs there, so the heap for scripts keeps 4 GB elsewhere. -Cs is the stack that
    # the system gives. The compiler would take it to be 256 KB on Intel, and then no script has any room
    rm -f "$U"/link*.res "$U"/symbol_order*.fpc
    "$D/$PC" -n -l- -vew -vm6060 -Tdarwin -WM$OLDEST -Cs8388608 -O2 -dV8_CAGE_BASE $EXTRA "-XP$D/darwin/$ARCH-" -Cn \
      "-Fu$D/units/$ARCH-darwin/*" $UNITS "-FU$U" "-FE$U" "$PROG"
    # Neither a Mac nor Apple's files are needed: the .tbd files only say that there are such libraries, and the names
    # in them are looked for when the program starts
    "$D/darwin/$ARCH-ld" -arch $M -platform_version macos $OLDEST $OLDEST -undefined dynamic_lookup -dead_strip \
      -order_file "$(ls -t "$U"/symbol_order*.fpc | head -1)" -filelist "$(ls -t "$U"/linkfiles*.res | head -1)" \
      -o "$O/$N" tools/macos/libSystem.tbd tools/macos/Cocoa.tbd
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
  *) echo "build.sh: linux, linux-llvm, gioconda, windows or macos?" >&2; exit 1 ;;
esac
# the scripts that call this read here where the program is
echo "$O/$N"
