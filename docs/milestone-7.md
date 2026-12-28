# Milestone 7: speed

It is reached when Speedometer gives twice the score of milestone 6. The plan asks for that on a Raspberry Pi 4. **Nobody has measured it on one yet**: all numbers here are from a PC, an Intel Xeon with 2.1 GHz and four cores that other programs share. Whatever is made for ARM has been tested, but only in QEMU and on GitHub's ARM Macs, where times say nothing about a Pi.

| Part | State |
| --- | --- |
| Speedometer 3.1 | 4.7, and 0.93 for milestone 6 on the same evening |
| JavaScript compiled at run time | done for x86-64 and ARM, after V8's Sparkplug, on all systems |
| Only what has changed is worked out again | done for styles, boxes, layouts and SVG |
| Only what can be seen is painted | done |
| Vector instructions | done with SSE2 and NEON for letters, pictures, colours, gradients, blurs and colour filters |
| Several cores | done for the tiles of a page, on all systems |

## Speedometer

It measures how long a page takes to react: a list of things to do in twelve different frameworks, news pages, editors and charts. The score is higher the shorter that is.

    tools/speedometer.py build/linux-x86_64/blaise

| Milliseconds, less is better | Milestone 6 | Now |
| --- | ---: | ---: |
| TodoMVC-JavaScript-ES6-Webpack-Complex-DOM | 3,935 | 573 |
| TodoMVC-WebComponents | 194 | 105 |
| TodoMVC-React-Complex-DOM | 2,485 | 201 |
| TodoMVC-React-Redux | 403 | 224 |
| TodoMVC-Backbone | 198 | 102 |
| TodoMVC-Angular-Complex-DOM | 1,990 | 160 |
| TodoMVC-Vue | 457 | 97 |
| TodoMVC-jQuery | 1,414 | 801 |
| TodoMVC-Preact-Complex-DOM | 1,232 | 54 |
| TodoMVC-Svelte-Complex-DOM | 1,962 | 53 |
| TodoMVC-Lit-Complex-DOM | 3,018 | 57 |
| NewsSite-Next | 20,967 | 435 |
| NewsSite-Nuxt | 19,995 | 406 |
| Editor-CodeMirror | 167 | 82 |
| Editor-TipTap | 558 | 297 |
| Charts-observable-plot | 448 | 230 |
| Charts-chartjs | 1,075 | 589 |
| React-Stockcharts-SVG | 1,226 | 552 |
| Perf-Dashboard | 3,257 | 653 |

Two rounds for milestone 6 and ten for now. The score changes by a few per cent from run to run, and by more when the computer is busy: another day gave 0.72 and about 5. Chromium 150 got 14.4 there, and 10.3 when its compilers were switched off.

The compiler for JavaScript is only a small part of that: without it the score is 4.3. Pages like these spend most of their time in styles, layout and the functions of the page, and most was won there.

## Machine code for JavaScript

`v8.baseline_compiler` takes the bytecode of a function and writes machine code for it, one bytecode after the other, as V8's Sparkplug does. It makes no assumptions that could turn out wrong. A function is compiled when it has been called often or has gone round a loop often. The code works on the same frames as the interpreter, so it can go back to it at any bytecode, for exceptions, generators and everything rare.

`v8.macro_assembler` has the few operations that this needs, once for x86-64 and once for ARM. Memory that holds code can either be written or be run, never both at once.

`BLAISE_JIT=0` leaves everything to the interpreter. `BLAISE_JIT=2` compiles every function at its first call, which is how the tests are run a second time.

## Less work after a change

- A box is taken over with all that is in it, and with its layout, if nothing has changed there. `BLAISE_CHECK_LAYOUT=1` compares every such layout with one made from the beginning.
- Elements with the same parent style and the same declarations share one computed style. Changes in shadow trees and slots reach only the elements that they can reach.
- A script that was compiled before is used again, also on another page.
- Text that was shaped a short time ago finds its glyphs again.
- Free Pascal calls general routines to prepare, copy and release records that hold texts or arrays. `tools/fpc.patch` lets it write that code directly where a record is small.

## Painting and drawing

Measured with `BLAISE_TIMES=5 page_picture` on 83 pages of the real web, in a window of 1600 by 1000 pixels:

| | Before | Now |
| --- | ---: | ---: |
| Finding out what is to be painted, on average | 7.3 ms | 0.5 ms |
| the longest page | 436 ms | 14 ms |
| Drawing it, on average | 7.1 ms | 2.2 ms |

All 96 pictures, those of 83 real pages and of our own test pages, are the same to the pixel as before. "Now" is with four cores; with one, drawing takes 2.8 ms. Both columns include 1.3 ms for the memory of the window, which the browser itself needs only once.

- What lies far outside the window is skipped before it is made ready, not after.
- `skia.opts` and `skia.lanes` have the loops through which most pixels go, with the vector instructions that every 64-bit processor has: SSE2 and NEON. So they also run on a Mac Pro of 2008. Each loop is there in Pascal too, and a test compares the two bit by bit.
- The tiles of a page are drawn side by side, see "Threads" in [conventions.md](conventions.md). `BLAISE_CORES` says how many cores may be used. A page with little on it gains nothing, as putting the tiles together is still done by one.
- Tiles use the memory of those that are gone.

Threads on Linux are made with the calls of the kernel alone, in `blaise.threads`, because Free Pascal's own need the C library and BLAISE does without.

## GIOCONDA

BLAISE asked GIOCONDA for the size of the memory with 32 bits, and newer versions only answer with 64. So it did not know that a machine is small, and used as much for its stores as on a large one. That is mended. The tests for pages, threads, tiles and vector instructions pass there on both processors, with four cores.

## Known gaps

- Nothing has been measured on a Raspberry Pi, see above.
- There is only the first of V8's four compilers. The others look at what kinds of values a function really gets, which is worth most in long calculations.
- Styles, layout and scripts use one core.
- A page whose pictures are seen for the first time has them decoded by one core.
- While this was being worked on, Perf-Dashboard in Speedometer ended the browser a few times, for a reason that was not found. 120 rounds with the finished version went through.
