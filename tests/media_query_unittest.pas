{ media_query_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/media_query_set_test.cc, media_query_evaluator_test.cc, parser/
  media_condition_test.cc, parser/media_query_parser_test.cc and parser/
  container_query_parser_test.cc, with tests for style() and scroll-state()
  written for BLAISE. Copyright 2013-2022 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: the tests of features that are off in this version, such as
  (display-state) and @custom-media; those with two parts of a screen that
  folds; those of a whole page, and those of a container, which come with the
  styles. }
unit media_query_unittest;

{$mode delphi}{$H+}

interface

uses blink.conditional_exp_node;

{ is there nothing unknown in it? }
function IsKnown(Node: TConditionalExpNode): Boolean;

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.css_value_keywords, blink.css_unit_type, blink.css_tokenizer, blink.css_primitive_value,
  blink.media_query, blink.media_query_parser, blink.media_values,
  blink.media_query_evaluator;

type
  { what the page has, and how it is written after it was read }
  TTextCase = record
    Input, Output: UnicodeString;
  end;

const
  { the output is the same as the input }
  kSame = '=';
  { an output of <unknown> is for what may be right in a later version }
  kBasic: array[0..167] of TTextCase = (
    (Input: ''; Output: kSame), (Input: ' '; Output: ''), (Input: 'screen'; Output: kSame),
    (Input: 'screen and (color)'; Output: kSame), (Input: 'all and (min-width:500px)'; Output: '(min-width: 500px)'),
    (Input: 'all and (min-width:/*bla*/500px)'; Output: '(min-width: 500px)'),
    (Input: '(min-width:500px)'; Output: '(min-width: 500px)'),
    (Input: 'screen and (color), projection and (color)'; Output: kSame),
    (Input: 'not screen and (color)'; Output: kSame), (Input: 'only screen and (color)'; Output: kSame),
    (Input: 'screen and (color), projection and (color)'; Output: kSame),
    (Input: 'aural and (device-aspect-ratio: 16 / 9)'; Output: kSame),
    (Input: 'speech and (min-device-width: 800px)'; Output: kSame), (Input: 'example'; Output: kSame),
    (Input: 'screen and (max-weight: 3kg) and (color), (monochrome)'; Output: 'not all, (monochrome)'),
    (Input: '(min-width: -100px)'; Output: kSame), (Input: '(width:100gil)'; Output: 'not all'),
    (Input: '(example, all,), speech'; Output: 'not all, speech'),
    (Input: '&test, screen'; Output: 'not all, screen'), (Input: 'print and (min-width: 25cm)'; Output: kSame),
    (Input: 'screen and (min-width: 400px) and (max-width: 700px)'; Output: kSame),
    (Input: 'screen and (device-width: 800px)'; Output: kSame),
    (Input: 'screen and (device-height: 60em)'; Output: kSame),
    (Input: 'screen and (device-height: 60rem)'; Output: kSame),
    (Input: 'screen and (device-height: 60ch)'; Output: kSame),
    (Input: 'screen and (device-aspect-ratio: 16 / 9)'; Output: kSame),
    (Input: '(device-aspect-ratio: 16.1/9.0)'; Output: '(device-aspect-ratio: 16.1 / 9)'),
    (Input: '(device-aspect-ratio: 16.0)'; Output: '(device-aspect-ratio: 16 / 1)'),
    (Input: '(device-aspect-ratio: 16/ 9)'; Output: '(device-aspect-ratio: 16 / 9)'),
    (Input: '(device-aspect-ratio: 16/'#13'9)'; Output: '(device-aspect-ratio: 16 / 9)'),
    (Input: 'all and (color)'; Output: '(color)'), (Input: 'all and (min-color: 1)'; Output: '(min-color: 1)'),
    (Input: 'all and (min-color: 1.0)'; Output: 'not all'),
    (Input: 'all and (min-color: 2)'; Output: '(min-color: 2)'),
    (Input: 'all and (color-index)'; Output: '(color-index)'),
    (Input: 'all and (min-color-index: 1)'; Output: '(min-color-index: 1)'),
    (Input: 'all and (monochrome)'; Output: '(monochrome)'),
    (Input: 'all and (min-monochrome: 1)'; Output: '(min-monochrome: 1)'),
    (Input: 'all and (min-monochrome: 2)'; Output: '(min-monochrome: 2)'),
    (Input: 'print and (monochrome)'; Output: kSame),
    (Input: 'handheld and (grid) and (max-width: 15em)'; Output: kSame),
    (Input: 'handheld and (grid) and (max-device-height: 7em)'; Output: kSame),
    (Input: 'screen and (max-width: 50%)'; Output: 'not all'),
    (Input: 'screen and (max-WIDTH: 500px)'; Output: 'screen and (max-width: 500px)'),
    (Input: 'screen and (max-width: 24.4em)'; Output: kSame),
    (Input: 'screen and (max-width: 24.4EM)'; Output: 'screen and (max-width: 24.4em)'),
    (Input: 'screen and (max-width: blabla)'; Output: 'not all'),
    (Input: 'screen and (max-width: 1)'; Output: 'not all'), (Input: 'screen and (max-width: 0)'; Output: kSame),
    (Input: 'screen and (max-width: 1deg)'; Output: 'not all'),
    (Input: 'handheld and (min-width: 20em), '#10'screen and (min-width: 20em)';
      Output: 'handheld and (min-width: 20em), screen and (min-width: 20em)'),
    (Input: 'print and (min-resolution: 300dpi)'; Output: kSame),
    (Input: 'print and (min-resolution: 118dpcm)'; Output: kSame),
    (Input: '(resolution: 0.83333333333333333333dppx)'; Output: '(resolution: 0.833333dppx)'),
    (Input: '(resolution: 2.4dppx)'; Output: kSame), (Input: '(resolution: calc(1dppx))'; Output: kSame),
    (Input: '(resolution: calc(1x))'; Output: '(resolution: calc(1dppx))'),
    (Input: '(resolution: calc(96dpi))'; Output: '(resolution: calc(1dppx))'),
    (Input: '(resolution: calc(1x + 2x))'; Output: '(resolution: calc(3dppx))'),
    (Input: '(resolution: calc(3x - 2x))'; Output: '(resolution: calc(1dppx))'),
    (Input: '(resolution: calc(1x * 3))'; Output: '(resolution: calc(3dppx))'),
    (Input: '(resolution: calc(6x / 2))'; Output: '(resolution: calc(3dppx))'),
    (Input: 'all and(color)'; Output: 'not all'), (Input: 'all and ('; Output: 'not all'),
    (Input: 'test;,all'; Output: 'not all, all'), (Input: '(color:20example)'; Output: 'not all'),
    (Input: 'not braille'; Output: kSame), (Input: ',screen'; Output: 'not all, screen'),
    (Input: ',all'; Output: 'not all, all'), (Input: ',,all,,'; Output: 'not all, not all, all, not all, not all'),
    (Input: ',,all,, '; Output: 'not all, not all, all, not all, not all'),
    (Input: ',screen,,&invalid,,'; Output: 'not all, screen, not all, not all, not all, not all'),
    (Input: ',screen,,(invalid,),,'; Output: 'not all, screen, not all, not all, not all, not all'),
    (Input: ',(all,),,'; Output: 'not all, not all, not all, not all'), (Input: ','; Output: 'not all, not all'),
    (Input: '  '; Output: ''), (Input: '(color'; Output: '(color)'),
    (Input: '(min-color: 2'; Output: '(min-color: 2)'), (Input: '(orientation: portrait)'; Output: kSame),
    (Input: 'tv and (scan: progressive)'; Output: kSame), (Input: '(pointer: coarse)'; Output: kSame),
    (Input: '(min-orientation:portrait)'; Output: 'not all'),
    (Input: 'all and (orientation:portrait)'; Output: '(orientation: portrait)'),
    (Input: 'all and (orientation:landscape)'; Output: '(orientation: landscape)'),
    (Input: 'NOT braille, tv AND (max-width: 200px) and (min-WIDTH: 100px) and (orientation: landscape), (color)';
      Output: 'not braille, tv and (max-width: 200px) and (min-width: 100px) and (orientation: landscape), (color)'),
    (Input: '(m\61x-width: 300px)'; Output: '(max-width: 300px)'),
    (Input: '(max-width: 400\70\78)'; Output: '(max-width: 400px)'),
    (Input: '(max-width: 500\0070\0078)'; Output: '(max-width: 500px)'),
    (Input: '(max-width: 600\000070\000078)'; Output: '(max-width: 600px)'),
    (Input: '(max-width: 700px), (max-width: 700px)'; Output: kSame),
    (Input: '(max-width: 800px()), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px(()), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px(())))), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px(((((((((())))), (max-width: 500px)'; Output: 'not all'),
    (Input: '(max-width: 800px[]), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px[[]), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px[[]]]]), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px[[[[[[[[[[]]]]), (max-width: 500px)'; Output: 'not all'),
    (Input: '(max-width: 800px{}), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px{{}), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px{{}}}}), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px{{{{{{{{{{}}}}), (max-width: 500px)'; Output: 'not all'),
    (Input: '[(), (max-width: 400px)'; Output: 'not all'), (Input: '[{}, (max-width: 500px)'; Output: 'not all'),
    (Input: '[{]}], (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: '[{[]{}{{{}}}}], (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: '[{[}], (max-width: 900px)'; Output: 'not all'),
    (Input: '[({)}], (max-width: 900px)'; Output: 'not all'),
    (Input: '[]((), (max-width: 900px)'; Output: 'not all'), (Input: '((), (max-width: 900px)'; Output: 'not all'),
    (Input: '(foo(), (max-width: 900px)'; Output: 'not all'),
    (Input: '[](()), (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: 'all an[isdfs bla())()]icalc(i)(()), (max-width: 400px)'; Output: 'not all, (max-width: 400px)'),
    (Input: 'all an[isdfs bla())(]icalc(i)(()), (max-width: 500px)'; Output: 'not all'),
    (Input: 'all an[isdfs bla())(]icalc(i)(())), (max-width: 600px)'; Output: 'not all'),
    (Input: 'all an[isdfs bla())(]icalc(i)(()))], (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: ''40px'')'; Output: 'not all'), (Input: '(''max-width'': 40px)'; Output: 'not all'),
    (Input: '''"''", (max-width: 900px)'; Output: 'not all'),
    (Input: '''"""'', (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: '"''"'', (max-width: 900px)'; Output: 'not all'),
    (Input: '"''''''", (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: 'not not'; Output: 'not all'), (Input: 'not and'; Output: 'not all'),
    (Input: 'not only'; Output: 'not all'), (Input: 'not or'; Output: 'not all'),
    (Input: 'only not'; Output: 'not all'), (Input: 'only and'; Output: 'not all'),
    (Input: 'only only'; Output: 'not all'), (Input: 'only or'; Output: 'not all'),
    (Input: 'layer'; Output: 'not all'), (Input: 'not layer'; Output: 'not all'),
    (Input: 'not (orientation)'; Output: kSame), (Input: 'only (orientation)'; Output: 'not all'),
    (Input: '(max-width: 800px()), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px(()), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px(())))), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px(((((((((())))), (max-width: 500px)'; Output: 'not all'),
    (Input: '(max-width: 800px[]), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px[[]), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px[[]]]]), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px[[[[[[[[[[]]]]), (max-width: 500px)'; Output: 'not all'),
    (Input: '(max-width: 800px{}), (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(max-width: 900px{{}), (max-width: 900px)'; Output: 'not all'),
    (Input: '(max-width: 600px{{}}}}), (max-width: 600px)'; Output: 'not all, (max-width: 600px)'),
    (Input: '(max-width: 500px{{{{{{{{{{}}}}), (max-width: 500px)'; Output: 'not all'),
    (Input: '[(), (max-width: 400px)'; Output: 'not all'), (Input: '[{}, (max-width: 500px)'; Output: 'not all'),
    (Input: '[{]}], (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: '[{[]{}{{{}}}}], (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: '[{[}], (max-width: 900px)'; Output: 'not all'),
    (Input: '[({)}], (max-width: 900px)'; Output: 'not all'),
    (Input: '[]((), (max-width: 900px)'; Output: 'not all'), (Input: '((), (max-width: 900px)'; Output: 'not all'),
    (Input: '(foo(), (max-width: 900px)'; Output: 'not all'),
    (Input: '[](()), (max-width: 900px)'; Output: 'not all, (max-width: 900px)'),
    (Input: 'all an[isdfs bla())(i())]icalc(i)(()), (max-width: 400px)'; Output: 'not all, (max-width: 400px)'),
    (Input: 'all an[isdfs bla())(]icalc(i)(()), (max-width: 500px)'; Output: 'not all'),
    (Input: 'all an[isdfs bla())(]icalc(i)(())), (max-width: 600px)'; Output: 'not all'),
    (Input: 'all an[isdfs bla())(]icalc(i)(()))], (max-width: 800px)'; Output: 'not all, (max-width: 800px)'),
    (Input: '(inline-size > 0px)'; Output: 'not all'), (Input: '(min-inline-size: 0px)'; Output: 'not all'),
    (Input: '(max-inline-size: 0px)'; Output: 'not all'), (Input: '(block-size > 0px)'; Output: 'not all'),
    (Input: '(min-block-size: 0px)'; Output: 'not all'), (Input: '(max-block-size: 0px)'; Output: 'not all'),
    (Input: '(device-aspect-ratio: calc(16.1)/calc(9.0))'; Output: '(device-aspect-ratio: calc(16.1) / calc(9))'),
    (Input: '(device-aspect-ratio: calc(16.1)/9.0)'; Output: '(device-aspect-ratio: calc(16.1) / 9)'));
  kMediaQueries4: array[0..42] of TTextCase = (
    { newer ways to write it, with or, not and signs as < and > }
    (Input: '(width: 100px) or (width: 200px)'; Output: kSame),
    (Input: '(width: 100px)or (width: 200px)'; Output: '(width: 100px) or (width: 200px)'),
    (Input: '(width: 100px) or (width: 200px) or (color)'; Output: kSame),
    (Input: 'screen and (width: 100px) or (width: 200px)'; Output: 'not all'),
    (Input: '(height: 100px) and (width: 100px) or (width: 200px)'; Output: 'not all'),
    (Input: '(height: 100px) or (width: 100px) and (width: 200px)'; Output: 'not all'),
    (Input: '((width: 100px))'; Output: kSame), (Input: '(((width: 100px)))'; Output: kSame),
    (Input: '(   (   (width: 100px) ) )'; Output: '(((width: 100px)))'),
    (Input: '(width: 100px) or ((width: 200px) or (width: 300px))'; Output: kSame),
    (Input: '(width: 100px) and ((width: 200px) or (width: 300px))'; Output: kSame),
    (Input: '(width: 100px) or ((width: 200px) and (width: 300px))'; Output: kSame),
    (Input: '(width: 100px) or ((width: 200px) and (width: 300px)) and (width: 400px)'; Output: 'not all'),
    (Input: '(width: 100px) and ((width: 200px) and (width: 300px)) or (width: 400px)'; Output: 'not all'),
    (Input: '(width: 100px) or ((width: 200px) and (width: 300px)) or (width: 400px)'; Output: kSame),
    (Input: '(width: 100px) and ((width: 200px) and (width: 300px)) and (width: 400px)'; Output: kSame),
    (Input: 'not (width: 100px)'; Output: kSame), (Input: '(width: 100px) and (not (width: 200px))'; Output: kSame),
    (Input: '(width: 100px) and not (width: 200px)'; Output: 'not all'), (Input: '(width < 100px)'; Output: kSame),
    (Input: '(width <= 100px)'; Output: kSame), (Input: '(width > 100px)'; Output: kSame),
    (Input: '(width >= 100px)'; Output: kSame), (Input: '(width = 100px)'; Output: kSame),
    (Input: '(100px < width)'; Output: kSame), (Input: '(100px <= width)'; Output: kSame),
    (Input: '(100px > width)'; Output: kSame), (Input: '(100px >= width)'; Output: kSame),
    (Input: '(100px = width)'; Output: kSame), (Input: '(100px < width < 200px)'; Output: kSame),
    (Input: '(100px <= width <= 200px)'; Output: kSame), (Input: '(100px < width <= 200px)'; Output: kSame),
    (Input: '(100px <= width < 200px)'; Output: kSame), (Input: '(200px > width > 100px)'; Output: kSame),
    (Input: '(200px >= width >= 100px)'; Output: kSame), (Input: '(200px > width >= 100px)'; Output: kSame),
    (Input: '(200px >= width > 100px)'; Output: kSame),
    (Input: '(not (width < 100px)) and (height > 200px)'; Output: kSame),
    (Input: '(width<100px)'; Output: '(width < 100px)'), (Input: '(width>=100px)'; Output: '(width >= 100px)'),
    (Input: '(width=100px)'; Output: '(width = 100px)'),
    (Input: '(200px>=width > 100px)'; Output: '(200px >= width > 100px)'),
    (Input: '(200px>=width>100px)'; Output: '(200px >= width > 100px)'));
  { allowed, but nobody knows yet what it means }
  kUnknown: array[0..51] of UnicodeString = (
    '()', '( )', '(1)', '( 1 )', '(1px)', '(unknown)', '(unknown: 50kg)', 'unknown()', 'unknown(1)', '(a b c)',
    '(width <> height)', '( a! b; )', 'not screen and (unknown)', 'not all and (unknown)',
    'not all and (width) and (unknown)', 'not all and (not ((width) or (unknown)))',
    '(width: 100px) or (max-width: 50%)', '(width: 100px) or ((width: 200px) and (width: 300px) or (width: 400px))',
    '(width: 100px) or ((width: 200px) or (width: 300px) and (width: 400px))', '(width < 50%)',
    '(width < 100px nonsense)', '(100px nonsense < 100px)', '(width == 100px)', '(width << 100px)',
    '(width <> 100px)', '(100px == width)', '(100px < = width)', '(100px > = width)', '(100px==width)',
    '(100px , width)', '(100px,width)', '(100px ! width)', '(1px < width > 2px)', '(1px > width < 2px)',
    '(1px <= width > 2px)', '(1px > width <= 2px)', '(1px = width = 2px)', '(min-width < 10px)',
    '(max-width < 10px)', '(10px < min-width)', '(10px < min-width < 20px)', '(100px ! width < 200px)',
    '(100px < width ! 200px)', '(100px <)', '(100px < )', '(100px < width <)', '(100px < width < )',
    '(50% < width < 200px)', '(100px < width < 50%)', '(100px nonsense < width < 200px)',
    '(100px < width < 200px nonsense)', '(100px < width : 200px)');
  { no brackets that fit together, or a mistake in an address }
  kInvalid: array[0..1] of UnicodeString = (
    '(])', '(url(as''df))');
  { only a condition, without the kind of the device }
  kConditions: array[0..20] of TTextCase = (
    (Input: 'screen'; Output: 'not all'), (Input: 'screen and (color)'; Output: 'not all'),
    (Input: 'all and (min-width:500px)'; Output: 'not all'),
    (Input: '(min-width:500px)'; Output: '(min-width: 500px)'),
    (Input: '(min-width : -100px)'; Output: '(min-width: -100px)'),
    (Input: '(min-width: 100px) and print'; Output: 'not all'),
    (Input: '(min-width: 100px) and (max-width: 900px)'; Output: kSame),
    (Input: '(min-width: [100px) and (max-width: 900px)'; Output: 'not all'),
    (Input: 'not (min-width: 900px)'; Output: kSame), (Input: 'not ( blabla)'; Output: kSame),
    (Input: ''; Output: kSame), (Input: ' '; Output: ''), (Input: ',(min-width: 500px)'; Output: 'not all'),
    (Input: '(min-width: 500px),'; Output: 'not all'),
    (Input: '(width: 1px) and (width: 2px), (width: 3px)'; Output: 'not all'),
    (Input: '(width: 1px) and (width: 2px), screen'; Output: 'not all'),
    (Input: '(min-width: 500px), (min-width: 500px)'; Output: 'not all'),
    (Input: 'not (min-width: 500px), not (min-width: 500px)'; Output: 'not all'),
    (Input: '(width: 1px), screen'; Output: 'not all'), (Input: 'screen, (width: 1px)'; Output: 'not all'),
    (Input: 'screen, (width: 1px), print'; Output: 'not all'));
  { from here on: for each kind of device those that are true, and those that
    are not }
  kScreenTrue: array[0..29] of UnicodeString = (
    '', ' ', 'screen', 'screen and (color)', 'screen and (device-aspect-ratio: 0.5/0.5)',
    'screen and (device-aspect-ratio: 1/1)', 'screen and (device-aspect-ratio: calc(1/1))', 'all and (min-color: 2)',
    'all and (min-color-index: 0)', 'all and (min-monochrome: 0)', 'all and (grid: 0)', '(resolution: 2dppx)',
    '(resolution: calc(2x))', '(resolution: calc(1x + 1x))', '(resolution: calc(1x + 96dpi))',
    '(resolution: calc(3x - 1x))', '(resolution: calc(3x - 96dpi))', '(resolution: calc(1x * 2))',
    '(resolution: calc(4x / 2))', '(orientation: portrait)',
    'screen and (orientation: @portrait), (max-width: 1000px)', '(pointer: fine)', '(hover: hover)',
    '(display-mode)', '(display-mode: browser)', '(max-device-aspect-ratio: 4294967295/1)',
    '(min-device-aspect-ratio: 1/4294967296)', '(max-device-aspect-ratio: 0.6/0.5)',
    '(min-device-aspect-ratio: 1/2)', '(max-device-aspect-ratio: 1.5)');
  kScreenFalse: array[0..38] of UnicodeString = (
    'not screen and (color)', 'screen and (device-aspect-ratio: 16/9)', 'screen and (device-aspect-ratio: 1.5)',
    'all and (min-color: 32)', 'all and (min-color-index: 1)', 'all and (monochrome)', '(resolution: 1dppx)',
    '(resolution: calc(1x))', '(resolution: calc(1x + 0x))', '(resolution: calc(0x + 37.79532dpcm))',
    '(resolution: calc(3x - 2x))', '(resolution: calc(2x - 37.79532dpcm))', '(resolution: calc(0.5x * 2))',
    '(resolution: calc(2x / 2))', '(orientation: landscape)', '(orientation: url(portrait))',
    '(orientation: #portrait)', '(orientation: @portrait)', '(orientation: ''portrait'')',
    '(orientation: @junk portrait)', 'screen and (orientation: @portrait) and (max-width: 1000px)',
    'tv and (scan: progressive)', '(pointer: coarse)', '(hover: on-demand)', '(hover: none)',
    '(display-mode: fullscreen)', '(display-mode: standalone)', '(display-mode: minimal-ui)',
    '(display-mode: window-controls-overlay)', '(display-mode: unframed)', '(display-mode: min-browser)',
    '(display-mode: url(browser))', '(display-mode: #browser)', '(display-mode: @browser)',
    '(display-mode: ''browser'')', '(display-mode: @junk browser)', '(display-mode: tabbed)',
    '(display-mode: picture-in-picture)', '(max-device-aspect-ratio: 0.5)');
  kMonochromeTrue: array[0..0] of UnicodeString = (
    '(monochrome)');
  kMonochromeFalse: array[0..0] of UnicodeString = (
    '(color)');
  kViewportTrue: array[0..16] of UnicodeString = (
    'all and (min-width: 500px)', '(min-width: 500px)', '(max-width: 500px)', '(width: 500px)',
    '(min-height: 500px)', '(max-height: 500px)', '(max-height: calc(500px))', '(height: 500px)',
    '(height: calc(500px))', '(height: 500.001px)', '(height: 499.999px)', '(height)', '(width)',
    'screen and (min-width: 400px) and (max-width: 700px)', '(max-aspect-ratio: 4294967296/1)',
    '(max-aspect-ratio: calc(4294967296) / calc(1)', '(min-aspect-ratio: 1/4294967295)');
  kViewportFalse: array[0..10] of UnicodeString = (
    '(min-width: 501px)', '(max-width: 499px)', '(width: 501px)', '(min-height: 501px)', '(min-height: 500.02px)',
    '(max-height: 499.98px)', '(max-height: 499px)', '(height: 500.02px)', '(height: 499.98px)', '(height: 501px)',
    '(width: whatisthis)');
  kFloatViewportTrue: array[0..10] of UnicodeString = (
    'all and (min-width: 600.5px)', '(min-width: 600px)', '(min-width: 600.5px)', '(max-width: 600.5px)',
    '(max-width: 601px)', '(width: 600.5px)', '(min-height: 700px)', '(min-height: 700.125px)',
    '(max-height: 701px)', '(max-height: 700.125px)', '(height: 700.125px)');
  kFloatViewportFalse: array[0..8] of UnicodeString = (
    '(min-width: 601px)', '(max-width: 600px)', '(width: 601px)', '(min-height: 701px)', '(min-height: 700.141px)',
    '(max-height: 700px)', '(height: 700.141px)', '(height: 700.109px)', '(height: 701px)');
  kFloatNonFriendlyViewportTrue: array[0..7] of UnicodeString = (
    '(min-width: 821px)', '(max-width: 821px)', '(width: 821px)', '(min-height: 821px)', '(max-height: 821px)',
    '(height: 821px)', '(width: 100vw)', '(height: 100vh)');
  kPrintTrue: array[0..2] of UnicodeString = (
    'print and (min-resolution: 1dppx)', 'print and (min-resolution: calc(100dpi - 4dpi))',
    'print and (min-resolution: 118dpcm)');
  kPrintFalse: array[0..0] of UnicodeString = (
    'print and (min-resolution: 119dpcm)');
  kUpdateWithPrintDeviceTrue: array[0..0] of UnicodeString = (
    '(update: none)');
  kUpdateWithPrintDeviceFalse: array[0..4] of UnicodeString = (
    '(update)', '(update: slow)', '(update: fast)', 'update: fast', '(update: ?)');
  kUpdateWithSlowDeviceTrue: array[0..1] of UnicodeString = (
    '(update)', '(update: slow)');
  kUpdateWithSlowDeviceFalse: array[0..3] of UnicodeString = (
    '(update: none)', '(update: fast)', 'update: fast', '(update: ?)');
  kUpdateWithFastDeviceTrue: array[0..1] of UnicodeString = (
    '(update)', '(update: fast)');
  kUpdateWithFastDeviceFalse: array[0..3] of UnicodeString = (
    '(update: none)', '(update: slow)', 'update: fast', '(update: ?)');
  kForcedcolorsActiveTrue: array[0..0] of UnicodeString = (
    '(forced-colors: active)');
  kForcedcolorsActiveFalse: array[0..0] of UnicodeString = (
    '(forced-colors: none)');
  kForcedcolorsNoneTrue: array[0..0] of UnicodeString = (
    '(forced-colors: none)');
  kForcedcolorsNoneFalse: array[0..0] of UnicodeString = (
    '(forced-colors: active)');
  kPreferscontrastNopreferenceTrue: array[0..0] of UnicodeString = (
    '(prefers-contrast: no-preference)');
  kPreferscontrastNopreferenceFalse: array[0..3] of UnicodeString = (
    '(prefers-contrast)', '(prefers-contrast: more)', '(prefers-contrast: less)', '(prefers-contrast: custom)');
  kPreferscontrastMoreTrue: array[0..1] of UnicodeString = (
    '(prefers-contrast)', '(prefers-contrast: more)');
  kPreferscontrastMoreFalse: array[0..2] of UnicodeString = (
    '(prefers-contrast: less)', '(prefers-contrast: no-preference)', '(prefers-contrast: custom)');
  kPreferscontrastLessTrue: array[0..1] of UnicodeString = (
    '(prefers-contrast)', '(prefers-contrast: less)');
  kPreferscontrastLessFalse: array[0..2] of UnicodeString = (
    '(prefers-contrast: more)', '(prefers-contrast: no-preference)', '(prefers-contrast: custom)');
  kPreferscontrastCustomTrue: array[0..1] of UnicodeString = (
    '(prefers-contrast)', '(prefers-contrast: custom)');
  kPreferscontrastCustomFalse: array[0..2] of UnicodeString = (
    '(prefers-contrast: more)', '(prefers-contrast: less)', '(prefers-contrast: no-preference)');
  kPrefersreducedtransparencyNopreferenceTrue: array[0..0] of UnicodeString = (
    '(prefers-reduced-transparency: no-preference)');
  kPrefersreducedtransparencyNopreferenceFalse: array[0..1] of UnicodeString = (
    '(prefers-reduced-transparency)', '(prefers-reduced-transparency: reduce)');
  kPrefersreducedtransparencyReduceTrue: array[0..1] of UnicodeString = (
    '(prefers-reduced-transparency)', '(prefers-reduced-transparency: reduce)');
  kPrefersreducedtransparencyReduceFalse: array[0..0] of UnicodeString = (
    '(prefers-reduced-transparency: no-preference)');
  kSingleHorizontalViewportSegmentTrue: array[0..1] of UnicodeString = (
    '(horizontal-viewport-segments)', '(horizontal-viewport-segments: 1)');
  kSingleHorizontalViewportSegmentFalse: array[0..4] of UnicodeString = (
    '(horizontal-viewport-segments > 1)', '(horizontal-viewport-segments: 2)',
    '(horizontal-viewport-segments: none)', '(horizontal-viewport-segments: 1px)',
    '(horizontal-viewport-segments: 16/9)');
  kSingleVerticalViewportSegmentTrue: array[0..1] of UnicodeString = (
    '(vertical-viewport-segments)', '(vertical-viewport-segments: 1)');
  kSingleVerticalViewportSegmentFalse: array[0..3] of UnicodeString = (
    '(vertical-viewport-segments: 2)', '(vertical-viewport-segments: none)', '(vertical-viewport-segments: 1px)',
    '(vertical-viewport-segments: 16/9)');
  kDevicePostureNoneTrue: array[0..1] of UnicodeString = (
    '(device-posture)', '(device-posture: continuous)');
  kDevicePostureNoneFalse: array[0..3] of UnicodeString = (
    '(device-posture: folded)', '(device-posture: 15)', '(device-posture: 2px)', '(device-posture: 16/9)');
  kDynamicRangeStandardTrue: array[0..0] of UnicodeString = (
    '(dynamic-range: standard)');
  kDynamicRangeStandardFalse: array[0..1] of UnicodeString = (
    '(dynamic-range: high)', '(dynamic-range: invalid)');
  kDynamicRangeHighTrue: array[0..1] of UnicodeString = (
    '(dynamic-range: standard)', '(dynamic-range: high)');
  kDynamicRangeHighFalse: array[0..0] of UnicodeString = (
    '(dynamic-range: invalid)');
  kOverflowWithPrintDeviceTrue: array[0..2] of UnicodeString = (
    '(overflow-block)', '(overflow-inline: none)', '(overflow-block: paged)');
  kOverflowWithPrintDeviceFalse: array[0..3] of UnicodeString = (
    '(overflow-inline)', '(overflow-block: none)', '(overflow-inline: scroll)', '(overflow-block: scroll)');
  kOverflowWithScrollableDeviceTrue: array[0..3] of UnicodeString = (
    '(overflow-inline)', '(overflow-block)', '(overflow-inline: scroll)', '(overflow-block: scroll)');
  kOverflowWithScrollableDeviceFalse: array[0..2] of UnicodeString = (
    '(overflow-inline: none)', '(overflow-block: none)', '(overflow-block: paged)');
  kScriptingNoneTrue: array[0..0] of UnicodeString = (
    '(scripting: none)');
  kScriptingNoneFalse: array[0..2] of UnicodeString = (
    '(scripting)', '(scripting: initial-only)', '(scripting: enabled)');
  kScriptingInitialOnlyTrue: array[0..0] of UnicodeString = (
    '(scripting: initial-only)');
  kScriptingInitialOnlyFalse: array[0..2] of UnicodeString = (
    '(scripting)', '(scripting: none)', '(scripting: enabled)');
  kScriptingEnabledTrue: array[0..1] of UnicodeString = (
    '(scripting)', '(scripting: enabled)');
  kScriptingEnabledFalse: array[0..1] of UnicodeString = (
    '(scripting: none)', '(scripting: initial-only)');
  kFloatCastOverflowFalse: array[0..6] of UnicodeString = (
    '(color: 3.0e38)', '(color-index: 3.0e38)', '(monochrome: 3.0e38)', '(grid: 3.0e38)',
    '(-webkit-transform-3d: 3.0e38)', '(horizontal-viewport-segments: 3.0e38)',
    '(vertical-viewport-segments: 3.0e38)');
  { conditions about the box that something is in }
  kContainerQueries: array[0..14] of UnicodeString = (
    '(width)', '(min-width: 100px)', '(width > 100px)', '(width: 100px)', '(not (width))',
    '((not (width)) and (width))', '((not (width)) and (width))', '((width) and (width))',
    '((width) or ((width) and (not (width))))', '((width > 100px) and (width > 200px))',
    '((width) and (width) and (width))', '((width) or (width) or (width))', 'not (width)', '(width) and (height)',
    '(width) or (height)');
  { those that mean nothing for a box }
  kUnknownContainerQueries: array[0..11] of UnicodeString = (
    '(min-width)', '((width) or (width) and (width))', '((width) and (width) or (width))',
    '((width) or (height) and (width))', '((width) and (height) or (width))', '((width) and (height) 50px)',
    '((width) and (height 50px))', '((width) and 50px (height))', 'foo(width)', 'size(width)', '(color)',
    'style(width)');
  { about its own variables, and about whether it is scrolled }
  kStateQueries: array[0..12] of UnicodeString = (
    'style(--x)', 'style(--x: a b)', 'style(--x: inherit)', 'style((--x: 1) and (not (--y)))', 'style(--x < 5)',
    'style(1px < --x <= 3px)', 'style(10% > 5%)', 'scroll-state(stuck)', 'scroll-state(stuck: top)',
    'scroll-state((scrollable: x) or (scrolled: none))', 'scroll-state(snapped: both)', 'anchored(fallback)',
    'anchored(fallback: none)');
  { almost right }
  kWrongStateQueries: array[0..6] of UnicodeString = (
    'style(--x < 5 > 3)', 'style(--x <)', 'style(1 = 2 = 3 = 4)', 'scroll-state(stuck: x)',
    'scroll-state(min-stuck)', 'scroll-state(width)', 'anchored(fallback: top)');

{ what must come out }
function Expected(const Test: TTextCase): UnicodeString;
begin
  if Test.Output = kSame then Result := Test.Input else Result := Test.Output;
end;

type
  { gives the same answer to all features, to see whether that decides
    everything }
  TUnknownFinder = class(TConditionalExpNodeVisitor)
  public
    { of all features }
    Answer: TKleeneValue;
    function EvaluateFeature(Node: TConditionalExpNode): TKleeneValue; override;
  end;

function TUnknownFinder.EvaluateFeature(Node: TConditionalExpNode): TKleeneValue;
begin
  Result := Answer;
end;

{ (a) or unknown is true if (a) is, so it is asked for both answers }
function IsKnown(Node: TConditionalExpNode): Boolean;
var Finder: TUnknownFinder;
begin
  Finder := TUnknownFinder.Create;
  try
    Finder.Answer := TKleeneValue.kTrue;
    Result := Node.Evaluate(Finder) <> TKleeneValue.kUnknown;
    Finder.Answer := TKleeneValue.kFalse;
    Result := Result and (Node.Evaluate(Finder) <> TKleeneValue.kUnknown);
  finally
    Finder.Free;
  end;
end;

{ with Substitute for each query that has something unknown in it }
function MediaText(QuerySet: TMediaQuerySet; const Substitute: UnicodeString): UnicodeString;
var Query: TMediaQuery;
begin
  Result := '';
  for Query in QuerySet.Queries do
  begin
    if Result <> '' then Result := Result + ', ';
    if (Query.ExpNode <> nil) and (Substitute <> '') and not IsKnown(Query.ExpNode) then Result := Result + Substitute
    else
      Result := Result + Query.CssText;
  end;
end;

{ the old rules }
procedure MediaQuerySetTest_Basic;
var Test: TTextCase;
begin
  for Test in kBasic do
    EXPECT_EQ(Expected(Test), MediaText(TMediaQueryParser.ParseMediaQuerySet(Test.Input), 'not all'), Test.Input);
end;

{ the newer rules, in which an unknown part is kept }
procedure MediaQuerySetTest_CSSMediaQueries4;
var Test: TTextCase;
begin
  for Test in kMediaQueries4 do
    EXPECT_EQ(Expected(Test), MediaText(TMediaQueryParser.ParseMediaQuerySet(Test.Input), '<unknown>'), Test.Input);
end;

{ what is not known stays as it was written }
procedure MediaQuerySetTest_GeneralEnclosed;
var Text: UnicodeString;
begin
  for Text in kUnknown do
  begin
    EXPECT_EQ(Text, MediaText(TMediaQueryParser.ParseMediaQuerySet(Text), ''), Text);
    EXPECT_EQ('<unknown>', MediaText(TMediaQueryParser.ParseMediaQuerySet(Text), '<unknown>'), Text);
  end;
  for Text in kInvalid do
    EXPECT_EQ('not all', MediaText(TMediaQueryParser.ParseMediaQuerySet(Text), ''), Text);
end;

procedure MediaConditionParserTest_Basic;
var
  Test: TTextCase;
  Stream: TCSSParserTokenStream;
  QuerySet: TMediaQuerySet;
begin
  for Test in kConditions do
  begin
    Stream.Init(Test.Input);
    QuerySet := TMediaQueryParser.ParseMediaCondition(Stream);
    { what is left behind the condition makes all of it wrong }
    if Stream.AtEnd then EXPECT_EQ(Expected(Test), QuerySet.MediaText, Test.Input)
    else
      EXPECT_EQ(Expected(Test), 'not all', Test.Input);
  end;
end;

{ --- which are true --- }

{ a window of 500 by 500 with two pixels for one, which can show many colors }
function ScreenOf500: TMediaValuesData;
begin
  Result := TMediaValuesData.Create(500, 500);
  Result.DevicePixelRatio := 2;
  Result.ColorBitsPerComponent := 24;
end;

{ is it true for such a device? }
function Evaluate(const Data: TMediaValuesData; const Query: UnicodeString): Boolean;
var
  Values: TMediaValues;
  Evaluator: TMediaQueryEvaluator;
begin
  Values := TMediaValues.Create(Data);
  Evaluator := TMediaQueryEvaluator.Create(Values);
  try
    Result := Evaluator.Eval(TMediaQueryParser.ParseMediaQuerySet(Query));
  finally
    Evaluator.Free;
    Values.Free;
  end;
end;

procedure ExpectAll(const Data: TMediaValuesData; const Queries: array of UnicodeString; Expected: Boolean);
var Query: UnicodeString;
begin
  for Query in Queries do EXPECT_EQ(Expected, Evaluate(Data, Query), Query);
end;

{ one device after the other }
procedure MediaQueryEvaluatorTest_Cached;
var Data: TMediaValuesData;
begin
  Data := ScreenOf500;
  ExpectAll(Data, kScreenTrue, True);
  ExpectAll(Data, kScreenFalse, False);
  ExpectAll(Data, kViewportTrue, True);
  ExpectAll(Data, kViewportFalse, False);
  { printed on paper }
  Data.MediaType := 'print';
  ExpectAll(Data, kPrintTrue, True);
  ExpectAll(Data, kPrintFalse, False);
  ExpectAll(Data, kUpdateWithPrintDeviceTrue, True);
  ExpectAll(Data, kUpdateWithPrintDeviceFalse, False);
  ExpectAll(Data, kOverflowWithPrintDeviceTrue, True);
  ExpectAll(Data, kOverflowWithPrintDeviceFalse, False);
  { back to a window }
  Data.MediaType := 'screen';
  ExpectAll(Data, kOverflowWithScrollableDeviceTrue, True);
  ExpectAll(Data, kOverflowWithScrollableDeviceFalse, False);
  { paper of another kind, such as ink that changes slowly }
  Data.Update := TCSSValueID.kSlow;
  ExpectAll(Data, kUpdateWithSlowDeviceTrue, True);
  ExpectAll(Data, kUpdateWithSlowDeviceFalse, False);
  Data.Update := TCSSValueID.kFast;
  ExpectAll(Data, kUpdateWithFastDeviceTrue, True);
  ExpectAll(Data, kUpdateWithFastDeviceFalse, False);
  { a device without colors }
  Data.ColorBitsPerComponent := 0;
  Data.MonochromeBitsPerComponent := 8;
  ExpectAll(Data, kMonochromeTrue, True);
  ExpectAll(Data, kMonochromeFalse, False);
  Data := ScreenOf500;
  ExpectAll(Data, kFloatCastOverflowFalse, False);
end;

{ windows need not be whole numbers of pixels }
procedure MediaQueryEvaluatorTest_CachedFloatViewport;
var Data: TMediaValuesData;
begin
  Data := ScreenOf500;
  Data.ViewportWidth := 600.5;
  Data.ViewportHeight := 700.125;
  ExpectAll(Data, kFloatViewportTrue, True);
  ExpectAll(Data, kFloatViewportFalse, False);
  Data.ViewportWidth := 821;
  Data.ViewportHeight := 821;
  ExpectAll(Data, kFloatNonFriendlyViewportTrue, True);
end;

{ what the user has chosen in the system }
procedure MediaQueryEvaluatorTest_Preferences;
var Data: TMediaValuesData;
begin
  Data := ScreenOf500;
  ExpectAll(Data, kForcedcolorsNoneTrue, True);
  ExpectAll(Data, kForcedcolorsNoneFalse, False);
  Data.ForcedColors := True;
  ExpectAll(Data, kForcedcolorsActiveTrue, True);
  ExpectAll(Data, kForcedcolorsActiveFalse, False);
  ExpectAll(Data, kPreferscontrastNopreferenceTrue, True);
  ExpectAll(Data, kPreferscontrastNopreferenceFalse, False);
  Data.PreferredContrast := TCSSValueID.kMore;
  ExpectAll(Data, kPreferscontrastMoreTrue, True);
  ExpectAll(Data, kPreferscontrastMoreFalse, False);
  Data.PreferredContrast := TCSSValueID.kLess;
  ExpectAll(Data, kPreferscontrastLessTrue, True);
  ExpectAll(Data, kPreferscontrastLessFalse, False);
  Data.PreferredContrast := TCSSValueID.kCustom;
  ExpectAll(Data, kPreferscontrastCustomTrue, True);
  ExpectAll(Data, kPreferscontrastCustomFalse, False);
  ExpectAll(Data, kPrefersreducedtransparencyNopreferenceTrue, True);
  ExpectAll(Data, kPrefersreducedtransparencyNopreferenceFalse, False);
  Data.PrefersReducedTransparency := True;
  ExpectAll(Data, kPrefersreducedtransparencyReduceTrue, True);
  ExpectAll(Data, kPrefersreducedtransparencyReduceFalse, False);
  ExpectAll(Data, kScriptingNoneTrue, True);
  ExpectAll(Data, kScriptingNoneFalse, False);
  Data.Scripting := TCSSValueID.kInitialOnly;
  ExpectAll(Data, kScriptingInitialOnlyTrue, True);
  ExpectAll(Data, kScriptingInitialOnlyFalse, False);
  Data.Scripting := TCSSValueID.kEnabled;
  ExpectAll(Data, kScriptingEnabledTrue, True);
  ExpectAll(Data, kScriptingEnabledFalse, False);
end;

{ what the device itself can do }
procedure MediaQueryEvaluatorTest_Device;
var Data: TMediaValuesData;
begin
  Data := ScreenOf500;
  ExpectAll(Data, kSingleHorizontalViewportSegmentTrue, True);
  ExpectAll(Data, kSingleHorizontalViewportSegmentFalse, False);
  ExpectAll(Data, kSingleVerticalViewportSegmentTrue, True);
  ExpectAll(Data, kSingleVerticalViewportSegmentFalse, False);
  ExpectAll(Data, kDevicePostureNoneTrue, True);
  ExpectAll(Data, kDevicePostureNoneFalse, False);
  ExpectAll(Data, kDynamicRangeStandardTrue, True);
  ExpectAll(Data, kDynamicRangeStandardFalse, False);
  Data.SupportsHDR := True;
  ExpectAll(Data, kDynamicRangeHighTrue, True);
  ExpectAll(Data, kDynamicRangeHighFalse, False);
end;

{ with signs, also twice and also below 0 }
procedure MediaQueryEvaluatorTest_RangeValues;
const
  kTrue: array[0..8] of UnicodeString = (
    '(width < 600px)', '(width >= 500px)', '(400px < width < 600px)', '(600px > width >= 500px)', '(500px = width)',
    '(width > -5px)', '(-5px < width)', '(1 < color)', '(0 <= color-index)');
  kFalse: array[0..5] of UnicodeString = (
    '(width < 500px)', '(width > 500px)', '(400px < width < 500px)', '(500px > width)', '(width < -5px)',
    '(1 = monochrome)');
begin
  { a window of 500 }
  ExpectAll(ScreenOf500, kTrue, True);
  ExpectAll(ScreenOf500, kFalse, False);
end;

{ --- @container --- }

{ for boxes instead of windows }
procedure ContainerQueryParserTest_ParseQuery;
var
  Text: UnicodeString;
  Node: TConditionalExpNode;
begin
  for Text in kContainerQueries do
  begin
    Node := TContainerQueryParser.ParseCondition(Text);
    EXPECT_TRUE(Node <> nil, Text);
    { there is nothing to be asked }
    if Node = nil then Continue;
    EXPECT_TRUE(IsKnown(Node), Text);
    EXPECT_EQ(Text, Node.Serialize);
  end;
  for Text in kUnknownContainerQueries do
  begin
    Node := TContainerQueryParser.ParseCondition(Text);
    EXPECT_TRUE((Node <> nil) and not IsKnown(Node), Text);
  end;
  { letters written as numbers }
  EXPECT_EQ('(width)', TContainerQueryParser.ParseCondition('(\77 idth)').Serialize);
  EXPECT_EQ('(min-width: 100px)', TContainerQueryParser.ParseCondition('(min\2d width: 100px)').Serialize);
end;

procedure ContainerQueryParserTest_ParseFeatureQuery;
var
  Text: UnicodeString;
  Node: TConditionalExpNode;
begin
  for Text in kStateQueries do
  begin
    Node := TContainerQueryParser.ParseCondition(Text);
    EXPECT_TRUE(Node <> nil, Text);
    if Node = nil then Continue;
    EXPECT_TRUE(IsKnown(Node), Text);
    EXPECT_EQ(Text, Node.Serialize);
  end;
  for Text in kWrongStateQueries do
  begin
    Node := TContainerQueryParser.ParseCondition(Text);
    EXPECT_TRUE((Node <> nil) and not IsKnown(Node), Text);
  end;
end;

{ compares two values of variables }
procedure MediaQueryEvaluatorTest_EvalStyleRange;

  function Compare(A: Double; UnitA: TUnitType; Op: TMediaQueryOperator; B: Double; UnitB: TUnitType): Boolean;
  begin
    Result := EvalStyleRange(TCSSNumericLiteralValue.Create(A, UnitA), TCSSNumericLiteralValue.Create(B, UnitB),
      Op) = TKleeneValue.kTrue;
  end;

begin
  EXPECT_TRUE(Compare(1, TUnitType.kPixels, TMediaQueryOperator.kLt, 2, TUnitType.kPixels));
  EXPECT_FALSE(Compare(2, TUnitType.kPixels, TMediaQueryOperator.kLt, 2, TUnitType.kPixels));
  { 0 is 0 in every unit }
  EXPECT_TRUE(Compare(0, TUnitType.kNumber, TMediaQueryOperator.kLt, 2, TUnitType.kPixels));
  { other numbers without a unit cannot be compared with pixels }
  EXPECT_FALSE(Compare(1, TUnitType.kNumber, TMediaQueryOperator.kLt, 2, TUnitType.kPixels));
  EXPECT_FALSE(Compare(1, TUnitType.kPercentage, TMediaQueryOperator.kLt, 2, TUnitType.kPixels));
  EXPECT_TRUE(Compare(3, TUnitType.kDegrees, TMediaQueryOperator.kGe, 3, TUnitType.kDegrees));
end;

procedure RegisterTests;
begin
  TEST('MediaQuerySetTest', 'Basic', MediaQuerySetTest_Basic);
  TEST('MediaQuerySetTest', 'CSSMediaQueries4', MediaQuerySetTest_CSSMediaQueries4);
  TEST('MediaQuerySetTest', 'GeneralEnclosed', MediaQuerySetTest_GeneralEnclosed);
  TEST('MediaConditionParserTest', 'Basic', MediaConditionParserTest_Basic);
  TEST('MediaQueryEvaluatorTest', 'Cached', MediaQueryEvaluatorTest_Cached);
  TEST('MediaQueryEvaluatorTest', 'CachedFloatViewport', MediaQueryEvaluatorTest_CachedFloatViewport);
  TEST('MediaQueryEvaluatorTest', 'Preferences', MediaQueryEvaluatorTest_Preferences);
  TEST('MediaQueryEvaluatorTest', 'Device', MediaQueryEvaluatorTest_Device);
  TEST('MediaQueryEvaluatorTest', 'RangeValues', MediaQueryEvaluatorTest_RangeValues);
  TEST('ContainerQueryParserTest', 'ParseQuery', ContainerQueryParserTest_ParseQuery);
  TEST('ContainerQueryParserTest', 'ParseFeatureQuery', ContainerQueryParserTest_ParseFeatureQuery);
  TEST('MediaQueryEvaluatorTest', 'EvalStyleRange', MediaQueryEvaluatorTest_EvalStyleRange);
end;

end.
