{ outline_painter_unittest - after Chromium 150's third_party/blink/renderer/core/paint/outline_painter_test.cc, and
  tests of our own for the way around several rectangles, for round corners and for what has the focus. Copyright 2021
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit outline_painter_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, layout_test_page, blink.dom, blink.layout_object, blink.layout_unit,
  blink.length_functions, blink.outline_painter, gfx.geometry, skia.corner_path, skia.path, skia.region;

{ --- OutlinePainterTest }

{ how far the line around an element reaches out of it }
procedure FocusRingOutset;

  { how many pixels, at a zoom }
  procedure Check(const Zoom: UnicodeString; Extent: LongInt);
  begin
    LoadPage('<div id=target style="outline: auto; zoom: ' + Zoom + '"></div>');
    EXPECT_EQ(Extent, OutlineExtent(BoxOf('target').Style));
  end;

begin
  { the ring grows with the page }
  Check('1', 2);
  Check('4.75', 10);
  Check('10', 20);
end;

{ too large, so it stops at the largest length }
procedure HugeOutlineWidthOffset;
const
  kLargestLength = 33554431;
begin
  LoadPage('<div id=target style="outline: 900000000px solid black; outline-offset: 900000000px"></div>');
  EXPECT_EQ(kLargestLength * 2, OutlineExtent(BoxOf('target').Style));
end;

{ never less than one pixel }
procedure OutlineWidthLessThanOne;
begin
  LoadPage('<div id=target style="outline: 0.2px solid black"></div>');
  EXPECT_EQ(1, OutlineExtent(BoxOf('target').Style));
end;

{ --- SkBoundaryPath }

{ a way as text, so that it can be compared }
function PathToText(const Path: TSkPath): string;
var
  Iter: TSkPathIter;
begin
  Result := '';
  Iter := Path.Iter;
  while Iter.Next do
    case Iter.Verb of
      kSkMove: Result := Result + Format('M%g,%g ', [Iter.Points[0].X, Iter.Points[0].Y]);
      { a line, whose first point is the end of the one before }
      kSkLine: Result := Result + Format('L%g,%g ', [Iter.Points[1].X, Iter.Points[1].Y]);
      kSkQuad: Result := Result + Format('Q%g,%g,%g,%g ', [Iter.Points[1].X, Iter.Points[1].Y, Iter.Points[2].X,
        Iter.Points[2].Y]);
      kSkClose: Result := Result + 'Z ';
    end;
  Result := Trim(Result);
end;

{ around a single rectangle }
procedure OneRect;
begin
  EXPECT_EQ('M1,2 L4,2 L4,6 L1,6 Z', PathToText(SkBoundaryPath([TRect.Create(1, 2, 3, 4)])));
  { one inside, one beside, and one without a size }
  EXPECT_EQ('M1,2 L4,2 L4,6 L1,6 Z', PathToText(SkBoundaryPath([TRect.Create(1, 2, 2, 4),
    TRect.Create(2, 3, 1, 1), TRect.Create(3, 2, 1, 4), TRect.Create(100, 100, 0, 9)])));
  EXPECT_TRUE(SkBoundaryPath([TRect.Create(1, 2, 0, 0)]).IsEmpty, 'no way around nothing');
end;

{ as in Skia, the way begins where the first piece of the left side ends }
procedure RectsThatMeet;
begin
  { two lines of a text, of which the second one is shorter }
  EXPECT_EQ('M0,10 L0,0 L30,0 L30,10 L15,10 L15,20 L0,20 L0,10 Z',
    PathToText(SkBoundaryPath([TRect.Create(0, 0, 30, 10),
    TRect.Create(0, 10, 15, 10)])));
  { and two that do not touch }
  EXPECT_EQ('M0,20 L0,10 L15,10 L15,20 Z M20,10 L20,0 L30,0 L30,10 Z',
    PathToText(SkBoundaryPath([TRect.Create(20, 0, 10, 10), TRect.Create(0, 10, 15, 10)])));
end;

{ a hole goes round the other way }
procedure RectsAroundAHole;
begin
  EXPECT_EQ('M0,10 L0,0 L30,0 L30,30 L0,30 L0,10 Z M10,10 L10,20 L20,20 L20,10 Z', PathToText(SkBoundaryPath([
    TRect.Create(0, 0, 30, 10), TRect.Create(0, 20, 30, 10), TRect.Create(0, 0, 10, 30),
    TRect.Create(20, 0, 10, 30)])));
end;

{ --- SkRoundCorners }

{ the corners are cut off and made round }
procedure RoundsClosedPath;
begin
  EXPECT_EQ('M2,0 L8,0 Q10,0,10,2 L10,8 Q10,10,8,10 L2,10 Q0,10,0,8 L0,2 Q0,0,2,0 Z',
    PathToText(SkRoundCorners(SkBoundaryPath([TRect.Create(0, 0, 10, 10)]), 2)));
end;

{ --- what has the focus }

{ the element that a page wants to have the focus when it opens }
procedure FirstThatCanHasFocus;
begin
  LoadPage('<style>:focus { width: 7px } p:focus-within { width: 9px }</style>' +
    { one that is off, and one that cannot have it }
    '<button id=a autofocus disabled></button><div id=b autofocus></div>' +
    { one that is not to be seen }
    '<input id=c autofocus style="display: none"><p id=p><input id=d autofocus></p>' +
    '<input id=e autofocus>');
  EXPECT_TRUE(LayoutView.Document.FocusedElement = GetElementById('d'), 'the first one that is shown and enabled');
  EXPECT_TRUE(BoxOf('d').Style.OutlineStyleIsAuto, 'it has a ring');
  EXPECT_TRUE(not BoxOf('e').Style.OutlineStyleIsAuto, 'the next one has none');
  { the styles for it are there from the beginning }
  EXPECT_EQ(7, LayoutUnit(FloatValueForLength(BoxOf('d').Style.Width, 0)).ToInt);
  EXPECT_EQ(9, LayoutUnit(FloatValueForLength(BoxOf('p').Style.Width, 0)).ToInt);
end;

procedure RegisterTests;
begin
  TEST('OutlinePainterTest', 'FocusRingOutset', FocusRingOutset);
  TEST('OutlinePainterTest', 'HugeOutlineWidthOffset', HugeOutlineWidthOffset);
  TEST('OutlinePainterTest', 'OutlineWidthLessThanOne', OutlineWidthLessThanOne);
  TEST('SkBoundaryPath', 'OneRect', OneRect);
  TEST('SkBoundaryPath', 'RectsThatMeet', RectsThatMeet);
  TEST('SkBoundaryPath', 'RectsAroundAHole', RectsAroundAHole);
  TEST('SkRoundCorners', 'RoundsClosedPath', RoundsClosedPath);
  TEST('Autofocus', 'FirstThatCanHasFocus', FirstThatCanHasFocus);
end;

end.
