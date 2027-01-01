{ gfx.transform - a matrix of four by four that moves, turns and scales, also in depth. After Chromium 150's
  ui/gfx/geometry/transform.h, transform.cc, matrix44.h, matrix44.cc, axis_transform2d.h, sin_cos_degrees.h and
  skia_conversions.cc. Copyright 2011-2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - As there, one that only scales and moves is kept as four Singles, and is calculated with as such; the results would
    not be the same otherwise.
  - What animations need (Decompose, Blend, Accumulate) is left out. }
unit gfx.transform;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.m44, skia.matrix;

type
  TQuadF = array[0..3] of TPointF;

  TTransform = record
  private type
    TColumn = array[0..3] of Double;
    TMatrix = array[0..3] of TColumn;
  private
    FIsFull: Boolean;
    { While FIsFull is False these two are all there is, and FM means nothing. }
    FScale, FTranslation: TVector2dF;
    { by columns }
    FM: TMatrix;
    procedure MakeFull;
    function FullMatrix: TMatrix;
    function MapInternal(const P: TPointF): TPointF;
    procedure RotateColumns(A, B: LongInt; Sine, Cosine: Double);
    procedure PreConcatMatrix(const Other: TMatrix);
  public
    class operator Initialize(var T: TTransform);
    class function Translation(X, Y: Single): TTransform; overload; static;
    class function Translation(const By: TVector2dF): TTransform; overload; static;
    class function Scaling(X, Y: Single): TTransform; static;
    { x' = A * x + C * y + E, and y' = B * x + D * y + F }
    class function Affine(A, B, C, D, E, F: Double): TTransform; static;
    class function ColMajor(const Values: array of Double): TTransform; static;
    class operator Equal(const A, B: TTransform): Boolean;
    { B, and after that A }
    class operator Multiply(const A, B: TTransform): TTransform;

    function GetRC(Row, Col: LongInt): Double;
    procedure SetRC(Row, Col: LongInt; Value: Double);
    property RC[Row, Col: LongInt]: Double read GetRC write SetRC;

    { what these do is done before what was there }
    procedure Translate(X, Y: Single);
    procedure Translate3d(X, Y, Z: Single);
    procedure Scale(X, Y: Single);
    procedure Scale3d(X, Y, Z: Single);
    procedure RotateAboutXAxis(Degrees: Double);
    procedure RotateAboutYAxis(Degrees: Double);
    procedure RotateAboutZAxis(Degrees: Double);
    procedure RotateAbout(X, Y, Z, Degrees: Double);
    procedure Skew(DegreesX, DegreesY: Double);
    procedure ApplyPerspectiveDepth(Depth: Double);
    procedure PreConcat(const Other: TTransform);
    { and after it }
    procedure PostTranslate(X, Y: Single);
    procedure PostTranslate3d(X, Y, Z: Single);
    procedure PostScale(X, Y: Single);
    procedure PostConcat(const Other: TTransform);
    { so that this point is the one that stays }
    procedure ApplyTransformOrigin(X, Y, Z: Single);
    procedure Flatten;

    function IsIdentity: Boolean;
    function IsIdentityOrTranslation: Boolean;
    function IsIdentityOr2dTranslation: Boolean;
    function IsScaleOrTranslation: Boolean;
    function IsScale2d: Boolean;
    function IsFlat: Boolean;
    function HasPerspective: Boolean;
    function Is2dTransform: Boolean;
    function Preserves2dAxisAlignment: Boolean;
    function IsBackFaceVisible: Boolean;
    function Determinant: Double;
    function IsInvertible: Boolean;
    { False, and nothing done, if there is none }
    function GetInverse(out Inverse: TTransform): Boolean;
    function To2dTranslation: TVector2dF;
    function To2dScale: TVector2dF;

    function MapPoint(const P: TPointF): TPointF;
    function MapQuad(const Q: TQuadF): TQuadF;
    { the rectangle around it }
    function MapRect(const R: TRectF): TRectF; overload;
    function MapRect(const R: TRect): TRect; overload;

    function ToSkM44: TSkM44;
    function ToSkMatrix: TSkMatrix;
  end;

procedure SinCosDegrees(Degrees: Double; out Sine, Cosine: Double);
function IsNormalSingle(Value: Double): Boolean;

{ from the left upper corner to the right }
function QuadOf(const R: TRectF): TQuadF;
function BoundsOfQuad(const Q: TQuadF): TRectF;
{ also if it was turned over. What is on its edge is in it }
function QuadContains(const Q: TQuadF; const P: TPointF): Boolean;

implementation

uses
  Math;

const
  kEpsilon = 1.1920928955078125e-07;

{ Its exponent must be neither zero, which is zero or nearly so, nor all ones, which is infinite or no number. }
function IsNormalSingle(Value: Double): Boolean;
var
  F: Single;
  Exponent: LongWord;
begin
  F := Value;
  Exponent := (PLongWord(@F)^ shr 23) and $FF;
  Result := (Exponent <> 0) and (Exponent <> $FF);
end;

{  }
procedure SinCosDegrees(Degrees: Double; out Sine, Cosine: Double);
const
  kHalfRoot2 = 1.4142135623730951 / 2;
  kSines: array[0..7] of Double = (0, kHalfRoot2, 1, kHalfRoot2, 0, -kHalfRoot2, -1, -kHalfRoot2);
var
  Octants, Angle, S, C: Double;
  Octant: LongInt;
begin
  { So that Trunc does not leave its range. }
  if (Degrees <= -90000000.0) or (Degrees >= 90000000.0) then
    Degrees := Degrees - Int(Degrees / 360) * 360;
  Octants := Degrees / 45.0;
  Octant := Trunc(Octants);
  { Sin and Cos of the computer give 6E-17 instead of 0 for half a turn, and then a picture that is only turned upside
    down would not lie on whole pixels any more. The table is exact. }
  if Octant = Octants then
  begin
    Sine := kSines[Octant and 7];
    Cosine := kSines[(Octant + 2) and 7];
    Exit;
  end;
  if Degrees < 0 then
    Dec(Octant);
  { Only angles up to 45 degrees are calculated, and the rest follows from that by mirroring, which keeps the results
    exact for angles that differ by a quarter turn. }
  Angle := Degrees - Octant * 45.0;
  if Odd(Octant) then
    Angle := 45.0 - Angle;
  Angle := Angle * Double(Pi) / 180;
  S := Sin(Angle);
  C := Cos(Angle);
  if ((Octant + 1) and 2) <> 0 then
  begin
    Sine := C;
    Cosine := S;
  end
  else
  begin
    Sine := S;
    Cosine := C;
  end;
  if (Octant and 4) <> 0 then
    Sine := -Sine;
  if ((Octant + 2) and 4) <> 0 then
    Cosine := -Cosine;
end;

{ A new one changes nothing. }
class operator TTransform.Initialize(var T: TTransform);
begin
  T.FIsFull := False;
  T.FScale := TVector2dF.Create(1, 1);
  T.FTranslation := TVector2dF.Create(0, 0);
end;

class function TTransform.Translation(X, Y: Single): TTransform;
begin
  Result.FIsFull := False;
  Result.FScale := TVector2dF.Create(1, 1);
  Result.FTranslation := TVector2dF.Create(X, Y);
end;

class function TTransform.Translation(const By: TVector2dF): TTransform;
begin
  Result := Translation(By.X, By.Y);
end;

class function TTransform.Scaling(X, Y: Single): TTransform;
begin
  Result.FIsFull := False;
  Result.FScale := TVector2dF.Create(X, Y);
  Result.FTranslation := TVector2dF.Create(0, 0);
end;

class function TTransform.Affine(A, B, C, D, E, F: Double): TTransform;
begin
  Result := ColMajor([A, B, 0, 0, C, D, 0, 0, 0, 0, 1, 0, E, F, 0, 1]);
end;

{ The first four numbers are the first column. }
class function TTransform.ColMajor(const Values: array of Double): TTransform;
var
  I: LongInt;
begin
  Result.FIsFull := True;
  for I := 0 to 15 do
    Result.FM[I shr 2][I and 3] := Values[I];
end;

{ The sixteen numbers, however it is kept. }
function TTransform.FullMatrix: TMatrix;
begin
  if FIsFull then
    Exit(FM);
  FillChar(Result, SizeOf(Result), 0);
  Result[0][0] := FScale.X;
  Result[1][1] := FScale.Y;
  Result[2][2] := 1;
  Result[3][0] := FTranslation.X;
  Result[3][1] := FTranslation.Y;
  Result[3][3] := 1;
end;

{ From here on it is kept as sixteen numbers, and it never goes back, as in Chromium. }
procedure TTransform.MakeFull;
begin
  if FIsFull then
    Exit;
  FM := FullMatrix;
  FIsFull := True;
end;

{ Two may be the same though one is kept short and the other is not. }
class operator TTransform.Equal(const A, B: TTransform): Boolean;
var
  I, J: LongInt;
  MA, MB: TMatrix;
begin
  MA := A.FullMatrix;
  MB := B.FullMatrix;
  for I := 0 to 3 do
    for J := 0 to 3 do
      if MA[I][J] <> MB[I][J] then
        Exit(False);
  Result := True;
end;

class operator TTransform.Multiply(const A, B: TTransform): TTransform;
begin
  Result := A;
  Result.PreConcat(B);
end;

{ Rows and columns are counted from 0. FM is kept by columns, so the order is turned round here. }
function TTransform.GetRC(Row, Col: LongInt): Double;
begin
  if FIsFull then
    Exit(FM[Col][Row]);
  Result := FullMatrix[Col][Row];
end;

procedure TTransform.SetRC(Row, Col: LongInt; Value: Double);
begin
  MakeFull;
  FM[Col][Row] := Value;
end;

{ What moves comes before what scales, so the way is scaled as well. The casts to Single round where C++ rounds. }
procedure TTransform.Translate(X, Y: Single);
var
  I: LongInt;
begin
  if not FIsFull then
  begin
    FTranslation.X := FTranslation.X + Single(X * FScale.X);
    FTranslation.Y := FTranslation.Y + Single(Y * FScale.Y);
    Exit;
  end;
  for I := 0 to 3 do
    FM[3][I] := FM[0][I] * Double(X) + FM[1][I] * Double(Y) + FM[3][I];
end;

procedure TTransform.Translate3d(X, Y, Z: Single);
var
  I: LongInt;
begin
  if Z = 0 then
  begin
    Translate(X, Y);
    Exit;
  end;
  MakeFull;
  for I := 0 to 3 do
    FM[3][I] := FM[0][I] * Double(X) + FM[1][I] * Double(Y) + FM[2][I] * Double(Z) + FM[3][I];
end;

procedure TTransform.Scale(X, Y: Single);
var
  I: LongInt;
begin
  if not FIsFull then
  begin
    FScale.X := FScale.X * X;
    FScale.Y := FScale.Y * Y;
    Exit;
  end;
  for I := 0 to 3 do
  begin
    FM[0][I] := FM[0][I] * Double(X);
    FM[1][I] := FM[1][I] * Double(Y);
  end;
end;

{ Scaling the depth needs the whole matrix; the other two directions do not. }
procedure TTransform.Scale3d(X, Y, Z: Single);
var
  I: LongInt;
begin
  if Z <> 1 then
  begin
    MakeFull;
    for I := 0 to 3 do
      FM[2][I] := FM[2][I] * Double(Z);
  end;
  Scale(X, Y);
end;

{ Turning about an axis mixes the columns of the two others. }
procedure TTransform.RotateColumns(A, B: LongInt; Sine, Cosine: Double);
var
  I: LongInt;
  VA, VB: Double;
begin
  for I := 0 to 3 do
  begin
    VA := FM[A][I];
    VB := FM[B][I];
    FM[A][I] := VA * Cosine + VB * Sine;
    FM[B][I] := VB * Cosine - VA * Sine;
  end;
end;

{ A whole turn is no turn. }
procedure TTransform.RotateAboutXAxis(Degrees: Double);
var
  S, C: Double;
begin
  SinCosDegrees(Degrees, S, C);
  if (S = 0) and (C = 1) then
    Exit;
  MakeFull;
  RotateColumns(1, 2, S, C);
end;

procedure TTransform.RotateAboutYAxis(Degrees: Double);
var
  S, C: Double;
begin
  SinCosDegrees(Degrees, S, C);
  if (S = 0) and (C = 1) then
    Exit;
  MakeFull;
  RotateColumns(2, 0, S, C);
end;

procedure TTransform.RotateAboutZAxis(Degrees: Double);
var
  S, C: Double;
begin
  SinCosDegrees(Degrees, S, C);
  if (S = 0) and (C = 1) then
    Exit;
  MakeFull;
  RotateColumns(0, 1, S, C);
end;

{ About any axis, given as a direction of any length. It is brought to the length 1 first. }
procedure TTransform.RotateAbout(X, Y, Z, Degrees: Double);
var
  S, C, Rest, SquareLength, Factor: Double;
  Turn: TTransform;
begin
  SinCosDegrees(Degrees, S, C);
  if (S = 0) and (C = 1) then
    Exit;
  SquareLength := X * X + Y * Y + Z * Z;
  if SquareLength = 0 then
    Exit;
  if SquareLength <> 1 then
  begin
    Factor := 1.0 / Sqrt(SquareLength);
    X := X * Factor;
    Y := Y * Factor;
    Z := Z * Factor;
  end;
  MakeFull;
  { The three axes of the page are frequent, and simpler. }
  if Z = 1 then
    RotateColumns(0, 1, S, C)
  else if Y = 1 then
    RotateColumns(2, 0, S, C)
  else if X = 1 then
    RotateColumns(1, 2, S, C)
  else
  begin
    { The matrix after Rodrigues, as in the CSS standard for rotate3d(). }
    Rest := 1 - C;
    Turn := ColMajor([X * (X * Rest) + C, X * (Y * Rest) + Z * S, Z * (X * Rest) - Y * S, 0,
      X * (Y * Rest) - Z * S, Y * (Y * Rest) + C, Y * (Z * Rest) + X * S, 0,
      Z * (X * Rest) + Y * S, Y * (Z * Rest) - X * S, Z * (Z * Rest) + C, 0, 0, 0, 0, 1]);
    PreConcatMatrix(Turn.FM);
  end;
end;

{ Moves each row sideways by its height times the tangent of the angle, and the columns likewise. }
procedure TTransform.Skew(DegreesX, DegreesY: Double);
var
  I: LongInt;
  TX, TY, C0, C1: Double;
begin
  if (DegreesX = 0) and (DegreesY = 0) then
    Exit;
  TX := Tan(DegreesX * Double(Pi) / 180);
  TY := Tan(DegreesY * Double(Pi) / 180);
  MakeFull;
  for I := 0 to 3 do
  begin
    C0 := FM[0][I];
    C1 := FM[1][I];
    FM[0][I] := C0 + C1 * TY;
    FM[1][I] := C1 + C0 * TX;
  end;
end;

{ What is farther away gets smaller. Depth is how far the eye is from the page; 0 stands for none. }
procedure TTransform.ApplyPerspectiveDepth(Depth: Double);
var
  I: LongInt;
begin
  if Depth = 0 then
    Exit;
  MakeFull;
  for I := 0 to 3 do
    FM[2][I] := FM[2][I] + FM[3][I] * (-1.0 / Depth);
end;

{ Two matrices multiplied. If both are only about the plane, six numbers do instead of sixteen, and no error of rounding
  gets into the others. }
procedure TTransform.PreConcatMatrix(const Other: TMatrix);
var
  X, Y: TMatrix;
  I, J: LongInt;
begin
  X := FM;
  Y := Other;
  if Is2dTransform and (Y[0][2] = 0) and (Y[0][3] = 0) and (Y[1][2] = 0) and (Y[1][3] = 0) and (Y[2][0] = 0) and
    (Y[2][1] = 0) and (Y[2][2] = 1) and (Y[2][3] = 0) and (Y[3][2] = 0) and (Y[3][3] = 1) then
  begin
    FM[0][0] := X[0][0] * Y[0][0] + X[1][0] * Y[0][1];
    FM[0][1] := X[0][1] * Y[0][0] + X[1][1] * Y[0][1];
    FM[1][0] := X[0][0] * Y[1][0] + X[1][0] * Y[1][1];
    FM[1][1] := X[0][1] * Y[1][0] + X[1][1] * Y[1][1];
    FM[3][0] := X[0][0] * Y[3][0] + X[1][0] * Y[3][1] + X[3][0];
    FM[3][1] := X[0][1] * Y[3][0] + X[1][1] * Y[3][1] + X[3][1];
    Exit;
  end;
  for I := 0 to 3 do
    for J := 0 to 3 do
      FM[I][J] := X[0][J] * Y[I][0] + X[1][J] * Y[I][1] + X[2][J] * Y[I][2] + X[3][J] * Y[I][3];
end;

{  }
procedure TTransform.PreConcat(const Other: TTransform);
var
  Self2d, Hold: TTransform;
begin
  if not Other.FIsFull then
  begin
    { A copy, as Other could be this very one. }
    Hold := Other;
    Translate(Hold.FTranslation.X, Hold.FTranslation.Y);
    Scale(Hold.FScale.X, Hold.FScale.Y);
  end
  else if not FIsFull then
  begin
    { A short one times a long one is the same as the long one with the short one put after it. }
    Self2d := Self;
    Self := Other;
    PostConcat(Self2d);
  end
  else
    PreConcatMatrix(Other.FM);
end;

{ Without perspective the last row is 0, 0, 0, 1, and only the last column changes. }
procedure TTransform.PostTranslate(X, Y: Single);
var
  I: LongInt;
begin
  if not FIsFull then
  begin
    FTranslation.X := FTranslation.X + X;
    FTranslation.Y := FTranslation.Y + Y;
  end
  else if not HasPerspective then
  begin
    FM[3][0] := FM[3][0] + X;
    FM[3][1] := FM[3][1] + Y;
  end
  else
    for I := 0 to 3 do
    begin
      if X <> 0 then
        FM[I][0] := FM[I][0] + FM[I][3] * Double(X);
      if Y <> 0 then
        FM[I][1] := FM[I][1] + FM[I][3] * Double(Y);
    end;
end;

procedure TTransform.PostTranslate3d(X, Y, Z: Single);
var
  I: LongInt;
begin
  PostTranslate(X, Y);
  if Z = 0 then
    Exit;
  MakeFull;
  for I := 0 to 3 do
    FM[I][2] := FM[I][2] + FM[I][3] * Double(Z);
end;

procedure TTransform.PostScale(X, Y: Single);
var
  I: LongInt;
begin
  if not FIsFull then
  begin
    FScale.X := FScale.X * X;
    FScale.Y := FScale.Y * Y;
    FTranslation.X := FTranslation.X * X;
    FTranslation.Y := FTranslation.Y * Y;
    Exit;
  end;
  for I := 0 to 3 do
  begin
    FM[I][0] := FM[I][0] * Double(X);
    FM[I][1] := FM[I][1] * Double(Y);
  end;
end;

{  }
procedure TTransform.PostConcat(const Other: TTransform);
var
  Hold: TTransform;
  M: TMatrix;
begin
  Hold := Other;
  if not Hold.FIsFull then
  begin
    PostScale(Hold.FScale.X, Hold.FScale.Y);
    PostTranslate(Hold.FTranslation.X, Hold.FTranslation.Y);
    Exit;
  end;
  if FIsFull then
  begin
    M := FM;
    FM := Hold.FM;
    PreConcatMatrix(M);
  end
  else
  begin
    { The other way round again: what this one does comes before the long one. }
    Hold.Translate(FTranslation.X, FTranslation.Y);
    Hold.Scale(FScale.X, FScale.Y);
    Self := Hold;
  end;
end;

{ Moves the point to the corner, does what was there, and moves it back. }
procedure TTransform.ApplyTransformOrigin(X, Y, Z: Single);
begin
  PostTranslate3d(X, Y, Z);
  Translate3d(-X, -Y, -Z);
end;

{ Presses all onto the plane of the page: depth is neither read nor written any more. }
procedure TTransform.Flatten;
begin
  if not FIsFull then
    Exit;
  FM[0][2] := 0;
  FM[1][2] := 0;
  FM[3][2] := 0;
  FM[2][0] := 0;
  FM[2][1] := 0;
  FM[2][2] := 1;
  FM[2][3] := 0;
end;

function TTransform.IsIdentityOrTranslation: Boolean;
begin
  if not FIsFull then
    Exit((FScale.X = 1) and (FScale.Y = 1));
  Result := IsScaleOrTranslation and (FM[0][0] = 1) and (FM[1][1] = 1) and (FM[2][2] = 1);
end;

function TTransform.IsIdentity: Boolean;
begin
  if not FIsFull then
    Exit((FScale.X = 1) and (FScale.Y = 1) and (FTranslation.X = 0) and (FTranslation.Y = 0));
  Result := IsIdentityOrTranslation and (FM[3][0] = 0) and (FM[3][1] = 0) and (FM[3][2] = 0);
end;

function TTransform.IsIdentityOr2dTranslation: Boolean;
begin
  Result := IsIdentityOrTranslation and (not FIsFull or (FM[3][2] = 0));
end;

function TTransform.IsScaleOrTranslation: Boolean;
begin
  if not FIsFull then
    Exit(True);
  Result := (FM[0][1] = 0) and (FM[0][2] = 0) and (FM[0][3] = 0) and (FM[1][0] = 0) and (FM[1][2] = 0) and
    (FM[1][3] = 0) and (FM[2][0] = 0) and (FM[2][1] = 0) and (FM[2][3] = 0) and (FM[3][3] = 1);
end;

function TTransform.IsScale2d: Boolean;
begin
  if not FIsFull then
    Exit((FTranslation.X = 0) and (FTranslation.Y = 0));
  Result := IsScaleOrTranslation and (FM[3][0] = 0) and (FM[3][1] = 0) and (FM[3][2] = 0) and (FM[2][2] = 1);
end;

function TTransform.IsFlat: Boolean;
begin
  if not FIsFull then
    Exit(True);
  Result := (FM[2][0] = 0) and (FM[2][1] = 0) and (FM[2][2] = 1) and (FM[2][3] = 0) and (FM[0][2] = 0) and
    (FM[1][2] = 0) and (FM[3][2] = 0);
end;

function TTransform.HasPerspective: Boolean;
begin
  Result := FIsFull and ((FM[0][3] <> 0) or (FM[1][3] <> 0) or (FM[2][3] <> 0) or (FM[3][3] <> 1));
end;

function TTransform.Is2dTransform: Boolean;
begin
  Result := IsFlat and not HasPerspective;
end;

{ Does a rectangle stay one, with upright sides? It does if of each row and column only one of the two numbers counts:
  scaling, mirroring and quarter turns. }
function TTransform.Preserves2dAxisAlignment: Boolean;
var
  Has00, Has01, Has10, Has11: Boolean;
begin
  if not FIsFull then
    Exit(True);
  Has00 := Abs(FM[0][0]) > kEpsilon;
  Has01 := Abs(FM[1][0]) > kEpsilon;
  Has10 := Abs(FM[0][1]) > kEpsilon;
  Has11 := Abs(FM[1][1]) > kEpsilon;
  Result := not (Has00 and Has01) and not (Has10 and Has11) and not (Has00 and Has10) and not (Has01 and Has11) and
    (FM[0][3] = 0) and (FM[1][3] = 0);
end;

{ Looks at what happens to an arrow that points out of the page: if it points away from the eye now, the back is seen. }
function TTransform.IsBackFaceVisible: Boolean;
var
  Det, Cofactor: Double;
begin
  if not FIsFull then
    Exit(False);
  Det := Determinant;
  if Det = 0 then
    Exit(False);
  Cofactor := FM[0][0] * FM[1][1] * FM[3][3] + FM[1][0] * FM[3][1] * FM[0][3] + FM[3][0] * FM[0][1] * FM[1][3] -
    FM[0][0] * FM[3][1] * FM[1][3] - FM[1][0] * FM[0][1] * FM[3][3] - FM[3][0] * FM[1][1] * FM[0][3];
  Result := Cofactor * Det < -kEpsilon;
end;

{ the four sums that make up a determinant, taken from pairs of rows and pairs of columns }
function TTransform.Determinant: Double;
var
  S0, S1, S2, S3, S4, S5, C0, C1, C2, C3, C4, C5: Double;
begin
  if not FIsFull then
    Exit(Double(FScale.X) * FScale.Y);
  if Is2dTransform then
    Exit(FM[0][0] * FM[1][1] - FM[0][1] * FM[1][0]);
  S0 := FM[0][0] * FM[1][1] - FM[1][0] * FM[0][1];
  S1 := FM[0][0] * FM[1][2] - FM[1][0] * FM[0][2];
  S2 := FM[0][0] * FM[1][3] - FM[1][0] * FM[0][3];
  S3 := FM[0][1] * FM[1][2] - FM[1][1] * FM[0][2];
  S4 := FM[0][1] * FM[1][3] - FM[1][1] * FM[0][3];
  S5 := FM[0][2] * FM[1][3] - FM[1][2] * FM[0][3];
  C5 := FM[2][2] * FM[3][3] - FM[3][2] * FM[2][3];
  C4 := FM[2][1] * FM[3][3] - FM[3][1] * FM[2][3];
  C3 := FM[2][1] * FM[3][2] - FM[3][1] * FM[2][2];
  C2 := FM[2][0] * FM[3][3] - FM[3][0] * FM[2][3];
  C1 := FM[2][0] * FM[3][2] - FM[3][0] * FM[2][2];
  C0 := FM[2][0] * FM[3][1] - FM[3][0] * FM[2][1];
  Result := S0 * C5 - S1 * C4 + S2 * C3 + S3 * C2 - S4 * C1 + S5 * C0;
end;

{ One that presses everything into a line cannot be undone. The comparison is made with a Single, since a value that is
  too small for it leads to nothing useful. }
function TTransform.IsInvertible: Boolean;
begin
  if not FIsFull then
    Exit(IsNormalSingle(Single(FScale.X * FScale.Y)));
  Result := IsNormalSingle(Determinant);
end;

{  }
function TTransform.GetInverse(out Inverse: TTransform): Boolean;
var
  Det, InvDet: Double;
  M: TMatrix;
  I, J, Row, Col, R, C: LongInt;
  Minor: array[0..2, 0..2] of Double;
  Cofactor: Double;
begin
  Inverse := TTransform.Translation(0, 0);
  Result := IsInvertible;
  if not Result then
    Exit;
  if not FIsFull then
  begin
    Inverse.FScale := TVector2dF.Create(1 / FScale.X, 1 / FScale.Y);
    Inverse.FTranslation := TVector2dF.Create(FTranslation.X * -Inverse.FScale.X, FTranslation.Y * -Inverse.FScale.Y);
    Exit;
  end;
  M := FM;
  Det := Determinant;
  InvDet := 1.0 / Det;
  { In the plane there is a short formula. }
  if Is2dTransform then
  begin
    Inverse := ColMajor([M[1][1] * InvDet, -M[0][1] * InvDet, 0, 0, -M[1][0] * InvDet, M[0][0] * InvDet, 0, 0, 0, 0,
      1, 0, (M[1][0] * M[3][1] - M[1][1] * M[3][0]) * InvDet, (M[0][1] * M[3][0] - M[0][0] * M[3][1]) * InvDet, 0, 1]);
    Exit;
  end;
  Inverse.FIsFull := True;
  for I := 0 to 3 do
    for J := 0 to 3 do
    begin
      { without column J and row I }
      R := 0;
      for Col := 0 to 3 do
        if Col <> J then
        begin
          C := 0;
          for Row := 0 to 3 do
            if Row <> I then
            begin
              Minor[R, C] := M[Col][Row];
              Inc(C);
            end;
          Inc(R);
        end;
      { The determinant of the nine numbers that remain. With the right signs these are the inverse, except for the
        factor. }
      Cofactor := Minor[0, 0] * (Minor[1, 1] * Minor[2, 2] - Minor[1, 2] * Minor[2, 1]) -
        Minor[0, 1] * (Minor[1, 0] * Minor[2, 2] - Minor[1, 2] * Minor[2, 0]) +
        Minor[0, 2] * (Minor[1, 0] * Minor[2, 1] - Minor[1, 1] * Minor[2, 0]);
      if Odd(I + J) then
        Cofactor := -Cofactor;
      Inverse.FM[I][J] := Cofactor * InvDet;
    end;
end;

{ Numbers too large for the layout are cut off, and what is no number becomes 0. }
function TTransform.To2dTranslation: TVector2dF;
begin
  if not FIsFull then
    Exit(TVector2dF.Create(ClampFloatGeometry(FTranslation.X), ClampFloatGeometry(FTranslation.Y)));
  Result := TVector2dF.Create(ClampFloatGeometry(FM[3][0]), ClampFloatGeometry(FM[3][1]));
end;

function TTransform.To2dScale: TVector2dF;
begin
  if not FIsFull then
    Exit(TVector2dF.Create(ClampFloatGeometry(FScale.X), ClampFloatGeometry(FScale.Y)));
  Result := TVector2dF.Create(ClampFloatGeometry(FM[0][0]), ClampFloatGeometry(FM[1][1]));
end;

{ W is not 1 where there is perspective, and all is divided by it. }
function TTransform.MapInternal(const P: TPointF): TPointF;
var
  X, Y, W: Double;
begin
  X := Double(P.X) * FM[0][0] + Double(P.Y) * FM[1][0] + FM[3][0];
  Y := Double(P.X) * FM[0][1] + Double(P.Y) * FM[1][1] + FM[3][1];
  W := Double(P.X) * FM[0][3] + Double(P.Y) * FM[1][3] + FM[3][3];
  if (W <> 1) and (Abs(W) >= 2.2250738585072014e-308) then
  begin
    W := 1.0 / W;
    X := X * W;
    Y := Y * W;
  end;
  Result := TPointF.Create(ClampFloatGeometry(X), ClampFloatGeometry(Y));
end;

{ Rounded to a Single after each step, as in the original. }
function TTransform.MapPoint(const P: TPointF): TPointF;
begin
  if FIsFull then
    Exit(MapInternal(P));
  Result := TPointF.Create(ClampFloatGeometry(Single(Single(P.X * FScale.X) + FTranslation.X)),
    ClampFloatGeometry(Single(Single(P.Y * FScale.Y) + FTranslation.Y)));
end;

function TTransform.MapQuad(const Q: TQuadF): TQuadF;
var
  I: LongInt;
begin
  for I := 0 to 3 do
    Result[I] := MapPoint(Q[I]);
end;

{  }
function TTransform.MapRect(const R: TRectF): TRectF;
var
  Q: TQuadF;
  Low, High: TPointF;
  I: LongInt;
begin
  if IsIdentity then
    Exit(R);
  { The width is scaled by itself, and not taken as the difference of two points, which would add an error. }
  if not FIsFull and (FScale.X >= 0) and (FScale.Y >= 0) then
  begin
    Low := MapPoint(R.Origin);
    Exit(TRectF.Create(Low.X, Low.Y, ClampFloatGeometry(Single(R.Width * FScale.X)),
      ClampFloatGeometry(Single(R.Height * FScale.Y))));
  end;
  { If it is turned, the result is the smallest upright rectangle around it. }
  Q[0] := R.Origin;
  Q[1] := TPointF.Create(R.Right, R.Y);
  Q[2] := TPointF.Create(R.Right, R.Bottom);
  Q[3] := TPointF.Create(R.X, R.Bottom);
  Q := MapQuad(Q);
  Low := Q[0];
  High := Q[0];
  for I := 1 to 3 do
  begin
    Low.X := Min(Low.X, Q[I].X);
    Low.Y := Min(Low.Y, Q[I].Y);
    High.X := Max(High.X, Q[I].X);
    High.Y := Max(High.Y, Q[I].Y);
  end;
  Result := TRectF.Create(Low.X, Low.Y, High.X - Low.X, High.Y - Low.Y);
end;

function TTransform.MapRect(const R: TRect): TRect;
begin
  if IsIdentity then
    Exit(R);
  Result := ToEnclosingRect(MapRect(TRectF.Create(R)));
end;

function TTransform.ToSkM44: TSkM44;
var
  M: TMatrix;
  I: LongInt;
begin
  M := FullMatrix;
  for I := 0 to 15 do
    Result.M[I] := M[I shr 2][I and 3];
end;

function TTransform.ToSkMatrix: TSkMatrix;
begin
  Result := ToSkM44.AsM33;
end;

function QuadOf(const R: TRectF): TQuadF;
begin
  Result[0] := TPointF.Create(R.X, R.Y);
  Result[1] := TPointF.Create(R.Right, R.Y);
  Result[2] := TPointF.Create(R.Right, R.Bottom);
  Result[3] := TPointF.Create(R.X, R.Bottom);
end;

{ The smallest upright rectangle around the four corners. }
function BoundsOfQuad(const Q: TQuadF): TRectF;
var
  Left, Top, Right, Bottom: Single;
  I: LongInt;
begin
  Left := Q[0].X;
  Top := Q[0].Y;
  Right := Left;
  Bottom := Top;
  for I := 1 to 3 do
  begin
    if Q[I].X < Left then Left := Q[I].X;
    if Q[I].X > Right then Right := Q[I].X;
    if Q[I].Y < Top then Top := Q[I].Y;
    if Q[I].Y > Bottom then Bottom := Q[I].Y;
  end;
  Result := TRectF.Create(Left, Top, Right - Left, Bottom - Top);
end;

{ Goes round the four sides. A point inside has all of them on the same hand. }
function QuadContains(const Q: TQuadF; const P: TPointF): Boolean;
var
  I: LongInt;
  Side: Double;
  IsLeft, IsRight: Boolean;
begin
  IsLeft := False;
  IsRight := False;
  for I := 0 to 3 do
  begin
    Side := (Double(Q[(I + 1) and 3].X) - Q[I].X) * (Double(P.Y) - Q[I].Y) - (Double(Q[(I + 1) and 3].Y) - Q[I].Y) *
      (Double(P.X) - Q[I].X);
    IsLeft := IsLeft or (Side < 0);
    IsRight := IsRight or (Side > 0);
  end;
  Result := not (IsLeft and IsRight);
end;

end.
