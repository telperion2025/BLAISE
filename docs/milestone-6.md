# Milestone 6: the browser

A window that somebody can read the web in: scrolling, forms, tabs, history, on Linux, GIOCONDA, macOS and Windows. It is reached when a day of ordinary reading goes by on each system without a crash.

| Part | State |
| --- | --- |
| A window of the system, with mouse, keys and clipboard | done for the X Window System and GIOCONDA |
| The fonts of the system | done |
| Scrolling with the wheel, the keys and scroll bars | done |
| Tabs, the line with the address, history, pages for errors | done |
| Marking and copying text | done; 33,542 of the 33,899 checks in `selection/` that Chromium passes |
| Forms: lists, sliders, numbers, dates, colours, files | done; dates can be chosen but not typed |
| Menu of the right button, questions from pages, downloads | done |
| Writing into parts of a page that are not fields (`contenteditable`) | to do |
| macOS and Windows | to do |
| A day of reading on each system | to do |

## Trying it

    ./build.sh linux x86_64 src/chrome/app/blaise.pas
    build/linux-x86_64/blaise https://nodejs.org

| Variable | What it does |
| --- | --- |
| `BLAISE_FONTS` | One more folder with fonts, which is looked at first |
| `BLAISE_ROOTS` | A file with certificates that are trusted besides Chrome's, such as that of a proxy |
| `BLAISE_TIMES=1` | Writes how many microseconds each picture took, and how many tiles of it were drawn anew and kept |

**It is not yet safe for passwords or money.** All pages run in one process, and nobody has examined the code from outside.

## One queue

There is one thread and one queue of tasks, `blink.event_loop`, and everything goes through it: scripts, what comes over the network, and what somebody does in the window. When the queue has nothing to do, the program waits for the network and the window at once, until the next task is due. So a program that nobody uses takes no time at all, which matters on a Raspberry Pi.

A picture is only drawn when something has changed, at most 60 times a second, and less often while a page that takes long to draw is still being read. What was drawn before is kept in tiles, and only those that have changed are drawn again: `base.content_hash` tells whether they have. Scrolling a page of nodejs.org takes about 20 ms, most of it for putting the tiles together.

## The window

`ui.platform_window` says what a window is, and the unit `blaise.window` makes one, once for each system.

On Linux it speaks with the X Window System itself, without its library: `x11.connection` writes and reads the bytes of the protocol. Wayland has XWayland for such programs. On GIOCONDA it speaks with the desktop through `/dev/window`.

## The browser's own parts are pages

The toolbar, lists of choices, menus and questions are small pages of HTML of their own, drawn by the same engine. They have no scripts; the browser listens to their events and changes them directly. So they look the same everywhere, and nothing of the system is needed for them. They stay within the window, as GIOCONDA gives a program only one.

A page that calls `alert()` waits within that call. Only the window and the network go on meanwhile, and no script of any page runs.

## Fonts

Each system names the folders it keeps fonts in, and `chrome.system_fonts` looks through them. Of each file it reads only the names and the list of characters, so 230 fonts with 150 MB take about 10 ms. For Arial, Times New Roman and Courier New, which many computers do not have, it takes the free fonts whose letters are as wide.

GIOCONDA only has fonts made of dots. There the fonts go into a folder `fonts` beside the program.

## What somebody might miss

- Text in search fields and the like is written letter by letter. Dead keys and input methods for Chinese, Japanese and Korean are not there yet.
- Only one file can be chosen at a time, and downloads are written once all of a file is there.
- There are no bookmarks, no list of visited pages, no settings, no printing and no private windows. Cookies are gone when the program ends.
- What is marked is always white on blue, whatever `::selection` says.
