# Other people's work in BLAISE

BLAISE is a port of [Chromium](https://www.chromium.org/) 150.0.7871.323, and so a work derived from it. A file that is ported keeps the original's copyright notice and licence, says at its top which files it comes from, and gets a line here.

| File here | From Chromium | Licence |
| --- | --- | --- |
| `src/base/memory/base.memory.scoped_refptr.pas` | `base/memory/ref_counted.h`, `base/memory/scoped_refptr.h` | BSD, see `LICENSE` |
| `tests/scoped_refptr_unittest.pas` | `base/memory/ref_counted_unittest.cc` | BSD, see `LICENSE` |

Not every part of Chromium is under that licence. Parts of Blink are under the GNU LGPL 2 or later, and BoringSSL is under the Apache License 2.0. Look at the head of the file before porting it.

`tests/expected/` holds what Chromium makes of our own test pages. Chromium itself and the font Ahem are fetched for the comparison and are not part of BLAISE.

BLAISE is not made, endorsed or supported by the Chromium project or Google.
