{ rect_unittest - after Chromium 150's ui/gfx/geometry/rect_unittest.cc and rect_f_unittest.cc. Copyright 2012 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  Here only: MaximumCoveredRect. }
unit rect_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, gfx.geometry;

type
  TNumbers = array [0..3] of LongInt;

const
  { what is asked for, and the two rectangles. In this order: they have the same place and width and meet or touch, or
    don't; the same for height; one grows by the other; and in all other cases it is the larger one }
  kCovered: array [0..10, 0..2] of TNumbers = (
    ((10, 20, 30, 60), (10, 20, 30, 40), (10, 30, 30, 50)),
    ((10, 20, 30, 90), (10, 20, 30, 40), (10, 60, 30, 50)),
    ((10, 61, 30, 50), (10, 20, 30, 40), (10, 61, 30, 50)),
    ((10, 20, 60, 40), (10, 20, 30, 40), (30, 20, 40, 40)),
    ((10, 20, 70, 40), (10, 20, 30, 40), (40, 20, 40, 40)),
    ((41, 20, 40, 40), (10, 20, 30, 40), (41, 20, 40, 40)),
    ((0, 0, 9, 19), (0, 0, 10, 10), (0, 9, 9, 10)),
    ((0, 0, 19, 9), (0, 0, 10, 10), (9, 0, 10, 9)),
    ((20, 30, 40, 50), (10, 20, 30, 40), (20, 30, 40, 50)),
    ((10, 20, 40, 50), (10, 20, 40, 50), (20, 30, 30, 40)),
    ((10, 20, 40, 50), (10, 20, 40, 50), (20, 30, 40, 50)));

{ a rectangle that is surely covered by the two together, and as large as possible }
procedure MaximumCoveredRectOfInts;

  function R(const N: TNumbers): TRect;
  begin
    Result := TRect.Create(N[0], N[1], N[2], N[3]);
  end;

var
  I: LongInt;
begin
  for I := 0 to High(kCovered) do
    EXPECT_TRUE(R(kCovered[I, 0]) = MaximumCoveredRect(R(kCovered[I, 1]), R(kCovered[I, 2])));
end;

{ the same with parts of pixels }
procedure MaximumCoveredRectOfFloats;

  function R(const N: TNumbers): TRectF;
  begin
    Result := TRectF.Create(N[0], N[1], N[2], N[3]);
  end;

var
  I: LongInt;
begin
  for I := 0 to High(kCovered) do
    EXPECT_TRUE(R(kCovered[I, 0]) = MaximumCoveredRect(R(kCovered[I, 1]), R(kCovered[I, 2])));
end;

procedure RegisterTests;
begin
  TEST('RectTest', 'MaximumCoveredRect', MaximumCoveredRectOfInts);
  TEST('RectFTest', 'MaximumCoveredRect', MaximumCoveredRectOfFloats);
end;

end.
