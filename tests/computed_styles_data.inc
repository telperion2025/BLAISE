{ Made by tools/computed_styles.py; do not edit. Pages, and what the computed values of their elements are in
  Chromium 150. All values are given for the first element. Then for each element follows an empty line and the values
  that are not as those of the first. The first is hidden, so nothing is laid out. }
  kPages: array[0..3] of TStyledPage = (
    { cascade }
    (Html: '<!DOCTYPE html>'#10'<style>'#10'@layer base, theme;'#10'@layer theme { p { color: teal; margin-left:' +
      ' 5px !important } #a { color: navy } }'#10'@layer base { p { color: maroon; margin-left: 7px !import' +
      'ant; padding: 1em } }'#10'p { font-size: 20px; line-height: 1.5 }'#10'p { color: revert-layer }'#10'.' +
      'big { font-size: 2em; margin: 1em 10%; border: thin solid }'#10'.big > * { font-size: larger; color:' +
      ' inherit; border: inherit }'#10'.vars { --size: 3px; --twice: calc(var(--size) * 2); --loop: var(--l' +
      'oop); --text: "a" "b" }'#10'.vars i { width: var(--twice); height: var(--none, 9px); top: var(--loop' +
      '); content: var(--text); margin: var(--size) auto }'#10'@property --length { syntax: "<length>"; inh' +
      'erits: false; initial-value: 4px }'#10'.typed { --length: 2em; font-size: 10px }'#10'.typed b { widt' +
      'h: var(--length) }'#10'@media (min-width: 700px) { em { letter-spacing: .1em } }'#10'@media (min-wid' +
      'th: 900px) { em { letter-spacing: 9px } }'#10'@media print { em { color: red } }'#10'@supports (disp' +
      'lay: grid) and (not (display: nothing)) { .grid { display: grid; gap: 1em 2px;'#10'  grid-template: ' +
      '"a b" 1fr "c c" minmax(10px, 2em) / 1fr 20% } }'#10'.grid > * { display: inline; float: left; place-' +
      'self: center end }'#10'@scope (.near) { u { color: green } }'#10'@scope (.far) { u { color: olive } ' +
      '}'#10'.zoom { zoom: 2; font-size: 10px; width: 10px; border: 1px dotted; line-height: 20px }'#10'.zo' +
      'om s { zoom: .5; width: 3em }'#10'.nest { color: gray; & q { color: silver; .deep & { color: gold } ' +
      '} @media screen { opacity: .5 } }'#10'.shift { position: absolute; float: right; display: inline; in' +
      'set: 1px auto 2% 3em }'#10'.wide { all: unset; margin-inline: 1px 2px }'#10'.rtl { direction: rtl; w' +
      'riting-mode: vertical-rl; margin-inline: 1px 2px; padding-block: 3px 4px; inline-size: 9px }'#10'.co' +
      'lors { color: rgb(1 2 3 / 50%); background: color-mix(in oklch, red, currentcolor); outline: auto;'#10 +
      '  border-color: hsl(120 50% 50%) currentcolor lab(50 20 30) transparent; border-style: solid }'#10'<' +
      '/style>'#10'<p>1<p id=a>2<p class=big><b>3</b><b style="border: 0">4</b></p>'#10'<div class=vars><i>' +
      '5</i></div><div class=typed><b>6</b></div><em>7</em>'#10'<div class=grid><a>8</a><a href=x>9</a></di' +
      'v>'#10'<div class=far><div class=near><u>10</u></div><u>11</u></div><div class=near><div class=far><' +
      'u>12</u></div></div>'#10'<div class=zoom><s>13</s></div><div class=deep><div class=nest><q>14</q></d' +
      'iv></div><div class=nest><q>15</q></div>'#10'<span class=shift>16</span><p class=wide>17</p><div cla' +
      'ss=rtl><p>18</p></div><div class=colors><hr></div>'#10;
    Styles: 'accent-color: auto'#10'align-content: normal'#10'align-items: normal'#10'align-self: auto'#10'alignm' +
      'ent-baseline: auto'#10'anchor-name: none'#10'anchor-scope: none'#10'animation-composition: replace'#10 +
      'animation-delay: 0s'#10'animation-direction: normal'#10'animation-duration: 0s'#10'animation-fill-mo' +
      'de: none'#10'animation-iteration-count: 1'#10'animation-name: none'#10'animation-play-state: running' +
      #10'animation-range-end: normal'#10'animation-range-start: normal'#10'animation-timeline: auto'#10'an' +
      'imation-timing-function: ease'#10'animation-trigger: none'#10'app-region: none'#10'appearance: none'#10 +
      'aspect-ratio: auto'#10'backdrop-filter: none'#10'backface-visibility: visible'#10'background-attachm' +
      'ent: scroll'#10'background-blend-mode: normal'#10'background-clip: border-box'#10'background-color: ' +
      'rgba(0, 0, 0, 0)'#10'background-image: none'#10'background-origin: padding-box'#10'background-positi' +
      'on: 0% 0%'#10'background-repeat: repeat'#10'background-size: auto'#10'baseline-shift: 0px'#10'baseli' +
      'ne-source: auto'#10'block-size: auto'#10'border-block-end-color: rgb(0, 0, 0)'#10'border-block-end-s' +
      'tyle: none'#10'border-block-end-width: 0px'#10'border-block-start-color: rgb(0, 0, 0)'#10'border-blo' +
      'ck-start-style: none'#10'border-block-start-width: 0px'#10'border-bottom-color: rgb(0, 0, 0)'#10'bor' +
      'der-bottom-left-radius: 0px'#10'border-bottom-right-radius: 0px'#10'border-bottom-style: none'#10'bo' +
      'rder-bottom-width: 0px'#10'border-collapse: separate'#10'border-end-end-radius: 0px'#10'border-end-s' +
      'tart-radius: 0px'#10'border-image-outset: 0'#10'border-image-repeat: stretch'#10'border-image-slice:' +
      ' 100%'#10'border-image-source: none'#10'border-image-width: 1'#10'border-inline-end-color: rgb(0, 0,' +
      ' 0)'#10'border-inline-end-style: none'#10'border-inline-end-width: 0px'#10'border-inline-start-color' +
      ': rgb(0, 0, 0)'#10'border-inline-start-style: none'#10'border-inline-start-width: 0px'#10'border-lef' +
      't-color: rgb(0, 0, 0)'#10'border-left-style: none'#10'border-left-width: 0px'#10'border-right-color:' +
      ' rgb(0, 0, 0)'#10'border-right-style: none'#10'border-right-width: 0px'#10'border-shape: none'#10'bo' +
      'rder-start-end-radius: 0px'#10'border-start-start-radius: 0px'#10'border-top-color: rgb(0, 0, 0)'#10 +
      'border-top-left-radius: 0px'#10'border-top-right-radius: 0px'#10'border-top-style: none'#10'border-t' +
      'op-width: 0px'#10'bottom: auto'#10'box-decoration-break: slice'#10'box-shadow: none'#10'box-sizing: ' +
      'content-box'#10'break-after: auto'#10'break-before: auto'#10'break-inside: auto'#10'buffered-renderi' +
      'ng: auto'#10'caption-side: top'#10'caret-animation: auto'#10'caret-color: rgb(0, 0, 0)'#10'caret-sha' +
      'pe: auto'#10'clear: none'#10'clip: auto'#10'clip-path: none'#10'clip-rule: nonzero'#10'color: rgb(0,' +
      ' 0, 0)'#10'color-interpolation: srgb'#10'color-interpolation-filters: linearrgb'#10'color-rendering:' +
      ' auto'#10'color-scheme: normal'#10'column-count: auto'#10'column-fill: balance'#10'column-gap: norma' +
      'l'#10'column-height: auto'#10'column-rule-break: normal'#10'column-rule-color: rgb(0, 0, 0)'#10'colu' +
      'mn-rule-inset-cap-end: 0px'#10'column-rule-inset-cap-start: 0px'#10'column-rule-inset-junction-end: ' +
      '0px'#10'column-rule-inset-junction-start: 0px'#10'column-rule-style: none'#10'column-rule-visibility' +
      '-items: normal'#10'column-rule-width: 3px'#10'column-span: none'#10'column-width: auto'#10'column-wr' +
      'ap: auto'#10'contain: none'#10'contain-intrinsic-block-size: none'#10'contain-intrinsic-height: none' +
      #10'contain-intrinsic-inline-size: none'#10'contain-intrinsic-size: none'#10'contain-intrinsic-width:' +
      ' none'#10'container-name: none'#10'container-type: normal'#10'content: normal'#10'content-visibility' +
      ': visible'#10'corner-bottom-left-shape: round'#10'corner-bottom-right-shape: round'#10'corner-end-en' +
      'd-shape: round'#10'corner-end-start-shape: round'#10'corner-start-end-shape: round'#10'corner-start-' +
      'start-shape: round'#10'corner-top-left-shape: round'#10'corner-top-right-shape: round'#10'counter-in' +
      'crement: none'#10'counter-reset: none'#10'counter-set: none'#10'cursor: auto'#10'cx: 0px'#10'cy: 0px' +
      #10'd: none'#10'direction: ltr'#10'display: none'#10'dominant-baseline: auto'#10'dynamic-range-limit:' +
      ' no-limit'#10'empty-cells: show'#10'field-sizing: fixed'#10'fill: rgb(0, 0, 0)'#10'fill-opacity: 1'#10 +
      'fill-rule: nonzero'#10'filter: none'#10'flex-basis: auto'#10'flex-direction: row'#10'flex-grow: 0'#10 +
      'flex-line-count: 1'#10'flex-shrink: 1'#10'flex-wrap: nowrap'#10'float: none'#10'flood-color: rgb(0, ' +
      '0, 0)'#10'flood-opacity: 1'#10'font-family: "Times New Roman"'#10'font-feature-settings: normal'#10'f' +
      'ont-kerning: auto'#10'font-language-override: normal'#10'font-optical-sizing: auto'#10'font-palette:' +
      ' normal'#10'font-size: 16px'#10'font-size-adjust: none'#10'font-stretch: 100%'#10'font-style: normal' +
      #10'font-synthesis-small-caps: auto'#10'font-synthesis-style: auto'#10'font-synthesis-weight: auto'#10 +
      'font-variant: normal'#10'font-variant-alternates: normal'#10'font-variant-caps: normal'#10'font-vari' +
      'ant-east-asian: normal'#10'font-variant-emoji: normal'#10'font-variant-ligatures: normal'#10'font-va' +
      'riant-numeric: normal'#10'font-variant-position: normal'#10'font-variation-settings: normal'#10'font' +
      '-weight: 400'#10'forced-color-adjust: auto'#10'grid-auto-columns: auto'#10'grid-auto-flow: row'#10'g' +
      'rid-auto-rows: auto'#10'grid-column-end: auto'#10'grid-column-start: auto'#10'grid-row-end: auto'#10 +
      'grid-row-start: auto'#10'grid-template-areas: none'#10'grid-template-columns: none'#10'grid-template' +
      '-rows: none'#10'height: auto'#10'hyphenate-character: auto'#10'hyphenate-limit-chars: auto'#10'hyphe' +
      'ns: manual'#10'image-orientation: from-image'#10'image-rendering: auto'#10'initial-letter: normal'#10 +
      'inline-size: auto'#10'inset-block-end: auto'#10'inset-block-start: auto'#10'inset-inline-end: auto'#10 +
      'inset-inline-start: auto'#10'interactivity: auto'#10'interest-delay-end: normal'#10'interest-delay-s' +
      'tart: normal'#10'interpolate-size: numeric-only'#10'isolation: auto'#10'justify-content: normal'#10'j' +
      'ustify-items: normal'#10'justify-self: auto'#10'left: auto'#10'letter-spacing: normal'#10'lighting-c' +
      'olor: rgb(255, 255, 255)'#10'line-break: auto'#10'line-height: normal'#10'list-style-image: none'#10 +
      'list-style-position: outside'#10'list-style-type: disc'#10'margin-block-end: 0px'#10'margin-block-st' +
      'art: 0px'#10'margin-bottom: 0px'#10'margin-inline-end: 0px'#10'margin-inline-start: 0px'#10'margin-l' +
      'eft: 0px'#10'margin-right: 0px'#10'margin-top: 0px'#10'marker-end: none'#10'marker-mid: none'#10'mar' +
      'ker-start: none'#10'mask-clip: border-box'#10'mask-composite: add'#10'mask-image: none'#10'mask-mode' +
      ': match-source'#10'mask-origin: border-box'#10'mask-position: 0% 0%'#10'mask-repeat: repeat'#10'mask' +
      '-size: auto'#10'mask-type: luminance'#10'math-depth: 0'#10'math-shift: normal'#10'math-style: normal' +
      #10'max-block-size: none'#10'max-height: none'#10'max-inline-size: none'#10'max-width: none'#10'min-b' +
      'lock-size: 0px'#10'min-height: 0px'#10'min-inline-size: 0px'#10'min-width: 0px'#10'mix-blend-mode: n' +
      'ormal'#10'object-fit: fill'#10'object-position: 50% 50%'#10'object-view-box: none'#10'offset-anchor:' +
      ' auto'#10'offset-distance: 0px'#10'offset-path: none'#10'offset-position: normal'#10'offset-rotate: ' +
      'auto 0deg'#10'opacity: 1'#10'order: 0'#10'orphans: 2'#10'outline-color: rgb(0, 0, 0)'#10'outline-off' +
      'set: 0px'#10'outline-style: none'#10'outline-width: 3px'#10'overflow-anchor: auto'#10'overflow-block' +
      ': visible'#10'overflow-clip-margin: 0px'#10'overflow-inline: visible'#10'overflow-wrap: normal'#10'o' +
      'verflow-x: visible'#10'overflow-y: visible'#10'overlay: none'#10'overscroll-behavior-block: auto'#10 +
      'overscroll-behavior-inline: auto'#10'overscroll-behavior-x: auto'#10'overscroll-behavior-y: auto'#10 +
      'padding-block-end: 0px'#10'padding-block-start: 0px'#10'padding-bottom: 0px'#10'padding-inline-end: ' +
      '0px'#10'padding-inline-start: 0px'#10'padding-left: 0px'#10'padding-right: 0px'#10'padding-top: 0px'#10 +
      'paint-order: normal'#10'perspective: none'#10'perspective-origin: 50% 50%'#10'pointer-events: auto'#10 +
      'position: static'#10'position-anchor: none'#10'position-area: none'#10'position-try-fallbacks: none'#10 +
      'position-try-order: normal'#10'position-visibility: anchors-visible'#10'print-color-adjust: economy'#10 +
      'quotes: auto'#10'r: 0px'#10'reading-flow: normal'#10'reading-order: 0'#10'resize: none'#10'right: au' +
      'to'#10'rotate: none'#10'row-gap: normal'#10'row-rule-break: normal'#10'row-rule-color: rgb(0, 0, 0)'#10 +
      'row-rule-inset-cap-end: 0px'#10'row-rule-inset-cap-start: 0px'#10'row-rule-inset-junction-end: 0px'#10 +
      'row-rule-inset-junction-start: 0px'#10'row-rule-style: none'#10'row-rule-visibility-items: normal'#10 +
      'row-rule-width: 3px'#10'ruby-align: space-around'#10'ruby-position: over'#10'rule-overlap: row-over-' +
      'column'#10'rx: auto'#10'ry: auto'#10'scale: none'#10'scroll-behavior: auto'#10'scroll-initial-target' +
      ': none'#10'scroll-margin-block-end: 0px'#10'scroll-margin-block-start: 0px'#10'scroll-margin-bottom:' +
      ' 0px'#10'scroll-margin-inline-end: 0px'#10'scroll-margin-inline-start: 0px'#10'scroll-margin-left: 0' +
      'px'#10'scroll-margin-right: 0px'#10'scroll-margin-top: 0px'#10'scroll-marker-group: none'#10'scroll-' +
      'padding-block-end: auto'#10'scroll-padding-block-start: auto'#10'scroll-padding-bottom: auto'#10'scr' +
      'oll-padding-inline-end: auto'#10'scroll-padding-inline-start: auto'#10'scroll-padding-left: auto'#10 +
      'scroll-padding-right: auto'#10'scroll-padding-top: auto'#10'scroll-snap-align: none'#10'scroll-snap-' +
      'stop: normal'#10'scroll-snap-type: none'#10'scroll-target-group: none'#10'scroll-timeline-axis: bloc' +
      'k'#10'scroll-timeline-name: none'#10'scrollbar-color: auto'#10'scrollbar-gutter: auto'#10'scrollbar-' +
      'width: auto'#10'shape-image-threshold: 0'#10'shape-margin: 0px'#10'shape-outside: none'#10'shape-ren' +
      'dering: auto'#10'speak: normal'#10'stop-color: rgb(0, 0, 0)'#10'stop-opacity: 1'#10'stroke: none'#10 +
      'stroke-dasharray: none'#10'stroke-dashoffset: 0px'#10'stroke-linecap: butt'#10'stroke-linejoin: mite' +
      'r'#10'stroke-miterlimit: 4'#10'stroke-opacity: 1'#10'stroke-width: 1px'#10'tab-size: 8'#10'table-lay' +
      'out: auto'#10'text-align: start'#10'text-align-last: auto'#10'text-anchor: start'#10'text-autospace:' +
      ' no-autospace'#10'text-box-edge: auto'#10'text-box-trim: none'#10'text-combine-upright: none'#10'tex' +
      't-decoration: none'#10'text-decoration-color: rgb(0, 0, 0)'#10'text-decoration-line: none'#10'text-d' +
      'ecoration-skip-ink: auto'#10'text-decoration-style: solid'#10'text-decoration-thickness: auto'#10'te' +
      'xt-emphasis-color: rgb(0, 0, 0)'#10'text-emphasis-position: over'#10'text-emphasis-style: none'#10't' +
      'ext-fit: none'#10'text-indent: 0px'#10'text-justify: auto'#10'text-orientation: mixed'#10'text-overf' +
      'low: clip'#10'text-rendering: auto'#10'text-shadow: none'#10'text-size-adjust: auto'#10'text-spacing' +
      '-trim: normal'#10'text-transform: none'#10'text-underline-offset: auto'#10'text-underline-position: ' +
      'auto'#10'text-wrap-mode: wrap'#10'text-wrap-style: auto'#10'timeline-scope: none'#10'timeline-trigge' +
      'r-activation-range-end: normal'#10'timeline-trigger-activation-range-start: normal'#10'timeline-trig' +
      'ger-active-range-end: auto'#10'timeline-trigger-active-range-start: auto'#10'timeline-trigger-name: ' +
      'none'#10'timeline-trigger-source: auto'#10'top: auto'#10'touch-action: auto'#10'transform: none'#10't' +
      'ransform-box: view-box'#10'transform-origin: 50% 50%'#10'transform-style: flat'#10'transition-behavi' +
      'or: normal'#10'transition-delay: 0s'#10'transition-duration: 0s'#10'transition-property: all'#10'tra' +
      'nsition-timing-function: ease'#10'translate: none'#10'trigger-scope: none'#10'unicode-bidi: normal'#10 +
      'user-select: auto'#10'vector-effect: none'#10'vertical-align: baseline'#10'view-timeline-axis: block' +
      #10'view-timeline-inset: auto'#10'view-timeline-name: none'#10'view-transition-class: none'#10'view-t' +
      'ransition-group: normal'#10'view-transition-name: root'#10'view-transition-scope: none'#10'visibilit' +
      'y: visible'#10'white-space-collapse: collapse'#10'widows: 2'#10'width: auto'#10'will-change: auto'#10 +
      'word-break: normal'#10'word-spacing: 0px'#10'writing-mode: horizontal-tb'#10'x: 0px'#10'y: 0px'#10'z' +
      '-index: auto'#10'zoom: 1'#10'-webkit-border-horizontal-spacing: 0px'#10'-webkit-border-image: none'#10 +
      '-webkit-border-vertical-spacing: 0px'#10'-webkit-box-align: stretch'#10'-webkit-box-decoration-break' +
      ': slice'#10'-webkit-box-direction: normal'#10'-webkit-box-flex: 0'#10'-webkit-box-ordinal-group: 1'#10 +
      '-webkit-box-orient: horizontal'#10'-webkit-box-pack: start'#10'-webkit-box-reflect: none'#10'-webkit' +
      '-font-smoothing: auto'#10'-webkit-line-break: auto'#10'-webkit-line-clamp: none'#10'-webkit-locale: ' +
      'auto'#10'-webkit-mask-box-image: none'#10'-webkit-mask-box-image-outset: 0'#10'-webkit-mask-box-imag' +
      'e-repeat: stretch'#10'-webkit-mask-box-image-slice: 0 fill'#10'-webkit-mask-box-image-source: none'#10 +
      '-webkit-mask-box-image-width: auto'#10'-webkit-mask-position-x: 0%'#10'-webkit-mask-position-y: 0%'#10 +
      '-webkit-rtl-ordering: logical'#10'-webkit-ruby-position: before'#10'-webkit-tap-highlight-color: rgb' +
      'a(0, 0, 0, 0.18)'#10'-webkit-text-combine: none'#10'-webkit-text-decorations-in-effect: none'#10'-we' +
      'bkit-text-fill-color: rgb(0, 0, 0)'#10'-webkit-text-orientation: vertical-right'#10'-webkit-text-sec' +
      'urity: none'#10'-webkit-text-stroke-color: rgb(0, 0, 0)'#10'-webkit-text-stroke-width: 0px'#10'-webk' +
      'it-user-drag: auto'#10'-webkit-user-modify: read-only'#10'-webkit-writing-mode: horizontal-tb'#10#10 +
      'view-transition-name: none'#10#10'view-transition-name: none'#10#10'display: block'#10'margin-block-' +
      'end: 8px'#10'margin-block-start: 8px'#10'margin-bottom: 8px'#10'margin-inline-end: 8px'#10'margin-in' +
      'line-start: 8px'#10'margin-left: 8px'#10'margin-right: 8px'#10'margin-top: 8px'#10'view-transition-n' +
      'ame: none'#10#10'border-block-end-color: rgb(0, 128, 128)'#10'border-block-start-color: rgb(0, 128, ' +
      '128)'#10'border-bottom-color: rgb(0, 128, 128)'#10'border-inline-end-color: rgb(0, 128, 128)'#10'bor' +
      'der-inline-start-color: rgb(0, 128, 128)'#10'border-left-color: rgb(0, 128, 128)'#10'border-right-co' +
      'lor: rgb(0, 128, 128)'#10'border-top-color: rgb(0, 128, 128)'#10'caret-color: rgb(0, 128, 128)'#10'c' +
      'olor: rgb(0, 128, 128)'#10'column-rule-color: rgb(0, 128, 128)'#10'display: block'#10'font-size: 20p' +
      'x'#10'line-height: 30px'#10'margin-block-end: 20px'#10'margin-block-start: 20px'#10'margin-bottom: 2' +
      '0px'#10'margin-inline-start: 7px'#10'margin-left: 7px'#10'margin-top: 20px'#10'outline-color: rgb(0,' +
      ' 128, 128)'#10'padding-block-end: 20px'#10'padding-block-start: 20px'#10'padding-bottom: 20px'#10'pa' +
      'dding-inline-end: 20px'#10'padding-inline-start: 20px'#10'padding-left: 20px'#10'padding-right: 20px' +
      #10'padding-top: 20px'#10'row-rule-color: rgb(0, 128, 128)'#10'text-decoration-color: rgb(0, 128, 128' +
      ')'#10'text-emphasis-color: rgb(0, 128, 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10'-webkit-text-fill-color: rgb(0, 128, 128)'#10'-webkit-text-stroke-color: rgb(0, 128, 128)'#10#10'b' +
      'order-block-end-color: rgb(0, 0, 128)'#10'border-block-start-color: rgb(0, 0, 128)'#10'border-bottom' +
      '-color: rgb(0, 0, 128)'#10'border-inline-end-color: rgb(0, 0, 128)'#10'border-inline-start-color: rg' +
      'b(0, 0, 128)'#10'border-left-color: rgb(0, 0, 128)'#10'border-right-color: rgb(0, 0, 128)'#10'border' +
      '-top-color: rgb(0, 0, 128)'#10'caret-color: rgb(0, 0, 128)'#10'color: rgb(0, 0, 128)'#10'column-rule' +
      '-color: rgb(0, 0, 128)'#10'display: block'#10'font-size: 20px'#10'line-height: 30px'#10'margin-block' +
      '-end: 20px'#10'margin-block-start: 20px'#10'margin-bottom: 20px'#10'margin-inline-start: 7px'#10'mar' +
      'gin-left: 7px'#10'margin-top: 20px'#10'outline-color: rgb(0, 0, 128)'#10'padding-block-end: 20px'#10 +
      'padding-block-start: 20px'#10'padding-bottom: 20px'#10'padding-inline-end: 20px'#10'padding-inline-s' +
      'tart: 20px'#10'padding-left: 20px'#10'padding-right: 20px'#10'padding-top: 20px'#10'row-rule-color: ' +
      'rgb(0, 0, 128)'#10'text-decoration-color: rgb(0, 0, 128)'#10'text-emphasis-color: rgb(0, 0, 128)'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(0, 0, 128)'#10 +
      '-webkit-text-stroke-color: rgb(0, 0, 128)'#10#10'border-block-end-color: rgb(0, 128, 128)'#10'border' +
      '-block-end-style: solid'#10'border-block-end-width: 1px'#10'border-block-start-color: rgb(0, 128, 12' +
      '8)'#10'border-block-start-style: solid'#10'border-block-start-width: 1px'#10'border-bottom-color: rg' +
      'b(0, 128, 128)'#10'border-bottom-style: solid'#10'border-bottom-width: 1px'#10'border-inline-end-col' +
      'or: rgb(0, 128, 128)'#10'border-inline-end-style: solid'#10'border-inline-end-width: 1px'#10'border-' +
      'inline-start-color: rgb(0, 128, 128)'#10'border-inline-start-style: solid'#10'border-inline-start-wi' +
      'dth: 1px'#10'border-left-color: rgb(0, 128, 128)'#10'border-left-style: solid'#10'border-left-width:' +
      ' 1px'#10'border-right-color: rgb(0, 128, 128)'#10'border-right-style: solid'#10'border-right-width: ' +
      '1px'#10'border-top-color: rgb(0, 128, 128)'#10'border-top-style: solid'#10'border-top-width: 1px'#10 +
      'caret-color: rgb(0, 128, 128)'#10'color: rgb(0, 128, 128)'#10'column-rule-color: rgb(0, 128, 128)'#10 +
      'display: block'#10'font-size: 32px'#10'line-height: 48px'#10'margin-block-end: 32px'#10'margin-block' +
      '-start: 32px'#10'margin-bottom: 32px'#10'margin-inline-end: 10%'#10'margin-inline-start: 7px'#10'mar' +
      'gin-left: 7px'#10'margin-right: 10%'#10'margin-top: 32px'#10'outline-color: rgb(0, 128, 128)'#10'pad' +
      'ding-block-end: 32px'#10'padding-block-start: 32px'#10'padding-bottom: 32px'#10'padding-inline-end: ' +
      '32px'#10'padding-inline-start: 32px'#10'padding-left: 32px'#10'padding-right: 32px'#10'padding-top: ' +
      '32px'#10'row-rule-color: rgb(0, 128, 128)'#10'text-decoration-color: rgb(0, 128, 128)'#10'text-empha' +
      'sis-color: rgb(0, 128, 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-tex' +
      't-fill-color: rgb(0, 128, 128)'#10'-webkit-text-stroke-color: rgb(0, 128, 128)'#10#10'border-block-e' +
      'nd-color: rgb(0, 128, 128)'#10'border-block-end-style: solid'#10'border-block-end-width: 1px'#10'bor' +
      'der-block-start-color: rgb(0, 128, 128)'#10'border-block-start-style: solid'#10'border-block-start-w' +
      'idth: 1px'#10'border-bottom-color: rgb(0, 128, 128)'#10'border-bottom-style: solid'#10'border-bottom' +
      '-width: 1px'#10'border-inline-end-color: rgb(0, 128, 128)'#10'border-inline-end-style: solid'#10'bor' +
      'der-inline-end-width: 1px'#10'border-inline-start-color: rgb(0, 128, 128)'#10'border-inline-start-st' +
      'yle: solid'#10'border-inline-start-width: 1px'#10'border-left-color: rgb(0, 128, 128)'#10'border-lef' +
      't-style: solid'#10'border-left-width: 1px'#10'border-right-color: rgb(0, 128, 128)'#10'border-right-' +
      'style: solid'#10'border-right-width: 1px'#10'border-top-color: rgb(0, 128, 128)'#10'border-top-style' +
      ': solid'#10'border-top-width: 1px'#10'caret-color: rgb(0, 128, 128)'#10'color: rgb(0, 128, 128)'#10'c' +
      'olumn-rule-color: rgb(0, 128, 128)'#10'display: inline'#10'font-size: 38.4px'#10'font-weight: 700'#10 +
      'line-height: 57.6px'#10'outline-color: rgb(0, 128, 128)'#10'row-rule-color: rgb(0, 128, 128)'#10'tex' +
      't-decoration-color: rgb(0, 128, 128)'#10'text-emphasis-color: rgb(0, 128, 128)'#10'view-transition-n' +
      'ame: none'#10'-webkit-text-fill-color: rgb(0, 128, 128)'#10'-webkit-text-stroke-color: rgb(0, 128, 1' +
      '28)'#10#10'border-block-end-color: rgb(0, 128, 128)'#10'border-block-start-color: rgb(0, 128, 128)'#10 +
      'border-bottom-color: rgb(0, 128, 128)'#10'border-inline-end-color: rgb(0, 128, 128)'#10'border-inlin' +
      'e-start-color: rgb(0, 128, 128)'#10'border-left-color: rgb(0, 128, 128)'#10'border-right-color: rgb(' +
      '0, 128, 128)'#10'border-top-color: rgb(0, 128, 128)'#10'caret-color: rgb(0, 128, 128)'#10'color: rgb' +
      '(0, 128, 128)'#10'column-rule-color: rgb(0, 128, 128)'#10'display: inline'#10'font-size: 38.4px'#10'f' +
      'ont-weight: 700'#10'line-height: 57.6px'#10'outline-color: rgb(0, 128, 128)'#10'row-rule-color: rgb(' +
      '0, 128, 128)'#10'text-decoration-color: rgb(0, 128, 128)'#10'text-emphasis-color: rgb(0, 128, 128)'#10 +
      'view-transition-name: none'#10'-webkit-text-fill-color: rgb(0, 128, 128)'#10'-webkit-text-stroke-col' +
      'or: rgb(0, 128, 128)'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'block-size: 9px'#10'content: "ab"'#10'display: inline'#10'font-style: italic'#10'height: 9px'#10'i' +
      'nline-size: 6px'#10'margin-block-end: 3px'#10'margin-block-start: 3px'#10'margin-bottom: 3px'#10'mar' +
      'gin-inline-end: auto'#10'margin-inline-start: auto'#10'margin-left: auto'#10'margin-right: auto'#10'm' +
      'argin-top: 3px'#10'view-transition-name: none'#10'width: 6px'#10#10'display: block'#10'font-size: 10' +
      'px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: inline'#10'font-size: 10' +
      'px'#10'font-weight: 700'#10'inline-size: 4px'#10'view-transition-name: none'#10'width: 4px'#10#10'di' +
      'splay: inline'#10'font-style: italic'#10'letter-spacing: 1.6px'#10'view-transition-name: none'#10#10 +
      'column-gap: 2px'#10'display: grid'#10'grid-template-areas: "a b" "c c"'#10'grid-template-columns: 1f' +
      'r 20%'#10'grid-template-rows: 1fr minmax(10px, 32px)'#10'row-gap: 16px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'align-self: center'#10'display: block'#10'float: left'#10'justify-' +
      'self: end'#10'view-transition-name: none'#10#10'align-self: center'#10'border-block-end-color: rgb(0' +
      ', 0, 238)'#10'border-block-start-color: rgb(0, 0, 238)'#10'border-bottom-color: rgb(0, 0, 238)'#10'b' +
      'order-inline-end-color: rgb(0, 0, 238)'#10'border-inline-start-color: rgb(0, 0, 238)'#10'border-left' +
      '-color: rgb(0, 0, 238)'#10'border-right-color: rgb(0, 0, 238)'#10'border-top-color: rgb(0, 0, 238)'#10 +
      'caret-color: rgb(0, 0, 238)'#10'color: rgb(0, 0, 238)'#10'column-rule-color: rgb(0, 0, 238)'#10'curs' +
      'or: pointer'#10'display: block'#10'float: left'#10'justify-self: end'#10'outline-color: rgb(0, 0, 23' +
      '8)'#10'row-rule-color: rgb(0, 0, 238)'#10'text-decoration: underline'#10'text-decoration-color: rgb(' +
      '0, 0, 238)'#10'text-decoration-line: underline'#10'text-emphasis-color: rgb(0, 0, 238)'#10'view-tran' +
      'sition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10'-webkit-text-fill-color: rgb' +
      '(0, 0, 238)'#10'-webkit-text-stroke-color: rgb(0, 0, 238)'#10#10'display: block'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'border-block-end-color: rgb(0, 128, 0)'#10'border-block-start-color: rgb(0, 1' +
      '28, 0)'#10'border-bottom-color: rgb(0, 128, 0)'#10'border-inline-end-color: rgb(0, 128, 0)'#10'borde' +
      'r-inline-start-color: rgb(0, 128, 0)'#10'border-left-color: rgb(0, 128, 0)'#10'border-right-color: r' +
      'gb(0, 128, 0)'#10'border-top-color: rgb(0, 128, 0)'#10'caret-color: rgb(0, 128, 0)'#10'color: rgb(0,' +
      ' 128, 0)'#10'column-rule-color: rgb(0, 128, 0)'#10'display: inline'#10'outline-color: rgb(0, 128, 0)' +
      #10'row-rule-color: rgb(0, 128, 0)'#10'text-decoration: underline'#10'text-decoration-color: rgb(0, 1' +
      '28, 0)'#10'text-decoration-line: underline'#10'text-emphasis-color: rgb(0, 128, 0)'#10'view-transiti' +
      'on-name: none'#10'-webkit-text-decorations-in-effect: underline'#10'-webkit-text-fill-color: rgb(0, ' +
      '128, 0)'#10'-webkit-text-stroke-color: rgb(0, 128, 0)'#10#10'border-block-end-color: rgb(128, 128, 0' +
      ')'#10'border-block-start-color: rgb(128, 128, 0)'#10'border-bottom-color: rgb(128, 128, 0)'#10'borde' +
      'r-inline-end-color: rgb(128, 128, 0)'#10'border-inline-start-color: rgb(128, 128, 0)'#10'border-left' +
      '-color: rgb(128, 128, 0)'#10'border-right-color: rgb(128, 128, 0)'#10'border-top-color: rgb(128, 128' +
      ', 0)'#10'caret-color: rgb(128, 128, 0)'#10'color: rgb(128, 128, 0)'#10'column-rule-color: rgb(128, 1' +
      '28, 0)'#10'display: inline'#10'outline-color: rgb(128, 128, 0)'#10'row-rule-color: rgb(128, 128, 0)'#10 +
      'text-decoration: underline'#10'text-decoration-color: rgb(128, 128, 0)'#10'text-decoration-line: und' +
      'erline'#10'text-emphasis-color: rgb(128, 128, 0)'#10'view-transition-name: none'#10'-webkit-text-dec' +
      'orations-in-effect: underline'#10'-webkit-text-fill-color: rgb(128, 128, 0)'#10'-webkit-text-stroke-' +
      'color: rgb(128, 128, 0)'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-bloc' +
      'k-end-color: rgb(128, 128, 0)'#10'border-block-start-color: rgb(128, 128, 0)'#10'border-bottom-color' +
      ': rgb(128, 128, 0)'#10'border-inline-end-color: rgb(128, 128, 0)'#10'border-inline-start-color: rgb(' +
      '128, 128, 0)'#10'border-left-color: rgb(128, 128, 0)'#10'border-right-color: rgb(128, 128, 0)'#10'bo' +
      'rder-top-color: rgb(128, 128, 0)'#10'caret-color: rgb(128, 128, 0)'#10'color: rgb(128, 128, 0)'#10'c' +
      'olumn-rule-color: rgb(128, 128, 0)'#10'display: inline'#10'outline-color: rgb(128, 128, 0)'#10'row-r' +
      'ule-color: rgb(128, 128, 0)'#10'text-decoration: underline'#10'text-decoration-color: rgb(128, 128, ' +
      '0)'#10'text-decoration-line: underline'#10'text-emphasis-color: rgb(128, 128, 0)'#10'view-transition' +
      '-name: none'#10'-webkit-text-decorations-in-effect: underline'#10'-webkit-text-fill-color: rgb(128, ' +
      '128, 0)'#10'-webkit-text-stroke-color: rgb(128, 128, 0)'#10#10'border-block-end-style: dotted'#10'bo' +
      'rder-block-end-width: 1px'#10'border-block-start-style: dotted'#10'border-block-start-width: 1px'#10 +
      'border-bottom-style: dotted'#10'border-bottom-width: 1px'#10'border-inline-end-style: dotted'#10'bor' +
      'der-inline-end-width: 1px'#10'border-inline-start-style: dotted'#10'border-inline-start-width: 1px'#10 +
      'border-left-style: dotted'#10'border-left-width: 1px'#10'border-right-style: dotted'#10'border-right' +
      '-width: 1px'#10'border-top-style: dotted'#10'border-top-width: 1px'#10'column-rule-width: 1.5px'#10'd' +
      'isplay: block'#10'font-size: 10px'#10'inline-size: 10px'#10'line-height: 20px'#10'row-rule-width: 1.' +
      '5px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'width: 10px'#10'zoom: 2'#10#10'disp' +
      'lay: inline'#10'font-size: 10px'#10'inline-size: 30px'#10'line-height: 20px'#10'text-decoration: lin' +
      'e-through'#10'text-decoration-line: line-through'#10'view-transition-name: none'#10'width: 30px'#10'z' +
      'oom: 0.5'#10'-webkit-text-decorations-in-effect: line-through'#10#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(128, 128, 128)'#10'borde' +
      'r-block-start-color: rgb(128, 128, 128)'#10'border-bottom-color: rgb(128, 128, 128)'#10'border-inlin' +
      'e-end-color: rgb(128, 128, 128)'#10'border-inline-start-color: rgb(128, 128, 128)'#10'border-left-co' +
      'lor: rgb(128, 128, 128)'#10'border-right-color: rgb(128, 128, 128)'#10'border-top-color: rgb(128, 12' +
      '8, 128)'#10'caret-color: rgb(128, 128, 128)'#10'color: rgb(128, 128, 128)'#10'column-rule-color: rgb' +
      '(128, 128, 128)'#10'display: block'#10'opacity: 0.5'#10'outline-color: rgb(128, 128, 128)'#10'row-ru' +
      'le-color: rgb(128, 128, 128)'#10'text-decoration-color: rgb(128, 128, 128)'#10'text-emphasis-color: ' +
      'rgb(128, 128, 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-co' +
      'lor: rgb(128, 128, 128)'#10'-webkit-text-stroke-color: rgb(128, 128, 128)'#10#10'border-block-end-co' +
      'lor: rgb(255, 215, 0)'#10'border-block-start-color: rgb(255, 215, 0)'#10'border-bottom-color: rgb(25' +
      '5, 215, 0)'#10'border-inline-end-color: rgb(255, 215, 0)'#10'border-inline-start-color: rgb(255, 215' +
      ', 0)'#10'border-left-color: rgb(255, 215, 0)'#10'border-right-color: rgb(255, 215, 0)'#10'border-top' +
      '-color: rgb(255, 215, 0)'#10'caret-color: rgb(255, 215, 0)'#10'color: rgb(255, 215, 0)'#10'column-ru' +
      'le-color: rgb(255, 215, 0)'#10'display: inline'#10'outline-color: rgb(255, 215, 0)'#10'row-rule-colo' +
      'r: rgb(255, 215, 0)'#10'text-decoration-color: rgb(255, 215, 0)'#10'text-emphasis-color: rgb(255, 21' +
      '5, 0)'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(255, 215, 0)'#10'-webkit-text-' +
      'stroke-color: rgb(255, 215, 0)'#10#10'border-block-end-color: rgb(128, 128, 128)'#10'border-block-st' +
      'art-color: rgb(128, 128, 128)'#10'border-bottom-color: rgb(128, 128, 128)'#10'border-inline-end-colo' +
      'r: rgb(128, 128, 128)'#10'border-inline-start-color: rgb(128, 128, 128)'#10'border-left-color: rgb(1' +
      '28, 128, 128)'#10'border-right-color: rgb(128, 128, 128)'#10'border-top-color: rgb(128, 128, 128)'#10 +
      'caret-color: rgb(128, 128, 128)'#10'color: rgb(128, 128, 128)'#10'column-rule-color: rgb(128, 128, 1' +
      '28)'#10'display: block'#10'opacity: 0.5'#10'outline-color: rgb(128, 128, 128)'#10'row-rule-color: rg' +
      'b(128, 128, 128)'#10'text-decoration-color: rgb(128, 128, 128)'#10'text-emphasis-color: rgb(128, 128' +
      ', 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(128' +
      ', 128, 128)'#10'-webkit-text-stroke-color: rgb(128, 128, 128)'#10#10'border-block-end-color: rgb(192' +
      ', 192, 192)'#10'border-block-start-color: rgb(192, 192, 192)'#10'border-bottom-color: rgb(192, 192, ' +
      '192)'#10'border-inline-end-color: rgb(192, 192, 192)'#10'border-inline-start-color: rgb(192, 192, 19' +
      '2)'#10'border-left-color: rgb(192, 192, 192)'#10'border-right-color: rgb(192, 192, 192)'#10'border-t' +
      'op-color: rgb(192, 192, 192)'#10'caret-color: rgb(192, 192, 192)'#10'color: rgb(192, 192, 192)'#10'c' +
      'olumn-rule-color: rgb(192, 192, 192)'#10'display: inline'#10'outline-color: rgb(192, 192, 192)'#10'r' +
      'ow-rule-color: rgb(192, 192, 192)'#10'text-decoration-color: rgb(192, 192, 192)'#10'text-emphasis-co' +
      'lor: rgb(192, 192, 192)'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(192, 192, 19' +
      '2)'#10'-webkit-text-stroke-color: rgb(192, 192, 192)'#10#10'bottom: 2%'#10'display: block'#10'inset-' +
      'block-end: 2%'#10'inset-block-start: 1px'#10'inset-inline-start: 48px'#10'left: 48px'#10'position: a' +
      'bsolute'#10'top: 1px'#10'view-transition-name: none'#10#10'display: inline'#10'margin-inline-end: 2p' +
      'x'#10'margin-inline-start: 7px'#10'margin-left: 7px'#10'margin-right: 2px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'direction: rtl'#10'display: block'#10'height: 9px'#10'inline-size:' +
      ' 9px'#10'margin-bottom: 1px'#10'margin-inline-end: 2px'#10'margin-inline-start: 1px'#10'margin-top: ' +
      '2px'#10'padding-block-end: 4px'#10'padding-block-start: 3px'#10'padding-left: 4px'#10'padding-right:' +
      ' 3px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'writing-mode: vertical-rl'#10'-web' +
      'kit-writing-mode: vertical-rl'#10#10'border-block-end-color: rgb(0, 128, 128)'#10'border-block-start' +
      '-color: rgb(0, 128, 128)'#10'border-bottom-color: rgb(0, 128, 128)'#10'border-inline-end-color: rgb(' +
      '0, 128, 128)'#10'border-inline-start-color: rgb(0, 128, 128)'#10'border-left-color: rgb(0, 128, 128)' +
      #10'border-right-color: rgb(0, 128, 128)'#10'border-top-color: rgb(0, 128, 128)'#10'caret-color: rgb(' +
      '0, 128, 128)'#10'color: rgb(0, 128, 128)'#10'column-rule-color: rgb(0, 128, 128)'#10'direction: rtl'#10 +
      'display: block'#10'font-size: 20px'#10'line-height: 30px'#10'margin-block-end: 7px'#10'margin-block-' +
      'start: 20px'#10'margin-left: 7px'#10'margin-right: 20px'#10'outline-color: rgb(0, 128, 128)'#10'padd' +
      'ing-block-end: 20px'#10'padding-block-start: 20px'#10'padding-bottom: 20px'#10'padding-inline-end: 2' +
      '0px'#10'padding-inline-start: 20px'#10'padding-left: 20px'#10'padding-right: 20px'#10'padding-top: 2' +
      '0px'#10'row-rule-color: rgb(0, 128, 128)'#10'text-decoration-color: rgb(0, 128, 128)'#10'text-emphas' +
      'is-color: rgb(0, 128, 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'writing-mode' +
      ': vertical-rl'#10'-webkit-text-fill-color: rgb(0, 128, 128)'#10'-webkit-text-stroke-color: rgb(0, 12' +
      '8, 128)'#10'-webkit-writing-mode: vertical-rl'#10#10'background-color: oklch(0.445605 0.174263 29.23' +
      '46 / 0.75098)'#10'border-block-end-color: lab(50 20 30)'#10'border-block-end-style: solid'#10'border' +
      '-block-end-width: 3px'#10'border-block-start-color: rgb(64, 191, 64)'#10'border-block-start-style: s' +
      'olid'#10'border-block-start-width: 3px'#10'border-bottom-color: lab(50 20 30)'#10'border-bottom-styl' +
      'e: solid'#10'border-bottom-width: 3px'#10'border-inline-end-color: rgba(1, 2, 3, 0.5)'#10'border-inl' +
      'ine-end-style: solid'#10'border-inline-end-width: 3px'#10'border-inline-start-color: rgba(0, 0, 0, 0' +
      ')'#10'border-inline-start-style: solid'#10'border-inline-start-width: 3px'#10'border-left-color: rgb' +
      'a(0, 0, 0, 0)'#10'border-left-style: solid'#10'border-left-width: 3px'#10'border-right-color: rgba(1' +
      ', 2, 3, 0.5)'#10'border-right-style: solid'#10'border-right-width: 3px'#10'border-top-color: rgb(64,' +
      ' 191, 64)'#10'border-top-style: solid'#10'border-top-width: 3px'#10'caret-color: rgba(1, 2, 3, 0.5)'#10 +
      'color: rgba(1, 2, 3, 0.5)'#10'column-rule-color: rgba(1, 2, 3, 0.5)'#10'display: block'#10'outline-c' +
      'olor: rgba(1, 2, 3, 0.5)'#10'outline-style: auto'#10'row-rule-color: rgba(1, 2, 3, 0.5)'#10'text-dec' +
      'oration-color: rgba(1, 2, 3, 0.5)'#10'text-emphasis-color: rgba(1, 2, 3, 0.5)'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgba(1, 2, 3, 0.5)'#10'-webkit-text-' +
      'stroke-color: rgba(1, 2, 3, 0.5)'#10#10'border-block-end-color: rgb(128, 128, 128)'#10'border-block-' +
      'end-style: inset'#10'border-block-end-width: 1px'#10'border-block-start-color: rgb(128, 128, 128)'#10 +
      'border-block-start-style: inset'#10'border-block-start-width: 1px'#10'border-bottom-color: rgb(128, ' +
      '128, 128)'#10'border-bottom-style: inset'#10'border-bottom-width: 1px'#10'border-inline-end-color: r' +
      'gb(128, 128, 128)'#10'border-inline-end-style: inset'#10'border-inline-end-width: 1px'#10'border-inl' +
      'ine-start-color: rgb(128, 128, 128)'#10'border-inline-start-style: inset'#10'border-inline-start-wid' +
      'th: 1px'#10'border-left-color: rgb(128, 128, 128)'#10'border-left-style: inset'#10'border-left-width' +
      ': 1px'#10'border-right-color: rgb(128, 128, 128)'#10'border-right-style: inset'#10'border-right-widt' +
      'h: 1px'#10'border-top-color: rgb(128, 128, 128)'#10'border-top-style: inset'#10'border-top-width: 1p' +
      'x'#10'caret-color: rgb(128, 128, 128)'#10'color: rgb(128, 128, 128)'#10'column-rule-color: rgb(128, ' +
      '128, 128)'#10'display: block'#10'margin-block-end: 8px'#10'margin-block-start: 8px'#10'margin-bottom' +
      ': 8px'#10'margin-inline-end: auto'#10'margin-inline-start: auto'#10'margin-left: auto'#10'margin-rig' +
      'ht: auto'#10'margin-top: 8px'#10'outline-color: rgb(128, 128, 128)'#10'overflow-block: hidden'#10'ov' +
      'erflow-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: hidden'#10'row-rule-color: rgb(128, 128' +
      ', 128)'#10'text-decoration-color: rgb(128, 128, 128)'#10'text-emphasis-color: rgb(128, 128, 128)'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(128, 128, 128)' +
      #10'-webkit-text-stroke-color: rgb(128, 128, 128)'),
    { elements }
    (Html: '<!DOCTYPE html>'#10'<title>Elements</title>'#10'<h1>1</h1><section><h1>2</h1><article><h2>3</h2></ar' +
      'ticle></section>'#10'<ul><li>4<ul><li>5<ol start=3><li value=7>6</ol></ul></ul><dl><dt>7<dd>8</dl><o' +
      'l type=a><li type=i>9</ol>'#10'<table border=3 cellpadding=5 cellspacing=2 width=50% bgcolor=silver ' +
      'rules=rows><caption align=bottom>10</caption>'#10'<colgroup><col width=20 align=right></colgroup><th' +
      'ead><tr><th>11<tbody valign=top><tr height=20 align=center><td nowrap>12'#10'<td background=http://a' +
      '.test/x.png width=30%>13</table>'#10'<p align=center>14<pre width=20>15</pre><blockquote>16</blockqu' +
      'ote><address>17</address><center>18</center>'#10'<font size=5 color=green face=Ahem>19<font size=-2>' +
      '20</font></font><tt>21</tt><code>22</code><kbd>23</kbd>'#10'<b>24</b><i>25</i><u>26</u><s>27</s><sma' +
      'll>28</small><big>29</big><sub>30</sub><sup>31</sup><mark>32</mark><q>33</q>'#10'<a name=x>34</a><a ' +
      'href=x>35</a><abbr title=x>36</abbr><bdo dir=rtl>37</bdo><bdi dir=auto>38</bdi><span dir=rtl>39</spa' +
      'n>'#10'<img src=x width=10 height=20% hspace=3 vspace=4 border=2 align=left><img align=middle><hr si' +
      'ze=5 width=30 noshade color=red>'#10'<input><input type=checkbox><input type=button value=40><input ' +
      'type=hidden><input type=range><input disabled>'#10'<button>41</button><button disabled>42</button><t' +
      'extarea rows=2>43</textarea><fieldset><legend>44</legend></fieldset>'#10'<details><summary>45</summa' +
      'ry>46</details><dialog>47</dialog><dialog open>48</dialog><ruby>49<rp>(</rp><rt>50</rt></ruby>'#10'<' +
      'div hidden>51</div><div hidden=until-found>52</div><canvas width=30 height=20></canvas><video contro' +
      'ls></video><meter></meter>'#10'<svg width=20 height=30 viewBox="0 0 2 3"><g fill=red stroke-width=2>' +
      '<rect width=1 height=50% x=1 rx=.2 opacity=.3 />'#10'<text font-size=4 text-anchor=end>53</text></g>' +
      '</svg><math display=block><mi>x</mi><mfrac><mi>y</mi><mn>2</mn></mfrac></math>'#10'<marquee>54</marq' +
      'uee><nobr>55</nobr><wbr><br clear=all><noscript>56</noscript><template>57</template>'#10;
    Styles: 'accent-color: auto'#10'align-content: normal'#10'align-items: normal'#10'align-self: auto'#10'alignm' +
      'ent-baseline: auto'#10'anchor-name: none'#10'anchor-scope: none'#10'animation-composition: replace'#10 +
      'animation-delay: 0s'#10'animation-direction: normal'#10'animation-duration: 0s'#10'animation-fill-mo' +
      'de: none'#10'animation-iteration-count: 1'#10'animation-name: none'#10'animation-play-state: running' +
      #10'animation-range-end: normal'#10'animation-range-start: normal'#10'animation-timeline: auto'#10'an' +
      'imation-timing-function: ease'#10'animation-trigger: none'#10'app-region: none'#10'appearance: none'#10 +
      'aspect-ratio: auto'#10'backdrop-filter: none'#10'backface-visibility: visible'#10'background-attachm' +
      'ent: scroll'#10'background-blend-mode: normal'#10'background-clip: border-box'#10'background-color: ' +
      'rgba(0, 0, 0, 0)'#10'background-image: none'#10'background-origin: padding-box'#10'background-positi' +
      'on: 0% 0%'#10'background-repeat: repeat'#10'background-size: auto'#10'baseline-shift: 0px'#10'baseli' +
      'ne-source: auto'#10'block-size: auto'#10'border-block-end-color: rgb(0, 0, 0)'#10'border-block-end-s' +
      'tyle: none'#10'border-block-end-width: 0px'#10'border-block-start-color: rgb(0, 0, 0)'#10'border-blo' +
      'ck-start-style: none'#10'border-block-start-width: 0px'#10'border-bottom-color: rgb(0, 0, 0)'#10'bor' +
      'der-bottom-left-radius: 0px'#10'border-bottom-right-radius: 0px'#10'border-bottom-style: none'#10'bo' +
      'rder-bottom-width: 0px'#10'border-collapse: separate'#10'border-end-end-radius: 0px'#10'border-end-s' +
      'tart-radius: 0px'#10'border-image-outset: 0'#10'border-image-repeat: stretch'#10'border-image-slice:' +
      ' 100%'#10'border-image-source: none'#10'border-image-width: 1'#10'border-inline-end-color: rgb(0, 0,' +
      ' 0)'#10'border-inline-end-style: none'#10'border-inline-end-width: 0px'#10'border-inline-start-color' +
      ': rgb(0, 0, 0)'#10'border-inline-start-style: none'#10'border-inline-start-width: 0px'#10'border-lef' +
      't-color: rgb(0, 0, 0)'#10'border-left-style: none'#10'border-left-width: 0px'#10'border-right-color:' +
      ' rgb(0, 0, 0)'#10'border-right-style: none'#10'border-right-width: 0px'#10'border-shape: none'#10'bo' +
      'rder-start-end-radius: 0px'#10'border-start-start-radius: 0px'#10'border-top-color: rgb(0, 0, 0)'#10 +
      'border-top-left-radius: 0px'#10'border-top-right-radius: 0px'#10'border-top-style: none'#10'border-t' +
      'op-width: 0px'#10'bottom: auto'#10'box-decoration-break: slice'#10'box-shadow: none'#10'box-sizing: ' +
      'content-box'#10'break-after: auto'#10'break-before: auto'#10'break-inside: auto'#10'buffered-renderi' +
      'ng: auto'#10'caption-side: top'#10'caret-animation: auto'#10'caret-color: rgb(0, 0, 0)'#10'caret-sha' +
      'pe: auto'#10'clear: none'#10'clip: auto'#10'clip-path: none'#10'clip-rule: nonzero'#10'color: rgb(0,' +
      ' 0, 0)'#10'color-interpolation: srgb'#10'color-interpolation-filters: linearrgb'#10'color-rendering:' +
      ' auto'#10'color-scheme: normal'#10'column-count: auto'#10'column-fill: balance'#10'column-gap: norma' +
      'l'#10'column-height: auto'#10'column-rule-break: normal'#10'column-rule-color: rgb(0, 0, 0)'#10'colu' +
      'mn-rule-inset-cap-end: 0px'#10'column-rule-inset-cap-start: 0px'#10'column-rule-inset-junction-end: ' +
      '0px'#10'column-rule-inset-junction-start: 0px'#10'column-rule-style: none'#10'column-rule-visibility' +
      '-items: normal'#10'column-rule-width: 3px'#10'column-span: none'#10'column-width: auto'#10'column-wr' +
      'ap: auto'#10'contain: none'#10'contain-intrinsic-block-size: none'#10'contain-intrinsic-height: none' +
      #10'contain-intrinsic-inline-size: none'#10'contain-intrinsic-size: none'#10'contain-intrinsic-width:' +
      ' none'#10'container-name: none'#10'container-type: normal'#10'content: normal'#10'content-visibility' +
      ': visible'#10'corner-bottom-left-shape: round'#10'corner-bottom-right-shape: round'#10'corner-end-en' +
      'd-shape: round'#10'corner-end-start-shape: round'#10'corner-start-end-shape: round'#10'corner-start-' +
      'start-shape: round'#10'corner-top-left-shape: round'#10'corner-top-right-shape: round'#10'counter-in' +
      'crement: none'#10'counter-reset: none'#10'counter-set: none'#10'cursor: auto'#10'cx: 0px'#10'cy: 0px' +
      #10'd: none'#10'direction: ltr'#10'display: none'#10'dominant-baseline: auto'#10'dynamic-range-limit:' +
      ' no-limit'#10'empty-cells: show'#10'field-sizing: fixed'#10'fill: rgb(0, 0, 0)'#10'fill-opacity: 1'#10 +
      'fill-rule: nonzero'#10'filter: none'#10'flex-basis: auto'#10'flex-direction: row'#10'flex-grow: 0'#10 +
      'flex-line-count: 1'#10'flex-shrink: 1'#10'flex-wrap: nowrap'#10'float: none'#10'flood-color: rgb(0, ' +
      '0, 0)'#10'flood-opacity: 1'#10'font-family: "Times New Roman"'#10'font-feature-settings: normal'#10'f' +
      'ont-kerning: auto'#10'font-language-override: normal'#10'font-optical-sizing: auto'#10'font-palette:' +
      ' normal'#10'font-size: 16px'#10'font-size-adjust: none'#10'font-stretch: 100%'#10'font-style: normal' +
      #10'font-synthesis-small-caps: auto'#10'font-synthesis-style: auto'#10'font-synthesis-weight: auto'#10 +
      'font-variant: normal'#10'font-variant-alternates: normal'#10'font-variant-caps: normal'#10'font-vari' +
      'ant-east-asian: normal'#10'font-variant-emoji: normal'#10'font-variant-ligatures: normal'#10'font-va' +
      'riant-numeric: normal'#10'font-variant-position: normal'#10'font-variation-settings: normal'#10'font' +
      '-weight: 400'#10'forced-color-adjust: auto'#10'grid-auto-columns: auto'#10'grid-auto-flow: row'#10'g' +
      'rid-auto-rows: auto'#10'grid-column-end: auto'#10'grid-column-start: auto'#10'grid-row-end: auto'#10 +
      'grid-row-start: auto'#10'grid-template-areas: none'#10'grid-template-columns: none'#10'grid-template' +
      '-rows: none'#10'height: auto'#10'hyphenate-character: auto'#10'hyphenate-limit-chars: auto'#10'hyphe' +
      'ns: manual'#10'image-orientation: from-image'#10'image-rendering: auto'#10'initial-letter: normal'#10 +
      'inline-size: auto'#10'inset-block-end: auto'#10'inset-block-start: auto'#10'inset-inline-end: auto'#10 +
      'inset-inline-start: auto'#10'interactivity: auto'#10'interest-delay-end: normal'#10'interest-delay-s' +
      'tart: normal'#10'interpolate-size: numeric-only'#10'isolation: auto'#10'justify-content: normal'#10'j' +
      'ustify-items: normal'#10'justify-self: auto'#10'left: auto'#10'letter-spacing: normal'#10'lighting-c' +
      'olor: rgb(255, 255, 255)'#10'line-break: auto'#10'line-height: normal'#10'list-style-image: none'#10 +
      'list-style-position: outside'#10'list-style-type: disc'#10'margin-block-end: 0px'#10'margin-block-st' +
      'art: 0px'#10'margin-bottom: 0px'#10'margin-inline-end: 0px'#10'margin-inline-start: 0px'#10'margin-l' +
      'eft: 0px'#10'margin-right: 0px'#10'margin-top: 0px'#10'marker-end: none'#10'marker-mid: none'#10'mar' +
      'ker-start: none'#10'mask-clip: border-box'#10'mask-composite: add'#10'mask-image: none'#10'mask-mode' +
      ': match-source'#10'mask-origin: border-box'#10'mask-position: 0% 0%'#10'mask-repeat: repeat'#10'mask' +
      '-size: auto'#10'mask-type: luminance'#10'math-depth: 0'#10'math-shift: normal'#10'math-style: normal' +
      #10'max-block-size: none'#10'max-height: none'#10'max-inline-size: none'#10'max-width: none'#10'min-b' +
      'lock-size: 0px'#10'min-height: 0px'#10'min-inline-size: 0px'#10'min-width: 0px'#10'mix-blend-mode: n' +
      'ormal'#10'object-fit: fill'#10'object-position: 50% 50%'#10'object-view-box: none'#10'offset-anchor:' +
      ' auto'#10'offset-distance: 0px'#10'offset-path: none'#10'offset-position: normal'#10'offset-rotate: ' +
      'auto 0deg'#10'opacity: 1'#10'order: 0'#10'orphans: 2'#10'outline-color: rgb(0, 0, 0)'#10'outline-off' +
      'set: 0px'#10'outline-style: none'#10'outline-width: 3px'#10'overflow-anchor: auto'#10'overflow-block' +
      ': visible'#10'overflow-clip-margin: 0px'#10'overflow-inline: visible'#10'overflow-wrap: normal'#10'o' +
      'verflow-x: visible'#10'overflow-y: visible'#10'overlay: none'#10'overscroll-behavior-block: auto'#10 +
      'overscroll-behavior-inline: auto'#10'overscroll-behavior-x: auto'#10'overscroll-behavior-y: auto'#10 +
      'padding-block-end: 0px'#10'padding-block-start: 0px'#10'padding-bottom: 0px'#10'padding-inline-end: ' +
      '0px'#10'padding-inline-start: 0px'#10'padding-left: 0px'#10'padding-right: 0px'#10'padding-top: 0px'#10 +
      'paint-order: normal'#10'perspective: none'#10'perspective-origin: 50% 50%'#10'pointer-events: auto'#10 +
      'position: static'#10'position-anchor: none'#10'position-area: none'#10'position-try-fallbacks: none'#10 +
      'position-try-order: normal'#10'position-visibility: anchors-visible'#10'print-color-adjust: economy'#10 +
      'quotes: auto'#10'r: 0px'#10'reading-flow: normal'#10'reading-order: 0'#10'resize: none'#10'right: au' +
      'to'#10'rotate: none'#10'row-gap: normal'#10'row-rule-break: normal'#10'row-rule-color: rgb(0, 0, 0)'#10 +
      'row-rule-inset-cap-end: 0px'#10'row-rule-inset-cap-start: 0px'#10'row-rule-inset-junction-end: 0px'#10 +
      'row-rule-inset-junction-start: 0px'#10'row-rule-style: none'#10'row-rule-visibility-items: normal'#10 +
      'row-rule-width: 3px'#10'ruby-align: space-around'#10'ruby-position: over'#10'rule-overlap: row-over-' +
      'column'#10'rx: auto'#10'ry: auto'#10'scale: none'#10'scroll-behavior: auto'#10'scroll-initial-target' +
      ': none'#10'scroll-margin-block-end: 0px'#10'scroll-margin-block-start: 0px'#10'scroll-margin-bottom:' +
      ' 0px'#10'scroll-margin-inline-end: 0px'#10'scroll-margin-inline-start: 0px'#10'scroll-margin-left: 0' +
      'px'#10'scroll-margin-right: 0px'#10'scroll-margin-top: 0px'#10'scroll-marker-group: none'#10'scroll-' +
      'padding-block-end: auto'#10'scroll-padding-block-start: auto'#10'scroll-padding-bottom: auto'#10'scr' +
      'oll-padding-inline-end: auto'#10'scroll-padding-inline-start: auto'#10'scroll-padding-left: auto'#10 +
      'scroll-padding-right: auto'#10'scroll-padding-top: auto'#10'scroll-snap-align: none'#10'scroll-snap-' +
      'stop: normal'#10'scroll-snap-type: none'#10'scroll-target-group: none'#10'scroll-timeline-axis: bloc' +
      'k'#10'scroll-timeline-name: none'#10'scrollbar-color: auto'#10'scrollbar-gutter: auto'#10'scrollbar-' +
      'width: auto'#10'shape-image-threshold: 0'#10'shape-margin: 0px'#10'shape-outside: none'#10'shape-ren' +
      'dering: auto'#10'speak: normal'#10'stop-color: rgb(0, 0, 0)'#10'stop-opacity: 1'#10'stroke: none'#10 +
      'stroke-dasharray: none'#10'stroke-dashoffset: 0px'#10'stroke-linecap: butt'#10'stroke-linejoin: mite' +
      'r'#10'stroke-miterlimit: 4'#10'stroke-opacity: 1'#10'stroke-width: 1px'#10'tab-size: 8'#10'table-lay' +
      'out: auto'#10'text-align: start'#10'text-align-last: auto'#10'text-anchor: start'#10'text-autospace:' +
      ' no-autospace'#10'text-box-edge: auto'#10'text-box-trim: none'#10'text-combine-upright: none'#10'tex' +
      't-decoration: none'#10'text-decoration-color: rgb(0, 0, 0)'#10'text-decoration-line: none'#10'text-d' +
      'ecoration-skip-ink: auto'#10'text-decoration-style: solid'#10'text-decoration-thickness: auto'#10'te' +
      'xt-emphasis-color: rgb(0, 0, 0)'#10'text-emphasis-position: over'#10'text-emphasis-style: none'#10't' +
      'ext-fit: none'#10'text-indent: 0px'#10'text-justify: auto'#10'text-orientation: mixed'#10'text-overf' +
      'low: clip'#10'text-rendering: auto'#10'text-shadow: none'#10'text-size-adjust: auto'#10'text-spacing' +
      '-trim: normal'#10'text-transform: none'#10'text-underline-offset: auto'#10'text-underline-position: ' +
      'auto'#10'text-wrap-mode: wrap'#10'text-wrap-style: auto'#10'timeline-scope: none'#10'timeline-trigge' +
      'r-activation-range-end: normal'#10'timeline-trigger-activation-range-start: normal'#10'timeline-trig' +
      'ger-active-range-end: auto'#10'timeline-trigger-active-range-start: auto'#10'timeline-trigger-name: ' +
      'none'#10'timeline-trigger-source: auto'#10'top: auto'#10'touch-action: auto'#10'transform: none'#10't' +
      'ransform-box: view-box'#10'transform-origin: 50% 50%'#10'transform-style: flat'#10'transition-behavi' +
      'or: normal'#10'transition-delay: 0s'#10'transition-duration: 0s'#10'transition-property: all'#10'tra' +
      'nsition-timing-function: ease'#10'translate: none'#10'trigger-scope: none'#10'unicode-bidi: normal'#10 +
      'user-select: auto'#10'vector-effect: none'#10'vertical-align: baseline'#10'view-timeline-axis: block' +
      #10'view-timeline-inset: auto'#10'view-timeline-name: none'#10'view-transition-class: none'#10'view-t' +
      'ransition-group: normal'#10'view-transition-name: root'#10'view-transition-scope: none'#10'visibilit' +
      'y: visible'#10'white-space-collapse: collapse'#10'widows: 2'#10'width: auto'#10'will-change: auto'#10 +
      'word-break: normal'#10'word-spacing: 0px'#10'writing-mode: horizontal-tb'#10'x: 0px'#10'y: 0px'#10'z' +
      '-index: auto'#10'zoom: 1'#10'-webkit-border-horizontal-spacing: 0px'#10'-webkit-border-image: none'#10 +
      '-webkit-border-vertical-spacing: 0px'#10'-webkit-box-align: stretch'#10'-webkit-box-decoration-break' +
      ': slice'#10'-webkit-box-direction: normal'#10'-webkit-box-flex: 0'#10'-webkit-box-ordinal-group: 1'#10 +
      '-webkit-box-orient: horizontal'#10'-webkit-box-pack: start'#10'-webkit-box-reflect: none'#10'-webkit' +
      '-font-smoothing: auto'#10'-webkit-line-break: auto'#10'-webkit-line-clamp: none'#10'-webkit-locale: ' +
      'auto'#10'-webkit-mask-box-image: none'#10'-webkit-mask-box-image-outset: 0'#10'-webkit-mask-box-imag' +
      'e-repeat: stretch'#10'-webkit-mask-box-image-slice: 0 fill'#10'-webkit-mask-box-image-source: none'#10 +
      '-webkit-mask-box-image-width: auto'#10'-webkit-mask-position-x: 0%'#10'-webkit-mask-position-y: 0%'#10 +
      '-webkit-rtl-ordering: logical'#10'-webkit-ruby-position: before'#10'-webkit-tap-highlight-color: rgb' +
      'a(0, 0, 0, 0.18)'#10'-webkit-text-combine: none'#10'-webkit-text-decorations-in-effect: none'#10'-we' +
      'bkit-text-fill-color: rgb(0, 0, 0)'#10'-webkit-text-orientation: vertical-right'#10'-webkit-text-sec' +
      'urity: none'#10'-webkit-text-stroke-color: rgb(0, 0, 0)'#10'-webkit-text-stroke-width: 0px'#10'-webk' +
      'it-user-drag: auto'#10'-webkit-user-modify: read-only'#10'-webkit-writing-mode: horizontal-tb'#10#10 +
      'view-transition-name: none'#10#10'view-transition-name: none'#10#10'display: block'#10'margin-block-' +
      'end: 8px'#10'margin-block-start: 8px'#10'margin-bottom: 8px'#10'margin-inline-end: 8px'#10'margin-in' +
      'line-start: 8px'#10'margin-left: 8px'#10'margin-right: 8px'#10'margin-top: 8px'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'font-size: 32px'#10'font-weight: 700'#10'margin-block-end: 21.44' +
      'px'#10'margin-block-start: 21.44px'#10'margin-bottom: 21.44px'#10'margin-top: 21.44px'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'font-size: 32px'#10'font-weight: 700'#10'margin-bloc' +
      'k-end: 21.44px'#10'margin-block-start: 21.44px'#10'margin-bottom: 21.44px'#10'margin-top: 21.44px'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'font-size: 24px'#10'font-weight: 700'#10'mar' +
      'gin-block-end: 19.92px'#10'margin-block-start: 19.92px'#10'margin-bottom: 19.92px'#10'margin-top: 19' +
      '.92px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-bloc' +
      'k-end: 16px'#10'margin-block-start: 16px'#10'margin-bottom: 16px'#10'margin-top: 16px'#10'padding-in' +
      'line-start: 40px'#10'padding-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: list-item'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'list-style-type: circle'#10'padding-inline-start: 40px'#10'padding-left: 40px'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: list-item'#10'list-style-type: circle'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'list-style-type: decimal'#10 +
      'padding-inline-start: 40px'#10'padding-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: list-item'#10'list-style-type: decimal'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'margin-block-end: 16px'#10'margin-block-start: 16px'#10 +
      'margin-bottom: 16px'#10'margin-top: 16px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'margin-inline-start: 40px'#10'margin-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'list-style-type: lower-alpha'#10'margin-block-end: 16px'#10'margin-bl' +
      'ock-start: 16px'#10'margin-bottom: 16px'#10'margin-top: 16px'#10'padding-inline-start: 40px'#10'padd' +
      'ing-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: list-item'#10 +
      'list-style-type: lower-roman'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backgro' +
      'und-color: rgb(192, 192, 192)'#10'border-block-end-style: outset'#10'border-block-end-width: 3px'#10 +
      'border-block-start-style: outset'#10'border-block-start-width: 3px'#10'border-bottom-style: outset'#10 +
      'border-bottom-width: 3px'#10'border-collapse: collapse'#10'border-inline-end-style: outset'#10'borde' +
      'r-inline-end-width: 3px'#10'border-inline-start-style: outset'#10'border-inline-start-width: 3px'#10 +
      'border-left-style: outset'#10'border-left-width: 3px'#10'border-right-style: outset'#10'border-right' +
      '-width: 3px'#10'border-top-style: outset'#10'border-top-width: 3px'#10'box-sizing: border-box'#10'di' +
      'splay: table'#10'inline-size: 50%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'width' +
      ': 50%'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10#10'bor' +
      'der-collapse: collapse'#10'caption-side: bottom'#10'display: table-caption'#10'text-align: -webkit-c' +
      'enter'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacing' +
      ': 2px'#10'-webkit-border-vertical-spacing: 2px'#10#10'border-collapse: collapse'#10'display: table-c' +
      'olumn-group'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-border-horizontal-s' +
      'pacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10#10'border-collapse: collapse'#10'display: t' +
      'able-column'#10'inline-size: 20px'#10'text-align: -webkit-right'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10'width: 20px'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-v' +
      'ertical-spacing: 2px'#10#10'border-collapse: collapse'#10'display: table-header-group'#10'unicode-bi' +
      'di: isolate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-webkit-border-horizontal-' +
      'spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10#10'border-collapse: collapse'#10'display: ' +
      'table-row'#10'unicode-bidi: isolate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-w' +
      'ebkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10#10'border-block-en' +
      'd-style: solid'#10'border-block-end-width: 1px'#10'border-block-start-style: solid'#10'border-block-' +
      'start-width: 1px'#10'border-bottom-style: solid'#10'border-bottom-width: 1px'#10'border-collapse: co' +
      'llapse'#10'border-top-style: solid'#10'border-top-width: 1px'#10'display: table-cell'#10'font-weight' +
      ': 700'#10'padding-block-end: 5px'#10'padding-block-start: 5px'#10'padding-bottom: 5px'#10'padding-in' +
      'line-end: 5px'#10'padding-inline-start: 5px'#10'padding-left: 5px'#10'padding-right: 5px'#10'padding' +
      '-top: 5px'#10'text-align: center'#10'unicode-bidi: isolate'#10'vertical-align: middle'#10'view-trans' +
      'ition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px' +
      #10#10'border-collapse: collapse'#10'display: table-row-group'#10'unicode-bidi: isolate'#10'vertical-' +
      'align: top'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-bor' +
      'der-vertical-spacing: 2px'#10#10'block-size: 20px'#10'border-collapse: collapse'#10'display: table-r' +
      'ow'#10'height: 20px'#10'text-align: -webkit-center'#10'unicode-bidi: isolate'#10'vertical-align: top' +
      #10'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical' +
      '-spacing: 2px'#10#10'border-block-end-style: solid'#10'border-block-end-width: 1px'#10'border-block-' +
      'start-style: solid'#10'border-block-start-width: 1px'#10'border-bottom-style: solid'#10'border-botto' +
      'm-width: 1px'#10'border-collapse: collapse'#10'border-top-style: solid'#10'border-top-width: 1px'#10 +
      'display: table-cell'#10'padding-block-end: 5px'#10'padding-block-start: 5px'#10'padding-bottom: 5px'#10 +
      'padding-inline-end: 5px'#10'padding-inline-start: 5px'#10'padding-left: 5px'#10'padding-right: 5px'#10 +
      'padding-top: 5px'#10'text-align: -webkit-center'#10'text-wrap-mode: nowrap'#10'unicode-bidi: isolate' +
      #10'vertical-align: top'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10 +
      '-webkit-border-vertical-spacing: 2px'#10#10'background-image: url("http://a.test/x.png")'#10'border-' +
      'block-end-style: solid'#10'border-block-end-width: 1px'#10'border-block-start-style: solid'#10'borde' +
      'r-block-start-width: 1px'#10'border-bottom-style: solid'#10'border-bottom-width: 1px'#10'border-coll' +
      'apse: collapse'#10'border-top-style: solid'#10'border-top-width: 1px'#10'display: table-cell'#10'inl' +
      'ine-size: 30%'#10'padding-block-end: 5px'#10'padding-block-start: 5px'#10'padding-bottom: 5px'#10'pa' +
      'dding-inline-end: 5px'#10'padding-inline-start: 5px'#10'padding-left: 5px'#10'padding-right: 5px'#10 +
      'padding-top: 5px'#10'text-align: -webkit-center'#10'unicode-bidi: isolate'#10'vertical-align: top'#10 +
      'view-transition-name: none'#10'width: 30%'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-bor' +
      'der-vertical-spacing: 2px'#10#10'display: block'#10'margin-block-end: 16px'#10'margin-block-start: 1' +
      '6px'#10'margin-bottom: 16px'#10'margin-top: 16px'#10'text-align: -webkit-center'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'display: block'#10'font-family: monospace'#10'font-size:' +
      ' 13px'#10'margin-block-end: 13px'#10'margin-block-start: 13px'#10'margin-bottom: 13px'#10'margin-top' +
      ': 13px'#10'text-wrap-mode: nowrap'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'white' +
      '-space-collapse: preserve'#10#10'display: block'#10'margin-block-end: 16px'#10'margin-block-start: 1' +
      '6px'#10'margin-bottom: 16px'#10'margin-inline-end: 40px'#10'margin-inline-start: 40px'#10'margin-lef' +
      't: 40px'#10'margin-right: 40px'#10'margin-top: 16px'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'font-style: italic'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'text-align: -webkit-center'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'border-block-end-color: rgb(0, 128, 0)'#10'border-block-start-color: rgb' +
      '(0, 128, 0)'#10'border-bottom-color: rgb(0, 128, 0)'#10'border-inline-end-color: rgb(0, 128, 0)'#10'b' +
      'order-inline-start-color: rgb(0, 128, 0)'#10'border-left-color: rgb(0, 128, 0)'#10'border-right-colo' +
      'r: rgb(0, 128, 0)'#10'border-top-color: rgb(0, 128, 0)'#10'caret-color: rgb(0, 128, 0)'#10'color: rg' +
      'b(0, 128, 0)'#10'column-rule-color: rgb(0, 128, 0)'#10'display: inline'#10'font-family: Ahem'#10'fon' +
      't-size: 24px'#10'outline-color: rgb(0, 128, 0)'#10'row-rule-color: rgb(0, 128, 0)'#10'text-decoratio' +
      'n-color: rgb(0, 128, 0)'#10'text-emphasis-color: rgb(0, 128, 0)'#10'view-transition-name: none'#10'-' +
      'webkit-text-fill-color: rgb(0, 128, 0)'#10'-webkit-text-stroke-color: rgb(0, 128, 0)'#10#10'border-b' +
      'lock-end-color: rgb(0, 128, 0)'#10'border-block-start-color: rgb(0, 128, 0)'#10'border-bottom-color:' +
      ' rgb(0, 128, 0)'#10'border-inline-end-color: rgb(0, 128, 0)'#10'border-inline-start-color: rgb(0, 12' +
      '8, 0)'#10'border-left-color: rgb(0, 128, 0)'#10'border-right-color: rgb(0, 128, 0)'#10'border-top-co' +
      'lor: rgb(0, 128, 0)'#10'caret-color: rgb(0, 128, 0)'#10'color: rgb(0, 128, 0)'#10'column-rule-color:' +
      ' rgb(0, 128, 0)'#10'display: inline'#10'font-family: Ahem'#10'font-size: 10px'#10'outline-color: rgb' +
      '(0, 128, 0)'#10'row-rule-color: rgb(0, 128, 0)'#10'text-decoration-color: rgb(0, 128, 0)'#10'text-em' +
      'phasis-color: rgb(0, 128, 0)'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(0, 128,' +
      ' 0)'#10'-webkit-text-stroke-color: rgb(0, 128, 0)'#10#10'display: inline'#10'font-family: monospace'#10 +
      'font-size: 13px'#10'view-transition-name: none'#10#10'display: inline'#10'font-family: monospace'#10 +
      'font-size: 13px'#10'view-transition-name: none'#10#10'display: inline'#10'font-family: monospace'#10 +
      'font-size: 13px'#10'view-transition-name: none'#10#10'display: inline'#10'font-weight: 700'#10'view-' +
      'transition-name: none'#10#10'display: inline'#10'font-style: italic'#10'view-transition-name: none'#10 +
      #10'display: inline'#10'text-decoration: underline'#10'text-decoration-line: underline'#10'view-trans' +
      'ition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10#10'display: inline'#10'text-d' +
      'ecoration: line-through'#10'text-decoration-line: line-through'#10'view-transition-name: none'#10'-w' +
      'ebkit-text-decorations-in-effect: line-through'#10#10'display: inline'#10'font-size: 13.3333px'#10'v' +
      'iew-transition-name: none'#10#10'display: inline'#10'font-size: 19.2px'#10'view-transition-name: non' +
      'e'#10#10'display: inline'#10'font-size: 13.3333px'#10'vertical-align: sub'#10'view-transition-name: ' +
      'none'#10#10'display: inline'#10'font-size: 13.3333px'#10'vertical-align: super'#10'view-transition-n' +
      'ame: none'#10#10'background-color: rgb(255, 255, 0)'#10'display: inline'#10'view-transition-name: no' +
      'ne'#10#10'display: inline'#10'view-transition-name: none'#10#10'display: inline'#10'view-transition-' +
      'name: none'#10#10'border-block-end-color: rgb(0, 0, 238)'#10'border-block-start-color: rgb(0, 0, 238' +
      ')'#10'border-bottom-color: rgb(0, 0, 238)'#10'border-inline-end-color: rgb(0, 0, 238)'#10'border-inl' +
      'ine-start-color: rgb(0, 0, 238)'#10'border-left-color: rgb(0, 0, 238)'#10'border-right-color: rgb(0,' +
      ' 0, 238)'#10'border-top-color: rgb(0, 0, 238)'#10'caret-color: rgb(0, 0, 238)'#10'color: rgb(0, 0, 2' +
      '38)'#10'column-rule-color: rgb(0, 0, 238)'#10'cursor: pointer'#10'display: inline'#10'outline-color:' +
      ' rgb(0, 0, 238)'#10'row-rule-color: rgb(0, 0, 238)'#10'text-decoration: underline'#10'text-decoratio' +
      'n-color: rgb(0, 0, 238)'#10'text-decoration-line: underline'#10'text-emphasis-color: rgb(0, 0, 238)'#10 +
      'view-transition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10'-webkit-text-fill-c' +
      'olor: rgb(0, 0, 238)'#10'-webkit-text-stroke-color: rgb(0, 0, 238)'#10#10'display: inline'#10'text-d' +
      'ecoration: underline dotted'#10'text-decoration-line: underline'#10'text-decoration-style: dotted'#10 +
      'view-transition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10#10'direction: rtl'#10 +
      'display: inline'#10'unicode-bidi: isolate-override'#10'view-transition-name: none'#10#10'display: in' +
      'line'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'direction: rtl'#10'display: inl' +
      'ine'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'block-size: 20%'#10'border-block' +
      '-end-style: solid'#10'border-block-end-width: 2px'#10'border-block-start-style: solid'#10'border-blo' +
      'ck-start-width: 2px'#10'border-bottom-style: solid'#10'border-bottom-width: 2px'#10'border-inline-en' +
      'd-style: solid'#10'border-inline-end-width: 2px'#10'border-inline-start-style: solid'#10'border-inli' +
      'ne-start-width: 2px'#10'border-left-style: solid'#10'border-left-width: 2px'#10'border-right-style: ' +
      'solid'#10'border-right-width: 2px'#10'border-top-style: solid'#10'border-top-width: 2px'#10'display:' +
      ' block'#10'float: left'#10'height: 20%'#10'inline-size: 10px'#10'margin-block-end: 4px'#10'margin-bl' +
      'ock-start: 4px'#10'margin-bottom: 4px'#10'margin-inline-end: 3px'#10'margin-inline-start: 3px'#10'ma' +
      'rgin-left: 3px'#10'margin-right: 3px'#10'margin-top: 4px'#10'overflow-block: clip'#10'overflow-clip-' +
      'margin: content-box'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: clip'#10'vertical' +
      '-align: top'#10'view-transition-name: none'#10'width: 10px'#10#10'display: inline'#10'overflow-block' +
      ': clip'#10'overflow-clip-margin: content-box'#10'overflow-inline: clip'#10'overflow-x: clip'#10'over' +
      'flow-y: clip'#10'vertical-align: -webkit-baseline-middle'#10'view-transition-name: none'#10#10'backg' +
      'round-color: rgb(255, 0, 0)'#10'block-size: 3px'#10'border-block-end-color: rgb(255, 0, 0)'#10'borde' +
      'r-block-end-style: solid'#10'border-block-end-width: 1px'#10'border-block-start-color: rgb(255, 0, 0' +
      ')'#10'border-block-start-style: solid'#10'border-block-start-width: 1px'#10'border-bottom-color: rgb' +
      '(255, 0, 0)'#10'border-bottom-style: solid'#10'border-bottom-width: 1px'#10'border-inline-end-color:' +
      ' rgb(255, 0, 0)'#10'border-inline-end-style: solid'#10'border-inline-end-width: 1px'#10'border-inlin' +
      'e-start-color: rgb(255, 0, 0)'#10'border-inline-start-style: solid'#10'border-inline-start-width: 1p' +
      'x'#10'border-left-color: rgb(255, 0, 0)'#10'border-left-style: solid'#10'border-left-width: 1px'#10'b' +
      'order-right-color: rgb(255, 0, 0)'#10'border-right-style: solid'#10'border-right-width: 1px'#10'bord' +
      'er-top-color: rgb(255, 0, 0)'#10'border-top-style: solid'#10'border-top-width: 1px'#10'caret-color: ' +
      'rgb(128, 128, 128)'#10'color: rgb(128, 128, 128)'#10'column-rule-color: rgb(128, 128, 128)'#10'displ' +
      'ay: block'#10'height: 3px'#10'inline-size: 30px'#10'margin-block-end: 8px'#10'margin-block-start: 8p' +
      'x'#10'margin-bottom: 8px'#10'margin-inline-end: auto'#10'margin-inline-start: auto'#10'margin-left: ' +
      'auto'#10'margin-right: auto'#10'margin-top: 8px'#10'outline-color: rgb(128, 128, 128)'#10'overflow-b' +
      'lock: hidden'#10'overflow-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: hidden'#10'row-rule-' +
      'color: rgb(128, 128, 128)'#10'text-decoration-color: rgb(128, 128, 128)'#10'text-emphasis-color: rgb' +
      '(128, 128, 128)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'width: 30px'#10'-webkit' +
      '-text-fill-color: rgb(128, 128, 128)'#10'-webkit-text-stroke-color: rgb(128, 128, 128)'#10#10'appear' +
      'ance: auto'#10'background-color: rgb(255, 255, 255)'#10'border-block-end-color: rgb(118, 118, 118)'#10 +
      'border-block-end-style: inset'#10'border-block-end-width: 2px'#10'border-block-start-color: rgb(118,' +
      ' 118, 118)'#10'border-block-start-style: inset'#10'border-block-start-width: 2px'#10'border-bottom-c' +
      'olor: rgb(118, 118, 118)'#10'border-bottom-style: inset'#10'border-bottom-width: 2px'#10'border-inli' +
      'ne-end-color: rgb(118, 118, 118)'#10'border-inline-end-style: inset'#10'border-inline-end-width: 2px' +
      #10'border-inline-start-color: rgb(118, 118, 118)'#10'border-inline-start-style: inset'#10'border-inl' +
      'ine-start-width: 2px'#10'border-left-color: rgb(118, 118, 118)'#10'border-left-style: inset'#10'bord' +
      'er-left-width: 2px'#10'border-right-color: rgb(118, 118, 118)'#10'border-right-style: inset'#10'bord' +
      'er-right-width: 2px'#10'border-top-color: rgb(118, 118, 118)'#10'border-top-style: inset'#10'border-' +
      'top-width: 2px'#10'cursor: text'#10'display: inline-block'#10'font-family: Arial'#10'font-size: 13.3' +
      '333px'#10'overflow-block: clip'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: clip'#10 +
      'padding-block-end: 1px'#10'padding-block-start: 1px'#10'padding-bottom: 1px'#10'padding-inline-end: ' +
      '2px'#10'padding-inline-start: 2px'#10'padding-left: 2px'#10'padding-right: 2px'#10'padding-top: 1px'#10 +
      'view-transition-name: none'#10#10'appearance: auto'#10'box-sizing: border-box'#10'cursor: default'#10 +
      'display: inline-block'#10'font-family: Arial'#10'font-size: 13.3333px'#10'margin-block-end: 3px'#10'm' +
      'argin-block-start: 3px'#10'margin-bottom: 3px'#10'margin-inline-end: 3px'#10'margin-inline-start: 4p' +
      'x'#10'margin-left: 4px'#10'margin-right: 3px'#10'margin-top: 3px'#10'view-transition-name: none'#10#10 +
      'appearance: auto'#10'background-color: rgb(239, 239, 239)'#10'border-block-end-style: outset'#10'bor' +
      'der-block-end-width: 2px'#10'border-block-start-style: outset'#10'border-block-start-width: 2px'#10'b' +
      'order-bottom-style: outset'#10'border-bottom-width: 2px'#10'border-inline-end-style: outset'#10'bord' +
      'er-inline-end-width: 2px'#10'border-inline-start-style: outset'#10'border-inline-start-width: 2px'#10 +
      'border-left-style: outset'#10'border-left-width: 2px'#10'border-right-style: outset'#10'border-right' +
      '-width: 2px'#10'border-top-style: outset'#10'border-top-width: 2px'#10'box-sizing: border-box'#10'cu' +
      'rsor: default'#10'display: inline-block'#10'font-family: Arial'#10'font-size: 13.3333px'#10'overflow' +
      '-block: clip'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: clip'#10'padding-block-e' +
      'nd: 1px'#10'padding-block-start: 1px'#10'padding-bottom: 1px'#10'padding-inline-end: 6px'#10'padding' +
      '-inline-start: 6px'#10'padding-left: 6px'#10'padding-right: 6px'#10'padding-top: 1px'#10'text-align:' +
      ' center'#10'text-wrap-mode: nowrap'#10'user-select: none'#10'view-transition-name: none'#10'white-sp' +
      'ace-collapse: preserve'#10#10'cursor: default'#10'font-family: Arial'#10'font-size: 13.3333px'#10'ov' +
      'erflow-block: clip'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: clip'#10'view-tran' +
      'sition-name: none'#10#10'appearance: auto'#10'background-color: rgb(255, 255, 255)'#10'border-block-' +
      'end-color: rgb(157, 150, 142)'#10'border-block-start-color: rgb(157, 150, 142)'#10'border-bottom-col' +
      'or: rgb(157, 150, 142)'#10'border-inline-end-color: rgb(157, 150, 142)'#10'border-inline-start-color' +
      ': rgb(157, 150, 142)'#10'border-left-color: rgb(157, 150, 142)'#10'border-right-color: rgb(157, 150,' +
      ' 142)'#10'border-top-color: rgb(157, 150, 142)'#10'caret-color: rgb(157, 150, 142)'#10'color: rgb(15' +
      '7, 150, 142)'#10'column-rule-color: rgb(157, 150, 142)'#10'cursor: default'#10'display: inline-block' +
      #10'font-family: Arial'#10'font-size: 13.3333px'#10'margin-block-end: 2px'#10'margin-block-start: 2px' +
      #10'margin-bottom: 2px'#10'margin-inline-end: 2px'#10'margin-inline-start: 2px'#10'margin-left: 2px'#10 +
      'margin-right: 2px'#10'margin-top: 2px'#10'outline-color: rgb(157, 150, 142)'#10'row-rule-color: rgb(' +
      '157, 150, 142)'#10'text-decoration-color: rgb(157, 150, 142)'#10'text-emphasis-color: rgb(157, 150, ' +
      '142)'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(157, 150, 142)'#10'-webkit-text' +
      '-stroke-color: rgb(157, 150, 142)'#10#10'appearance: auto'#10'background-color: rgba(239, 239, 239, ' +
      '0.3)'#10'border-block-end-color: rgba(118, 118, 118, 0.3)'#10'border-block-end-style: inset'#10'bord' +
      'er-block-end-width: 2px'#10'border-block-start-color: rgba(118, 118, 118, 0.3)'#10'border-block-star' +
      't-style: inset'#10'border-block-start-width: 2px'#10'border-bottom-color: rgba(118, 118, 118, 0.3)'#10 +
      'border-bottom-style: inset'#10'border-bottom-width: 2px'#10'border-inline-end-color: rgba(118, 118, ' +
      '118, 0.3)'#10'border-inline-end-style: inset'#10'border-inline-end-width: 2px'#10'border-inline-star' +
      't-color: rgba(118, 118, 118, 0.3)'#10'border-inline-start-style: inset'#10'border-inline-start-width' +
      ': 2px'#10'border-left-color: rgba(118, 118, 118, 0.3)'#10'border-left-style: inset'#10'border-left-w' +
      'idth: 2px'#10'border-right-color: rgba(118, 118, 118, 0.3)'#10'border-right-style: inset'#10'border-' +
      'right-width: 2px'#10'border-top-color: rgba(118, 118, 118, 0.3)'#10'border-top-style: inset'#10'bord' +
      'er-top-width: 2px'#10'caret-color: rgb(84, 84, 84)'#10'color: rgb(84, 84, 84)'#10'column-rule-color:' +
      ' rgb(84, 84, 84)'#10'cursor: default'#10'display: inline-block'#10'font-family: Arial'#10'font-size:' +
      ' 13.3333px'#10'outline-color: rgb(84, 84, 84)'#10'overflow-block: clip'#10'overflow-inline: clip'#10 +
      'overflow-x: clip'#10'overflow-y: clip'#10'padding-block-end: 1px'#10'padding-block-start: 1px'#10'pa' +
      'dding-bottom: 1px'#10'padding-inline-end: 2px'#10'padding-inline-start: 2px'#10'padding-left: 2px'#10 +
      'padding-right: 2px'#10'padding-top: 1px'#10'row-rule-color: rgb(84, 84, 84)'#10'text-decoration-colo' +
      'r: rgb(84, 84, 84)'#10'text-emphasis-color: rgb(84, 84, 84)'#10'view-transition-name: none'#10'-webk' +
      'it-text-fill-color: rgb(84, 84, 84)'#10'-webkit-text-stroke-color: rgb(84, 84, 84)'#10#10'appearance' +
      ': auto'#10'background-color: rgb(239, 239, 239)'#10'border-block-end-style: outset'#10'border-block-' +
      'end-width: 2px'#10'border-block-start-style: outset'#10'border-block-start-width: 2px'#10'border-bot' +
      'tom-style: outset'#10'border-bottom-width: 2px'#10'border-inline-end-style: outset'#10'border-inline' +
      '-end-width: 2px'#10'border-inline-start-style: outset'#10'border-inline-start-width: 2px'#10'border-' +
      'left-style: outset'#10'border-left-width: 2px'#10'border-right-style: outset'#10'border-right-width:' +
      ' 2px'#10'border-top-style: outset'#10'border-top-width: 2px'#10'box-sizing: border-box'#10'cursor: d' +
      'efault'#10'display: inline-block'#10'font-family: Arial'#10'font-size: 13.3333px'#10'padding-block-e' +
      'nd: 1px'#10'padding-block-start: 1px'#10'padding-bottom: 1px'#10'padding-inline-end: 6px'#10'padding' +
      '-inline-start: 6px'#10'padding-left: 6px'#10'padding-right: 6px'#10'padding-top: 1px'#10'text-align:' +
      ' center'#10'view-transition-name: none'#10#10'appearance: auto'#10'background-color: rgba(239, 239, ' +
      '239, 0.3)'#10'border-block-end-color: rgba(118, 118, 118, 0.3)'#10'border-block-end-style: outset'#10 +
      'border-block-end-width: 2px'#10'border-block-start-color: rgba(118, 118, 118, 0.3)'#10'border-block-' +
      'start-style: outset'#10'border-block-start-width: 2px'#10'border-bottom-color: rgba(118, 118, 118, 0' +
      '.3)'#10'border-bottom-style: outset'#10'border-bottom-width: 2px'#10'border-inline-end-color: rgba(1' +
      '18, 118, 118, 0.3)'#10'border-inline-end-style: outset'#10'border-inline-end-width: 2px'#10'border-i' +
      'nline-start-color: rgba(118, 118, 118, 0.3)'#10'border-inline-start-style: outset'#10'border-inline-' +
      'start-width: 2px'#10'border-left-color: rgba(118, 118, 118, 0.3)'#10'border-left-style: outset'#10'b' +
      'order-left-width: 2px'#10'border-right-color: rgba(118, 118, 118, 0.3)'#10'border-right-style: outse' +
      't'#10'border-right-width: 2px'#10'border-top-color: rgba(118, 118, 118, 0.3)'#10'border-top-style: o' +
      'utset'#10'border-top-width: 2px'#10'box-sizing: border-box'#10'caret-color: rgba(16, 16, 16, 0.3)'#10 +
      'color: rgba(16, 16, 16, 0.3)'#10'column-rule-color: rgba(16, 16, 16, 0.3)'#10'cursor: default'#10'di' +
      'splay: inline-block'#10'font-family: Arial'#10'font-size: 13.3333px'#10'outline-color: rgba(16, 16, ' +
      '16, 0.3)'#10'padding-block-end: 1px'#10'padding-block-start: 1px'#10'padding-bottom: 1px'#10'padding' +
      '-inline-end: 6px'#10'padding-inline-start: 6px'#10'padding-left: 6px'#10'padding-right: 6px'#10'padd' +
      'ing-top: 1px'#10'row-rule-color: rgba(16, 16, 16, 0.3)'#10'text-align: center'#10'text-decoration-co' +
      'lor: rgba(16, 16, 16, 0.3)'#10'text-emphasis-color: rgba(16, 16, 16, 0.3)'#10'view-transition-name: ' +
      'none'#10'-webkit-text-fill-color: rgba(16, 16, 16, 0.3)'#10'-webkit-text-stroke-color: rgba(16, 16, ' +
      '16, 0.3)'#10#10'appearance: auto'#10'background-color: rgb(255, 255, 255)'#10'border-block-end-color' +
      ': rgb(118, 118, 118)'#10'border-block-end-style: solid'#10'border-block-end-width: 1px'#10'border-bl' +
      'ock-start-color: rgb(118, 118, 118)'#10'border-block-start-style: solid'#10'border-block-start-width' +
      ': 1px'#10'border-bottom-color: rgb(118, 118, 118)'#10'border-bottom-style: solid'#10'border-bottom-w' +
      'idth: 1px'#10'border-inline-end-color: rgb(118, 118, 118)'#10'border-inline-end-style: solid'#10'bor' +
      'der-inline-end-width: 1px'#10'border-inline-start-color: rgb(118, 118, 118)'#10'border-inline-start-' +
      'style: solid'#10'border-inline-start-width: 1px'#10'border-left-color: rgb(118, 118, 118)'#10'border' +
      '-left-style: solid'#10'border-left-width: 1px'#10'border-right-color: rgb(118, 118, 118)'#10'border-' +
      'right-style: solid'#10'border-right-width: 1px'#10'border-top-color: rgb(118, 118, 118)'#10'border-t' +
      'op-style: solid'#10'border-top-width: 1px'#10'cursor: text'#10'display: inline-block'#10'font-family' +
      ': monospace'#10'font-size: 13.3333px'#10'overflow-block: auto'#10'overflow-inline: auto'#10'overflow' +
      '-wrap: break-word'#10'overflow-x: auto'#10'overflow-y: auto'#10'padding-block-end: 2px'#10'padding-b' +
      'lock-start: 2px'#10'padding-bottom: 2px'#10'padding-inline-end: 2px'#10'padding-inline-start: 2px'#10 +
      'padding-left: 2px'#10'padding-right: 2px'#10'padding-top: 2px'#10'resize: both'#10'view-transition-n' +
      'ame: none'#10'white-space-collapse: preserve'#10#10'border-block-end-color: rgb(239, 239, 239)'#10'b' +
      'order-block-end-style: groove'#10'border-block-end-width: 2px'#10'border-block-start-color: rgb(239,' +
      ' 239, 239)'#10'border-block-start-style: groove'#10'border-block-start-width: 2px'#10'border-bottom-' +
      'color: rgb(239, 239, 239)'#10'border-bottom-style: groove'#10'border-bottom-width: 2px'#10'border-in' +
      'line-end-color: rgb(239, 239, 239)'#10'border-inline-end-style: groove'#10'border-inline-end-width: ' +
      '2px'#10'border-inline-start-color: rgb(239, 239, 239)'#10'border-inline-start-style: groove'#10'bord' +
      'er-inline-start-width: 2px'#10'border-left-color: rgb(239, 239, 239)'#10'border-left-style: groove'#10 +
      'border-left-width: 2px'#10'border-right-color: rgb(239, 239, 239)'#10'border-right-style: groove'#10 +
      'border-right-width: 2px'#10'border-top-color: rgb(239, 239, 239)'#10'border-top-style: groove'#10'bo' +
      'rder-top-width: 2px'#10'display: block'#10'margin-inline-end: 2px'#10'margin-inline-start: 2px'#10'm' +
      'argin-left: 2px'#10'margin-right: 2px'#10'min-inline-size: min-content'#10'min-width: min-content'#10 +
      'padding-block-end: 10px'#10'padding-block-start: 5.6px'#10'padding-bottom: 10px'#10'padding-inline-e' +
      'nd: 12px'#10'padding-inline-start: 12px'#10'padding-left: 12px'#10'padding-right: 12px'#10'padding-t' +
      'op: 5.6px'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-end: 2px'#10'paddi' +
      'ng-inline-start: 2px'#10'padding-left: 2px'#10'padding-right: 2px'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'view-transition-name: none'#10#10'counter-increment' +
      ': list-item 0'#10'display: list-item'#10'list-style-position: inside'#10'list-style-type: disclosure' +
      '-closed'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-color: rgb(255, 2' +
      '55, 255)'#10'block-size: fit-content'#10'border-block-end-style: solid'#10'border-block-end-width: 3' +
      'px'#10'border-block-start-style: solid'#10'border-block-start-width: 3px'#10'border-bottom-style: so' +
      'lid'#10'border-bottom-width: 3px'#10'border-inline-end-style: solid'#10'border-inline-end-width: 3px' +
      #10'border-inline-start-style: solid'#10'border-inline-start-width: 3px'#10'border-left-style: solid'#10 +
      'border-left-width: 3px'#10'border-right-style: solid'#10'border-right-width: 3px'#10'border-top-styl' +
      'e: solid'#10'border-top-width: 3px'#10'height: fit-content'#10'inline-size: fit-content'#10'inset-in' +
      'line-end: 0px'#10'inset-inline-start: 0px'#10'left: 0px'#10'margin-block-end: auto'#10'margin-block-' +
      'start: auto'#10'margin-bottom: auto'#10'margin-inline-end: auto'#10'margin-inline-start: auto'#10'ma' +
      'rgin-left: auto'#10'margin-right: auto'#10'margin-top: auto'#10'padding-block-end: 16px'#10'padding-' +
      'block-start: 16px'#10'padding-bottom: 16px'#10'padding-inline-end: 16px'#10'padding-inline-start: 16' +
      'px'#10'padding-left: 16px'#10'padding-right: 16px'#10'padding-top: 16px'#10'position: absolute'#10'r' +
      'ight: 0px'#10'view-transition-name: none'#10'width: fit-content'#10#10'background-color: rgb(255, 25' +
      '5, 255)'#10'block-size: fit-content'#10'border-block-end-style: solid'#10'border-block-end-width: 3p' +
      'x'#10'border-block-start-style: solid'#10'border-block-start-width: 3px'#10'border-bottom-style: sol' +
      'id'#10'border-bottom-width: 3px'#10'border-inline-end-style: solid'#10'border-inline-end-width: 3px'#10 +
      'border-inline-start-style: solid'#10'border-inline-start-width: 3px'#10'border-left-style: solid'#10 +
      'border-left-width: 3px'#10'border-right-style: solid'#10'border-right-width: 3px'#10'border-top-styl' +
      'e: solid'#10'border-top-width: 3px'#10'display: block'#10'height: fit-content'#10'inline-size: fit-c' +
      'ontent'#10'inset-inline-end: 0px'#10'inset-inline-start: 0px'#10'left: 0px'#10'margin-block-end: aut' +
      'o'#10'margin-block-start: auto'#10'margin-bottom: auto'#10'margin-inline-end: auto'#10'margin-inline' +
      '-start: auto'#10'margin-left: auto'#10'margin-right: auto'#10'margin-top: auto'#10'padding-block-end' +
      ': 16px'#10'padding-block-start: 16px'#10'padding-bottom: 16px'#10'padding-inline-end: 16px'#10'paddi' +
      'ng-inline-start: 16px'#10'padding-left: 16px'#10'padding-right: 16px'#10'padding-top: 16px'#10'posit' +
      'ion: absolute'#10'right: 0px'#10'view-transition-name: none'#10'width: fit-content'#10#10'display: r' +
      'uby'#10'view-transition-name: none'#10#10'view-transition-name: none'#10#10'display: ruby-text'#10'f' +
      'ont-size: 8px'#10'view-transition-name: none'#10#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'content-visibility: hidden'#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'aspect-ratio: auto 30 / 20'#10'display: inline'#10'overflow-block: clip'#10'ov' +
      'erflow-clip-margin: content-box'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: clip'#10 +
      'view-transition-name: none'#10#10'display: inline'#10'object-fit: contain'#10'overflow-block: clip'#10 +
      'overflow-clip-margin: content-box'#10'overflow-inline: clip'#10'overflow-x: clip'#10'overflow-y: cli' +
      'p'#10'view-transition-name: none'#10#10'appearance: auto'#10'block-size: 16px'#10'box-sizing: border' +
      '-box'#10'display: inline-block'#10'height: 16px'#10'inline-size: 80px'#10'vertical-align: -3.2px'#10 +
      'view-transition-name: none'#10'width: 80px'#10#10'block-size: 30px'#10'display: inline'#10'height: 3' +
      '0px'#10'inline-size: 20px'#10'overflow-block: hidden'#10'overflow-clip-margin: content-box'#10'overf' +
      'low-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: hidden'#10'view-transition-name: none'#10'w' +
      'idth: 20px'#10#10'display: inline'#10'fill: rgb(255, 0, 0)'#10'stroke-width: 2px'#10'transform-origi' +
      'n: 0px 0px'#10'view-transition-name: none'#10#10'block-size: 50%'#10'display: inline'#10'fill: rgb(2' +
      '55, 0, 0)'#10'height: 50%'#10'inline-size: 1px'#10'opacity: 0.3'#10'rx: 0.2px'#10'stroke-width: 2px'#10 +
      'transform-origin: 0px 0px'#10'view-transition-name: none'#10'width: 1px'#10'x: 1px'#10#10'display: b' +
      'lock'#10'fill: rgb(255, 0, 0)'#10'font-size: 4px'#10'stroke-width: 2px'#10'text-anchor: end'#10'text' +
      '-wrap-mode: nowrap'#10'transform-origin: 0px 0px'#10'view-transition-name: none'#10#10'display: bloc' +
      'k math'#10'font-family: math'#10'view-transition-name: none'#10#10'display: block math'#10'font-fami' +
      'ly: math'#10'text-transform: math-auto'#10'view-transition-name: none'#10#10'display: block math'#10 +
      'font-family: math'#10'padding-inline-end: 1px'#10'padding-inline-start: 1px'#10'padding-left: 1px'#10 +
      'padding-right: 1px'#10'view-transition-name: none'#10#10'display: block math'#10'font-family: math'#10 +
      'math-style: compact'#10'text-transform: math-auto'#10'view-transition-name: none'#10#10'display: blo' +
      'ck math'#10'font-family: math'#10'math-shift: compact'#10'math-style: compact'#10'view-transition-na' +
      'me: none'#10#10'display: inline-block'#10'inline-size: stretch'#10'overflow-block: hidden'#10'overfl' +
      'ow-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: hidden'#10'text-wrap-mode: nowrap'#10'view-' +
      'transition-name: none'#10'width: stretch'#10#10'display: inline'#10'text-wrap-mode: nowrap'#10'view-' +
      'transition-name: none'#10#10'display: inline'#10'view-transition-name: none'#10#10'clear: both'#10'd' +
      'isplay: inline'#10'view-transition-name: none'#10#10'display: inline'#10'view-transition-name: none'#10 +
      #10'view-transition-name: none'),
    { quirks }
    (Html: '<body bgcolor=#eee text=333333 link=green leftmargin=3 topmargin=0>'#10'<style>p { width: 20; margin' +
      ': 5 } h3 { font: 12 serif; color: 00ff00 }</style>'#10'<p>1</p><h3>2</h3><font size=7 color=#f00><b>' +
      '3</b><table><tr><td>4</td></tr></table></font><a href=x>5</a>'#10'<table style="text-align: center; ' +
      'font-size: 30px"><tr><td>6</td></tr></table><form>7</form><li>8</li>'#10;
    Styles: 'accent-color: auto'#10'align-content: normal'#10'align-items: normal'#10'align-self: auto'#10'alignm' +
      'ent-baseline: auto'#10'anchor-name: none'#10'anchor-scope: none'#10'animation-composition: replace'#10 +
      'animation-delay: 0s'#10'animation-direction: normal'#10'animation-duration: 0s'#10'animation-fill-mo' +
      'de: none'#10'animation-iteration-count: 1'#10'animation-name: none'#10'animation-play-state: running' +
      #10'animation-range-end: normal'#10'animation-range-start: normal'#10'animation-timeline: auto'#10'an' +
      'imation-timing-function: ease'#10'animation-trigger: none'#10'app-region: none'#10'appearance: none'#10 +
      'aspect-ratio: auto'#10'backdrop-filter: none'#10'backface-visibility: visible'#10'background-attachm' +
      'ent: scroll'#10'background-blend-mode: normal'#10'background-clip: border-box'#10'background-color: ' +
      'rgba(0, 0, 0, 0)'#10'background-image: none'#10'background-origin: padding-box'#10'background-positi' +
      'on: 0% 0%'#10'background-repeat: repeat'#10'background-size: auto'#10'baseline-shift: 0px'#10'baseli' +
      'ne-source: auto'#10'block-size: auto'#10'border-block-end-color: rgb(0, 0, 0)'#10'border-block-end-s' +
      'tyle: none'#10'border-block-end-width: 0px'#10'border-block-start-color: rgb(0, 0, 0)'#10'border-blo' +
      'ck-start-style: none'#10'border-block-start-width: 0px'#10'border-bottom-color: rgb(0, 0, 0)'#10'bor' +
      'der-bottom-left-radius: 0px'#10'border-bottom-right-radius: 0px'#10'border-bottom-style: none'#10'bo' +
      'rder-bottom-width: 0px'#10'border-collapse: separate'#10'border-end-end-radius: 0px'#10'border-end-s' +
      'tart-radius: 0px'#10'border-image-outset: 0'#10'border-image-repeat: stretch'#10'border-image-slice:' +
      ' 100%'#10'border-image-source: none'#10'border-image-width: 1'#10'border-inline-end-color: rgb(0, 0,' +
      ' 0)'#10'border-inline-end-style: none'#10'border-inline-end-width: 0px'#10'border-inline-start-color' +
      ': rgb(0, 0, 0)'#10'border-inline-start-style: none'#10'border-inline-start-width: 0px'#10'border-lef' +
      't-color: rgb(0, 0, 0)'#10'border-left-style: none'#10'border-left-width: 0px'#10'border-right-color:' +
      ' rgb(0, 0, 0)'#10'border-right-style: none'#10'border-right-width: 0px'#10'border-shape: none'#10'bo' +
      'rder-start-end-radius: 0px'#10'border-start-start-radius: 0px'#10'border-top-color: rgb(0, 0, 0)'#10 +
      'border-top-left-radius: 0px'#10'border-top-right-radius: 0px'#10'border-top-style: none'#10'border-t' +
      'op-width: 0px'#10'bottom: auto'#10'box-decoration-break: slice'#10'box-shadow: none'#10'box-sizing: ' +
      'content-box'#10'break-after: auto'#10'break-before: auto'#10'break-inside: auto'#10'buffered-renderi' +
      'ng: auto'#10'caption-side: top'#10'caret-animation: auto'#10'caret-color: rgb(0, 0, 0)'#10'caret-sha' +
      'pe: auto'#10'clear: none'#10'clip: auto'#10'clip-path: none'#10'clip-rule: nonzero'#10'color: rgb(0,' +
      ' 0, 0)'#10'color-interpolation: srgb'#10'color-interpolation-filters: linearrgb'#10'color-rendering:' +
      ' auto'#10'color-scheme: normal'#10'column-count: auto'#10'column-fill: balance'#10'column-gap: norma' +
      'l'#10'column-height: auto'#10'column-rule-break: normal'#10'column-rule-color: rgb(0, 0, 0)'#10'colu' +
      'mn-rule-inset-cap-end: 0px'#10'column-rule-inset-cap-start: 0px'#10'column-rule-inset-junction-end: ' +
      '0px'#10'column-rule-inset-junction-start: 0px'#10'column-rule-style: none'#10'column-rule-visibility' +
      '-items: normal'#10'column-rule-width: 3px'#10'column-span: none'#10'column-width: auto'#10'column-wr' +
      'ap: auto'#10'contain: none'#10'contain-intrinsic-block-size: none'#10'contain-intrinsic-height: none' +
      #10'contain-intrinsic-inline-size: none'#10'contain-intrinsic-size: none'#10'contain-intrinsic-width:' +
      ' none'#10'container-name: none'#10'container-type: normal'#10'content: normal'#10'content-visibility' +
      ': visible'#10'corner-bottom-left-shape: round'#10'corner-bottom-right-shape: round'#10'corner-end-en' +
      'd-shape: round'#10'corner-end-start-shape: round'#10'corner-start-end-shape: round'#10'corner-start-' +
      'start-shape: round'#10'corner-top-left-shape: round'#10'corner-top-right-shape: round'#10'counter-in' +
      'crement: none'#10'counter-reset: none'#10'counter-set: none'#10'cursor: auto'#10'cx: 0px'#10'cy: 0px' +
      #10'd: none'#10'direction: ltr'#10'display: none'#10'dominant-baseline: auto'#10'dynamic-range-limit:' +
      ' no-limit'#10'empty-cells: show'#10'field-sizing: fixed'#10'fill: rgb(0, 0, 0)'#10'fill-opacity: 1'#10 +
      'fill-rule: nonzero'#10'filter: none'#10'flex-basis: auto'#10'flex-direction: row'#10'flex-grow: 0'#10 +
      'flex-line-count: 1'#10'flex-shrink: 1'#10'flex-wrap: nowrap'#10'float: none'#10'flood-color: rgb(0, ' +
      '0, 0)'#10'flood-opacity: 1'#10'font-family: "Times New Roman"'#10'font-feature-settings: normal'#10'f' +
      'ont-kerning: auto'#10'font-language-override: normal'#10'font-optical-sizing: auto'#10'font-palette:' +
      ' normal'#10'font-size: 16px'#10'font-size-adjust: none'#10'font-stretch: 100%'#10'font-style: normal' +
      #10'font-synthesis-small-caps: auto'#10'font-synthesis-style: auto'#10'font-synthesis-weight: auto'#10 +
      'font-variant: normal'#10'font-variant-alternates: normal'#10'font-variant-caps: normal'#10'font-vari' +
      'ant-east-asian: normal'#10'font-variant-emoji: normal'#10'font-variant-ligatures: normal'#10'font-va' +
      'riant-numeric: normal'#10'font-variant-position: normal'#10'font-variation-settings: normal'#10'font' +
      '-weight: 400'#10'forced-color-adjust: auto'#10'grid-auto-columns: auto'#10'grid-auto-flow: row'#10'g' +
      'rid-auto-rows: auto'#10'grid-column-end: auto'#10'grid-column-start: auto'#10'grid-row-end: auto'#10 +
      'grid-row-start: auto'#10'grid-template-areas: none'#10'grid-template-columns: none'#10'grid-template' +
      '-rows: none'#10'height: auto'#10'hyphenate-character: auto'#10'hyphenate-limit-chars: auto'#10'hyphe' +
      'ns: manual'#10'image-orientation: from-image'#10'image-rendering: auto'#10'initial-letter: normal'#10 +
      'inline-size: auto'#10'inset-block-end: auto'#10'inset-block-start: auto'#10'inset-inline-end: auto'#10 +
      'inset-inline-start: auto'#10'interactivity: auto'#10'interest-delay-end: normal'#10'interest-delay-s' +
      'tart: normal'#10'interpolate-size: numeric-only'#10'isolation: auto'#10'justify-content: normal'#10'j' +
      'ustify-items: normal'#10'justify-self: auto'#10'left: auto'#10'letter-spacing: normal'#10'lighting-c' +
      'olor: rgb(255, 255, 255)'#10'line-break: auto'#10'line-height: normal'#10'list-style-image: none'#10 +
      'list-style-position: outside'#10'list-style-type: disc'#10'margin-block-end: 0px'#10'margin-block-st' +
      'art: 0px'#10'margin-bottom: 0px'#10'margin-inline-end: 0px'#10'margin-inline-start: 0px'#10'margin-l' +
      'eft: 0px'#10'margin-right: 0px'#10'margin-top: 0px'#10'marker-end: none'#10'marker-mid: none'#10'mar' +
      'ker-start: none'#10'mask-clip: border-box'#10'mask-composite: add'#10'mask-image: none'#10'mask-mode' +
      ': match-source'#10'mask-origin: border-box'#10'mask-position: 0% 0%'#10'mask-repeat: repeat'#10'mask' +
      '-size: auto'#10'mask-type: luminance'#10'math-depth: 0'#10'math-shift: normal'#10'math-style: normal' +
      #10'max-block-size: none'#10'max-height: none'#10'max-inline-size: none'#10'max-width: none'#10'min-b' +
      'lock-size: 0px'#10'min-height: 0px'#10'min-inline-size: 0px'#10'min-width: 0px'#10'mix-blend-mode: n' +
      'ormal'#10'object-fit: fill'#10'object-position: 50% 50%'#10'object-view-box: none'#10'offset-anchor:' +
      ' auto'#10'offset-distance: 0px'#10'offset-path: none'#10'offset-position: normal'#10'offset-rotate: ' +
      'auto 0deg'#10'opacity: 1'#10'order: 0'#10'orphans: 2'#10'outline-color: rgb(0, 0, 0)'#10'outline-off' +
      'set: 0px'#10'outline-style: none'#10'outline-width: 3px'#10'overflow-anchor: auto'#10'overflow-block' +
      ': visible'#10'overflow-clip-margin: 0px'#10'overflow-inline: visible'#10'overflow-wrap: normal'#10'o' +
      'verflow-x: visible'#10'overflow-y: visible'#10'overlay: none'#10'overscroll-behavior-block: auto'#10 +
      'overscroll-behavior-inline: auto'#10'overscroll-behavior-x: auto'#10'overscroll-behavior-y: auto'#10 +
      'padding-block-end: 0px'#10'padding-block-start: 0px'#10'padding-bottom: 0px'#10'padding-inline-end: ' +
      '0px'#10'padding-inline-start: 0px'#10'padding-left: 0px'#10'padding-right: 0px'#10'padding-top: 0px'#10 +
      'paint-order: normal'#10'perspective: none'#10'perspective-origin: 50% 50%'#10'pointer-events: auto'#10 +
      'position: static'#10'position-anchor: none'#10'position-area: none'#10'position-try-fallbacks: none'#10 +
      'position-try-order: normal'#10'position-visibility: anchors-visible'#10'print-color-adjust: economy'#10 +
      'quotes: auto'#10'r: 0px'#10'reading-flow: normal'#10'reading-order: 0'#10'resize: none'#10'right: au' +
      'to'#10'rotate: none'#10'row-gap: normal'#10'row-rule-break: normal'#10'row-rule-color: rgb(0, 0, 0)'#10 +
      'row-rule-inset-cap-end: 0px'#10'row-rule-inset-cap-start: 0px'#10'row-rule-inset-junction-end: 0px'#10 +
      'row-rule-inset-junction-start: 0px'#10'row-rule-style: none'#10'row-rule-visibility-items: normal'#10 +
      'row-rule-width: 3px'#10'ruby-align: space-around'#10'ruby-position: over'#10'rule-overlap: row-over-' +
      'column'#10'rx: auto'#10'ry: auto'#10'scale: none'#10'scroll-behavior: auto'#10'scroll-initial-target' +
      ': none'#10'scroll-margin-block-end: 0px'#10'scroll-margin-block-start: 0px'#10'scroll-margin-bottom:' +
      ' 0px'#10'scroll-margin-inline-end: 0px'#10'scroll-margin-inline-start: 0px'#10'scroll-margin-left: 0' +
      'px'#10'scroll-margin-right: 0px'#10'scroll-margin-top: 0px'#10'scroll-marker-group: none'#10'scroll-' +
      'padding-block-end: auto'#10'scroll-padding-block-start: auto'#10'scroll-padding-bottom: auto'#10'scr' +
      'oll-padding-inline-end: auto'#10'scroll-padding-inline-start: auto'#10'scroll-padding-left: auto'#10 +
      'scroll-padding-right: auto'#10'scroll-padding-top: auto'#10'scroll-snap-align: none'#10'scroll-snap-' +
      'stop: normal'#10'scroll-snap-type: none'#10'scroll-target-group: none'#10'scroll-timeline-axis: bloc' +
      'k'#10'scroll-timeline-name: none'#10'scrollbar-color: auto'#10'scrollbar-gutter: auto'#10'scrollbar-' +
      'width: auto'#10'shape-image-threshold: 0'#10'shape-margin: 0px'#10'shape-outside: none'#10'shape-ren' +
      'dering: auto'#10'speak: normal'#10'stop-color: rgb(0, 0, 0)'#10'stop-opacity: 1'#10'stroke: none'#10 +
      'stroke-dasharray: none'#10'stroke-dashoffset: 0px'#10'stroke-linecap: butt'#10'stroke-linejoin: mite' +
      'r'#10'stroke-miterlimit: 4'#10'stroke-opacity: 1'#10'stroke-width: 1px'#10'tab-size: 8'#10'table-lay' +
      'out: auto'#10'text-align: start'#10'text-align-last: auto'#10'text-anchor: start'#10'text-autospace:' +
      ' no-autospace'#10'text-box-edge: auto'#10'text-box-trim: none'#10'text-combine-upright: none'#10'tex' +
      't-decoration: none'#10'text-decoration-color: rgb(0, 0, 0)'#10'text-decoration-line: none'#10'text-d' +
      'ecoration-skip-ink: auto'#10'text-decoration-style: solid'#10'text-decoration-thickness: auto'#10'te' +
      'xt-emphasis-color: rgb(0, 0, 0)'#10'text-emphasis-position: over'#10'text-emphasis-style: none'#10't' +
      'ext-fit: none'#10'text-indent: 0px'#10'text-justify: auto'#10'text-orientation: mixed'#10'text-overf' +
      'low: clip'#10'text-rendering: auto'#10'text-shadow: none'#10'text-size-adjust: auto'#10'text-spacing' +
      '-trim: normal'#10'text-transform: none'#10'text-underline-offset: auto'#10'text-underline-position: ' +
      'auto'#10'text-wrap-mode: wrap'#10'text-wrap-style: auto'#10'timeline-scope: none'#10'timeline-trigge' +
      'r-activation-range-end: normal'#10'timeline-trigger-activation-range-start: normal'#10'timeline-trig' +
      'ger-active-range-end: auto'#10'timeline-trigger-active-range-start: auto'#10'timeline-trigger-name: ' +
      'none'#10'timeline-trigger-source: auto'#10'top: auto'#10'touch-action: auto'#10'transform: none'#10't' +
      'ransform-box: view-box'#10'transform-origin: 50% 50%'#10'transform-style: flat'#10'transition-behavi' +
      'or: normal'#10'transition-delay: 0s'#10'transition-duration: 0s'#10'transition-property: all'#10'tra' +
      'nsition-timing-function: ease'#10'translate: none'#10'trigger-scope: none'#10'unicode-bidi: normal'#10 +
      'user-select: auto'#10'vector-effect: none'#10'vertical-align: baseline'#10'view-timeline-axis: block' +
      #10'view-timeline-inset: auto'#10'view-timeline-name: none'#10'view-transition-class: none'#10'view-t' +
      'ransition-group: normal'#10'view-transition-name: root'#10'view-transition-scope: none'#10'visibilit' +
      'y: visible'#10'white-space-collapse: collapse'#10'widows: 2'#10'width: auto'#10'will-change: auto'#10 +
      'word-break: normal'#10'word-spacing: 0px'#10'writing-mode: horizontal-tb'#10'x: 0px'#10'y: 0px'#10'z' +
      '-index: auto'#10'zoom: 1'#10'-webkit-border-horizontal-spacing: 0px'#10'-webkit-border-image: none'#10 +
      '-webkit-border-vertical-spacing: 0px'#10'-webkit-box-align: stretch'#10'-webkit-box-decoration-break' +
      ': slice'#10'-webkit-box-direction: normal'#10'-webkit-box-flex: 0'#10'-webkit-box-ordinal-group: 1'#10 +
      '-webkit-box-orient: horizontal'#10'-webkit-box-pack: start'#10'-webkit-box-reflect: none'#10'-webkit' +
      '-font-smoothing: auto'#10'-webkit-line-break: auto'#10'-webkit-line-clamp: none'#10'-webkit-locale: ' +
      'auto'#10'-webkit-mask-box-image: none'#10'-webkit-mask-box-image-outset: 0'#10'-webkit-mask-box-imag' +
      'e-repeat: stretch'#10'-webkit-mask-box-image-slice: 0 fill'#10'-webkit-mask-box-image-source: none'#10 +
      '-webkit-mask-box-image-width: auto'#10'-webkit-mask-position-x: 0%'#10'-webkit-mask-position-y: 0%'#10 +
      '-webkit-rtl-ordering: logical'#10'-webkit-ruby-position: before'#10'-webkit-tap-highlight-color: rgb' +
      'a(0, 0, 0, 0.18)'#10'-webkit-text-combine: none'#10'-webkit-text-decorations-in-effect: none'#10'-we' +
      'bkit-text-fill-color: rgb(0, 0, 0)'#10'-webkit-text-orientation: vertical-right'#10'-webkit-text-sec' +
      'urity: none'#10'-webkit-text-stroke-color: rgb(0, 0, 0)'#10'-webkit-text-stroke-width: 0px'#10'-webk' +
      'it-user-drag: auto'#10'-webkit-user-modify: read-only'#10'-webkit-writing-mode: horizontal-tb'#10#10 +
      'view-transition-name: none'#10#10'background-color: rgb(238, 238, 238)'#10'border-block-end-color: r' +
      'gb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51' +
      ')'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, 51)'#10'bo' +
      'rder-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-color: rgb(5' +
      '1, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51' +
      ', 51, 51)'#10'display: block'#10'margin-inline-end: 3px'#10'margin-inline-start: 3px'#10'margin-left' +
      ': 3px'#10'margin-right: 3px'#10'outline-color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10 +
      'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'view-transition-' +
      'name: none'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 5' +
      '1)'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'b' +
      'order-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-s' +
      'tart-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 5' +
      '1, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51,' +
      ' 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'outline-color: rgb(51, 51, 51)'#10'row-rule-color: r' +
      'gb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10 +
      'view-transition-name: none'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-colo' +
      'r: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(' +
      '51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10 +
      'border-inline-start-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-c' +
      'olor: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'col' +
      'or: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: block'#10'inline-size: 20px'#10 +
      'margin-block-end: 5px'#10'margin-block-start: 5px'#10'margin-bottom: 5px'#10'margin-inline-end: 5px'#10 +
      'margin-inline-start: 5px'#10'margin-left: 5px'#10'margin-right: 5px'#10'margin-top: 5px'#10'outline-' +
      'color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, 51' +
      ')'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      'width: 20px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, ' +
      '51)'#10#10'border-block-end-color: rgb(0, 255, 0)'#10'border-block-start-color: rgb(0, 255, 0)'#10'b' +
      'order-bottom-color: rgb(0, 255, 0)'#10'border-inline-end-color: rgb(0, 255, 0)'#10'border-inline-sta' +
      'rt-color: rgb(0, 255, 0)'#10'border-left-color: rgb(0, 255, 0)'#10'border-right-color: rgb(0, 255, 0' +
      ')'#10'border-top-color: rgb(0, 255, 0)'#10'caret-color: rgb(0, 255, 0)'#10'color: rgb(0, 255, 0)'#10 +
      'column-rule-color: rgb(0, 255, 0)'#10'display: block'#10'font-size: 18.72px'#10'font-weight: 700'#10 +
      'margin-block-end: 18.72px'#10'margin-block-start: 18.72px'#10'margin-bottom: 18.72px'#10'margin-top:' +
      ' 18.72px'#10'outline-color: rgb(0, 255, 0)'#10'row-rule-color: rgb(0, 255, 0)'#10'text-decoration-co' +
      'lor: rgb(0, 255, 0)'#10'text-emphasis-color: rgb(0, 255, 0)'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10'-webkit-text-fill-color: rgb(0, 255, 0)'#10'-webkit-text-stroke-color: rgb(0, 2' +
      '55, 0)'#10#10'border-block-end-color: rgb(255, 0, 0)'#10'border-block-start-color: rgb(255, 0, 0)'#10 +
      'border-bottom-color: rgb(255, 0, 0)'#10'border-inline-end-color: rgb(255, 0, 0)'#10'border-inline-st' +
      'art-color: rgb(255, 0, 0)'#10'border-left-color: rgb(255, 0, 0)'#10'border-right-color: rgb(255, 0, ' +
      '0)'#10'border-top-color: rgb(255, 0, 0)'#10'caret-color: rgb(255, 0, 0)'#10'color: rgb(255, 0, 0)'#10 +
      'column-rule-color: rgb(255, 0, 0)'#10'display: inline'#10'font-size: 48px'#10'outline-color: rgb(255' +
      ', 0, 0)'#10'row-rule-color: rgb(255, 0, 0)'#10'text-decoration-color: rgb(255, 0, 0)'#10'text-emphas' +
      'is-color: rgb(255, 0, 0)'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(255, 0, 0)'#10 +
      '-webkit-text-stroke-color: rgb(255, 0, 0)'#10#10'border-block-end-color: rgb(255, 0, 0)'#10'border-b' +
      'lock-start-color: rgb(255, 0, 0)'#10'border-bottom-color: rgb(255, 0, 0)'#10'border-inline-end-color' +
      ': rgb(255, 0, 0)'#10'border-inline-start-color: rgb(255, 0, 0)'#10'border-left-color: rgb(255, 0, 0)' +
      #10'border-right-color: rgb(255, 0, 0)'#10'border-top-color: rgb(255, 0, 0)'#10'caret-color: rgb(255,' +
      ' 0, 0)'#10'color: rgb(255, 0, 0)'#10'column-rule-color: rgb(255, 0, 0)'#10'display: inline'#10'font-' +
      'size: 48px'#10'font-weight: 700'#10'outline-color: rgb(255, 0, 0)'#10'row-rule-color: rgb(255, 0, 0)' +
      #10'text-decoration-color: rgb(255, 0, 0)'#10'text-emphasis-color: rgb(255, 0, 0)'#10'view-transition' +
      '-name: none'#10'-webkit-text-fill-color: rgb(255, 0, 0)'#10'-webkit-text-stroke-color: rgb(255, 0, 0' +
      ')'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'b' +
      'order-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-s' +
      'tart-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 5' +
      '1, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'box-sizing: border-box'#10'caret-color: rgb(51, 51,' +
      ' 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: table'#10'outlin' +
      'e-color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, ' +
      '51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10'-webkit-te' +
      'xt-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-en' +
      'd-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(' +
      '51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, ' +
      '51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-co' +
      'lor: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-col' +
      'or: rgb(51, 51, 51)'#10'display: table-row-group'#10'outline-color: rgb(51, 51, 51)'#10'row-rule-col' +
      'or: rgb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, ' +
      '51)'#10'unicode-bidi: isolate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-webkit-' +
      'border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10'-webkit-text-fill-color:' +
      ' rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(5' +
      '1, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10 +
      'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, 51)'#10'border-l' +
      'eft-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51,' +
      ' 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, ' +
      '51)'#10'display: table-row'#10'outline-color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10 +
      'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: is' +
      'olate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacin' +
      'g: 2px'#10'-webkit-border-vertical-spacing: 2px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-we' +
      'bkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-bl' +
      'ock-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-colo' +
      'r: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51,' +
      ' 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'caret-color: ' +
      'rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: table' +
      '-cell'#10'outline-color: rgb(51, 51, 51)'#10'padding-block-end: 1px'#10'padding-block-start: 1px'#10 +
      'padding-bottom: 1px'#10'padding-inline-end: 1px'#10'padding-inline-start: 1px'#10'padding-left: 1px'#10 +
      'padding-right: 1px'#10'padding-top: 1px'#10'row-rule-color: rgb(51, 51, 51)'#10'text-decoration-colo' +
      'r: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'vertical-a' +
      'lign: middle'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-b' +
      'order-vertical-spacing: 2px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-col' +
      'or: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(0, 128, 0)'#10'border-block-start-color: rgb(' +
      '0, 128, 0)'#10'border-bottom-color: rgb(0, 128, 0)'#10'border-inline-end-color: rgb(0, 128, 0)'#10'b' +
      'order-inline-start-color: rgb(0, 128, 0)'#10'border-left-color: rgb(0, 128, 0)'#10'border-right-colo' +
      'r: rgb(0, 128, 0)'#10'border-top-color: rgb(0, 128, 0)'#10'caret-color: rgb(0, 128, 0)'#10'color: rg' +
      'b(0, 128, 0)'#10'column-rule-color: rgb(0, 128, 0)'#10'cursor: pointer'#10'display: inline'#10'outli' +
      'ne-color: rgb(0, 128, 0)'#10'row-rule-color: rgb(0, 128, 0)'#10'text-decoration: underline'#10'text-' +
      'decoration-color: rgb(0, 128, 0)'#10'text-decoration-line: underline'#10'text-emphasis-color: rgb(0,' +
      ' 128, 0)'#10'view-transition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10'-webki' +
      't-text-fill-color: rgb(0, 128, 0)'#10'-webkit-text-stroke-color: rgb(0, 128, 0)'#10#10'border-block-' +
      'end-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rg' +
      'b(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51' +
      ', 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-' +
      'color: rgb(51, 51, 51)'#10'box-sizing: border-box'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51' +
      ', 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: table'#10'font-size: 30px'#10'outline-' +
      'color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-align: center'#10'text-decoratio' +
      'n-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacin' +
      'g: 2px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'#10 +
      #10'border-block-end-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-' +
      'bottom-color: rgb(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-c' +
      'olor: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)' +
      #10'border-top-color: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10 +
      'column-rule-color: rgb(51, 51, 51)'#10'display: table-row-group'#10'font-size: 30px'#10'outline-colo' +
      'r: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-align: center'#10'text-decoration-co' +
      'lor: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'vertical' +
      '-align: middle'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit' +
      '-border-vertical-spacing: 2px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-c' +
      'olor: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-block-start-color: r' +
      'gb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)' +
      #10'border-inline-start-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-righ' +
      't-color: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'c' +
      'olor: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: table-row'#10'font-size: 3' +
      '0px'#10'outline-color: rgb(51, 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-align: center'#10 +
      'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 51)'#10'unicode-bidi: is' +
      'olate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacin' +
      'g: 2px'#10'-webkit-border-vertical-spacing: 2px'#10'-webkit-text-fill-color: rgb(51, 51, 51)'#10'-we' +
      'bkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(51, 51, 51)'#10'border-bl' +
      'ock-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10'border-inline-end-colo' +
      'r: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, 51)'#10'border-left-color: rgb(51, 51,' +
      ' 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51, 51)'#10'caret-color: ' +
      'rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, 51)'#10'display: table' +
      '-cell'#10'font-size: 30px'#10'outline-color: rgb(51, 51, 51)'#10'padding-block-end: 1px'#10'padding-' +
      'block-start: 1px'#10'padding-bottom: 1px'#10'padding-inline-end: 1px'#10'padding-inline-start: 1px'#10 +
      'padding-left: 1px'#10'padding-right: 1px'#10'padding-top: 1px'#10'row-rule-color: rgb(51, 51, 51)'#10 +
      'text-align: center'#10'text-decoration-color: rgb(51, 51, 51)'#10'text-emphasis-color: rgb(51, 51, 5' +
      '1)'#10'unicode-bidi: isolate'#10'vertical-align: middle'#10'view-transition-name: none'#10'-webkit-b' +
      'order-horizontal-spacing: 2px'#10'-webkit-border-vertical-spacing: 2px'#10'-webkit-text-fill-color: ' +
      'rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-end-color: rgb(51' +
      ', 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(51, 51, 51)'#10 +
      'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, 51)'#10'border-l' +
      'eft-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-color: rgb(51, 51,' +
      ' 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-color: rgb(51, 51, ' +
      '51)'#10'display: block'#10'margin-block-end: 16px'#10'margin-bottom: 16px'#10'outline-color: rgb(51,' +
      ' 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, 51)'#10'text-emp' +
      'hasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-te' +
      'xt-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'#10#10'border-block-en' +
      'd-color: rgb(51, 51, 51)'#10'border-block-start-color: rgb(51, 51, 51)'#10'border-bottom-color: rgb(' +
      '51, 51, 51)'#10'border-inline-end-color: rgb(51, 51, 51)'#10'border-inline-start-color: rgb(51, 51, ' +
      '51)'#10'border-left-color: rgb(51, 51, 51)'#10'border-right-color: rgb(51, 51, 51)'#10'border-top-co' +
      'lor: rgb(51, 51, 51)'#10'caret-color: rgb(51, 51, 51)'#10'color: rgb(51, 51, 51)'#10'column-rule-col' +
      'or: rgb(51, 51, 51)'#10'display: list-item'#10'list-style-position: inside'#10'outline-color: rgb(51' +
      ', 51, 51)'#10'row-rule-color: rgb(51, 51, 51)'#10'text-decoration-color: rgb(51, 51, 51)'#10'text-em' +
      'phasis-color: rgb(51, 51, 51)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-t' +
      'ext-fill-color: rgb(51, 51, 51)'#10'-webkit-text-stroke-color: rgb(51, 51, 51)'),
    { declarations }
    (Html: '<!DOCTYPE html><div style="-webkit-border-bottom-left-radius: 50% 60px"></div>'#10'<div style="-webk' +
      'it-border-bottom-right-radius: 30px 40%"></div>'#10'<div style="-webkit-border-radius: 1px 1px 1px 1' +
      'px / 1px 1px 2% 1px"></div>'#10'<div style="-webkit-border-radius: 1px 2% 3px 4% / 5em"></div>'#10'<' +
      'div style="-webkit-border-radius: inherit"></div>'#10'<div style="-webkit-border-top-left-radius: 10' +
      'px"></div>'#10'<div style="-webkit-border-top-right-radius: 20%"></div>'#10'<div style="-webkit-line' +
      '-clamp: 1"></div>'#10'<div style="-webkit-line-clamp: 6"></div>'#10'<div style="-webkit-line-clamp: ' +
      'none"></div>'#10'<div style="-webkit-perspective: initial"></div>'#10'<div style="-webkit-perspectiv' +
      'e: none"></div>'#10'<div style="-webkit-perspective: unset"></div>'#10'<div style="align-content: en' +
      'd"></div>'#10'<div style="align-content: first baseline"></div>'#10'<div style="align-content: space' +
      '-evenly"></div>'#10'<div style="align-items: end"></div>'#10'<div style="align-items: safe self-end"' +
      '></div>'#10'<div style="align-items: self-start"></div>'#10'<div style="align-self: auto"></div>'#10 +
      '<div style="align-self: flex-start"></div>'#10'<div style="align-self: self-start"></div>'#10'<div s' +
      'tyle="alignment-baseline: auto"></div>'#10'<div style="alignment-baseline: hanging"></div>'#10'<div ' +
      'style="alignment-baseline: middle"></div>'#10'<div style="all: inherit"></div>'#10'<div style="all: ' +
      'initial"></div>'#10'<div style="all: unset"></div>'#10'<div style="aspect-ratio: 16 / 0"></div>'#10'<' +
      'div style="aspect-ratio: 16.3 / 1"></div>'#10'<div style="aspect-ratio: 16/ 9"></div>'#10'<div style' +
      '="backdrop-filter: invert(100%)"></div>'#10'<div style="backdrop-filter: none"></div>'#10'<div style' +
      '="backdrop-filter: sepia(0)"></div>'#10'<div style="backface-visibility: hidden"></div>'#10'<div sty' +
      'le="backface-visibility: visible"></div>'#10'<div style="background: border-area"></div>'#10'<div st' +
      'yle="background: border-box content-box"></div>'#10'<div style="background: none"></div>'#10'<div st' +
      'yle="background-attachment: local"></div>'#10'<div style="background-attachment: local, fixed, scrol' +
      'l, fixed"></div>'#10'<div style="background-attachment: scroll, fixed, local, fixed, scroll"></div>'#10 +
      '<div style="background-blend-mode: hue"></div>'#10'<div style="background-blend-mode: lighten"></div' +
      '>'#10'<div style="background-blend-mode: normal, luminosity"></div>'#10'<div style="background-clip:' +
      ' content-box"></div>'#10'<div style="background-clip: content-box, border-box, border-area"></div>'#10 +
      '<div style="background-clip: text border-area"></div>'#10'<div style="background-color: contrast-col' +
      'or(currentcolor)"></div>'#10'<div style="background-color: contrast-color(transparent)"></div>'#10'<' +
      'div style="background-color: contrast-color(white)"></div>'#10'<div style="background-image: radial-' +
      'gradient(50px in srgb, red, blue)"></div>'#10'<div style="background-image: radial-gradient(in oklch' +
      ' decreasing hue, color(srgb 1 0 0), blue)"></div>'#10'<div style="background-image: radial-gradient(' +
      'in oklch decreasing hue, red, blue)"></div>'#10'<div style="background-origin: border-box"></div>'#10 +
      '<div style="background-origin: border-box, padding-box, content-box"></div>'#10'<div style="backgrou' +
      'nd-origin: content-box"></div>'#10'<div style="background-position: 5% top"></div>'#10'<div style="b' +
      'ackground-position: calc(10px - 0.5em) calc(10px + 0.5em)"></div>'#10'<div style="background-positio' +
      'n: center 6px"></div>'#10'<div style="background-position-x: center"></div>'#10'<div style="backgrou' +
      'nd-position-x: center, left, right"></div>'#10'<div style="background-position-x: right -10px"></div' +
      '>'#10'<div style="background-position-y: -20%, 10px"></div>'#10'<div style="background-position-y: c' +
      'alc(10px - 0.5em), top -20%, bottom 10px"></div>'#10'<div style="background-position-y: center"></di' +
      'v>'#10'<div style="background-repeat: repeat space"></div>'#10'<div style="background-repeat: repeat' +
      '-y, round no-repeat, repeat-x, repeat"></div>'#10'<div style="background-repeat: round"></div>'#10'<' +
      'div style="background-size: 1px auto"></div>'#10'<div style="background-size: auto 1px, 2% 3%"></div' +
      '>'#10'<div style="background-size: cover"></div>'#10'<div style="baseline-shift: -10px"></div>'#10'<' +
      'div style="baseline-shift: 5"></div>'#10'<div style="baseline-shift: sub"></div>'#10'<div style="blo' +
      'ck-size: 10px"></div>'#10'<div style="block-size: auto"></div>'#10'<div style="block-size: min-conte' +
      'nt"></div>'#10'<div style="border: 1px dotted red"></div>'#10'<div style="border: 5px dotted blue"><' +
      '/div>'#10'<div style="border: green double thin"></div>'#10'<div style="border-block: 1px dotted red' +
      '"></div>'#10'<div style="border-block: double"></div>'#10'<div style="border-block-color: #234"></di' +
      'v>'#10'<div style="border-block-color: rgb(34, 51, 68)"></div>'#10'<div style="border-block-color: t' +
      'ransparent rgb(2, 3, 4)"></div>'#10'<div style="border-block-end: calc(10px - 0.5em) dotted red"></d' +
      'iv>'#10'<div style="border-block-end: thin"></div>'#10'<div style="border-block-end-color: #234"></d' +
      'iv>'#10'<div style="border-block-end-color: rgb(34, 51, 68)"></div>'#10'<div style="border-block-end' +
      '-color: transparent"></div>'#10'<div style="border-block-end-style: dashed"></div>'#10'<div style="b' +
      'order-block-end-style: double"></div>'#10'<div style="border-block-end-style: ridge"></div>'#10'<div' +
      ' style="border-block-end-width: 0"></div>'#10'<div style="border-block-end-width: calc(10px - 0.5em)' +
      '"></div>'#10'<div style="border-block-end-width: medium"></div>'#10'<div style="border-block-start: ' +
      'green"></div>'#10'<div style="border-block-start: green double thin"></div>'#10'<div style="border-b' +
      'lock-start-color: currentcolor"></div>'#10'<div style="border-block-start-color: rgb(2, 3, 4)"></div' +
      '>'#10'<div style="border-block-start-style: dotted"></div>'#10'<div style="border-block-start-style:' +
      ' inset"></div>'#10'<div style="border-block-start-style: solid"></div>'#10'<div style="border-block-' +
      'start-width: 10px"></div>'#10'<div style="border-block-start-width: calc(10px + 0.5em)"></div>'#10'<' +
      'div style="border-block-start-width: thick"></div>'#10'<div style="border-block-style: dotted"></div' +
      '>'#10'<div style="border-block-style: double groove"></div>'#10'<div style="border-block-style: hidd' +
      'en hidden"></div>'#10'<div style="border-block-width: 10px"></div>'#10'<div style="border-block-widt' +
      'h: 10px 10px"></div>'#10'<div style="border-block-width: medium calc(10px + 0.5em)"></div>'#10'<div ' +
      'style="border-bottom: green"></div>'#10'<div style="border-bottom-color: green"></div>'#10'<div styl' +
      'e="border-bottom-left-radius: 50% 60px"></div>'#10'<div style="border-bottom-right-radius: 30px 40%"' +
      '></div>'#10'<div style="border-bottom-right-radius: calc(0.5em + 10px) 40%"></div>'#10'<div style="b' +
      'order-bottom-style: groove"></div>'#10'<div style="border-bottom-width: medium"></div>'#10'<div styl' +
      'e="border-collapse: collapse"></div>'#10'<div style="border-collapse: separate"></div>'#10'<div styl' +
      'e="border-color: currentColor"></div>'#10'<div style="border-color: red yellow"></div>'#10'<div styl' +
      'e="border-color: red yellow currentcolor"></div>'#10'<div style="border-image: 1"></div>'#10'<div st' +
      'yle="border-image: 1 2% 3 4% fill / 3 / 1px 2 3px 4"></div>'#10'<div style="border-image: none repea' +
      't round"></div>'#10'<div style="border-image-outset: 1px"></div>'#10'<div style="border-image-outset' +
      ': 1px 2 3px 4"></div>'#10'<div style="border-image-outset: 2"></div>'#10'<div style="border-image-re' +
      'peat: repeat round"></div>'#10'<div style="border-image-repeat: round space"></div>'#10'<div style="' +
      'border-image-repeat: space space"></div>'#10'<div style="border-image-slice: 1 2% 3"></div>'#10'<div' +
      ' style="border-image-slice: 1% 2 3% 4 fill"></div>'#10'<div style="border-image-slice: fill 1 2% 3 4' +
      '%"></div>'#10'<div style="border-image-source: conic-gradient(from 2rad at 50% 50%, red, blue calc(2' +
      '70deg - 20deg))"></div>'#10'<div style="border-image-source: linear-gradient(45deg, red calc(10% + 5' +
      'px), blue 90%)"></div>'#10'<div style="border-image-source: radial-gradient(circle at calc(50% * 2 /' +
      ' 4) 40%, red, blue)"></div>'#10'<div style="border-image-width: 0"></div>'#10'<div style="border-ima' +
      'ge-width: 1"></div>'#10'<div style="border-image-width: 20% 10px auto 1"></div>'#10'<div style="bord' +
      'er-inline: 1px dotted red"></div>'#10'<div style="border-inline: double"></div>'#10'<div style="bord' +
      'er-inline-color: rgb(2, 3, 4) rgb(2, 3, 4)"></div>'#10'<div style="border-inline-color: rgb(34, 51, ' +
      '68)"></div>'#10'<div style="border-inline-color: transparent rgb(2, 3, 4)"></div>'#10'<div style="bo' +
      'rder-inline-end: calc(10px - 0.5em) dotted red"></div>'#10'<div style="border-inline-end: thin"></di' +
      'v>'#10'<div style="border-inline-end-color: #234"></div>'#10'<div style="border-inline-end-color: rg' +
      'b(34, 51, 68)"></div>'#10'<div style="border-inline-end-color: transparent"></div>'#10'<div style="b' +
      'order-inline-end-style: double"></div>'#10'<div style="border-inline-end-style: hidden"></div>'#10'<' +
      'div style="border-inline-end-style: ridge"></div>'#10'<div style="border-inline-end-width: 0"></div>' +
      #10'<div style="border-inline-end-width: calc(10px - 0.5em)"></div>'#10'<div style="border-inline-end' +
      '-width: medium"></div>'#10'<div style="border-inline-start: green"></div>'#10'<div style="border-inl' +
      'ine-start: green double thin"></div>'#10'<div style="border-inline-start-color: currentcolor"></div>' +
      #10'<div style="border-inline-start-color: rgb(2, 3, 4)"></div>'#10'<div style="border-inline-start-s' +
      'tyle: dotted"></div>'#10'<div style="border-inline-start-style: groove"></div>'#10'<div style="borde' +
      'r-inline-start-style: inset"></div>'#10'<div style="border-inline-start-width: 10px"></div>'#10'<div' +
      ' style="border-inline-start-width: thick"></div>'#10'<div style="border-inline-start-width: thin"></' +
      'div>'#10'<div style="border-inline-style: dotted"></div>'#10'<div style="border-inline-style: double' +
      ' groove"></div>'#10'<div style="border-inline-style: hidden hidden"></div>'#10'<div style="border-in' +
      'line-width: 10px"></div>'#10'<div style="border-inline-width: 10px 10px"></div>'#10'<div style="bord' +
      'er-inline-width: medium calc(10px + 0.5em)"></div>'#10'<div style="border-left: 1px dotted red"></di' +
      'v>'#10'<div style="border-left-color: blue"></div>'#10'<div style="border-left-style: ridge"></div>'#10 +
      '<div style="border-left-width: thick"></div>'#10'<div style="border-radius: 1px 2% 2% 2% / 1px 2% 3p' +
      'x 2%"></div>'#10'<div style="border-radius: 5em / 1px 2% 3px 4%"></div>'#10'<div style="border-radiu' +
      's: unset"></div>'#10'<div style="border-right: double"></div>'#10'<div style="border-right-color: ye' +
      'llow"></div>'#10'<div style="border-right-style: double"></div>'#10'<div style="border-right-width: ' +
      'thin"></div>'#10'<div style="border-shape: circle() border-box polygon(10px 10px, 100px 10px, 10px 1' +
      '00px) border-box"></div>'#10'<div style="border-shape: circle() half-border-box"></div>'#10'<div sty' +
      'le="border-shape: circle() margin-box circle() view-box"></div>'#10'<div style="border-spacing: 0"><' +
      '/div>'#10'<div style="border-spacing: 10px 20px"></div>'#10'<div style="border-spacing: calc(10px - ' +
      '0.5em) calc(10px + 0.5em)"></div>'#10'<div style="border-style: inset outset"></div>'#10'<div style=' +
      '"border-style: none"></div>'#10'<div style="border-style: none hidden dotted dashed"></div>'#10'<div' +
      ' style="border-top: thin"></div>'#10'<div style="border-top-color: red"></div>'#10'<div style="borde' +
      'r-top-left-radius: 10px"></div>'#10'<div style="border-top-left-radius: 40px 0px"></div>'#10'<div st' +
      'yle="border-top-left-radius: calc(-0.5em + 10px)"></div>'#10'<div style="border-top-right-radius: 20' +
      '%"></div>'#10'<div style="border-top-style: solid"></div>'#10'<div style="border-top-width: 0px"></d' +
      'iv>'#10'<div style="border-width: 1em"></div>'#10'<div style="border-width: 1px 2px 3px 4px"></div>'#10 +
      '<div style="border-width: 5px"></div>'#10'<div style="bottom: -10px"></div>'#10'<div style="bottom: ' +
      '-20%"></div>'#10'<div style="bottom: auto"></div>'#10'<div style="box-decoration-break: clone"></div' +
      '>'#10'<div style="box-decoration-break: slice"></div>'#10'<div style="box-shadow: 1px -2px inset, re' +
      'd -3px 4px"></div>'#10'<div style="box-shadow: inset 4px -4px 0"></div>'#10'<div style="box-shadow: ' +
      'inset 4px -4px green"></div>'#10'<div style="box-sizing: border-box"></div>'#10'<div style="box-sizi' +
      'ng: content-box"></div>'#10'<div style="break-after: avoid"></div>'#10'<div style="break-after: avoi' +
      'd-page"></div>'#10'<div style="break-after: column"></div>'#10'<div style="break-before: auto"></div' +
      '>'#10'<div style="break-before: avoid"></div>'#10'<div style="break-before: avoid-page"></div>'#10'<' +
      'div style="break-inside: auto"></div>'#10'<div style="break-inside: avoid-column"></div>'#10'<div st' +
      'yle="break-inside: avoid-page"></div>'#10'<div style="caption-side: bottom"></div>'#10'<div style="c' +
      'aption-side: top"></div>'#10'<div style="caret-color: auto"></div>'#10'<div style="caret-color: curr' +
      'entColor"></div>'#10'<div style="caret-color: rgba(10, 20, 30, 0.4)"></div>'#10'<div style="clear: i' +
      'nline-end"></div>'#10'<div style="clear: inline-start"></div>'#10'<div style="clear: none"></div>'#10 +
      '<div style="clip: auto"></div>'#10'<div style="clip: rect(10px, -20px, auto, auto)"></div>'#10'<div ' +
      'style="clip: rect(10px, 20px, -30px, 40px)"></div>'#10'<div style="clip-path: rect(0px 100% auto 4em' +
      ' round 0)"></div>'#10'<div style="clip-rule: evenodd"></div>'#10'<div style="clip-rule: nonzero"></d' +
      'iv>'#10'<div style="color: color(srgb 0.25 1.5 0.75)"></div>'#10'<div style="color: hsl(-300, 100%, ' +
      '37.5%)"></div>'#10'<div style="color: hsl(330, 37.5%, 75%)"></div>'#10'<div style="color-interpolati' +
      'on-filters: LiNeArRgB"></div>'#10'<div style="color-interpolation-filters: linearrgb"></div>'#10'<di' +
      'v style="color-interpolation-filters: sRGB"></div>'#10'<div style="color-scheme: light dark"></div>'#10 +
      '<div style="color-scheme: light dark only"></div>'#10'<div style="color-scheme: light purple"></div>' +
      #10'<div style="column-count: 1"></div>'#10'<div style="column-count: auto"></div>'#10'<div style="co' +
      'lumn-count: calc(1 + 234)"></div>'#10'<div style="column-fill: auto"></div>'#10'<div style="column-f' +
      'ill: balance"></div>'#10'<div style="column-gap: 4%"></div>'#10'<div style="column-gap: 5vmin"></div' +
      '>'#10'<div style="column-gap: calc(10px - 0.5em)"></div>'#10'<div style="column-rule: 100px"></div>'#10 +
      '<div style="column-rule: repeat(4, thick hidden skyblue), repeat(3, 5px solid red, 10px dotted)"></d' +
      'iv>'#10'<div style="column-rule: ridge red, repeat(auto, 5px solid green), 10px dotted blue"></div>'#10 +
      '<div style="column-rule-break: intersection"></div>'#10'<div style="column-rule-break: none"></div>'#10 +
      '<div style="column-rule-break: normal"></div>'#10'<div style="column-rule-color: red, repeat(3, blue' +
      '), blue, repeat(4, red, green, cyan)"></div>'#10'<div style="column-rule-color: repeat(4, yellow)"><' +
      '/div>'#10'<div style="column-rule-color: repeat(auto, red, green), red"></div>'#10'<div style="colum' +
      'n-rule-inset: -20px"></div>'#10'<div style="column-rule-inset: 10px overlap-join / 10px overlap-join' +
      '"></div>'#10'<div style="column-rule-inset: 5%"></div>'#10'<div style="column-rule-inset-cap: 10px 2' +
      '0px"></div>'#10'<div style="column-rule-inset-cap: 30%"></div>'#10'<div style="column-rule-inset-cap' +
      ': calc(10px - 0.5em)"></div>'#10'<div style="column-rule-inset-cap-end: -20px"></div>'#10'<div style' +
      '="column-rule-inset-cap-end: calc(25% + 10px)"></div>'#10'<div style="column-rule-inset-cap-end: ove' +
      'rlap-join"></div>'#10'<div style="column-rule-inset-cap-start: -20px"></div>'#10'<div style="column-' +
      'rule-inset-cap-start: 10px"></div>'#10'<div style="column-rule-inset-cap-start: calc(25% + 10px)"></' +
      'div>'#10'<div style="column-rule-inset-end: -20px"></div>'#10'<div style="column-rule-inset-end: 0">' +
      '</div>'#10'<div style="column-rule-inset-end: 50%"></div>'#10'<div style="column-rule-inset-junction' +
      ': -20px"></div>'#10'<div style="column-rule-inset-junction: calc(10px + 0.5em)"></div>'#10'<div styl' +
      'e="column-rule-inset-junction: calc(25% + 10px)"></div>'#10'<div style="column-rule-inset-junction-e' +
      'nd: 0.5em"></div>'#10'<div style="column-rule-inset-junction-end: calc(10px + 0.5em)"></div>'#10'<di' +
      'v style="column-rule-inset-junction-end: calc(25% + 10px)"></div>'#10'<div style="column-rule-inset-' +
      'junction-start: 0.5em"></div>'#10'<div style="column-rule-inset-junction-start: 10px"></div>'#10'<di' +
      'v style="column-rule-inset-junction-start: overlap-join"></div>'#10'<div style="column-rule-inset-st' +
      'art: 0"></div>'#10'<div style="column-rule-inset-start: 30%"></div>'#10'<div style="column-rule-inse' +
      't-start: overlap-join"></div>'#10'<div style="column-rule-style: repeat(1, dashed, double, dotted, s' +
      'olid)"></div>'#10'<div style="column-rule-style: repeat(4, dotted, double, dashed), repeat(auto, sol' +
      'id), ridge"></div>'#10'<div style="column-rule-style: repeat(4, none, ridge, solid), repeat(5, hidde' +
      'n), double"></div>'#10'<div style="column-rule-visibility-items: around"></div>'#10'<div style="colu' +
      'mn-rule-visibility-items: between"></div>'#10'<div style="column-rule-visibility-items: normal"></di' +
      'v>'#10'<div style="column-rule-width: 2px, 4px, 6px"></div>'#10'<div style="column-rule-width: repea' +
      't(1, 10px, thin, medium, thick)"></div>'#10'<div style="column-rule-width: repeat(4, 10px, 20px, 30p' +
      'x), repeat(5, 40px), 50px"></div>'#10'<div style="column-span: all"></div>'#10'<div style="column-sp' +
      'an: none"></div>'#10'<div style="column-width: 0"></div>'#10'<div style="column-width: auto"></div>'#10 +
      '<div style="column-width: calc(10px - 0.5em)"></div>'#10'<div style="columns: 0.25em 2 / 2.5em"></di' +
      'v>'#10'<div style="columns: 2 10px"></div>'#10'<div style="columns: inherit"></div>'#10'<div style="' +
      'contain: inline-size"></div>'#10'<div style="contain: layout paint"></div>'#10'<div style="contain: ' +
      'style layout paint"></div>'#10'<div style="contain-intrinsic-block-size: auto 1px"></div>'#10'<div s' +
      'tyle="contain-intrinsic-block-size: auto none"></div>'#10'<div style="contain-intrinsic-block-size: ' +
      'none"></div>'#10'<div style="contain-intrinsic-height: 1px"></div>'#10'<div style="contain-intrinsic' +
      '-height: auto 1px"></div>'#10'<div style="contain-intrinsic-height: none"></div>'#10'<div style="con' +
      'tain-intrinsic-inline-size: 1px"></div>'#10'<div style="contain-intrinsic-inline-size: 2em"></div>'#10 +
      '<div style="contain-intrinsic-inline-size: none"></div>'#10'<div style="contain-intrinsic-size: auto' +
      ' 1px"></div>'#10'<div style="contain-intrinsic-size: auto 1px auto 1px"></div>'#10'<div style="conta' +
      'in-intrinsic-size: none none"></div>'#10'<div style="contain-intrinsic-width: 2em"></div>'#10'<div s' +
      'tyle="contain-intrinsic-width: auto 1px"></div>'#10'<div style="contain-intrinsic-width: none"></div' +
      '>'#10'<div style="content: &quot;(&quot; counters(counter-name, &quot;.&quot;, counter-style) &quot;' +
      ')&quot;"></div>'#10'<div style="content: counter(counter-name) &quot;potato&quot;"></div>'#10'<div s' +
      'tyle="content: counters(counter-name, &quot;.&quot;) / &quot;alt text&quot;"></div>'#10'<div style="' +
      'content-visibility: auto"></div>'#10'<div style="content-visibility: hidden"></div>'#10'<div style="' +
      'content-visibility: visible"></div>'#10'<div style="counter-increment: first -1 second third 99"></d' +
      'iv>'#10'<div style="counter-increment: myCounter 7 otherCounter"></div>'#10'<div style="counter-incr' +
      'ement: section calc(-2.5)"></div>'#10'<div style="counter-reset: a 1 b 2 c 3 a 4 b 5"></div>'#10'<di' +
      'v style="counter-reset: chapter"></div>'#10'<div style="counter-reset: section calc(-2.5)"></div>'#10 +
      '<div style="counter-set: myCounter 5"></div>'#10'<div style="counter-set: section calc(1)"></div>'#10 +
      '<div style="counter-set: section calc(10 + (5 * sign(2cqw - 10px)))"></div>'#10'<div style="cursor: ' +
      'crosshair"></div>'#10'<div style="cursor: move"></div>'#10'<div style="cursor: wait"></div>'#10'<div' +
      ' style="direction: ltr"></div>'#10'<div style="direction: rtl"></div>'#10'<div style="display: flex"' +
      '></div>'#10'<div style="display: inline-flex"></div>'#10'<div style="display: ruby inline"></div>'#10 +
      '<div style="dominant-baseline: central"></div>'#10'<div style="dominant-baseline: ideographic"></div' +
      '>'#10'<div style="dominant-baseline: mathematical"></div>'#10'<div style="empty-cells: hide"></div>'#10 +
      '<div style="empty-cells: show"></div>'#10'<div style="field-sizing: content"></div>'#10'<div style="' +
      'field-sizing: fixed"></div>'#10'<div style="filter: drop-shadow(1px 2px rgb(4, 5, 6))"></div>'#10'<d' +
      'iv style="filter: grayscale(calc(101% * sign(1em - 1px)))"></div>'#10'<div style="filter: sepia(0)">' +
      '</div>'#10'<div style="flex: 1"></div>'#10'<div style="flex: 1 0 max-content"></div>'#10'<div style=' +
      '"flex: calc(1) calc(2 + 1) calc(3px)"></div>'#10'<div style="flex-basis: 400%"></div>'#10'<div style' +
      '="flex-basis: calc(10px + 0.5em)"></div>'#10'<div style="flex-basis: fit-content"></div>'#10'<div st' +
      'yle="flex-direction: column"></div>'#10'<div style="flex-direction: column-reverse"></div>'#10'<div ' +
      'style="flex-direction: row-reverse"></div>'#10'<div style="flex-flow: column nowrap"></div>'#10'<div' +
      ' style="flex-flow: column wrap-reverse"></div>'#10'<div style="flex-flow: row-reverse wrap"></div>'#10 +
      '<div style="flex-grow: +.678E9"></div>'#10'<div style="flex-grow: 1"></div>'#10'<div style="flex-gro' +
      'w: 23.4e5"></div>'#10'<div style="flex-shrink: 0"></div>'#10'<div style="flex-shrink: 23.4e5"></div>' +
      #10'<div style="flex-shrink: 6.78e+08"></div>'#10'<div style="flex-wrap: nowrap"></div>'#10'<div styl' +
      'e="flex-wrap: wrap"></div>'#10'<div style="flex-wrap: wrap-reverse"></div>'#10'<div style="float: in' +
      'line-end"></div>'#10'<div style="float: inline-start"></div>'#10'<div style="float: right"></div>'#10 +
      '<div style="flood-color: #00FF00"></div>'#10'<div style="flood-color: currentcolor"></div>'#10'<div ' +
      'style="flood-color: rgb(0, 0, 255)"></div>'#10'<div style="font: normal bold normal normal larger/ca' +
      'lc(120% + 1.2em) monospace"></div>'#10'<div style="font: normal ultra-condensed normal normal 10px/n' +
      'ormal sans-serif"></div>'#10'<div style="font: oblique 900 ultra-expanded normal smaller serif"></di' +
      'v>'#10'<div style="font-family: &quot;inherit&quot;, &quot;serif&quot;"></div>'#10'<div style="font-' +
      'family: Fantasy"></div>'#10'<div style="font-family: Monospace"></div>'#10'<div style="font-feature-' +
      'settings: &quot;dlig&quot;"></div>'#10'<div style="font-feature-settings: &quot;dlig&quot; 1"></div>' +
      #10'<div style="font-feature-settings: &quot;smcp&quot; on"></div>'#10'<div style="font-kerning: auto' +
      '"></div>'#10'<div style="font-kerning: none"></div>'#10'<div style="font-kerning: normal"></div>'#10 +
      '<div style="font-language-override: &quot;APPH&quot;"></div>'#10'<div style="font-language-override:' +
      ' &quot;en  &quot;"></div>'#10'<div style="font-language-override: &quot;ksw&quot;"></div>'#10'<div s' +
      'tyle="font-optical-sizing: auto"></div>'#10'<div style="font-optical-sizing: none"></div>'#10'<div s' +
      'tyle="font-palette: --pitchfork"></div>'#10'<div style="font-palette: light"></div>'#10'<div style="' +
      'font-palette: normal"></div>'#10'<div style="font-size: calc(30% - 40px)"></div>'#10'<div style="fon' +
      't-size: large"></div>'#10'<div style="font-size: x-large"></div>'#10'<div style="font-stretch: extra' +
      '-expanded"></div>'#10'<div style="font-stretch: semi-expanded"></div>'#10'<div style="font-stretch: ' +
      'ultra-expanded"></div>'#10'<div style="font-style: oblique -14deg"></div>'#10'<div style="font-style' +
      ': oblique calc(30deg + (sign(20cqw - 10px) * 5deg))"></div>'#10'<div style="font-style: oblique calc' +
      '(30deg + (sign(2cqw - 10px) * 5deg))"></div>'#10'<div style="font-synthesis: small-caps style"></div' +
      '>'#10'<div style="font-synthesis: style small-caps"></div>'#10'<div style="font-synthesis: weight"><' +
      '/div>'#10'<div style="font-synthesis-small-caps: auto"></div>'#10'<div style="font-synthesis-small-c' +
      'aps: none"></div>'#10'<div style="font-synthesis-style: auto"></div>'#10'<div style="font-synthesis-' +
      'style: none"></div>'#10'<div style="font-synthesis-weight: auto"></div>'#10'<div style="font-synthes' +
      'is-weight: none"></div>'#10'<div style="font-variant: full-width"></div>'#10'<div style="font-varian' +
      't: jis78"></div>'#10'<div style="font-variant: no-contextual"></div>'#10'<div style="font-variant-al' +
      'ternates: character-variant(more, than, one)"></div>'#10'<div style="font-variant-alternates: styles' +
      'et(more, than, one)"></div>'#10'<div style="font-variant-alternates: styleset(more, than, one) chara' +
      'cter-variant(more, than, one)"></div>'#10'<div style="font-variant-caps: small-caps"></div>'#10'<div' +
      ' style="font-variant-caps: titling-caps"></div>'#10'<div style="font-variant-caps: unicase"></div>'#10 +
      '<div style="font-variant-east-asian: jis83"></div>'#10'<div style="font-variant-east-asian: simplifi' +
      'ed"></div>'#10'<div style="font-variant-east-asian: traditional"></div>'#10'<div style="font-variant' +
      '-emoji: normal"></div>'#10'<div style="font-variant-emoji: text"></div>'#10'<div style="font-variant' +
      '-emoji: unicode"></div>'#10'<div style="font-variant-ligatures: common-ligatures"></div>'#10'<div st' +
      'yle="font-variant-ligatures: historical-ligatures"></div>'#10'<div style="font-variant-ligatures: no' +
      '-common-ligatures"></div>'#10'<div style="font-variant-numeric: oldstyle-nums tabular-nums diagonal-' +
      'fractions"></div>'#10'<div style="font-variant-numeric: proportional-nums"></div>'#10'<div style="fo' +
      'nt-variant-numeric: slashed-zero"></div>'#10'<div style="font-variant-position: normal"></div>'#10'<' +
      'div style="font-variant-position: sub"></div>'#10'<div style="font-variant-position: super"></div>'#10 +
      '<div style="font-variation-settings: &quot;ab@d&quot; 0.5"></div>'#10'<div style="font-variation-set' +
      'tings: &quot;wght&quot; 100, &quot;wdth&quot; 200, &quot;wght&quot; 300, &quot;wdth&quot; 400"></div' +
      '>'#10'<div style="font-variation-settings: &quot;wght&quot; 700, &quot;XHGT&quot; 0.7"></div>'#10'<d' +
      'iv style="font-weight: 150.25"></div>'#10'<div style="font-weight: bold"></div>'#10'<div style="font' +
      '-weight: calc(-100)"></div>'#10'<div style="forced-color-adjust: auto"></div>'#10'<div style="forced' +
      '-color-adjust: none"></div>'#10'<div style="forced-color-adjust: preserve-parent-color"></div>'#10'<' +
      'div style="gap: 0px normal"></div>'#10'<div style="gap: normal calc(20% + 10px)"></div>'#10'<div sty' +
      'le="gap: normal normal"></div>'#10'<div style="grid: &quot;a&quot; &quot;a&quot; [a] &quot;b&quot; [' +
      'a]"></div>'#10'<div style="grid: [] &quot;a&quot;"></div>'#10'<div style="grid: auto-flow dense 1fr ' +
      '/ 100px"></div>'#10'<div style="grid-area: AuTo"></div>'#10'<div style="grid-area: i 2 SpAn"></div>'#10 +
      '<div style="grid-area: span 2 i / auto / auto / auto"></div>'#10'<div style="grid-auto-columns: 0px"' +
      '></div>'#10'<div style="grid-auto-columns: fit-content(0px)"></div>'#10'<div style="grid-auto-column' +
      's: minmax(calc(10px + 0.5em), max-content)"></div>'#10'<div style="grid-auto-flow: column"></div>'#10 +
      '<div style="grid-auto-flow: column dense"></div>'#10'<div style="grid-auto-flow: row"></div>'#10'<di' +
      'v style="grid-auto-rows: calc(10px - 0.5em)"></div>'#10'<div style="grid-auto-rows: fit-content(1px)' +
      '"></div>'#10'<div style="grid-auto-rows: fit-content(1px) minmax(2px, 3px) 4px"></div>'#10'<div styl' +
      'e="grid-column: 10 / auto"></div>'#10'<div style="grid-column: span 2 / auto"></div>'#10'<div style=' +
      '"grid-column: span first / auto"></div>'#10'<div style="grid-column-end: 2 SpAn"></div>'#10'<div sty' +
      'le="grid-column-end: auto"></div>'#10'<div style="grid-column-end: span 2"></div>'#10'<div style="gr' +
      'id-column-gap: 0"></div>'#10'<div style="grid-column-gap: 1px"></div>'#10'<div style="grid-column-ga' +
      'p: 5vmin"></div>'#10'<div style="grid-column-start: +90"></div>'#10'<div style="grid-column-start: S' +
      'pAn i 2"></div>'#10'<div style="grid-column-start: span min(-1, 6)"></div>'#10'<div style="grid-gap:' +
      ' 10px"></div>'#10'<div style="grid-gap: 20% 20%"></div>'#10'<div style="grid-gap: calc(20% + 10px) n' +
      'ormal"></div>'#10'<div style="grid-row: 1 / auto"></div>'#10'<div style="grid-row: span 2 first / au' +
      'to"></div>'#10'<div style="grid-row: span first / auto"></div>'#10'<div style="grid-row-end: 2 i spa' +
      'n"></div>'#10'<div style="grid-row-end: _9"></div>'#10'<div style="grid-row-end: span 2 i"></div>'#10 +
      '<div style="grid-row-gap: 0"></div>'#10'<div style="grid-row-gap: 20%"></div>'#10'<div style="grid-r' +
      'ow-gap: normal"></div>'#10'<div style="grid-row-start: calc(10 + (sign(2cqw - 10px) * 5)) -a-"></div' +
      '>'#10'<div style="grid-row-start: calc(10) -a-"></div>'#10'<div style="grid-row-start: span calc(-1)' +
      '"></div>'#10'<div style="grid-template:   &quot;a a a&quot;  &quot;b b b&quot; 1fr/ auto 1fr auto"><' +
      '/div>'#10'<div style="grid-template: &quot;a&quot; [a] [] &quot;b&quot; 10px"></div>'#10'<div style=' +
      '"grid-template: none / [a] 0px"></div>'#10'<div style="grid-template-areas: &quot;1st 2nd 3rd&quot;"' +
      '></div>'#10'<div style="grid-template-areas: &quot;first second&quot;"></div>'#10'<div style="grid-t' +
      'emplate-areas: &quot;first&quot;"></div>'#10'<div style="grid-template-columns: minmax(auto, calc(0.' +
      '5em + 10px))"></div>'#10'<div style="grid-template-columns: none"></div>'#10'<div style="grid-templa' +
      'te-columns: repeat(auto-fill, 200px)"></div>'#10'<div style="grid-template-rows: 1px [a] repeat(auto' +
      '-fill, 2px 3px) [b] 4px"></div>'#10'<div style="grid-template-rows: [a] 1px repeat(auto-fit, 2px [b]' +
      ' 3px) 4px [d]"></div>'#10'<div style="grid-template-rows: repeat(auto-fit, [three] minmax(max-conten' +
      't, 6em) [four])"></div>'#10'<div style="height: 10%"></div>'#10'<div style="height: auto"></div>'#10 +
      '<div style="height: calc(10% - 0.5em)"></div>'#10'<div style="hyphenate-character: &quot;&quot;"></d' +
      'iv>'#10'<div style="hyphenate-character: &quot;/-/&quot;"></div>'#10'<div style="hyphenate-character' +
      ': auto"></div>'#10'<div style="hyphenate-limit-chars: 5 2"></div>'#10'<div style="hyphenate-limit-ch' +
      'ars: auto 2"></div>'#10'<div style="hyphenate-limit-chars: auto auto 2"></div>'#10'<div style="hyphe' +
      'ns: auto"></div>'#10'<div style="hyphens: manual"></div>'#10'<div style="hyphens: none"></div>'#10'<' +
      'div style="image-orientation: from-image"></div>'#10'<div style="image-orientation: none"></div>'#10 +
      '<div style="image-rendering: auto"></div>'#10'<div style="image-rendering: crisp-edges"></div>'#10'<' +
      'div style="image-rendering: pixelated"></div>'#10'<div style="inline-size: 10px"></div>'#10'<div sty' +
      'le="inline-size: auto"></div>'#10'<div style="inline-size: calc(0.5em + 10px)"></div>'#10'<div style' +
      '="inset: 10px 20px auto -30px"></div>'#10'<div style="inset: 1px 2px 3px 4px"></div>'#10'<div style=' +
      '"inset: calc(10px - 0.5em) -20%"></div>'#10'<div style="inset-block: 1rem"></div>'#10'<div style="in' +
      'set-block: 1rem calc(0px)"></div>'#10'<div style="inset-block: auto"></div>'#10'<div style="inset-bl' +
      'ock-end: -10px"></div>'#10'<div style="inset-block-end: 10%"></div>'#10'<div style="inset-block-end:' +
      ' 1rem"></div>'#10'<div style="inset-block-start: -40%"></div>'#10'<div style="inset-block-start: cal' +
      'c(10px - 0.5em)"></div>'#10'<div style="inset-block-start: calc(50% + 60px)"></div>'#10'<div style="' +
      'inset-inline: -20%"></div>'#10'<div style="inset-inline: 10% -5px"></div>'#10'<div style="inset-inli' +
      'ne: auto"></div>'#10'<div style="inset-inline-end: -20%"></div>'#10'<div style="inset-inline-end: ca' +
      'lc(10px + 0.5em)"></div>'#10'<div style="inset-inline-end: calc(10px - 0.5em)"></div>'#10'<div style' +
      '="inset-inline-start: -40%"></div>'#10'<div style="inset-inline-start: 1rem"></div>'#10'<div style="' +
      'inset-inline-start: calc(10px - 0.5em)"></div>'#10'<div style="interactivity: initial"></div>'#10'<d' +
      'iv style="interactivity: revert"></div>'#10'<div style="interactivity: unset"></div>'#10'<div style=' +
      '"isolation: auto"></div>'#10'<div style="isolation: isolate"></div>'#10'<div style="justify-content:' +
      ' left"></div>'#10'<div style="justify-content: space-around"></div>'#10'<div style="justify-content:' +
      ' unsafe right"></div>'#10'<div style="justify-items: center legacy"></div>'#10'<div style="justify-i' +
      'tems: flex-end"></div>'#10'<div style="justify-items: unsafe center"></div>'#10'<div style="justify-' +
      'self: end"></div>'#10'<div style="justify-self: flex-end"></div>'#10'<div style="justify-self: self-' +
      'start"></div>'#10'<div style="left: calc(10px + 0.5em)"></div>'#10'<div style="left: calc(10px - 0.5' +
      'em)"></div>'#10'<div style="left: calc(50% + 60px)"></div>'#10'<div style="letter-spacing: 0px"></di' +
      'v>'#10'<div style="letter-spacing: 10px"></div>'#10'<div style="letter-spacing: calc(10px - (5% + 10' +
      '%)"></div>'#10'<div style="lighting-color: #102030"></div>'#10'<div style="lighting-color: currentco' +
      'lor"></div>'#10'<div style="lighting-color: rgb(1,2,3)"></div>'#10'<div style="line-break: anywhere"' +
      '></div>'#10'<div style="line-break: normal"></div>'#10'<div style="line-break: strict"></div>'#10'<d' +
      'iv style="line-height: 0"></div>'#10'<div style="line-height: calc(10% + (sign(2cqw - 10px) * 5%))">' +
      '</div>'#10'<div style="line-height: calc(10px + (sign(2cqw - 10px) * 5px))"></div>'#10'<div style="l' +
      'ist-style: inside disc"></div>'#10'<div style="list-style: inside none"></div>'#10'<div style="list-' +
      'style: outside none none"></div>'#10'<div style="list-style-image: image(red)"></div>'#10'<div style' +
      '="list-style-image: linear-gradient(calc(90deg - 45deg), rgb(0, 128, 0), rgb(0, 0, 255)"></div>'#10'<' +
      'div style="list-style-image: linear-gradient(to left bottom, red, blue)"></div>'#10'<div style="list' +
      '-style-position: inside"></div>'#10'<div style="list-style-position: outside"></div>'#10'<div style=' +
      '"list-style-type: armenian"></div>'#10'<div style="list-style-type: georgian"></div>'#10'<div style=' +
      '"list-style-type: lower-roman"></div>'#10'<div style="margin: 10px"></div>'#10'<div style="margin: 1' +
      'px"></div>'#10'<div style="margin: 30%"></div>'#10'<div style="margin-block: -10px"></div>'#10'<div ' +
      'style="margin-block: auto"></div>'#10'<div style="margin-block: auto auto"></div>'#10'<div style="ma' +
      'rgin-block-end: -10px"></div>'#10'<div style="margin-block-end: 10%"></div>'#10'<div style="margin-b' +
      'lock-end: calc(10px + 0.5em)"></div>'#10'<div style="margin-block-start: auto"></div>'#10'<div style' +
      '="margin-block-start: calc(10% + 40px)"></div>'#10'<div style="margin-block-start: calc(20% + 10px)"' +
      '></div>'#10'<div style="margin-bottom: 30px"></div>'#10'<div style="margin-inline: 20%"></div>'#10'<' +
      'div style="margin-inline: 30px 40px"></div>'#10'<div style="margin-inline: auto 40px"></div>'#10'<di' +
      'v style="margin-inline-end: 1em"></div>'#10'<div style="margin-inline-end: calc(10% + 40px)"></div>'#10 +
      '<div style="margin-inline-start: -20%"></div>'#10'<div style="margin-inline-start: 30px"></div>'#10'<' +
      'div style="margin-inline-start: calc(10px + 0.5em)"></div>'#10'<div style="margin-left: 40px"></div>' +
      #10'<div style="margin-left: auto"></div>'#10'<div style="margin-right: -20%"></div>'#10'<div style="' +
      'margin-right: 20%"></div>'#10'<div style="margin-right: 20px"></div>'#10'<div style="margin-top: -10' +
      'px"></div>'#10'<div style="margin-top: 10px"></div>'#10'<div style="mask: linear-gradient(to left bo' +
      'ttom, red, blue)"></div>'#10'<div style="mask: linear-gradient(to left bottom, red, blue) exclude"><' +
      '/div>'#10'<div style="mask: none"></div>'#10'<div style="mask-composite: exclude"></div>'#10'<div st' +
      'yle="mask-composite: intersect"></div>'#10'<div style="mask-composite: subtract"></div>'#10'<div sty' +
      'le="mask-image: conic-gradient(red 0%, gold 100%)"></div>'#10'<div style="mask-image: radial-gradien' +
      't(at center, red, blue)"></div>'#10'<div style="mask-image: radial-gradient(farthest-corner at 50%, ' +
      'red, blue)"></div>'#10'<div style="mask-position: -20% -30px"></div>'#10'<div style="mask-position: ' +
      'center left"></div>'#10'<div style="mask-position: top center"></div>'#10'<div style="mask-repeat: r' +
      'epeat no-repeat"></div>'#10'<div style="mask-repeat: space repeat"></div>'#10'<div style="mask-repea' +
      't: space round"></div>'#10'<div style="mask-size: 1px"></div>'#10'<div style="mask-size: 1px auto"><' +
      '/div>'#10'<div style="mask-size: auto"></div>'#10'<div style="mask-type: alpha"></div>'#10'<div styl' +
      'e="mask-type: luminance"></div>'#10'<div style="max-block-size: 20%"></div>'#10'<div style="max-bloc' +
      'k-size: min-content"></div>'#10'<div style="max-block-size: none"></div>'#10'<div style="max-height:' +
      ' 10px"></div>'#10'<div style="max-height: calc(10px - 0.5em)"></div>'#10'<div style="max-height: non' +
      'e"></div>'#10'<div style="max-inline-size: 10px"></div>'#10'<div style="max-inline-size: calc(20% + ' +
      '10px)"></div>'#10'<div style="max-inline-size: min-content"></div>'#10'<div style="max-width: 0.5em"' +
      '></div>'#10'<div style="max-width: calc(10px + 0.5em)"></div>'#10'<div style="max-width: max-content' +
      '"></div>'#10'<div style="min-block-size: 20%"></div>'#10'<div style="min-block-size: calc(10px - 0.5' +
      'em)"></div>'#10'<div style="min-block-size: calc(20% + 10px)"></div>'#10'<div style="min-height: 0.5' +
      'em"></div>'#10'<div style="min-height: 10%"></div>'#10'<div style="min-height: calc(10% - 0.5em)"></' +
      'div>'#10'<div style="min-inline-size: 10px"></div>'#10'<div style="min-inline-size: auto"></div>'#10 +
      '<div style="min-inline-size: min-content"></div>'#10'<div style="min-width: 10px"></div>'#10'<div st' +
      'yle="min-width: calc(10px + 0.5em)"></div>'#10'<div style="min-width: calc(10px - 0.5em)"></div>'#10 +
      '<div style="mix-blend-mode: color-dodge"></div>'#10'<div style="mix-blend-mode: hue"></div>'#10'<div' +
      ' style="mix-blend-mode: lighten"></div>'#10'<div style="object-fit: contain"></div>'#10'<div style="' +
      'object-fit: cover"></div>'#10'<div style="object-fit: fill"></div>'#10'<div style="object-position: ' +
      'center center"></div>'#10'<div style="object-position: center left"></div>'#10'<div style="object-po' +
      'sition: top center"></div>'#10'<div style="opacity: 0"></div>'#10'<div style="opacity: 1"></div>'#10 +
      '<div style="opacity: max(0.5, 0)"></div>'#10'<div style="order: -45"></div>'#10'<div style="order: 0' +
      '"></div>'#10'<div style="order: 123"></div>'#10'<div style="orphans: 1"></div>'#10'<div style="orpha' +
      'ns: 234"></div>'#10'<div style="orphans: calc(1 + 234)"></div>'#10'<div style="outline: 3px ridge bl' +
      'ue"></div>'#10'<div style="outline: dashed thin"></div>'#10'<div style="outline: none"></div>'#10'<d' +
      'iv style="outline-color: currentColor"></div>'#10'<div style="outline-color: red"></div>'#10'<div st' +
      'yle="outline-color: rgba(10, 20, 30, 0.4)"></div>'#10'<div style="outline-style: auto"></div>'#10'<d' +
      'iv style="outline-style: dashed"></div>'#10'<div style="outline-style: inset"></div>'#10'<div style=' +
      '"outline-width: 0.5em"></div>'#10'<div style="outline-width: 1px"></div>'#10'<div style="outline-wid' +
      'th: calc(10px + 0.5em)"></div>'#10'<div style="overflow: clip auto"></div>'#10'<div style="overflow:' +
      ' hidden visible"></div>'#10'<div style="overflow: visible visible"></div>'#10'<div style="overflow-a' +
      'nchor: auto"></div>'#10'<div style="overflow-anchor: none"></div>'#10'<div style="overflow-block: cl' +
      'ip"></div>'#10'<div style="overflow-block: hidden"></div>'#10'<div style="overflow-block: visible"><' +
      '/div>'#10'<div style="overflow-clip-margin: border-box"></div>'#10'<div style="overflow-clip-margin:' +
      ' border-box calc(0.5em + 100px)"></div>'#10'<div style="overflow-clip-margin: padding-box 0px"></div' +
      '>'#10'<div style="overflow-inline: scroll"></div>'#10'<div style="overflow-inline: visible"></div>'#10 +
      '<div style="overflow-wrap: anywhere"></div>'#10'<div style="overflow-wrap: break-word"></div>'#10'<d' +
      'iv style="overflow-wrap: normal"></div>'#10'<div style="overflow-x: hidden"></div>'#10'<div style="o' +
      'verflow-x: scroll"></div>'#10'<div style="overflow-x: visible"></div>'#10'<div style="overflow-y: au' +
      'to"></div>'#10'<div style="overflow-y: clip"></div>'#10'<div style="overflow-y: visible"></div>'#10'<' +
      'div style="overscroll-behavior: chain chain"></div>'#10'<div style="overscroll-behavior: contain con' +
      'tain"></div>'#10'<div style="overscroll-behavior: contain none"></div>'#10'<div style="overscroll-be' +
      'havior-block: chain"></div>'#10'<div style="overscroll-behavior-block: contain"></div>'#10'<div styl' +
      'e="overscroll-behavior-block: none"></div>'#10'<div style="overscroll-behavior-inline: auto"></div>'#10 +
      '<div style="overscroll-behavior-inline: chain"></div>'#10'<div style="overscroll-behavior-inline: co' +
      'ntain"></div>'#10'<div style="overscroll-behavior-x: auto"></div>'#10'<div style="overscroll-behavio' +
      'r-x: chain"></div>'#10'<div style="overscroll-behavior-x: contain"></div>'#10'<div style="overscroll' +
      '-behavior-y: auto"></div>'#10'<div style="overscroll-behavior-y: contain"></div>'#10'<div style="ove' +
      'rscroll-behavior-y: none"></div>'#10'<div style="padding: 10px"></div>'#10'<div style="padding: 10px' +
      ' 20% 30% 40px"></div>'#10'<div style="padding: 10px 20px 30px 40px"></div>'#10'<div style="padding-b' +
      'lock: 10px"></div>'#10'<div style="padding-block: 10px 20%"></div>'#10'<div style="padding-block: 10' +
      'px 20px"></div>'#10'<div style="padding-block-end: 10%"></div>'#10'<div style="padding-block-end: 10' +
      'px"></div>'#10'<div style="padding-block-end: calc(10% - 40px)"></div>'#10'<div style="padding-block' +
      '-start: 0"></div>'#10'<div style="padding-block-start: 10px"></div>'#10'<div style="padding-block-st' +
      'art: calc(10% + 40px)"></div>'#10'<div style="padding-bottom: 30px"></div>'#10'<div style="padding-b' +
      'ottom: calc(10px - 0.5em)"></div>'#10'<div style="padding-inline: 0%"></div>'#10'<div style="padding' +
      '-inline: 10px 30%"></div>'#10'<div style="padding-inline: 20% calc(20% + 10px)"></div>'#10'<div styl' +
      'e="padding-inline-end: 1em"></div>'#10'<div style="padding-inline-end: calc(10% + 40px)"></div>'#10'<' +
      'div style="padding-inline-end: calc(10px - 0.5em)"></div>'#10'<div style="padding-inline-start: 20%"' +
      '></div>'#10'<div style="padding-inline-start: 30px"></div>'#10'<div style="padding-inline-start: cal' +
      'c(10% - 40px)"></div>'#10'<div style="padding-left: 40px"></div>'#10'<div style="padding-left: calc(' +
      '10px + 0.5em)"></div>'#10'<div style="padding-right: 20%"></div>'#10'<div style="padding-right: 20px' +
      '"></div>'#10'<div style="padding-right: calc(2em + 3%)"></div>'#10'<div style="padding-top: 10px"></' +
      'div>'#10'<div style="padding-top: calc(10% - 40px)"></div>'#10'<div style="page: AUTO"></div>'#10'<d' +
      'iv style="page: BLABLABLA"></div>'#10'<div style="page: xyzabc"></div>'#10'<div style="page-orientat' +
      'ion: rotate-left"></div>'#10'<div style="page-orientation: rotate-right"></div>'#10'<div style="page' +
      '-orientation: upright"></div>'#10'<div style="perspective-origin: bottom 10% right 20%"></div>'#10'<' +
      'div style="perspective-origin: center center"></div>'#10'<div style="perspective-origin: right 40%">' +
      '</div>'#10'<div style="place-content: baseline unsafe left"></div>'#10'<div style="place-content: no' +
      'rmal"></div>'#10'<div style="place-content: space-evenly unsafe end"></div>'#10'<div style="place-it' +
      'ems: center"></div>'#10'<div style="place-items: last baseline flex-start"></div>'#10'<div style="pl' +
      'ace-items: last baseline last baseline"></div>'#10'<div style="place-self: normal"></div>'#10'<div s' +
      'tyle="place-self: stretch"></div>'#10'<div style="place-self: unsafe center"></div>'#10'<div style="' +
      'position: absolute"></div>'#10'<div style="position: fixed"></div>'#10'<div style="position: relativ' +
      'e"></div>'#10'<div style="position-visibility: initial"></div>'#10'<div style="position-visibility: ' +
      'revert"></div>'#10'<div style="position-visibility: unset"></div>'#10'<div style="print-color-adjust' +
      ': economy"></div>'#10'<div style="print-color-adjust: exact"></div>'#10'<div style="resize: auto"></' +
      'div>'#10'<div style="resize: horizontal"></div>'#10'<div style="resize: none"></div>'#10'<div style=' +
      '"right: -10px"></div>'#10'<div style="right: calc(10px + 0.5em)"></div>'#10'<div style="right: calc(' +
      '10px - 0.5em)"></div>'#10'<div style="rotate: -0.5 0 0 400grad"></div>'#10'<div style="rotate: 0 -0.' +
      '5 0 400grad"></div>'#10'<div style="rotate: x 400grad"></div>'#10'<div style="row-gap: 0"></div>'#10 +
      '<div style="row-gap: 10px"></div>'#10'<div style="row-gap: calc(0.5em + 10px)"></div>'#10'<div style' +
      '="row-rule: 15px dashed skyblue, repeat(3, 3px solid red, 10px dotted blue)"></div>'#10'<div style="' +
      'row-rule: blue 6px"></div>'#10'<div style="row-rule: repeat(4, 10px solid red)"></div>'#10'<div styl' +
      'e="row-rule-break: intersection"></div>'#10'<div style="row-rule-break: none"></div>'#10'<div style=' +
      '"row-rule-break: normal"></div>'#10'<div style="row-rule-color: repeat(3, blue), repeat(4, red)"></d' +
      'iv>'#10'<div style="row-rule-color: repeat(3, red, green, blue)"></div>'#10'<div style="row-rule-col' +
      'or: repeat(4, red, green, cyan), repeat(5, yellow), blue"></div>'#10'<div style="row-rule-inset: -20' +
      'px"></div>'#10'<div style="row-rule-inset: 10px 20px / 30px 40px"></div>'#10'<div style="row-rule-in' +
      'set: calc(10px + 0.5em)"></div>'#10'<div style="row-rule-inset-cap: 10px"></div>'#10'<div style="row' +
      '-rule-inset-cap: 5% 10%"></div>'#10'<div style="row-rule-inset-cap: calc(10px - 0.5em)"></div>'#10'<' +
      'div style="row-rule-inset-cap-end: -20px"></div>'#10'<div style="row-rule-inset-cap-end: 10px"></div' +
      '>'#10'<div style="row-rule-inset-cap-end: calc(25% + 10px)"></div>'#10'<div style="row-rule-inset-ca' +
      'p-start: 10px"></div>'#10'<div style="row-rule-inset-cap-start: 30%"></div>'#10'<div style="row-rule' +
      '-inset-cap-start: calc(25% + 10px)"></div>'#10'<div style="row-rule-inset-end: 0"></div>'#10'<div st' +
      'yle="row-rule-inset-end: 5%"></div>'#10'<div style="row-rule-inset-end: calc(10px + 0.5em)"></div>'#10 +
      '<div style="row-rule-inset-junction: 10px 20px"></div>'#10'<div style="row-rule-inset-junction: 5%">' +
      '</div>'#10'<div style="row-rule-inset-junction: overlap-join"></div>'#10'<div style="row-rule-inset-' +
      'junction-end: 0.5em"></div>'#10'<div style="row-rule-inset-junction-end: calc(10px - 0.5em)"></div>'#10 +
      '<div style="row-rule-inset-junction-end: calc(25% + 10px)"></div>'#10'<div style="row-rule-inset-jun' +
      'ction-start: calc(10px + 0.5em)"></div>'#10'<div style="row-rule-inset-junction-start: calc(25% + 10' +
      'px)"></div>'#10'<div style="row-rule-inset-junction-start: overlap-join"></div>'#10'<div style="row-' +
      'rule-inset-start: 0px"></div>'#10'<div style="row-rule-inset-start: 30%"></div>'#10'<div style="row-' +
      'rule-inset-start: overlap-join"></div>'#10'<div style="row-rule-style: repeat(10, double)"></div>'#10 +
      '<div style="row-rule-style: repeat(3, dashed, double, dotted)"></div>'#10'<div style="row-rule-style' +
      ': repeat(calc(5 + 3), ridge)"></div>'#10'<div style="row-rule-visibility-items: around"></div>'#10'<' +
      'div style="row-rule-visibility-items: between"></div>'#10'<div style="row-rule-visibility-items: nor' +
      'mal"></div>'#10'<div style="row-rule-width: 2px, 4px, 6px"></div>'#10'<div style="row-rule-width: re' +
      'peat(1, 10px, thin, medium, thick)"></div>'#10'<div style="row-rule-width: repeat(4, 10px, 20px, 30p' +
      'x), repeat(5, 40px), 50px"></div>'#10'<div style="ruby-align: center"></div>'#10'<div style="ruby-al' +
      'ign: space-around"></div>'#10'<div style="ruby-align: start"></div>'#10'<div style="ruby-position: o' +
      'ver"></div>'#10'<div style="ruby-position: under"></div>'#10'<div style="rule: 10px dotted blue, rep' +
      'eat(4, blue, 5px yellow), repeat(auto, 5px solid red)"></div>'#10'<div style="rule: repeat(auto, 5px' +
      ' solid red), thin dotted green, 10px dotted blue, 15px double green"></div>'#10'<div style="rule: re' +
      'peat(auto, 6px blue, 5px solid red)"></div>'#10'<div style="rule-break: intersection"></div>'#10'<di' +
      'v style="rule-break: none"></div>'#10'<div style="rule-break: normal"></div>'#10'<div style="rule-co' +
      'lor: red, green, blue"></div>'#10'<div style="rule-color: repeat(3, blue), repeat(4, red)"></div>'#10 +
      '<div style="rule-color: repeat(auto, red, green), red"></div>'#10'<div style="rule-inset: 50%"></div' +
      '>'#10'<div style="rule-inset: overlap-join / 10px"></div>'#10'<div style="rule-inset: overlap-join 1' +
      '0px / overlap-join 10px"></div>'#10'<div style="rule-inset-cap: -20px"></div>'#10'<div style="rule-i' +
      'nset-cap: 5% 10%"></div>'#10'<div style="rule-inset-cap: overlap-join"></div>'#10'<div style="rule-i' +
      'nset-end: 30%"></div>'#10'<div style="rule-inset-end: 50%"></div>'#10'<div style="rule-inset-end: ov' +
      'erlap-join"></div>'#10'<div style="rule-inset-junction: -20px"></div>'#10'<div style="rule-inset-jun' +
      'ction: -20px 10px"></div>'#10'<div style="rule-inset-junction: 10px 20px"></div>'#10'<div style="rul' +
      'e-inset-start: 0"></div>'#10'<div style="rule-inset-start: 10px"></div>'#10'<div style="rule-inset-s' +
      'tart: 5%"></div>'#10'<div style="rule-overlap: column-over-row"></div>'#10'<div style="rule-overlap:' +
      ' row-over-column"></div>'#10'<div style="rule-style: dotted, dashed, solid"></div>'#10'<div style="r' +
      'ule-style: dotted, dashed, solid, groove, ridge"></div>'#10'<div style="rule-style: repeat(3, dashed' +
      ', double, dotted)"></div>'#10'<div style="rule-visibility-items: all"></div>'#10'<div style="rule-vi' +
      'sibility-items: around"></div>'#10'<div style="rule-visibility-items: between"></div>'#10'<div style' +
      '="rule-width: 10px, repeat(auto, 20px, 30px), repeat(4, thin, 50px, 60px)"></div>'#10'<div style="ru' +
      'le-width: repeat(auto, 10px, 20px), 30px"></div>'#10'<div style="rule-width: repeat(auto, min(5px, 1' +
      '0px)), repeat(5, 10px), calc(10px + 0.5em)"></div>'#10'<div style="scale: -100"></div>'#10'<div styl' +
      'e="scale: 1%"></div>'#10'<div style="scale: 100 200 300"></div>'#10'<div style="scroll-behavior: aut' +
      'o"></div>'#10'<div style="scroll-behavior: smooth"></div>'#10'<div style="scroll-initial-target: nea' +
      'rest"></div>'#10'<div style="scroll-initial-target: none"></div>'#10'<div style="scroll-margin: 0 0 ' +
      '0 0"></div>'#10'<div style="scroll-margin: 1px 2px"></div>'#10'<div style="scroll-margin: 30px 20px"' +
      '></div>'#10'<div style="scroll-margin-block: -10px"></div>'#10'<div style="scroll-margin-block: 10px' +
      '"></div>'#10'<div style="scroll-margin-block: 1px 2px"></div>'#10'<div style="scroll-margin-block-en' +
      'd: -10px"></div>'#10'<div style="scroll-margin-block-end: 10px"></div>'#10'<div style="scroll-margin' +
      '-block-end: calc(10px - 0.5em)"></div>'#10'<div style="scroll-margin-block-start: -10px"></div>'#10'<' +
      'div style="scroll-margin-block-start: 10px"></div>'#10'<div style="scroll-margin-block-start: calc(1' +
      '0px - 0.5em)"></div>'#10'<div style="scroll-margin-bottom: -10px"></div>'#10'<div style="scroll-marg' +
      'in-bottom: 0"></div>'#10'<div style="scroll-margin-bottom: calc(10px - 0.5em)"></div>'#10'<div style' +
      '="scroll-margin-inline: -10px"></div>'#10'<div style="scroll-margin-inline: -40px"></div>'#10'<div s' +
      'tyle="scroll-margin-inline: 1px 2px"></div>'#10'<div style="scroll-margin-inline-end: -10px"></div>'#10 +
      '<div style="scroll-margin-inline-end: 10px"></div>'#10'<div style="scroll-margin-inline-end: calc(10' +
      'px - 0.5em)"></div>'#10'<div style="scroll-margin-inline-start: -10px"></div>'#10'<div style="scroll' +
      '-margin-inline-start: 10px"></div>'#10'<div style="scroll-margin-inline-start: calc(10px - 0.5em)"><' +
      '/div>'#10'<div style="scroll-margin-left: 0"></div>'#10'<div style="scroll-margin-left: 10px"></div>' +
      #10'<div style="scroll-margin-left: calc(10px - 0.5em)"></div>'#10'<div style="scroll-margin-right: -' +
      '10px"></div>'#10'<div style="scroll-margin-right: 10px"></div>'#10'<div style="scroll-margin-right: ' +
      'calc(10px - 0.5em)"></div>'#10'<div style="scroll-margin-top: -10px"></div>'#10'<div style="scroll-m' +
      'argin-top: 0"></div>'#10'<div style="scroll-margin-top: 10px"></div>'#10'<div style="scroll-marker-g' +
      'roup: after links"></div>'#10'<div style="scroll-marker-group: before tabs"></div>'#10'<div style="s' +
      'croll-marker-group: unset"></div>'#10'<div style="scroll-padding: 10px"></div>'#10'<div style="scrol' +
      'l-padding: 1px 2px 3%"></div>'#10'<div style="scroll-padding: 1px 2px 3px"></div>'#10'<div style="sc' +
      'roll-padding-block: 1px 2px"></div>'#10'<div style="scroll-padding-block: auto 10px"></div>'#10'<div' +
      ' style="scroll-padding-block: calc(10px - 0.5em)"></div>'#10'<div style="scroll-padding-block-end: 1' +
      '0px"></div>'#10'<div style="scroll-padding-block-end: 20%"></div>'#10'<div style="scroll-padding-blo' +
      'ck-end: calc(10px + 0.5em)"></div>'#10'<div style="scroll-padding-block-start: 10px"></div>'#10'<div' +
      ' style="scroll-padding-block-start: 20%"></div>'#10'<div style="scroll-padding-block-start: auto"></' +
      'div>'#10'<div style="scroll-padding-bottom: 10px"></div>'#10'<div style="scroll-padding-bottom: 20%"' +
      '></div>'#10'<div style="scroll-padding-bottom: auto"></div>'#10'<div style="scroll-padding-inline: 1' +
      '0px"></div>'#10'<div style="scroll-padding-inline: 1px auto"></div>'#10'<div style="scroll-padding-i' +
      'nline: auto auto"></div>'#10'<div style="scroll-padding-inline-end: 20%"></div>'#10'<div style="scro' +
      'll-padding-inline-end: auto"></div>'#10'<div style="scroll-padding-inline-end: calc(50% + 60px)"></d' +
      'iv>'#10'<div style="scroll-padding-inline-start: 20%"></div>'#10'<div style="scroll-padding-inline-s' +
      'tart: calc(10px - 0.5em)"></div>'#10'<div style="scroll-padding-inline-start: calc(50% + 60px)"></di' +
      'v>'#10'<div style="scroll-padding-left: calc(10px + 0.5em)"></div>'#10'<div style="scroll-padding-le' +
      'ft: calc(10px - 0.5em)"></div>'#10'<div style="scroll-padding-left: calc(50% + 60px)"></div>'#10'<di' +
      'v style="scroll-padding-right: auto"></div>'#10'<div style="scroll-padding-right: calc(10px + 0.5em)' +
      '"></div>'#10'<div style="scroll-padding-right: calc(10px - 0.5em)"></div>'#10'<div style="scroll-pad' +
      'ding-top: 20%"></div>'#10'<div style="scroll-padding-top: auto"></div>'#10'<div style="scroll-paddin' +
      'g-top: calc(50% + 60px)"></div>'#10'<div style="scroll-snap-align: center end"></div>'#10'<div style' +
      '="scroll-snap-align: none"></div>'#10'<div style="scroll-snap-align: start"></div>'#10'<div style="s' +
      'croll-snap-stop: always"></div>'#10'<div style="scroll-snap-stop: normal"></div>'#10'<div style="scr' +
      'oll-snap-type: block"></div>'#10'<div style="scroll-snap-type: x"></div>'#10'<div style="scroll-snap' +
      '-type: y"></div>'#10'<div style="scroll-target-group: auto"></div>'#10'<div style="scroll-target-gro' +
      'up: inherit"></div>'#10'<div style="scroll-target-group: initial"></div>'#10'<div style="scrollbar-g' +
      'utter: auto"></div>'#10'<div style="scrollbar-gutter: stable"></div>'#10'<div style="scrollbar-gutte' +
      'r: stable both-edges"></div>'#10'<div style="shape-image-threshold: -100%"></div>'#10'<div style="sh' +
      'ape-image-threshold: 0.5"></div>'#10'<div style="shape-image-threshold: 300%"></div>'#10'<div style=' +
      '"shape-margin: 0"></div>'#10'<div style="shape-margin: 37.5%"></div>'#10'<div style="shape-margin: c' +
      'alc(10px + 0.5em)"></div>'#10'<div style="shape-outside: circle(at center)"></div>'#10'<div style="s' +
      'hape-outside: circle(at left bottom)"></div>'#10'<div style="size: auto"></div>'#10'<div style="size' +
      ': initial"></div>'#10'<div style="size: jis-b5"></div>'#10'<div style="tab-size: 0"></div>'#10'<div ' +
      'style="tab-size: 4"></div>'#10'<div style="tab-size: calc(10px + (sign(2cqw - 10px) * 5px))"></div>'#10 +
      '<div style="table-layout: auto"></div>'#10'<div style="table-layout: fixed"></div>'#10'<div style="t' +
      'ext-align: center"></div>'#10'<div style="text-align: end"></div>'#10'<div style="text-align: left">' +
      '</div>'#10'<div style="text-align-last: end"></div>'#10'<div style="text-align-last: justify"></div>' +
      #10'<div style="text-align-last: right"></div>'#10'<div style="text-autospace: initial"></div>'#10'<d' +
      'iv style="text-autospace: no-autospace"></div>'#10'<div style="text-autospace: normal"></div>'#10'<d' +
      'iv style="text-box: text alphabetic trim-both"></div>'#10'<div style="text-box: trim-both auto"></di' +
      'v>'#10'<div style="text-box: trim-start"></div>'#10'<div style="text-box-trim: none"></div>'#10'<div' +
      ' style="text-box-trim: trim-both"></div>'#10'<div style="text-box-trim: trim-end"></div>'#10'<div st' +
      'yle="text-combine-upright: all"></div>'#10'<div style="text-combine-upright: none"></div>'#10'<div s' +
      'tyle="text-decoration: underline dashed rgb(0, 255, 0)"></div>'#10'<div style="text-decoration: unde' +
      'rline overline line-through blink"></div>'#10'<div style="text-decoration: underline overline line-t' +
      'hrough blink red"></div>'#10'<div style="text-decoration-color: inherit"></div>'#10'<div style="text' +
      '-decoration-color: red"></div>'#10'<div style="text-decoration-color: rgba(10, 20, 30, 0.4)"></div>'#10 +
      '<div style="text-decoration-line: blink line-through overline underline"></div>'#10'<div style="text' +
      '-decoration-line: overline blink line-through"></div>'#10'<div style="text-decoration-line: underlin' +
      'e line-through blink overline"></div>'#10'<div style="text-decoration-skip-ink: all"></div>'#10'<div' +
      ' style="text-decoration-skip-ink: auto"></div>'#10'<div style="text-decoration-skip-ink: none"></div' +
      '>'#10'<div style="text-decoration-style: dashed"></div>'#10'<div style="text-decoration-style: dotte' +
      'd"></div>'#10'<div style="text-decoration-style: solid"></div>'#10'<div style="text-emphasis: black"' +
      '></div>'#10'<div style="text-emphasis: dot red"></div>'#10'<div style="text-emphasis: none"></div>'#10 +
      '<div style="text-emphasis-position: over"></div>'#10'<div style="text-emphasis-position: over left">' +
      '</div>'#10'<div style="text-emphasis-position: under"></div>'#10'<div style="text-emphasis-style: &q' +
      'uot;*&quot;"></div>'#10'<div style="text-emphasis-style: double-circle"></div>'#10'<div style="text-' +
      'emphasis-style: open sesame"></div>'#10'<div style="text-fit: grow per-line"></div>'#10'<div style="' +
      'text-fit: grow per-line 200%"></div>'#10'<div style="text-fit: none"></div>'#10'<div style="text-ind' +
      'ent: 20% each-line"></div>'#10'<div style="text-indent: calc(50% + 60px) each-line hanging"></div>'#10 +
      '<div style="text-indent: hanging 20% each-line"></div>'#10'<div style="text-justify: auto"></div>'#10 +
      '<div style="text-justify: inter-word"></div>'#10'<div style="text-justify: none"></div>'#10'<div sty' +
      'le="text-orientation: mixed"></div>'#10'<div style="text-orientation: sideways"></div>'#10'<div styl' +
      'e="text-orientation: upright"></div>'#10'<div style="text-overflow: clip"></div>'#10'<div style="tex' +
      't-overflow: ellipsis"></div>'#10'<div style="text-shadow: -10px 20px 30px"></div>'#10'<div style="te' +
      'xt-shadow: lime 10px 20px 30px, blue 40px 50px"></div>'#10'<div style="text-shadow: rgb(255, 0, 0) 1' +
      '0px 20px"></div>'#10'<div style="text-size-adjust: 0%"></div>'#10'<div style="text-size-adjust: auto' +
      '"></div>'#10'<div style="text-size-adjust: calc(10% + 5%)"></div>'#10'<div style="text-spacing-trim:' +
      ' normal"></div>'#10'<div style="text-spacing-trim: space-all"></div>'#10'<div style="text-spacing-tr' +
      'im: space-first"></div>'#10'<div style="text-transform: math-auto"></div>'#10'<div style="text-trans' +
      'form: none"></div>'#10'<div style="text-transform: uppercase"></div>'#10'<div style="text-underline-' +
      'position: auto"></div>'#10'<div style="text-underline-position: right"></div>'#10'<div style="text-u' +
      'nderline-position: right from-font"></div>'#10'<div style="text-wrap: auto"></div>'#10'<div style="t' +
      'ext-wrap: auto nowrap"></div>'#10'<div style="text-wrap: pretty"></div>'#10'<div style="text-wrap-mo' +
      'de: initial"></div>'#10'<div style="text-wrap-mode: unset"></div>'#10'<div style="text-wrap-mode: wr' +
      'ap"></div>'#10'<div style="text-wrap-style: inherit"></div>'#10'<div style="text-wrap-style: initial' +
      '"></div>'#10'<div style="text-wrap-style: revert"></div>'#10'<div style="top: auto"></div>'#10'<div ' +
      'style="top: calc(10px + 0.5em)"></div>'#10'<div style="top: calc(50% + 60px)"></div>'#10'<div style=' +
      '"transform-box: content-box"></div>'#10'<div style="transform-box: fill-box"></div>'#10'<div style="' +
      'transform-box: stroke-box"></div>'#10'<div style="transform-origin: -1px"></div>'#10'<div style="tra' +
      'nsform-origin: -1px -2px -3px"></div>'#10'<div style="transform-origin: 10% center"></div>'#10'<div ' +
      'style="translate: 0"></div>'#10'<div style="translate: 0% 0% 100px"></div>'#10'<div style="translate' +
      ': 100px 200px 300px"></div>'#10'<div style="unicode-bidi: isolate-override"></div>'#10'<div style="u' +
      'nicode-bidi: normal"></div>'#10'<div style="unicode-bidi: plaintext"></div>'#10'<div style="user-sel' +
      'ect: all"></div>'#10'<div style="user-select: none"></div>'#10'<div style="user-select: text"></div>' +
      #10'<div style="vertical-align: 0"></div>'#10'<div style="vertical-align: 0.5em"></div>'#10'<div styl' +
      'e="vertical-align: calc(20% - 10px)"></div>'#10'<div style="visibility: collapse"></div>'#10'<div st' +
      'yle="visibility: hidden"></div>'#10'<div style="visibility: visible"></div>'#10'<div style="white-sp' +
      'ace: pre-line"></div>'#10'<div style="white-space: preserve"></div>'#10'<div style="white-space: pre' +
      'serve nowrap"></div>'#10'<div style="white-space-collapse: preserve"></div>'#10'<div style="white-sp' +
      'ace-collapse: revert"></div>'#10'<div style="white-space-collapse: revert-layer"></div>'#10'<div sty' +
      'le="widows: 1"></div>'#10'<div style="widows: 234"></div>'#10'<div style="widows: calc(1 + 234)"></d' +
      'iv>'#10'<div style="width: 10%"></div>'#10'<div style="width: auto"></div>'#10'<div style="width: ma' +
      'x-content"></div>'#10'<div style="will-change: Not-A-Property"></div>'#10'<div style="will-change: T' +
      'RANSFORM"></div>'#10'<div style="will-change: transform, --var"></div>'#10'<div style="word-break: a' +
      'uto-phrase"></div>'#10'<div style="word-break: keep-all"></div>'#10'<div style="word-break: normal">' +
      '</div>'#10'<div style="word-spacing: calc(10% - 20%)"></div>'#10'<div style="word-spacing: calc(10px' +
      ' - 0.5em)"></div>'#10'<div style="word-spacing: calc(40% + 50px)"></div>'#10'<div style="word-wrap: ' +
      'anywhere"></div>'#10'<div style="word-wrap: break-word"></div>'#10'<div style="word-wrap: normal"></' +
      'div>'#10'<div style="writing-mode: horizontal-tb"></div>'#10'<div style="writing-mode: vertical-lr">' +
      '</div>'#10'<div style="writing-mode: vertical-rl"></div>'#10'<div style="z-index: -789"></div>'#10'<' +
      'div style="z-index: 0"></div>'#10'<div style="z-index: auto"></div>'#10'<div style="zoom: 0.75"></di' +
      'v>'#10'<div style="zoom: calc(1 + (sign(2cqw - 3cqw) * 0.5))"></div>'#10'<div style="zoom: calc(100%' +
      ' + (sign(2cqw - 10px) * 50%))"></div>'#10'<div style="clip-path: shape(nonzero from left 10px top 0,' +
      ' curve by 1em 2px with 3px 4px from start/1px 2px from end, hline to x-end, vline to center, hline t' +
      'o right, smooth to right 5px top 2px with center, arc by 1px 2px of 3px ccw rotate .25turn small, ar' +
      'c to top of 2px 2px cw large, vline by 1%, move to 1px 2px, close)"></div>'#10'<div style="clip-path' +
      ': shape(from 1px 1px)"></div>'#10'<div style="clip-path: shape(from 1px 1px, line to 2px 3px 4px)"><' +
      '/div>'#10'<div style="clip-path: path(nonzero, &quot;m1 1 h-5 v-3 c1 1 2 2 3.33333333 3 s 1 2 3 4 q1' +
      ' 1 2 2 t3 3 a5 6 7 0 1 8 9 z m1 1e-7&quot;) border-box"></div>'#10'<div style="clip-path: path(&quot' +
      ';m1 1 h-5 x&quot;)"></div>'#10'<div style="clip-path: path(&quot;&quot;)"></div>'#10'<div style="sha' +
      'pe-outside: path(evenodd, &quot;M1 1L2 3&quot;)"></div>'#10'<div style="shape-outside: shape(evenodd' +
      ' from 1em 1em, line by 1em 2em) content-box"></div>'#10'<div style="d: path(&quot;m1 1 h-5&quot;)"><' +
      '/div>'#10'<div style="d: path(&quot;&quot;)"></div>'#10'<div style="d: path(evenodd, &quot;m1 1 h-5&' +
      'quot;)"></div>'#10'<div style="d: none"></div>';
    Styles: 'accent-color: auto'#10'align-content: normal'#10'align-items: normal'#10'align-self: auto'#10'alignm' +
      'ent-baseline: auto'#10'anchor-name: none'#10'anchor-scope: none'#10'animation-composition: replace'#10 +
      'animation-delay: 0s'#10'animation-direction: normal'#10'animation-duration: 0s'#10'animation-fill-mo' +
      'de: none'#10'animation-iteration-count: 1'#10'animation-name: none'#10'animation-play-state: running' +
      #10'animation-range-end: normal'#10'animation-range-start: normal'#10'animation-timeline: auto'#10'an' +
      'imation-timing-function: ease'#10'animation-trigger: none'#10'app-region: none'#10'appearance: none'#10 +
      'aspect-ratio: auto'#10'backdrop-filter: none'#10'backface-visibility: visible'#10'background-attachm' +
      'ent: scroll'#10'background-blend-mode: normal'#10'background-clip: border-box'#10'background-color: ' +
      'rgba(0, 0, 0, 0)'#10'background-image: none'#10'background-origin: padding-box'#10'background-positi' +
      'on: 0% 0%'#10'background-repeat: repeat'#10'background-size: auto'#10'baseline-shift: 0px'#10'baseli' +
      'ne-source: auto'#10'block-size: auto'#10'border-block-end-color: rgb(0, 0, 0)'#10'border-block-end-s' +
      'tyle: none'#10'border-block-end-width: 0px'#10'border-block-start-color: rgb(0, 0, 0)'#10'border-blo' +
      'ck-start-style: none'#10'border-block-start-width: 0px'#10'border-bottom-color: rgb(0, 0, 0)'#10'bor' +
      'der-bottom-left-radius: 0px'#10'border-bottom-right-radius: 0px'#10'border-bottom-style: none'#10'bo' +
      'rder-bottom-width: 0px'#10'border-collapse: separate'#10'border-end-end-radius: 0px'#10'border-end-s' +
      'tart-radius: 0px'#10'border-image-outset: 0'#10'border-image-repeat: stretch'#10'border-image-slice:' +
      ' 100%'#10'border-image-source: none'#10'border-image-width: 1'#10'border-inline-end-color: rgb(0, 0,' +
      ' 0)'#10'border-inline-end-style: none'#10'border-inline-end-width: 0px'#10'border-inline-start-color' +
      ': rgb(0, 0, 0)'#10'border-inline-start-style: none'#10'border-inline-start-width: 0px'#10'border-lef' +
      't-color: rgb(0, 0, 0)'#10'border-left-style: none'#10'border-left-width: 0px'#10'border-right-color:' +
      ' rgb(0, 0, 0)'#10'border-right-style: none'#10'border-right-width: 0px'#10'border-shape: none'#10'bo' +
      'rder-start-end-radius: 0px'#10'border-start-start-radius: 0px'#10'border-top-color: rgb(0, 0, 0)'#10 +
      'border-top-left-radius: 0px'#10'border-top-right-radius: 0px'#10'border-top-style: none'#10'border-t' +
      'op-width: 0px'#10'bottom: auto'#10'box-decoration-break: slice'#10'box-shadow: none'#10'box-sizing: ' +
      'content-box'#10'break-after: auto'#10'break-before: auto'#10'break-inside: auto'#10'buffered-renderi' +
      'ng: auto'#10'caption-side: top'#10'caret-animation: auto'#10'caret-color: rgb(0, 0, 0)'#10'caret-sha' +
      'pe: auto'#10'clear: none'#10'clip: auto'#10'clip-path: none'#10'clip-rule: nonzero'#10'color: rgb(0,' +
      ' 0, 0)'#10'color-interpolation: srgb'#10'color-interpolation-filters: linearrgb'#10'color-rendering:' +
      ' auto'#10'color-scheme: normal'#10'column-count: auto'#10'column-fill: balance'#10'column-gap: norma' +
      'l'#10'column-height: auto'#10'column-rule-break: normal'#10'column-rule-color: rgb(0, 0, 0)'#10'colu' +
      'mn-rule-inset-cap-end: 0px'#10'column-rule-inset-cap-start: 0px'#10'column-rule-inset-junction-end: ' +
      '0px'#10'column-rule-inset-junction-start: 0px'#10'column-rule-style: none'#10'column-rule-visibility' +
      '-items: normal'#10'column-rule-width: 3px'#10'column-span: none'#10'column-width: auto'#10'column-wr' +
      'ap: auto'#10'contain: none'#10'contain-intrinsic-block-size: none'#10'contain-intrinsic-height: none' +
      #10'contain-intrinsic-inline-size: none'#10'contain-intrinsic-size: none'#10'contain-intrinsic-width:' +
      ' none'#10'container-name: none'#10'container-type: normal'#10'content: normal'#10'content-visibility' +
      ': visible'#10'corner-bottom-left-shape: round'#10'corner-bottom-right-shape: round'#10'corner-end-en' +
      'd-shape: round'#10'corner-end-start-shape: round'#10'corner-start-end-shape: round'#10'corner-start-' +
      'start-shape: round'#10'corner-top-left-shape: round'#10'corner-top-right-shape: round'#10'counter-in' +
      'crement: none'#10'counter-reset: none'#10'counter-set: none'#10'cursor: auto'#10'cx: 0px'#10'cy: 0px' +
      #10'd: none'#10'direction: ltr'#10'display: none'#10'dominant-baseline: auto'#10'dynamic-range-limit:' +
      ' no-limit'#10'empty-cells: show'#10'field-sizing: fixed'#10'fill: rgb(0, 0, 0)'#10'fill-opacity: 1'#10 +
      'fill-rule: nonzero'#10'filter: none'#10'flex-basis: auto'#10'flex-direction: row'#10'flex-grow: 0'#10 +
      'flex-line-count: 1'#10'flex-shrink: 1'#10'flex-wrap: nowrap'#10'float: none'#10'flood-color: rgb(0, ' +
      '0, 0)'#10'flood-opacity: 1'#10'font-family: "Times New Roman"'#10'font-feature-settings: normal'#10'f' +
      'ont-kerning: auto'#10'font-language-override: normal'#10'font-optical-sizing: auto'#10'font-palette:' +
      ' normal'#10'font-size: 16px'#10'font-size-adjust: none'#10'font-stretch: 100%'#10'font-style: normal' +
      #10'font-synthesis-small-caps: auto'#10'font-synthesis-style: auto'#10'font-synthesis-weight: auto'#10 +
      'font-variant: normal'#10'font-variant-alternates: normal'#10'font-variant-caps: normal'#10'font-vari' +
      'ant-east-asian: normal'#10'font-variant-emoji: normal'#10'font-variant-ligatures: normal'#10'font-va' +
      'riant-numeric: normal'#10'font-variant-position: normal'#10'font-variation-settings: normal'#10'font' +
      '-weight: 400'#10'forced-color-adjust: auto'#10'grid-auto-columns: auto'#10'grid-auto-flow: row'#10'g' +
      'rid-auto-rows: auto'#10'grid-column-end: auto'#10'grid-column-start: auto'#10'grid-row-end: auto'#10 +
      'grid-row-start: auto'#10'grid-template-areas: none'#10'grid-template-columns: none'#10'grid-template' +
      '-rows: none'#10'height: auto'#10'hyphenate-character: auto'#10'hyphenate-limit-chars: auto'#10'hyphe' +
      'ns: manual'#10'image-orientation: from-image'#10'image-rendering: auto'#10'initial-letter: normal'#10 +
      'inline-size: auto'#10'inset-block-end: auto'#10'inset-block-start: auto'#10'inset-inline-end: auto'#10 +
      'inset-inline-start: auto'#10'interactivity: auto'#10'interest-delay-end: normal'#10'interest-delay-s' +
      'tart: normal'#10'interpolate-size: numeric-only'#10'isolation: auto'#10'justify-content: normal'#10'j' +
      'ustify-items: normal'#10'justify-self: auto'#10'left: auto'#10'letter-spacing: normal'#10'lighting-c' +
      'olor: rgb(255, 255, 255)'#10'line-break: auto'#10'line-height: normal'#10'list-style-image: none'#10 +
      'list-style-position: outside'#10'list-style-type: disc'#10'margin-block-end: 0px'#10'margin-block-st' +
      'art: 0px'#10'margin-bottom: 0px'#10'margin-inline-end: 0px'#10'margin-inline-start: 0px'#10'margin-l' +
      'eft: 0px'#10'margin-right: 0px'#10'margin-top: 0px'#10'marker-end: none'#10'marker-mid: none'#10'mar' +
      'ker-start: none'#10'mask-clip: border-box'#10'mask-composite: add'#10'mask-image: none'#10'mask-mode' +
      ': match-source'#10'mask-origin: border-box'#10'mask-position: 0% 0%'#10'mask-repeat: repeat'#10'mask' +
      '-size: auto'#10'mask-type: luminance'#10'math-depth: 0'#10'math-shift: normal'#10'math-style: normal' +
      #10'max-block-size: none'#10'max-height: none'#10'max-inline-size: none'#10'max-width: none'#10'min-b' +
      'lock-size: 0px'#10'min-height: 0px'#10'min-inline-size: 0px'#10'min-width: 0px'#10'mix-blend-mode: n' +
      'ormal'#10'object-fit: fill'#10'object-position: 50% 50%'#10'object-view-box: none'#10'offset-anchor:' +
      ' auto'#10'offset-distance: 0px'#10'offset-path: none'#10'offset-position: normal'#10'offset-rotate: ' +
      'auto 0deg'#10'opacity: 1'#10'order: 0'#10'orphans: 2'#10'outline-color: rgb(0, 0, 0)'#10'outline-off' +
      'set: 0px'#10'outline-style: none'#10'outline-width: 3px'#10'overflow-anchor: auto'#10'overflow-block' +
      ': visible'#10'overflow-clip-margin: 0px'#10'overflow-inline: visible'#10'overflow-wrap: normal'#10'o' +
      'verflow-x: visible'#10'overflow-y: visible'#10'overlay: none'#10'overscroll-behavior-block: auto'#10 +
      'overscroll-behavior-inline: auto'#10'overscroll-behavior-x: auto'#10'overscroll-behavior-y: auto'#10 +
      'padding-block-end: 0px'#10'padding-block-start: 0px'#10'padding-bottom: 0px'#10'padding-inline-end: ' +
      '0px'#10'padding-inline-start: 0px'#10'padding-left: 0px'#10'padding-right: 0px'#10'padding-top: 0px'#10 +
      'paint-order: normal'#10'perspective: none'#10'perspective-origin: 50% 50%'#10'pointer-events: auto'#10 +
      'position: static'#10'position-anchor: none'#10'position-area: none'#10'position-try-fallbacks: none'#10 +
      'position-try-order: normal'#10'position-visibility: anchors-visible'#10'print-color-adjust: economy'#10 +
      'quotes: auto'#10'r: 0px'#10'reading-flow: normal'#10'reading-order: 0'#10'resize: none'#10'right: au' +
      'to'#10'rotate: none'#10'row-gap: normal'#10'row-rule-break: normal'#10'row-rule-color: rgb(0, 0, 0)'#10 +
      'row-rule-inset-cap-end: 0px'#10'row-rule-inset-cap-start: 0px'#10'row-rule-inset-junction-end: 0px'#10 +
      'row-rule-inset-junction-start: 0px'#10'row-rule-style: none'#10'row-rule-visibility-items: normal'#10 +
      'row-rule-width: 3px'#10'ruby-align: space-around'#10'ruby-position: over'#10'rule-overlap: row-over-' +
      'column'#10'rx: auto'#10'ry: auto'#10'scale: none'#10'scroll-behavior: auto'#10'scroll-initial-target' +
      ': none'#10'scroll-margin-block-end: 0px'#10'scroll-margin-block-start: 0px'#10'scroll-margin-bottom:' +
      ' 0px'#10'scroll-margin-inline-end: 0px'#10'scroll-margin-inline-start: 0px'#10'scroll-margin-left: 0' +
      'px'#10'scroll-margin-right: 0px'#10'scroll-margin-top: 0px'#10'scroll-marker-group: none'#10'scroll-' +
      'padding-block-end: auto'#10'scroll-padding-block-start: auto'#10'scroll-padding-bottom: auto'#10'scr' +
      'oll-padding-inline-end: auto'#10'scroll-padding-inline-start: auto'#10'scroll-padding-left: auto'#10 +
      'scroll-padding-right: auto'#10'scroll-padding-top: auto'#10'scroll-snap-align: none'#10'scroll-snap-' +
      'stop: normal'#10'scroll-snap-type: none'#10'scroll-target-group: none'#10'scroll-timeline-axis: bloc' +
      'k'#10'scroll-timeline-name: none'#10'scrollbar-color: auto'#10'scrollbar-gutter: auto'#10'scrollbar-' +
      'width: auto'#10'shape-image-threshold: 0'#10'shape-margin: 0px'#10'shape-outside: none'#10'shape-ren' +
      'dering: auto'#10'speak: normal'#10'stop-color: rgb(0, 0, 0)'#10'stop-opacity: 1'#10'stroke: none'#10 +
      'stroke-dasharray: none'#10'stroke-dashoffset: 0px'#10'stroke-linecap: butt'#10'stroke-linejoin: mite' +
      'r'#10'stroke-miterlimit: 4'#10'stroke-opacity: 1'#10'stroke-width: 1px'#10'tab-size: 8'#10'table-lay' +
      'out: auto'#10'text-align: start'#10'text-align-last: auto'#10'text-anchor: start'#10'text-autospace:' +
      ' no-autospace'#10'text-box-edge: auto'#10'text-box-trim: none'#10'text-combine-upright: none'#10'tex' +
      't-decoration: none'#10'text-decoration-color: rgb(0, 0, 0)'#10'text-decoration-line: none'#10'text-d' +
      'ecoration-skip-ink: auto'#10'text-decoration-style: solid'#10'text-decoration-thickness: auto'#10'te' +
      'xt-emphasis-color: rgb(0, 0, 0)'#10'text-emphasis-position: over'#10'text-emphasis-style: none'#10't' +
      'ext-fit: none'#10'text-indent: 0px'#10'text-justify: auto'#10'text-orientation: mixed'#10'text-overf' +
      'low: clip'#10'text-rendering: auto'#10'text-shadow: none'#10'text-size-adjust: auto'#10'text-spacing' +
      '-trim: normal'#10'text-transform: none'#10'text-underline-offset: auto'#10'text-underline-position: ' +
      'auto'#10'text-wrap-mode: wrap'#10'text-wrap-style: auto'#10'timeline-scope: none'#10'timeline-trigge' +
      'r-activation-range-end: normal'#10'timeline-trigger-activation-range-start: normal'#10'timeline-trig' +
      'ger-active-range-end: auto'#10'timeline-trigger-active-range-start: auto'#10'timeline-trigger-name: ' +
      'none'#10'timeline-trigger-source: auto'#10'top: auto'#10'touch-action: auto'#10'transform: none'#10't' +
      'ransform-box: view-box'#10'transform-origin: 50% 50%'#10'transform-style: flat'#10'transition-behavi' +
      'or: normal'#10'transition-delay: 0s'#10'transition-duration: 0s'#10'transition-property: all'#10'tra' +
      'nsition-timing-function: ease'#10'translate: none'#10'trigger-scope: none'#10'unicode-bidi: normal'#10 +
      'user-select: auto'#10'vector-effect: none'#10'vertical-align: baseline'#10'view-timeline-axis: block' +
      #10'view-timeline-inset: auto'#10'view-timeline-name: none'#10'view-transition-class: none'#10'view-t' +
      'ransition-group: normal'#10'view-transition-name: root'#10'view-transition-scope: none'#10'visibilit' +
      'y: visible'#10'white-space-collapse: collapse'#10'widows: 2'#10'width: auto'#10'will-change: auto'#10 +
      'word-break: normal'#10'word-spacing: 0px'#10'writing-mode: horizontal-tb'#10'x: 0px'#10'y: 0px'#10'z' +
      '-index: auto'#10'zoom: 1'#10'-webkit-border-horizontal-spacing: 0px'#10'-webkit-border-image: none'#10 +
      '-webkit-border-vertical-spacing: 0px'#10'-webkit-box-align: stretch'#10'-webkit-box-decoration-break' +
      ': slice'#10'-webkit-box-direction: normal'#10'-webkit-box-flex: 0'#10'-webkit-box-ordinal-group: 1'#10 +
      '-webkit-box-orient: horizontal'#10'-webkit-box-pack: start'#10'-webkit-box-reflect: none'#10'-webkit' +
      '-font-smoothing: auto'#10'-webkit-line-break: auto'#10'-webkit-line-clamp: none'#10'-webkit-locale: ' +
      'auto'#10'-webkit-mask-box-image: none'#10'-webkit-mask-box-image-outset: 0'#10'-webkit-mask-box-imag' +
      'e-repeat: stretch'#10'-webkit-mask-box-image-slice: 0 fill'#10'-webkit-mask-box-image-source: none'#10 +
      '-webkit-mask-box-image-width: auto'#10'-webkit-mask-position-x: 0%'#10'-webkit-mask-position-y: 0%'#10 +
      '-webkit-rtl-ordering: logical'#10'-webkit-ruby-position: before'#10'-webkit-tap-highlight-color: rgb' +
      'a(0, 0, 0, 0.18)'#10'-webkit-text-combine: none'#10'-webkit-text-decorations-in-effect: none'#10'-we' +
      'bkit-text-fill-color: rgb(0, 0, 0)'#10'-webkit-text-orientation: vertical-right'#10'-webkit-text-sec' +
      'urity: none'#10'-webkit-text-stroke-color: rgb(0, 0, 0)'#10'-webkit-text-stroke-width: 0px'#10'-webk' +
      'it-user-drag: auto'#10'-webkit-user-modify: read-only'#10'-webkit-writing-mode: horizontal-tb'#10#10 +
      'view-transition-name: none'#10#10'display: block'#10'margin-block-end: 8px'#10'margin-block-start: 8' +
      'px'#10'margin-bottom: 8px'#10'margin-inline-end: 8px'#10'margin-inline-start: 8px'#10'margin-left: 8' +
      'px'#10'margin-right: 8px'#10'margin-top: 8px'#10'view-transition-name: none'#10#10'border-bottom-lef' +
      't-radius: 50% 60px'#10'border-end-start-radius: 50% 60px'#10'display: block'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'border-bottom-right-radius: 30px 40%'#10'border-end-end-radi' +
      'us: 30px 40%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bord' +
      'er-bottom-left-radius: 1px'#10'border-bottom-right-radius: 1px 2%'#10'border-end-end-radius: 1px 2%'#10 +
      'border-end-start-radius: 1px'#10'border-start-end-radius: 1px'#10'border-start-start-radius: 1px'#10 +
      'border-top-left-radius: 1px'#10'border-top-right-radius: 1px'#10'display: block'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'border-bottom-left-radius: 4% 80px'#10'border-bottom-rig' +
      'ht-radius: 3px 80px'#10'border-end-end-radius: 3px 80px'#10'border-end-start-radius: 4% 80px'#10'bor' +
      'der-start-end-radius: 2% 80px'#10'border-start-start-radius: 1px 80px'#10'border-top-left-radius: 1p' +
      'x 80px'#10'border-top-right-radius: 2% 80px'#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'border-start-start-radius: 10px'#10'border-top-left-radius: 10px'#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'border-start-end-radius: 20%'#10'border-top-right' +
      '-radius: 20%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-line-clamp: 1'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-line-clamp: 6'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'align-content: end'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'align-content: baseline'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'align-content: space-evenly'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'align-items: end'#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'align-items: safe self-end'#10'display: block'#10'unicode-bidi: iso' +
      'late'#10'view-transition-name: none'#10#10'align-items: self-start'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'align-self: flex-start'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'align-self: self-start'#10'display: block'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'alignment-baseline: hanging'#10'display: block'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'alignment-baseline: middle'#10'display: block'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'margin-block-end: 8px'#10'margin-block-st' +
      'art: 8px'#10'margin-bottom: 8px'#10'margin-inline-end: 8px'#10'margin-inline-start: 8px'#10'margin-l' +
      'eft: 8px'#10'margin-right: 8px'#10'margin-top: 8px'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: inline'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: inline'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'aspect-ratio: 16 / 0'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'aspect-ratio: 16.3 / 1' +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'aspect-ratio: 16 /' +
      ' 9'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backdrop-filte' +
      'r: invert(1)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backdrop-filter: sepia(0)' +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backface-visibilit' +
      'y: hidden'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-clip: border-area' +
      #10'background-origin: border-box'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'background-clip: content-box'#10'background-origin: border-box'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'background-attachment: local'#10'display: block'#10'unicode-bid' +
      'i: isolate'#10'view-transition-name: none'#10#10'background-attachment: local'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'background-blend-mode: hue'#10'display: block'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'background-blend-mode: lighten'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'background-clip: content-box'#10'display: block'#10'unicode-bid' +
      'i: isolate'#10'view-transition-name: none'#10#10'background-clip: content-box'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-clip: border-area text'#10'di' +
      'splay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-color: rgb(2' +
      '55, 255, 255)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bac' +
      'kground-color: rgb(255, 255, 255)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'background-color: rgb(0, 0, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'background-image: radial-gradient(50px, rgb(255, 0, 0), rgb(0, 0, 255' +
      '))'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-ima' +
      'ge: radial-gradient(in oklch decreasing hue, color(srgb 1 0 0), rgb(0, 0, 255))'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-image: radial-gradient(in okl' +
      'ch decreasing hue, rgb(255, 0, 0), rgb(0, 0, 255))'#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'background-origin: border-box'#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'background-origin: border-box'#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-origin: content-box'#10'displa' +
      'y: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-position: 5% 0%'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-position: ' +
      '2px 18px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backgrou' +
      'nd-position: 50% 6px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'background-position: 50% 0%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'background-position: 50% 0%'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'background-position: calc(100% + 10px) 0%'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'background-position: 0% -20%'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-position: 0% 2px'#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-position: 0% 50%'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'background-repeat: re' +
      'peat space'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'backgr' +
      'ound-repeat: repeat-y'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'background-repeat: round'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'background-size: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'background-size: auto 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'background-size: cover'#10'display: block'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'baseline-shift: -10px'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'baseline-shift: 5px'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'baseline-shift: sub'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'block-size: 10px'#10'display: block'#10'height: 10px'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'block-size: min-content'#10'display: block'#10'height: min-content'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(255, 0, 0)'#10 +
      'border-block-end-style: dotted'#10'border-block-end-width: 1px'#10'border-block-start-color: rgb(255' +
      ', 0, 0)'#10'border-block-start-style: dotted'#10'border-block-start-width: 1px'#10'border-bottom-col' +
      'or: rgb(255, 0, 0)'#10'border-bottom-style: dotted'#10'border-bottom-width: 1px'#10'border-inline-en' +
      'd-color: rgb(255, 0, 0)'#10'border-inline-end-style: dotted'#10'border-inline-end-width: 1px'#10'bor' +
      'der-inline-start-color: rgb(255, 0, 0)'#10'border-inline-start-style: dotted'#10'border-inline-start' +
      '-width: 1px'#10'border-left-color: rgb(255, 0, 0)'#10'border-left-style: dotted'#10'border-left-widt' +
      'h: 1px'#10'border-right-color: rgb(255, 0, 0)'#10'border-right-style: dotted'#10'border-right-width:' +
      ' 1px'#10'border-top-color: rgb(255, 0, 0)'#10'border-top-style: dotted'#10'border-top-width: 1px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-colo' +
      'r: rgb(0, 0, 255)'#10'border-block-end-style: dotted'#10'border-block-end-width: 5px'#10'border-bloc' +
      'k-start-color: rgb(0, 0, 255)'#10'border-block-start-style: dotted'#10'border-block-start-width: 5px' +
      #10'border-bottom-color: rgb(0, 0, 255)'#10'border-bottom-style: dotted'#10'border-bottom-width: 5px'#10 +
      'border-inline-end-color: rgb(0, 0, 255)'#10'border-inline-end-style: dotted'#10'border-inline-end-wi' +
      'dth: 5px'#10'border-inline-start-color: rgb(0, 0, 255)'#10'border-inline-start-style: dotted'#10'bor' +
      'der-inline-start-width: 5px'#10'border-left-color: rgb(0, 0, 255)'#10'border-left-style: dotted'#10'b' +
      'order-left-width: 5px'#10'border-right-color: rgb(0, 0, 255)'#10'border-right-style: dotted'#10'bord' +
      'er-right-width: 5px'#10'border-top-color: rgb(0, 0, 255)'#10'border-top-style: dotted'#10'border-top' +
      '-width: 5px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'borde' +
      'r-block-end-color: rgb(0, 128, 0)'#10'border-block-end-style: double'#10'border-block-end-width: 1px' +
      #10'border-block-start-color: rgb(0, 128, 0)'#10'border-block-start-style: double'#10'border-block-st' +
      'art-width: 1px'#10'border-bottom-color: rgb(0, 128, 0)'#10'border-bottom-style: double'#10'border-bo' +
      'ttom-width: 1px'#10'border-inline-end-color: rgb(0, 128, 0)'#10'border-inline-end-style: double'#10'b' +
      'order-inline-end-width: 1px'#10'border-inline-start-color: rgb(0, 128, 0)'#10'border-inline-start-st' +
      'yle: double'#10'border-inline-start-width: 1px'#10'border-left-color: rgb(0, 128, 0)'#10'border-left' +
      '-style: double'#10'border-left-width: 1px'#10'border-right-color: rgb(0, 128, 0)'#10'border-right-st' +
      'yle: double'#10'border-right-width: 1px'#10'border-top-color: rgb(0, 128, 0)'#10'border-top-style: d' +
      'ouble'#10'border-top-width: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'border-block-end-color: rgb(255, 0, 0)'#10'border-block-end-style: dotted'#10'border-' +
      'block-end-width: 1px'#10'border-block-start-color: rgb(255, 0, 0)'#10'border-block-start-style: dott' +
      'ed'#10'border-block-start-width: 1px'#10'border-bottom-color: rgb(255, 0, 0)'#10'border-bottom-style' +
      ': dotted'#10'border-bottom-width: 1px'#10'border-top-color: rgb(255, 0, 0)'#10'border-top-style: dot' +
      'ted'#10'border-top-width: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'border-block-end-style: double'#10'border-block-end-width: 3px'#10'border-block-start-s' +
      'tyle: double'#10'border-block-start-width: 3px'#10'border-bottom-style: double'#10'border-bottom-wid' +
      'th: 3px'#10'border-top-style: double'#10'border-top-width: 3px'#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(34, 51, 68)'#10'border-blo' +
      'ck-start-color: rgb(34, 51, 68)'#10'border-bottom-color: rgb(34, 51, 68)'#10'border-top-color: rgb(3' +
      '4, 51, 68)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border' +
      '-block-end-color: rgb(34, 51, 68)'#10'border-block-start-color: rgb(34, 51, 68)'#10'border-bottom-co' +
      'lor: rgb(34, 51, 68)'#10'border-top-color: rgb(34, 51, 68)'#10'display: block'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(2, 3, 4)'#10'border-block-star' +
      't-color: rgba(0, 0, 0, 0)'#10'border-bottom-color: rgb(2, 3, 4)'#10'border-top-color: rgba(0, 0, 0, ' +
      '0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-e' +
      'nd-color: rgb(255, 0, 0)'#10'border-block-end-style: dotted'#10'border-block-end-width: 2px'#10'bord' +
      'er-bottom-color: rgb(255, 0, 0)'#10'border-bottom-style: dotted'#10'border-bottom-width: 2px'#10'dis' +
      'play: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(34, 51, 68)'#10'b' +
      'order-bottom-color: rgb(34, 51, 68)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'border-block-end-color: rgb(34, 51, 68)'#10'border-bottom-color: rgb(34, 51, 68)'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-colo' +
      'r: rgba(0, 0, 0, 0)'#10'border-bottom-color: rgba(0, 0, 0, 0)'#10'display: block'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'border-block-end-style: dashed'#10'border-block-end-wid' +
      'th: 3px'#10'border-bottom-style: dashed'#10'border-bottom-width: 3px'#10'display: block'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-style: double'#10'border-block-' +
      'end-width: 3px'#10'border-bottom-style: double'#10'border-bottom-width: 3px'#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-style: ridge'#10'border-' +
      'block-end-width: 3px'#10'border-bottom-style: ridge'#10'border-bottom-width: 3px'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'borde' +
      'r-block-start-color: rgb(0, 128, 0)'#10'border-top-color: rgb(0, 128, 0)'#10'display: block'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-start-color: rgb(0, 128, 0)'#10 +
      'border-block-start-style: double'#10'border-block-start-width: 1px'#10'border-top-color: rgb(0, 128,' +
      ' 0)'#10'border-top-style: double'#10'border-top-width: 1px'#10'display: block'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'border-block-start-color: rgb(2, 3, 4)'#10'border-top-color: rgb(2, 3, 4)'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-start-sty' +
      'le: dotted'#10'border-block-start-width: 3px'#10'border-top-style: dotted'#10'border-top-width: 3px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-start-st' +
      'yle: inset'#10'border-block-start-width: 3px'#10'border-top-style: inset'#10'border-top-width: 3px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-start-st' +
      'yle: solid'#10'border-block-start-width: 3px'#10'border-top-style: solid'#10'border-top-width: 3px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'border-block-end-style: dotted'#10'border-block-end-width: 3px'#10'border-block-start-s' +
      'tyle: dotted'#10'border-block-start-width: 3px'#10'border-bottom-style: dotted'#10'border-bottom-wid' +
      'th: 3px'#10'border-top-style: dotted'#10'border-top-width: 3px'#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'border-block-end-style: groove'#10'border-block-end-wi' +
      'dth: 3px'#10'border-block-start-style: double'#10'border-block-start-width: 3px'#10'border-bottom-st' +
      'yle: groove'#10'border-bottom-width: 3px'#10'border-top-style: double'#10'border-top-width: 3px'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-style' +
      ': hidden'#10'border-block-start-style: hidden'#10'border-bottom-style: hidden'#10'border-top-style: ' +
      'hidden'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'border-block-end-color: rgb(0, 128, 0)'#10'border-bottom-color: rgb(0, 12' +
      '8, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-bloc' +
      'k-end-color: rgb(0, 128, 0)'#10'border-bottom-color: rgb(0, 128, 0)'#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'border-bottom-left-radius: 50% 60px'#10'border-en' +
      'd-start-radius: 50% 60px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'border-bottom-right-radius: 30px 40%'#10'border-end-end-radius: 30px 40%'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-bottom-right-radius: 18px 40%'#10 +
      'border-end-end-radius: 18px 40%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'border-block-end-style: groove'#10'border-block-end-width: 3px'#10'border-bottom-styl' +
      'e: groove'#10'border-bottom-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'border-collapse: collapse'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-color: rgb(255, ' +
      '0, 0)'#10'border-block-start-color: rgb(255, 0, 0)'#10'border-bottom-color: rgb(255, 0, 0)'#10'borde' +
      'r-inline-end-color: rgb(255, 255, 0)'#10'border-inline-start-color: rgb(255, 255, 0)'#10'border-left' +
      '-color: rgb(255, 255, 0)'#10'border-right-color: rgb(255, 255, 0)'#10'border-top-color: rgb(255, 0, ' +
      '0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-s' +
      'tart-color: rgb(255, 0, 0)'#10'border-inline-end-color: rgb(255, 255, 0)'#10'border-inline-start-col' +
      'or: rgb(255, 255, 0)'#10'border-left-color: rgb(255, 255, 0)'#10'border-right-color: rgb(255, 255, 0' +
      ')'#10'border-top-color: rgb(255, 0, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'border-image-slice: 1'#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'border-image-outset: 1px 2 3px 4'#10'border-image-slice: 1 2% 3 4% fill'#10 +
      'border-image-width: 3'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'border-image-repeat: repeat round'#10'display: block'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'border-image-outset: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'border-image-outset: 1px 2 3px 4'#10'display: block'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'border-image-outset: 2'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'border-image-repeat: repeat round'#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-image-repeat: round space'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-image-repeat: ' +
      'space'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-imag' +
      'e-slice: 1 2% 3'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'b' +
      'order-image-slice: 1% 2 3% 4 fill'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'border-image-slice: 1 2% 3 4% fill'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'border-image-source: conic-gradient(from 114.592deg, rgb(255, 0, 0' +
      '), rgb(0, 0, 255) 250deg)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10'-webkit-border-image: conic-gradient(from 114.592deg, rgb(255, 0, 0), rgb(0, 0, 255) 250deg) 1' +
      '00% / 1 / 0 stretch'#10#10'border-image-source: linear-gradient(45deg, rgb(255, 0, 0) calc(10% + 5px' +
      '), rgb(0, 0, 255) 90%)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      '-webkit-border-image: linear-gradient(45deg, rgb(255, 0, 0) calc(10% + 5px), rgb(0, 0, 255) 90%) 100' +
      '% / 1 / 0 stretch'#10#10'border-image-source: radial-gradient(circle at 25% 40%, rgb(255, 0, 0), rgb' +
      '(0, 0, 255))'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit' +
      '-border-image: radial-gradient(circle at 25% 40%, rgb(255, 0, 0), rgb(0, 0, 255)) 100% / 1 / 0 stret' +
      'ch'#10#10'border-image-width: 0'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border' +
      '-image-width: 20% 10px auto 1'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'border-inline-end-color: rgb(255, 0, 0)'#10'border-inline-end-style: dotted'#10'border-' +
      'inline-end-width: 1px'#10'border-inline-start-color: rgb(255, 0, 0)'#10'border-inline-start-style: d' +
      'otted'#10'border-inline-start-width: 1px'#10'border-left-color: rgb(255, 0, 0)'#10'border-left-style' +
      ': dotted'#10'border-left-width: 1px'#10'border-right-color: rgb(255, 0, 0)'#10'border-right-style: d' +
      'otted'#10'border-right-width: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'border-inline-end-style: double'#10'border-inline-end-width: 3px'#10'border-inline-' +
      'start-style: double'#10'border-inline-start-width: 3px'#10'border-left-style: double'#10'border-left' +
      '-width: 3px'#10'border-right-style: double'#10'border-right-width: 3px'#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-color: rgb(2, 3, 4)'#10'bord' +
      'er-inline-start-color: rgb(2, 3, 4)'#10'border-left-color: rgb(2, 3, 4)'#10'border-right-color: rgb(' +
      '2, 3, 4)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-i' +
      'nline-end-color: rgb(34, 51, 68)'#10'border-inline-start-color: rgb(34, 51, 68)'#10'border-left-colo' +
      'r: rgb(34, 51, 68)'#10'border-right-color: rgb(34, 51, 68)'#10'display: block'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'border-inline-end-color: rgb(2, 3, 4)'#10'border-inline-st' +
      'art-color: rgba(0, 0, 0, 0)'#10'border-left-color: rgba(0, 0, 0, 0)'#10'border-right-color: rgb(2, 3' +
      ', 4)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inlin' +
      'e-end-color: rgb(255, 0, 0)'#10'border-inline-end-style: dotted'#10'border-inline-end-width: 2px'#10 +
      'border-right-color: rgb(255, 0, 0)'#10'border-right-style: dotted'#10'border-right-width: 2px'#10'di' +
      'splay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-color: rgb(34, 51, 68)'#10 +
      'border-right-color: rgb(34, 51, 68)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'border-inline-end-color: rgb(34, 51, 68)'#10'border-right-color: rgb(34, 51, 68)'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-col' +
      'or: rgba(0, 0, 0, 0)'#10'border-right-color: rgba(0, 0, 0, 0)'#10'display: block'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'border-inline-end-style: double'#10'border-inline-end-w' +
      'idth: 3px'#10'border-right-style: double'#10'border-right-width: 3px'#10'display: block'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-style: hidden'#10'border-right' +
      '-style: hidden'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bo' +
      'rder-inline-end-style: ridge'#10'border-inline-end-width: 3px'#10'border-right-style: ridge'#10'bord' +
      'er-right-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'border-inline-start-color: rgb(0, 128, 0)'#10'border-left-color: r' +
      'gb(0, 128, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bor' +
      'der-inline-start-color: rgb(0, 128, 0)'#10'border-inline-start-style: double'#10'border-inline-start' +
      '-width: 1px'#10'border-left-color: rgb(0, 128, 0)'#10'border-left-style: double'#10'border-left-widt' +
      'h: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-start-color: rgb(' +
      '2, 3, 4)'#10'border-left-color: rgb(2, 3, 4)'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'border-inline-start-style: dotted'#10'border-inline-start-width: 3px'#10 +
      'border-left-style: dotted'#10'border-left-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'border-inline-start-style: groove'#10'border-inline-start-width: 3' +
      'px'#10'border-left-style: groove'#10'border-left-width: 3px'#10'display: block'#10'unicode-bidi: iso' +
      'late'#10'view-transition-name: none'#10#10'border-inline-start-style: inset'#10'border-inline-start-' +
      'width: 3px'#10'border-left-style: inset'#10'border-left-width: 3px'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-e' +
      'nd-style: dotted'#10'border-inline-end-width: 3px'#10'border-inline-start-style: dotted'#10'border-i' +
      'nline-start-width: 3px'#10'border-left-style: dotted'#10'border-left-width: 3px'#10'border-right-sty' +
      'le: dotted'#10'border-right-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'border-inline-end-style: groove'#10'border-inline-end-width: 3px'#10'border-in' +
      'line-start-style: double'#10'border-inline-start-width: 3px'#10'border-left-style: double'#10'border' +
      '-left-width: 3px'#10'border-right-style: groove'#10'border-right-width: 3px'#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-style: hidden'#10'borde' +
      'r-inline-start-style: hidden'#10'border-left-style: hidden'#10'border-right-style: hidden'#10'displa' +
      'y: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'border-inline-start-color: rgb(255, 0, 0)'#10'border-inline-start-style: dotted'#10'border' +
      '-inline-start-width: 1px'#10'border-left-color: rgb(255, 0, 0)'#10'border-left-style: dotted'#10'bor' +
      'der-left-width: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'border-inline-start-color: rgb(0, 0, 255)'#10'border-left-color: rgb(0, 0, 255)'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-start-style: ridge'#10'bor' +
      'der-inline-start-width: 3px'#10'border-left-style: ridge'#10'border-left-width: 3px'#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'border-bottom-left-radius: 2%'#10'border-bottom-right-' +
      'radius: 2% 3px'#10'border-end-end-radius: 2% 3px'#10'border-end-start-radius: 2%'#10'border-start-en' +
      'd-radius: 2%'#10'border-start-start-radius: 1px'#10'border-top-left-radius: 1px'#10'border-top-right' +
      '-radius: 2%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'borde' +
      'r-bottom-left-radius: 80px 4%'#10'border-bottom-right-radius: 80px 3px'#10'border-end-end-radius: 80' +
      'px 3px'#10'border-end-start-radius: 80px 4%'#10'border-start-end-radius: 80px 2%'#10'border-start-st' +
      'art-radius: 80px 1px'#10'border-top-left-radius: 80px 1px'#10'border-top-right-radius: 80px 2%'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-style: double'#10'border-' +
      'inline-end-width: 3px'#10'border-right-style: double'#10'border-right-width: 3px'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-inline-end-color: rgb(255, 255, 0' +
      ')'#10'border-right-color: rgb(255, 255, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'border-inline-end-style: double'#10'border-inline-end-width: 3px'#10'borde' +
      'r-right-style: double'#10'border-right-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'border-shape: circle() polygon(10px 10px, 100px 10px, 10px 100px) border-box'#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-shape: circle()'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-shape: circle()' +
      ' margin-box circle() view-box'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-border-horizontal-spacin' +
      'g: 10px'#10'-webkit-border-vertical-spacing: 20px'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10'-webkit-border-horizontal-spacing: 2px'#10'-webkit-border-vertical-sp' +
      'acing: 18px'#10#10'border-block-end-style: inset'#10'border-block-end-width: 3px'#10'border-block-st' +
      'art-style: inset'#10'border-block-start-width: 3px'#10'border-bottom-style: inset'#10'border-bottom-' +
      'width: 3px'#10'border-inline-end-style: outset'#10'border-inline-end-width: 3px'#10'border-inline-st' +
      'art-style: outset'#10'border-inline-start-width: 3px'#10'border-left-style: outset'#10'border-left-w' +
      'idth: 3px'#10'border-right-style: outset'#10'border-right-width: 3px'#10'border-top-style: inset'#10 +
      'border-top-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-end-s' +
      'tyle: dotted'#10'border-block-end-width: 3px'#10'border-bottom-style: dotted'#10'border-bottom-width' +
      ': 3px'#10'border-inline-end-style: hidden'#10'border-inline-start-style: dashed'#10'border-inline-st' +
      'art-width: 3px'#10'border-left-style: dashed'#10'border-left-width: 3px'#10'border-right-style: hidd' +
      'en'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-block-start-color: rgb(255, 0,' +
      ' 0)'#10'border-top-color: rgb(255, 0, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'border-start-start-radius: 10px'#10'border-top-left-radius: 10px'#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-start-start-radius: 4' +
      '0px 0px'#10'border-top-left-radius: 40px 0px'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'border-start-start-radius: 2px'#10'border-top-left-radius: 2px'#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'border-start-end-radius: 2' +
      '0%'#10'border-top-right-radius: 20%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'border-block-start-style: solid'#10'border-block-start-width: 3px'#10'border-top-' +
      'style: solid'#10'border-top-width: 3px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'bottom: -10px'#10'display: block'#10'inset-block-end: -10px'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'bottom: -20%'#10'display: block'#10'inset-' +
      'block-end: -20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'box-decoration-break: clone'#10'display: ' +
      'block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-box-decoration-break: clo' +
      'ne'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'box-shadow:' +
      ' rgb(0, 0, 0) 1px -2px 0px 0px inset, rgb(255, 0, 0) -3px 4px 0px 0px'#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'box-shadow: rgb(0, 0, 0) 4px -4px 0px 0px inset' +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'box-shadow: rgb(0,' +
      ' 128, 0) 4px -4px 0px 0px inset'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'box-sizing: border-box'#10'display: block'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'b' +
      'reak-after: avoid'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'break-after: avoid-page'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'break-after: column'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'break-before: avoi' +
      'd'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'break-before: a' +
      'void-page'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'break-inside: avoid-column'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'break-inside: avoid-p' +
      'age'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'caption-side:' +
      ' bottom'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bid' +
      'i: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'caret-color: rgba(10, 20, 30, 0.4)'#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'clear: inline-end'#10'display: block'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'clear: inline-start'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'clip: rect(10px, -20px, auto, auto)'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'clip: rect(10px, 20px, -30px, 40px)'#10'display: block'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'clip-path: inset(0px 0% 0% 64px)'#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'clip-rule: evenodd'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'border-block-end-color: color(srgb 0.25 1.5 0.75)'#10'border-bl' +
      'ock-start-color: color(srgb 0.25 1.5 0.75)'#10'border-bottom-color: color(srgb 0.25 1.5 0.75)'#10'bo' +
      'rder-inline-end-color: color(srgb 0.25 1.5 0.75)'#10'border-inline-start-color: color(srgb 0.25 1.5 ' +
      '0.75)'#10'border-left-color: color(srgb 0.25 1.5 0.75)'#10'border-right-color: color(srgb 0.25 1.5 0' +
      '.75)'#10'border-top-color: color(srgb 0.25 1.5 0.75)'#10'caret-color: color(srgb 0.25 1.5 0.75)'#10'c' +
      'olor: color(srgb 0.25 1.5 0.75)'#10'column-rule-color: color(srgb 0.25 1.5 0.75)'#10'display: block'#10 +
      'outline-color: color(srgb 0.25 1.5 0.75)'#10'row-rule-color: color(srgb 0.25 1.5 0.75)'#10'text-deco' +
      'ration-color: color(srgb 0.25 1.5 0.75)'#10'text-emphasis-color: color(srgb 0.25 1.5 0.75)'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: color(srgb 0.25 1.5 0.7' +
      '5)'#10'-webkit-text-stroke-color: color(srgb 0.25 1.5 0.75)'#10#10'border-block-end-color: rgb(191, ' +
      '191, 0)'#10'border-block-start-color: rgb(191, 191, 0)'#10'border-bottom-color: rgb(191, 191, 0)'#10 +
      'border-inline-end-color: rgb(191, 191, 0)'#10'border-inline-start-color: rgb(191, 191, 0)'#10'border' +
      '-left-color: rgb(191, 191, 0)'#10'border-right-color: rgb(191, 191, 0)'#10'border-top-color: rgb(191' +
      ', 191, 0)'#10'caret-color: rgb(191, 191, 0)'#10'color: rgb(191, 191, 0)'#10'column-rule-color: rgb(1' +
      '91, 191, 0)'#10'display: block'#10'outline-color: rgb(191, 191, 0)'#10'row-rule-color: rgb(191, 191,' +
      ' 0)'#10'text-decoration-color: rgb(191, 191, 0)'#10'text-emphasis-color: rgb(191, 191, 0)'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(191, 191, 0)'#10'-we' +
      'bkit-text-stroke-color: rgb(191, 191, 0)'#10#10'border-block-end-color: rgb(215, 167, 191)'#10'borde' +
      'r-block-start-color: rgb(215, 167, 191)'#10'border-bottom-color: rgb(215, 167, 191)'#10'border-inlin' +
      'e-end-color: rgb(215, 167, 191)'#10'border-inline-start-color: rgb(215, 167, 191)'#10'border-left-co' +
      'lor: rgb(215, 167, 191)'#10'border-right-color: rgb(215, 167, 191)'#10'border-top-color: rgb(215, 16' +
      '7, 191)'#10'caret-color: rgb(215, 167, 191)'#10'color: rgb(215, 167, 191)'#10'column-rule-color: rgb' +
      '(215, 167, 191)'#10'display: block'#10'outline-color: rgb(215, 167, 191)'#10'row-rule-color: rgb(215' +
      ', 167, 191)'#10'text-decoration-color: rgb(215, 167, 191)'#10'text-emphasis-color: rgb(215, 167, 191' +
      ')'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-fill-color: rgb(215, 167' +
      ', 191)'#10'-webkit-text-stroke-color: rgb(215, 167, 191)'#10#10'display: block'#10'unicode-bidi: iso' +
      'late'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'color-interpolation-filters: srgb'#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'color-scheme: light dark'#10'display: block'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'color-scheme: light dark only'#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'color-scheme: light purple'#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-count: 1'#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'column-count: 235'#10'display: block'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'column-fill: auto'#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'column-gap: 4%'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'column-gap: 30px'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'column-gap: 2px'#10'display: block'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'column-rule-width: 100px'#10'display: block'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'column-rule-color: repeat(4, rgb(135, 206, 235)), repeat(3, rgb(255,' +
      ' 0, 0), rgb(0, 0, 0))'#10'column-rule-style: repeat(4, hidden), repeat(3, solid, dotted)'#10'column-' +
      'rule-width: repeat(4, 5px), repeat(3, 5px, 10px)'#10'display: block'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'column-rule-color: rgb(255, 0, 0), repeat(auto, rgb(0, 128, 0)), rgb' +
      '(0, 0, 255)'#10'column-rule-style: ridge, repeat(auto, solid), dotted'#10'column-rule-width: 3px, re' +
      'peat(auto, 5px), 10px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'column-rule-break: intersection'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'column-rule-break: none'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'column-rule-color: rgb(255, 0, 0), repeat(3, rgb(0, 0, 255)), rgb(0, 0, 255), repeat(4, rgb(255, ' +
      '0, 0), rgb(0, 128, 0), rgb(0, 255, 255))'#10'display: block'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'column-rule-color: repeat(4, rgb(255, 255, 0))'#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-color: repeat(auto, rgb(255, 0, 0)' +
      ', rgb(0, 128, 0)), rgb(255, 0, 0)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'column-rule-inset-cap-end: -20px'#10'column-rule-inset-cap-start: -20px'#10'column-' +
      'rule-inset-junction-end: -20px'#10'column-rule-inset-junction-start: -20px'#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-end: overlap-join'#10 +
      'column-rule-inset-cap-start: 10px'#10'column-rule-inset-junction-end: overlap-join'#10'column-rule-i' +
      'nset-junction-start: 10px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'column-rule-inset-cap-end: 5%'#10'column-rule-inset-cap-start: 5%'#10'column-rule-inset-jun' +
      'ction-end: 5%'#10'column-rule-inset-junction-start: 5%'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'column-rule-inset-cap-end: 20px'#10'column-rule-inset-cap-start: 1' +
      '0px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-i' +
      'nset-cap-end: 30%'#10'column-rule-inset-cap-start: 30%'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'column-rule-inset-cap-end: 2px'#10'column-rule-inset-cap-start: 2p' +
      'x'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-ins' +
      'et-cap-end: -20px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'column-rule-inset-cap-end: calc(25% + 10px)'#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'column-rule-inset-cap-end: overlap-join'#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-start: -20px'#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-start: 10p' +
      'x'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-ins' +
      'et-cap-start: calc(25% + 10px)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'column-rule-inset-cap-end: -20px'#10'column-rule-inset-junction-end: -20px'#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-end: 50%'#10'column-rule-in' +
      'set-junction-end: 50%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'column-rule-inset-junction-end: -20px'#10'column-rule-inset-junction-start: -20px'#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-junction-end: ' +
      '18px'#10'column-rule-inset-junction-start: 18px'#10'display: block'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'column-rule-inset-junction-end: calc(25% + 10px)'#10'column-rule-inse' +
      't-junction-start: calc(25% + 10px)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'column-rule-inset-junction-end: 8px'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'column-rule-inset-junction-end: 18px'#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-junction-end: calc(25% + 10p' +
      'x)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-in' +
      'set-junction-start: 8px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'column-rule-inset-junction-start: 10px'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'column-rule-inset-junction-start: overlap-join'#10'display: block'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'column-rule-inset-cap-start: 30%'#10'column-rule-inset-junction-sta' +
      'rt: 30%'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-ru' +
      'le-inset-cap-start: overlap-join'#10'column-rule-inset-junction-start: overlap-join'#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-style: repeat(1, dash' +
      'ed, double, dotted, solid)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'column-rule-style: repeat(4, dotted, double, dashed), repeat(auto, solid), ridge'#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-style: repeat(' +
      '4, none, ridge, solid), repeat(5, hidden), double'#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'column-rule-visibility-items: around'#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-visibility-items: between'#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-width: 2px, 4px, 6px'#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-width: repeat(1, 10' +
      'px, 1px, 3px, 5px)'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'column-rule-width: repeat(4, 10px, 20px, 30px), repeat(5, 40px), 50px'#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'column-span: all'#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'column-width: 0px'#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'column-width: 2px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'column-count: 2'#10'column-height: 40px'#10'column-width: 4px'#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'column-count: 2'#10'column-width: 10px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'contain: inline-size'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain: layout paint'#10'display: block' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain: content'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-intrinsic-block-size: auto 1px'#10 +
      'contain-intrinsic-height: auto 1px'#10'contain-intrinsic-size: none auto 1px'#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-intrinsic-block-size: auto none'#10 +
      'contain-intrinsic-height: auto none'#10'contain-intrinsic-size: none auto none'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'contain-intrinsic-block-size: 1px'#10'contain-intrinsic-height:' +
      ' 1px'#10'contain-intrinsic-size: none 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'contain-intrinsic-block-size: auto 1px'#10'contain-intrinsic-height: auto 1' +
      'px'#10'contain-intrinsic-size: none auto 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'contain-intrinsic-inline-size: 1px'#10'contain-intrinsic-size: 1px none'#10'contain-intrinsic-wid' +
      'th: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-i' +
      'ntrinsic-inline-size: 32px'#10'contain-intrinsic-size: 32px none'#10'contain-intrinsic-width: 32px'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-intrinsic-block-size: auto 1px'#10 +
      'contain-intrinsic-height: auto 1px'#10'contain-intrinsic-inline-size: auto 1px'#10'contain-intrinsic' +
      '-size: auto 1px'#10'contain-intrinsic-width: auto 1px'#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'contain-intrinsic-block-size: auto 1px'#10'contain-intrinsic-heigh' +
      't: auto 1px'#10'contain-intrinsic-inline-size: auto 1px'#10'contain-intrinsic-size: auto 1px'#10'con' +
      'tain-intrinsic-width: auto 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain' +
      '-intrinsic-inline-size: 32px'#10'contain-intrinsic-size: 32px none'#10'contain-intrinsic-width: 32px' +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-intrinsic-' +
      'inline-size: auto 1px'#10'contain-intrinsic-size: auto 1px none'#10'contain-intrinsic-width: auto 1p' +
      'x'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'content: "(" counters(counter-name, ".",' +
      ' counter-style) ")"'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'content: counter(counter-name) "potato"'#10'display: block'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'content: counters(counter-name, ".") / "alt text"'#10'display: block'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'contain-intrinsic-block-size: auto none'#10'c' +
      'ontain-intrinsic-height: auto none'#10'contain-intrinsic-inline-size: auto none'#10'contain-intrinsi' +
      'c-size: auto none'#10'contain-intrinsic-width: auto none'#10'content-visibility: auto'#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'content-visibility: hidden'#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'counter-increment: first -1 second 1 third ' +
      '99'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'counter-increm' +
      'ent: myCounter 7 otherCounter 1'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'counter-increment: section -2'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'counter-reset: a 1 b 2 c 3 a 4 b 5'#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'counter-reset: chapter 0'#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'counter-reset: section -2'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'counter-set: myCounter 5'#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'counter-set: section 1'#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'counter-set: section 15'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'cursor: crosshair'#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'cursor: move'#10'disp' +
      'lay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'cursor: wait'#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'direction: rtl'#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: flex'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: inline-flex'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: ruby'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bl' +
      'ock'#10'dominant-baseline: central'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'dominant-baseline: ideographic'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'dominant-baseline: mathematical'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'empty-cells: hide'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'field-sizing: content'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'filter: drop-shadow(rgb(4, 5, 6) 1px 2px 0px)'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'filter: grayscale(1)'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'filter: sepia(0)'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'flex-basis: 0%'#10'flex-grow: 1'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'flex-basis: max-content'#10'flex-grow: 1'#10'fl' +
      'ex-shrink: 0'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'flex' +
      '-basis: 3px'#10'flex-grow: 1'#10'flex-shrink: 3'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'flex-basis: 400%'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'flex-basis: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'flex-basis: fit-content'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'flex-direction: column'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'display: block'#10'flex-direction: column-reverse'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'flex-direction: row-reverse'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'flex-direction: column'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'flex-direction: column'#10'f' +
      'lex-wrap: wrap-reverse'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bloc' +
      'k'#10'flex-direction: row-reverse'#10'flex-wrap: wrap'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'flex-grow: 6.78e+08'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'flex-grow: 1'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'flex-grow: 2.34e+06'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'flex-shrink: 0'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'flex-shrink: 2.34e+06'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'flex-shrink: 6.78e+08'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'flex-wrap: wrap'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'flex-wrap: wrap-reverse'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'float: inline-end'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'float: inline-start'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'float: right'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'flood-color: rgb(0, 255, 0)'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bl' +
      'ock'#10'flood-color: rgb(0, 0, 255)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'font-family: monospace'#10'font-size: 15.6px'#10'font-weight: 700'#10'line-height:' +
      ' 37.4219px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-f' +
      'amily: sans-serif'#10'font-size: 10px'#10'font-stretch: 50%'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'display: block'#10'font-family: serif'#10'font-size: 13.3333px'#10'font-stre' +
      'tch: 200%'#10'font-style: italic'#10'font-weight: 900'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'font-family: "inherit", "serif"'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'font-family: fantasy'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'font-family: monospace'#10'font-size: 13px'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-feature-settings:' +
      ' "dlig"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-feat' +
      'ure-settings: "dlig"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'font-feature-settings: "smcp"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-ker' +
      'ning: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-k' +
      'erning: normal'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'fo' +
      'nt-language-override: "APPH"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'font-language-override: "en"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'font-language-override: "ksw"'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'font-optical-sizing: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'font-palette: --pitchfork'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'font-palette: light'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'font-size: 0px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'font-size: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'font-size: 24px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'font-stretch: 150%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'font-stretch: 112.5%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'font-stretch: 200%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'di' +
      'splay: block'#10'font-style: oblique -14deg'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'font-style: oblique 35deg'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'font-style: oblique 35deg'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'display: block'#10'font-synthesis-weight: none'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'font-synthesis-weight: none'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'font-synthesis-small-caps: none'#10'f' +
      'ont-synthesis-style: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-synthes' +
      'is-small-caps: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-synthesis-style:' +
      ' none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bid' +
      'i: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-synthesis-weight: none'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-variant: full-wid' +
      'th'#10'font-variant-east-asian: full-width'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'font-variant: jis78'#10'font-variant-east-asian: jis78'#10'unicode-bidi: isola' +
      'te'#10'view-transition-name: none'#10#10'display: block'#10'font-variant: no-contextual'#10'font-var' +
      'iant-ligatures: no-contextual'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'font-variant: character-variant(more, than, one)'#10'font-variant-alternates: character' +
      '-variant(more, than, one)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'font-variant: styleset(more, than, one)'#10'font-variant-alternates: styleset(more, than, o' +
      'ne)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-variant:' +
      ' styleset(more, than, one) character-variant(more, than, one)'#10'font-variant-alternates: styleset(' +
      'more, than, one) character-variant(more, than, one)'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'font-variant: small-caps'#10'font-variant-caps: small-caps'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-variant: titling-c' +
      'aps'#10'font-variant-caps: titling-caps'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'font-variant: unicase'#10'font-variant-caps: unicase'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'font-variant: jis83'#10'font-variant-east-as' +
      'ian: jis83'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-v' +
      'ariant: simplified'#10'font-variant-east-asian: simplified'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'font-variant: traditional'#10'font-variant-east-asian: tra' +
      'ditional'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-variant: text'#10'font-v' +
      'ariant-emoji: text'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'font-variant: unicode'#10'font-variant-emoji: unicode'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'font-variant: common-ligatures'#10'font-variant-ligatures: comm' +
      'on-ligatures'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font' +
      '-variant: historical-ligatures'#10'font-variant-ligatures: historical-ligatures'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'display: block'#10'font-variant: no-common-ligatures'#10 +
      'font-variant-ligatures: no-common-ligatures'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'font-variant: oldstyle-nums tabular-nums diagonal-fractions'#10'font-varian' +
      't-numeric: oldstyle-nums tabular-nums diagonal-fractions'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'font-variant: proportional-nums'#10'font-variant-numeric: pr' +
      'oportional-nums'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'f' +
      'ont-variant: slashed-zero'#10'font-variant-numeric: slashed-zero'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'font-variant: sub'#10'font-variant-position: sub'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'font-variant: super'#10'font-variant-position: ' +
      'super'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-variat' +
      'ion-settings: "ab@d" 0.5'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bl' +
      'ock'#10'font-variation-settings: "wdth" 400, "wght" 300'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'font-variation-settings: "XHGT" 0.7, "wght" 700'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-weight: 150.25'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-weight: 700'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'font-weight: 1'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'forced-color-adjust: none'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'forced-color-adjust: preserve-parent-colo' +
      'r'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-gap: 0px'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-gap: calc(20% + 10px)'#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-template-areas: "a" "a" "' +
      'b"'#10'grid-template-rows: auto auto [a] auto [a]'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'grid-template-areas: "a"'#10'grid-template-rows: auto'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-flow: dense'#10'grid' +
      '-auto-rows: 1fr'#10'grid-template-columns: 100px'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'grid-row-start: span 2 i'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'grid-row-start: span 2 i'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'grid-auto-columns: 0px'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'grid-auto-columns: fit-content(0px)'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'grid-auto-columns: minmax(18px, max-content)'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-flow: column'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-flow: colum' +
      'n dense'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-rows: 2px'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-rows: fit-content' +
      '(1px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-auto-r' +
      'ows: fit-content(1px) minmax(2px, 3px) 4px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'grid-column-start: 10'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'grid-column-start: span 2'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'grid-column-start: span first'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'grid-column-end: span 2'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'grid-column-end: span 2'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'column-gap: 0px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'column-gap: 1px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'column-gap: 30px'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'grid-column-start: 90'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'grid-column-start: span 2 i'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'grid-column-start: span 1'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'column-gap: 10px'#10'display: block'#10'row-gap: 10px'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-gap: 20%'#10'display: block'#10'ro' +
      'w-gap: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-ga' +
      'p: calc(20% + 10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'grid-row-start: 1'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'grid-row-start: span 2 first'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'grid-row-start: span first'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'grid-row-end: span 2 i'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'grid-row-end: _9'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'grid-row-end: span 2 i'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'row-gap: 0px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'row-gap: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-ro' +
      'w-start: 15 -a-'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'g' +
      'rid-row-start: 10 -a-'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'grid-row-start: span 1'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'grid-template-areas: "a a a" "b b b"'#10'grid-template-columns: auto 1fr auto'#10'grid-temp' +
      'late-rows: auto 1fr'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'grid-template-areas: "a" "b"'#10'grid-template-rows: auto [a] 10px'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'grid-template-columns: [a] 0px'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'grid-template-areas: "1st 2nd 3rd"'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-template-areas: ' +
      '"first second"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'gr' +
      'id-template-areas: "first"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'grid-template-columns: minmax(auto, 18px)'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'grid-template-columns: repeat(auto-fill, 200px)'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'grid-template-rows: 1px [a] repeat(auto-fill, 2px 3px) ' +
      '[b] 4px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'grid-temp' +
      'late-rows: [a] 1px repeat(auto-fit, 2px [b] 3px) 4px [d]'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'grid-template-rows: repeat(auto-fit, [three] minmax(max-cont' +
      'ent, 96px) [four])'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'block-size: 10%'#10 +
      'display: block'#10'height: 10%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'block-size: calc(10% - 8px' +
      ')'#10'display: block'#10'height: calc(10% - 8px)'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'hyphenate-character: ""'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'hyphenate-character: "/-/"'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'hyphenate-limit-chars: 5 2'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'hyphenate-limit-chars: auto 2'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'hyphenate-limit-chars: auto auto 2'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'hyphens: auto'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'hyphens: none'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'image-orientation: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'image-rendering: crisp-edges'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'image-rendering: pixelated'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'inline-size: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'wi' +
      'dth: 10px'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'inline-size: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'width:' +
      ' 18px'#10#10'display: block'#10'inset-block-start: 10px'#10'inset-inline-end: 20px'#10'inset-inline-' +
      'start: -30px'#10'left: -30px'#10'right: 20px'#10'top: 10px'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'bottom: 3px'#10'display: block'#10'inset-block-end: 3px'#10'inset-block-start' +
      ': 1px'#10'inset-inline-end: 2px'#10'inset-inline-start: 4px'#10'left: 4px'#10'right: 2px'#10'top: 1p' +
      'x'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bottom: 2px'#10'display: block'#10 +
      'inset-block-end: 2px'#10'inset-block-start: 2px'#10'inset-inline-end: -20%'#10'inset-inline-start: -' +
      '20%'#10'left: -20%'#10'right: -20%'#10'top: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'bottom: 16px'#10'display: block'#10'inset-block-end: 16px'#10'inset-block-start: 16px'#10 +
      'top: 16px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'bottom: 0px'#10'display: b' +
      'lock'#10'inset-block-end: 0px'#10'inset-block-start: 16px'#10'top: 16px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'bottom: -10px'#10'display: block'#10'inset-block-end: -10px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'bottom: 10%'#10'display: block'#10'inset-block-end: 10%'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'bottom: 16px'#10'display: block'#10'inset-bloc' +
      'k-end: 16px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset' +
      '-block-start: -40%'#10'top: -40%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'inset-block-start: 2px'#10'top: 2px'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'inset-block-start: calc(50% + 60px)'#10'top: calc(50% + 60px)'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-inline-end: -20' +
      '%'#10'inset-inline-start: -20%'#10'left: -20%'#10'right: -20%'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'inset-inline-end: -5px'#10'inset-inline-start: 10%'#10'l' +
      'eft: 10%'#10'right: -5px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-inline-' +
      'end: -20%'#10'right: -20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'inset-inline-end: 18px'#10'right: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'inset-inline-end: 2px'#10'right: 2px'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'inset-inline-start: -40%'#10'left: -40%'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-inline-start: 16px'#10 +
      'left: 16px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-' +
      'inline-start: 2px'#10'left: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'isolation: isolate'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'justify-content: left'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'justify-content: space-around'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'justify-content: unsafe right'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'justify-items: legacy center'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'justify-items: flex-end'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'justify-items: unsafe' +
      ' center'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'justify-s' +
      'elf: end'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'justify-' +
      'self: flex-end'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ju' +
      'stify-self: self-start'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bloc' +
      'k'#10'inset-inline-start: 18px'#10'left: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'inset-inline-start: 2px'#10'left: 2px'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'inset-inline-start: calc(50% + 60px)'#10'left: cal' +
      'c(50% + 60px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'letter-spacing: 10px'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'letter-spacing: calc(' +
      '-15% + 10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ligh' +
      'ting-color: rgb(16, 32, 48)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'lighting-color: rgb(0, 0, 0)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'lighting-color: rgb(1, 2, 3)'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'line-break: anywhere'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10'-webkit-line-break: anywhere'#10#10'display: block'#10'line-break: normal'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10'-webkit-line-break: normal'#10#10'display: block'#10 +
      'line-break: strict'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-line-break: ' +
      'strict'#10#10'display: block'#10'line-height: 0px'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'line-height: 2.4px'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'line-height: 15px'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'list-style-position: inside'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'list-style-position: inside'#10'list-style-type: none' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'list-style-type: n' +
      'one'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'list-style-im' +
      'age: image(rgb(255, 0, 0))'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'list-style-image: linear-gradient(45deg, rgb(0, 128, 0), rgb(0, 0, 255))'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'display: block'#10'list-style-image: linear-gradient(' +
      'to left bottom, rgb(255, 0, 0), rgb(0, 0, 255))'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'list-style-position: inside'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'list-style-type: armenian'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'list-style-type: georgian'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'list-style-type: lower-roman'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'margin-block-end: 10px'#10'margin-block-start: 10px' +
      #10'margin-bottom: 10px'#10'margin-inline-end: 10px'#10'margin-inline-start: 10px'#10'margin-left: 10' +
      'px'#10'margin-right: 10px'#10'margin-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'margin-block-end: 1px'#10'margin-block-start: 1px'#10'margin-bottom: 1' +
      'px'#10'margin-inline-end: 1px'#10'margin-inline-start: 1px'#10'margin-left: 1px'#10'margin-right: 1p' +
      'x'#10'margin-top: 1px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'margin-block-end: 30%'#10'margin-block-start: 30%'#10'margin-bottom: 30%'#10'margin-inline-end: 3' +
      '0%'#10'margin-inline-start: 30%'#10'margin-left: 30%'#10'margin-right: 30%'#10'margin-top: 30%'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-block-end: -10p' +
      'x'#10'margin-block-start: -10px'#10'margin-bottom: -10px'#10'margin-top: -10px'#10'unicode-bidi: iso' +
      'late'#10'view-transition-name: none'#10#10'display: block'#10'margin-block-end: auto'#10'margin-bloc' +
      'k-start: auto'#10'margin-bottom: auto'#10'margin-top: auto'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'margin-block-end: auto'#10'margin-block-start: auto'#10'ma' +
      'rgin-bottom: auto'#10'margin-top: auto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'margin-block-end: -10px'#10'margin-bottom: -10px'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'margin-block-end: 10%'#10'margin-bottom: 10%'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-block-end: 18px' +
      #10'margin-bottom: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bloc' +
      'k'#10'margin-block-start: auto'#10'margin-top: auto'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'margin-block-start: calc(10% + 40px)'#10'margin-top: calc(10% + 4' +
      '0px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-block' +
      '-start: calc(20% + 10px)'#10'margin-top: calc(20% + 10px)'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'margin-block-end: 30px'#10'margin-bottom: 30px'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-inline-end: 20%'#10'ma' +
      'rgin-inline-start: 20%'#10'margin-left: 20%'#10'margin-right: 20%'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'margin-inline-end: 40px'#10'margin-inline-start: 30' +
      'px'#10'margin-left: 30px'#10'margin-right: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'margin-inline-end: 40px'#10'margin-inline-start: auto'#10'margin-left' +
      ': auto'#10'margin-right: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'margin-inline-end: 16px'#10'margin-right: 16px'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'display: block'#10'margin-inline-end: calc(10% + 40px)'#10'margin-right: cal' +
      'c(10% + 40px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mar' +
      'gin-inline-start: -20%'#10'margin-left: -20%'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'margin-inline-start: 30px'#10'margin-left: 30px'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'margin-inline-start: 18px'#10'margin-left' +
      ': 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-inl' +
      'ine-start: 40px'#10'margin-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'margin-inline-start: auto'#10'margin-left: auto'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'margin-inline-end: -20%'#10'margin-right: -20%'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-inline-end: 20' +
      '%'#10'margin-right: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: blo' +
      'ck'#10'margin-inline-end: 20px'#10'margin-right: 20px'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'margin-block-start: -10px'#10'margin-top: -10px'#10'unicode-bid' +
      'i: isolate'#10'view-transition-name: none'#10#10'display: block'#10'margin-block-start: 10px'#10'mar' +
      'gin-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mas' +
      'k-image: linear-gradient(to left bottom, rgb(255, 0, 0), rgb(0, 0, 255))'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'mask-composite: exclude'#10'mask-image: linear-' +
      'gradient(to left bottom, rgb(255, 0, 0), rgb(0, 0, 255))'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'mask-composite: exclude'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'mask-composite: intersect'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'mask-composite: subtract'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'mask-image: conic-gradient(rgb(255, 0, 0) 0%, rgb(255, 215, 0' +
      ') 100%)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mask-imag' +
      'e: radial-gradient(rgb(255, 0, 0), rgb(0, 0, 255))'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'mask-image: radial-gradient(rgb(255, 0, 0), rgb(0, 0, 255))'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mask-position: -20% -30' +
      'px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-mask-position-x: -20%'#10'-w' +
      'ebkit-mask-position-y: -30px'#10#10'display: block'#10'mask-position: 0% 50%'#10'unicode-bidi: isola' +
      'te'#10'view-transition-name: none'#10'-webkit-mask-position-y: 50%'#10#10'display: block'#10'mask-po' +
      'sition: 50% 0%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-mask-position-x:' +
      ' 50%'#10#10'display: block'#10'mask-repeat: repeat-x'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'mask-repeat: space repeat'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'mask-repeat: space round'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'mask-size: 1px'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'mask-size: 1px'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'mask-type: alpha'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'max-block-size: 20%'#10'max-height: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'max-block-size: min-content'#10'max-height: min-content'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'max-block-size: 10px'#10'max-height: 10px'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'display: block'#10'max-block-size: 2px'#10'max-height:' +
      ' 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'max-inline-size: 10px'#10'max-wid' +
      'th: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'max-inli' +
      'ne-size: calc(20% + 10px)'#10'max-width: calc(20% + 10px)'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'max-inline-size: min-content'#10'max-width: min-content'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'max-inline-size: 8px'#10 +
      'max-width: 8px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ma' +
      'x-inline-size: 18px'#10'max-width: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'max-inline-size: max-content'#10'max-width: max-content'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'min-block-size: 20%'#10'min-height: 20%' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'min-block-size: 2p' +
      'x'#10'min-height: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'min-block-size: calc(20% + 10px)'#10'min-height: calc(20% + 10px)'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'min-block-size: 8px'#10'min-height: 8px'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'min-block-size: 10%'#10'm' +
      'in-height: 10%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mi' +
      'n-block-size: calc(10% - 8px)'#10'min-height: calc(10% - 8px)'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'min-inline-size: 10px'#10'min-width: 10px'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'min-inline-size: min-content'#10'min-width: min-con' +
      'tent'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'min-inline-s' +
      'ize: 10px'#10'min-width: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'min-inline-size: 18px'#10'min-width: 18px'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'min-inline-size: 2px'#10'min-width: 2px'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'mix-blend-mode: color-dodge'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mix-blend-mode: hue'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'mix-blend-mode: lighten'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'object-fit: contain'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'object-fit: cover'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'object-position: 0% 50%'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'object-position: 50% 0%'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'opacity: 0'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'opacity: 0.5'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'disp' +
      'lay: block'#10'order: -45'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'order: 123'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'orphans: 1'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'orphans: 234'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'orphans: 235'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'display: block'#10'outline-color: rgb(0, 0, 255)'#10'o' +
      'utline-style: ridge'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'outline-style: dashed'#10'outline-width: 1px'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'outline-color:' +
      ' rgb(255, 0, 0)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'o' +
      'utline-color: rgba(10, 20, 30, 0.4)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'outline-style: auto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'outline-style: dashed'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'outline-style: inset'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'outline-width: 8px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'outline-width: 1px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'outline-width: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'overflow-block: auto'#10'overflow-inline: hidden'#10'overflow-x: hidden'#10'ov' +
      'erflow-y: auto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ov' +
      'erflow-block: auto'#10'overflow-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: auto'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'overflow-anchor: none'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'overflow-block: clip'#10'overflow-y: clip'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'overflow-block: hidden'#10'overflow-inl' +
      'ine: auto'#10'overflow-x: auto'#10'overflow-y: hidden'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'overflow-clip-margin: border-box'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'overflow-clip-margin: border-box 108px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'overflow-block: auto'#10'overflow-inline: scroll'#10'overflow-x: scr' +
      'oll'#10'overflow-y: auto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bl' +
      'ock'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overflow-wrap' +
      ': anywhere'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overfl' +
      'ow-wrap: break-word'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overflow-block: auto'#10 +
      'overflow-inline: hidden'#10'overflow-x: hidden'#10'overflow-y: auto'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'overflow-block: auto'#10'overflow-inline: scroll'#10 +
      'overflow-x: scroll'#10'overflow-y: auto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'overflow-block: auto'#10'overflow-inline: auto'#10'overflow-x: auto'#10'overflow-y: auto'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overflow-block: clip'#10'ove' +
      'rflow-y: clip'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overscroll-behavior-bloc' +
      'k: chain'#10'overscroll-behavior-inline: chain'#10'overscroll-behavior-x: chain'#10'overscroll-behav' +
      'ior-y: chain'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'over' +
      'scroll-behavior-block: contain'#10'overscroll-behavior-inline: contain'#10'overscroll-behavior-x: co' +
      'ntain'#10'overscroll-behavior-y: contain'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'overscroll-behavior-block: none'#10'overscroll-behavior-inline: contain'#10'ov' +
      'erscroll-behavior-x: contain'#10'overscroll-behavior-y: none'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'display: block'#10'overscroll-behavior-block: chain'#10'overscroll-behavior' +
      '-y: chain'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overscr' +
      'oll-behavior-block: contain'#10'overscroll-behavior-y: contain'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'display: block'#10'overscroll-behavior-block: none'#10'overscroll-behavio' +
      'r-y: none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overscroll-behavior-inline: ' +
      'chain'#10'overscroll-behavior-x: chain'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'overscroll-behavior-inline: contain'#10'overscroll-behavior-x: contain'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'overscroll-behavior-inline: chain'#10'overscroll' +
      '-behavior-x: chain'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'overscroll-behavior-inline: contain'#10'overscroll-behavior-x: contain'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'overscroll-behavior-block: contain'#10'overscroll-behavior-y: contai' +
      'n'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'overscroll-beha' +
      'vior-block: none'#10'overscroll-behavior-y: none'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'padding-block-end: 10px'#10'padding-block-start: 10px'#10'padding-bo' +
      'ttom: 10px'#10'padding-inline-end: 10px'#10'padding-inline-start: 10px'#10'padding-left: 10px'#10'pa' +
      'dding-right: 10px'#10'padding-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'padding-block-end: 30%'#10'padding-block-start: 10px'#10'padding-bottom: 30%'#10 +
      'padding-inline-end: 20%'#10'padding-inline-start: 40px'#10'padding-left: 40px'#10'padding-right: 20%' +
      #10'padding-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'padding-block-end: 30px'#10'padding-block-start: 10px'#10'padding-bottom: 30px'#10'padding-inline-en' +
      'd: 20px'#10'padding-inline-start: 40px'#10'padding-left: 40px'#10'padding-right: 20px'#10'padding-to' +
      'p: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-b' +
      'lock-end: 10px'#10'padding-block-start: 10px'#10'padding-bottom: 10px'#10'padding-top: 10px'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-block-end: 20%'#10 +
      'padding-block-start: 10px'#10'padding-bottom: 20%'#10'padding-top: 10px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'padding-block-end: 20px'#10'padding-block-start' +
      ': 10px'#10'padding-bottom: 20px'#10'padding-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'padding-block-end: 10%'#10'padding-bottom: 10%'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-block-end: 10px'#10'paddi' +
      'ng-bottom: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'p' +
      'adding-block-end: calc(10% - 40px)'#10'padding-bottom: calc(10% - 40px)'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'padding-block-start: 10px'#10'padding-top: 10px'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'display: block'#10'padding-block-start: calc(10% + 40px)' +
      #10'padding-top: calc(10% + 40px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'padding-block-end: 30px'#10'padding-bottom: 30px'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'padding-block-end: 2px'#10'padding-bottom: 2px'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-end: 0%' +
      #10'padding-inline-start: 0%'#10'padding-left: 0%'#10'padding-right: 0%'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'padding-inline-end: 30%'#10'padding-inline-star' +
      't: 10px'#10'padding-left: 10px'#10'padding-right: 30%'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'padding-inline-end: calc(20% + 10px)'#10'padding-inline-start: ' +
      '20%'#10'padding-left: 20%'#10'padding-right: calc(20% + 10px)'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'padding-inline-end: 16px'#10'padding-right: 16px'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-end: cal' +
      'c(10% + 40px)'#10'padding-right: calc(10% + 40px)'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'padding-inline-end: 2px'#10'padding-right: 2px'#10'unicode-bidi: is' +
      'olate'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-start: 20%'#10'padding' +
      '-left: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'paddin' +
      'g-inline-start: 30px'#10'padding-left: 30px'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'padding-inline-start: calc(10% - 40px)'#10'padding-left: calc(10% - 40px)'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-start:' +
      ' 40px'#10'padding-left: 40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'padding-inline-start: 18px'#10'padding-left: 18px'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'padding-inline-end: 20%'#10'padding-right: 20%'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-inline-end: 20px'#10 +
      'padding-right: 20px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'padding-inline-end: calc(3% + 32px)'#10'padding-right: calc(3% + 32px)'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'padding-block-start: 10px'#10'padding-top: 10px' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'padding-block-star' +
      't: calc(10% - 40px)'#10'padding-top: calc(10% - 40px)'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'perspective-origin: 80% 90%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'pe' +
      'rspective-origin: 100% 40%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'align-con' +
      'tent: baseline'#10'display: block'#10'justify-content: unsafe left'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'align-content: space-evenly'#10'display: block'#10'justify-content: unsafe end'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'align-items: center'#10'display: block'#10'just' +
      'ify-items: center'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'align-items: last ' +
      'baseline'#10'display: block'#10'justify-items: flex-start'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'align-items: last baseline'#10'display: block'#10'justify-items: last baseline' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'align-self: normal'#10'display: block' +
      #10'justify-self: normal'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'align-self: ' +
      'stretch'#10'display: block'#10'justify-self: stretch'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'align-self: unsafe center'#10'display: block'#10'justify-self: unsafe center'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'position: absolute'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'position: fixed'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'position: relative'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'print-colo' +
      'r-adjust: exact'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'r' +
      'esize: both'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'resiz' +
      'e: horizontal'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-inline-end: -10px'#10 +
      'right: -10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inse' +
      't-inline-end: 18px'#10'right: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'inset-inline-end: 2px'#10'right: 2px'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'rotate: x -360deg'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'rotate: y -360deg'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'rotate: x 360deg'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'row-gap: 0px'#10'unicode-bidi: isolate'#10'view-transition-n' +
      'ame: none'#10#10'display: block'#10'row-gap: 10px'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'row-gap: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'row-rule-color: rgb(135, 206, 235), repeat(3, rgb(255, 0, 0), rgb(0, 0' +
      ', 255))'#10'row-rule-style: dashed, repeat(3, solid, dotted)'#10'row-rule-width: 15px, repeat(3, 3px' +
      ', 10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-' +
      'color: rgb(0, 0, 255)'#10'row-rule-width: 6px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'row-rule-color: repeat(4, rgb(255, 0, 0))'#10'row-rule-style: repeat(4,' +
      ' solid)'#10'row-rule-width: repeat(4, 10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'row-rule-break: intersection'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'row-rule-break: none'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'row-rule-color: repeat(3, rgb(0, 0, 255)), repeat(4, rgb(255, 0, 0))'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-color: repeat(3, rgb' +
      '(255, 0, 0), rgb(0, 128, 0), rgb(0, 0, 255))'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'row-rule-color: repeat(4, rgb(255, 0, 0), rgb(0, 128, 0), rgb(0, 255, 25' +
      '5)), repeat(5, rgb(255, 255, 0)), rgb(0, 0, 255)'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'row-rule-inset-cap-end: -20px'#10'row-rule-inset-cap-start: -20px'#10 +
      'row-rule-inset-junction-end: -20px'#10'row-rule-inset-junction-start: -20px'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: 20px'#10'row-rule' +
      '-inset-cap-start: 10px'#10'row-rule-inset-junction-end: 40px'#10'row-rule-inset-junction-start: 30px' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap' +
      '-end: 18px'#10'row-rule-inset-cap-start: 18px'#10'row-rule-inset-junction-end: 18px'#10'row-rule-ins' +
      'et-junction-start: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: blo' +
      'ck'#10'row-rule-inset-cap-end: 10px'#10'row-rule-inset-cap-start: 10px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: 10%'#10'row-rule-inset-' +
      'cap-start: 5%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row' +
      '-rule-inset-cap-end: 2px'#10'row-rule-inset-cap-start: 2px'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: -20px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: 10px'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: calc(25% + ' +
      '10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-in' +
      'set-cap-start: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'row-rule-inset-cap-start: 30%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displa' +
      'y: block'#10'row-rule-inset-cap-start: calc(25% + 10px)'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'row-rule-inset-cap-end: 5%'#10'row-rule-inset-junction-end: 5%'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-end: 18px'#10'row' +
      '-rule-inset-junction-end: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'row-rule-inset-junction-end: 20px'#10'row-rule-inset-junction-start: 10px'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-junction-end: ' +
      '5%'#10'row-rule-inset-junction-start: 5%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'row-rule-inset-junction-end: overlap-join'#10'row-rule-inset-junction-start: o' +
      'verlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-r' +
      'ule-inset-junction-end: 8px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'row-rule-inset-junction-end: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'row-rule-inset-junction-end: calc(25% + 10px)'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-junction-start: 18px'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-inset-junction-star' +
      't: calc(25% + 10px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'row-rule-inset-junction-start: overlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'row-rule-inset-cap-start: 30%'#10'row-rule-inset-junction-start: 30%'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'row-rule-inset-cap-start: overlap-join'#10'row-r' +
      'ule-inset-junction-start: overlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'row-rule-style: repeat(10, double)'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'row-rule-style: repeat(3, dashed, double, dotted)'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-style: repeat(8, ridg' +
      'e)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row-rule-visib' +
      'ility-items: around'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'row-rule-visibility-items: between'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'row' +
      '-rule-width: 2px, 4px, 6px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'row-rule-width: repeat(1, 10px, 1px, 3px, 5px)'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'row-rule-width: repeat(4, 10px, 20px, 30px), repeat(5, 40px)' +
      ', 50px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ruby-align' +
      ': center'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'ruby-align: start'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'ruby-position: under'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10'-webkit-ruby-position: after'#10#10'column-rule-color: rgb(0, 0, 255)' +
      ', repeat(4, rgb(0, 0, 255), rgb(255, 255, 0)), repeat(auto, rgb(255, 0, 0))'#10'column-rule-style: d' +
      'otted, repeat(4, none, none), repeat(auto, solid)'#10'column-rule-width: 10px, repeat(4, 3px, 5px), ' +
      'repeat(auto, 5px)'#10'display: block'#10'row-rule-color: rgb(0, 0, 255), repeat(4, rgb(0, 0, 255), r' +
      'gb(255, 255, 0)), repeat(auto, rgb(255, 0, 0))'#10'row-rule-style: dotted, repeat(4, none, none), re' +
      'peat(auto, solid)'#10'row-rule-width: 10px, repeat(4, 3px, 5px), repeat(auto, 5px)'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'column-rule-color: repeat(auto, rgb(255, 0, 0)), rgb(' +
      '0, 128, 0), rgb(0, 0, 255), rgb(0, 128, 0)'#10'column-rule-style: repeat(auto, solid), dotted, dotte' +
      'd, double'#10'column-rule-width: repeat(auto, 5px), 1px, 10px, 15px'#10'display: block'#10'row-rule-' +
      'color: repeat(auto, rgb(255, 0, 0)), rgb(0, 128, 0), rgb(0, 0, 255), rgb(0, 128, 0)'#10'row-rule-sty' +
      'le: repeat(auto, solid), dotted, dotted, double'#10'row-rule-width: repeat(auto, 5px), 1px, 10px, 15' +
      'px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-color: repeat(auto, r' +
      'gb(0, 0, 255), rgb(255, 0, 0))'#10'column-rule-style: repeat(auto, none, solid)'#10'column-rule-widt' +
      'h: repeat(auto, 6px, 5px)'#10'display: block'#10'row-rule-color: repeat(auto, rgb(0, 0, 255), rgb(25' +
      '5, 0, 0))'#10'row-rule-style: repeat(auto, none, solid)'#10'row-rule-width: repeat(auto, 6px, 5px)'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-break: intersection'#10'disp' +
      'lay: block'#10'row-rule-break: intersection'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'column-rule-break: none'#10'display: block'#10'row-rule-break: none'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'column-rule-color: rgb(255, 0, 0), rgb(0, 128, 0), rgb(0, 0, 255)'#10'display: block'#10 +
      'row-rule-color: rgb(255, 0, 0), rgb(0, 128, 0), rgb(0, 0, 255)'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'column-rule-color: repeat(3, rgb(0, 0, 255)), repeat(4, rgb(255, 0, 0))'#10 +
      'display: block'#10'row-rule-color: repeat(3, rgb(0, 0, 255)), repeat(4, rgb(255, 0, 0))'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-color: repeat(auto, rgb(255, 0, 0), ' +
      'rgb(0, 128, 0)), rgb(255, 0, 0)'#10'display: block'#10'row-rule-color: repeat(auto, rgb(255, 0, 0), ' +
      'rgb(0, 128, 0)), rgb(255, 0, 0)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'colu' +
      'mn-rule-inset-cap-end: 50%'#10'column-rule-inset-cap-start: 50%'#10'column-rule-inset-junction-end: ' +
      '50%'#10'column-rule-inset-junction-start: 50%'#10'display: block'#10'row-rule-inset-cap-end: 50%'#10 +
      'row-rule-inset-cap-start: 50%'#10'row-rule-inset-junction-end: 50%'#10'row-rule-inset-junction-start' +
      ': 50%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-end: ove' +
      'rlap-join'#10'column-rule-inset-cap-start: overlap-join'#10'column-rule-inset-junction-end: 10px'#10 +
      'column-rule-inset-junction-start: 10px'#10'display: block'#10'row-rule-inset-cap-end: overlap-join'#10 +
      'row-rule-inset-cap-start: overlap-join'#10'row-rule-inset-junction-end: 10px'#10'row-rule-inset-junc' +
      'tion-start: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-c' +
      'ap-end: 10px'#10'column-rule-inset-cap-start: overlap-join'#10'column-rule-inset-junction-end: 10px'#10 +
      'column-rule-inset-junction-start: overlap-join'#10'display: block'#10'row-rule-inset-cap-end: 10px'#10 +
      'row-rule-inset-cap-start: overlap-join'#10'row-rule-inset-junction-end: 10px'#10'row-rule-inset-junc' +
      'tion-start: overlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule' +
      '-inset-cap-end: -20px'#10'column-rule-inset-cap-start: -20px'#10'display: block'#10'row-rule-inset-c' +
      'ap-end: -20px'#10'row-rule-inset-cap-start: -20px'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'column-rule-inset-cap-end: 10%'#10'column-rule-inset-cap-start: 5%'#10'display: block'#10 +
      'row-rule-inset-cap-end: 10%'#10'row-rule-inset-cap-start: 5%'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'column-rule-inset-cap-end: overlap-join'#10'column-rule-inset-cap-start: ov' +
      'erlap-join'#10'display: block'#10'row-rule-inset-cap-end: overlap-join'#10'row-rule-inset-cap-start:' +
      ' overlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-cap-' +
      'end: 30%'#10'column-rule-inset-junction-end: 30%'#10'display: block'#10'row-rule-inset-cap-end: 30%'#10 +
      'row-rule-inset-junction-end: 30%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'col' +
      'umn-rule-inset-cap-end: 50%'#10'column-rule-inset-junction-end: 50%'#10'display: block'#10'row-rule-' +
      'inset-cap-end: 50%'#10'row-rule-inset-junction-end: 50%'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'column-rule-inset-cap-end: overlap-join'#10'column-rule-inset-junction-end: over' +
      'lap-join'#10'display: block'#10'row-rule-inset-cap-end: overlap-join'#10'row-rule-inset-junction-end' +
      ': overlap-join'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-jun' +
      'ction-end: -20px'#10'column-rule-inset-junction-start: -20px'#10'display: block'#10'row-rule-inset-j' +
      'unction-end: -20px'#10'row-rule-inset-junction-start: -20px'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'column-rule-inset-junction-end: 10px'#10'column-rule-inset-junction-start: -' +
      '20px'#10'display: block'#10'row-rule-inset-junction-end: 10px'#10'row-rule-inset-junction-start: -20' +
      'px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-inset-junction-end: 2' +
      '0px'#10'column-rule-inset-junction-start: 10px'#10'display: block'#10'row-rule-inset-junction-end: 2' +
      '0px'#10'row-rule-inset-junction-start: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-ins' +
      'et-cap-start: 10px'#10'column-rule-inset-junction-start: 10px'#10'display: block'#10'row-rule-inset-' +
      'cap-start: 10px'#10'row-rule-inset-junction-start: 10px'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'column-rule-inset-cap-start: 5%'#10'column-rule-inset-junction-start: 5%'#10'dis' +
      'play: block'#10'row-rule-inset-cap-start: 5%'#10'row-rule-inset-junction-start: 5%'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'display: block'#10'rule-overlap: column-over-row'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'column-rule-style: dotted, dashed, solid'#10'display: block'#10'ro' +
      'w-rule-style: dotted, dashed, solid'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'c' +
      'olumn-rule-style: dotted, dashed, solid, groove, ridge'#10'display: block'#10'row-rule-style: dotted' +
      ', dashed, solid, groove, ridge'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'colum' +
      'n-rule-style: repeat(3, dashed, double, dotted)'#10'display: block'#10'row-rule-style: repeat(3, das' +
      'hed, double, dotted)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-vis' +
      'ibility-items: all'#10'display: block'#10'row-rule-visibility-items: all'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'column-rule-visibility-items: around'#10'display: block'#10'row-ru' +
      'le-visibility-items: around'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-r' +
      'ule-visibility-items: between'#10'display: block'#10'row-rule-visibility-items: between'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-width: 10px, repeat(auto, 20px, 30px' +
      '), repeat(4, 1px, 50px, 60px)'#10'display: block'#10'row-rule-width: 10px, repeat(auto, 20px, 30px),' +
      ' repeat(4, 1px, 50px, 60px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-r' +
      'ule-width: repeat(auto, 10px, 20px), 30px'#10'display: block'#10'row-rule-width: repeat(auto, 10px, ' +
      '20px), 30px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'column-rule-width: repea' +
      't(auto, 5px), repeat(5, 10px), 18px'#10'display: block'#10'row-rule-width: repeat(auto, 5px), repeat' +
      '(5, 10px), 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10's' +
      'cale: -100'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scale:' +
      ' 0.01'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scale: 100 ' +
      '200 300'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-behavior: smooth'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-initial-target: ' +
      'nearest'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'scroll-margin-block-end: 1px'#10'scroll-margin-bloc' +
      'k-start: 1px'#10'scroll-margin-bottom: 1px'#10'scroll-margin-inline-end: 2px'#10'scroll-margin-inlin' +
      'e-start: 2px'#10'scroll-margin-left: 2px'#10'scroll-margin-right: 2px'#10'scroll-margin-top: 1px'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-block-e' +
      'nd: 30px'#10'scroll-margin-block-start: 30px'#10'scroll-margin-bottom: 30px'#10'scroll-margin-inline' +
      '-end: 20px'#10'scroll-margin-inline-start: 20px'#10'scroll-margin-left: 20px'#10'scroll-margin-right' +
      ': 20px'#10'scroll-margin-top: 30px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'scroll-margin-block-end: -10px'#10'scroll-margin-block-start: -10px'#10'scroll-mar' +
      'gin-bottom: -10px'#10'scroll-margin-top: -10px'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'scroll-margin-block-end: 10px'#10'scroll-margin-block-start: 10px'#10's' +
      'croll-margin-bottom: 10px'#10'scroll-margin-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'scroll-margin-block-end: 2px'#10'scroll-margin-block-start: 1px' +
      #10'scroll-margin-bottom: 2px'#10'scroll-margin-top: 1px'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'scroll-margin-block-end: -10px'#10'scroll-margin-bottom: -10p' +
      'x'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-b' +
      'lock-end: 10px'#10'scroll-margin-bottom: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'scroll-margin-block-end: 2px'#10'scroll-margin-bottom: 2px'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-block-start: -1' +
      '0px'#10'scroll-margin-top: -10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'scroll-margin-block-start: 10px'#10'scroll-margin-top: 10px'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-block-start: 2px'#10'scroll' +
      '-margin-top: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10's' +
      'croll-margin-block-end: -10px'#10'scroll-margin-bottom: -10px'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'scroll-margin-block-end: 2px'#10'scroll-margin-bottom: 2px'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-inline-end: -10px'#10's' +
      'croll-margin-inline-start: -10px'#10'scroll-margin-left: -10px'#10'scroll-margin-right: -10px'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-inline-en' +
      'd: -40px'#10'scroll-margin-inline-start: -40px'#10'scroll-margin-left: -40px'#10'scroll-margin-right' +
      ': -40px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-ma' +
      'rgin-inline-end: 2px'#10'scroll-margin-inline-start: 1px'#10'scroll-margin-left: 1px'#10'scroll-marg' +
      'in-right: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scr' +
      'oll-margin-inline-end: -10px'#10'scroll-margin-right: -10px'#10'unicode-bidi: isolate'#10'view-trans' +
      'ition-name: none'#10#10'display: block'#10'scroll-margin-inline-end: 10px'#10'scroll-margin-right: 1' +
      '0px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin' +
      '-inline-end: 2px'#10'scroll-margin-right: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'scroll-margin-inline-start: -10px'#10'scroll-margin-left: -10px'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-inline-sta' +
      'rt: 10px'#10'scroll-margin-left: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'scroll-margin-inline-start: 2px'#10'scroll-margin-left: 2px'#10'unicode-bidi: iso' +
      'late'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transit' +
      'ion-name: none'#10#10'display: block'#10'scroll-margin-inline-start: 10px'#10'scroll-margin-left: 10' +
      'px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-' +
      'inline-start: 2px'#10'scroll-margin-left: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10#10'display: block'#10'scroll-margin-inline-end: -10px'#10'scroll-margin-right: -10px'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-inline-end:' +
      ' 10px'#10'scroll-margin-right: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'scroll-margin-inline-end: 2px'#10'scroll-margin-right: 2px'#10'unicode-bidi: isola' +
      'te'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-block-start: -10px'#10'scr' +
      'oll-margin-top: -10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-margin-bloc' +
      'k-start: 10px'#10'scroll-margin-top: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'scroll-marker-group: after links'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'scroll-marker-group: before tabs'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'scroll-padding-block-end: 10px'#10'scroll-padding-block-start: 10px'#10 +
      'scroll-padding-bottom: 10px'#10'scroll-padding-inline-end: 10px'#10'scroll-padding-inline-start: 10p' +
      'x'#10'scroll-padding-left: 10px'#10'scroll-padding-right: 10px'#10'scroll-padding-top: 10px'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-padding-block-end:' +
      ' 3%'#10'scroll-padding-block-start: 1px'#10'scroll-padding-bottom: 3%'#10'scroll-padding-inline-end:' +
      ' 2px'#10'scroll-padding-inline-start: 2px'#10'scroll-padding-left: 2px'#10'scroll-padding-right: 2px' +
      #10'scroll-padding-top: 1px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'scroll-padding-block-end: 3px'#10'scroll-padding-block-start: 1px'#10'scroll-padding-botto' +
      'm: 3px'#10'scroll-padding-inline-end: 2px'#10'scroll-padding-inline-start: 2px'#10'scroll-padding-le' +
      'ft: 2px'#10'scroll-padding-right: 2px'#10'scroll-padding-top: 1px'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'scroll-padding-block-end: 2px'#10'scroll-padding-bl' +
      'ock-start: 1px'#10'scroll-padding-bottom: 2px'#10'scroll-padding-top: 1px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'scroll-padding-block-end: 10px'#10'scroll-paddi' +
      'ng-bottom: 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10's' +
      'croll-padding-block-end: 2px'#10'scroll-padding-block-start: 2px'#10'scroll-padding-bottom: 2px'#10's' +
      'croll-padding-top: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bloc' +
      'k'#10'scroll-padding-block-end: 10px'#10'scroll-padding-bottom: 10px'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'scroll-padding-block-end: 20%'#10'scroll-padding' +
      '-bottom: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scro' +
      'll-padding-block-end: 18px'#10'scroll-padding-bottom: 18px'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'scroll-padding-block-start: 10px'#10'scroll-padding-top: 1' +
      '0px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-paddin' +
      'g-block-start: 20%'#10'scroll-padding-top: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'scroll-padding-block-end: 10px'#10'scroll-padding-bottom: 10px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'scroll-padding-block-end: 20%'#10'scroll-paddin' +
      'g-bottom: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-padding-inline-en' +
      'd: 10px'#10'scroll-padding-inline-start: 10px'#10'scroll-padding-left: 10px'#10'scroll-padding-right' +
      ': 10px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-pad' +
      'ding-inline-start: 1px'#10'scroll-padding-left: 1px'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'scroll-padding-inline-end: 20%'#10'scroll-padding-right: 20%'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'scroll-padding-inline-end: calc(50% + 60px)'#10'scroll-padding-ri' +
      'ght: calc(50% + 60px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block' +
      #10'scroll-padding-inline-start: 20%'#10'scroll-padding-left: 20%'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'scroll-padding-inline-start: 2px'#10'scroll-padding-' +
      'left: 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-' +
      'padding-inline-start: calc(50% + 60px)'#10'scroll-padding-left: calc(50% + 60px)'#10'unicode-bidi: i' +
      'solate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-padding-inline-start: 18px'#10 +
      'scroll-padding-left: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: b' +
      'lock'#10'scroll-padding-inline-start: 2px'#10'scroll-padding-left: 2px'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'scroll-padding-inline-start: calc(50% + 60px)'#10 +
      'scroll-padding-left: calc(50% + 60px)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'sc' +
      'roll-padding-inline-end: 18px'#10'scroll-padding-right: 18px'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'display: block'#10'scroll-padding-inline-end: 2px'#10'scroll-padding-right:' +
      ' 2px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-paddi' +
      'ng-block-start: 20%'#10'scroll-padding-top: 20%'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: ' +
      'block'#10'scroll-padding-block-start: calc(50% + 60px)'#10'scroll-padding-top: calc(50% + 60px)'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-align: cen' +
      'ter end'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-align: start'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-stop: alwa' +
      'ys'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-type: block'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-type: x'#10'unic' +
      'ode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-snap-type: y'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'scroll-target-group: a' +
      'uto'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'scrollbar-gutter: stable'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'scrollbar-gutter: stable both-edges'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'shape-image-threshold: 0.5'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'shape-image-threshold: 1'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'shape-margin: 37.5%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'shape-margin: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'shape-outside: circle(at 50% 50%)'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'shape-outside: circle(at 0% 100%)'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'tab-size: ' +
      '0'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'tab-size: 4'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'tab-size: 15px'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'table-layout: fixed'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'text-align: center'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'text-align: end'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'text-align: left'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'text-align-last: end'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'text-align-last: justify'#10'unicode-bidi: isol' +
      'ate'#10'view-transition-name: none'#10#10'display: block'#10'text-align-last: right'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'text-autospace: normal'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'text-box-edge: text alphabetic'#10'text-box-trim: trim-both'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-box-trim: trim-both'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-box-trim: trim-st' +
      'art'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi:' +
      ' isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-box-trim: trim-both'#10'unico' +
      'de-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-box-trim: trim-end'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-combine-upright:' +
      ' all'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-combine: horizontal'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'text-decoration: underline dashed rgb(0, 255, 0)'#10'text-decoration-color: rgb(0, 255, 0)'#10'text-' +
      'decoration-line: underline'#10'text-decoration-style: dashed'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10'-webkit-text-decorations-in-effect: underline'#10#10'display: block'#10'text-d' +
      'ecoration: underline overline line-through blink'#10'text-decoration-line: underline overline line-t' +
      'hrough blink'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-decorations-i' +
      'n-effect: underline overline line-through blink'#10#10'display: block'#10'text-decoration: underline' +
      ' overline line-through blink rgb(255, 0, 0)'#10'text-decoration-color: rgb(255, 0, 0)'#10'text-decor' +
      'ation-line: underline overline line-through blink'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10'-webkit-text-decorations-in-effect: underline overline line-through blink'#10#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-decor' +
      'ation: rgb(255, 0, 0)'#10'text-decoration-color: rgb(255, 0, 0)'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'text-decoration: rgba(10, 20, 30, 0.4)'#10'text-decor' +
      'ation-color: rgba(10, 20, 30, 0.4)'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'text-decoration: underline overline line-through blink'#10'text-decoration-line: u' +
      'nderline overline line-through blink'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'-w' +
      'ebkit-text-decorations-in-effect: underline overline line-through blink'#10#10'display: block'#10'te' +
      'xt-decoration: overline line-through blink'#10'text-decoration-line: overline line-through blink'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-decorations-in-effect: overlin' +
      'e line-through blink'#10#10'display: block'#10'text-decoration: underline overline line-through blin' +
      'k'#10'text-decoration-line: underline overline line-through blink'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10'-webkit-text-decorations-in-effect: underline overline line-through blink' +
      #10#10'display: block'#10'text-decoration-skip-ink: all'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'di' +
      'splay: block'#10'text-decoration-skip-ink: none'#10'unicode-bidi: isolate'#10'view-transition-name: ' +
      'none'#10#10'display: block'#10'text-decoration: dashed'#10'text-decoration-style: dashed'#10'unicode' +
      '-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-decoration: dotted'#10't' +
      'ext-decoration-style: dotted'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-emphasis-color: rgb(255, ' +
      '0, 0)'#10'text-emphasis-style: dot'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-emphasis-position: ' +
      'over left'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-em' +
      'phasis-position: under'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: bloc' +
      'k'#10'text-emphasis-style: "*"'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'text-emphasis-style: double-circle'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'text-emphasis-style: open sesame'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10#10'display: block'#10'text-fit: grow per-line'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'text-fit: grow per-line 200%'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-tran' +
      'sition-name: none'#10#10'display: block'#10'text-indent: 20% each-line'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'text-indent: calc(50% + 60px) hanging each-line' +
      #10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-indent: 20% h' +
      'anging each-line'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'u' +
      'nicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-justify: inter-wo' +
      'rd'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-justify: ' +
      'none'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi' +
      ': isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-orientation: sideways'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10'-webkit-text-orientation: sideways'#10#10'dis' +
      'play: block'#10'text-orientation: upright'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      '-webkit-text-orientation: upright'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'text-overflow: ellipsis'#10'unicode-bidi: isolate'#10'view-tr' +
      'ansition-name: none'#10#10'display: block'#10'text-shadow: rgb(0, 0, 0) -10px 20px 30px'#10'unicode-' +
      'bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'text-shadow: rgb(0, 255, 0) 1' +
      '0px 20px 30px, rgb(0, 0, 255) 40px 50px 0px'#10'unicode-bidi: isolate'#10'view-transition-name: none' +
      #10#10'display: block'#10'text-shadow: rgb(255, 0, 0) 10px 20px 0px'#10'unicode-bidi: isolate'#10'vie' +
      'w-transition-name: none'#10#10'display: block'#10'text-size-adjust: 0%'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'text-size-adjust: 15%'#10'unicode-bidi: isolate'#10'view-transition-' +
      'name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'dis' +
      'play: block'#10'text-spacing-trim: space-all'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'text-spacing-trim: space-first'#10'unicode-bidi: isolate'#10'view-transi' +
      'tion-name: none'#10#10'display: block'#10'text-transform: math-auto'#10'unicode-bidi: isolate'#10'vi' +
      'ew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: n' +
      'one'#10#10'display: block'#10'text-transform: uppercase'#10'unicode-bidi: isolate'#10'view-transitio' +
      'n-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'text-underline-position: right'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'text-underline-position: from-font right'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10#10'display: block'#10'text-wrap-mode: nowrap'#10'unicode-bidi: isolate'#10'view-transition' +
      '-name: none'#10#10'display: block'#10'text-wrap-style: pretty'#10'unicode-bidi: isolate'#10'view-tra' +
      'nsition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inset-b' +
      'lock-start: 18px'#10'top: 18px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'displ' +
      'ay: block'#10'inset-block-start: calc(50% + 60px)'#10'top: calc(50% + 60px)'#10'unicode-bidi: isolat' +
      'e'#10'view-transition-name: none'#10#10'display: block'#10'transform-box: content-box'#10'unicode-bi' +
      'di: isolate'#10'view-transition-name: none'#10#10'display: block'#10'transform-box: fill-box'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'transform-box: stroke-bo' +
      'x'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'transform-origi' +
      'n: -1px 50%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'trans' +
      'form-origin: -1px -2px -3px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display:' +
      ' block'#10'transform-origin: 10% 50%'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'translate: 0px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'di' +
      'splay: block'#10'translate: 0% 0% 100px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'translate: 100px 200px 300px'#10'unicode-bidi: isolate'#10'view-transition-nam' +
      'e: none'#10#10'display: block'#10'unicode-bidi: isolate-override'#10'view-transition-name: none'#10#10 +
      'display: block'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: plaintext'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'user-select: all'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'user-select: none'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'user-select: text'#10'v' +
      'iew-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vertical-align: 0px'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vertical-align: 8px'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'vertical-align: calc(' +
      '20% - 10px)'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-' +
      'transition-name: none'#10'visibility: collapse'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10'visibility: hidden'#10#10'display: block'#10'unicode-bidi: isolate'#10 +
      'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name:' +
      ' none'#10'white-space-collapse: preserve-breaks'#10#10'display: block'#10'unicode-bidi: isolate'#10'v' +
      'iew-transition-name: none'#10'white-space-collapse: preserve'#10#10'display: block'#10'text-wrap-mod' +
      'e: nowrap'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'white-space-collapse: preserv' +
      'e'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'white-space-col' +
      'lapse: preserve'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10'widows: 1'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10'widows: 234'#10#10'display: block'#10'unicode-bidi: ' +
      'isolate'#10'view-transition-name: none'#10'widows: 235'#10#10'display: block'#10'inline-size: 10%'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'width: 10%'#10#10'display: block'#10'unicod' +
      'e-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'inline-size: max-content'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'width: max-content'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'will-change: Not-A-Property'#10#10'display:' +
      ' block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'will-change: TRANSFORM'#10#10'di' +
      'splay: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'will-change: transform, --' +
      'var'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'word-break: a' +
      'uto-phrase'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'word-b' +
      'reak: keep-all'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'word-spacing: -10%'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'word-spacing: 2px'#10#10 +
      'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'word-spacing: calc(40% +' +
      ' 50px)'#10#10'display: block'#10'overflow-wrap: anywhere'#10'unicode-bidi: isolate'#10'view-transiti' +
      'on-name: none'#10#10'display: block'#10'overflow-wrap: break-word'#10'unicode-bidi: isolate'#10'view' +
      '-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: non' +
      'e'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: blo' +
      'ck'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'writing-mode: vertical-lr'#10'-webki' +
      't-writing-mode: vertical-lr'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10'writing-mode: vertical-rl'#10'-webkit-writing-mode: vertical-rl'#10#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10'z-index: -789'#10#10'display: block'#10'uni' +
      'code-bidi: isolate'#10'view-transition-name: none'#10'z-index: 0'#10#10'display: block'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10#10'column-rule-width: 4px'#10'display: block'#10'out' +
      'line-width: 2.66667px'#10'row-rule-width: 4px'#10'unicode-bidi: isolate'#10'view-transition-name: no' +
      'ne'#10'zoom: 0.75'#10#10'column-rule-width: 6px'#10'display: block'#10'outline-width: 2px'#10'row-ru' +
      'le-width: 6px'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10'zoom: 0.5'#10#10'column-r' +
      'ule-width: 2px'#10'display: block'#10'outline-width: 2.66667px'#10'row-rule-width: 2px'#10'unicode-b' +
      'idi: isolate'#10'view-transition-name: none'#10'zoom: 1.5'#10#10'clip-path: shape(from 10px 0px, cur' +
      've by 16px 2px with 3px 4px / 1px 2px from end, hline to 100%, vline to 50%, hline to 100%, smooth t' +
      'o calc(100% - 5px) 2px with 50% 50%, arc by 1px 2px of 3px rotate 90deg, arc to 50% 0% of 2px 2px cw' +
      ' large, vline by 1%, move to 1px 2px, close)'#10'display: block'#10'unicode-bidi: isolate'#10'view-t' +
      'ransition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10 +
      #10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'clip-path: path("M' +
      ' 1 1 H -4 V -2 C -3 -1 -2 0 -0.666667 1 S 0.333333 3 2.33333 5 Q 3.33333 6 4.33333 7 T 7.33333 10 A ' +
      '5 6 7 0 1 15.3333 19 Z M 2 1")'#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name' +
      ': none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display' +
      ': block'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'shape-out' +
      'side: path(evenodd, "M 1 1 L 2 3")'#10'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'd' +
      'isplay: block'#10'shape-outside: shape(evenodd from 16px 16px, line by 16px 32px) content-box'#10'un' +
      'icode-bidi: isolate'#10'view-transition-name: none'#10#10'd: path("M 1 1 H -4")'#10'display: block'#10 +
      'unicode-bidi: isolate'#10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate' +
      #10'view-transition-name: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-na' +
      'me: none'#10#10'display: block'#10'unicode-bidi: isolate'#10'view-transition-name: none'));
