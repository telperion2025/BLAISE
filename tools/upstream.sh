#!/bin/bash
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# upstream.sh - fetch files of the pinned Chromium, to port from or to look
# something up:  tools/upstream.sh base/memory/scoped_refptr.h ...
# Those of V8 begin with v8/, those of BoringSSL with
# third_party/boringssl/src/, and those of QUICHE with
# net/third_party/quiche/src/.
# They go in upstream/, which is not part of this repository.
set -eo pipefail
cd "$(dirname "$0")/.."
. ./versions.sh
[ $# -gt 0 ] || { echo "usage: upstream.sh path-in-chromium ..." >&2; exit 1; }
for f; do
  o=upstream/$CHROMIUM/$f
  # V8 has a repository of its own, with versions of its own
  case $f in
    third_party/boringssl/src/*)
      url=https://raw.githubusercontent.com/google/boringssl/$BORINGSSL/${f#third_party/boringssl/src/};;
    net/third_party/quiche/src/*)
      url=https://raw.githubusercontent.com/google/quiche/$QUICHE/${f#net/third_party/quiche/src/};;
    v8/*) url=https://raw.githubusercontent.com/v8/v8/$V8/${f#v8/};;
    *) url=https://raw.githubusercontent.com/chromium/chromium/$CHROMIUM/$f;;
  esac
  # a version never changes, so what is there already is good
  [ -f "$o" ] || curl -fsSL --retry 5 --retry-all-errors --create-dirs -o "$o" "$url"
  # the scripts that call this read here where the file is
  echo "$o"
done
