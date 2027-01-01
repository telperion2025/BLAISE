{ skia_region_unittest - regions, which are lists of rectangles here, and what is drawn within them. Copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. Skia's own tests/RegionTest.cpp is about a class that is not here. These
  compare with pictures in which each point is looked at by itself. }
unit skia_region_unittest;

{$mode delphi}{$H+}{$excessprecision off}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, base.rand_util, skia.aaclip, skia.canvas, skia.color, skia.paint, skia.path, skia.pixmap, skia.rect,
  skia.region, skia.rrect;

{ small enough to look at each point }
const
  kSize = 24;

type
  TPoints = array [0..kSize - 1, 0..kSize - 1] of Boolean;

{ some lie partly outside, and some are empty }
function RandomRect: TSkIRect;
begin
  Result := TSkIRect.MakeXYWH(RandIntInclusive(-3, kSize), RandIntInclusive(-3, kSize), RandIntInclusive(0, 14),
    RandIntInclusive(0, 14));
end;

{ is this point in the rectangle? }
function Within(const R: TSkIRect; X, Y: LongInt): Boolean;
begin
  Result := (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom);
end;

{ how often each point is in the region is once or never, and so it is in Points }
function IsSame(const Region: TSkIRects; const Points: TPoints): Boolean;
var
  X, Y, I, Times: LongInt;
begin
  for Y := 0 to kSize - 1 do
    for X := 0 to kSize - 1 do
    begin
      Times := 0;
      for I := 0 to High(Region) do
        Inc(Times, Ord(Within(Region[I], X, Y)));
      if Times <> Ord(Points[Y, X]) then
        Exit(False);
    end;
  Result := True;
end;

{ from top to bottom in bands, each from left to right, that are as high and as wide as they can be. There is one way
  only to do that }
function IsInOrder(const Region: TSkIRects): Boolean;
var
  I, First, Before, K: LongInt;
  Same: Boolean;
begin
  First := 0;
  Before := -1;
  for I := 0 to High(Region) do
  begin
    { nothing empty may be left in it }
    if Region[I].IsEmpty then
      Exit(False);
    if I = 0 then
      Continue;
    { the next one in the same band }
    if Region[I].Top = Region[I - 1].Top then
    begin
      if (Region[I].Bottom <> Region[I - 1].Bottom) or (Region[I].Left <= Region[I - 1].Right) then
        Exit(False);
    end
    else
    begin
      if Region[I].Top < Region[I - 1].Bottom then
        Exit(False);
      { a new band begins }
      Before := First;
      First := I;
    end;
    if (Before >= 0) and ((I = High(Region)) or (Region[I + 1].Top <> Region[I].Top)) and
      (Region[Before].Bottom = Region[First].Top) and (First - Before = I - First + 1) then
    begin
      { two bands that are the same should have been one }
      Same := True;
      for K := 0 to I - First do
        Same := Same and (Region[Before + K].Left = Region[First + K].Left) and
          (Region[Before + K].Right = Region[First + K].Right);
      if Same then
        Exit(False);
    end;
  end;
  Result := True;
end;

{ takes rectangles out at random, or keeps only what is in them }
procedure WithoutAndWithin;
var
  Region: TSkIRects;
  Points: TPoints;
  R: TSkIRect;
  I, Step, X, Y: LongInt;
  IsHole: Boolean;
begin
  for I := 1 to 300 do
  begin
    SetLength(Region, 1);
    Region[0] := TSkIRect.MakeWH(kSize, kSize);
    { at first all points are in it }
    for Y := 0 to kSize - 1 do
      for X := 0 to kSize - 1 do
        Points[Y, X] := True;
    for Step := 1 to 6 do
    begin
      R := RandomRect;
      IsHole := RandIntInclusive(0, 4) > 0;
      if IsHole then
        Region := SkRegionWithout(Region, R)
      else
        Region := SkRegionWithin(Region, R);
      for Y := 0 to kSize - 1 do
        for X := 0 to kSize - 1 do
          Points[Y, X] := Points[Y, X] and (Within(R, X, Y) <> IsHole);
      { the right points, and in the right order }
      EXPECT_TRUE(IsSame(Region, Points));
      EXPECT_TRUE(IsInOrder(Region));
    end;
  end;
end;

{ --- drawing with a clip that has holes }

const
  kSmoothRect = 1;

{ each kind of shape, with smooth edges and without }
procedure DrawShape(Canvas: TSkCanvas; Kind: LongInt; const R: TSkRect);
var
  Paint: TSkPaint;
begin
  Paint.Color := TSkColor4f.FromSkColor($FF3060C0);
  Paint.AntiAlias := Kind <> 0;
  case Kind of
    0, kSmoothRect: Canvas.DrawRect(R, Paint);
    2: Canvas.DrawOval(R, Paint);
    3: Canvas.DrawRRect(TSkRRect.MakeRectXY(R, 3, 4), Paint);
  else
    Paint.Color := TSkColor4f.FromSkColor($803060C0);
    Canvas.DrawOval(R, Paint);
  end;
end;

{ what is in the holes stays as it is, and beside them it is as without them. A rectangle with smooth edges is drawn
  anew for each part of the clip, and Skia takes a little less for a row of pixels if that is all there is of it. Curves
  are cut at the edges of the clip, which moves them a little: so the picture without holes has a clip as large }
procedure DrawWithHoles;
var
  All, Cut: TSkBitmap;
  Canvas: TSkCanvas;
  Holes: array [0..2] of TSkIRect;
  Region: TSkIRects;
  Bounds: TSkIRect;
  R: TSkRect;
  I, K, X, Y: LongInt;
  Expected, Actual: LongWord;
  Same: Boolean;
begin
  for I := 0 to 199 do
  begin
    R := TSkRect.MakeXYWH(RandFloat * 10 - 2, RandFloat * 10 - 2, 1 + RandFloat * 20, 1 + RandFloat * 20);
    SetLength(Region, 1);
    Region[0] := TSkIRect.MakeWH(kSize, kSize);
    { the picture with holes }
    Cut.Allocate(kSize, kSize);
    Canvas := TSkCanvas.Create(Cut.Pixmap);
    for K := 0 to High(Holes) do
    begin
      Holes[K] := RandomRect;
      Region := SkRegionWithout(Region, Holes[K]);
      Canvas.ClipRect(TSkRect.Make(Holes[K]), False, kSkClipDifference);
    end;
    DrawShape(Canvas, I mod 5, R);
    Canvas.Free;
    Bounds := Region[0];
    for K := 1 to High(Region) do
      Bounds.Join(Region[K]);
    { the picture without them, for comparing }
    All.Allocate(kSize, kSize);
    Canvas := TSkCanvas.Create(All.Pixmap);
    Canvas.ClipRect(TSkRect.Make(Bounds), False);
    DrawShape(Canvas, I mod 5, R);
    Canvas.Free;
    Same := True;
    for Y := 0 to kSize - 1 do
      for X := 0 to kSize - 1 do
      begin
        Expected := All.Pixmap.Addr32(X, Y)^;
        for K := 0 to High(Holes) do
          if Within(Holes[K], X, Y) then
            Expected := 0;
        Actual := Cut.Pixmap.Addr32(X, Y)^;
        if I mod 5 = kSmoothRect then
          Same := Same and (LongInt(Expected shr 24) - LongInt(Actual shr 24) in [0, 1])
        else
          Same := Same and (Actual = Expected);
      end;
    EXPECT_TRUE(Same);
  end;
end;

{ a layer that is not to be seen leaves no trace, also not the least one }
procedure InvisibleLayer;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Alpha: LongInt;
begin
  for Alpha := 0 to 1 do
  begin
    Bitmap.Allocate(kSize, kSize);
    Canvas := TSkCanvas.Create(Bitmap.Pixmap);
    Canvas.SaveLayer(nil, Alpha);
    DrawShape(Canvas, 0, TSkRect.MakeXYWH(2, 2, 10, 10));
    Canvas.Restore;
    EXPECT_EQ(Alpha = 1, Bitmap.Pixmap.Addr32(5, 5)^ <> 0);
    { and what comes after it is there again }
    DrawShape(Canvas, 0, TSkRect.MakeXYWH(2, 14, 10, 8));
    EXPECT_TRUE(Bitmap.Pixmap.Addr32(5, 18)^ <> 0);
    Canvas.Free;
  end;
end;

procedure RegisterTests;
begin
  TEST('SkiaRegionTest', 'InvisibleLayer', InvisibleLayer);
  TEST('SkiaRegionTest', 'WithoutAndWithin', WithoutAndWithin);
  TEST('SkiaRegionTest', 'DrawWithHoles', DrawWithHoles);
end;

end.
