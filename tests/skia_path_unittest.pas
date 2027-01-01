{ skia_path_unittest - after Skia 530bf5f's tests/PathTest.cpp, PathMeasureTest.cpp,
  DashPathEffectTest.cpp and GeometryTest.cpp.
  Copyright (c) 2013 Google Inc. and the Skia authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.
  What is different here:
  - of the tests of paths, those of convexity, rectangles and bounds; how paths
    are filled is what skia_shapes_unittest looks at
  - of the measures, contour_measure_verbs is left out: nothing asks for the verbs
  - of the geometry, those of functions that Chromium's drawing doesn't call are
    left out (classifying cubics, comparing two ways to compute the same) }
unit skia_path_unittest;

{$mode delphi}{$H+}
{$excessprecision off}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blaise.platform, skia.rect, skia.matrix, skia.geometry, skia.rrect, skia.path,
  skia.path_measure, skia.stroke, skia.dash, skia.paint, skia.draw;

const
  { how exact the results must be }
  kNear = 1 / 4096;

type
  TPoints = array of TSkPoint;

function P(X, Y: Single): TSkPoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

{ numbers with a point are seldom exactly the same }
procedure ExpectNear(A, B: Single; Tolerance: Single = kNear);
begin
  EXPECT_TRUE(Abs(A - B) <= Tolerance);
end;

{ the numbers and letters of SVG, all of them with spaces between }
function PathOf(const S: AnsiString): TSkPath;
var
  B: TSkPathBuilder;
  V: array[0..5] of Single;
  At, I, Error: LongInt;

  { up to the next space }
  function Word: AnsiString;
  var
    Start: LongInt;
  begin
    Start := At;
    while (At <= Length(S)) and (S[At] <> ' ') do
      Inc(At);
    Result := Copy(S, Start, At - Start);
    Inc(At);
  end;

  procedure Numbers(Count: LongInt);
  var
    J: LongInt;
  begin
    for J := 0 to Count - 1 do
      Val(Word, V[J], Error);
  end;

begin
  At := 1;
  while At <= Length(S) do
  begin
    { the letter that says what comes }
    I := At;
    Inc(At, 2);
    case S[I] of
      'M':
        begin
          Numbers(2);
          B.MoveTo(V[0], V[1]);
        end;
      'L':
        begin
          Numbers(2);
          B.LineTo(V[0], V[1]);
        end;
      'Q':
        begin
          Numbers(4);
          B.QuadTo(V[0], V[1], V[2], V[3]);
        end;
      'C':
        begin
          Numbers(6);
          B.CubicTo(V[0], V[1], V[2], V[3], V[4], V[5]);
        end;
      'Z': B.Close;
    else
      EXPECT_TRUE(False, S);
    end;
  end;
  Result := B.Detach;
end;

{ ---- convexity ---------------------------------------------------------------------- }

{ convex means that no part of the outline bends inwards }
procedure CheckConvexity(const S: AnsiString; Convex: Boolean);
begin
  EXPECT_TRUE(PathOf(S).IsConvex = Convex, S);
end;

{ also whether the outline goes around like a clock or against it }
procedure CheckShape(const S: AnsiString; Convex: Boolean; Direction: TSkPathFirstDirection);
begin
  CheckConvexity(S, Convex);
  EXPECT_TRUE(PathOf(S).FirstDirection = Direction, S);
end;

procedure Convexity2;
var
  B: TSkPathBuilder;
  Rec: TSkStrokeRec;
  I: LongInt;
  X: Single;
begin
  CheckShape('M 0 0 Z', True, kSkFirstUnknown);
  CheckShape('M 12 20 L -12 -20 Z', True, kSkFirstUnknown);
  { a triangle, once with the clock and once against it }
  CheckShape('M 0 0 L 1 0 L 1 1 Z', True, kSkFirstCW);
  CheckShape('M 0 0 L -1 0 L 1 1 Z', True, kSkFirstCCW);
  CheckShape('M 0 0 L 1 0 L 1 1 L 0 1 Z', True, kSkFirstCW);
  { points that are there several times change nothing }
  CheckShape('M 0 0 L 0 0 L 0 0 L 1 0 L 1 0 L 1 0 L 1 1 L 1 1 L 1 1 L 0 1 L 0 1 L 0 1 Z', True, kSkFirstCW);
  { a bow tie, a spiral and a dent }
  CheckConvexity('M 0 0 L 0 0 L 0 0 L 1 1 L 1 1 L 1 1 L 1 0 L 1 0 L 1 0 L 0 1 L 0 1 L 0 1 Z', False);
  CheckConvexity('M 0 0 L 100 0 L 100 100 L 0 100 L 0 50 L 50 50 L 50 75 Z', False);
  CheckShape('M 0 0 L 100 100 L 0 100 L -50 200 L -200 100 Z', False, kSkFirstCW);
  { the outline of a wave }
  for I := 0 to 1999 do
  begin
    X := I / 2;
    if I = 0 then
      B.MoveTo(X, 500 - (X + Sin(X / 100) * 40) / 3)
    else
      B.LineTo(X, 500 - (X + Sin(X / 100) * 40) / 3);
  end;
  Rec := Default(TSkStrokeRec);
  Rec.Width := 2;
  Rec.MiterLimit := kSkDefaultMiter;
  Rec.ResScale := 1;
  EXPECT_TRUE(Rec.ApplyToPath(B.Detach, B));
  EXPECT_FALSE(B.Detach.IsConvex);
  { it goes back on itself }
  CheckShape('M 148.67912 191.875 L 470.37695 7.5 L 148.67912 191.875 L 41.446522 376.25 L -55.971577 460 '
    + 'L 41.446522 376.25', False, kSkFirstUnknown);
  { the first two points are the same }
  CheckConvexity('M 501.087708 319.610352 L 501.087708 319.610352 '
    + 'C 501.087677 319.610321 449.271606 258.078674 395.084564 198.711182 '
    + 'C 358.967072 159.140717 321.910553 120.650436 298.442322 101.955399 L 301.557678 98.044601 '
    + 'C 325.283844 116.945084 362.615204 155.720825 398.777557 195.340454 '
    + 'C 453.031860 254.781662 504.912262 316.389618 504.912292 316.389648 '
    + 'L 504.912292 316.389648 L 501.087708 319.610352 Z', False);
  { an edge which goes back because of rounding only }
  CheckConvexity('M -217.83430557928145 -382.14948768484857 L -227.73867866614847 -399.52485512718323 '
    + 'C -158.3541047666846 -439.0757140459542 -79.8654464485281 -459.875 -1.1368683772161603e-13 -459.875 '
    + 'L -8.08037266162413e-14 -439.875 L -8.526512829121202e-14 -439.87499999999994 '
    + 'C -76.39209188702645 -439.87499999999994 -151.46727226799754 -419.98027663161537 '
    + '-217.83430557928145 -382.14948768484857 Z', False);
end;

{ there and back again on the same line }
procedure ConvexityDoubleback;
begin
  CheckConvexity('M 0 0 L 1 1', True);
  CheckConvexity('M 0 0 L 1 1 L 2 2', True);
  CheckConvexity('M 0 0 L 1 0', True);
  CheckConvexity('M 0 0 L 1 0 L 2 0', True);
  CheckConvexity('M 0 0 L 1 0 L 2 0 L 1 0', True);
  CheckConvexity('M 0 0 Q 1 1 2 2', True);
  CheckConvexity('M 0 0 Q 1 0 2 0', True);
  CheckConvexity('M 0 0 Q 1 0 2 0 Q 1 0 0 0', True);
  CheckConvexity('M 0 0 L 1 0 L 1 0 L 1 1 L 1 1 L 1 0', False);
  CheckConvexity('M 0 0 L -1 0 L -1 1 L -1 0', False);
  CheckConvexity('M 0 0 L -1 -1 L 0 0 L 0 1 L 1 1 L 0 0', False);
  CheckConvexity('M 0 0 L 0 1 L 0 2 L 0 1 L 1 1 L 0 0', False);
  CheckConvexity('M 0 0 L 0 1 L 1 1 L 2 2 L 1 1 L 0 0', False);
  CheckConvexity('M 0 0 L 0 1 L 1 1 L 0 0 L -1 -1 L 0 0', False);
end;

{ the whole shape, and in which direction it goes }
procedure Convexity;
const
  kBits: array[0..9] of LongWord = ($BE9171DB, $BD7EEB5D, $BE9171DB, $BD7EEA38, $BE9171A0, $BD7EE5A7,
    $BE917147, $BD7ED886, $BE917378, $BD7EE1A9);
var
  B: TSkPathBuilder;
  Path: TSkPath;
begin
  { nothing at all counts as convex }
  EXPECT_TRUE(B.Snapshot.IsConvex);
  B.AddCircle(P(0, 0), 10);
  EXPECT_TRUE(B.Snapshot.IsConvex);
  { the same circle twice is no longer one shape }
  B.AddCircle(P(0, 0), 10);
  EXPECT_FALSE(B.Detach.IsConvex);
  Path := TSkPath.MakeRect(TSkRect.MakeWH(10, 10), kSkPathCCW);
  EXPECT_TRUE(Path.IsConvex);
  EXPECT_TRUE(Path.FirstDirection = kSkFirstCCW);
  Path := TSkPath.MakeRect(TSkRect.MakeWH(10, 10), kSkPathCW);
  EXPECT_TRUE(Path.IsConvex);
  EXPECT_TRUE(Path.FirstDirection = kSkFirstCW);
  { a curve that ends on its way }
  CheckConvexity('M 0 0 Q 100 100 50 50', True);
  CheckShape('M 0 0', True, kSkFirstUnknown);
  CheckShape('M 0 0 L 10 10', True, kSkFirstUnknown);
  CheckShape('M 0 0 L 10 10 L 20 20 L 0 0 L 10 10', False, kSkFirstUnknown);
  CheckShape('M 0 0 L 10 10 L 10 20', True, kSkFirstCW);
  CheckShape('M 0 0 L 10 10 L 10 0', True, kSkFirstCCW);
  CheckConvexity('M 0 0 L 10 10 L 10 0 L 0 10', False);
  CheckShape('M 0 0 L 10 0 L 0 10 L -10 -10', False, kSkFirstCW);
  B.AddPolygon(PSkPoint(@kBits[0]), 5, True);
  EXPECT_FALSE(B.Detach.IsConvex);
end;

{ so small or so flat that the calculation could lose them }
procedure ConvexityOfTinyPaths;
const
  kScale: Single = 1e-8;
var
  Path: TSkPath;
begin
  Path := PathOf('M 600.131559 800.112512 L 600.161735 800.118627 L 600.148962 800.142338 L 600.134891 800.137724 Z');
  EXPECT_TRUE(Path.FirstDirection = kSkFirstCW);
  EXPECT_TRUE(PathOf('M 0 0 L 200 0 L 100 0.04 Z').FirstDirection = kSkFirstCW);
  EXPECT_TRUE(PathOf('M 0 0 L 200 0 L 100 0.03 Z').FirstDirection = kSkFirstCW);
  Path := PathOf('M 0 0 L 1 0 L 1 1 L 0 1');
  EXPECT_TRUE(Path.IsConvex);
  Path := Path.Transform(TSkMatrix.Scale(kScale, kScale));
  { forgets what was known, so that it is calculated anew }
  Path.KnownConvexity := kSkConvexityUnknown;
  EXPECT_TRUE(Path.IsConvex);
end;

{ huge and tiny numbers at once, which must not look convex }
procedure MoveToTwopassConvexity;
var
  B: TSkPathBuilder;
  Path: TSkPath;
begin
  B.MoveTo(3.25, 115.5);
  B.ConicTo(P(9.98099e+17, 2.83874e+15), P(1.75098e-30, 1.75097e-30), 1.05385e+18);
  B.ConicTo(P(9.96938e+17, 6.3804e+19), P(9.96934e+17, 1.75096e-30), 1.75096e-30);
  B.QuadTo(1.28886e+10, 9.9647e+17, 9.98101e+17, 2.61006e+15);
  Path := B.Detach;
  EXPECT_FALSE(Path.IsConvex);
  B.MoveTo(5.90043e-39, 1.34525e-43);
  B.AddPath(Path);
  EXPECT_FALSE(B.Detach.IsConvex);
end;

{ ---- rectangles and bounds ---------------------------------------------------------- }

{ is it a rectangle, and which one? }
procedure CheckRect(const S: AnsiString; Expected: Boolean; L: Single = 0; T: Single = 0; R: Single = 0;
  B: Single = 0);
var
  Rect: TSkRect;
begin
  EXPECT_TRUE(PathOf(S).IsRect(Rect) = Expected, S);
  if Expected then
    EXPECT_TRUE(Rect = TSkRect.MakeLTRB(L, T, R, B), S);
end;

{ only the four sides count, not where the drawing was before or goes afterwards }
procedure IsRect;
var
  Rect: TSkRect;
  Closed: Boolean;
  Direction: TSkPathDirection;
begin
  EXPECT_TRUE(PathOf('M 0 0 L 1 0 L 1 1 L 0 1 Z').IsRect(Rect, Closed, Direction));
  EXPECT_TRUE(Closed);
  EXPECT_TRUE(Direction = kSkPathCW);
  CheckRect('M 10 10 M 75 75 L 150 75 L 150 150 L 75 150', True, 75, 75, 150, 150);
  CheckRect('M 75 50 M 100 75 L 150 75 L 150 150 L 75 150 L 75 50 Z', False);
  CheckRect('M 10 10 M 75 75 L 150 75 L 150 150 L 75 150 Z', True, 75, 75, 150, 150);
  CheckRect('M 75 150 L 75 75 L 150 75 L 150 150 L 75 150 M 75 150', True, 75, 75, 150, 150);
  CheckRect('M 250 75 M 250 75 M 250 75 M 100 75 L 150 75 L 150 150 L 75 150 L 75 75 Z L 0 0 Z', False);
  CheckRect('M 75 75 L 150 75 L 150 150 L 75 150 M 250 75', True, 75, 75, 150, 150);
  CheckRect('M 75 10 M 75 75 L 150 75 L 150 150 L 75 150 L 75 10 Z', False);
  CheckRect('M 75 75 L 75 75 L 75 75 L 75 75 L 150 75 L 150 150 L 75 150 Z M 10 10 L 30 10 L 10 30', False);
  CheckRect('M 75 75 L 75 75 M 75 75 L 75 75 L 150 75 L 150 150 L 75 150 Z', True, 75, 75, 150, 150);
end;

{ a place to which the pen only goes makes the box no larger }
procedure TrailingMovesBounds;
var
  Path: TSkPath;

  procedure RoundTrip(const S: AnsiString);
  var
    B: TSkPathBuilder;
    Copied: TSkPath;
    Verb: TSkPathVerb;
  begin
    { the path must survive being copied and moved }
    Path := PathOf(S);
    B.AddPath(Path);
    EXPECT_EQ(B.VerbCount, Length(Path.Verbs));
    EXPECT_TRUE(B.LastVerb(Verb) and (Verb = kSkMove));
    EXPECT_TRUE(B.Snapshot.Bounds = Path.Bounds);
    B.Reset;
    B.AddPath(Path, TSkMatrix.Translate(1, 2));
    Copied := B.Detach;
    EXPECT_EQ(Length(Copied.Verbs), Length(Path.Verbs));
    EXPECT_TRUE(Copied.Bounds = Path.Bounds.MakeOffset(1, 2));
  end;

begin
  Path := PathOf('M 3 4');
  EXPECT_EQ(1, Length(Path.Points));
  EXPECT_TRUE(Path.Bounds = TSkRect.MakeLTRB(3, 4, 3, 4));
  Path := PathOf('M 1 2 L 3 4 M 5 6');
  EXPECT_EQ(3, Length(Path.Points));
  EXPECT_TRUE(Path.Points[2] = P(5, 6));
  EXPECT_TRUE(Path.Bounds = TSkRect.MakeLTRB(1, 2, 3, 4));
  RoundTrip('M 1 2');
  RoundTrip('M 1 2 L 3 4 M 5 6');
end;

{ the box around what is really drawn, not around the points that a curve only bends
  to }
procedure TightBounds;
var
  R: TSkRect;
begin
  EXPECT_TRUE(PathOf('M 1 2 L 3 4 L 0 9').TightBounds = TSkRect.MakeLTRB(0, 2, 3, 9));
  R := PathOf('M 0 0 Q 10 20 20 0').TightBounds;
  EXPECT_TRUE(R = TSkRect.MakeLTRB(0, 0, 20, 10));
  R := PathOf('M 0 20 C 40 40 40 0 0 20').TightBounds;
  EXPECT_DOUBLE_EQ(0.0, R.Left);
  EXPECT_DOUBLE_EQ(30.0, R.Right);
  R := TSkPath.MakeOval(TSkRect.MakeLTRB(3, 4, 50, 60)).TightBounds;
  ExpectNear(R.Left, 3);
  ExpectNear(R.Top, 4);
  ExpectNear(R.Right, 50);
  ExpectNear(R.Bottom, 60);
end;

{ ---- measures ----------------------------------------------------------------------- }

{ the place at this distance along the path, and in which direction it goes there }
procedure CheckPosTan(const M: TSkPathMeasure; Distance, X, Y, TangentX, TangentY: Single);
var
  Position, Tangent: TSkPoint;
begin
  EXPECT_TRUE(M.PosTan(Distance, Position, Tangent));
  ExpectNear(Position.X, X);
  ExpectNear(Position.Y, Y);
  ExpectNear(Tangent.X, TangentX);
  ExpectNear(Tangent.Y, TangentY);
end;

{ how long a path is }
procedure PathMeasure;
var
  M: TSkPathMeasure;
begin
  { closed, though the path does not say so }
  M.Init(PathOf('M 0 0 L 1 0 L 1 1 L 0 1'), True);
  EXPECT_DOUBLE_EQ(4.0, M.Length);
  M.Init(PathOf('M 0 0 L 3 4'), False);
  EXPECT_DOUBLE_EQ(5.0, M.Length);
  M.Init(PathOf('M 0 0 L 1 0 L 1 1 L 0 1 Z L -1 0'), False);
  EXPECT_DOUBLE_EQ(4.0, M.Length);
  { the next part of the path }
  EXPECT_TRUE(M.NextContour);
  EXPECT_DOUBLE_EQ(1.0, M.Length);
  CheckPosTan(M, 0.5, -0.5, 0, -1, 0);
  { degenerate parts are left out }
  M.Init(PathOf('M 0 0 L 0 0 L 1 0 Q 1 0 1 0 Q 1 1 1 2 C 1 2 1 2 1 2 C 2 2 3 2 4 2'), False);
  EXPECT_DOUBLE_EQ(6.0, M.Length);
  CheckPosTan(M, 0.5, 0.5, 0, 1, 0);
  CheckPosTan(M, 2.5, 1, 1.5, 0, 1);
  CheckPosTan(M, 4.5, 2.5, 2, 1, 0);
  M.Init(PathOf('M 0 0 L 1 0 M 1 1 M 2 2 L 1 2'), False);
  EXPECT_DOUBLE_EQ(1.0, M.Length);
  CheckPosTan(M, 0.5, 0.5, 0, 1, 0);
  EXPECT_TRUE(M.NextContour);
  EXPECT_DOUBLE_EQ(1.0, M.Length);
  CheckPosTan(M, 0.5, 1.5, 2, -1, 0);
end;

{ these used to need far too much memory }
procedure PathMeasureSmallSegments;
var
  M: TSkPathMeasure;
begin
  M.Init(PathOf('M 100000 100000 L 1.0005 0.9999 L 1 1'), False);
  EXPECT_TRUE(M.Length > 0);
  M.Init(PathOf('M 0 0 Q 100000000000 100000000000 0 0 Q 10 10 0 0'), False);
  EXPECT_TRUE(M.Length > 0);
  M.Init(PathOf('M 0 0 C 100000000000 100000000000 0 0 10 10 C 10 10 0 0 10 10'), False, 1000);
  EXPECT_TRUE(M.Length > 0);
end;

{ curves with a weight, and with a very large one }
procedure PathMeasureConic;
var
  B: TSkPathBuilder;
  M: TSkPathMeasure;
  Position, Tangent: TSkPoint;
  I: LongInt;
begin
  for I := 0 to 1 do
  begin
    B.MoveTo(0, 0);
    B.ConicTo(P(100, 0), P(100, 0), 1 + I * 9);
    M.Init(B.Detach, False);
    EXPECT_TRUE(M.PosTan(20, Position, Tangent));
    EXPECT_TRUE((Position.X > 19.5) and (Position.X < 20.5));
  end;
end;

{ how many parts have a length }
function CountContours(const S: AnsiString; ForceClosed: Boolean): LongInt;
var
  M: TSkPathMeasure;
begin
  M.Init(PathOf(S), ForceClosed);
  Result := Ord(M.Length > 0);
  while M.NextContour do
    Inc(Result);
end;

{ circles, whose length can be calculated otherwise }
procedure ContourMeasure;
const
  kRadii: array[0..1] of LongInt = (100, 10);
var
  B: TSkPathBuilder;
  M: TSkPathMeasure;
  I: LongInt;
begin
  B.AddCircle(P(0, 0), 100);
  B.AddCircle(P(0, 0), 10);
  M.Init(B.Detach, False);
  for I := 0 to 1 do
  begin
    EXPECT_TRUE(M.IsClosed);
    ExpectNear(M.Length, 2 * Pi * kRadii[I], 1.5);
    { after a quarter of the way }
    CheckPosTan(M, M.Length / 4, 0, kRadii[I], -1, 0);
    EXPECT_TRUE(M.NextContour = (I = 0));
  end;
  EXPECT_EQ(2, CountContours('M 0 0 L 100 100 L 200 100 M 2 2 M 3 3 M 4 4 Z Z Z M 5 5 L 5 5 '
    + 'M 5 5 L 5 5 Z M 5 5 L 5 5 Z Z M 6 6 L 7 7 M 10 10', False));
  EXPECT_EQ(1, CountContours('M 10 10 L 20 20 M 30 30', False));
  EXPECT_EQ(1, CountContours('M 10 10 L 20 20 M 30 30', True));
end;

{ ---- dashes ------------------------------------------------------------------------- }

{ lengths that make no sense give a line without dashes }
procedure DashesThatAreNone;
var
  Dash: TSkDash;
begin
  EXPECT_FALSE(Dash.Init([1.76934361e+36, 2.80259693e-45], Infinity));
  EXPECT_TRUE(Dash.IsNone);
end;

{ which short dashes can be drawn as simple points }
procedure DashAsPoints;
const
  kCases: array[0..12, 0..3] of Single = ((-5, 0.5, -4, 0.5), (4, 0.5, 5, 0.5), (0.5, 4, 0.5, 5),
    (0.5, -5, 0.5, -4), (0.5, 0.2, 0.5, 0.8), (0.2, 0.5, 0.8, 0.5), (0.5, -5, 0.5, 5), (-5, 0.5, 5, 0.5),
    (0.5, -5, 0.5, 0.5), (0.5, 5, 0.5, 0.5), (-5, 0.5, 0.5, 0.5), (5, 0.5, 0.5, 0.5), (0.5, 0.5, 0.5, 0.5));
var
  Dash: TSkDash;
  Paint: TSkPaint;
  Rec: TSkStrokeRec;
  Points: TSkDashPoints;
  M: array[0..2] of TSkMatrix;
  A, B: TSkPoint;
  I, J, K: LongInt;
begin
  EXPECT_TRUE(Dash.Init([1, 1], 0));
  Paint := Default(TSkPaint);
  Paint.Style := kSkStroke;
  Paint.StrokeWidth := 1;
  Rec := Paint.StrokeRec(1);
  M[0] := TSkMatrix.Identity;
  M[1] := TSkMatrix.MakeAll(0, -1, 1, 1, 0, 0, 0, 0, 1);
  M[2] := TSkMatrix.Translate(10, 10);
  { upright, turned, and moved }
  for I := 0 to 2 do
    for J := 0 to High(kCases) do
      { in both directions }
      for K := 0 to 1 do
      begin
        A := P(kCases[J, K * 2], kCases[J, K * 2 + 1]);
        B := P(kCases[J, 2 - K * 2], kCases[J, 3 - K * 2]);
        EXPECT_TRUE(Dash.AsPoints(Points, TSkPath.MakeLine(A, B), Rec, M[I], TSkRect.MakeWH(1, 1))
          = ((I < 2) and (J in [4..11])));
      end;
end;

{ these used to hang or to stop with an error }
procedure DashesOfStrangePaths;
var
  Paint: TSkPaint;
  Outline: TSkPath;
  Cull: TSkRect;
begin
  Paint := Default(TSkPaint);
  Paint.Style := kSkStroke;
  Paint.StrokeMiter := kSkDefaultMiter;
  EXPECT_TRUE(Paint.Dash.Init([1, 1], 0));
  SkFillPathWithPaint(PathOf('M 30 24 C 30.002 24 30 24 30 24 Z'), Paint, Outline, nil, TSkMatrix.Identity);
  EXPECT_TRUE(Paint.Dash.Init([98, 94, 2888458849, 227, 0, 197], 222));
  Cull := TSkRect.MakeXYWH(43, 236, 57, 149);
  SkFillPathWithPaint(TSkPath.MakeRect(Cull), Paint, Outline, @Cull, TSkMatrix.Identity);
end;

{ ---- curves ------------------------------------------------------------------------- }

{ divides a curve at one place or at many }
procedure ChopCubicAt;
const
  kCurve: array[0..3] of TSkPoint = ((X: 0.1; Y: 0.7), (X: 0.9; Y: 0.3), (X: 0.25; Y: 0.6), (X: 0.8; Y: 0.05));
  kDivisors: array[0..22] of LongInt = (0, 83, 79, 73, 71, 67, 61, 59, 53, 47, 43, 41, 37, 31, 29, 23, 19, 17, 13,
    11, 7, 5, 3);
var
  Pts: array[0..6] of TSkPoint;
  Curve: array[0..3] of TSkPoint;
  T: array[0..High(kDivisors)] of Single;
  Ones: array[0..4] of Single;
  Chops: array[0..3 + 3 * Length(kDivisors)] of TSkPoint;
  Expected: TSkPoint;
  I: LongInt;
begin
  for I := 0 to 6 do
    Pts[I] := P(I, I);
  { a straight line in the middle, written over itself }
  SkChopCubicAt(@Pts[0], @Pts[0], 0.5);
  for I := 0 to 6 do
    EXPECT_TRUE(Pts[I] = P(I * 0.5, I * 0.5));

  Move(kCurve, Curve, SizeOf(Curve));
  T[0] := 0;
  for I := 1 to High(kDivisors) do
    T[I] := Single(3) / kDivisors[I];
  { at many places at once }
  SkChopCubicAt(@Curve[0], @Chops[0], @T[0], Length(T));
  for I := 0 to High(T) do
  begin
    SkEvalCubicAt(@Curve[0], T[I], @Expected, nil, nil);
    ExpectNear(Chops[3 + 3 * I].X, Expected.X);
    ExpectNear(Chops[3 + 3 * I].Y, Expected.Y);
    { twice at the same place }
    SkChopCubicAt(@Curve[0], @Chops[0], T[I], T[I]);
    EXPECT_TRUE((Chops[3] = Chops[4]) and (Chops[3] = Chops[5]) and (Chops[3] = Chops[6]));
    SkChopCubicAt(@Curve[0], @Chops[0], @T[0], Length(T));
  end;
  { at 0 nothing is cut off }
  EXPECT_TRUE(Chops[3] = Curve[0]);
  EXPECT_TRUE(Chops[3 * Length(T)] = Curve[3]);
  for I := 0 to High(Ones) do
    Ones[I] := 1;
  { at 1 all that follows is only the last point }
  SkChopCubicAt(@Curve[0], @Chops[0], @Ones[0], Length(Ones));
  for I := 0 to 2 do
    EXPECT_TRUE(Chops[I] = Curve[I]);
  for I := 3 to 3 + 3 * Length(Ones) do
    EXPECT_TRUE(Chops[I] = Curve[3]);
end;

{ the direction of a curve is known even where two of its points are the same }
procedure Tangents;
const
  kQuads: array[0..8, 0..1] of LongInt = ((10, 20), (10, 20), (20, 30), (10, 20), (15, 25), (20, 30),
    (10, 20), (20, 30), (20, 30));
  kCubics: array[0..11, 0..1] of LongInt = ((10, 20), (10, 20), (20, 30), (30, 40), (10, 20), (15, 25), (20, 30),
    (30, 40), (10, 20), (20, 30), (30, 40), (30, 40));
var
  Pts: array[0..3] of TSkPoint;
  I, J: LongInt;
  Conic: TSkConic;

  { all three go the same way }
  procedure Check(const A, B, C: TSkVector);
  begin
    EXPECT_TRUE((A.X <> 0) and (A.Y <> 0) and (B.X <> 0) and (B.Y <> 0) and (C.X <> 0) and (C.Y <> 0));
    ExpectNear(A.X * B.Y - A.Y * B.X, 0);
    ExpectNear(B.X * C.Y - B.Y * C.X, 0);
  end;

  function CubicTangent(T: Single): TSkVector;
  begin
    SkEvalCubicAt(@Pts[0], T, nil, @Result, nil);
  end;

begin
  for I := 0 to 2 do
  begin
    for J := 0 to 2 do
      Pts[J] := P(kQuads[I * 3 + J, 0], kQuads[I * 3 + J, 1]);
    Check(SkEvalQuadTangentAt(@Pts[0], 0), SkEvalQuadTangentAt(@Pts[0], 0.5), SkEvalQuadTangentAt(@Pts[0], 1));
    Conic.SetPts(@Pts[0], 0.707);
    Check(Conic.EvalTangentAt(0), Conic.EvalTangentAt(0.5), Conic.EvalTangentAt(1));
    for J := 0 to 3 do
      Pts[J] := P(kCubics[I * 4 + J, 0], kCubics[I * 4 + J, 1]);
    Check(CubicTangent(0), CubicTangent(0.5), CubicTangent(1));
  end;
end;

{ curves with a weight as simple curves, whatever the numbers are }
procedure ConicToQuads;
const
  kTriples: array[0..11, 0..1] of Single = ((0, 0), (1, 0), (1, 1), (0, 0), (3.58732e-43, 2.72084),
    (3.00392, 3.00392), (0, 0), (100000, 0), (100000, 100000), (0, 0), (1e30, 0), (1e30, 1e30));
var
  Quads: TSkAutoConicToQuads;
  Pts: array[0..2] of TSkPoint;
  I, J: LongInt;
  W: Single;
begin
  for I := 0 to 3 do
  begin
    for J := 0 to 2 do
      Pts[J] := P(kTriples[I * 3 + J, 0], kTriples[I * 3 + J, 1]);
    W := 1e30;
    repeat
      W := W * 2;
      Quads.ComputeQuads(@Pts[0], W, 0.25);
      for J := 0 to Quads.Count * 2 do
        EXPECT_FALSE(IsNan(Quads.Pts[J].X) or IsInfinite(Quads.Pts[J].X) or IsNan(Quads.Pts[J].Y)
          or IsInfinite(Quads.Pts[J].Y));
    until IsInfinite(W);
  end;
end;

{ places at which a curve turns on the spot }
procedure CubicCusps;
const
  { corners of a square, or beyond }
  kCurves: array[0..7, 0..7] of LongInt = ((0, 0, 1, 1, 2, 2, 3, 3), (0, 0, 1, 0, 1, 1, 0, 1),
    (0, 0, 1, 0, 2, 1, 2, 2), (0, 0, 1, 0, 1, 1, 2, 1), (0, 0, 1, 1, 1, 0, 0, 1), (0, 0, 1, 1, 0, 1, 1, 0),
    (0, 1, 1, 0, 0, 0, 1, 1), (0, 1, 1, 0, 1, 1, 0, 0));
var
  Pts: array[0..3] of TSkPoint;
  I, J: LongInt;
begin
  for I := 0 to High(kCurves) do
  begin
    for J := 0 to 3 do
      Pts[J] := P(kCurves[I, J * 2], kCurves[I, J * 2 + 1]);
    EXPECT_TRUE((SkFindCubicCusp(@Pts[0]) > 0) = (I >= 4));
  end;
end;

procedure RegisterTests;
begin
  TEST('SkiaPathTest', 'Convexity', Convexity);
  TEST('SkiaPathTest', 'Convexity2', Convexity2);
  TEST('SkiaPathTest', 'ConvexityDoubleback', ConvexityDoubleback);
  TEST('SkiaPathTest', 'ConvexityOfTinyPaths', ConvexityOfTinyPaths);
  TEST('SkiaPathTest', 'MoveToTwopassConvexity', MoveToTwopassConvexity);
  TEST('SkiaPathTest', 'IsRect', IsRect);
  TEST('SkiaPathTest', 'TrailingMovesBounds', TrailingMovesBounds);
  TEST('SkiaPathTest', 'TightBounds', TightBounds);
  TEST('SkiaPathMeasureTest', 'PathMeasure', PathMeasure);
  TEST('SkiaPathMeasureTest', 'PathMeasureSmallSegments', PathMeasureSmallSegments);
  TEST('SkiaPathMeasureTest', 'PathMeasureConic', PathMeasureConic);
  TEST('SkiaPathMeasureTest', 'ContourMeasure', ContourMeasure);
  TEST('SkiaDashTest', 'DashesThatAreNone', DashesThatAreNone);
  TEST('SkiaDashTest', 'DashAsPoints', DashAsPoints);
  TEST('SkiaDashTest', 'DashesOfStrangePaths', DashesOfStrangePaths);
  TEST('SkiaGeometryTest', 'ChopCubicAt', ChopCubicAt);
  TEST('SkiaGeometryTest', 'Tangents', Tangents);
  TEST('SkiaGeometryTest', 'ConicToQuads', ConicToQuads);
  TEST('SkiaGeometryTest', 'CubicCusps', CubicCusps);
end;

end.
