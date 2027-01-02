# BLAISE

A port of Chromium's browser engine to Pascal, to be compiled with Free Pascal. It is first of all a test: is Pascal still up to a program of this kind? If so, it becomes the browser of the operating system GIOCONDA. It is also to run on Linux, macOS and Windows.

There is no C or C++ in it, and it links to no library in those languages, except for the systems' own on macOS and Windows. Where the processor demands it there is a little assembly language.

There is a browser with tabs, history, downloads and a menu. **It is not safe enough for passwords or money yet**: each site has a process of its own without rights, but nobody from outside has looked at that, see `docs/milestone-8.md`. It speaks HTTP and TLS, reads HTML, CSS and pictures, and lays out and draws the page: 50 public sites load and can be read, on Linux and on GIOCONDA, and of 105 saved pages of open projects 101 look as in Chromium, to the pixel. Under that are the foundations: text in any language, numbers and time, web addresses, compression, and the queue of tasks that everything will run in. It runs JavaScript in V8's bytecode: 97% of the Test262 cases that V8 passes with its compilers switched off pass here. Scripts change the page: 84% of the web platform tests for HTML and 85% of those for DOM that Chromium passes pass here.

## What it is pinned to

| | Version | Why |
| --- | --- | --- |
| Chromium | 150.0.7871.323 | The one that is ported |
| Chromium for testing | 150.0.7871.124 | The nearest one that Google publishes as a program, to compare with |
| Free Pascal | 3.3.1, commit `0c256cb2` | The releases lack closures and vector instructions for ARM. `tools/fpc.patch` corrects some errors in its optimiser and makes small records with strings faster |
| ICU | 78.3 | The one in this Chromium. Our tables of characters are made from its data |
| WHATWG's Encoding Standard | commit `12e5ae95` | The character sets of web pages, as Chromium has them |

`versions.sh` says so to every script.

## Building it

On Debian or Ubuntu, with the packages named at the top of `tools/setup.sh`:

    tools/setup.sh                    # once: builds the compiler, which takes some minutes
    ./build.sh                        # the unit tests, for Linux on Intel
    build/linux-x86_64/unittests
    ./build.sh linux aarch64          # and on 64-bit ARM
    qemu-aarch64-static build/linux-aarch64/unittests

The browser itself, and what it needs to know, is in `docs/milestone-6.md`:

    ./build.sh linux x86_64 src/chrome/app/blaise.pas
    build/linux-x86_64/blaise https://nodejs.org

On Linux with 64-bit Intel there is a second way, which makes the browser half as fast again. The source is the same, and it is still Free Pascal that compiles it, but LLVM writes the code for the processor. It takes about ten minutes for each program, needs the packages that `tools/setup.sh` names for it, and the program then needs the C library of the system:

    tools/setup.sh llvm
    tools/train.sh                    # finds out what the browser does most; once is enough for a long time
    ./build.sh linux-llvm x86_64 src/chrome/app/blaise.pas
    build/linux-llvm-x86_64/blaise https://nodejs.org

For GIOCONDA, with its source built and its image made by its own scripts:

    export GIOCONDA=path/to/gioconda
    ./build.sh gioconda x86_64        # or aarch64, for the Raspberry Pi
    tests/gioconda.py x86_64          # runs them there, in QEMU

This needs a GIOCONDA that has Free Pascal 3.3.1.

To look at the original, or at what it does:

    tools/upstream.sh base/memory/scoped_refptr.h      # fetches that file of Chromium
    tools/reference.py                                 # has Chromium lay out and draw tests/pages
    tools/icu.sh                                       # makes the tables of characters again
    tools/harfbuzz.py                                  # makes the tables for shaping letters again
    tools/breaks.sh                                    # takes the rules for breaking lines and words again
    tools/encodings.sh                                 # makes the tables of character sets again
    tools/names.py                                     # makes the lists of HTML's and SVG's names again
    tools/css.py                                       # makes the lists of CSS's words and properties again
    tools/html5lib.py                                  # makes the tests for reading HTML again
    tools/v8.py                                        # makes V8's lists of words and messages again
    tools/parsing_tests.py                             # makes V8's tests for reading scripts again
    tools/keys.py                                      # makes the tables of keys again
    tools/bindings.py                                  # makes the tables of what scripts find in a page again
    tools/syntax.py build/linux-x86_64/print_ast       # compares how scripts are read with V8 itself
    tools/bytecode.py build/linux-x86_64/print_bytecode   # and what they are compiled to
    tools/wpt.py PROGRAM WPT_FOLDER REFERENCE.json     # runs web platform tests, and compares with Chromium

## Where things are

| Folder | What is there |
| --- | --- |
| `src/` | The port, in folders named as Chromium's are |
| `src/platform/` | All that depends on the system: the units `blaise.platform`, `blaise.window` and `blaise.processes`, once for each |
| `src/chrome/` | The browser around the pages: tabs, toolbar, menus |
| `tests/` | Unit tests, ported from Chromium's where it has them |
| `tests/pages`, `tests/expected` | Pages, and what Chromium 150 makes of them: a picture, and the place of every box |
| `tools/` | Fetching and building what is needed |
| `docs/conventions.md` | How C++ becomes Pascal here |
| `docs/milestone-2.md`, `docs/milestone-3.md`, `docs/milestone-4.md`, `docs/milestone-5.md`, `docs/milestone-6.md`, `docs/milestone-7.md`, `docs/milestone-8.md`, `docs/milestone-9.md` | What a milestone is made of, and how far it is |
| `docs/speed-10.md` | How Speedometer went from 5.7 to 10 |
| `licences/` | Those of other people's work, where it is not the same as ours |

## Milestones

| | What exists at the end |
| --- | --- |
| 0. Ground | Pinned versions, builds and tests on Linux and GIOCONDA, Chromium to compare with |
| 1. Foundations | base, url, compression, the needed part of ICU |
| 2. First picture | A saved page, drawn as Chromium draws it. **Here it is decided whether to go on** |
| 3. JavaScript | V8's parser, interpreter and memory management |
| 4. Live page | Scripts change the page |
| 5. Network | HTTP, TLS, cookies, cache |
| 6. Browser | Scrolling, forms, tabs; macOS and Windows |
| 7. Speed | JavaScript compiled at run time, vector instructions, several cores |
| 8. Isolation | Pages in processes of their own. An outside review is still to come, and until then: no passwords, no money |
| 9. Frames | Frames of other sites in processes of their own. After it came more speed: **this is where it is now** |

## Licence

BSD, as Chromium: see `LICENSE`. Some files from Blink are under the GNU LGPL instead, as they are there. `THIRD-PARTY.md` says what comes from where.
