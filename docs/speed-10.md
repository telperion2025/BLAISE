# More speed: a Speedometer score of 10

| | Score |
| --- | --- |
| Before | 5.7 |
| Now, built with plain Free Pascal | 7.0 |
| Now, built with Free Pascal and LLVM | 10.3, 10.3 and 11.0 in three runs |
| Chromium 150 on the same computer | 14.4 |

All are scores of Speedometer 3.1 over ten rounds, measured with `tools/speedometer.py` on one computer in the cloud with four Intel cores. Its speed varies by about a tenth from one minute to the next, and with it the score. The runs with LLVM are the last three, one of them with a build from an hour before.

What the pages look like, and what scripts see, has not changed: the unit tests, the pictures and 1,439 files of the web platform tests give what they gave before.

## What made it faster

| What | Where |
| --- | --- |
| LLVM writes the machine code, after a training run has counted what is used most. It is an extra way to build: the source is the same, and plain Free Pascal still builds everything | `tools/train.sh`, the section on building in `README.md` |
| Fractions are calculated with SSE instead of the old x87 unit on Intel | `tools/fpc.patch` |
| Small blocks of memory have a manager of their own, which each thread can use without waiting for others. It starts with little memory and fetches the next free block ahead | `base.allocator.small_blocks` |
| Unused objects are looked for less often if the computer has much memory. With 1 GB, as on a Raspberry Pi 3, hardly anything changes | `blink.heap`, `blink.core_initializer` |
| Scripts remember the place of a property in more cases: names that are put together, symbols, `Object.assign`, spreading, `hasOwnProperty`, literals, typed arrays, and the place behind the end of an array | `v8.ic` |
| More of what scripts do stays in compiled code | `v8.interpreter`, the baseline compiler |
| After a small change fewer walks go over the whole page | `blink.page_layout` |
| `querySelector` asks fewer elements. Blurred shadows are kept | `blink.selector_query`, `skia.mask_blur` |
| Input fields of one type share a finished style. An event no longer makes its empty fields anew | `blink.style_resolver`, `blink.v8_binding` |
| The time is read without a system call on Linux | `blaise.platform` |

Blurred shadows, `querySelector` and the manager for small blocks were written by Mistral's Vibe from the descriptions in [speed-10/brief.md](speed-10/brief.md), and then reviewed, corrected and measured.

## What was tried and brought nothing

- Large pages of memory for the code of the program, and for all its data.
- Letting LLVM also learn which routine an indirect call mostly reaches (value profiling).

## What is left

The time is now spread thinly. Of the time that Speedometer measures, about a third is JavaScript that the page brought along, a sixth the functions that come with JavaScript, a seventh layout, and a tenth each the calls from scripts into the page and questions about places and sizes. The rest of the way to Chromium's 14.4 is mostly a second JavaScript compiler, one that makes better code for what runs often.

One web platform file, `css/cssom-view/MediaQueryListEvent.html`, gives different results from run to run. The commit before the last changes does the same. The cause has not been looked for yet.
