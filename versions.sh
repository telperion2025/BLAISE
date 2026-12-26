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
