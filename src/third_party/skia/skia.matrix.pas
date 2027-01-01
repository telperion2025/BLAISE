{ skia.matrix - a matrix of 3 by 3 that moves, scales, turns and projects points of a
  plane. After include/core/SkMatrix.h and src/core/SkMatrix.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - what kind a matrix is (`Kind`) is found when it is made, not when it is asked for;
  - a rectangle seen in perspective is cut off just before the eye here, and not by
    way of a path. }
unit skia.matrix;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses base.content_hash, skia.rect;

const
  { what a matrix does: any of these }
  kSkTranslateMask = 1;
  kSkScaleMask = 2;
  kSkAffineMask = 4;
  kSkPerspectiveMask = 8;

  { where the numbers are }
  kMScaleX = 0;
  kMSkewX = 1;
  kMTransX = 2;
  kMSkewY = 3;
  kMScaleY = 4;
  kMTransY = 5;
  kMPersp0 = 6;
  kMPersp1 = 7;
  kMPersp2 = 8;

type
  { which side of a rectangle to fit into another }
  TSkScaleToFit = (kSkFillScaleToFit, kSkStartScaleToFit, kSkCenterScaleToFit, kSkEndScaleToFit);

  PSkMatrix = ^TSkMatrix;
  TSkMatrix = record
  { three rows of three numbers }
  private
    FMat: array[0..8] of Single;
    { which simple kind it is, so that faster ways can be taken }
    FKind: Byte;
    FRectStaysRect: Boolean;
    { has to be called after every change }
    procedure FindKind;
    function GetAt(Index: LongInt): Single; inline;
    function MapPerspective(const P: TSkPoint): TSkPoint;
  public
    class function Identity: TSkMatrix; static;
    procedure AddTo(var Hash: TContentHash);
    { row after row }
    class function MakeAll(ScaleX, SkewX, TransX, SkewY, ScaleY, TransY, Persp0, Persp1,
      Persp2: Single): TSkMatrix; static;
    class function Translate(DX, DY: Single): TSkMatrix; static;
    class function Scale(SX, SY: Single): TSkMatrix; overload; static;
    class function ScaleTranslate(SX, SY, TX, TY: Single): TSkMatrix; static;
    { turned by an angle whose sine and cosine are known }
    class function SinCos(Sine, Cosine: Single): TSkMatrix; overload; static;
    class function RotateDeg(Degrees: Single): TSkMatrix; overload; static;
    { these leave the point Center where it is }
    class function Scale(SX, SY: Single; const Center: TSkPoint): TSkMatrix; overload; static;
    class function SinCos(Sine, Cosine: Single; const Center: TSkPoint): TSkMatrix; overload; static;
    class function RotateDeg(Degrees: Single; const Center: TSkPoint): TSkMatrix; overload; static;
    { A after B: what B makes of a point, A works on }
    class function Concat(const A, B: TSkMatrix): TSkMatrix; static;
    class function RectToRect(const Src, Dst: TSkRect; Fit: TSkScaleToFit;
      out M: TSkMatrix): Boolean; static;
    { the matrix that takes these points, at most four, to those }
    class function PolyToPoly(Src, Dst: PSkPoint; Count: LongInt; out M: TSkMatrix): Boolean; static;
    class operator Equal(const A, B: TSkMatrix): Boolean;
    class operator NotEqual(const A, B: TSkMatrix): Boolean;
    property At[Index: LongInt]: Single read GetAt; default;
    property Kind: Byte read FKind;
    { what is a rectangle along the axes stays that }
    property RectStaysRect: Boolean read FRectStaysRect;
    { the numbers by name }
    function ScaleX: Single; inline;
    function ScaleY: Single; inline;
    function SkewX: Single; inline;
    function SkewY: Single; inline;
    function TransX: Single; inline;
    function TransY: Single; inline;
    function IsIdentity: Boolean; inline;
    function IsTranslate: Boolean; inline;
    function IsScaleTranslate: Boolean; inline;
    function HasPerspective: Boolean; inline;
    function IsFinite: Boolean;
    { no shape is changed, only its size }
    function IsSimilarity: Boolean; overload;
    function IsSimilarity(Tolerance: Single): Boolean; overload;
    function PreservesRightAngles: Boolean;
    { the change comes before what the matrix does, or after it }
    procedure PreConcat(const M: TSkMatrix);
    procedure PostConcat(const M: TSkMatrix);
    procedure PreTranslate(DX, DY: Single);
    procedure PostTranslate(DX, DY: Single);
    procedure PreScale(SX, SY: Single);
    procedure PostScale(SX, SY: Single);
    { divides what comes out }
    procedure PostIDiv(DivX, DivY: LongInt);
    procedure SetTranslateX(X: Single);
    procedure SetTranslateY(Y: Single);
    { False when nothing undoes it }
    function Invert(out Inverse: TSkMatrix): Boolean;
    procedure MapPoints(Dst, Src: PSkPoint; Count: LongInt);
    function MapPoint(const P: TSkPoint): TSkPoint; overload;
    function MapPoint(X, Y: Single): TSkPoint; overload;
    { without moving }
    procedure MapVectors(Dst, Src: PSkPoint; Count: LongInt);
    function MapVector(X, Y: Single): TSkPoint;
    procedure MapHomogeneousPoints(Dst, Src: PSkPoint3; Count: LongInt);
    { the rectangle round what becomes of Src }
    function MapRect(const Src: TSkRect): TSkRect;
    function MapRadius(Radius: Single): Single;
    { how much larger things become, at least or at most; -1 when in perspective }
    function MinScale: Single;
    function MaxScale: Single;
    function MinMaxScales(out Least, Most: Single): Boolean;
    { what is left without the scaling }
    function DecomposeScale(out SX, SY: Single; out Remaining: TSkMatrix): Boolean;
  end;

function SkComputeResScaleForStroking(const M: TSkMatrix): Single;

implementation

uses Math, libm.singles;

const
  { nothing nearer to the eye than this is seen }
  kW0PlaneDistance: Single = 1 / 16384;

{ a sum of products }
function SDot(A, B, C, D: Single): Single; inline; overload;
begin
  Result := A * B + C * D;
end;

function SDot(A, B, C, D, E, F: Single): Single; inline; overload;
begin
  Result := A * B + C * D + E * F;
end;

{ more exact with doubles }
function MulAddMul(A, B, C, D: Single): Single; inline;
begin
  Result := Double(A) * Double(B) + Double(C) * Double(D);
end;

function DCross(A, B, C, D: Double): Double; inline;
begin
  Result := A * B - C * D;
end;

{ True if all of the plane falls onto one line }
function IsDegenerate2x2(ScaleX, SkewX, SkewY, ScaleY: Single): Boolean;
var Dot: Single;
begin
  Dot := ScaleX * ScaleY - SkewX * SkewY;
  { is a square made flat by it? }
  Result := SkNearlyZero(Dot, kSkScalarNearlyZero * kSkScalarNearlyZero);
end;

{ making }

procedure TSkMatrix.FindKind;
var Mask: Byte;
begin
  { the last row is only something else in perspective }
  if (FMat[kMPersp0] <> 0) or (FMat[kMPersp1] <> 0) or (FMat[kMPersp2] <> 1) then
  begin
    FKind := kSkTranslateMask or kSkScaleMask or kSkAffineMask or kSkPerspectiveMask;
    FRectStaysRect := False;
    Exit;
  end;
  Mask := 0;
  if (FMat[kMTransX] <> 0) or (FMat[kMTransY] <> 0) then Mask := kSkTranslateMask;
  if (FMat[kMSkewX] <> 0) or (FMat[kMSkewY] <> 0) then
  begin
    { something that skews counts as scaling as well }
    Mask := Mask or kSkAffineMask or kSkScaleMask;
    { a quarter turn keeps rectangles as well }
    FRectStaysRect := (FMat[kMScaleX] = 0) and (FMat[kMScaleY] = 0) and (FMat[kMSkewX] <> 0) and
      (FMat[kMSkewY] <> 0);
  end
  else
  begin
    { the simple kind }
    if (FMat[kMScaleX] <> 1) or (FMat[kMScaleY] <> 1) then Mask := Mask or kSkScaleMask;
    FRectStaysRect := (FMat[kMScaleX] <> 0) and (FMat[kMScaleY] <> 0);
  end;
  FKind := Mask;
end;

class function TSkMatrix.MakeAll(ScaleX, SkewX, TransX, SkewY, ScaleY, TransY, Persp0, Persp1,
  Persp2: Single): TSkMatrix;
begin
  Result.FMat[kMScaleX] := ScaleX;
  Result.FMat[kMSkewX] := SkewX;
  Result.FMat[kMTransX] := TransX;
  Result.FMat[kMSkewY] := SkewY;
  Result.FMat[kMScaleY] := ScaleY;
  Result.FMat[kMTransY] := TransY;
  Result.FMat[kMPersp0] := Persp0;
  Result.FMat[kMPersp1] := Persp1;
  Result.FMat[kMPersp2] := Persp2;
  Result.FindKind;
end;

class function TSkMatrix.Identity: TSkMatrix;
begin
  Result := MakeAll(1, 0, 0, 0, 1, 0, 0, 0, 1);
end;

{ moved }
class function TSkMatrix.Translate(DX, DY: Single): TSkMatrix;
begin
  Result := MakeAll(1, 0, DX, 0, 1, DY, 0, 0, 1);
end;

{ larger or smaller }
class function TSkMatrix.Scale(SX, SY: Single): TSkMatrix;
begin
  Result := MakeAll(SX, 0, 0, 0, SY, 0, 0, 0, 1);
end;

{ both at once }
class function TSkMatrix.ScaleTranslate(SX, SY, TX, TY: Single): TSkMatrix;
begin
  Result := MakeAll(SX, 0, TX, 0, SY, TY, 0, 0, 1);
end;

{ turned }
class function TSkMatrix.SinCos(Sine, Cosine: Single): TSkMatrix;
begin
  Result := MakeAll(Cosine, -Sine, 0, Sine, Cosine, 0, 0, 0, 1);
end;

procedure SinCosDeg(Degrees: Single; out S, C: Single);
var Radians: Single;
begin
  { from degrees to radians }
  Radians := Degrees * Single(Single(3.14159265) / Single(180));
  S := SinF(Radians);
  C := CosF(Radians);
  { a quarter turn is to be exact }
  if SkNearlyZero(S, 1 / 65536) then S := 0;
  if SkNearlyZero(C, 1 / 65536) then C := 0;
end;

class function TSkMatrix.RotateDeg(Degrees: Single): TSkMatrix;
var S, C: Single;
begin
  SinCosDeg(Degrees, S, C);
  Result := SinCos(S, C);
end;

class function TSkMatrix.Scale(SX, SY: Single; const Center: TSkPoint): TSkMatrix;
begin
  { moved back so that the center stays }
  Result := ScaleTranslate(SX, SY, Center.X - SX * Center.X, Center.Y - SY * Center.Y);
end;

{ turned round Center and not round 0, 0 }
class function TSkMatrix.SinCos(Sine, Cosine: Single; const Center: TSkPoint): TSkMatrix;
var Rest: Single;
begin
  Rest := Single(1) - Cosine;
  Result := MakeAll(Cosine, -Sine, Sine * Center.Y + Rest * Center.X,
    Sine, Cosine, -Sine * Center.X + Rest * Center.Y, 0, 0, 1);
end;

{ the same in degrees }
class function TSkMatrix.RotateDeg(Degrees: Single; const Center: TSkPoint): TSkMatrix;
var S, C: Single;
begin
  SinCosDeg(Degrees, S, C);
  Result := SinCos(S, C, Center);
end;

{ A after B, as in A * B }
class function TSkMatrix.Concat(const A, B: TSkMatrix): TSkMatrix;

  function RowCol(Row, Col: LongInt): Single;
  begin
    Result := A.FMat[Row] * B.FMat[Col] + A.FMat[Row + 1] * B.FMat[Col + 3] +
      A.FMat[Row + 2] * B.FMat[Col + 6];
  end;

var Both: Byte;
begin
  { nothing to multiply }
  if A.IsIdentity then Exit(B);
  if B.IsIdentity then Exit(A);
  { the simple kinds need fewer numbers }
  Both := A.FKind or B.FKind;
  if Both and (kSkAffineMask or kSkPerspectiveMask) = 0 then
    Exit(ScaleTranslate(A.FMat[kMScaleX] * B.FMat[kMScaleX], A.FMat[kMScaleY] * B.FMat[kMScaleY],
      A.FMat[kMScaleX] * B.FMat[kMTransX] + A.FMat[kMTransX],
      A.FMat[kMScaleY] * B.FMat[kMTransY] + A.FMat[kMTransY]));
  { all nine numbers are needed }
  if Both and kSkPerspectiveMask <> 0 then
    Exit(MakeAll(RowCol(0, 0), RowCol(0, 1), RowCol(0, 2), RowCol(3, 0), RowCol(3, 1),
      RowCol(3, 2), RowCol(6, 0), RowCol(6, 1), RowCol(6, 2)));
  { the last row stays 0, 0, 1 }
  Result := MakeAll(
    MulAddMul(A.FMat[kMScaleX], B.FMat[kMScaleX], A.FMat[kMSkewX], B.FMat[kMSkewY]),
    MulAddMul(A.FMat[kMScaleX], B.FMat[kMSkewX], A.FMat[kMSkewX], B.FMat[kMScaleY]),
    MulAddMul(A.FMat[kMScaleX], B.FMat[kMTransX], A.FMat[kMSkewX], B.FMat[kMTransY]) +
      A.FMat[kMTransX],
    MulAddMul(A.FMat[kMSkewY], B.FMat[kMScaleX], A.FMat[kMScaleY], B.FMat[kMSkewY]),
    MulAddMul(A.FMat[kMSkewY], B.FMat[kMSkewX], A.FMat[kMScaleY], B.FMat[kMScaleY]),
    MulAddMul(A.FMat[kMSkewY], B.FMat[kMTransX], A.FMat[kMScaleY], B.FMat[kMTransY]) +
      A.FMat[kMTransY],
    0, 0, 1);
end;

{ so that Src lies in Dst }
class function TSkMatrix.RectToRect(const Src, Dst: TSkRect; Fit: TSkScaleToFit;
  out M: TSkMatrix): Boolean;
var SX, SY, TX, TY, Diff: Single; XLarger: Boolean;
begin
  M := Identity;
  { nothing makes an empty one larger }
  if Src.IsEmpty then Exit(False);
  SX := Dst.Width / Src.Width;
  SY := Dst.Height / Src.Height;
  XLarger := False;
  { both directions by the same factor, so that all of it fits }
  if Fit <> kSkFillScaleToFit then
  begin
    if SX > SY then
    begin
      XLarger := True;
      SX := SY;
    end
    else
      SY := SX;
  end;
  { the left upper corners meet }
  TX := Dst.Left - Src.Left * SX;
  TY := Dst.Top - Src.Top * SY;
  { what is left over goes before it }
  if Fit in [kSkCenterScaleToFit, kSkEndScaleToFit] then
  begin
    if XLarger then
      Diff := Dst.Width - Src.Width * SY
    else
      Diff := Dst.Height - Src.Height * SY;
    if Fit = kSkCenterScaleToFit then Diff := Diff * Single(0.5);
    if XLarger then TX := TX + Diff else TY := TY + Diff;
  end;
  { the same scale in both directions, unless Dst is to be filled }
  M := ScaleTranslate(SX, SY, TX, TY);
  Result := True;
end;

{ the matrix that takes the unit square to these points }
function UnitToPoly(P: PSkPoint; Count: LongInt; out M: TSkMatrix): Boolean;
var
  A1, A2, X0, Y0, X1, Y1, X2, Y2, Denom: Single;

  { whether X is further from 0 than Y }
  function Steeper(X, Y: Single): Boolean;
  begin
    if X > 0 then
    begin
      if Y > 0 then Result := X > Y else Result := X > -Y;
    end
    else if Y > 0 then
      Result := -X > Y
    else
      Result := X < Y;
  end;

  { as good as 0 }
  function IsZero(X: Single): Boolean;
  begin
    { so small that its square is 0 counts as well }
    X := X * X;
    Result := X = 0;
  end;

begin
  Result := True;
  { two points: moved, turned and made larger }
  if Count = 2 then
  begin
    M := TSkMatrix.MakeAll(P[1].Y - P[0].Y, P[1].X - P[0].X, P[0].X, P[0].X - P[1].X,
      P[1].Y - P[0].Y, P[0].Y, 0, 0, 1);
    Exit;
  end;
  { three points can still do without perspective }
  if Count = 3 then
  begin
    M := TSkMatrix.MakeAll(P[2].X - P[0].X, P[1].X - P[0].X, P[0].X, P[2].Y - P[0].Y,
      P[1].Y - P[0].Y, P[0].Y, 0, 0, 1);
    Exit;
  end;
  { four of them need it }
  M := TSkMatrix.Identity;
  X0 := P[2].X - P[0].X;
  Y0 := P[2].Y - P[0].Y;
  X1 := P[2].X - P[1].X;
  Y1 := P[2].Y - P[1].Y;
  X2 := P[2].X - P[3].X;
  Y2 := P[2].Y - P[3].Y;
  { divided by the larger one, as less is lost }
  if Steeper(X2, Y2) then
  begin
    Denom := X1 * Y2 / X2 - Y1;
    if IsZero(Denom) then Exit(False);
    A1 := ((X0 - X1) * Y2 / X2 - Y0 + Y1) / Denom;
  end
  else
  begin
    Denom := X1 - Y1 * X2 / Y2;
    if IsZero(Denom) then Exit(False);
    A1 := (X0 - X1 - (Y0 - Y1) * X2 / Y2) / Denom;
  end;
  if Steeper(X1, Y1) then
  begin
    Denom := Y2 - X2 * Y1 / X1;
    if IsZero(Denom) then Exit(False);
    A2 := (Y0 - Y2 - (X0 - X2) * Y1 / X1) / Denom;
  end
  else
  begin
    Denom := Y2 * X1 / Y1 - X2;
    if IsZero(Denom) then Exit(False);
    A2 := ((Y0 - Y2) * X1 / Y1 - X0 + X2) / Denom;
  end;
  { the four corners of the unit square go to P }
  M := TSkMatrix.MakeAll(A2 * P[3].X + P[3].X - P[0].X, A1 * P[1].X + P[1].X - P[0].X, P[0].X,
    A2 * P[3].Y + P[3].Y - P[0].Y, A1 * P[1].Y + P[1].Y - P[0].Y, P[0].Y, A2, A1, 1);
end;

{ one to four points and where they go }
class function TSkMatrix.PolyToPoly(Src, Dst: PSkPoint; Count: LongInt; out M: TSkMatrix): Boolean;
var Temp, Inverse: TSkMatrix;
begin
  M := Identity;
  case Count of
    { without points nothing changes }
    0: Exit(True);
    1:
    begin
      { one point can only be moved }
      M := Translate(Dst[0].X - Src[0].X, Dst[0].Y - Src[0].Y);
      Exit(True);
    end;
    2..4: ;
  else
    Exit(False);
  end;
  { from the first points to the unit square, and from there to the others }
  if not UnitToPoly(Src, Count, Temp) or not Temp.Invert(Inverse) then Exit(False);
  if not UnitToPoly(Dst, Count, Temp) then Exit(False);
  { and into the second one }
  M := Concat(Temp, Inverse);
  Result := True;
end;

{ number by number }
class operator TSkMatrix.Equal(const A, B: TSkMatrix): Boolean;
var I: LongInt;
begin
  for I := 0 to 8 do
    if A.FMat[I] <> B.FMat[I] then Exit(False);
  Result := True;
end;

class operator TSkMatrix.NotEqual(const A, B: TSkMatrix): Boolean;
begin
  Result := not (A = B);
end;

{ asking }

function TSkMatrix.GetAt(Index: LongInt): Single;
begin
  Result := FMat[Index];
end;

{ one function for each number }
function TSkMatrix.ScaleX: Single;
begin
  Result := FMat[kMScaleX];
end;

function TSkMatrix.ScaleY: Single;
begin
  Result := FMat[kMScaleY];
end;

function TSkMatrix.SkewX: Single;
begin
  Result := FMat[kMSkewX];
end;

function TSkMatrix.SkewY: Single;
begin
  Result := FMat[kMSkewY];
end;

function TSkMatrix.TransX: Single;
begin
  Result := FMat[kMTransX];
end;

function TSkMatrix.TransY: Single;
begin
  Result := FMat[kMTransY];
end;

{ nothing to do at all }
function TSkMatrix.IsIdentity: Boolean;
begin
  Result := FKind = 0;
end;

{ only moved }
function TSkMatrix.IsTranslate: Boolean;
begin
  Result := FKind and not Byte(kSkTranslateMask) = 0;
end;

{ only made larger or smaller and moved, not turned }
function TSkMatrix.IsScaleTranslate: Boolean;
begin
  Result := FKind and (kSkAffineMask or kSkPerspectiveMask) = 0;
end;

{ things far away get smaller }
function TSkMatrix.HasPerspective: Boolean;
begin
  Result := FKind and kSkPerspectiveMask <> 0;
end;

{ no number is too large, and none is missing }
function TSkMatrix.IsFinite: Boolean;
var I: LongInt;
begin
  for I := 0 to 8 do
    if not SkIsFinite(FMat[I]) then Exit(False);
  Result := True;
end;

{ circles stay circles }
function TSkMatrix.IsSimilarity(Tolerance: Single): Boolean;
var MX, MY, SX, SY: Single;
begin
  { moving does not change a shape }
  if IsTranslate then Exit(True);
  if HasPerspective then Exit(False);
  MX := FMat[kMScaleX];
  MY := FMat[kMScaleY];
  { not turned, so both directions need the same factor }
  if FKind and kSkAffineMask = 0 then
    Exit(not SkNearlyZero(MX) and SkNearlyEqual(Abs(MX), Abs(MY)));
  SX := FMat[kMSkewX];
  SY := FMat[kMSkewY];
  if IsDegenerate2x2(MX, SX, SY, MY) then Exit(False);
  { turned, or turned and mirrored }
  Result := (SkNearlyEqual(MX, MY, Tolerance) and SkNearlyEqual(SX, -SY, Tolerance)) or
    (SkNearlyEqual(MX, -MY, Tolerance) and SkNearlyEqual(SX, SY, Tolerance));
end;

function TSkMatrix.IsSimilarity: Boolean;
begin
  Result := IsSimilarity(kSkScalarNearlyZero);
end;

{ the axes stay at a right angle to each other }
function TSkMatrix.PreservesRightAngles: Boolean;
var MX, MY, SX, SY: Single;
begin
  if IsTranslate then Exit(True);
  if HasPerspective then Exit(False);
  MX := FMat[kMScaleX];
  MY := FMat[kMScaleY];
  SX := FMat[kMSkewX];
  SY := FMat[kMSkewY];
  if IsDegenerate2x2(MX, SX, SY, MY) then Exit(False);
  { the two axes are still at a right angle }
  Result := SkNearlyZero(SDot(MX, SX, SY, MY), kSkScalarNearlyZero * kSkScalarNearlyZero);
end;

{ changing }

procedure TSkMatrix.PreConcat(const M: TSkMatrix);
begin
  if not M.IsIdentity then Self := Concat(Self, M);
end;

procedure TSkMatrix.PostConcat(const M: TSkMatrix);
begin
  if not M.IsIdentity then Self := Concat(M, Self);
end;

procedure TSkMatrix.PreTranslate(DX, DY: Single);
begin
  { in perspective all numbers change }
  if HasPerspective then
  begin
    PreConcat(Translate(DX, DY));
    Exit;
  end;
  { only two sums }
  if IsTranslate then
  begin
    FMat[kMTransX] := FMat[kMTransX] + DX;
    FMat[kMTransY] := FMat[kMTransY] + DY;
  end
  else
  begin
    { the move goes through the matrix first }
    FMat[kMTransX] := FMat[kMTransX] + SDot(FMat[kMScaleX], DX, FMat[kMSkewX], DY);
    FMat[kMTransY] := FMat[kMTransY] + SDot(FMat[kMSkewY], DX, FMat[kMScaleY], DY);
  end;
  FindKind;
end;

{ the move is done last, so it is simply added }
procedure TSkMatrix.PostTranslate(DX, DY: Single);
begin
  if HasPerspective then
  begin
    PostConcat(Translate(DX, DY));
    Exit;
  end;
  FMat[kMTransX] := FMat[kMTransX] + DX;
  FMat[kMTransY] := FMat[kMTransY] + DY;
  FindKind;
end;

{ the scale is done first }
procedure TSkMatrix.PreScale(SX, SY: Single);
begin
  if (SX = 1) and (SY = 1) then Exit;
  { the first column by SX, and the second by SY }
  FMat[kMScaleX] := FMat[kMScaleX] * SX;
  FMat[kMSkewY] := FMat[kMSkewY] * SX;
  FMat[kMPersp0] := FMat[kMPersp0] * SX;
  FMat[kMSkewX] := FMat[kMSkewX] * SY;
  FMat[kMScaleY] := FMat[kMScaleY] * SY;
  FMat[kMPersp1] := FMat[kMPersp1] * SY;
  FindKind;
end;

{ the scale is done last }
procedure TSkMatrix.PostScale(SX, SY: Single);
begin
  if (SX = 1) and (SY = 1) then Exit;
  PostConcat(Scale(SX, SY));
end;

{ divided by whole numbers }
procedure TSkMatrix.PostIDiv(DivX, DivY: LongInt);
var InvX, InvY: Single; I: LongInt;
begin
  InvX := Single(1) / DivX;
  InvY := Single(1) / DivY;
  for I := 0 to 2 do
  begin
    { the first row, and the second one }
    FMat[I] := FMat[I] * InvX;
    FMat[I + 3] := FMat[I + 3] * InvY;
  end;
  FindKind;
end;

{ for those who know what they do }
procedure TSkMatrix.SetTranslateX(X: Single);
begin
  FMat[kMTransX] := X;
  FindKind;
end;

procedure TSkMatrix.SetTranslateY(Y: Single);
begin
  FMat[kMTransY] := Y;
  FindKind;
end;

{ False if it can't be undone }
function TSkMatrix.Invert(out Inverse: TSkMatrix): Boolean;
var
  Det, InvDet: Double;
  InvSX, InvSY, InvTX, InvTY: Single;

  { a number of the inverse, from four of the matrix }
  function SCross(A, B, C, D: LongInt): Single;
  var Cross: Single;
  begin
    Cross := FMat[A] * FMat[B] - FMat[C] * FMat[D];
    Result := Double(Cross) * InvDet;
  end;

begin
  Inverse := Identity;
  if IsIdentity then Exit(True);
  { each direction by itself }
  if IsScaleTranslate then
  begin
    if FKind and kSkScaleMask <> 0 then
    begin
      InvSX := Single(1) / FMat[kMScaleX];
      InvSY := Single(1) / FMat[kMScaleY];
      { nothing undoes a scaling by nothing }
      if not SkIsFinite(InvSX, InvSY) then Exit(False);
      InvTX := -FMat[kMTransX] * InvSX;
      InvTY := -FMat[kMTransY] * InvSY;
      if not SkIsFinite(InvTX, InvTY) then Exit(False);
      Inverse := ScaleTranslate(InvSX, InvSY, InvTX, InvTY);
      Exit(True);
    end;
    if not SkIsFinite(FMat[kMTransX], FMat[kMTransY]) then Exit(False);
    { a move is undone by a move back }
    Inverse := Translate(-FMat[kMTransX], -FMat[kMTransY]);
    Exit(True);
  end;
  if HasPerspective then
    { the determinant says whether there is a way back }
    Det := FMat[kMScaleX] * DCross(FMat[kMScaleY], FMat[kMPersp2], FMat[kMTransY], FMat[kMPersp1]) +
      FMat[kMSkewX] * DCross(FMat[kMTransY], FMat[kMPersp0], FMat[kMSkewY], FMat[kMPersp2]) +
      FMat[kMTransX] * DCross(FMat[kMSkewY], FMat[kMPersp1], FMat[kMScaleY], FMat[kMPersp0])
  else
    Det := DCross(FMat[kMScaleX], FMat[kMScaleY], FMat[kMSkewX], FMat[kMSkewY]);
  { flat, so nothing leads back }
  if SkNearlyZero(Single(Det), kSkScalarNearlyZero * kSkScalarNearlyZero * kSkScalarNearlyZero) then
    Exit(False);
  InvDet := 1.0 / Det;
  { from the determinants of the smaller parts }
  if HasPerspective then
    Inverse := MakeAll(
      SCross(kMScaleY, kMPersp2, kMTransY, kMPersp1), SCross(kMTransX, kMPersp1, kMSkewX, kMPersp2),
      SCross(kMSkewX, kMTransY, kMTransX, kMScaleY), SCross(kMTransY, kMPersp0, kMSkewY, kMPersp2),
      SCross(kMScaleX, kMPersp2, kMTransX, kMPersp0), SCross(kMTransX, kMSkewY, kMScaleX, kMTransY),
      SCross(kMSkewY, kMPersp1, kMScaleY, kMPersp0), SCross(kMSkewX, kMPersp0, kMScaleX, kMPersp1),
      SCross(kMScaleX, kMScaleY, kMSkewX, kMSkewY))
  else
    { the last row is known, so six numbers are enough }
    Inverse := MakeAll(FMat[kMScaleY] * InvDet, -FMat[kMSkewX] * InvDet,
      DCross(FMat[kMSkewX], FMat[kMTransY], FMat[kMScaleY], FMat[kMTransX]) * InvDet,
      -FMat[kMSkewY] * InvDet, FMat[kMScaleX] * InvDet,
      DCross(FMat[kMSkewY], FMat[kMTransX], FMat[kMScaleX], FMat[kMTransY]) * InvDet, 0, 0, 1);
  { numbers may have got too large }
  Result := Inverse.IsFinite;
end;

{ using }

function TSkMatrix.MapPerspective(const P: TSkPoint): TSkPoint;
var X, Y, Z: Single;
begin
  X := SDot(P.X, FMat[kMScaleX], P.Y, FMat[kMSkewX]) + FMat[kMTransX];
  Y := SDot(P.X, FMat[kMSkewY], P.Y, FMat[kMScaleY]) + FMat[kMTransY];
  Z := SDot(P.X, FMat[kMPersp0], P.Y, FMat[kMPersp1]) + FMat[kMPersp2];
  { divided by how far away it is }
  if Z <> 0 then Z := Single(1) / Z;
  Result.X := X * Z;
  Result.Y := Y * Z;
end;

procedure TSkMatrix.MapPoints(Dst, Src: PSkPoint; Count: LongInt);
var I: LongInt; X, Y, SX, SY, KX, KY, TX, TY: Single;
begin
  if Count <= 0 then Exit;
  { nothing changes, so a copy will do }
  if FKind = 0 then
  begin
    if Dst <> Src then Move(Src^, Dst^, Count * SizeOf(TSkPoint));
    Exit;
  end;
  if HasPerspective then
  begin
    for I := 0 to Count - 1 do Dst[I] := MapPerspective(Src[I]);
    Exit;
  end;
  TX := FMat[kMTransX];
  TY := FMat[kMTransY];
  { the simple kinds have faster loops of their own }
  if FKind = kSkTranslateMask then
  begin
    for I := 0 to Count - 1 do
    begin
      Dst[I].X := Src[I].X + TX;
      Dst[I].Y := Src[I].Y + TY;
    end;
    Exit;
  end;
  SX := FMat[kMScaleX];
  SY := FMat[kMScaleY];
  { larger and moved }
  if FKind and kSkAffineMask = 0 then
  begin
    for I := 0 to Count - 1 do
    begin
      Dst[I].X := Src[I].X * SX + TX;
      Dst[I].Y := Src[I].Y * SY + TY;
    end;
    Exit;
  end;
  { the general way for the plane }
  KX := FMat[kMSkewX];
  KY := FMat[kMSkewY];
  for I := 0 to Count - 1 do
  begin
    { kept first, as Dst may be the same as Src }
    X := Src[I].X;
    Y := Src[I].Y;
    Dst[I].X := X * SX + Y * KX + TX;
    Dst[I].Y := Y * SY + X * KY + TY;
  end;
end;

{ one point alone }
function TSkMatrix.MapPoint(const P: TSkPoint): TSkPoint;
begin
  MapPoints(@Result, @P, 1);
end;

function TSkMatrix.MapPoint(X, Y: Single): TSkPoint;
var P: TSkPoint;
begin
  P.SetXY(X, Y);
  MapPoints(@Result, @P, 1);
end;

{ a vector has no place, so moves mean nothing to it }
procedure TSkMatrix.MapVectors(Dst, Src: PSkPoint; Count: LongInt);
var Origin: TSkPoint; M: TSkMatrix; I: LongInt;
begin
  if HasPerspective then
  begin
    { a direction is what lies between two points }
    Origin := MapPerspective(TSkPoint.Make(0, 0));
    for I := Count - 1 downto 0 do Dst[I] := MapPerspective(Src[I]) - Origin;
    Exit;
  end;
  { the same matrix without the move }
  M := Self;
  M.FMat[kMTransX] := 0;
  M.FMat[kMTransY] := 0;
  M.FKind := M.FKind and not Byte(kSkTranslateMask);
  M.MapPoints(Dst, Src, Count);
end;

function TSkMatrix.MapVector(X, Y: Single): TSkPoint;
var P: TSkPoint;
begin
  P.SetXY(X, Y);
  MapVectors(@Result, @P, 1);
end;

{ with three coordinates, and not divided yet }
procedure TSkMatrix.MapHomogeneousPoints(Dst, Src: PSkPoint3; Count: LongInt);
var I: LongInt; P: TSkPoint3;
begin
  for I := 0 to Count - 1 do
  begin
    P := Src[I];
    if IsIdentity then
      Dst[I] := P
    else
    begin
      Dst[I].X := SDot(P.X, FMat[kMScaleX], P.Y, FMat[kMSkewX], P.Z, FMat[kMTransX]);
      Dst[I].Y := SDot(P.X, FMat[kMSkewY], P.Y, FMat[kMScaleY], P.Z, FMat[kMTransY]);
      Dst[I].Z := SDot(P.X, FMat[kMPersp0], P.Y, FMat[kMPersp1], P.Z, FMat[kMPersp2]);
    end;
  end;
end;

{ the smallest upright rectangle around the result }
function TSkMatrix.MapRect(const Src: TSkRect): TSkRect;
var
  Quad: array[0..3] of TSkPoint;
  Corners, Seen: array[0..3] of TSkPoint3;
  Shown: array[0..7] of TSkPoint;
  Count, I: LongInt;

  { now it is divided }
  procedure Show(const P: TSkPoint3);
  begin
    Shown[Count].X := P.X / P.Z;
    Shown[Count].Y := P.Y / P.Z;
    Inc(Count);
  end;

  { where the side from A to B goes past the eye }
  procedure ShowCrossing(const A, B: TSkPoint3);
  var T: Single;
  begin
    { how far along the side }
    T := (kW0PlaneDistance - A.Z) / (B.Z - A.Z);
    Show(TSkPoint3.Make(A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T, kW0PlaneDistance));
  end;

begin
  { two corners are enough }
  if IsTranslate then
  begin
    Result.SetLTRB(Src.Left + FMat[kMTransX], Src.Top + FMat[kMTransY],
      Src.Right + FMat[kMTransX], Src.Bottom + FMat[kMTransY]);
    { they may have changed their places }
    Result.Sort;
    Exit;
  end;
  { these two as well }
  if IsScaleTranslate then
  begin
    Result.SetLTRB(Src.Left * FMat[kMScaleX] + FMat[kMTransX],
      Src.Top * FMat[kMScaleY] + FMat[kMTransY], Src.Right * FMat[kMScaleX] + FMat[kMTransX],
      Src.Bottom * FMat[kMScaleY] + FMat[kMTransY]);
    Result.Sort;
    Exit;
  end;
  { the four corners }
  Quad[0].SetXY(Src.Left, Src.Top);
  Quad[1].SetXY(Src.Right, Src.Top);
  Quad[2].SetXY(Src.Right, Src.Bottom);
  Quad[3].SetXY(Src.Left, Src.Bottom);
  if not HasPerspective then
  begin
    MapPoints(@Quad[0], @Quad[0], 4);
    if not TSkRect.Bounds(@Quad[0], 4, Result) then Result.SetLTRB(NaN, NaN, NaN, NaN);
    Exit;
  end;
  { with a third number, which tells how far away they are }
  for I := 0 to 3 do Corners[I] := TSkPoint3.Make(Quad[I].X, Quad[I].Y, 1);
  MapHomogeneousPoints(@Seen[0], @Corners[0], 4);
  Count := 0;
  { around the four sides, but only what is in front of the eye }
  for I := 0 to 3 do
  begin
    if Seen[I].Z >= kW0PlaneDistance then Show(Seen[I]);
    if (Seen[I].Z >= kW0PlaneDistance) <> (Seen[(I + 1) and 3].Z >= kW0PlaneDistance) then
      ShowCrossing(Seen[I], Seen[(I + 1) and 3]);
  end;
  { round all that was found }
  Result := TSkRect.BoundsOrEmpty(@Shown[0], Count);
end;

{ how large a circle gets, on average }
function TSkMatrix.MapRadius(Radius: Single): Single;
var V: array[0..1] of TSkPoint;
begin
  V[0].SetXY(Radius, 0);
  V[1].SetXY(0, Radius);
  MapVectors(@V[0], @V[0], 2);
  { the mean of both directions }
  Result := Sqrt(Single(V[0].Length * V[1].Length));
end;

function TSkMatrix.MinMaxScales(out Least, Most: Single): Boolean;
var A, B, C, BSqd, Half, X, Diff, Temp: Single;
begin
  Least := 1;
  Most := 1;
  { in perspective it is different at each place }
  if HasPerspective then Exit(False);
  if FKind = 0 then Exit(True);
  { not turned, so two of the numbers say it }
  if FKind and kSkAffineMask = 0 then
  begin
    { the scales themselves, without their signs }
    Least := Abs(FMat[kMScaleX]);
    Most := Abs(FMat[kMScaleY]);
    if Least > Most then
    begin
      { the smaller one first }
      Temp := Least;
      Least := Most;
      Most := Temp;
    end;
    Exit(True);
  end;
  { what the square roots of the eigenvalues of the matrix times its transpose are }
  A := SDot(FMat[kMScaleX], FMat[kMScaleX], FMat[kMSkewY], FMat[kMSkewY]);
  B := SDot(FMat[kMScaleX], FMat[kMSkewX], FMat[kMScaleY], FMat[kMSkewY]);
  C := SDot(FMat[kMSkewX], FMat[kMSkewX], FMat[kMScaleY], FMat[kMScaleY]);
  BSqd := B * B;
  { the axes are still at a right angle }
  if BSqd <= kSkScalarNearlyZero * kSkScalarNearlyZero then
  begin
    { the squares of the scales }
    Least := SkMin(A, C);
    Most := SkMax(A, C);
  end
  else
  begin
    { the roots of a square equation }
    Diff := A - C;
    Half := (A + C) * Single(0.5);
    X := Single(Sqrt(Single(Diff * Diff + Single(4) * BSqd))) * Single(0.5);
    Least := Half - X;
    Most := Half + X;
  end;
  if not SkIsFinite(Least, Most) then Exit(False);
  { rounding may have brought it below 0 }
  Least := Sqrt(SkMax(Least, 0));
  Most := Sqrt(SkMax(Most, 0));
  Result := True;
end;

{ -1 if there is none }
function TSkMatrix.MinScale: Single;
var Most: Single;
begin
  if not MinMaxScales(Result, Most) then Result := -1;
end;

function TSkMatrix.MaxScale: Single;
var Least: Single;
begin
  if not MinMaxScales(Least, Result) then Result := -1;
end;

{ takes the scale out and leaves the rest }
function TSkMatrix.DecomposeScale(out SX, SY: Single; out Remaining: TSkMatrix): Boolean;
begin
  SX := 1;
  SY := 1;
  Remaining := Self;
  if HasPerspective then Exit(False);
  { how long the two axes become }
  SX := SkLength(FMat[kMScaleX], FMat[kMSkewY]);
  SY := SkLength(FMat[kMSkewX], FMat[kMScaleY]);
  if not SkIsFinite(SX, SY) or SkNearlyZero(SX) or SkNearlyZero(SY) then Exit(False);
  { what was found is taken out again }
  Remaining.PreScale(Single(1) / SX, Single(1) / SY);
  Result := True;
end;

{ how much larger lines get, to know how fine curves must be }
function SkComputeResScaleForStroking(const M: TSkMatrix): Single;
var SX, SY: Single;
begin
  SX := SkLength(M.ScaleX, M.SkewY);
  SY := SkLength(M.SkewX, M.ScaleY);
  if SkIsFinite(SX, SY) and (SkMax(SX, SY) > 0) then Exit(SkMax(SX, SY));
  Result := 1;
end;

procedure TSkMatrix.AddTo(var Hash: TContentHash);
begin
  Hash.AddBytes(@FMat, SizeOf(FMat));
end;

end.
