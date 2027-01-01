{ skia.m44 - matrices for places with depth. After include/core/SkM44.h, src/core/SkM44.cpp and
  SkMatrixInvert.cpp of the Skia that is in Chromium 150. Copyright 2020 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.m44;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.matrix, skia.rect;

type
  { with depth: four rows of four numbers, column after column }
  TSkM44 = record
    M: array[0..15] of Single;
    class function Identity: TSkM44; static;
    class function Make(const From: TSkMatrix): TSkM44; static;
    { A after B }
    class function Concat(const A, B: TSkM44): TSkM44; static;
    class function Scale(X, Y: Single): TSkM44; static;
    class function RectToRect(const Src, Dst: TSkRect): TSkM44; static;
    class operator Equal(const A, B: TSkM44): Boolean;
    procedure PreConcat(const Other: TSkM44);
    procedure PostConcat(const Other: TSkM44);
    procedure PreTranslate(X, Y: Single; Z: Single = 0);
    procedure PreScale(X, Y: Single);
    procedure PostTranslate(X, Y: Single);
    { False when nothing undoes it }
    function Invert(out Inverse: TSkM44): Boolean;
    { where a point of the plane comes to be, as seen from the front }
    function MapPoint(const P: TSkPoint): TSkPoint;
    function IsFinite: Boolean;
    { without depth }
    function AsM33: TSkMatrix;
  end;

implementation

class function TSkM44.Identity: TSkM44;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    { each fifth number is one on the diagonal }
    Result.M[I] := Ord(I mod 5 = 0);
end;

class function TSkM44.Make(const From: TSkMatrix): TSkM44;
begin
  { the third row and column stay as they are, as there is no depth }
  Result := Identity;
  Result.M[0] := From[0];
  Result.M[4] := From[1];
  Result.M[12] := From[2];
  Result.M[1] := From[3];
  Result.M[5] := From[4];
  Result.M[13] := From[5];
  Result.M[3] := From[6];
  Result.M[7] := From[7];
  Result.M[15] := From[8];
end;

{ A after B }
class function TSkM44.Concat(const A, B: TSkM44): TSkM44;
var
  Row, Column: LongInt;
  S: Single;
begin
  { in this order: the last digits depend on it }
  for Column := 0 to 3 do
    for Row := 0 to 3 do
    begin
      { four products for each number }
      S := Single(A.M[8 + Row] * B.M[Column * 4 + 2]) + Single(A.M[12 + Row] * B.M[Column * 4 + 3]);
      S := Single(A.M[4 + Row] * B.M[Column * 4 + 1]) + S;
      Result.M[Column * 4 + Row] := Single(A.M[Row] * B.M[Column * 4]) + S;
    end;
end;

{ all sixteen have to be the same }
class operator TSkM44.Equal(const A, B: TSkM44): Boolean;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    if A.M[I] <> B.M[I] then
      Exit(False);
  Result := True;
end;

{ Other is done first }
procedure TSkM44.PreConcat(const Other: TSkM44);
begin
  Self := Concat(Self, Other);
end;

{ no change of the depth }
class function TSkM44.Scale(X, Y: Single): TSkM44;
begin
  Result := Identity;
  Result.M[0] := X;
  Result.M[5] := Y;
end;

{ moves and scales Src into Dst }
class function TSkM44.RectToRect(const Src, Dst: TSkRect): TSkM44;
begin
  Result := Identity;
  if Src.IsEmpty then
    Exit;
  { all of it falls into one point }
  if Dst.IsEmpty then
  begin
    Result.M[0] := 0;
    Result.M[5] := 0;
    Result.M[10] := 0;
    Exit;
  end;
  { how much larger, and then moved so that the corners meet }
  Result.M[0] := Dst.Width / Src.Width;
  Result.M[5] := Dst.Height / Src.Height;
  Result.M[12] := Dst.Left - Single(Result.M[0] * Src.Left);
  Result.M[13] := Dst.Top - Single(Result.M[5] * Src.Top);
end;

{ Other is done last }
procedure TSkM44.PostConcat(const Other: TSkM44);
begin
  Self := Concat(Other, Self);
end;

function TSkM44.IsFinite: Boolean;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    if not SkIsFinite(M[I]) then
      Exit(False);
  Result := True;
end;

{ a point with the depth 0 }
function TSkM44.MapPoint(const P: TSkPoint): TSkPoint;
var
  W: Single;
begin
  { with perspective the last number divides the others }
  W := Single(M[3] * P.X) + Single(M[7] * P.Y) + M[15];
  Result.X := (Single(M[0] * P.X) + Single(M[4] * P.Y) + M[12]) / W;
  Result.Y := (Single(M[1] * P.X) + Single(M[5] * P.Y) + M[13]) / W;
end;

function TSkM44.Invert(out Inverse: TSkM44): Boolean;
var
  A: array[0..15] of Double;
  { of each two rows, what they have in two columns }
  B: array[0..11] of Double;
  Determinant: Double;
  I: LongInt;

  function Minor(P, Q, First, Second: LongInt): Double;
  begin
    Result := A[P * 4 + First] * A[Q * 4 + Second] - A[P * 4 + Second] * A[Q * 4 + First];
  end;

const
  kFirst: array[0..5] of Byte = (0, 0, 0, 1, 1, 2);
  kSecond: array[0..5] of Byte = (1, 2, 3, 2, 3, 3);
begin
  { with doubles, as much is lost otherwise }
  for I := 0 to 15 do
    A[I] := M[I];
  for I := 0 to 5 do
  begin
    B[I] := Minor(0, 1, kFirst[I], kSecond[I]);
    B[I + 6] := Minor(2, 3, kFirst[I], kSecond[I]);
  end;
  Determinant := B[0] * B[11] - B[1] * B[10] + B[2] * B[9] + B[3] * B[8] - B[4] * B[7] + B[5] * B[6];
  Inverse := Identity;
  { nothing leads back from a flat one }
  if (Determinant = 0) or not SkIsFinite(Determinant) then
    Exit(False);
  Determinant := 1 / Determinant;
  for I := 0 to 11 do
    B[I] := B[I] * Determinant;
  { from the small determinants of the other rows and columns }
  Inverse.M[0] := A[5] * B[11] - A[6] * B[10] + A[7] * B[9];
  Inverse.M[1] := A[2] * B[10] - A[1] * B[11] - A[3] * B[9];
  Inverse.M[2] := A[13] * B[5] - A[14] * B[4] + A[15] * B[3];
  Inverse.M[3] := A[10] * B[4] - A[9] * B[5] - A[11] * B[3];
  Inverse.M[4] := A[6] * B[8] - A[4] * B[11] - A[7] * B[7];
  Inverse.M[5] := A[0] * B[11] - A[2] * B[8] + A[3] * B[7];
  Inverse.M[6] := A[14] * B[2] - A[12] * B[5] - A[15] * B[1];
  Inverse.M[7] := A[8] * B[5] - A[10] * B[2] + A[11] * B[1];
  Inverse.M[8] := A[4] * B[10] - A[5] * B[8] + A[7] * B[6];
  Inverse.M[9] := A[1] * B[8] - A[0] * B[10] - A[3] * B[6];
  Inverse.M[10] := A[12] * B[4] - A[13] * B[2] + A[15] * B[0];
  Inverse.M[11] := A[9] * B[2] - A[8] * B[4] - A[11] * B[0];
  Inverse.M[12] := A[5] * B[7] - A[4] * B[9] - A[6] * B[6];
  Inverse.M[13] := A[0] * B[9] - A[1] * B[7] + A[2] * B[6];
  Inverse.M[14] := A[13] * B[1] - A[12] * B[3] - A[14] * B[0];
  Inverse.M[15] := A[8] * B[3] - A[9] * B[1] + A[10] * B[0];
  { numbers can still get too large }
  Result := Inverse.IsFinite;
end;

procedure TSkM44.PreTranslate(X, Y, Z: Single);
var
  Row: LongInt;
  S: Single;
begin
  for Row := 0 to 3 do
  begin
    { only the last column changes }
    S := Single(M[8 + Row] * Z) + M[12 + Row];
    S := Single(M[4 + Row] * Y) + S;
    M[12 + Row] := Single(M[Row] * X) + S;
  end;
end;

{ only the first two columns change }
procedure TSkM44.PreScale(X, Y: Single);
var
  Row: LongInt;
begin
  for Row := 0 to 3 do
  begin
    M[Row] := M[Row] * X;
    M[4 + Row] := M[4 + Row] * Y;
  end;
end;

{ the move is done last }
procedure TSkM44.PostTranslate(X, Y: Single);
var
  Column: LongInt;
begin
  for Column := 0 to 3 do
  begin
    { the last row counts too, for perspective }
    M[Column * 4] := Single(X * M[Column * 4 + 3]) + M[Column * 4];
    M[Column * 4 + 1] := Single(Y * M[Column * 4 + 3]) + M[Column * 4 + 1];
  end;
end;

function TSkM44.AsM33: TSkMatrix;
begin
  Result := TSkMatrix.MakeAll(M[0], M[4], M[12], M[1], M[5], M[13], M[3], M[7], M[15]);
end;

end.
