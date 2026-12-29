# Milestone 8: isolation

Each site has a process of its own, and that process has hardly any rights: it can open no file, reach no network, and start nothing. The plan asks for an outside review of this. **That has not taken place.** Until it has, do not type passwords into BLAISE, and do not handle money with it.

| Part | State |
| --- | --- |
| A process for the pages of each site | done on all systems |
| Its rights taken away before it sees anything from outside | done, by other means on each system, see below |
| The browser checks whatever a page process asks for | done |
| A page that crashes or hangs leaves the others alone | done |
| Tests that try to break out | done |
| A page of another site within a page | shares the process of the page around it, see "Known gaps" |
| Outside review | open |

## Why

A browser runs programs that strangers have written. If one of them finds a mistake in it, it can do whatever the browser can do. So the part that reads pages and runs their scripts is made to be able to do very little, and the part that can do much looks closely at everything that it is asked for. Chromium does the same, and calls it site isolation and sandboxing.

## Who does what

The browser has the window, the toolbar and menus, the network, cookies, everything that is stored, downloads, the clipboard and the files. A page process has Blink and V8, in the form that they have here, and draws the page into memory that both can see. The browser copies the picture into the window.

It is the same program, started a second time with `--page`. The units are:

| Unit | What it does |
| --- | --- |
| `blaise.processes` | Starts a process and takes its rights away. Once for each system, in `src/platform/` |
| `content.page_channel` | Sends messages both ways, without ever waiting |
| `content.page_messages` | What the messages are |
| `content.page_process` | A page process from beginning to end |
| `content.page_host` | What the browser does with the wishes of a page process |
| `content.child_process_security_policy` | Which of them are allowed |
| `content.web_contents` | A tab: which place in its history is in which process |
| `network.orb` | Answers that a page may ask for but must not have in its memory |

The browser never waits for a page process. A page process waits only for an answer that a script needs at once, such as `document.cookie` or `prompt`.

## Which site a process is for

A site is a scheme and the part of a host that somebody can register, such as `https://example.com`. When the first page arrives, the process belongs to its site, and that never changes. From then on:

- A page of another site is not given to it. The browser gives it to the process of that site, or starts one, and the old page rests until somebody goes back.
- It gets cookies and storage of its own site only, and no cookie that scripts must not see.
- What it wants from other sites it gets if they allow that, or if it is a picture, a script, a style or the like. Anything else is thrown away before it gets there, by the rules of Chromium's Opaque Response Blocking.
- If it says that one of its pages has an address of another site, or sends a message that Blink would never send, it is ended at once.
- It reads the clipboard only just after somebody has pasted, and writes to it only just after a key or a button was pressed.
- Files are read by the browser, and only those that somebody has chosen in its own list. Fonts are read by the browser as well.

Two tabs of the same site share a process. Up to three processes are kept whose pages can only be reached by going back. The others are ended, and their pages are loaded again when they are wanted.

## What each system takes away

| System | How | What is left |
| --- | --- | --- |
| Linux | A list of the calls that are allowed (seccomp), and no new rights | Memory, time, threads, and the channel to the browser |
| macOS from 10.11 | Apple's sandbox, with everything forbidden | The same |
| Windows 10 | A token that belongs to nobody, the lowest rank, and a job that allows no second process and no window | The part of Windows that draws windows can still be called |
| GIOCONDA | Limits for files and processes. If BLAISE is started by root, it becomes nobody and sees an empty folder instead of the disk | For an ordinary user the system has no means to forbid the rest: a few calls that concern the same user's own things remain |

If a system refuses to take the rights away, the page process ends before it has seen anything from outside.

For GIOCONDA one new call would close that gap: one with which a program gives up everything but reading and writing what it has open already.

## Tests

- `ProcessTest` starts a process, takes its rights away, and lets it try to read, list and write files, connect, listen, start programs and signal others.
- `WebContentsTest` goes through tabs with several sites, back and forward, cookies, storage, questions, new windows, crashes and pages that hang.
- `WebContentsTest.BreaksOut` puts a program in the place of the page process that says whatever it wants. It asks for the cookies, storage and pages of another site, for `/etc/passwd`, for the clipboard, tries to smuggle headers, and lies about its address. It gets nothing, or is ended.
- About 177,000 messages with random contents were sent to the browser, in 1,124 rounds. None of them ended it.

All unit tests, with these, pass on Linux, on Windows Server 2025, on an Intel Mac and on an ARM Mac. On GIOCONDA the tests of processes and tabs pass on both processors, in QEMU. Each of 1,439 files of the web platform tests ends as in milestone 7, and all 13 pictures are still as in Chromium. The browser itself was used by hand on Linux, in Wine and on GIOCONDA's desktop.

## What it costs

Speedometer 3.1 gives 5.1 and 5.3 now, and 5.5 and 5.6 for milestone 7, on the same computer within the same quarter of an hour. A page process takes 25 MB for a small page and 90 MB for nodejs.org. It is there after 60 ms on Linux and 0.1 seconds on GIOCONDA for ARM in QEMU. On GIOCONDA for PCs it takes two to five seconds in QEMU, and nine if three are started at once, because there the system itself needs that long to start a large program.

## Known gaps

- **A page within a page (`<iframe>`) is in the process of the page around it**, also if it is of another site. A bad page that has taken over its process could read what is in such a frame. Its server gets no cookies then that are only for its own pages, which is what most sites use, and it can forbid to be shown there. Chromium has separate processes for these too.
- Windows that have opened each other cannot send messages (`postMessage`) once one of them has gone to another site.
- `window.name` is not carried to another site.
- All files of the computer are one site. A page that is opened from the disk could read others if it took over its process.
- Whether a page lets itself be shown within others is only compared with the outermost page, not with those between.
- On Windows the part of the system that draws windows can still be called. Chromium forbids that too.
- `location.replace` to another site also takes away the entries after the present one in the history.
