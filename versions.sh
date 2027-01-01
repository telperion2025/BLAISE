# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# versions.sh - what BLAISE is pinned to. Every script reads it from here.
# Changing one of these is a decision of its own: see docs/conventions.md.

# the Chromium that is being ported
CHROMIUM=150.0.7871.323
# the nearest build of it that Google publishes for testing, to compare with
REFERENCE=150.0.7871.124
# Free Pascal's development branch (3.3.1) at this commit
FPC_COMMIT=0c256cb2c669ef5d09ac2dd4cba2abaf4b1271ef
# the ICU that this Chromium has: Unicode 17.0.0
ICU=78.3
# the WHATWG's Encoding Standard, whose tables Chromium has, at this commit
WHATWG_ENCODING=12e5ae955f719d0cbb597547af9e1c68b28db923
# the HarfBuzz that this Chromium has
HARFBUZZ=d639197ed529b05c27f38ebaab365a621d5edad5
# the libwebp that this Chromium has
LIBWEBP=c00d83f6642e7838a12bb03bca94237f03cc2e00
# the BoringSSL that this Chromium has
BORINGSSL=3a9254f16eda7a4c5d2260039ff23456a0a34de4
# the QUICHE that this Chromium has, with HTTP/2 in it
QUICHE=997d654308b6a1a17435e472ef5190aecb12e3eb
# the V8 that this Chromium has: 15.0.245.98, and the build of it that Google publishes, to compare with
V8=d9b4f81cb6f4941a85d31b20f9646eb64a45e604
D8=15.0.245
# Test262, the tests of the JavaScript standard, at the commit that this V8 is tested with
TEST262=7e115f46ac64340827d505fa928ad436cb7ba5a6
# Speedometer 3.1, at the revision that this Chromium names in its DEPS file
SPEEDOMETER=1386415be8fef2f6b6bbdbe1828872471c5d802a
# the fonts that Chromium's own tests use, as its DEPS names them, and their SHA-256
TEST_FONTS=9c07d19d9c5ee1ff94f717e6fb17e0c8c354e6f9:f0e9628f9e43e3f3476cde06a1849058de460e0e037b7449ce0d42b9a73c37d5
# the zstd that this Chromium has
ZSTD=5233c58e6ca0b1c4c6b353ad79649191ed195bdc
