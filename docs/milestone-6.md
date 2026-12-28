# Milestone 6: the browser

A window that somebody can read the web in: scrolling, forms, tabs, history, on Linux, GIOCONDA, macOS and Windows. It is reached when a day of ordinary reading goes by on each system without a crash.

| Part | State |
| --- | --- |
| A window of the system, with mouse, keys and clipboard | done for the X Window System, GIOCONDA and Windows; written for macOS |
| The fonts of the system | done |
| Scrolling with the wheel, the keys and scroll bars | done, smoothly; 2,069 of the 2,165 checks in `css/cssom-view/` that Chromium passes |
| Tabs, the line with the address, history, pages for errors | done |
| Marking and copying text | done; 33,547 of the 33,899 checks in `selection/` that Chromium passes |
| Forms: lists, sliders, numbers, dates, colours, files | done; dates can be chosen from a calendar and typed field by field |
| Finding a word in the page | done: Control (on a Mac Command) and F. Capitals and accents do not matter |
| Menu of the right button, questions from pages, downloads | done |
| Writing into parts of a page that are not fields (`contenteditable`) | done for text: writing, Enter, deleting, lists, plain text from the clipboard |
| Undoing what was written, in fields and in such parts | done: Control and Z, the menu and `execCommand` |
| Screens with small pixels, and pages shown larger or smaller | done: Control (on a Mac Command) with plus, minus and 0, or with the wheel |
| Animations and transitions, from style sheets and from scripts | done; 12,420 of the 13,060 checks in the 411 public test pages about them that Chromium passes |
| Windows | runs on Windows 2025 and in Wine, with all unit tests |
| macOS, from OS X 10.11 on | runs on GitHub's Macs, with all unit tests on both processors |
| A day of reading on each system | done by a program for 2.5 hours on Linux, in Wine and on GIOCONDA, see [below](#reading-for-hours). Nobody has read with it for a day yet, and on a Mac only the tests have run |

## Trying it

    ./build.sh linux x86_64 src/chrome/app/blaise.pas
    build/linux-x86_64/blaise https://nodejs.org

For Windows and macOS it is made on Linux too, without a computer that has them:

    tools/setup.sh windows macos
    ./build.sh windows x86_64 src/chrome/app/blaise.pas
    ./build.sh macos x86_64 src/chrome/app/blaise.pas
    ./build.sh macos aarch64 src/chrome/app/blaise.pas
    tools/macos/app.sh

The last line puts both programs for macOS into `BLAISE.app`, which the Finder starts. It has no signature by Apple, so a Mac asks before it opens it the first time.

GitHub does the same after each change, and then runs the tests and the browser on a Windows, an Intel Mac and an ARM Mac: `.github/workflows/other-systems.yml`. The finished programs hang on each run there.

| Variable | What it does |
| --- | --- |
| `BLAISE_FONTS` | One more folder with fonts, which is looked at first |
| `BLAISE_PROFILE` | Another folder for what is remembered, or `none` for a program that remembers nothing |
| `BLAISE_ROOTS` | A file with certificates that are trusted besides Chrome's, such as that of a proxy |
| `BLAISE_TIMES=1` | Writes how many microseconds each picture took, and how many tiles of it were drawn anew and kept |
| `BLAISE_MEMORY=1` | Writes how much memory is in use each time that unused objects have been thrown away; with 2, also which classes take the most of it, and with 3 all classes |
| `BLAISE_MACHINE` | For tests: how many megabytes of memory the computer is to have |
| `BLAISE_CHECK_STYLES=1` | For tests: after each change works out all styles twice, the short way and the full way, and writes down where they differ. Makes everything slower |

**It is not yet safe for passwords or money.** All pages run in one process, and nobody has examined the code from outside.

## One queue

There is one thread and one queue of tasks, `blink.event_loop`, and everything goes through it: scripts, what comes over the network, and what somebody does in the window. When the queue has nothing to do, the program waits for the network and the window at once, until the next task is due. So a program that nobody uses takes no time at all, which matters on a Raspberry Pi.

A picture is only drawn when something has changed, at most 60 times a second, and less often while a page that takes long to draw is still being read. What was drawn before is kept in tiles, and only those that have changed are drawn again: `base.content_hash` tells whether they have. Scrolling a page of nodejs.org takes about 20 ms, most of it for putting the tiles together.

When a script changes something, only the elements that the change can matter for get a new style. `blink.rule_feature_set` knows from the selectors of all rules how far a class, an id, an attribute or a state such as `:hover` can reach: not at all, to what is in the element, or also to its siblings. Elements that were asked for `:has()` remember it, and get a new style when something comes or goes that such a rule asks for. Rules that are new, and a few things such as a `<body>` that comes or goes, still give the whole page new styles. The boxes are always laid out anew. On Wikimedia Commons, where each letter in the search field makes scripts change the page some twenty times, a change takes about 1 ms instead of 150 ms for the styles and 40 ms for the layout after it.

## Animations

They should have come with milestone 4 and were forgotten there. Now there are `@keyframes`, transitions, and what scripts have for them: `element.animate()`, `getAnimations()`, the timeline of the document, promises and events.

`blink.animation` holds the clock of each animation and what it changes, after the standard for [Web Animations](https://drafts.csswg.org/web-animations-1/). `blink.css_animations` compares the styles before and after a change and starts what follows from it, `blink.interpolation` knows what lies between two values, and `blink.element_animation` is the side that scripts see.

For each frame there are two ways. A color, an opacity or a transform changes no box, so the value is written into the finished style, and only painting follows. For anything else, such as a width, the element gets a new style and the page a new layout. A page that takes long to paint gets fewer frames and never more than half of the time, and one in a tab that nobody sees gets one a second.

One thing of Free Pascal cost some time here: `Max(0, X)` with a `Double` picks the version for `Single`, because of the `0`, and seven digits are left. `Max(0.0, X)` does not.

Still missing: animations driven by scrolling (`animation-timeline`, `animation-range`), `@starting-style`, `computedStyleMap()`, and `<animate>` and its relatives in SVG.

## Scrolling

A turn of the wheel or a key does not jump: the page goes there in about a seventh of a second, along the curves of `cc.scroll_offset_animation_curve`, and a second turn on the way moves the end further. Pages can ask for the same with `behavior: "smooth"` or `scroll-behavior`. A touch pad that tells of single pixels is followed at once, as the fingers are smooth already. `blink.scroll_animator` keeps what is on its way, one picture after the other, and only then are `scrollend` and the promises of the methods settled.

`scrollIntoView()` follows the direction of the text, `scroll-margin` and `scroll-padding`, and goes on into the page around a frame if both are of the same origin. Boxes that fill themselves from their end, such as the window of a chat with `flex-direction: column-reverse`, are scrolled upwards from there.

## The text holds still

A picture that comes late, a font or an advertisement used to push down what somebody was just reading. Now the page is scrolled along, as in Chromium: before a page is laid out anew, the first thing that is to be seen is noted, and after that the page is scrolled by as much as that has moved. Of the 67 test pages for `css-scroll-anchoring` with something that passes in Chromium, all pass here.

The page also follows the caret now: with the keys and while writing in a field that is larger than the window, or in a box that scrolls. The tabulator key brings the next field or link into the window, and so does `focus()`.

## The window

`ui.platform_window` says what a window is, and the unit `blaise.window` makes one, once for each system.

On Linux it speaks with the X Window System itself, without its library: `x11.connection` writes and reads the bytes of the protocol. Wayland has XWayland for such programs. On GIOCONDA it speaks with the desktop through `/dev/window`.

Windows and macOS offer no such way in, so there it calls their own libraries: user32 and gdi32 on Windows, and Cocoa on macOS, for whose language, Objective-C, Free Pascal has words of its own. Both call the program for whatever happens. `blaise.window` only writes it down there, so that the browser can ask for it as on the other systems.

## Less to do for each picture

A window that shows something new sixty times a second has 16 ms for each picture, and a Raspberry Pi is several times slower than the computer that this is written on. Looking where the time went gave this:

- Tiles that are put down on whole pixels are copied, wherever they begin. That was only done from their corner, as in Skia.
- The bounds of each letter are kept. They were worked out from its outline each time that the page was painted.
- A scroll bar says exactly where it is. It said that it was somewhere in the window, so with each step of scrolling a dozen empty tiles were made for it.
- Each page counts for itself how often it was scrolled or marked. One count for all had the parts of the browser itself drawn again with each step.

Putting a scrolled page of text on the screen now takes 0.8 ms instead of 9.5, and a page with a small turning wheel needs 20 % of a core instead of 85 %.

## Two kinds of pixels

A pixel of a style sheet is not always one of the screen: on many it is four, and when somebody makes a page larger it is any number. The page is laid out in its own pixels and only drawn with more of them, so that letters and pictures are as sharp as the screen can show them: `blink.web_frame_widget` knows both numbers, and `blink.layer_drawing` draws each layer with as many pixels as it takes. Chromium instead lays pages out in the pixels of the screen. The difference is only seen with scales such as 1.25, where the edge of a box may lie within a pixel and is a little soft here.

Pages remember how large somebody wants them by their host, until the program ends.

## Waiting for two things

The program waits for the network and the window at once. On Linux and GIOCONDA the window is a file like a connection, and one call waits for both. Windows waits for windows and for bells, so each connection rings one. macOS waits for the window alone, but a file can wake it, and a `kqueue` is a file that stands for all connections.

## The oldest systems

BLAISE needs OS X 10.11, which runs on Macs from 2008 on, or macOS 11 on a Mac with an ARM processor, or Windows 10 of 2017. For Intel it uses no instructions that came after 2003.

macOS keeps the lowest 4 GB of the addresses for itself. The heap for scripts, whose references have 32 bits, therefore lies in 4 GB elsewhere, and each reference counts from their beginning. V8 does the same everywhere. `-dV8_CAGE_BASE` turns that on, on Linux too, where it can be tested.

## Memory

When somebody goes back, the page is there again at once and as it was, since the last six pages are kept whole, as in Chromium. If the program already has more than 512 MB, or an eighth of the computer's memory if that is less, each tab keeps only the last one.

Nothing else may hold a page that is gone. An object of a script knows all of the page that it was made in, so what `history.pushState()` stores is copied into global objects that belong to no page, and back when it is asked for. The queue of tasks does not hold the timers of a page, only the page itself does (`TTask.IsHeldElsewhere`): otherwise a page that had set a timer for an hour later would stay for that hour. And the list of failed promises that nobody has handled knows them only as long as a script does. `PageScriptTest.OldPageGoes` watches over both.

Unused objects are looked for between two tasks: when there are twice as many as after the last time, or when all memory together has grown by half, because a small object can own a large picture. A script can have at most a quarter of the computer's memory.

A single task can also leave a lot behind. The turns of a mouse wheel that wait while a slow page is laid out are therefore handled for ten milliseconds at a time. And a script that changes a page and asks for a size, a thousand times in a loop, has the page laid out a thousand times. While it runs, only old layouts are thrown away, as nothing else can be told from what variables in Pascal still hold. A page of 3,000 paragraphs that does this stays at 94 MB, and was at 2 GB before.

A computer with 1 GB, such as a Raspberry Pi 3, gets short of memory after half an hour of reading. After every search for unused objects `TBrowser.WatchMemory` therefore looks at how much is left in use:

- From a quarter of the computer's memory on, pages that nobody sees lose their boxes, styles and drawn pictures. These are most of what a page needs, and are made anew when somebody looks at it. A list with 36,000 elements goes from 205 MB to 24 MB.
- From two fifths on, the pages that were kept for going back go, and then the tabs that were not looked at for longest. They keep their title and are loaded again when they are selected. A page with a form that was sent, or that has something to lose, stays.
- From three fifths on, the page that is shown gives way to one that says that there is not enough memory. Without that the program would end with all that is in it.

That only helps between two tasks, so no single task may need too much. A long page is read in portions of a tenth of a second (`THTMLDocumentParser.PumpTokenizer`), as in Chromium. A layout is the hungriest of all: for its boxes, lines and fragments it takes about 10 KB for each element while it runs. So `TLayoutTreeBuilder` gets a limit, which `RoomForLayout` works out from what is free. If the page would go beyond it, the old layout goes first; if that is not enough, only the beginning of the page is shown, with a line at the end that says so. Scripts still see all elements. An example is https://repo.anaconda.com/pkgs/main/linux-64/ with more than a million elements.

The heap for scripts gives whole megabytes that nobody uses back to the system (`ReturnChunks` in `v8.heap`).

What can be made or fetched again has a store with a limit: drawn tiles and answers of the network may take 64 MB each, but no more than a thirty-second part of the computer's memory (`RoomForStore`).

Between two such searches less may be added on a small computer than on a large one. `BLAISE_MACHINE=1000` lets a large computer behave as if it had 1,000 MB.

Where the objects of JavaScript lie in a cage, as on macOS, an address is only how far into it something is. The collector cannot tell a number on the stack from an address, so it keeps what a number points at. The cage was filled from the bottom, just where small numbers and the lower halves of the program's own addresses point. It now begins at 2 GB, as on the other systems, and one collection gives back what it took two or more for.

## Pictures that move

GIF, PNG and WebP files may hold many pictures with a time for each. `blink.image_decoder` puts them together, as many of them only hold the part that changes. A picture decides for itself which one it shows when it is painted, and tells the page when it wants to be painted next (`NotePictureWait` in `blink.image`). So one that nobody sees costs nothing. If a page takes long to paint, its pictures skip some steps, so that half of the time is left for all else. What each step has to look like was taken from Chromium's own decoder.

An SVG file that is used as a picture is a page of its own, and its style sheets may move things in it. It keeps its layout; if a step only changes how a shape is painted, turned or drawn along, nothing else in it is looked at. `<animate>` and its relatives are not there yet.

103 of 105 pages of real sites look the same as in Chromium, point for point, when they are stopped at the same time.

## Canvas

What a script draws on a `<canvas>` was only there for scripts at first, and the page left its place empty. Now it is painted like a picture that is another one after each change, however many lines the script draws in between. A page of 900 by 500 pixels that is drawn anew all the time comes to 58 pictures a second with half of one core. `tests/live_picture.pas` compares pages with their scripts with Chromium: `tools/pictures.py --scripts`.

## Real pages with their scripts

`tools/sites.py --scripts` loads the 105 real pages of `tests/sites.txt` in both browsers, gives each two seconds after loading and compares the pictures. 79 are equal in every pixel. Of the others:

- in three, sound or video players look different, as media cannot be played yet, and one has columns, which are not there yet;
- in three something moves all the time, so the moment decides, and in one a script scrolls a menu before Chromium has loaded its fonts and after BLAISE has;
- in one the test server gives another text for a missing file, and in three Chromium's mouse is somewhere else;
- in the rest, single letters or shades of colour differ by so little that nobody sees it.

Comparing them has shown two mistakes that the tests had not: the text did not hold still, and a transition shorter than the time between two frames began again and again.

## Reading for hours

A program reads as somebody would who has no patience: it opens an address every fifteen seconds, turns the wheel, clicks somewhere, goes back and forward, opens and closes tabs, marks text, writes, and makes the page larger. There are 46 sites of the web in its list, and the 105 real pages as files. It writes down the title of each page and how much memory the browser takes. All four ran at the same time:

| System | First run | Second run | Most memory, first and second |
| --- | --- | --- | --- |
| Linux | 61 minutes, 313 pages | 90 minutes, 460 pages | 1,929 MB, 1,265 MB |
| Linux, told that it has 1 GB | 61 minutes, 307 pages | 90 minutes, 450 pages | 948 MB, 630 MB |
| Windows, in Wine | 61 minutes, 304 pages | 90 minutes, 451 pages | 1,192 MB, 1,091 MB |
| GIOCONDA, in QEMU on a PC's processor | 60 minutes, 106 pages | 86 minutes, 149 pages | 615 MB, 649 MB |

There was no crash. Between the two runs it was corrected that old pages stayed (see [Memory](#memory)), which is why the second one needs less on Linux, though it went on for longer. On GIOCONDA it made no visible difference. On GIOCONDA it was only corrected afterwards that a key which is held closed one tab after the other. That had ended the second run four minutes early, as the last tab went. Now only the keys that go to another tab, or on to the next place that was found, go on while they are held, as in Chromium.

What this does not show: a real Windows, a Mac and a Raspberry Pi have not been read with, and a program does not notice when something looks wrong.

## Files of this computer

`file:///home/me/page.html` works in the line with the address, and so do `/home/me/page.html`, `~/page.html` and on Windows `C:\Users\me\page.html`. The program takes the name of a file or folder too: `blaise page.html`. A folder is shown as a list.

A page that is a file may show other files: pictures, scripts, style sheets, fonts, frames. Its scripts cannot read them, though. A page that somebody has saved from the web would otherwise be able to look through the whole computer and send away what it finds. Pages from the web cannot even show a file, and links to files do nothing there. All of that is as in Chromium. One thing is stricter: `file://server/share` leads nowhere on Windows either, since showing a picture from there could make the computer sign in at a foreign server.

## The browser's own parts are pages

The toolbar, lists of choices, menus and questions are small pages of HTML of their own, drawn by the same engine. They have no scripts; the browser listens to their events and changes them directly. So they look the same everywhere, and nothing of the system is needed for them. They stay within the window, as GIOCONDA gives a program only one.

A page that calls `alert()` waits within that call. Only the window and the network go on meanwhile, and no script of any page runs.

## What is remembered

Cookies that are meant to last, and what pages put into `localStorage`, are there again the next time, so somebody stays signed in. `chrome.profile` writes them half a minute after a change and when the program ends:

| System | Folder |
| --- | --- |
| Linux | `~/.config/blaise` |
| macOS | `~/Library/Application Support/BLAISE` |
| Windows | `%LOCALAPPDATA%\BLAISE` |
| GIOCONDA | `.blaise` in the folder of the person |

Others who use the computer cannot open that folder. The files in it are plain texts, though, while Chromium encrypts cookies with a key that the system keeps. A click with the right button on an empty place of a page has "Delete cookies and stored data".

A part of another site within a page gets a `localStorage` of its own for each site it is in, as in Chromium, so it cannot use it to follow somebody.

## Fonts

Each system names the folders it keeps fonts in, and `chrome.system_fonts` looks through them. Of each file it reads only the names and the list of characters, so 230 fonts with 150 MB take about 10 ms. For Arial, Times New Roman and Courier New, which many computers do not have, it takes the free fonts whose letters are as wide.

GIOCONDA only has fonts made of dots. There the fonts go into a folder `fonts` beside the program.

## A mistake that was published

From 7caf34f to 5675f9d the browser saved most pictures, scripts and style sheets of pages as downloads and did not show them. A request has a field that says whether the answer is for a file, and one function did not set it, so it held whatever was in the memory before. The unit tests did not see it, as their pages do not come over the network. A long run did, when the disk of its machine was full. The test `Downloads.OrdinaryRequests` watches over it now, and records of requests are always cleared first.

## What somebody might miss

- Text in search fields and the like is written letter by letter. Input methods for Chinese, Japanese and Korean are not there yet.
- There is no list of downloads, and one that broke off is not taken up again.
- There are no bookmarks, no list of visited pages, no settings, no printing and no private windows.
