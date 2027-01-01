# Speedometer 10: what is to be written

The score is 5.7 and should become 10, so everything has to take a bit more than half the time. The time is spread thinly (the busiest routine has under 3 %), so many parts have to change. The parts below stand alone and are to be written with Vibe. Everything else of steps 1 and 2 (keeping what was painted, redoing fewer styles, changes in Free Pascal) is being worked on in the branch `speed-10` itself.

## Rules for every part

- Begin at the branch `speed-10`. One branch for each part, `vibe-memory`, `vibe-blur` and so on, with small commits. Do not merge; say when it is ready. It is reviewed, measured and merged from here.
- Free Pascal 3.3.1, pure Pascal, no C. Read [conventions.md](../conventions.md) first. Mode `delphi`, lines of at most 120 characters, each unit begins with a comment that says where it is from and under which licence. Write extensive comments in plain full sentences.
- Touch only the files that the part names. If an interface has to change, ask first.
- What a page looks like, and what its scripts see, must not change at all. It may only be quicker.
- Programs are compiled with range and overflow checks. Hashes that are to run over stand between `{$push}{$Q-}{$R-}` and `{$pop}`. Integers in local records are not zero by themselves: use `X := Default(TRec)`.
- Never skip, weaken or delete a test.
- The code also runs on ARM with several cores, where the order of reads and writes between threads has to be asked for (`ReadBarrier`, `WriteBarrier`, or the `Interlocked` functions).

Checks, on Linux:

    tools/setup.sh
    ./build.sh linux x86_64 && build/linux-x86_64/unittests
    ./build.sh linux x86_64 tests/page_picture.pas && tools/pictures.py build/linux-x86_64/page_picture

GitHub does these on every push, on Linux for Intel and ARM, Windows and macOS. A part is ready when that is green, and when its new tests are in `tests/` and named in `tests/unittests.pas`.

## Part 1: small blocks of memory (`vibe-memory`)

Asking for and giving back memory takes about 4 % of the time in Free Pascal's manager, and more in what calls it.

New unit `src/base/allocator/base.allocator.small_blocks.pas`:

    { from now on blocks of up to 512 bytes come from here, and all others from the manager that was there before }
    procedure UseSmallBlocks;

- It is called once, as the first thing in `src/chrome/app/blaise.pas` and `tests/unittests.pas`, and sets a `TMemoryManager` whose every function works, also `ReallocMem`, `AllocMem` (zeroed), `MemSize` and freeing with a size.
- Classes of sizes in steps of 16 bytes. Blocks are aligned to 16 bytes. They are cut from pieces of 64 KB that are aligned to 64 KB and come from the old manager in larger portions.
- Blocks that were given out before `UseSmallBlocks` go back to the old manager. Whose a block is, is found with a table over the upper bits of its address, not by reading in front of it.
- Every thread has free lists of its own (`threadvar`). A block that another thread gives back goes onto a list of its piece with `InterlockedCompareExchangePointer`, and its owner takes that whole list when its own is empty.
- The quick way, for a free block of the own thread, takes no lock and calls nothing.
- Tests: a million random calls of all functions with the contents checked; four threads (`ForAll` in `base.threading.worker_pool`) that free each other's blocks; the limits 0, 1, 16, 17, 512, 513.

## Part 2: blurred shadows that are kept (`vibe-blur`)

The same shadow is blurred anew for every frame. File: `src/third_party/skia/skia.mask_blur.pas`.

- `DrawRRect` keeps the blurred masks of the last shapes: 32 of them, and at most 4 MB in all. The key is everything that the mask depends on: the size and the radii in pixels of the device, the part of the position behind the point, and the sigma.
- Tiles are drawn by several threads at once, so the store needs a lock, which is not held while blurring. A mask that one thread draws must not be thrown away by another: count its users.
- Masks that are cut to the clip before blurring are not kept, or are kept with the clip in the key.
- Tests: for 500 random shapes, sizes and sigmas the picture with and without the store is the same byte by byte, also with four threads.

## Part 3: the order of rules (`vibe-rules`)

Sorting the rules that match an element takes 2 %. File: `src/third_party/blink/renderer/core/css/blink.element_rule_collector.pas`, `SortAndTransferMatchedRules`.

- The comparison looks at five fields, two of them behind a pointer. When a rule is added, put what decides into two `QWord`s (layer, specificity, proximity turned round; sheet, position), so that a comparison is one or two comparisons of numbers. Make sure that every field fits, and fall back to the present way if one does not.
- Sort small entries of key and index, and not the whole records.
- If the rules are in order already, which one pass finds out, nothing is moved.
- Tests: 2,000 random lists, 0 to 600 rules long, give the same order as the present way, which stays in the test as the measure.

## Part 4: `querySelector` (`vibe-query`)

File: `src/third_party/blink/renderer/core/css/blink.selector_query.pas`, after `core/css/selector_query.cc` of Chromium 150.

- Quick ways for a lone `#id`, `.class`, `tag` and `[attribute]`, and for `#id` followed by something: begin at that element if exactly one has this id, and the root is in the document.
- Walk over the nodes without a call for each of them.
- Tests: 3,000 random trees and selectors give the same elements in the same order as matching every element, also with several elements of one id, in shadow trees, in fragments, and in pages in quirks mode.

## Order

Parts 2, 3 and 4 are small and a good beginning. Part 1 gains most and needs the most care.
