#!/bin/bash
# bogo.sh - checks boringssl.ssl with BoringSSL's own test server, "BoGo", which can
# make every mistake there is:
#   tools/bogo.sh [folder with BoringSSL's source] [patterns of tests, as in 'ALPN*;*GREASE*']
# Without a folder, the commit that versions.sh names is fetched into build/bogo.
# It needs Go. tests/bogo.json lists the tests that are left out, and why; those with
# flags that tests/bogo_shim.pas does not know are passed over.
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
W=$PWD/build/bogo; S=${1:-$W/src}
mkdir -p "$W"
if [ ! -f "$S/go.mod" ]; then
  mkdir -p "$W/src"
  curl -fsSL --retry 4 "https://codeload.github.com/google/boringssl/tar.gz/$BORINGSSL" | tar xz -C "$W/src" --strip-components 1
fi
[ -f "$W/runner-$BORINGSSL" ] || (cd "$S/ssl/test/runner" && go test -c -o "$W/runner-$BORINGSSL" .)
./build.sh linux x86_64 tests/bogo_shim.pas
SHIM=$PWD/build/linux-x86_64/bogo_shim; CONFIG=$PWD/tests/bogo.json
cd "$S/ssl/test/runner"
"$W/runner-$BORINGSSL" -test.timeout 0 -shim-path "$SHIM" -shim-config "$CONFIG" -allow-unimplemented -pipe \
  -num-workers $((3 * $(nproc))) -test "${2:-}" > "$W/out.txt" 2>&1 || true
grep -a -A12 '^FAILED' "$W/out.txt" | head -200 || true
P=$(grep -ac '^PASSED' "$W/out.txt" || true); F=$(grep -ac '^FAILED' "$W/out.txt" || true)
echo "$P passed, $F failed, $(grep -ac '^UNIMPLEMENTED' "$W/out.txt" || true) are about something else"
[ "$F" = 0 ] && [ "$P" -gt 0 ]
