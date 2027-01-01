{ skia.geometry - curves of two, three and four points, and ones with a weight (conics):
  where they are, where they turn, and cutting them in parts. After src/core/SkGeometry.h,
  SkGeometry.cpp, src/base/SkBezierCurves.cpp, SkCubics.cpp and SkQuads.cpp of the Skia that
  is in Chromium 150. Copyright 2006 The Android Open Source Project, Copyright 2023 Google
  LLC. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - sorting a cubic into a kind (SkClassifyCubic) is not here: only a graphics card asks. }
unit skia.geometry;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix;

const
  kMaxConicToQuadPOW2 = 5;
  kMaxConicsForArc = 5;

type
  TSkPathDirection = (kSkPathCW, kSkPathCCW);

  { a part of an ellipse or another conic: three points and a weight }
  PSkConic = ^TSkConic;
  TSkConic = record
    Pts: array[0..2] of TSkPoint;
    W: Single;
    { the weight 1 is a parabola }
    procedure SetPts(P: PSkPoint; AWeight: Single); overload;
    procedure SetPts(const P0, P1, P2: TSkPoint; AWeight: Single); overload;
    function EvalAt(T: Single): TSkPoint;
    function EvalTangentAt(T: Single): TSkVector;
    { Dst: two of them. False when that gives something that is no number }
    function ChopAt(T: Single; Dst: PSkConic): Boolean; overload;
    procedure ChopAt(T1, T2: Single; out Dst: TSkConic); overload;
    procedure Chop(Dst: PSkConic);
    { into how many curves of three points it is to be cut, as a power of two }
    function ComputeQuadPOW2(Tolerance: Single): LongInt;
    { Pts has room for 1 + 2 * 2^Pow2 points. The result is the number of curves }
    function ChopIntoQuadsPOW2(Dst: PSkPoint; Pow2: LongInt): LongInt;
    function FindMidTangent: Single;
    function FindXExtrema(out T: Single): Boolean;
    function FindYExtrema(out T: Single): Boolean;
    function ChopAtYExtrema(Dst: PSkConic): Boolean;
    function ComputeTightBounds: TSkRect;
    class function TransformW(P: PSkPoint; Weight: Single; const M: TSkMatrix): Single; static;
    { the part of a circle from one direction to another; Dst has room for kMaxConicsForArc }
    class function BuildUnitArc(const UStart, UStop: TSkVector; Dir: TSkPathDirection;
      const UserMatrix: TSkMatrix; Dst: PSkConic): LongInt; static;
  end;

  { a conic as curves of three points }
  TSkAutoConicToQuads = record
    Pts: array[0..2 shl kMaxConicToQuadPOW2] of TSkPoint;
    Count: LongInt;
    procedure ComputeQuads(P: PSkPoint; Weight, Tolerance: Single);
  end;

{ the roots of A t^2 + B t + C between 0 and 1, both not included }
function SkFindUnitQuadRoots(A, B, C: Single; Roots: PSingle): LongInt;

function SkEvalQuadAt(Src: PSkPoint; T: Single): TSkPoint;
function SkEvalQuadTangentAt(Src: PSkPoint; T: Single): TSkVector;
{ Dst: five points }
procedure SkChopQuadAt(Src, Dst: PSkPoint; T: Single);
procedure SkChopQuadAtHalf(Src, Dst: PSkPoint);
function SkFindQuadExtrema(A, B, C: Single; out T: Single): LongInt;
{ how many times it was cut }
function SkChopQuadAtYExtrema(Src, Dst: PSkPoint): LongInt;
function SkChopQuadAtXExtrema(Src, Dst: PSkPoint): LongInt;
function SkFindQuadMaxCurvature(Src: PSkPoint): Single;
function SkFindQuadMidTangent(Src: PSkPoint): Single;
procedure SkConvertQuadToCubic(Src, Dst: PSkPoint);

{ any of Loc, Tangent and Curvature may be nil }
procedure SkEvalCubicAt(Src: PSkPoint; T: Single; Loc, Tangent, Curvature: PSkPoint);
function SkFindCubicExtrema(A, B, C, D: Single; T: PSingle): LongInt;
{ Dst: seven points, or three for each T and four }
procedure SkChopCubicAt(Src, Dst: PSkPoint; T: Single); overload;
procedure SkChopCubicAt(Src, Dst: PSkPoint; T0, T1: Single); overload;
procedure SkChopCubicAt(Src, Dst: PSkPoint; T: PSingle; Count: LongInt); overload;
procedure SkChopCubicAtHalf(Src, Dst: PSkPoint);
{ cut where it turns, up or down }
function SkChopCubicAtYExtrema(Src, Dst: PSkPoint): LongInt;
function SkChopCubicAtXExtrema(Src, Dst: PSkPoint): LongInt;
{ where it bends the other way }
function SkFindCubicInflections(Src: PSkPoint; T: PSingle): LongInt;
function SkFindCubicMaxCurvature(Src: PSkPoint; T: PSingle): LongInt;
function SkFindCubicCusp(Src: PSkPoint): Single;
function SkFindCubicMidTangent(Src: PSkPoint): Single;
function SkMeasureNonInflectCubicRotation(Pts: PSkPoint): Single;
{ for curves that cross the line only once }
function SkChopMonoCubicAtX(Src: PSkPoint; X: Single; Dst: PSkPoint): Boolean;
function SkChopMonoCubicAtY(Src: PSkPoint; Y: Single; Dst: PSkPoint): Boolean;

{ where a curve of three points, or one of four, is at the height Y. Xs has room for three }
function SkIntersectWithHorizontalLine(Src: PSkPoint; IsCubic: Boolean; Y: Single; Xs: PSingle): LongInt;

function SkMeasureAngleBetweenVectors(const A, B: TSkVector): Single;
function SkFindBisector(const A, B: TSkVector): TSkVector;

implementation

uses Math, libm.singles;

const
  kPi: Single = 3.14159265;
  kRoot2Over2: Single = 0.707106781;

function IsNotMonotonic(A, B, C: Single): Boolean;
var AB, BC: Single;
begin
  { B lies between the others if both steps go the same way }
  AB := A - B;
  BC := B - C;
  if AB < 0 then BC := -BC;
  Result := (AB = 0) or (BC < 0);
end;

function ValidUnitDivide(Numer, Denom: Single; out Ratio: Single): LongInt;
var R: Single;
begin
  { only between 0 and 1, and both not included }
  if Numer < 0 then
  begin
    Numer := -Numer;
    Denom := -Denom;
  end;
  if (Denom = 0) or (Numer = 0) or (Numer >= Denom) then Exit(0);
  R := Numer / Denom;
  { so small that it became 0 }
  if SkIsNaN(R) or (R = 0) then Exit(0);
  Ratio := R;
  Result := 1;
end;

function SkFindUnitQuadRoots(A, B, C: Single; Roots: PSingle): LongInt;
var Discr: Double; R, Q, Temp: Single; Count: LongInt;
begin
  { no curve but a line }
  if A = 0 then Exit(ValidUnitDivide(-C, B, Roots[0]));
  { with doubles, as the difference can be very small }
  Discr := Double(B) * Double(B) - 4 * Double(A) * Double(C);
  { it never gets there }
  if Discr < 0 then Exit(0);
  R := Sqrt(Discr);
  if not SkIsFinite(R) then Exit(0);
  { in this way no two numbers that are nearly the same are taken from each other }
  if B < 0 then Q := -(B - R) / Single(2) else Q := -(B + R) / Single(2);
  Count := ValidUnitDivide(Q, A, Roots[0]);
  Count := Count + ValidUnitDivide(C, Q, Roots[Count]);
  { in rising order, and each only once }
  if Count = 2 then
  begin
    { the smaller one first }
    if Roots[0] > Roots[1] then
    begin
      Temp := Roots[0];
      Roots[0] := Roots[1];
      Roots[1] := Temp;
    end
    else if Roots[0] = Roots[1] then
      Count := 1;
  end;
  Result := Count;
end;

{ three points }

type
  { (A t + B) t + C }
  TQuadCoeff = record
    A, B, C: TSkPoint;
    function Eval(T: Single): TSkPoint;
  end;

{ the fewest multiplications }
function TQuadCoeff.Eval(T: Single): TSkPoint;
begin
  Result.X := (A.X * T + B.X) * T + C.X;
  Result.Y := (A.Y * T + B.Y) * T + C.Y;
end;

function Twice(const P: TSkPoint): TSkPoint; inline;
begin
  Result := P + P;
end;

{ a point between two others }
function Interp(const A, B: TSkPoint; T: Single): TSkPoint; inline;
begin
  Result.X := A.X + (B.X - A.X) * T;
  Result.Y := A.Y + (B.Y - A.Y) * T;
end;

{ the same sum, in another order }
function Mix(const A, B: TSkPoint; T: Single): TSkPoint; inline;
begin
  Result.X := (B.X - A.X) * T + A.X;
  Result.Y := (B.Y - A.Y) * T + A.Y;
end;

function SkEvalQuadAt(Src: PSkPoint; T: Single): TSkPoint;
var Q: TQuadCoeff;
begin
  { the curve as a sum, which is quick to work out }
  Q.C := Src[0];
  Q.B := Twice(Src[1] - Q.C);
  Q.A := Src[2] - Twice(Src[1]) + Q.C;
  Result := Q.Eval(T);
end;

function SkEvalQuadTangentAt(Src: PSkPoint; T: Single): TSkVector;
var A, B: TSkPoint;
begin
  { at an end where two points are one there is no direction: take the whole }
  if ((T = 0) and (Src[0] = Src[1])) or ((T = 1) and (Src[1] = Src[2])) then Exit(Src[2] - Src[0]);
  B := Src[1] - Src[0];
  A := Src[2] - Src[1] - B;
  Result := Twice(A * T + B);
end;

procedure SkChopQuadAt(Src, Dst: PSkPoint; T: Single);
var P0, P1, P2, P01, P12: TSkPoint;
begin
  P0 := Src[0];
  P1 := Src[1];
  P2 := Src[2];
  { the points between the points, and the one between those is on the curve }
  P01 := Interp(P0, P1, T);
  P12 := Interp(P1, P2, T);
  Dst[0] := P0;
  Dst[1] := P01;
  Dst[2] := Interp(P01, P12, T);
  Dst[3] := P12;
  Dst[4] := P2;
end;

{ in the middle }
procedure SkChopQuadAtHalf(Src, Dst: PSkPoint);
begin
  SkChopQuadAt(Src, Dst, 0.5);
end;

{ where it is highest or lowest }
function SkFindQuadExtrema(A, B, C: Single; out T: Single): LongInt;
begin
  T := 0;
  { where the direction downwards is 0 }
  Result := ValidUnitDivide(A - B, A - B - B + C, T);
end;

function SkChopQuadAtYExtrema(Src, Dst: PSkPoint): LongInt;
var A, B, C, T: Single;
begin
  A := Src[0].Y;
  B := Src[1].Y;
  C := Src[2].Y;
  { if B is not between the others, it turns somewhere }
  if IsNotMonotonic(A, B, C) then
  begin
    if ValidUnitDivide(A - B, A - B - B + C, T) <> 0 then
    begin
      SkChopQuadAt(Src, Dst, T);
      { exactly flat there, whatever rounding did }
      Dst[1].Y := Dst[2].Y;
      Dst[3].Y := Dst[2].Y;
      Exit(1);
    end;
    { cannot be cut, so force it to go one way }
    if Abs(Single(A - B)) < Abs(Single(B - C)) then B := A else B := C;
  end;
  { one part only }
  Dst[0].SetXY(Src[0].X, A);
  Dst[1].SetXY(Src[1].X, B);
  Dst[2].SetXY(Src[2].X, C);
  Result := 0;
end;

{ the number of cuts, 0 or 1 }
function SkChopQuadAtXExtrema(Src, Dst: PSkPoint): LongInt;
var A, B, C, T: Single;
begin
  A := Src[0].X;
  B := Src[1].X;
  C := Src[2].X;
  { the same sideways }
  if IsNotMonotonic(A, B, C) then
  begin
    if ValidUnitDivide(A - B, A - B - B + C, T) <> 0 then
    begin
      SkChopQuadAt(Src, Dst, T);
      Dst[1].X := Dst[2].X;
      Dst[3].X := Dst[2].X;
      Exit(1);
    end;
    if Abs(Single(A - B)) < Abs(Single(B - C)) then B := A else B := C;
  end;
  Dst[0].SetXY(A, Src[0].Y);
  Dst[1].SetXY(B, Src[1].Y);
  Dst[2].SetXY(C, Src[2].Y);
  Result := 0;
end;

{ the place with the sharpest turn }
function SkFindQuadMaxCurvature(Src: PSkPoint): Single;
var AX, AY, BX, BY, Numer, Denom: Single;
begin
  AX := Src[1].X - Src[0].X;
  AY := Src[1].Y - Src[0].Y;
  BX := Src[0].X - Src[1].X - Src[1].X + Src[2].X;
  BY := Src[0].Y - Src[1].Y - Src[1].Y + Src[2].Y;
  { where the first and second derivative are at right angles }
  Numer := -(AX * BX + AY * BY);
  Denom := BX * BX + BY * BY;
  { it bends most at one of the ends }
  if Numer <= 0 then Exit(0);
  if Numer >= Denom then Exit(1);
  Result := Numer / Denom;
end;

function SkMeasureAngleBetweenVectors(const A, B: TSkVector): Single;
var Cosine: Single;
begin
  Cosine := A.Dot(B) / Single(Sqrt(Single(A.Dot(A) * B.Dot(B))));
  { rounding could make it a little more than 1 }
  Cosine := SkMax(SkMin(1, Cosine), -1);
  Result := AcosF(Cosine);
end;

function SkFindBisector(const A, B: TSkVector): TSkVector;
var V0, V1: TSkVector; Inv0, Inv1: Single;
begin
  { less than a quarter turn between the two }
  if A.Dot(B) >= 0 then
  begin
    V0 := A;
    V1 := B;
  end
  else if A.Cross(B) >= 0 then
  begin
    { turn both towards each other by a quarter }
    V0.SetXY(-A.Y, A.X);
    V1.SetXY(B.Y, -B.X);
  end
  else
  begin
    V0.SetXY(A.Y, -A.X);
    V1.SetXY(-B.Y, B.X);
  end;
  { both as long as 1, so the sum lies in the middle }
  Inv0 := Single(1) / Single(Sqrt(Single(V0.X * V0.X + V0.Y * V0.Y)));
  Inv1 := Single(1) / Single(Sqrt(Single(V1.X * V1.X + V1.Y * V1.Y)));
  Result.X := V0.X * Inv0 + V1.X * Inv1;
  Result.Y := V0.Y * Inv0 + V1.Y * Inv1;
end;

function SkFindQuadMidTangent(Src: PSkPoint): Single;
var Tan0, Tan1, Bisector: TSkVector; T: Single;
begin
  Tan0 := Src[1] - Src[0];
  Tan1 := Src[2] - Src[1];
  { half of the turn: the direction in the middle }
  Bisector := SkFindBisector(Tan0, -Tan1);
  T := Tan0.Dot(Bisector) / (Tan0 - Tan1).Dot(Bisector);
  { a flat curve has none, so the middle will do }
  if not ((T > 0) and (T < 1)) then T := 0.5;
  Result := T;
end;

procedure SkConvertQuadToCubic(Src, Dst: PSkPoint);
var S0, S1, S2: TSkPoint; Scale: Single;
begin
  { the points of the same curve, written with four }
  Scale := 2.0 / 3.0;
  S0 := Src[0];
  S1 := Src[1];
  S2 := Src[2];
  Dst[0] := S0;
  Dst[1] := S0 + (S1 - S0) * Scale;
  Dst[2] := S2 + (S1 - S2) * Scale;
  Dst[3] := S2;
end;

{ four points }

function EvalCubicDerivative(Src: PSkPoint; T: Single): TSkVector;
var Q: TQuadCoeff;
begin
  { the curve as a sum, from the highest power }
  Q.A := Src[3] + (Src[1] - Src[2]) * 3 - Src[0];
  Q.B := Twice(Src[2] - Twice(Src[1]) + Src[0]);
  Q.C := Src[1] - Src[0];
  Result := Q.Eval(T);
end;

{ the place, the direction and the bend, for those that are asked for }
procedure SkEvalCubicAt(Src: PSkPoint; T: Single; Loc, Tangent, Curvature: PSkPoint);
var A, B, C, D: TSkPoint;
begin
  { the whole sum }
  if Loc <> nil then
  begin
    A := Src[3] + (Src[1] - Src[2]) * 3 - Src[0];
    B := (Src[2] - Twice(Src[1]) + Src[0]) * 3;
    C := (Src[1] - Src[0]) * 3;
    D := Src[0];
    Loc^.X := ((A.X * T + B.X) * T + C.X) * T + D.X;
    Loc^.Y := ((A.Y * T + B.Y) * T + C.Y) * T + D.Y;
  end;
  if Tangent <> nil then
  begin
    { where two points are the same there is no direction, so the next point is used }
    if ((T = 0) and (Src[0] = Src[1])) or ((T = 1) and (Src[2] = Src[3])) then
    begin
      if T = 0 then Tangent^ := Src[2] - Src[0] else Tangent^ := Src[3] - Src[1];
      if Tangent^.IsZero then Tangent^ := Src[3] - Src[0];
    end
    else
      Tangent^ := EvalCubicDerivative(Src, T);
  end;
  { the second derivative without its factor }
  if Curvature <> nil then
  begin
    A := Src[3] + (Src[1] - Src[2]) * 3 - Src[0];
    B := Src[2] - Twice(Src[1]) + Src[0];
    Curvature^ := A * T + B;
  end;
end;

{ where the derivative of one coordinate is 0 }
function SkFindCubicExtrema(A, B, C, D: Single; T: PSingle): LongInt;
var QA, QB, QC: Single;
begin
  { the derivative, divided by three }
  QA := D - A + Single(3) * (B - C);
  QB := Single(2) * (A - B - B + C);
  QC := B - A;
  Result := SkFindUnitQuadRoots(QA, QB, QC, T);
end;

{ at one place }
procedure SkChopCubicAt(Src, Dst: PSkPoint; T: Single);
var P0, P1, P2, P3, AB, BC, CD, ABC, BCD: TSkPoint;
begin
  P0 := Src[0];
  P1 := Src[1];
  P2 := Src[2];
  P3 := Src[3];
  { all of it is before the cut }
  if T = 1 then
  begin
    Dst[0] := P0;
    Dst[1] := P1;
    Dst[2] := P2;
    Dst[3] := P3;
    Dst[4] := P3;
    Dst[5] := P3;
    Dst[6] := P3;
    Exit;
  end;
  { points between points, three times }
  AB := Mix(P0, P1, T);
  BC := Mix(P1, P2, T);
  CD := Mix(P2, P3, T);
  ABC := Mix(AB, BC, T);
  BCD := Mix(BC, CD, T);
  Dst[0] := P0;
  Dst[1] := AB;
  Dst[2] := ABC;
  Dst[3] := Mix(ABC, BCD, T);
  Dst[4] := BCD;
  Dst[5] := CD;
  Dst[6] := P3;
end;

{ at two places at once }
procedure SkChopCubicAt(Src, Dst: PSkPoint; T0, T1: Single);
var P0, P1, P2, P3, AB0, BC0, CD0, ABC0, BCD0, AB1, BC1, CD1, ABC1, BCD1: TSkPoint;
begin
  { kept, as Src and Dst can be the same }
  P3 := Src[3];
  { the last part is only a point }
  if T1 = 1 then
  begin
    SkChopCubicAt(Src, Dst, T0);
    Dst[7] := P3;
    Dst[8] := P3;
    Dst[9] := P3;
    Exit;
  end;
  P0 := Src[0];
  P1 := Src[1];
  P2 := Src[2];
  { once for each T }
  AB0 := Mix(P0, P1, T0);
  BC0 := Mix(P1, P2, T0);
  CD0 := Mix(P2, P3, T0);
  ABC0 := Mix(AB0, BC0, T0);
  BCD0 := Mix(BC0, CD0, T0);
  AB1 := Mix(P0, P1, T1);
  BC1 := Mix(P1, P2, T1);
  CD1 := Mix(P2, P3, T1);
  ABC1 := Mix(AB1, BC1, T1);
  BCD1 := Mix(BC1, CD1, T1);
  Dst[0] := P0;
  Dst[1] := AB0;
  Dst[2] := ABC0;
  Dst[3] := Mix(ABC0, BCD0, T0);
  { the middle part: each half with the T of the other }
  Dst[4] := Mix(ABC0, BCD0, T1);
  Dst[5] := Mix(ABC1, BCD1, T0);
  Dst[6] := Mix(ABC1, BCD1, T1);
  Dst[7] := BCD1;
  Dst[8] := CD1;
  Dst[9] := P3;
end;

{ two cuts at a time, and one more if the number is odd }
procedure SkChopCubicAt(Src, Dst: PSkPoint; T: PSingle; Count: LongInt);
var I: LongInt; T0, T1, Last: Single;
begin
  { no cut: the same curve }
  if Count = 0 then
  begin
    Move(Src^, Dst^, 4 * SizeOf(TSkPoint));
    Exit;
  end;
  I := 0;
  while I < Count - 1 do
  begin
    T0 := T[I];
    T1 := T[I + 1];
    { the T of the whole curve is taken to what is left of it }
    if I <> 0 then
    begin
      Last := T[I - 1];
      T0 := SkPin((T0 - Last) / (Single(1) - Last), 0, 1);
      T1 := SkPin((T1 - Last) / (Single(1) - Last), 0, 1);
    end;
    SkChopCubicAt(Src, Dst, T0, T1);
    { the last part is cut further }
    Dst := Dst + 6;
    Src := Dst;
    Inc(I, 2);
  end;
  if I < Count then
  begin
    T0 := T[I];
    if I <> 0 then
    begin
      Last := T[I - 1];
      T0 := SkPin((T0 - Last) / (Single(1) - Last), 0, 1);
    end;
    SkChopCubicAt(Src, Dst, T0);
  end;
end;

procedure SkChopCubicAtHalf(Src, Dst: PSkPoint);
begin
  SkChopCubicAt(Src, Dst, 0.5);
end;

{ the number of cuts, up to 2 }
function SkChopCubicAtYExtrema(Src, Dst: PSkPoint): LongInt;
var T: array[0..1] of Single; I: LongInt;
begin
  { up to two places where it turns }
  Result := SkFindCubicExtrema(Src[0].Y, Src[1].Y, Src[2].Y, Src[3].Y, @T[0]);
  SkChopCubicAt(Src, Dst, @T[0], Result);
  for I := 1 to Result do
  begin
    { flat where it turns }
    Dst[I * 3 - 1].Y := Dst[I * 3].Y;
    Dst[I * 3 + 1].Y := Dst[I * 3].Y;
  end;
end;

{ the same sideways }
function SkChopCubicAtXExtrema(Src, Dst: PSkPoint): LongInt;
var T: array[0..1] of Single; I: LongInt;
begin
  Result := SkFindCubicExtrema(Src[0].X, Src[1].X, Src[2].X, Src[3].X, @T[0]);
  SkChopCubicAt(Src, Dst, @T[0], Result);
  for I := 1 to Result do
  begin
    Dst[I * 3 - 1].X := Dst[I * 3].X;
    Dst[I * 3 + 1].X := Dst[I * 3].X;
  end;
end;

{ up to two places }
function SkFindCubicInflections(Src: PSkPoint; T: PSingle): LongInt;
var AX, AY, BX, BY, CX, CY: Single;
begin
  { the curve as a sum, without its factors }
  AX := Src[1].X - Src[0].X;
  AY := Src[1].Y - Src[0].Y;
  BX := Src[2].X - Single(2) * Src[1].X + Src[0].X;
  BY := Src[2].Y - Single(2) * Src[1].Y + Src[0].Y;
  CX := Src[3].X + Single(3) * (Src[1].X - Src[2].X) - Src[0].X;
  CY := Src[3].Y + Single(3) * (Src[1].Y - Src[2].Y) - Src[0].Y;
  { where the bend is 0 and goes to the other side }
  Result := SkFindUnitQuadRoots(BX * CY - BY * CX, AX * CY - AY * CX, AX * BY - AY * BX, T);
end;

function SolveCubicPoly(const Coeff: array of Single; T: PSingle): LongInt;
var
  Inva, A, B, C, Q, R, Q3, R2MinusQ3, Third, Theta, Neg2RootQ, Root, Temp: Single;
  I, J: LongInt;
begin
  { the highest part is 0, so it is a simpler one }
  if SkNearlyZero(Coeff[0]) then Exit(SkFindUnitQuadRoots(Coeff[1], Coeff[2], Coeff[3], T));
  Inva := Single(1) / Coeff[0];
  { divided by the first number }
  A := Coeff[1] * Inva;
  B := Coeff[2] * Inva;
  C := Coeff[3] * Inva;
  Q := (A * A - B * Single(3)) / Single(9);
  R := (Single(2) * A * A * A - Single(9) * A * B + Single(27) * C) / Single(54);
  Q3 := Q * Q * Q;
  R2MinusQ3 := R * R - Q3;
  Third := A / Single(3);
  { one or three of them, which this tells }
  if R2MinusQ3 < 0 then
  begin
    { three of them }
    Temp := R / Single(Sqrt(Q3));
    Theta := AcosF(SkPin(Temp, -1, 1));
    Neg2RootQ := Single(-2) * Single(Sqrt(Q));
    Temp := Theta / Single(3);
    T[0] := SkPin(Neg2RootQ * CosF(Temp) - Third, 0, 1);
    Temp := (Theta + Single(2) * kPi) / Single(3);
    T[1] := SkPin(Neg2RootQ * CosF(Temp) - Third, 0, 1);
    Temp := (Theta - Single(2) * kPi) / Single(3);
    T[2] := SkPin(Neg2RootQ * CosF(Temp) - Third, 0, 1);
    { in rising order }
    for I := 2 downto 1 do
      for J := 1 to I do
        if T[J] < T[J - 1] then
        begin
          Temp := T[J];
          T[J] := T[J - 1];
          T[J - 1] := Temp;
        end;
    Result := 1;
    { each only once }
    for I := 1 to 2 do
      if T[I] <> T[Result - 1] then
      begin
        T[Result] := T[I];
        Inc(Result);
      end;
    Exit;
  end;
  { a single one }
  Root := Abs(R) + Single(Sqrt(R2MinusQ3));
  Root := PowF(Root, 0.3333333);
  if R > 0 then Root := -Root;
  { the way of Cardano }
  if Root <> 0 then Root := Root + Q / Root;
  T[0] := SkPin(Root - Third, 0, 1);
  Result := 1;
end;

function SkFindCubicMaxCurvature(Src: PSkPoint; T: PSingle): LongInt;
var CX, CY: array[0..3] of Single; I: LongInt;

  { the derivative times the second one is a sum of its own }
  procedure Formulate(S0, S1, S2, S3: Single; var Coeff: array of Single);
  var A, B, C: Single;
  begin
    { the first derivative times the second one, for one coordinate }
    A := S1 - S0;
    B := S2 - Single(2) * S1 + S0;
    C := S3 + Single(3) * (S1 - S2) - S0;
    Coeff[0] := C * C;
    Coeff[1] := Single(3) * B * C;
    Coeff[2] := Single(2) * B * B + C * A;
    Coeff[3] := A * B;
  end;

begin
  Formulate(Src[0].X, Src[1].X, Src[2].X, Src[3].X, CX);
  Formulate(Src[0].Y, Src[1].Y, Src[2].Y, Src[3].Y, CY);
  { both coordinates together }
  for I := 0 to 3 do CX[I] := CX[I] + CY[I];
  Result := SolveCubicPoly(CX, T);
end;

{ where the curve has a point, or -1 }
function SkFindCubicCusp(Src: PSkPoint): Single;
var
  MaxCurvature: array[0..2] of Single;
  I, Roots: LongInt;
  Precision: Single;

  { both ends of one line on the same side of another }
  function OnSameSide(Test, Line: LongInt): Boolean;
  var Direction: TSkVector; C0, C1: Single;
  begin
    Direction := Src[Line + 1] - Src[Line];
    C0 := Direction.Cross(Src[Test] - Src[Line]);
    C1 := Direction.Cross(Src[Test + 1] - Src[Line]);
    Result := Single(C0 * C1) >= 0;
  end;

begin
  { lines on both ends are needed for a point that sticks out }
  if (Src[0] = Src[1]) or (Src[2] = Src[3]) then Exit(-1);
  { only when both lines cross each other }
  if OnSameSide(0, 2) or OnSameSide(2, 0) then Exit(-1);
  Roots := SkFindCubicMaxCurvature(Src, @MaxCurvature[0]);
  for I := 0 to Roots - 1 do
  begin
    { only within the curve }
    if (MaxCurvature[I] <= 0) or (MaxCurvature[I] >= 1) then Continue;
    Precision := (SkDistanceToSqd(Src[1], Src[0]) + SkDistanceToSqd(Src[2], Src[1]) +
      SkDistanceToSqd(Src[3], Src[2])) * Single(1e-8);
    { it stands still there, compared with its size }
    if EvalCubicDerivative(Src, MaxCurvature[I]).LengthSqd < Precision then Exit(MaxCurvature[I]);
  end;
  Result := -1;
end;

function SolveMidtangent(A, B, C, Discr: Single): Single;
var Q, Q5, T, Root: Single;
begin
  Root := Sqrt(Discr);
  { the way that takes no two nearly equal numbers from each other }
  if B < 0 then Root := -Root;
  Q := Single(-0.5) * (B + Root);
  Q5 := Single(-0.5) * Q * A;
  if Abs(Single(Q * Q + Q5)) < Abs(Single(A * C + Q5)) then T := Q / A else T := C / Q;
  { rounding gave something outside }
  if not ((T > 0) and (T < 1)) then T := 0.5;
  Result := T;
end;

function SkFindCubicMidTangent(Src: PSkPoint): Single;
var
  Tan0, Tan1, Bisector: TSkVector;
  CX, CY: array[0..2] of Single;
  A, B, C, Discr, T: Single;

  procedure Coefficients(P0, P1, P2, P3: Single; var Coeff: array of Single);
  begin
    { added from the last to the first, as there }
    Coeff[0] := -P0 + (Single(3) * P1 + (Single(-3) * P2 + P3));
    Coeff[1] := Single(2) * P0 + (Single(-4) * P1 + Single(2) * P2);
    Coeff[2] := -P0 + P1;
  end;

begin
  { the direction at both ends, from the next point that is not the same }
  if Src[0] = Src[1] then Tan0 := Src[2] - Src[0] else Tan0 := Src[1] - Src[0];
  if Src[2] = Src[3] then Tan1 := Src[3] - Src[1] else Tan1 := Src[3] - Src[2];
  Bisector := SkFindBisector(Tan0, -Tan1);
  { the derivative of the curve }
  Coefficients(Src[0].X, Src[1].X, Src[2].X, Src[3].X, CX);
  Coefficients(Src[0].Y, Src[1].Y, Src[2].Y, Src[3].Y, CY);
  A := CX[0] * Bisector.X + CY[0] * Bisector.Y;
  B := CX[1] * Bisector.X + CY[1] * Bisector.Y;
  C := CX[2] * Bisector.X + CY[2] * Bisector.Y;
  Discr := B * B - Single(4) * A * C;
  if Discr > 0 then Exit(SolveMidtangent(A, B, C, Discr));
  { a full turn: where the tangent is the other way round }
  A := CX[0] * Tan0.X + CY[0] * Tan0.Y;
  B := CX[1] * Tan0.X + CY[1] * Tan0.Y;
  T := 0;
  { the middle if there is no such place }
  if A <> 0 then T := -B / (Single(2) * A);
  if not ((T > 0) and (T < 1)) then T := 0.5;
  Result := T;
end;

{ for curves without a change of the bend }
function SkMeasureNonInflectCubicRotation(Pts: PSkPoint): Single;
var A, B, C: TSkVector;
begin
  A := Pts[1] - Pts[0];
  B := Pts[2] - Pts[1];
  C := Pts[3] - Pts[2];
  { with two points in one place there are only two lines }
  if A.IsZero then Exit(SkMeasureAngleBetweenVectors(B, C));
  if B.IsZero then Exit(SkMeasureAngleBetweenVectors(A, C));
  if C.IsZero then Exit(SkMeasureAngleBetweenVectors(A, B));
  { what is missing to a full turn at both corners }
  Result := Single(2) * kPi - SkMeasureAngleBetweenVectors(A, -B) - SkMeasureAngleBetweenVectors(B, -C);
end;

{ where a cubic is at some height, with doubles }

const
  { the smallest double that is not denormal, and what one more in the last place is }
  kMinNormal = 2.2250738585072014e-308;
  kDoubleEpsilon = 2.2204460492503131e-16;
  { the same of single }
  kFloatEpsilon = 1.1920928955078125e-07;

function NearlyEqualUlps(A, B: Double): Boolean;

  { the power of two that is not more than it }
  function Magnitude(X: Double): Double;
  begin
    PQWord(@X)^ := PQWord(@X)^ and QWord($7FF0000000000000);
    Result := X;
  end;

begin
  Result := (A = B) or
    (Abs(B - A) < Max(Max(Magnitude(A), kMinNormal), Magnitude(B)) * (kDoubleEpsilon * 17));
end;

{ a double counts as a single here, as in the original }
function NearlyZero(X: Double): Boolean; inline;
begin
  Result := (X = 0) or (Abs(X) < kFloatEpsilon);
end;

{ as good as the same }
function NearlyEqual(X, Y: Double): Boolean;
begin
  if NearlyZero(X) then Exit(NearlyZero(Y));
  Result := NearlyEqualUlps(X, Y);
end;

{ what is lost when A * B is rounded }
function ProductError(A, B: Double): Double;
const kSplit = 134217729.0;
var AHigh, ALow, BHigh, BLow, T, P: Double;
begin
  { each number is split in two halves, whose products are exact }
  P := A * B;
  T := kSplit * A;
  AHigh := T - (T - A);
  ALow := A - AHigh;
  T := kSplit * B;
  BHigh := T - (T - B);
  BLow := B - BHigh;
  Result := ((AHigh * BHigh - P) + AHigh * BLow + ALow * BHigh) + ALow * BLow;
end;

{ of A t^2 - 2 B t + C }
function QuadDiscriminant(A, B, C: Double): Double;
var B2, AC: Double;
begin
  { the difference of two numbers that may be nearly the same }
  B2 := B * B;
  AC := A * C;
  Result := B2 - AC;
  { they are not that near }
  if 3 * Abs(Result) >= B2 + AC then Exit;
  { or else what was lost by rounding is added }
  Result := (B2 - AC) + (ProductError(B, B) - ProductError(A, C));
end;

function QuadRootsReal(A, B, C: Double; Roots: PDouble): LongInt;
var Discr, D, R, R0, R1: Double;
begin
  { the curve is so flat that it counts as a line }
  if (A = 0) or (Abs(B / A) >= 1.0e16) then
  begin
    { a line }
    Roots[0] := 0;
    if NearlyZero(B) then Exit(Ord(NearlyZero(C)));
    Roots[0] := -C / B;
    Exit(Ord(SkIsFinite(Roots[0])));
  end;
  B := -0.5 * B;
  Discr := QuadDiscriminant(A, B, C);
  if not SkIsFinite(Discr) or (Discr < 0) then Exit(0);
  { both at the same place }
  if Discr = 0 then
  begin
    R0 := B / A;
    R1 := R0;
  end
  else
  begin
    D := Sqrt(Discr);
    { no numbers that are nearly the same are taken from each other }
    if B > 0 then R := B + D else R := B - D;
    R0 := R / A;
    R1 := C / R;
  end;
  { so near to 0 that it is 0 }
  if NearlyZero(R0) then R0 := 0;
  if NearlyZero(R1) then R1 := 0;
  Result := 0;
  { a root that is no number is left out }
  if SkIsFinite(R0) then
  begin
    Roots[Result] := R0;
    Inc(Result);
  end;
  if SkIsFinite(R1) then
  begin
    Roots[Result] := R1;
    Inc(Result);
  end;
  { the same one twice }
  if (Result = 2) and NearlyEqualUlps(Roots[0], Roots[1]) then Result := 1;
end;

function CubicAt(A, B, C, D, T: Double): Double; inline;
begin
  Result := ((A * T + B) * T + C) * T + D;
end;

{ all real roots, up to three }
function CubicRootsReal(A, B, C, D: Double; Roots: PDouble): LongInt;
var
  InvA, NA, NB, NC, A2, Q, R, R2, Q3, Rest, Third, Theta, Neg2RootQ, Root: Double;
  I: LongInt;
  IsQuadratic: Boolean;
begin
  { the first number is far too small to matter }
  if NearlyZero(B) then IsQuadratic := NearlyZero(A) else IsQuadratic := Abs(A / B) < 1.0e-7;
  if IsQuadratic then Exit(QuadRootsReal(B, C, D, Roots));
  if NearlyZero(D) then
  begin
    { 0 is one of them }
    Result := QuadRootsReal(A, B, C, Roots);
    for I := 0 to Result - 1 do
      if NearlyZero(Roots[I]) then Exit;
    Roots[Result] := 0;
    Inc(Result);
    Exit;
  end;
  if NearlyZero(A + B + C + D) then
  begin
    { 1 is }
    Result := QuadRootsReal(A, A + B, -D, Roots);
    for I := 0 to Result - 1 do
      if NearlyEqualUlps(Roots[I], 1) then Exit;
    Roots[Result] := 1;
    Inc(Result);
    Exit;
  end;
  { divided by the first number }
  InvA := 1 / A;
  NA := B * InvA;
  NB := C * InvA;
  NC := D * InvA;
  A2 := NA * NA;
  Q := (A2 - NB * 3) / 9;
  R := (2 * A2 * NA - 9 * NA * NB + 27 * NC) / 54;
  R2 := R * R;
  Q3 := Q * Q * Q;
  Rest := R2 - Q3;
  { too large to be worked out }
  if not SkIsFinite(Rest) then Exit(0);
  Third := NA / 3;
  { three roots, which an angle gives }
  if Rest < 0 then
  begin
    Theta := ArcCos(Max(-1.0, Min(R / Sqrt(Q3), 1.0)));
    Neg2RootQ := -2 * Sqrt(Q);
    Roots[0] := Neg2RootQ * Cos(Theta / 3) - Third;
    Result := 1;
    Root := Neg2RootQ * Cos((Theta + 2 * Pi) / 3) - Third;
    { each only once }
    if not NearlyEqual(Roots[0], Root) then
    begin
      Roots[Result] := Root;
      Inc(Result);
    end;
    Root := Neg2RootQ * Cos((Theta - 2 * Pi) / 3) - Third;
    if not NearlyEqual(Roots[0], Root) and ((Result = 1) or not NearlyEqual(Roots[1], Root)) then
    begin
      Roots[Result] := Root;
      Inc(Result);
    end;
    { three roots }
    Exit;
  end;
  { only one root }
  NA := Power(Abs(R) + Sqrt(Rest), 1 / 3);
  if R > 0 then NA := -NA;
  if not NearlyZero(NA) then NA := NA + Q / NA;
  Roots[0] := NA - Third;
  Result := 1;
  { or one that counts double }
  if not NearlyZero(R2) and NearlyEqualUlps(R2, Q3) then
  begin
    Root := -NA / 2 - Third;
    if not NearlyEqual(Roots[0], Root) then
    begin
      Roots[Result] := Root;
      Inc(Result);
    end;
  end;
end;

{ those from 0 to 1 }
function CubicRootsValidT(A, B, C, D: Double; Roots: PDouble): LongInt;
var All: array[0..2] of Double; Count, Found, I: LongInt; T: Double;

  { 0 and 1 may be found twice }
  function HasNot(Value: Double): Boolean;
  var K: LongInt;
  begin
    for K := 0 to Min(Count, 2) - 1 do
      if ((Value = 1) and NearlyEqualUlps(Roots[K], 1)) or ((Value = 0) and NearlyZero(Roots[K])) then
        Exit(False);
    Result := True;
  end;

  procedure AddRoot(Value: Double);
  begin
    Roots[Count] := Value;
    Inc(Count);
  end;

begin
  { all of them first, and then those that fit }
  Found := CubicRootsReal(A, B, C, D, @All[0]);
  Count := 0;
  for I := 0 to Found - 1 do
  begin
    { one after the other }
    T := All[I];
    if (T <= 1.00005) and ((T >= 1.0) or NearlyEqualUlps(T, 1.0)) then
    begin
      if HasNot(1) then AddRoot(1);
    end
    else if (T >= -0.00005) and ((T <= 0.0) or NearlyZero(T)) then
    begin
      if HasNot(0) then AddRoot(0);
    end
    else if (T > 0.0) and (T < 1.0) then
      AddRoot(T);
  end;
  Result := Count;
end;

{ the same, by halving; slower, and it always gets there }
function CubicSearchRootsValidT(A, B, C, D: Double; Roots: PDouble): LongInt;

  function ApproximatelyZero(X: Double): Boolean;
  begin
    Result := Abs(X) < 0.00000001;
  end;

  function Search(Start, Stop: Double): Double;
  var LeftValue, RightValue, Step, Value: Double; I: LongInt;
  begin
    { it is at one end already }
    LeftValue := CubicAt(A, B, C, D, Start);
    if ApproximatelyZero(LeftValue) then Exit(Start);
    RightValue := CubicAt(A, B, C, D, Stop);
    if not SkIsFinite(LeftValue) or not SkIsFinite(RightValue) then Exit(-1);
    { both ends on the same side: no root in between }
    if ((LeftValue > 0) and (RightValue > 0)) or ((LeftValue < 0) and (RightValue < 0)) then Exit(-1);
    for I := 1 to 1000 do
    begin
      Step := (Start + Stop) / 2;
      Value := CubicAt(A, B, C, D, Step);
      if ApproximatelyZero(Value) then Exit(Step);
      if ((Value < 0) and (LeftValue < 0)) or ((Value > 0) and (LeftValue > 0)) then
        { the half in which it changes its sign }
        Start := Step
      else
        Stop := Step;
    end;
    Result := -1;
  end;

var
  Regions: array[0..3] of Double;
  Extrema, Valid: array[0..1] of Double;
  I, Count, ValidCount, Found: LongInt;
  Root: Double;
begin
  { it has to be cut where it turns, so that each part has one root at most }
  if not (SkIsFinite(A) and SkIsFinite(B) and SkIsFinite(C) and SkIsFinite(D)) then Exit(0);
  Count := QuadRootsReal(3 * A, 2 * B, C, @Extrema[0]);
  ValidCount := 0;
  Valid[0] := 0;
  Valid[1] := 0;
  for I := 0 to Count - 1 do
    if (Extrema[I] >= 0) and (Extrema[I] <= 1.0) then
    begin
      Valid[ValidCount] := Extrema[I];
      Inc(ValidCount);
    end;
  { the places that split it, and both ends }
  Regions[0] := 0;
  Regions[1] := 0;
  Regions[2] := 0;
  Regions[3] := 1;
  if ValidCount = 1 then Regions[2] := Valid[0];
  if ValidCount = 2 then
  begin
    Regions[1] := Min(Valid[0], Valid[1]);
    Regions[2] := Max(Valid[0], Valid[1]);
  end;
  { one search in each part }
  Found := 0;
  for I := 2 - ValidCount to 2 do
  begin
    Root := Search(Regions[I], Regions[I + 1]);
    { only if it was not found before }
    if (Root >= 0) and ((Found < 1) or not ApproximatelyZero(Roots[0] - Root)) and
      ((Found < 2) or not ApproximatelyZero(Roots[1] - Root)) then
    begin
      Roots[Found] := Root;
      Inc(Found);
    end;
  end;
  Result := Found;
end;

{ where one coordinate has the value Intercept }
function FirstAxisIntersection(P0, P1, P2, P3, Intercept: Double; out Solution: Double): Boolean;
var A, B, C, D: Double; Roots: array[0..2] of Double; Count: LongInt;

  function TakeFirst(Count: LongInt): Boolean;
  var I: LongInt;
  begin
    for I := 0 to Count - 1 do
      { checked, as rounding could have led somewhere else }
      if Abs(CubicAt(A, B, C, D, Roots[I])) < 0.00001 then
      begin
        Solution := Roots[I];
        Exit(True);
      end;
    Result := False;
  end;

begin
  Solution := 0;
  { the curve as a sum, moved so that 0 is what is looked for }
  A := -P0 + 3 * P1 - 3 * P2 + P3;
  B := 3 * P0 - 6 * P1 + 3 * P2;
  C := -3 * P0 + 3 * P1;
  D := P0 - Intercept;
  Count := CubicRootsValidT(A, B, C, D, @Roots[0]);
  { no root that way: none the other way either }
  if Count = 0 then Exit(False);
  { quick first, and the slow way only if that is not good }
  Result := TakeFirst(Count) or TakeFirst(CubicSearchRootsValidT(A, B, C, D, @Roots[0]));
end;

procedure SubdivideCubic(Src: PSkPoint; T: Double; Dst: PSkPoint);

  procedure Split(P0, P1, P2, P3: Double; Coordinate: PSingle);
  var P01, P12, P23, P012, P123: Double;

    function Between(A, B: Double): Double;
    begin
      Result := A + (B - A) * T;
    end;

  begin
    { points between points, three times }
    P01 := Between(P0, P1);
    P12 := Between(P1, P2);
    P23 := Between(P2, P3);
    P012 := Between(P01, P12);
    P123 := Between(P12, P23);
    { every other number is of the other axis }
    Coordinate[0] := P0;
    Coordinate[2] := P01;
    Coordinate[4] := P012;
    Coordinate[6] := Between(P012, P123);
    Coordinate[8] := P123;
    Coordinate[10] := P23;
    Coordinate[12] := P3;
  end;

begin
  { both coordinates by themselves }
  Split(Src[0].X, Src[1].X, Src[2].X, Src[3].X, @Dst[0].X);
  Split(Src[0].Y, Src[1].Y, Src[2].Y, Src[3].Y, @Dst[0].Y);
end;

{ False: no such place was found }
function SkChopMonoCubicAtY(Src: PSkPoint; Y: Single; Dst: PSkPoint): Boolean;
var T: Double;
begin
  Result := FirstAxisIntersection(Src[0].Y, Src[1].Y, Src[2].Y, Src[3].Y, Y, T);
  { with a double for T, as this has to be exact }
  if Result then SubdivideCubic(Src, T, Dst);
end;

function SkChopMonoCubicAtX(Src: PSkPoint; X: Single; Dst: PSkPoint): Boolean;
var T: Double;
begin
  Result := FirstAxisIntersection(Src[0].X, Src[1].X, Src[2].X, Src[3].X, X, T);
  if Result then SubdivideCubic(Src, T, Dst);
end;

{ conics }

type
  TConicCoeff = record
    Numer: TQuadCoeff;
    DA, DB: Single;
    procedure Init(const Conic: TSkConic);
    function Denom(T: Single): Single;
    function Eval(T: Single): TSkPoint;
  end;

{ on 0 or on 1 if it is as good as there }
function PinTRange(T: Double): Double;
begin
  if Single(T + 1.0) = 1 then Exit(0);
  if Single(T) = 1 then Exit(1);
  Result := T;
end;

{ how often a line to the side meets the curve, for hit tests }
function SkIntersectWithHorizontalLine(Src: PSkPoint; IsCubic: Boolean; Y: Single; Xs: PSingle): LongInt;
var
  AX, BX, CX, AY, BY, CY, T: Double;
  Roots: array[0..2] of Double;
  I, Count: LongInt;
begin
  if IsCubic then
  begin
    { the curve as a sum, sideways and down }
    AX := -Double(Src[0].X) + 3 * Double(Src[1].X) - 3 * Double(Src[2].X) + Src[3].X;
    BX := 3 * Double(Src[0].X) - 6 * Double(Src[1].X) + 3 * Double(Src[2].X);
    CX := -3 * Double(Src[0].X) + 3 * Double(Src[1].X);
    AY := -Double(Src[0].Y) + 3 * Double(Src[1].Y) - 3 * Double(Src[2].Y) + Src[3].Y;
    BY := 3 * Double(Src[0].Y) - 6 * Double(Src[1].Y) + 3 * Double(Src[2].Y);
    CY := -3 * Double(Src[0].Y) + 3 * Double(Src[1].Y);
    Count := CubicRootsReal(AY, BY, CY, Double(Src[0].Y) - Y, @Roots[0]);
  end
  else
  begin
    { three points }
    AX := 0;
    BX := Double(Src[0].X) - 2 * Double(Src[1].X) + Src[2].X;
    CX := -2 * (Double(Src[0].X) - Src[1].X);
    AY := Double(Src[0].Y) - 2 * Double(Src[1].Y) + Src[2].Y;
    BY := -2 * (Double(Src[0].Y) - Src[1].Y);
    Count := QuadRootsReal(AY, BY, Double(Src[0].Y) - Y, @Roots[0]);
  end;
  Result := 0;
  for I := 0 to Count - 1 do
  begin
    { only what is within the curve counts }
    T := PinTRange(Roots[I]);
    if (T >= 0) and (T <= 1) then
    begin
      { where it is sideways at that height }
      Xs[Result] := CubicAt(AX, BX, CX, Src[0].X, T);
      Inc(Result);
    end;
  end;
end;

procedure TConicCoeff.Init(const Conic: TSkConic);
var P1W: TSkPoint;
begin
  { a conic is one curve divided by another }
  P1W := Conic.Pts[1] * Conic.W;
  Numer.C := Conic.Pts[0];
  Numer.A := Conic.Pts[2] - Twice(P1W) + Conic.Pts[0];
  Numer.B := Twice(P1W - Conic.Pts[0]);
  DB := (Conic.W - Single(1)) + (Conic.W - Single(1));
  DA := Single(0) - DB;
end;

{ what everything is divided by }
function TConicCoeff.Denom(T: Single): Single;
begin
  Result := (DA * T + DB) * T + Single(1);
end;

{ the point at T }
function TConicCoeff.Eval(T: Single): TSkPoint;
var N: TSkPoint; D: Single;
begin
  N := Numer.Eval(T);
  D := Denom(T);
  { the weight takes its part here }
  Result.X := N.X / D;
  Result.Y := N.Y / D;
end;

{ the same in two forms }
procedure TSkConic.SetPts(P: PSkPoint; AWeight: Single);
begin
  SetPts(P[0], P[1], P[2], AWeight);
end;

procedure TSkConic.SetPts(const P0, P1, P2: TSkPoint; AWeight: Single);
begin
  Pts[0] := P0;
  Pts[1] := P1;
  Pts[2] := P2;
  { with 1 it is a curve of three points }
  if (AWeight > 0) and SkIsFinite(AWeight) then W := AWeight else W := 1;
end;

function TSkConic.EvalAt(T: Single): TSkPoint;
var Coeff: TConicCoeff;
begin
  Coeff.Init(Self);
  Result := Coeff.Eval(T);
end;

function TSkConic.EvalTangentAt(T: Single): TSkVector;
var P20, P10: TSkPoint; Q: TQuadCoeff;
begin
  { at an end with two points in one place there is no direction }
  if ((T = 0) and (Pts[0] = Pts[1])) or ((T = 1) and (Pts[1] = Pts[2])) then Exit(Pts[2] - Pts[0]);
  P20 := Pts[2] - Pts[0];
  P10 := Pts[1] - Pts[0];
  Q.C := P10 * W;
  { the derivative without its denominator, which changes only the length }
  Q.A := P20 * W - P20;
  Q.B := P20 - Q.C - Q.C;
  Result := Q.Eval(T);
end;

{ cuts it into two }
function TSkConic.ChopAt(T: Single; Dst: PSkConic): Boolean;
var
  P0, P1, P2: TSkPoint3;
  AB, ABC, BC: TSkPoint3;
  Src: TSkConic;
  Root: Single;
  I, K: LongInt;

  { a number between two others }
  function Lerp(A, B: Single): Single;
  begin
    Result := A + (B - A) * T;
  end;

  function Lerp3(const A, B: TSkPoint3): TSkPoint3;
  begin
    Result.X := Lerp(A.X, B.X);
    Result.Y := Lerp(A.Y, B.Y);
    Result.Z := Lerp(A.Z, B.Z);
  end;

  { back to a point of the plane }
  function Project(const P: TSkPoint3): TSkPoint;
  begin
    Result.X := P.X / P.Z;
    Result.Y := P.Y / P.Z;
  end;

begin
  { a copy, as Dst may be this one }
  Src := Self;
  { with the weight as a third number, so that it can be cut like a curve of three points }
  P0 := TSkPoint3.Make(Src.Pts[0].X, Src.Pts[0].Y, 1);
  P1 := TSkPoint3.Make(Src.Pts[1].X * W, Src.Pts[1].Y * W, W);
  P2 := TSkPoint3.Make(Src.Pts[2].X, Src.Pts[2].Y, 1);
  AB := Lerp3(P0, P1);
  BC := Lerp3(P1, P2);
  ABC := Lerp3(AB, BC);
  Dst[0].Pts[0] := Src.Pts[0];
  Dst[0].Pts[1] := Project(AB);
  Dst[0].Pts[2] := Project(ABC);
  Dst[1].Pts[0] := Dst[0].Pts[2];
  Dst[1].Pts[1] := Project(BC);
  Dst[1].Pts[2] := Src.Pts[2];
  { in the usual form the first and the last weight are 1 }
  Root := Sqrt(ABC.Z);
  Dst[0].W := AB.Z / Root;
  Dst[1].W := BC.Z / Root;
  { False if a number got too large }
  Result := SkIsFinite(Dst[0].W, Dst[1].W);
  for I := 0 to 1 do
    for K := 0 to 2 do
      Result := Result and Dst[I].Pts[K].IsFinite;
end;

{ the part between two places }
procedure TSkConic.ChopAt(T1, T2: Single; out Dst: TSkConic);
var
  Pair: array[0..1] of TSkConic;
  Coeff: TConicCoeff;
  A, B, C, D: TSkPoint;
  AZ, BZ, CZ, DZ, MidT: Single;
begin
  { only one cut is needed if a part begins or ends the curve }
  if (T1 = 0) or (T2 = 1) then
  begin
    if (T1 = 0) and (T2 = 1) then
    begin
      Dst := Self;
      Exit;
    end;
    if T1 <> 0 then
    begin
      if ChopAt(T1, @Pair[0]) then
      begin
        Dst := Pair[1];
        Exit;
      end;
    end
    else if ChopAt(T2, @Pair[0]) then
    begin
      Dst := Pair[0];
      Exit;
    end;
  end;
  { both ends and the middle, each before the division }
  Coeff.Init(Self);
  A := Coeff.Numer.Eval(T1);
  AZ := Coeff.Denom(T1);
  MidT := (T1 + T2) / Single(2);
  D := Coeff.Numer.Eval(MidT);
  DZ := Coeff.Denom(MidT);
  C := Coeff.Numer.Eval(T2);
  CZ := Coeff.Denom(T2);
  { the point between the ends, from the middle that has to come out }
  B := Twice(D) - (A + C) * 0.5;
  BZ := (DZ + DZ) - (AZ + CZ) * Single(0.5);
  Dst.Pts[0] := TSkPoint.Make(A.X / AZ, A.Y / AZ);
  Dst.Pts[1] := TSkPoint.Make(B.X / BZ, B.Y / BZ);
  Dst.Pts[2] := TSkPoint.Make(C.X / CZ, C.Y / CZ);
  Dst.W := BZ / Single(Sqrt(Single(AZ * CZ)));
end;

{ cut in the middle }
procedure TSkConic.Chop(Dst: PSkConic);
var
  Src: TSkConic;
  Scale, NewW: Single;
  WP1, M: TSkPoint;
  W2, ScaleHalf: Double;
begin
  Src := Self;
  { the middle is the same for all, so it needs no roots }
  Scale := Single(1) / (Single(1) + Src.W);
  { the weight of a half }
  NewW := Sqrt(Single(Single(0.5) + Src.W * Single(0.5)));
  WP1 := Src.Pts[1] * Src.W;
  M := (Src.Pts[0] + Twice(WP1) + Src.Pts[2]) * Scale * 0.5;
  { too large for short numbers, so once more with doubles }
  if not M.IsFinite then
  begin
    W2 := Double(Src.W) * 2;
    ScaleHalf := 1 / (1 + Double(Src.W)) * 0.5;
    M.X := (Src.Pts[0].X + W2 * Src.Pts[1].X + Src.Pts[2].X) * ScaleHalf;
    M.Y := (Src.Pts[0].Y + W2 * Src.Pts[1].Y + Src.Pts[2].Y) * ScaleHalf;
  end;
  Dst[0].Pts[0] := Src.Pts[0];
  Dst[0].Pts[1] := (Src.Pts[0] + WP1) * Scale;
  Dst[0].Pts[2] := M;
  Dst[1].Pts[0] := M;
  Dst[1].Pts[1] := (WP1 + Src.Pts[2]) * Scale;
  Dst[1].Pts[2] := Src.Pts[2];
  Dst[0].W := NewW;
  Dst[1].W := NewW;
end;

{ no shape has such a weight }
function IsBadConicWeight(W: Single): Boolean;
begin
  Result := (W < 0) or not SkIsFinite(W);
end;

{ into how many parabolas it must be cut to look the same }
function TSkConic.ComputeQuadPOW2(Tolerance: Single): LongInt;
var A, K, X, Y, Error: Single;
begin
  if (Tolerance < 0) or not SkIsFinite(Tolerance) or not SkArePointsFinite(@Pts[0], 3) or
    IsBadConicWeight(W) then Exit(0);
  { how far the curve of three points is from this one }
  A := W - Single(1);
  K := A / (Single(4) * (Single(2) + A));
  X := K * (Pts[0].X - Single(2) * Pts[1].X + Pts[2].X);
  Y := K * (Pts[0].Y - Single(2) * Pts[1].Y + Pts[2].Y);
  Error := Sqrt(Single(X * X + Y * Y));
  Result := 0;
  while (Result < kMaxConicToQuadPOW2) and not (Error <= Tolerance) do
  begin
    { each halving makes the error a quarter }
    Error := Error * Single(0.25);
    Inc(Result);
  end;
end;

function IsBetween(A, B, C: Single): Boolean;
begin
  Result := Single((A - B) * (C - B)) <= 0;
end;

{ all points but the first }
function SubdivideConic(const Src: TSkConic; Dst: PSkPoint; Level: LongInt): PSkPoint;
var Parts: array[0..1] of TSkConic; StartY, EndY, MidY, Closer: Single;
begin
  if Level = 0 then
  begin
    Dst[0] := Src.Pts[1];
    Dst[1] := Src.Pts[2];
    Exit(Dst + 2);
  end;
  { in two, each of which is cut again }
  Src.Chop(@Parts[0]);
  StartY := Src.Pts[0].Y;
  EndY := Src.Pts[2].Y;
  if IsBetween(StartY, Src.Pts[1].Y, EndY) then
  begin
    { what goes one way is to do so in parts as well, whatever the rounding }
    MidY := Parts[0].Pts[2].Y;
    if not IsBetween(StartY, MidY, EndY) then
    begin
      if Abs(Single(MidY - StartY)) < Abs(Single(MidY - EndY)) then Closer := StartY else Closer := EndY;
      Parts[0].Pts[2].Y := Closer;
      Parts[1].Pts[0].Y := Closer;
    end;
    if not IsBetween(StartY, Parts[0].Pts[1].Y, Parts[0].Pts[2].Y) then Parts[0].Pts[1].Y := StartY;
    if not IsBetween(Parts[1].Pts[0].Y, Parts[1].Pts[1].Y, EndY) then Parts[1].Pts[1].Y := EndY;
  end;
  { each half is cut again }
  Dst := SubdivideConic(Parts[0], Dst, Level - 1);
  Result := SubdivideConic(Parts[1], Dst, Level - 1);
end;

{ the number of parabolas }
function TSkConic.ChopIntoQuadsPOW2(Dst: PSkPoint; Pow2: LongInt): LongInt;
var Parts: array[0..1] of TSkConic; I, Count: LongInt; IsLine: Boolean;
begin
  { it is made one curve, and not many wrong ones }
  if IsBadConicWeight(W) then Pow2 := 0;
  Dst[0] := Pts[0];
  IsLine := False;
  if Pow2 = kMaxConicToQuadPOW2 then
  begin
    { a sharp turn: two lines }
    Chop(@Parts[0]);
    if SkPointsNearlyEqual(Parts[0].Pts[1], Parts[0].Pts[2]) and
      SkPointsNearlyEqual(Parts[1].Pts[0], Parts[1].Pts[1]) then
    begin
      Dst[1] := Parts[0].Pts[1];
      Dst[2] := Parts[0].Pts[1];
      Dst[3] := Parts[0].Pts[1];
      Dst[4] := Parts[1].Pts[2];
      Pow2 := 1;
      IsLine := True;
    end;
  end;
  { the points one after the other }
  if not IsLine then SubdivideConic(Self, Dst + 1, Pow2);
  { two points for each curve and the one at the start }
  Count := 2 shl Pow2 + 1;
  { numbers that went wrong become the point in the middle }
  if not SkArePointsFinite(Dst, Count) then
    for I := 1 to Count - 2 do Dst[I] := Pts[1];
  Result := 1 shl Pow2;
end;

function TSkConic.FindMidTangent: Single;
var Bisector, VA, VB, VC: TSkVector; A, B, C: Single;
begin
  Bisector := SkFindBisector(Pts[1] - Pts[0], -(Pts[2] - Pts[1]));
  { as for three points, but with the weight }
  VA := (Pts[2] - Pts[0]) * (W - 1);
  VB := (Pts[2] - Pts[0]) - (Pts[1] - Pts[0]) * (W * 2);
  VC := (Pts[1] - Pts[0]) * W;
  A := Bisector.Dot(VA);
  B := Bisector.Dot(VB);
  C := Bisector.Dot(VC);
  Result := SolveMidtangent(A, B, C, B * B - Single(4) * A * C);
end;

{ for one coordinate }
function ConicFindExtrema(P0, P1, P2, W: Single; out T: Single): Boolean;
var P20, P10, WP10: Single; Roots: array[0..1] of Single;
begin
  P20 := P2 - P0;
  P10 := P1 - P0;
  WP10 := W * P10;
  { where the derivative of this one coordinate is 0 }
  Result := SkFindUnitQuadRoots(W * P20 - P20, P20 - Single(2) * WP10, WP10, @Roots[0]) = 1;
  if Result then T := Roots[0] else T := 0;
end;

{ leftmost or rightmost }
function TSkConic.FindXExtrema(out T: Single): Boolean;
begin
  Result := ConicFindExtrema(Pts[0].X, Pts[1].X, Pts[2].X, W, T);
end;

{ highest or lowest }
function TSkConic.FindYExtrema(out T: Single): Boolean;
begin
  Result := ConicFindExtrema(Pts[0].Y, Pts[1].Y, Pts[2].Y, W, T);
end;

{ False if it only goes one way }
function TSkConic.ChopAtYExtrema(Dst: PSkConic): Boolean;
var T, Value: Single;
begin
  if not FindYExtrema(T) or not ChopAt(T, Dst) then Exit(False);
  { exactly flat where it turns }
  Value := Dst[0].Pts[2].Y;
  Dst[0].Pts[1].Y := Value;
  Dst[1].Pts[0].Y := Value;
  Dst[1].Pts[1].Y := Value;
  Result := True;
end;

function TSkConic.ComputeTightBounds: TSkRect;
var Points: array[0..3] of TSkPoint; Count: LongInt; T: Single;
begin
  { the ends, and where it turns }
  Points[0] := Pts[0];
  Points[1] := Pts[2];
  Count := 2;
  if FindXExtrema(T) then
  begin
    Points[Count] := EvalAt(T);
    Inc(Count);
  end;
  if FindYExtrema(T) then
  begin
    Points[Count] := EvalAt(T);
    Inc(Count);
  end;
  { the box of these is the box of the curve }
  Result := TSkRect.BoundsOrEmpty(@Points[0], Count);
end;

{ the weight after a matrix with perspective }
class function TSkConic.TransformW(P: PSkPoint; Weight: Single; const M: TSkMatrix): Single;
var Src: array[0..2] of TSkPoint3; W0, W1, W2: Double;
begin
  if not M.HasPerspective then Exit(Weight);
  Src[0] := TSkPoint3.Make(P[0].X, P[0].Y, 1);
  Src[1] := TSkPoint3.Make(P[1].X * Weight, P[1].Y * Weight, Weight);
  Src[2] := TSkPoint3.Make(P[2].X, P[2].Y, 1);
  { with perspective the weights change as well }
  M.MapHomogeneousPoints(@Src[0], @Src[0], 3);
  W0 := Src[0].Z;
  W1 := Src[1].Z;
  W2 := Src[2].Z;
  { the ends have to have the weight 1 again }
  Result := Sqrt((W1 * W1) / (W0 * W2));
end;

class function TSkConic.BuildUnitArc(const UStart, UStop: TSkVector; Dir: TSkPathDirection;
  const UserMatrix: TSkMatrix; Dst: PSkConic): LongInt;
const
  { the corners round the circle and where it touches }
  kX: array[0..7] of Single = (1, 1, 0, -1, -1, -1, 0, 1);
  kY: array[0..7] of Single = (0, 1, 1, 1, 0, -1, -1, -1);
var
  X, Y, AbsY, DotLast, HalfCos: Single;
  Quadrant, Count, I: LongInt;
  FinalP, LastQ, OffCurve: TSkPoint;
  M: TSkMatrix;

  { goes round again after eight }
  function QuadrantPoint(Index: LongInt): TSkPoint;
  begin
    Result.SetXY(kX[Index and 7], kY[Index and 7]);
  end;

begin
  { turned so that UStart is along x }
  X := SkDotProduct(UStart, UStop);
  Y := SkCrossProduct(UStart, UStop);
  AbsY := Abs(Y);
  { both directions are the same, so there is nothing to draw }
  if (AbsY <= kSkScalarNearlyZero) and (X > 0) and (((Y >= 0) and (Dir = kSkPathCW)) or
    ((Y <= 0) and (Dir = kSkPathCCW))) then Exit(0);
  { the other way round is mirrored first, and mirrored back below }
  if Dir = kSkPathCCW then Y := -Y;
  { how many whole quarters come before the end }
  Quadrant := 0;
  if Y = 0 then
    Quadrant := 2
  else if X = 0 then
  begin
    if Y > 0 then Quadrant := 1 else Quadrant := 3;
  end
  else
  begin
    if Y < 0 then Inc(Quadrant, 2);
    if (X < 0) <> (Y < 0) then Inc(Quadrant);
  end;
  { each quarter is one conic }
  Count := Quadrant;
  for I := 0 to Count - 1 do
    Dst[I].SetPts(QuadrantPoint(I * 2), QuadrantPoint(I * 2 + 1), QuadrantPoint(I * 2 + 2), kRoot2Over2);
  { and what is left }
  FinalP.SetXY(X, Y);
  LastQ := QuadrantPoint(Quadrant * 2);
  DotLast := SkDotProduct(LastQ, FinalP);
  if SkIsNaN(DotLast) then Exit(0);
  if DotLast < 1 then
  begin
    { half way between both, but outside of the circle }
    OffCurve.SetXY(LastQ.X + X, LastQ.Y + Y);
    HalfCos := Sqrt(Single((Single(1) + DotLast) / Single(2)));
    OffCurve.SetLength(Single(1) / HalfCos);
    if not SkPointsNearlyEqual(LastQ, OffCurve) then
    begin
      Dst[Count].SetPts(LastQ, OffCurve, FinalP, HalfCos);
      Inc(Count);
    end;
  end;
  { turned back to where it starts }
  M := TSkMatrix.SinCos(UStart.Y, UStart.X);
  if Dir = kSkPathCCW then M.PreScale(1, -1);
  M.PostConcat(UserMatrix);
  for I := 0 to Count - 1 do M.MapPoints(@Dst[I].Pts[0], @Dst[I].Pts[0], 3);
  Result := Count;
end;

{ for those who only know curves without weights }
procedure TSkAutoConicToQuads.ComputeQuads(P: PSkPoint; Weight, Tolerance: Single);
var Conic: TSkConic;
begin
  Conic.SetPts(P, Weight);
  Count := Conic.ChopIntoQuadsPOW2(@Pts[0], Conic.ComputeQuadPOW2(Tolerance));
end;

end.
