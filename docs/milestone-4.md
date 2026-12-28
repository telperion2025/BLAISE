# Milestone 4: live pages

Scripts change the page; there are events and timers. It is reached when at least 80% of the web platform tests for DOM and HTML that Chromium passes pass here.

| Tests | Files | Passed |
| --- | --- | --- |
| DOM | 1,080 | 85% |
| HTML, all but canvas | 4,107 | 84% |
| Canvas elements | 1,116 | 92% |

| Part | State |
| --- | --- |
| Tables of all interfaces, from Blink's own interface files | done: `tools/bindings.py` |
| One garbage collector for the objects of scripts and of the page | done |
| Nodes, elements, documents, events, observers, ranges, live lists, custom elements | done |
| Reading a page with scripts in it: `document.write`, `async`, `defer`, modules, import maps | done |
| Windows, frames, history, timers, messages between windows | done |
| Elements of HTML with members of their own: forms, links, tables, dialogs, popovers | done |
| Style sheets for scripts, also within shadow trees | done |
| The page laid out again when a script asks after a change; scrolling; media queries | done |
| Mouse, pen, touch, wheel, keys, focus | done |
| Files, blobs, what a form sends | done |
| Canvas, on the page and beside it | done, except films, wide colours and WebGL. It is painted in the page since milestone 6 |
| Fonts that scripts load | done |
| fetch, XMLHttpRequest, cookies, referrers | done, without streams |
| Workers | done, between the tasks of the page and not at the same time. No service workers |
| Films and sounds | say how long they are, play by the clock and tell the page about it. Nothing is decoded, so nothing is seen or heard |
| Frames: `iframe`, `embed`, `object`, sandboxes, loading when nearly seen, pop-up windows | done |
| Pages of other origins kept apart | done, within one program. There is no list of public suffixes |
| Pages kept for when somebody goes back | done |
| Drag and drop, dialogs of files | done |
| EventSource | done |
| WebSocket | the objects are there; connections came with [milestone 5](milestone-5.md) |
| Selections (`getSelection`) | to come |

## What is known to be missing

- The parts that a page can restyle within `select`, `focusgroup`, `interestfor`, the Navigation API, `Element.animate`, trusted types and streams.
- Loading ahead of what the parser has reached (speculative parsing). Pages come out the same, but later.
- WebAssembly, service workers and `Intl`.
- Layout in several columns.

## How it is made

- `blink.idl_data.inc` holds what Blink's interface files say, as tables: 1,015 interfaces with 8,475 members, and for each whether pages, workers or both have it. Chromium has a program write C++ code from those files. Here `blink.v8_binding` reads the tables while it runs, turns the values of scripts into those a member wants, and calls a procedure `procedure(C: TCall)`. Members that nobody has written yet are not there for scripts either.
- An object of a script and the object of the page behind it live in two heaps, as in Chromium. Both are marked in one go.
- `TFrame` is a place for pages, `TDOMWindow` one page in it with its global object, and `TDocument` its tree.
- All that comes later goes through one queue of tasks, `blink.event_loop`. Its clock can jump ahead when there is nothing to do, so that tests don't wait.

## How it is compared

The real Chromium 150 runs the tests with the project's own runner, `wptrunner`, which writes what each part of a test gave. `tools/wpt.py` runs the same files in `tests/wpt.pas`, which has a small server inside, and compares. Only parts that Chromium passes count. A file counts by the share of its parts that pass, and the result is the average over the files, because a few files have thousands of parts.
