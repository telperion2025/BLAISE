# Milestone 9: frames of other sites, and more speed

| Part | State |
| --- | --- |
| A frame of another site has the process of its own site | done on all systems |
| Tests that try to break out of such a process | done |
| More speed | being worked on |
| Outside review | open, see [milestone-8.md](milestone-8.md) |

## Frames of other sites

A page can have another page in it, for a video, a map, an advertisement or a payment. Until now both were in the process of the page around it. So a bad page that had taken over its process could read what was in the frame. Now each frame is shown by the process of the site that its page is from, as in Chromium.

None of these processes knows what is in the others. Each has a stand-in for a frame that is elsewhere, and the browser does what goes from one to another:

| What | How |
| --- | --- |
| Which frames there are | Each process tells the browser about its own frames. The browser makes one tree of that, and gives each process the names and origins of the others, but no addresses (`content.frame_tree`) |
| Who shows a frame | The browser, by the address that the page has in the end. It also asks every page around the frame whether the server allows that (`X-Frame-Options`, `frame-ancestors`) |
| The picture | A process leaves a hole for the frame. The browser lays the pictures on each other, also if the frame is turned, rounded, see-through, or under something (`content.page_compositor`) |
| The mouse | The process around the frame says that something has happened in it. Where, the browser works out itself |
| The keyboard | Goes to the process whose frame has the focus. The tabulator goes into a frame and out of it again |
| The wheel | When a frame is at its end, the page around it scrolls on |
| `postMessage` and ports | Travel as bytes (`blink.serialized_value`). The browser puts the sender's origin to the test before it passes them on |
| Back and forward | The process of the outermost page has the list. For each step it knows who has shown it |
| Cookies and storage | What a site keeps within another one is kept apart from what it has at home |

If the process of a frame ends, the page around it stays, with an empty frame.

### Tests

- `WebContentsTest.Frames...` has frames of three sites within each other, sandboxes, pages that do not want to be framed, sizes, storage, the mouse in a frame that is scaled and partly covered, the wheel, the tabulator, lists, questions, messages, ports, history, reloading, and a process that ends.
- `WebContentsTest.BreaksOut` now also puts the program that says whatever it wants into the place of a frame's process. It claims the page around it and the frame beside it, draws over them, sends messages in their name or with bytes that mean nothing, asks for their storage, and lies about its own origin, its frames, its ports, its picture and its history. It gets nothing, or is ended, and the page and the other frame stay as they were.
- 1,000 rounds of random messages from such processes, up to 400 in each, did not end the browser.

### Known gaps

- `ImageData` and `ImageBitmap` cannot be sent to a window in another process.
- A port that was passed on from one process to a second and from there to a third no longer works when the second one ends.
- `beforeunload` is only asked, and a text only looked for, in the process of the outermost page.
- If a page in a frame hangs, the frame stands still and the page around it goes on. The browser says nothing about it, as it does for a whole page.
- `BroadcastChannel` stays within a process.
- There is no limit for the number of processes. A page with frames from twenty sites has twenty-one.
- Windows that have opened each other still cannot send messages once they are in different processes.
