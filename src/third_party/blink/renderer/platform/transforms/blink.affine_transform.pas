{ blink.affine_transform - moving, scaling, turning and slanting, for SVG. After Chromium 150's
  third_party/blink/renderer/platform/transforms/affine_transform.* and parts of core/svg/svg_transform.* there.
  Copyright (C) 2005, 2006 Apple Computer, Inc., 2010 Dirk Schulze, 2013 Google Inc. All rights reserved. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt. What is different here:
  - It is the matrix with the numbers in double precision. One that is flat but in single precision, or that leaves the
    plane, is a TTransform. }
unit blink.affine_transform;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, gfx.transform, skia.m44, skia.matrix;

type
  { x' = A * x + C * y + E, and y' = B * x + D * y + F }
  TAffineTransform = record
  public
    A, B, C, D, E, F: Double;
    class operator Initialize(var M: TAffineTransform);
    class function Create(AA, AB, AC, AD, AE, AF: Double): TAffineTransform; static;
    class function Identity: TAffineTransform; static;
    class function Translation(X, Y: Double): TAffineTransform; static;
    class function Scaling(X, Y: Double): TAffineTransform; static;
    class function From(const M: TTransform): TAffineTransform; static;
    class operator Equal(const M, N: TAffineTransform): Boolean;
    { N, and after that M }
    class operator Multiply(const M, N: TAffineTransform): TAffineTransform;

    { what these do is done before what was there }
    procedure Translate(X, Y: Double);
    procedure Scale(X, Y: Double); overload;
    procedure Scale(By: Double); overload;
    procedure Rotate(Degrees: Double);
    procedure Shear(X, Y: Double);
    procedure SkewX(Degrees: Double);
    procedure SkewY(Degrees: Double);
    procedure PreConcat(const Other: TAffineTransform);
    { and after it }
    procedure PostConcat(const Other: TAffineTransform);
    { as if lengths were larger by this }
    procedure Zoom(By: Double);

    function IsIdentity: Boolean;
    function IsIdentityOrTranslation: Boolean;
    function Determinant: Double;
    function IsInvertible: Boolean;
    { of one that has none it is the one that does nothing }
    function Inverse: TAffineTransform;
    { how much longer a line across or down becomes }
    function XScaleSquared: Double;
    function YScaleSquared: Double;

    function MapPoint(const P: TPointF): TPointF;
    { the rectangle around it }
    function MapRect(const R: TRectF): TRectF;

    function ToTransform: TTransform;
    function ToSkMatrix: TSkMatrix;
    function ToSkM44: TSkM44;
  end;

implementation

uses
  Math, blink.math_functions;

{ Never infinite and never "not a number". }
function ToSingle(X: Double): Single;
begin
  if IsNaN(X) then
    Exit(0);
  Result := ClampToFloat(X);
end;

{ A, B, C, D, E and F as in matrix(a, b, c, d, e, f): X becomes A * X + C * Y + E, and Y becomes B * X + D * Y + F. }
class operator TAffineTransform.Initialize(var M: TAffineTransform);
begin
  M.A := 1;
  M.B := 0;
  M.C := 0;
  M.D := 1;
  M.E := 0;
  M.F := 0;
end;

class function TAffineTransform.Create(AA, AB, AC, AD, AE, AF: Double): TAffineTransform;
begin
  Result.A := AA;
  Result.B := AB;
  Result.C := AC;
  Result.D := AD;
  Result.E := AE;
  Result.F := AF;
end;

class function TAffineTransform.Identity: TAffineTransform;
begin
  Result := Create(1, 0, 0, 1, 0, 0);
end;

class function TAffineTransform.Translation(X, Y: Double): TAffineTransform;
begin
  Result := Create(1, 0, 0, 1, X, Y);
end;

class function TAffineTransform.Scaling(X, Y: Double): TAffineTransform;
begin
  Result := Create(X, 0, 0, Y, 0, 0);
end;

{ What a transform in space does to things in the plane. }
class function TAffineTransform.From(const M: TTransform): TAffineTransform;
begin
  Result := Create(M.RC[0, 0], M.RC[1, 0], M.RC[0, 1], M.RC[1, 1], M.RC[0, 3], M.RC[1, 3]);
end;

class operator TAffineTransform.Equal(const M, N: TAffineTransform): Boolean;
begin
  Result := (M.A = N.A) and (M.B = N.B) and (M.C = N.C) and (M.D = N.D) and (M.E = N.E) and (M.F = N.F);
end;

{ First N, then M. }
class operator TAffineTransform.Multiply(const M, N: TAffineTransform): TAffineTransform;
begin
  if M.IsIdentityOrTranslation then
    Result := Create(N.A, N.B, N.C, N.D, M.E + N.E, M.F + N.F)
  else
    Result := Create(M.A * N.A + M.C * N.B, M.B * N.A + M.D * N.B, M.A * N.C + M.C * N.D, M.B * N.C + M.D * N.D,
      M.A * N.E + M.C * N.F + M.E, M.B * N.E + M.D * N.F + M.F);
end;

{ This and those that follow happen before what is already there, as with several functions in a row in "transform". }
procedure TAffineTransform.Translate(X, Y: Double);
begin
  E := E + (X * A + Y * C);
  F := F + (X * B + Y * D);
end;

procedure TAffineTransform.Scale(X, Y: Double);
begin
  A := A * X;
  B := B * X;
  C := C * Y;
  D := D * Y;
end;

procedure TAffineTransform.Scale(By: Double);
begin
  Scale(By, By);
end;

procedure TAffineTransform.Rotate(Degrees: Double);
var
  Sine, Cosine: Double;
begin
  Degrees := Degrees * (Pi / 180);
  Cosine := Cos(Degrees);
  Sine := Sin(Degrees);
  PreConcat(Create(Cosine, Sine, -Sine, Cosine, 0, 0));
end;

procedure TAffineTransform.Shear(X, Y: Double);
var
  OldA, OldB: Double;
begin
  OldA := A;
  OldB := B;
  A := A + Y * C;
  B := B + Y * D;
  C := C + X * OldA;
  D := D + X * OldB;
end;

procedure TAffineTransform.SkewX(Degrees: Double);
begin
  Shear(Tan(Degrees * (Pi / 180)), 0);
end;

procedure TAffineTransform.SkewY(Degrees: Double);
begin
  Shear(0, Tan(Degrees * (Pi / 180)));
end;

{ Other comes first. }
procedure TAffineTransform.PreConcat(const Other: TAffineTransform);
var
  M: TAffineTransform;
begin
  M := Self * Other;
  Self := M;
end;

{ Other comes last. }
procedure TAffineTransform.PostConcat(const Other: TAffineTransform);
var
  M: TAffineTransform;
begin
  M := Other * Self;
  Self := M;
end;

{ Only the way that things are moved gets longer. }
procedure TAffineTransform.Zoom(By: Double);
begin
  E := E * By;
  F := F * By;
end;

function TAffineTransform.IsIdentity: Boolean;
begin
  Result := IsIdentityOrTranslation and (E = 0) and (F = 0);
end;

function TAffineTransform.IsIdentityOrTranslation: Boolean;
begin
  Result := (A = 1) and (B = 0) and (C = 0) and (D = 1);
end;

function TAffineTransform.Determinant: Double;
begin
  Result := A * D - B * C;
end;

{ neither 0, nor so small that digits are missing, nor too large }
function IsNormal(X: Double): Boolean;
begin
  X := Abs(X);
  Result := (X >= 2.2250738585072014e-308) and (X <= 1.7976931348623157e308);
end;

function TAffineTransform.IsInvertible: Boolean;
begin
  Result := IsNormal(Determinant);
end;

{ The way back, or no change at all if there is none. }
function TAffineTransform.Inverse: TAffineTransform;
var
  Whole: Double;
begin
  if IsIdentityOrTranslation then
    Exit(Translation(-E, -F));
  Whole := Determinant;
  if not IsNormal(Whole) then
    Exit(Identity);
  Result := Create(D / Whole, -B / Whole, -C / Whole, A / Whole, (C * F - D * E) / Whole, (B * E - A * F) / Whole);
end;

function TAffineTransform.XScaleSquared: Double;
begin
  Result := A * A + B * B;
end;

function TAffineTransform.YScaleSquared: Double;
begin
  Result := C * C + D * D;
end;

function TAffineTransform.MapPoint(const P: TPointF): TPointF;
begin
  Result := TPointF.Create(ToSingle(A * P.X + C * P.Y + E), ToSingle(B * P.X + D * P.Y + F));
end;

{ The smallest upright rectangle that holds all four corners. }
function TAffineTransform.MapRect(const R: TRectF): TRectF;
var
  P: array[0..3] of TPointF;
  Left, Top, Right, Bottom: Single;
  I: LongInt;
begin
  if IsIdentityOrTranslation then
    Exit(TRectF.Create(MapPoint(R.Origin), TSizeF.Create(ToSingle(R.Width), ToSingle(R.Height))));
  P[0] := MapPoint(R.Origin);
  P[1] := MapPoint(TPointF.Create(R.Right, R.Y));
  P[2] := MapPoint(TPointF.Create(R.Right, R.Bottom));
  P[3] := MapPoint(TPointF.Create(R.X, R.Bottom));
  Left := P[0].X;
  Right := Left;
  Top := P[0].Y;
  Bottom := Top;
  for I := 1 to 3 do
  begin
    Left := Min(Left, P[I].X);
    Right := Max(Right, P[I].X);
    Top := Min(Top, P[I].Y);
    Bottom := Max(Bottom, P[I].Y);
  end;
  Result := TRectF.Create(Left, Top, ToSingle(Right - Left), ToSingle(Bottom - Top));
end;

function TAffineTransform.ToTransform: TTransform;
begin
  Result := TTransform.Affine(A, B, C, D, E, F);
end;

function TAffineTransform.ToSkMatrix: TSkMatrix;
begin
  Result := TSkMatrix.MakeAll(ToSingle(A), ToSingle(C), ToSingle(E), ToSingle(B), ToSingle(D), ToSingle(F),
    0, 0, 1);
end;

function TAffineTransform.ToSkM44: TSkM44;
begin
  Result := TSkM44.Make(ToSkMatrix);
end;

end.
