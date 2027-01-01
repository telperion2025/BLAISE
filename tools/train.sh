#!/bin/bash
# train.sh - find out what the browser does most often, for ./build.sh linux-llvm
# It builds BLAISE with a counter for each branch of the program, lets it run Speedometer, and puts the counts into
# build/linux-llvm-x86_64/blaise.counts. build.sh gives them to LLVM, which then lays out and joins together what is used
# often, and keeps the rest small. Chrome's own releases are made like this. It takes about a quarter of an hour.
# Counts of an older version still help, as LLVM leaves out what does not fit any more. So it need not be done each time.
# It wants a screen, for instance: Xvfb :90 & DISPLAY=:90 tools/train.sh
set -eo pipefail
cd "$(dirname "$0")/.."
O=$PWD/build/linux-llvm-x86_64
mkdir -p "$O/counting/home"
echo "Building the version that counts ..."
BLAISE_COUNTS=make ./build.sh linux-llvm x86_64 src/chrome/app/blaise.pas > "$O/counting/log" 2>&1 || { tail -5 "$O/counting/log" >&2; exit 1; }
rm -f "$O"/counting/*.profraw
echo "Running Speedometer with it ..."
# each process has a file of its own (%p), which is kept up to date all the time (%c)
# with a profile of its own, not that of the person
HOME="$O/counting/home" LLVM_PROFILE_FILE="$O/counting/%p%c.profraw" python3 tools/speedometer.py --iterations 2 "$O/counting/blaise"
"$(command -v llvm-profdata || command -v llvm-profdata-18)" merge -sparse -o "$O/blaise.counts" "$O"/counting/*.profraw
echo "Ready: ./build.sh linux-llvm x86_64 src/chrome/app/blaise.pas"
