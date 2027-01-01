{ skia.edge_clipper - lines and curves cut off at a rectangle: what is to the left or the
  right of it becomes an upright line at its side, so that filling gives the same. After
  src/core/SkEdgeClipper.* and SkLineClipper.* of the Skia that is in Chromium 150.
  Copyright 2009 The Android Open Source Project. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.edge_clipper;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}
{$modeswitch nestedprocvars}

interface

uses skia.rect, skia.geometry, skia.path;

const
  kSkMaxClippedLines = 3;

type
  TSkEdgeClipper = record
  private
    { the most that one curve can become }
    FPoints: array[0..53] of TSkPoint;
    FVerbs: array[0..17] of TSkPathVerb;
    FPointCount, FVerbCount: LongInt;
    FNextPoint, FNextVerb: LongInt;
    { forgets the last curve }
    procedure Start;
    { curves that go only one way }
    procedure ClipMonoQuad(Src: PSkPoint; const Clip: TSkRect);
    procedure ClipMonoCubic(Src: PSkPoint; const Clip: TSkRect);
    { what comes out }
    procedure AppendLine(const P0, P1: TSkPoint);
    procedure AppendVLine(X, Y0, Y1: Single; Reverse: Boolean);
    procedure AppendCurve(Verb: TSkPathVerb; P: PSkPoint; Reverse: Boolean);
  public
    { what is to the right can be left out: it never changes what is drawn }
    CanCullToTheRight: Boolean;
    { False when nothing is left }
    function ClipLine(const P0, P1: TSkPoint; const Clip: TSkRect): Boolean;
    function ClipQuad(P: PSkPoint; const Clip: TSkRect): Boolean;
    function ClipCubic(P: PSkPoint; const Clip: TSkRect): Boolean;
    { what is left, one after the other. P: room for four }
    function Next(P: PSkPoint; out Verb: TSkPathVerb): Boolean;
  end;

  TSkClippedProc = procedure(var Clipper: TSkEdgeClipper; NewContour: Boolean) is nested;

procedure SkClipPath(const Raw: TSkPathRaw; const Clip: TSkRect; CanCullToTheRight: Boolean;
  Consume: TSkClippedProc);
{ Lines: room for kSkMaxClippedLines + 1 points. The result is the number of lines }
function SkClipLine(P: PSkPoint; const Clip: TSkRect; Lines: PSkPoint; CanCullToTheRight: Boolean): LongInt;
{ only what is within the rectangle; False when that is nothing. Dst may be Src }
function SkIntersectLine(Src: PSkPoint; const Clip: TSkRect; Dst: PSkPoint): Boolean;

implementation

{ ---- lines ------------------------------------------------------------------------- }

function PinUnsorted(Value, Limit0, Limit1: Double): Double;
var
  Keep: Double;
begin
  { the limits in rising order }
  if Limit1 < Limit0 then
  begin
    Keep := Limit0;
    Limit0 := Limit1;
    Limit1 := Keep;
  end;
  if Value < Limit0 then
    Result := Limit0
  else if Value > Limit1 then
    Result := Limit1
  else
    Result := Value;
end;

{ X where the line has this Y }
function SectWithHorizontal(P: PSkPoint; Y: Single): Single;
var
  X0, Y0, X1, Y1: Double;
begin
  { too flat for a division }
  if SkNearlyZero(P[1].Y - P[0].Y) then
    Exit(SkMidpoint(P[0].X, P[1].X));
  X0 := P[0].X;
  Y0 := P[0].Y;
  X1 := P[1].X;
  Y1 := P[1].Y;
  { the double could be a tiny bit beyond the line }
  Result := PinUnsorted(X0 + (Double(Y) - Y0) * (X1 - X0) / (Y1 - Y0), X0, X1);
end;

{ where the line is at this X }
function SectWithVertical(P: PSkPoint; X: Single): Single;
var
  X0, Y0, X1, Y1: Double;
begin
  if SkNearlyZero(P[1].X - P[0].X) then
    Exit(SkMidpoint(P[0].Y, P[1].Y));
  X0 := P[0].X;
  Y0 := P[0].Y;
  X1 := P[1].X;
  Y1 := P[1].Y;
  Result := Y0 + (Double(X) - X0) * (Y1 - Y0) / (X1 - X0);
end;

{ but never beyond its ends }
function SectClampWithVertical(P: PSkPoint; X: Single): Single;
begin
  Result := PinUnsorted(SectWithVertical(P, X), P[0].Y, P[1].Y);
end;

{ only the part within the clip, or False if there is none }
function SkIntersectLine(Src: PSkPoint; const Clip: TSkRect; Dst: PSkPoint): Boolean;

  function NestedLess(A, B, Dimension: Single): Boolean;
  begin
    { one without size may lie on the side }
    Result := (A <= B) and ((A < B) or (Dimension > 0));
  end;

var
  B: TSkRect;
  T, S: array[0..1] of TSkPoint;
  I0, I1: LongInt;
begin
  S[0] := Src[0];
  S[1] := Src[1];
  { the box around the line }
  B.SetLTRB(SkMin(S[0].X, S[1].X), SkMin(S[0].Y, S[1].Y), SkMax(S[0].X, S[1].X), SkMax(S[0].Y, S[1].Y));
  { all of it is within }
  if (Clip.Left <= B.Left) and (Clip.Top <= B.Top) and (Clip.Right >= B.Right) and
    (Clip.Bottom >= B.Bottom) then
  begin
    Dst[0] := S[0];
    Dst[1] := S[1];
    Exit(True);
  end;
  { one that lies along the side of the rectangle is within it }
  if NestedLess(B.Right, Clip.Left, B.Width) or NestedLess(Clip.Right, B.Left, B.Width) or
    NestedLess(B.Bottom, Clip.Top, B.Height) or NestedLess(Clip.Bottom, B.Top, B.Height) then
    Exit(False);
  { which of the two is the upper one }
  I0 := Ord(not (S[0].Y < S[1].Y));
  I1 := 1 - I0;
  T := S;
  { cut at top and bottom }
  if T[I0].Y < Clip.Top then
    T[I0].SetXY(SectWithHorizontal(@S[0], Clip.Top), Clip.Top);
  if T[I1].Y > Clip.Bottom then
    T[I1].SetXY(SectWithHorizontal(@S[0], Clip.Bottom), Clip.Bottom);
  { which of the two is the left one }
  I0 := Ord(not (T[0].X < T[1].X));
  I1 := 1 - I0;
  { what is left may be beside the rectangle }
  if ((T[I1].X <= Clip.Left) or (T[I0].X >= Clip.Right)) and
    ((T[0].X <> T[1].X) or (T[0].X < Clip.Left) or (T[0].X > Clip.Right)) then
    Exit(False);
  { cut at the sides }
  if T[I0].X < Clip.Left then
    T[I0].SetXY(Clip.Left, SectWithVertical(@T[0], Clip.Left));
  if T[I1].X > Clip.Right then
    T[I1].SetXY(Clip.Right, SectWithVertical(@T[0], Clip.Right));
  Dst[0] := T[0];
  Dst[1] := T[1];
  Result := True;
end;

{ the parts beside the clip count for filling, so they become upright lines }
function SkClipLine(P: PSkPoint; const Clip: TSkRect; Lines: PSkPoint; CanCullToTheRight: Boolean): LongInt;
var
  T: array[0..1] of TSkPoint;
  R: array[0..kSkMaxClippedLines] of TSkPoint;
  I0, I1, I, N: LongInt;
  Reverse: Boolean;
begin
  I0 := Ord(not (P[0].Y < P[1].Y));
  I1 := 1 - I0;
  { all of it is above or below }
  if (P[I1].Y <= Clip.Top) or (P[I0].Y >= Clip.Bottom) then
    Exit(0);
  T[0] := P[0];
  T[1] := P[1];
  { cut at top and bottom first }
  if P[I0].Y < Clip.Top then
    T[I0].SetXY(SectWithHorizontal(P, Clip.Top), Clip.Top);
  if T[I1].Y > Clip.Bottom then
    T[I1].SetXY(SectWithHorizontal(P, Clip.Bottom), Clip.Bottom);
  Reverse := not (P[0].X < P[1].X);
  I0 := Ord(Reverse);
  I1 := 1 - I0;
  { all of it is to the left: upright along the side }
  if T[I1].X <= Clip.Left then
  begin
    Lines[0].SetXY(Clip.Left, T[0].Y);
    Lines[1].SetXY(Clip.Left, T[1].Y);
    Exit(1);
  end;
  { all of it is to the right }
  if T[I0].X >= Clip.Right then
  begin
    if CanCullToTheRight then
      Exit(0);
    Lines[0].SetXY(Clip.Right, T[0].Y);
    Lines[1].SetXY(Clip.Right, T[1].Y);
    Exit(1);
  end;
  { up to three lines: at the left side, within, and at the right side }
  N := 0;
  if T[I0].X < Clip.Left then
  begin
    R[0].SetXY(Clip.Left, T[I0].Y);
    R[1].SetXY(Clip.Left, SectClampWithVertical(@T[0], Clip.Left));
    N := 1;
  end
  else
    R[0] := T[I0];
  Inc(N);
  { and may end beyond it }
  if T[I1].X > Clip.Right then
  begin
    R[N].SetXY(Clip.Right, SectClampWithVertical(@T[0], Clip.Right));
    Inc(N);
    R[N].SetXY(Clip.Right, T[I1].Y);
  end
  else
    R[N] := T[I1];
  { in the direction that the line had }
  for I := 0 to N do
    if Reverse then
      Lines[N - I] := R[I]
    else
      Lines[I] := R[I];
  Result := N;
end;

{ ---- curves ------------------------------------------------------------------------ }

{ small helpers against rounding errors }
procedure ClampLE(var Value: Single; Most: Single); inline;
begin
  if Value > Most then
    Value := Most;
end;

procedure ClampGE(var Value: Single; Least: Single); inline;
begin
  if Value < Least then
    Value := Least;
end;

procedure SwapPoints(var A, B: TSkPoint); inline;
var
  Keep: TSkPoint;
begin
  Keep := A;
  A := B;
  B := Keep;
end;

{ True when it turned them round }
function SortIncreasingY(Dst, Src: PSkPoint; Count: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := Src[0].Y > Src[Count - 1].Y;
  for I := 0 to Count - 1 do
    { from the bottom to the top, so that it goes down }
    if Result then
      Dst[I] := Src[Count - I - 1]
    else
      Dst[I] := Src[I];
end;

function ChopMonoQuadAt(C0, C1, C2, Target: Single; out T: Single): Boolean;
var
  Roots: array[0..1] of Single;
begin
  { where on the curve this one coordinate is Target }
  Result := SkFindUnitQuadRoots(C0 - C1 - C1 + C2, 2 * (C1 - C0), C0 - Target, @Roots[0]) > 0;
  T := Roots[0];
end;

procedure ChopQuadInY(P: PSkPoint; const Clip: TSkRect);
var
  T: Single;
  H: array[0..4] of TSkPoint;
  I: LongInt;
begin
  if P[0].Y < Clip.Top then
  begin
    { only the part below the top is kept }
    if ChopMonoQuadAt(P[0].Y, P[1].Y, P[2].Y, Clip.Top, T) then
    begin
      SkChopQuadAt(P, @H[0], T);
      { exactly on the edge, whatever rounding made of it }
      H[2].Y := Clip.Top;
      ClampGE(H[3].Y, Clip.Top);
      P[0] := H[2];
      P[1] := H[3];
    end
    else
      { it could not be cut, so its points are moved to the edge }
      for I := 0 to 2 do
        ClampGE(P[I].Y, Clip.Top);
  end;
  { only the part above the bottom is kept }
  if P[2].Y > Clip.Bottom then
  begin
    if ChopMonoQuadAt(P[0].Y, P[1].Y, P[2].Y, Clip.Bottom, T) then
    begin
      SkChopQuadAt(P, @H[0], T);
      ClampLE(H[1].Y, Clip.Bottom);
      H[2].Y := Clip.Bottom;
      P[1] := H[1];
      P[2] := H[2];
    end
    else
      for I := 0 to 2 do
        ClampLE(P[I].Y, Clip.Bottom);
  end;
end;

{ for the next curve }
procedure TSkEdgeClipper.Start;
begin
  FPointCount := 0;
  FVerbCount := 0;
  FNextPoint := 0;
  FNextVerb := 0;
end;

{ one line }
procedure TSkEdgeClipper.AppendLine(const P0, P1: TSkPoint);
begin
  FVerbs[FVerbCount] := kSkLine;
  Inc(FVerbCount);
  FPoints[FPointCount] := P0;
  FPoints[FPointCount + 1] := P1;
  Inc(FPointCount, 2);
end;

{ an upright one along a side of the clip }
procedure TSkEdgeClipper.AppendVLine(X, Y0, Y1: Single; Reverse: Boolean);
begin
  if Reverse then
    AppendLine(TSkPoint.Make(X, Y1), TSkPoint.Make(X, Y0))
  else
    AppendLine(TSkPoint.Make(X, Y0), TSkPoint.Make(X, Y1));
end;

{ the direction must be the one of the original }
procedure TSkEdgeClipper.AppendCurve(Verb: TSkPathVerb; P: PSkPoint; Reverse: Boolean);
var
  I, Last: LongInt;
begin
  { the points of a curve one after the other, or from the end }
  FVerbs[FVerbCount] := Verb;
  Inc(FVerbCount);
  Last := kSkPointsOfVerb[Verb];
  for I := 0 to Last do
    if Reverse then
      FPoints[FPointCount + I] := P[Last - I]
    else
      FPoints[FPointCount + I] := P[I];
  Inc(FPointCount, Last + 1);
end;

{ first above and below, then left and right }
procedure TSkEdgeClipper.ClipMonoQuad(Src: PSkPoint; const Clip: TSkRect);
var
  P: array[0..2] of TSkPoint;
  H: array[0..4] of TSkPoint;
  Reverse: Boolean;
  T: Single;
begin
  { always downwards here, and turned back when it is written }
  Reverse := SortIncreasingY(@P[0], Src, 3);
  if (P[2].Y <= Clip.Top) or (P[0].Y >= Clip.Bottom) then
    Exit;
  ChopQuadInY(@P[0], Clip);
  { and from the left to the right }
  if P[0].X > P[2].X then
  begin
    SwapPoints(P[0], P[2]);
    Reverse := not Reverse;
  end;
  { all of it is to the left: upright along the side }
  if P[2].X <= Clip.Left then
  begin
    AppendVLine(Clip.Left, P[0].Y, P[2].Y, Reverse);
    Exit;
  end;
  { all of it is to the right }
  if P[0].X >= Clip.Right then
  begin
    if not CanCullToTheRight then
      AppendVLine(Clip.Right, P[0].Y, P[2].Y, Reverse);
    Exit;
  end;
  { the part to the left becomes upright, the rest goes on }
  if P[0].X < Clip.Left then
  begin
    if not ChopMonoQuadAt(P[0].X, P[1].X, P[2].X, Clip.Left, T) then
    begin
      { it could not be cut there }
      AppendVLine(Clip.Left, P[0].Y, P[2].Y, Reverse);
      Exit;
    end;
    SkChopQuadAt(@P[0], @H[0], T);
    AppendVLine(Clip.Left, H[0].Y, H[2].Y, Reverse);
    H[2].X := Clip.Left;
    ClampGE(H[3].X, Clip.Left);
    P[0] := H[2];
    P[1] := H[3];
  end;
  { the part to the right becomes upright, and the one before it stays a curve }
  if P[2].X > Clip.Right then
  begin
    if ChopMonoQuadAt(P[0].X, P[1].X, P[2].X, Clip.Right, T) then
    begin
      SkChopQuadAt(@P[0], @H[0], T);
      ClampLE(H[1].X, Clip.Right);
      H[2].X := Clip.Right;
      AppendCurve(kSkQuad, @H[0], Reverse);
      AppendVLine(Clip.Right, H[2].Y, H[4].Y, Reverse);
      Exit;
    end;
    { it could not be cut there }
    ClampLE(P[1].X, Clip.Right);
    ClampLE(P[2].X, Clip.Right);
  end;
  AppendCurve(kSkQuad, @P[0], Reverse);
end;

{ which T comes nearest to Value, where no exact one is found. C: every other number }
function MonoCubicClosestT(C: PSingle; Value: Single): Single;
var
  T, LastT, Step, A, B, D, E, Closest, Loc, Distance: Single;
begin
  T := 0.5;
  { half of the way, then a quarter and so on }
  Step := 0.25;
  Result := T;
  D := C[0];
  A := C[6] + 3 * (C[2] - C[4]) - D;
  B := 3 * (C[4] - C[2] - C[2] + D);
  E := 3 * (C[2] - D);
  { looked for where the curve is 0 now }
  Value := Value - D;
  Closest := kSkScalarMax;
  { until it is near enough or the steps are too small to matter }
  repeat
    Loc := ((A * T + B) * T + E) * T;
    Distance := Abs(Loc - Value);
    if Closest > Distance then
    begin
      Closest := Distance;
      Result := T;
    end;
    LastT := T;
    { the curve only goes up, so this says on which side to look }
    if Loc < Value then
      T := T + Step
    else
      T := T - Step;
    Step := Step * 0.5;
  until not ((Closest > 0.25) and (LastT <> T));
end;

procedure ChopMonoCubicAtY(Src: PSkPoint; Y: Single; Dst: PSkPoint);
begin
  { the exact way first }
  if not SkChopMonoCubicAtY(Src, Y, Dst) then
    SkChopCubicAt(Src, Dst, MonoCubicClosestT(@Src^.Y, Y));
end;

procedure ChopMonoCubicAtX(Src: PSkPoint; X: Single; Dst: PSkPoint);
begin
  if not SkChopMonoCubicAtX(Src, X, Dst) then
    SkChopCubicAt(Src, Dst, MonoCubicClosestT(@Src^.X, X));
end;

{ above and below the clip nothing is kept }
procedure ChopCubicInY(P: PSkPoint; const Clip: TSkRect);
var
  H: array[0..6] of TSkPoint;
  Second: array[0..3] of TSkPoint;
  I: LongInt;
begin
  if P[0].Y < Clip.Top then
  begin
    ChopMonoCubicAtY(P, Clip.Top, @H[0]);
    { a large curve may need a second time }
    if (H[3].Y < Clip.Top) and (H[4].Y < Clip.Top) and (H[5].Y < Clip.Top) then
    begin
      for I := 0 to 3 do
        Second[I] := H[3 + I];
      ChopMonoCubicAtY(@Second[0], Clip.Top, @H[0]);
    end;
    H[3].Y := Clip.Top;
    ClampGE(H[4].Y, Clip.Top);
    P[0] := H[3];
    P[1] := H[4];
    P[2] := H[5];
  end;
  if P[3].Y > Clip.Bottom then
  begin
    { the part above the bottom is kept }
    ChopMonoCubicAtY(P, Clip.Bottom, @H[0]);
    H[3].Y := Clip.Bottom;
    ClampLE(H[2].Y, Clip.Bottom);
    P[1] := H[1];
    P[2] := H[2];
    P[3] := H[3];
  end;
end;

{ four points }
procedure TSkEdgeClipper.ClipMonoCubic(Src: PSkPoint; const Clip: TSkRect);
var
  P: array[0..3] of TSkPoint;
  H: array[0..6] of TSkPoint;
  Reverse: Boolean;
begin
  Reverse := SortIncreasingY(@P[0], Src, 4);
  if (P[3].Y <= Clip.Top) or (P[0].Y >= Clip.Bottom) then
    Exit;
  { the same as for the other curve, but with four points }
  ChopCubicInY(@P[0], Clip);
  if P[0].X > P[3].X then
  begin
    SwapPoints(P[0], P[3]);
    SwapPoints(P[1], P[2]);
    Reverse := not Reverse;
  end;
  { all of it is left of the clip }
  if P[3].X <= Clip.Left then
  begin
    AppendVLine(Clip.Left, P[0].Y, P[3].Y, Reverse);
    Exit;
  end;
  { or right of it }
  if P[0].X >= Clip.Right then
  begin
    if not CanCullToTheRight then
      AppendVLine(Clip.Right, P[0].Y, P[3].Y, Reverse);
    Exit;
  end;
  { the part to the left becomes an upright line }
  if P[0].X < Clip.Left then
  begin
    ChopMonoCubicAtX(@P[0], Clip.Left, @H[0]);
    AppendVLine(Clip.Left, H[0].Y, H[3].Y, Reverse);
    H[3].X := Clip.Left;
    ClampGE(H[4].X, Clip.Left);
    P[0] := H[3];
    P[1] := H[4];
    P[2] := H[5];
  end;
  { the part to the right too }
  if P[3].X > Clip.Right then
  begin
    ChopMonoCubicAtX(@P[0], Clip.Right, @H[0]);
    H[3].X := Clip.Right;
    ClampLE(H[2].X, Clip.Right);
    AppendCurve(kSkCubic, @H[0], Reverse);
    AppendVLine(Clip.Right, H[3].Y, H[6].Y, Reverse);
  end
  else
    AppendCurve(kSkCubic, @P[0], Reverse);
end;

{ ---- the whole --------------------------------------------------------------------- }

{ a line that may be cut into three }
function TSkEdgeClipper.ClipLine(const P0, P1: TSkPoint; const Clip: TSkRect): Boolean;
var
  P: array[0..1] of TSkPoint;
  Lines: array[0..kSkMaxClippedLines] of TSkPoint;
  I: LongInt;
begin
  Start;
  P[0] := P0;
  P[1] := P1;
  for I := 0 to SkClipLine(@P[0], Clip, @Lines[0], CanCullToTheRight) - 1 do
    AppendLine(Lines[I], Lines[I + 1]);
  Result := FVerbCount > 0;
end;

{ a curve of three points }
function TSkEdgeClipper.ClipQuad(P: PSkPoint; const Clip: TSkRect): Boolean;
var
  Bounds: TSkRect;
  MonoY, MonoX: array[0..4] of TSkPoint;
  X, Y: LongInt;
begin
  Start;
  { cut where it turns, in both directions, so that each piece only goes one way }
  Bounds := TSkRect.BoundsOrEmpty(P, 3);
  if not ((Bounds.Top >= Clip.Bottom) or (Bounds.Bottom <= Clip.Top)) then
    for Y := 0 to SkChopQuadAtYExtrema(P, @MonoY[0]) do
      for X := 0 to SkChopQuadAtXExtrema(@MonoY[Y * 2], @MonoX[0]) do
        ClipMonoQuad(@MonoX[X * 2], Clip);
  Result := FVerbCount > 0;
end;

{ a curve of four points }
function TSkEdgeClipper.ClipCubic(P: PSkPoint; const Clip: TSkRect): Boolean;
const
  kLimit = 1 shl 22;
var
  Bounds: TSkRect;
  MonoY, MonoX: array[0..9] of TSkPoint;
  X, Y: LongInt;
begin
  Start;
  Bounds := TSkRect.BoundsOrEmpty(P, 4);
  if (Bounds.Bottom > Clip.Top) and (Bounds.Top < Clip.Bottom) then
  begin
    { too large to be cut with short numbers }
    if (Bounds.Left < -kLimit) or (Bounds.Top < -kLimit) or (Bounds.Right > kLimit) or
      (Bounds.Bottom > kLimit) then
      Exit(ClipLine(P[0], P[3], Clip));
    for Y := 0 to SkChopCubicAtYExtrema(P, @MonoY[0]) do
      for X := 0 to SkChopCubicAtXExtrema(@MonoY[Y * 3], @MonoX[0]) do
        ClipMonoCubic(@MonoX[X * 3], Clip);
  end;
  Result := FVerbCount > 0;
end;

{ False when there are no more }
function TSkEdgeClipper.Next(P: PSkPoint; out Verb: TSkPathVerb): Boolean;
var
  I: LongInt;
begin
  Verb := kSkLine;
  Result := FNextVerb < FVerbCount;
  if not Result then
    Exit;
  { pieces are handed out in the order in which they were made }
  Verb := FVerbs[FNextVerb];
  Inc(FNextVerb);
  for I := 0 to kSkPointsOfVerb[Verb] do
    P[I] := FPoints[FNextPoint + I];
  Inc(FNextPoint, kSkPointsOfVerb[Verb] + 1);
end;

{ each piece of a path, cut, goes to Consume }
procedure SkClipPath(const Raw: TSkPathRaw; const Clip: TSkRect; CanCullToTheRight: Boolean;
  Consume: TSkClippedProc);
var
  Iter: TSkPathEdgeIter;
  Clipper: TSkEdgeClipper;
  Quads: TSkAutoConicToQuads;
  I: LongInt;
begin
  Clipper.CanCullToTheRight := CanCullToTheRight;
  Iter.Init(Raw);
  { every kind of piece }
  while Iter.Next do
    case Iter.Edge of
      kSkLine:
        if Clipper.ClipLine(Iter.Points[0], Iter.Points[1], Clip) then
          Consume(Clipper, Iter.IsNewContour);
      kSkQuad:
        if Clipper.ClipQuad(Iter.Points, Clip) then
          Consume(Clipper, Iter.IsNewContour);
      { parts of circles become simpler curves first }
      kSkConic:
        begin
          Quads.ComputeQuads(Iter.Points, Iter.Weight, 0.25);
          for I := 0 to Quads.Count - 1 do
            if Clipper.ClipQuad(@Quads.Pts[I * 2], Clip) then
              Consume(Clipper, Iter.IsNewContour);
        end;
    else
      if Clipper.ClipCubic(Iter.Points, Clip) then
        Consume(Clipper, Iter.IsNewContour);
    end;
end;

end.
