{ skia_aaclip_unittest - after Skia 530bf5f's tests/AAClipTest.cpp.
  Copyright (c) 2011 Google Inc. and the Skia authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.
  What is different here:
  - there are no regions, so the masks of rectangles are compared with the
    rectangles themselves, point by point }
unit skia_aaclip_unittest;

{$mode delphi}{$H+}
{$excessprecision off}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blaise.platform, base.rand_util, skia.rect, skia.matrix, skia.geometry, skia.rrect, skia.path,
  skia.scan_hair, skia.aaclip, skia.raster_clip;

{ the box of whole pixels around it }
function RoundOut(const Path: TSkPath): TSkIRect;
begin
  Result := Path.Bounds.RoundOut;
end;

{ is this point in the rectangle? }
function Within(const R: TSkIRect; X, Y: LongInt): Boolean;
begin
  Result := (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom);
end;

{ the mask should be no larger than what is drawn }
procedure ClipBoundsMatchExpectations;
var
  Clip: TSkAAClip;
  Path: TSkPath;
  B: TSkPathBuilder;
begin
  Path := TSkPath.MakeOval(TSkRect.MakeWH(40, 40));
  EXPECT_TRUE(Clip.SetPath(Path, RoundOut(Path), True));
  EXPECT_EQ(40, Clip.Bounds.Height);
  { a drop, which is lower than its points }
  B.MoveTo(0, 20);
  { bends towards points that it does not reach }
  B.CubicTo(40, 40, 40, 0, 0, 20);
  Path := B.Detach;
  EXPECT_DOUBLE_EQ(40, Path.Bounds.Height);
  EXPECT_TRUE(Clip.SetPath(Path, RoundOut(Path), True));
  EXPECT_EQ(12, Clip.Bounds.Height);
end;

{ empty, then a rectangle, and then empty again }
procedure BasicFunctionality;
var
  Clip: TSkAAClip;
  R: TSkIRect;
begin
  EXPECT_TRUE(Clip.IsEmpty);
  EXPECT_TRUE(Clip.Bounds.IsEmpty);
  Clip.Translate(10, 10);
  EXPECT_TRUE(Clip.IsEmpty);
  R := TSkIRect.MakeLTRB(10, 10, 40, 50);
  EXPECT_TRUE(Clip.SetRect(R));
  EXPECT_FALSE(Clip.IsEmpty);
  EXPECT_TRUE(Clip.Bounds = R);
  EXPECT_FALSE(Clip.SetEmpty);
  EXPECT_TRUE(Clip.IsEmpty);
  EXPECT_TRUE(Clip.Bounds.IsEmpty);
end;

{ small ones, also below 0, and some of them empty }
function RandomRect: TSkIRect;
const
  kSize = 10;
var
  X, Y: LongInt;
begin
  X := RandIntInclusive(-kSize + 1, kSize);
  Y := RandIntInclusive(-kSize + 1, kSize);
  Result := TSkIRect.MakeLTRB(X, Y, X + RandIntInclusive(0, kSize - 1), Y + RandIntInclusive(0, kSize - 1));
end;

{ cuts one with the other, or takes one out of the other, and looks at each
  point }
procedure RandomRects;
var
  A, B: TSkIRect;
  Clip, Other: TSkAAClip;
  Op: TSkClipOp;
  I, X, Y: LongInt;
  Expected, Any, Same: Boolean;
begin
  for I := 1 to 2000 do
  begin
    A := RandomRect;
    B := RandomRect;
    for Op := Low(TSkClipOp) to High(TSkClipOp) do
    begin
      Clip.SetRect(A);
      Other.SetRect(B);
      Any := False;
      Same := True;
      { it says whether something is left }
      EXPECT_TRUE(Clip.Op(Other, Op) = not Clip.IsEmpty);
      for Y := -10 to 20 do
        for X := -10 to 20 do
        begin
          { the point must be in the first one, and in or outside of the
            second }
          Expected := Within(A, X, Y) and (Within(B, X, Y) = (Op = kSkClipIntersect));
          Any := Any or Expected;
          { the box has to be as small as it can }
          if Within(Clip.Bounds, X, Y) then
            Same := Same and (Clip.AlphaAt(X, Y) = 255 * Ord(Expected))
          else
            Same := Same and not Expected;
        end;
      EXPECT_TRUE(Same);
      EXPECT_TRUE(Any = not Clip.IsEmpty);
    end;
  end;
end;

{ two rectangles with nothing between them }
procedure PathHasHole;
var
  Clip: TSkAAClip;
  B: TSkPathBuilder;
  Path: TSkPath;
  Smooth: Boolean;
  X, Y: LongInt;
begin
  B.AddRect(TSkRect.MakeXYWH(0, 0, 4, 2));
  B.AddRect(TSkRect.MakeXYWH(0, 4, 4, 2));
  Path := B.Detach;
  { with smooth edges and without }
  for Smooth := False to True do
  begin
    EXPECT_TRUE(Clip.SetPath(Path, RoundOut(Path), Smooth));
    EXPECT_TRUE(Clip.Bounds = TSkIRect.MakeLTRB(0, 0, 4, 6));
    for Y := 0 to 5 do
      for X := 0 to 3 do
        EXPECT_EQ(255 * Ord((Y < 2) or (Y > 3)), Clip.AlphaAt(X, Y));
  end;
end;

{ a part of a round rectangle that has straight sides only }
procedure RoundedRectBecomesRect;
var
  Clip: TSkAAClip;
  Path: TSkPath;
begin
  Path := TSkPath.MakeRRect(TSkRRect.MakeRectXY(TSkRect.MakeWH(100, 100), 5, 5));
  EXPECT_TRUE(Clip.SetPath(Path, RoundOut(Path), True));
  EXPECT_TRUE(Clip.Bounds = TSkIRect.MakeLTRB(0, 0, 100, 100));
  EXPECT_FALSE(Clip.IsRect);
  { no corner is left }
  EXPECT_TRUE(Clip.Op(TSkIRect.MakeLTRB(10, -10, 50, 90), kSkClipIntersect));
  EXPECT_TRUE(Clip.Bounds = TSkIRect.MakeLTRB(10, 0, 50, 90));
  EXPECT_TRUE(Clip.IsRect);
end;

{ almost whole pixels count as whole ones }
procedure NearlyIntegralRects;

  procedure Check(DX: Single; Changed: Boolean);
  var
    R: TSkIRect;
    Clip: TSkRasterClip;
    Side: LongInt;
  begin
    R := TSkIRect.MakeLTRB(0, 0, 10, 10);
    { once too far to the right, and once too far to the left }
    for Side := 0 to 1 do
    begin
      Clip := TSkRasterClip.Make(R);
      EXPECT_TRUE(Clip.Op(TSkRect.Make(R).MakeOffset(DX * (1 - 2 * Side), 0), TSkMatrix.Identity,
        kSkClipIntersect, True));
      EXPECT_TRUE((Clip.IsRect and (Clip.Bounds = R)) = not Changed);
    end;
  end;

begin
  Check(0, False);
  Check(1 / 1000, False);
  Check(1 / 100, False);
  Check(1 / 10, False);
  { but this is too much }
  Check(1 / 4, True);
  Check(1 / 3, True);
end;

{ these used to stop with an error, or to go beyond the numbers there are }
procedure StrangeSizes;
const
  kBig = $70000000;
var
  Clip: TSkAAClip;
  Raster: TSkRasterClip;
  R: TSkRect;
  Smooth: Boolean;
begin
  R := TSkRect.MakeLTRB(129.892181, 10.3999996, 130.892181, 20.3999996);
  EXPECT_TRUE(Clip.SetPath(TSkPath.MakeRect(R), R.RoundOut, True));
  Raster := TSkRasterClip.Make(TSkIRect.MakeLTRB(-25000, -25000, 25000, 25000));
  EXPECT_TRUE(Raster.Op(TSkPath.MakeOval(TSkRect.MakeWH(100, 100)), TSkMatrix.Identity, kSkClipIntersect, True));
  EXPECT_FALSE(Clip.SetRect(TSkIRect.MakeLTRB(-kBig, -kBig, kBig, kBig)));
  for Smooth := False to True do
    EXPECT_TRUE(Clip.SetPath(TSkPath.MakeRect(TSkRect.MakeLTRB(-1000, 10, MaxInt, 20)),
      TSkIRect.MakeLTRB(5, 5, 15, 15), Smooth));
end;

procedure RegisterTests;
begin
  TEST('SkiaAAClipTest', 'ClipBoundsMatchExpectations', ClipBoundsMatchExpectations);
  TEST('SkiaAAClipTest', 'BasicFunctionality', BasicFunctionality);
  TEST('SkiaAAClipTest', 'RandomRects', RandomRects);
  TEST('SkiaAAClipTest', 'PathHasHole', PathHasHole);
  TEST('SkiaAAClipTest', 'RoundedRectBecomesRect', RoundedRectBecomesRect);
  TEST('SkiaAAClipTest', 'NearlyIntegralRects', NearlyIntegralRects);
  TEST('SkiaAAClipTest', 'StrangeSizes', StrangeSizes);
end;

end.
