# Milestone 2: a saved page, drawn as Chromium draws it

It is reached when 100 chosen pages have their boxes in the same places as in Chromium, to the pixel, and look the same but for the smoothing of letters. Then it is decided whether to go on.

`tools/reference.py` has Chromium lay out and draw the pages in `tests/pages`; what comes of it is in `tests/expected`.

| Part | State |
| --- | --- |
| Strings, containers, names, memory | done |
| Reading HTML | done. Of the 1752 tests of the web-platform-tests 1742 pass, each with the text at once and one character at a time. The others are named in `tests/html5lib_unittest.pas`, with the reasons |
| Reading XML | done, but for the tree that is shown of a page without a style, XSLT, and entities from other files |
| Style sheets: reading them, and which rule wins | done, but for what is listed below. `tools/css_values.py`, `selector_matching.py` and `computed_styles.py` compare it with Chromium |
| Fonts and text | shaping, fallback fonts, spacing, breaking lines, the font of a style and the fonts that a page brings along (WOFF, WOFF2 and plain) are done, but for what is listed below |
| Layout: blocks, lines, flex, grid, tables | done, but for columns, ruby and what is as rare. `tools/layout.py` compares it with Chromium |
| Drawing | under way. Colours, gradients, borders, shadows, transforms, layers, text, pictures from files, masks, clip paths, SVG with its text and pictures that are SVG, pages within pages and controls with the look of the system, outlines and focus rings, and boxes that stick to a side are done, and so are filters. What there is to draw is sorted into layers, drawn in tiles and put together as Chromium's compositor does. `tools/shapes.py` and `tools/pictures.py` compare it with Chromium |
| From two pages to a hundred | under way. `tests/sites.txt` names 105 pages of open projects, and `tools/sites.py` fetches and compares them: 100 look as in Chromium, to the pixel, in a window of 1200 by 3000, and of 95 of these all boxes are in the same places, also further down. The others need columns, CFF2 outlines, controls for video and audio, and animation inside an SVG picture |

How the comparison is made:

- Chromium draws with the processor, on one thread, without scripts and with every tile whole, so that its pictures are the same each time. All is laid out once more before the picture is taken, as what arrives late can leave traces.
- Animations that never end are cancelled in Chromium. They come with milestone 4.
- `tests/page_picture.pas` is compiled with Skia's switch `SK_LEGACY_ALPHA_RUNS`. The build of Chromium that draws the reference, 150.0.7871.124, has a slightly older Skia than the source BLAISE is made from, 150.0.7871.323, and that switch is its way of adding up the edges of shapes. All else is compiled without it.

What reading HTML does not do yet:

- run scripts, or stop for them;
- make shadow trees of `<template shadowrootmode>`, or let `<template for>` change other elements;
- show the chosen option in `<selectedcontent>`.

What fonts and text do not do yet:

- take the named instances of variable fonts of the system, as "Black", from one file;
- read outlines in CFF and CFF2;
- use `@font-palette-values` and `@font-feature-values`;
- place coloured pictures of letters just as Chromium does.
