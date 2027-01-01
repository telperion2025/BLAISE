{ html_srcset_parser_unittest - after Chromium 150's
  third_party/blink/renderer/core/html/parser/html_srcset_parser_test.cc and
  core/css/parser/sizes_attribute_parser_test.cc. Copyright 2013-2025 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  Left out are the tests of features that are switched off, and of sizes="auto" for pictures that are loaded late. }
unit html_srcset_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blink.css_parser_context, blink.css_parser_mode, blink.media_values,
  blink.media_query_evaluator, blink.html_srcset_parser, blink.sizes_attribute_parser, url.gurl;

{ an empty Src is one that is there }
procedure Check(const DevicePixelRatio, SourceSize: Single; const Src, Srcset, Url: UnicodeString;
  const Density: Single; ResourceWidth: LongInt);
var
  Candidate: TImageCandidate;
begin
  Candidate := BestFitSourceForImageAttributes(DevicePixelRatio, SourceSize, Src, Srcset, True);
  EXPECT_EQ(Url, Candidate.Url);
  EXPECT_EQ(ResourceWidth, Candidate.ResourceWidth);
  EXPECT_TRUE(Density = Candidate.Density);
end;

{ the pictures come with a density as 2x, or with a width as 400w }
procedure Basic;
begin
  { with a width the density follows from the place that the picture gets }
  Check(2.0, 0.5, '', 'data:,a 1w, data:,b 2x', 'data:,a', 2.0, 1);
  Check(2.0, 1.0, '', 'data:,a 2w, data:,b 2x', 'data:,a', 2.0, 2);
  Check(2.0, -1.0, '', '1x.gif 1x, 2x.gif 2x', '2x.gif', 2.0, -1);
  { a letter that means nothing makes this one wrong }
  Check(2.0, -1.0, '', '1x.gif 1q, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', '1x.gif 1q, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', '1x.gif 1x 100h, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', '1x.gif 1x 100w, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', '1x.gif 1x 100h 100w, 2x.gif 2x', '2x.gif', 2.0, -1);
  { less than nothing is wrong too }
  Check(2.0, -1.0, '', '1x.gif 1x, 2x.gif -2x', '1x.gif', 1.0, -1);
  { but 0 is allowed }
  Check(2.0, -1.0, '', '0x.gif 0x', '0x.gif', 0.0, -1);
  Check(2.0, -1.0, '', '0x.gif -0x', '0x.gif', 0.0, -1);
  Check(2.0, -1.0, '', 'neg.gif -2x', '', 1.0, -1);
  Check(2.0, -1.0, '', '1x.gif 1x, 2x.gif 2q', '1x.gif', 1.0, -1);
  Check(2.0, -1.0, '', '1x.gif, 2x.gif 2q', '1x.gif', 1.0, -1);
  Check(2.0, -1.0, '', '1x.gif  , 2x.gif 2q', '1x.gif', 1.0, -1);
  { src is only an address, however it looks }
  Check(2.0, -1.0, '1x.gif 1x, 2x.gif 2x', '1x.gif 1x, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '1x.gif 1x, 2x.gif 2x', '1x.gif 1x, 2x.gif 2x', '1x.gif', 1.0, -1);
  Check(1.0, -1.0, '1x.gif 1x, 2x.gif 2x', '', '1x.gif 1x, 2x.gif 2x', 1.0, -1);
  Check(2.0, -1.0, 'src.gif', '1x.gif 1x, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, 'src.gif', '1x.gif 1x, 2x.gif 2x', '1x.gif', 1.0, -1);
  { src counts as 1x }
  Check(1.0, -1.0, 'src.gif', '2x.gif 2x', 'src.gif', 1.0, -1);
  Check(2.0, -1.0, 'src.gif', '2x.gif 2x', '2x.gif', 2.0, -1);
  Check(2.0, -1.0, 'src.gif', '2x.gif 2px', 'src.gif', 1.0, -1);
  Check(2.0, -1.0, 'src.gif', '2x.gif 2ex', 'src.gif', 1.0, -1);
  { a number may have an exponent, but no plus sign }
  Check(10.0, -1.0, 'src.gif', '2x.gif 2e1x', '2x.gif', 20.0, -1);
  Check(2.0, -1.0, 'src.gif', '2x.gif 2e1x', '2x.gif', 20.0, -1);
  Check(2.0, -1.0, 'src.gif', '2x.gif +2x', 'src.gif', 1.0, -1);
  { the next larger one, if there is no exact one }
  Check(1.5, -1.0, 'src.gif', '2x.gif 2x', '2x.gif', 2.0, -1);
  Check(2.5, -1.0, 'src.gif', '2x.gif 2x', '2x.gif', 2.0, -1);
  Check(2.5, -1.0, 'src.gif', '2x.gif 2x, 3x.gif 3x', '3x.gif', 3.0, -1);
  { commas may be part of an address, so the spaces decide }
  Check(2.0, -1.0, '', '1x,,  ,   x    ,2x  ', '1x', 1.0, -1);
  Check(2.0, -1.0, '', ',,1x,,  ,   x    ,2x  ', '1x', 1.0, -1);
  Check(2.0, -1.0, '', ',,1x,,', '1x', 1.0, -1);
  Check(2.0, -1.0, '', ',1x,', '1x', 1.0, -1);
  { an address with the whole picture in it }
  Check(2.0, -1.0, '', 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUg 1x, 2x.gif 2x', '2x.gif', 2.0, -1);
  { the comma in it must not end it }
  Check(2.0, -1.0, '',
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUg 2x, 1x.gif 1x',
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUg', 2.0, -1);
  Check(2.0, -1.0, '',
    { many mistakes, and a few good ones among them }
    '1x,,  ,   x    ,2x  , 1x.gif, 3x, 4x.gif 4x 100z, 5x.gif 5, dx.gif dx, 2x.gif   2x ,',
    '2x.gif', 2.0, -1);
  Check(4.0, -1.0, '',
    '1x,,  ,   x    ,2x  , 1x.gif, 3x, 4x.gif 4x 100h, 5x.gif 5, dx.gif dx, 2x.gif   2x ,',
    '2x.gif', 2.0, -1);
  Check(4.0, -1.0, '',
    '1x,,  ,   x    ,2x  , 1x.gif, 3x, 4x.gif 4x 100z, 5x.gif 5, dx.gif dx, 2x.gif   2x ,',
    '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '',
    '1x,,  ,   x    ,2x  , 1x.gif, 3x, 4x.gif 4x 100z, 5x.gif 5, dx.gif dx, 2x.gif   2x ,',
    '1x', 1.0, -1);
  Check(5.0, -1.0, '',
    '1x,,  ,   x    ,2x  , 1x.gif, 3x, 4x.gif 4x 100z, 5x.gif 5, dx.gif dx, 2x.gif   2x ,',
    '2x.gif', 2.0, -1);
  Check(2.0, -1.0, '',
    '1x.gif 1x, data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSI' +
    'xMDAiIGhlaWdodD0iMTAwIj4KCTxyZWN0IHdpZHRoPSIxMDAiIGhlaWdodD0iMTAwIiBmaWxsPSJncmVlbiIvPgo8L3N2Zz4K 2x',
    'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIxMDAiIGhlaW' +
    'dodD0iMTAwIj4KCTxyZWN0IHdpZHRoPSIxMDAiIGhlaWdodD0iMTAwIiBmaWxsPSJncmVlbiIvPgo8L3N2Zz4K', 2.0, -1);
  Check(2.0, -1.0, '1x.gif',
    'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIxMDAiIGhlaW' +
    'dodD0iMTAwIj4KCTxyZWN0IHdpZHRoPSIxMDAiIGhlaWdodD0iMTAwIiBmaWxsPSJncmVlbiIvPgo8L3N2Zz4K 2x',
    'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIxMDAiIGhlaW' +
    'dodD0iMTAwIj4KCTxyZWN0IHdpZHRoPSIxMDAiIGhlaWdodD0iMTAwIiBmaWxsPSJncmVlbiIvPgo8L3N2Zz4K', 2.0, -1);
  { the same file twice, with another part of it }
  Check(2.0, -1.0, '1x.svg#red', '1x.svg#green 2x', '1x.svg#green', 2.0, -1);
  Check(2.0, -1.0, '', '1x.svg#red 1x, 1x.svg#green 2x', '1x.svg#green', 2.0, -1);
  { with widths: the smallest one that is wide enough }
  Check(1.0, 400.0, '', '400.gif 400w, 6000.gif 6000w', '400.gif', 1.0, 400);
  Check(1.0, 400.0, '', '400.gif 400pw, 6000.gif 6000w', '6000.gif', 15.0, 6000);
  Check(1.0, 400.0, 'fallback.gif', '400.gif 400pw', 'fallback.gif', 1.0, -1);
  Check(1.0, 400.0, 'fallback.gif', '400.gif +400w', 'fallback.gif', 1.0, -1);
  Check(1.0, 400.0, '', '400.gif 400w 400h, 6000.gif 6000w', '400.gif', 1.0, 400);
  Check(4.0, 400.0, '', '400.gif 400w, 6000.gif 6000w', '6000.gif', 15.0, 6000);
  Check(3.8, 400.0, '', '400.gif 400w, 6000.gif 6000w', '6000.gif', 15.0, 6000);
  { the only one there is, although it is not wide enough }
  Check(0.9, 800.0, 'src.gif', '400.gif 400w', '400.gif', 0.5, 400);
  Check(0.9, 800.0, 'src.gif', '1x.gif 1x, 400.gif 400w', '1x.gif', 1.0, -1);
  Check(0.9, 800.0, 'src.gif', '1x.gif 0.6x, 400.gif 400w', '1x.gif', 0.6, -1);
  Check(0.9, 800.0, 'src.gif', '1x.gif 1x, 400.gif 720w', '400.gif', 0.9, 720);
  Check(0.9, 800.0, 'src.gif', '1x.gif 1x, 400.gif 719w', '1x.gif', 1.0, -1);
  Check(2.0, 800.0, 'src.gif', '400.gif 400w', '400.gif', 0.5, 400);
  Check(1.0, 400.0, 'src.gif', '800.gif 800w', '800.gif', 2.0, 800);
  { a picture without any width cannot be }
  Check(1.0, 400.0, 'src.gif', '0.gif 0w, 800.gif 800w', '800.gif', 2.0, 800);
  Check(1.0, 400.0, 'src.gif', '0.gif 0w, 2x.gif 2x', 'src.gif', 1.0, -1);
  Check(1.0, 400.0, 'src.gif', '800.gif 2x, 1600.gif 1600w', '800.gif', 2.0, -1);
  Check(1.0, 400.0, '', '400.gif 400w, 2x.gif 2x', '400.gif', 1.0, 400);
  Check(2.0, 400.0, '', '400.gif 400w, 2x.gif 2x', '2x.gif', 2.0, -1);
  { no place at all makes the density infinite }
  Check(1.0, 0.0, '', '400.gif 400w, 6000.gif 6000w', '400.gif', Infinity, 400);
  Check(2.0, -1.0, '', ', 1x.gif 1x, 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', ',1x.gif 1x, 2x.gif 2x', '1x.gif', 1.0, -1);
  Check(1.0, -1.0, '', ',1x.gif 1.x , 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.2, -1.0, '', ',1x.gif 1x, 1.4x.gif 1.4x, 2x.gif 2x', '1.4x.gif', 1.4, -1);
  Check(1.0, -1.0, '', 'inf.gif 0.00000000001x', 'inf.gif', 1e-11, -1);
  { commas within brackets do not count }
  Check(1.0, -1.0, '', 'data:,a ( , data:,b 1x, ), data:,c', 'data:,c', 1.0, -1);
  Check(1.0, 1.0, '', 'data:,a 1w 1h', 'data:,a', 1.0, 1);
  { a word that is not known yet makes this one wrong }
  Check(1.0, -1.0, '', ',1x.gif 1x future-descriptor(3x, 4h, whatever), 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(2.0, -1.0, '', ',1x.gif 1x future-descriptor(3x, 4h, whatever), 2x.gif 2x', '2x.gif', 2.0, -1);
  Check(1.0, -1.0, '', 'data:,a 1 w', '', 1.0, -1);
  Check(1.0, -1.0, '', 'data:,a 1  w', '', 1.0, -1);
  Check(1.0, -1.0, '', 'data:,a +1x', '', 1.0, -1);
  Check(1.0, -1.0, '', 'data:,a   +1x', '', 1.0, -1);
  Check(1.0, -1.0, '', 'data:,a 1.0x', 'data:,a', 1.0, -1);
  Check(1.0, -1.0, '', '1%20and%202.gif 1x', '1%20and%202.gif', 1.0, -1);
  Check(1.0, 700.0, '', 'data:,a 0.5x, data:,b 1400w', 'data:,b', 2.0, 1400);
end;

{ --- sizes_attribute_parser_test --- }

{ the width that a picture will have in a window, as sizes says it }
procedure CheckSize(const Width: Double; const Sizes: UnicodeString; const Expected: Single);
var
  Data: TMediaValuesData;
  Values: TMediaValues;
  Evaluator: TMediaQueryEvaluator;
begin
  Data := TMediaValuesData.Create(500, 600);
  { a window of this width, and 600 high }
  Data.ViewportWidth := Width;
  Data.DeviceHeight := 500;
  Values := TMediaValues.Create(Data);
  Evaluator := TMediaQueryEvaluator.Create(Values);
  EXPECT_DOUBLE_EQ(Double(Expected), Double(SizeOfSizesAttribute(Sizes,
    TCSSParserContext.Create(kHTMLStandardMode, True, Default(TGURL)), Evaluator)));
  Evaluator.Free;
  Values.Free;
end;

{ conditions, each with a width, and at the end a width for all other cases }
procedure SizesBasic;
begin
  CheckSize(500, 'screen', 500);
  CheckSize(500, '(min-width:500px)', 500);
  { the condition is true }
  CheckSize(500, '(min-width:500px) 200px', 200);
  CheckSize(500, '(min-width:500px) 50vw', 250);
  CheckSize(500, '(min-width:500px) 200px, 400px', 200);
  { without a condition it is taken at once }
  CheckSize(500, '400px, (min-width:500px) 200px', 400);
  CheckSize(500, '40vw, (min-width:500px) 201px', 200);
  CheckSize(500, '(min-width:500px) 201px, 40vw', 201);
  CheckSize(500, '(min-width:5000px) 40vw, 201px', 201);
  CheckSize(500, '(min-width:500px) calc(201px), calc(40vw)', 201);
  CheckSize(500, '(min-width:5000px) calc(40vw), calc(201px)', 201);
  { not true, so the last one }
  CheckSize(500, '(min-width:5000px) 200px, 400px', 400);
  CheckSize(500, '(blalbadfsdf) 200px, 400px', 400);
  CheckSize(500, '0', 0);
  CheckSize(500, '-0', 0);
  { a number without a unit is wrong, and then it is the whole width }
  CheckSize(500, '1', 500);
  CheckSize(500, '300px, 400px', 300);
  CheckSize(500, '(min-width:5000px) 200px, (min-width:500px) 400px', 400);
  CheckSize(500, '', 500);
  CheckSize(500, '  ', 500);
  CheckSize(500, '  300px', 300);
  CheckSize(500, '300px  ', 300);
  CheckSize(500, '  (min-width:500px)  300px', 300);
  { less than nothing is wrong, and the next one counts }
  CheckSize(500, '-100px, 200px', 200);
  CheckSize(500, '-50vw, 20vw', 100);
  CheckSize(500, '50asdf, 200px', 200);
  CheckSize(500, 'asdf, 200px', 200);
  CheckSize(500, '(max-width: 3000px) 200w, 400w', 500);
  CheckSize(500, ',, ,  ,200px', 200);
  CheckSize(500, '50vw', 250);
  { parts of the height and of the smaller or larger side }
  CheckSize(500, '50vh', 300);
  CheckSize(500, '50vmin', 250);
  CheckSize(500, '50vmax', 300);
  { em is what the browser has set }
  CheckSize(500, '5em', 80);
  CheckSize(500, '5rem', 80);
  { calculations }
  CheckSize(500, 'calc(40vw*2)', 400);
  CheckSize(500, '(min-width:5000px) calc(5000px/10), (min-width:500px) calc(1200px/3)', 400);
  CheckSize(500, '(min-width:500px) calc(1200/3)', 500);
  { dividing by nothing }
  CheckSize(500, '(min-width:500px) calc(1200px/(0px*14))', 500);
  CheckSize(500, '(max-width: 3000px) 200px, 400px', 200);
  CheckSize(500, '(max-width: 3000px) 20em, 40em', 320);
  CheckSize(500, '(max-width: 3000px) 0, 40em', 0);
  CheckSize(500, '(max-width: 3000px) 0px, 40em', 0);
  CheckSize(500, '(max-width: 3000px) 50vw, 40em', 250);
  CheckSize(500, '(max-width: 3000px) 50px, 40vw', 50);
  { brackets that are never closed take all the rest with them }
  CheckSize(500, '((),1px', 500);
  CheckSize(500, '{{},1px', 500);
  CheckSize(500, '[[],1px', 500);
  CheckSize(500, 'x(x(),1px', 500);
  CheckSize(500, '(max-width: 3000px) 50.5px, 40vw', 50.5);
  { a condition that is not known is neither true nor false }
  CheckSize(500, 'not (blabla) 50px, 40vw', 200);
  CheckSize(500, 'not (max-width: 100px) 50px, 40vw', 50);
end;

{ the same in a window whose width is no whole number }
procedure SizesFloatViewportWidth;
begin
  CheckSize(500.5, 'screen', 500.5);
  CheckSize(500.5, '(min-width:500px)', 500.5);
  CheckSize(500.5, '(min-width:500px) 200px', 200);
  CheckSize(500.5, '(min-width:500px) 50vw', 250.25);
  CheckSize(500.5, '(min-width:500px) 200px, 400px', 200);
  CheckSize(500.5, '400px, (min-width:500px) 200px', 400);
  CheckSize(500.5, '40vw, (min-width:500px) 201px', 200.2);
  CheckSize(500.5, '(min-width:500px) 201px, 40vw', 201);
  CheckSize(500.5, '(min-width:5000px) 40vw, 201px', 201);
  CheckSize(500.5, '(min-width:500px) calc(201px), calc(40vw)', 201);
  CheckSize(500.5, '(min-width:5000px) calc(40vw), calc(201px)', 201);
  CheckSize(500.5, '(min-width:5000px) 200px, 400px', 400);
  CheckSize(500.5, '(blalbadfsdf) 200px, 400px', 400);
  CheckSize(500.5, '0', 0);
  CheckSize(500.5, '-0', 0);
  CheckSize(500.5, '1', 500.5);
  CheckSize(500.5, '300px, 400px', 300);
  CheckSize(500.5, '(min-width:5000px) 200px, (min-width:500px) 400px', 400);
  CheckSize(500.5, '', 500.5);
  CheckSize(500.5, '  ', 500.5);
  CheckSize(500.5, '  300px', 300);
  CheckSize(500.5, '300px  ', 300);
  CheckSize(500.5, '  (min-width:500px)  300px', 300);
  CheckSize(500.5, '-100px, 200px', 200);
  CheckSize(500.5, '-50vw, 20vw', 100.1);
  CheckSize(500.5, '50asdf, 200px', 200);
  CheckSize(500.5, 'asdf, 200px', 200);
  CheckSize(500.5, '(max-width: 3000px) 200w, 400w', 500.5);
  CheckSize(500.5, ',, ,  ,200px', 200);
  CheckSize(500.5, '50vw', 250.25);
  CheckSize(500.5, '50vh', 300);
  CheckSize(500.5, '50vmin', 250.25);
  CheckSize(500.5, '50vmax', 300);
  CheckSize(500.5, '5em', 80);
  CheckSize(500.5, '5rem', 80);
  CheckSize(500.5, 'calc(40vw*2)', 400.4);
  CheckSize(500.5, '(min-width:5000px) calc(5000px/10), (min-width:500px) calc(1200px/3)', 400);
  CheckSize(500.5, '(min-width:500px) calc(1200/3)', 500.5);
  CheckSize(500.5, '(min-width:500px) calc(1200px/(0px*14))', 500.5);
  CheckSize(500.5, '(max-width: 3000px) 200px, 400px', 200);
  CheckSize(500.5, '(max-width: 3000px) 20em, 40em', 320);
  CheckSize(500.5, '(max-width: 3000px) 0, 40em', 0);
  CheckSize(500.5, '(max-width: 3000px) 0px, 40em', 0);
  CheckSize(500.5, '(max-width: 3000px) 50vw, 40em', 250.25);
  CheckSize(500.5, '(max-width: 3000px) 50px, 40vw', 50);
  CheckSize(500.5, '((),1px', 500.5);
  CheckSize(500.5, '{{},1px', 500.5);
  CheckSize(500.5, '[[],1px', 500.5);
  CheckSize(500.5, 'x(x(),1px', 500.5);
  CheckSize(500.5, '(max-width: 3000px) 50.5px, 40vw', 50.5);
  CheckSize(500.5, 'not (blabla) 50px, 40vw', 200.2);
  CheckSize(500.5, 'not (max-width: 100px) 50px, 40vw', 50);
end;

procedure RegisterTests;
begin
  TEST('HTMLSrcsetParserTest', 'Basic', Basic);
  TEST('SizesAttributeParserTest', 'Basic', SizesBasic);
  TEST('SizesAttributeParserTest', 'FloatViewportWidth', SizesFloatViewportWidth);
end;

end.
