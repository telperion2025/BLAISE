{ gfx.cubic_bezier - the curves that say how an animation gets faster and slower. After Chromium 150's
  ui/gfx/geometry/cubic_bezier.h and cubic_bezier.cc. Copyright 2012 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/chromium.txt.

  Such a curve begins at (0, 0) and ends at (1, 1), and two more points pull it into its shape. Across is the time, and
  upwards how far the animation has come.

  What is different here:
  - What only the tools for developers ask for, the range of the curve, is left out. }
unit gfx.cubic_bezier;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  TCubicBezier = record
  private const
    kSplineSamples = 11;
  private
    { the curve as two polynomials: X = AX t^3 + BX t^2 + CX t, and the same for Y }
    AX, BX, CX, AY, BY, CY: Double;
    { how steep it goes on before the beginning and after the end }
    StartGradient, EndGradient: Double;
    { X at some places, so that the search for one begins near it }
    Samples: array[0..kSplineSamples - 1] of Double;
    function SampleX(T: Double): Double; inline;
    function SampleY(T: Double): Double; inline;
    function SlopeX(T: Double): Double; inline;
    function SlopeY(T: Double): Double; inline;
    function SolveX(X, Epsilon: Double): Double;
  public
    class function Create(X1, Y1, X2, Y2: Double): TCubicBezier; static;
    { how far it has come at the time X. Outside of 0 to 1 it goes straight on }
    function Solve(X: Double): Double;
    { how steep it is there }
    function Slope(X: Double): Double;
  end;

implementation

const
  kBezierEpsilon = 1E-7;
  kMaxNewtonIterations = 4;

class function TCubicBezier.Create(X1, Y1, X2, Y2: Double): TCubicBezier;
var
  I: LongInt;
begin
  { The first and the last point are fixed, so the polynomials follow from the two others. }
  Result.CX := 3 * X1;
  Result.BX := 3 * (X2 - X1) - Result.CX;
  Result.AX := 1 - Result.CX - Result.BX;
  Result.CY := 3 * Y1;
  Result.BY := 3 * (Y2 - Y1) - Result.CY;
  Result.AY := 1 - Result.CY - Result.BY;
  { Where a point lies on the end, the other one decides about the direction. }
  if X1 > 0 then Result.StartGradient := Y1 / X1
  else if (Y1 = 0) and (X2 > 0) then Result.StartGradient := Y2 / X2
  else if (Y1 = 0) and (Y2 = 0) then Result.StartGradient := 1
  else Result.StartGradient := 0;
  if X2 < 1 then Result.EndGradient := (Y2 - 1) / (X2 - 1)
  else if (Y2 = 1) and (X1 < 1) then Result.EndGradient := (Y1 - 1) / (X1 - 1)
  else if (Y2 = 1) and (Y1 = 1) then Result.EndGradient := 1
  else Result.EndGradient := 0;
  for I := 0 to kSplineSamples - 1 do Result.Samples[I] := Result.SampleX(I / (kSplineSamples - 1));
end;

function TCubicBezier.SampleX(T: Double): Double;
begin
  Result := ((AX * T + BX) * T + CX) * T;
end;

function TCubicBezier.SampleY(T: Double): Double;
begin
  Result := ((AY * T + BY) * T + CY) * T;
end;

function TCubicBezier.SlopeX(T: Double): Double;
begin
  Result := (3 * AX * T + 2 * BX) * T + CX;
end;

function TCubicBezier.SlopeY(T: Double): Double;
begin
  Result := (3 * AY * T + 2 * BY) * T + CY;
end;

{ Which T has this X? First from the table, then a few steps of Newton, and if these do not get there, halving. }
function TCubicBezier.SolveX(X, Epsilon: Double): Double;
var
  T0, T1, T2, X2, D2, NewtonEpsilon: Double;
  I: LongInt;
begin
  T0 := 0;
  T1 := 1;
  T2 := X;
  for I := 1 to kSplineSamples - 1 do
    if X <= Samples[I] then
    begin
      T1 := I / (kSplineSamples - 1);
      T0 := T1 - 1 / (kSplineSamples - 1);
      T2 := T0 + (T1 - T0) * (X - Samples[I - 1]) / (Samples[I] - Samples[I - 1]);
      Break;
    end;
  NewtonEpsilon := kBezierEpsilon;
  if Epsilon < NewtonEpsilon then NewtonEpsilon := Epsilon;
  for I := 1 to kMaxNewtonIterations do
  begin
    X2 := SampleX(T2) - X;
    if Abs(X2) < NewtonEpsilon then Exit(T2);
    D2 := SlopeX(T2);
    if Abs(D2) < kBezierEpsilon then Break;
    T2 := T2 - X2 / D2;
  end;
  if Abs(SampleX(T2) - X) < Epsilon then Exit(T2);
  { X never falls as T rises, so halving always finds it }
  T2 := (T0 + T1) / 2;
  while T0 < T1 do
  begin
    X2 := SampleX(T2);
    if Abs(X2 - X) < Epsilon then Exit(T2);
    if X > X2 then T0 := T2 else T1 := T2;
    X2 := (T1 + T0) * 0.5;
    { the two are neighbours now }
    if X2 = T2 then Break;
    T2 := X2;
  end;
  Result := T2;
end;

function TCubicBezier.Solve(X: Double): Double;
begin
  if X < 0 then Result := StartGradient * X
  else if X > 1 then Result := 1 + EndGradient * (X - 1)
  else Result := SampleY(SolveX(X, kBezierEpsilon));
end;

function TCubicBezier.Slope(X: Double): Double;
var
  T, DX, DY: Double;
begin
  if X < 0 then X := 0;
  if X > 1 then X := 1;
  T := SolveX(X, kBezierEpsilon);
  DX := SlopeX(T);
  DY := SlopeY(T);
  if (DX = 0) and (DY = 0) then Exit(0);
  { straight up }
  if DX = 0 then Exit(1E9);
  Result := DY / DX;
end;

end.
