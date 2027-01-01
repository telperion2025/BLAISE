{ gfx.decomposed_transform - takes a transform apart into moving, turning, slanting and scaling, and puts it together
  again, so that there can be something in the middle between two of them. After Chromium 150's
  ui/gfx/geometry/decomposed_transform.h, matrix44.cc, transform.cc, transform_util.cc and quaternion.cc. Copyright
  2013-2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/chromium.txt.

  The middle of two matrices, taken number by number, would shrink a thing that only turns. Taken apart, each part can
  be blended by itself, and the turning goes along the arc.

  What is different here:
  - These are functions of their own and no methods of TTransform. }
unit gfx.decomposed_transform;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.transform;

type
  { a turn about any axis: the axis times the sine of half of the angle, and its cosine }
  TQuaternion = record
    X, Y, Z, W: Double;
    class function Create(X, Y, Z, W: Double): TQuaternion; static;
    class function FromAxisAngle(X, Y, Z, Degrees: Double): TQuaternion; static;
    { back again. For no turn at all it is one of 0 about Z }
    procedure ToAxisAngle(out AxisX, AxisY, AxisZ, Degrees: Double);
    { on the shorter way to Target, T of it }
    function Slerp(const Target: TQuaternion; T: Double): TQuaternion;
    { first B, and then A }
    class operator Multiply(const A, B: TQuaternion): TQuaternion;
  end;

  TDecomposedTransform = record
    Translate, Scale: array[0..2] of Double;
    { of XY, XZ and YZ }
    Skew: array[0..2] of Double;
    Perspective: array[0..3] of Double;
    Rotation: TQuaternion;
    class function Create: TDecomposedTransform; static;
  end;

{ False if it cannot be, as for one that makes all flat }
function DecomposeTransform(const Transform: TTransform; out Parts: TDecomposedTransform): Boolean;
function ComposeTransform(const Parts: TDecomposedTransform): TTransform;
function BlendDecomposed(const From, Target: TDecomposedTransform; Progress: Double): TDecomposedTransform;
{ False if one of them cannot be taken apart }
function BlendTransforms(const From, Target: TTransform; Progress: Double; out Blended: TTransform): Boolean;
{ Both together, but part by part and not one after the other: turned by both, moved by both, and so on. What does nothing
  scales by 1, so 2 and 3 are 4. False if one of them cannot be taken apart }
function AccumulateTransforms(const First, Second: TTransform; out Sum: TTransform): Boolean;

implementation

uses
  Math;

const
  kEpsilon = 1E-5;
  kSingleEpsilon = 1.1920929E-7;

type
  TVector = array[0..3] of Double;

{ --- TQuaternion --- }

class function TQuaternion.Create(X, Y, Z, W: Double): TQuaternion;
begin
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
  Result.W := W;
end;

class function TQuaternion.FromAxisAngle(X, Y, Z, Degrees: Double): TQuaternion;
var
  Length, Scale, Half: Double;
begin
  Length := Sqrt(X * X + Y * Y + Z * Z);
  if Length < kEpsilon then Exit(Create(0, 0, 0, 1));
  Half := DegToRad(Degrees) / 2;
  Scale := Sin(Half) / Length;
  Result := Create(Scale * X, Scale * Y, Scale * Z, Cos(Half));
end;

procedure TQuaternion.ToAxisAngle(out AxisX, AxisY, AxisZ, Degrees: Double);
var
  Length: Double;
begin
  Length := Sqrt(X * X + Y * Y + Z * Z);
  AxisX := 0;
  AxisY := 0;
  AxisZ := 1;
  Degrees := 0;
  if Length < kEpsilon then Exit;
  AxisX := X / Length;
  AxisY := Y / Length;
  AxisZ := Z / Length;
  Degrees := RadToDeg(2 * ArcTan2(Length, W));
end;

function TQuaternion.Slerp(const Target: TQuaternion; T: Double): TQuaternion;
var
  Cosine, Sine, Half, A, B: Double;
begin
  Cosine := X * Target.X + Y * Target.Y + Z * Target.Z + W * Target.W;
  A := 1;
  { The same turn can be written with all signs changed. The one that is nearer is taken. }
  if Cosine < 0 then
  begin
    A := -1;
    Cosine := -Cosine;
  end;
  if Cosine > 1 then Cosine := 1;
  Sine := Sqrt(1 - Cosine * Cosine);
  if Sine < kEpsilon then Exit(Self);
  Half := ArcCos(Cosine);
  A := A * Sin((1 - T) * Half) / Sine;
  B := Sin(T * Half) / Sine;
  Result := Create(A * X + B * Target.X, A * Y + B * Target.Y, A * Z + B * Target.Z, A * W + B * Target.W);
end;

class operator TQuaternion.Multiply(const A, B: TQuaternion): TQuaternion;
begin
  Result.X := A.W * B.X + A.X * B.W + A.Y * B.Z - A.Z * B.Y;
  Result.Y := A.W * B.Y - A.X * B.Z + A.Y * B.W + A.Z * B.X;
  Result.Z := A.W * B.Z + A.X * B.Y - A.Y * B.X + A.Z * B.W;
  Result.W := A.W * B.W - A.X * B.X - A.Y * B.Y - A.Z * B.Z;
end;

{ --- taking apart --- }

class function TDecomposedTransform.Create: TDecomposedTransform;
var
  I: LongInt;
begin
  for I := 0 to 2 do
  begin
    Result.Translate[I] := 0;
    Result.Scale[I] := 1;
    Result.Skew[I] := 0;
    Result.Perspective[I] := 0;
  end;
  Result.Perspective[3] := 1;
  Result.Rotation := TQuaternion.Create(0, 0, 0, 1);
end;

{ In the plane there is a rule of its own, https://www.w3.org/TR/css-transforms-1/#decomposing-a-2d-matrix: where a
  thing is turned over, only one of the two scales becomes negative. }
function Decompose2d(const M: TTransform; out Parts: TDecomposedTransform): Boolean;
var
  M11, M21, M12, M22, Determinant, Shear, Angle: Double;
begin
  Parts := TDecomposedTransform.Create;
  M11 := M.RC[0, 0];
  M21 := M.RC[0, 1];
  M12 := M.RC[1, 0];
  M22 := M.RC[1, 1];
  Determinant := M11 * M22 - M12 * M21;
  if (Determinant = 0) or IsNan(Determinant) or IsInfinite(Determinant) then Exit(False);
  Parts.Translate[0] := M.RC[0, 3];
  Parts.Translate[1] := M.RC[1, 3];
  if Determinant < 0 then
    if M11 < M22 then Parts.Scale[0] := -1 else Parts.Scale[1] := -1;
  Parts.Scale[0] := Parts.Scale[0] * Sqrt(M11 * M11 + M12 * M12);
  M11 := M11 / Parts.Scale[0];
  M12 := M12 / Parts.Scale[0];
  { how far the second column leans towards the first }
  Shear := M11 * M21 + M12 * M22;
  M21 := M21 - M11 * Shear;
  M22 := M22 - M12 * Shear;
  Parts.Scale[1] := Parts.Scale[1] * Sqrt(M21 * M21 + M22 * M22);
  Parts.Skew[0] := Shear / Parts.Scale[1];
  Angle := ArcTan2(M12, M11);
  Parts.Rotation := TQuaternion.Create(0, 0, Sin(Angle / 2), Cos(Angle / 2));
  Result := True;
end;

{ of the first three }
function Dot(const A, B: TVector): Double; inline;
begin
  Result := A[0] * B[0] + A[1] * B[1] + A[2] * B[2];
end;

{ A gets B times Factor added }
procedure AddTo(var A: TVector; const B: TVector; Factor: Double);
var
  I: LongInt;
begin
  for I := 0 to 2 do A[I] := A[I] + B[I] * Factor;
end;

{ makes A one long, and says how long it was }
function ExtractScale(var A: TVector; out Scale: Double): Boolean;
var
  I: LongInt;
begin
  Scale := Sqrt(Dot(A, A));
  if not (Scale > 1E-300) or IsInfinite(Scale) then Exit(False);
  for I := 0 to 2 do A[I] := A[I] / Scale;
  Result := True;
end;

function EpsilonToZero(Value: Double): Double;
begin
  if Abs(Value) < kSingleEpsilon then Result := 0 else Result := Value;
end;

{ C0, C1 and C2 are at right angles to each other, and one long. Of four ways to find the turn that is taken which does
  not divide by nearly nothing. }
function RotationOf(const C0, C1, C2: TVector): TQuaternion;
var
  T, R, S: Double;
begin
  T := C0[0] + C1[1] + C2[2];
  if 1 + T > 0.001 then
  begin
    R := Sqrt(1 + T);
    S := 0.5 / R;
    Result := TQuaternion.Create((C1[2] - C2[1]) * S, (C2[0] - C0[2]) * S, (C0[1] - C1[0]) * S, 0.5 * R);
  end
  else if (C0[0] > C1[1]) and (C0[0] > C2[2]) then
  begin
    R := Sqrt(1 + C0[0] - C1[1] - C2[2]);
    S := 0.5 / R;
    Result := TQuaternion.Create(0.5 * R, (C1[0] + C0[1]) * S, (C2[0] + C0[2]) * S, (C1[2] - C2[1]) * S);
  end
  else if C1[1] > C2[2] then
  begin
    R := Sqrt(1 - C0[0] + C1[1] - C2[2]);
    S := 0.5 / R;
    Result := TQuaternion.Create((C1[0] + C0[1]) * S, 0.5 * R, (C2[1] + C1[2]) * S, (C2[0] - C0[2]) * S);
  end
  else
  begin
    R := Sqrt(1 - C0[0] - C1[1] + C2[2]);
    S := 0.5 / R;
    Result := TQuaternion.Create((C2[0] + C0[2]) * S, (C2[1] + C1[2]) * S, 0.5 * R, (C0[1] - C1[0]) * S);
  end;
end;

{ https://www.w3.org/TR/css-transforms-2/#decomposing-a-3d-matrix }
function DecomposeTransform(const Transform: TTransform; out Parts: TDecomposedTransform): Boolean;
var
  M, Inverse: TTransform;
  C: array[0..2] of TVector;
  Perspective: TVector;
  W: Double;
  I, J: LongInt;
begin
  if Transform.Is2dTransform then Exit(Decompose2d(Transform, Parts));
  Parts := TDecomposedTransform.Create;
  W := Transform.RC[3, 3];
  if (Abs(W) < 1E-300) or IsNan(W) or IsInfinite(W) then Exit(False);
  { all is divided by W, and what makes far things small is set apart }
  M := Transform;
  for I := 0 to 3 do
    for J := 0 to 3 do M.RC[I, J] := Transform.RC[I, J] / W;
  for I := 0 to 3 do Perspective[I] := M.RC[3, I];
  for I := 0 to 2 do M.RC[3, I] := 0;
  if not M.GetInverse(Inverse) then Exit(False);
  if (Perspective[0] <> 0) or (Perspective[1] <> 0) or (Perspective[2] <> 0) then
    for I := 0 to 3 do
    begin
      Parts.Perspective[I] := 0;
      for J := 0 to 3 do Parts.Perspective[I] := Parts.Perspective[I] + Perspective[J] * Inverse.RC[J, I];
    end;
  for I := 0 to 2 do
  begin
    Parts.Translate[I] := M.RC[I, 3];
    for J := 0 to 2 do C[J][I] := M.RC[I, J];
    C[I][3] := 0;
  end;
  { each column is made one long, and at right angles to those before it }
  if not ExtractScale(C[0], Parts.Scale[0]) then Exit(False);
  Parts.Skew[0] := EpsilonToZero(Dot(C[0], C[1]));
  AddTo(C[1], C[0], -Parts.Skew[0]);
  if not ExtractScale(C[1], Parts.Scale[1]) then Exit(False);
  Parts.Skew[0] := Parts.Skew[0] / Parts.Scale[1];
  Parts.Skew[1] := EpsilonToZero(Dot(C[0], C[2]));
  AddTo(C[2], C[0], -Parts.Skew[1]);
  Parts.Skew[2] := EpsilonToZero(Dot(C[1], C[2]));
  AddTo(C[2], C[1], -Parts.Skew[2]);
  if not ExtractScale(C[2], Parts.Scale[2]) then Exit(False);
  Parts.Skew[1] := Parts.Skew[1] / Parts.Scale[2];
  Parts.Skew[2] := Parts.Skew[2] / Parts.Scale[2];
  { Is it turned over, as in a mirror? Then all three scales are. }
  if C[0][0] * (C[1][1] * C[2][2] - C[1][2] * C[2][1]) + C[0][1] * (C[1][2] * C[2][0] - C[1][0] * C[2][2]) +
    C[0][2] * (C[1][0] * C[2][1] - C[1][1] * C[2][0]) < 0 then
    for I := 0 to 2 do
    begin
      Parts.Scale[I] := -Parts.Scale[I];
      for J := 0 to 2 do C[I][J] := -C[I][J];
    end;
  Parts.Rotation := RotationOf(C[0], C[1], C[2]);
  Result := True;
end;

function ComposeTransform(const Parts: TDecomposedTransform): TTransform;
var
  Turn, Slant: TTransform;
  I: LongInt;
  Q: TQuaternion;
begin
  Result := TTransform.Scaling(1, 1);
  for I := 0 to 2 do
    if Parts.Perspective[I] <> 0 then Result.RC[3, I] := Parts.Perspective[I];
  if Parts.Perspective[3] <> 1 then Result.RC[3, 3] := Parts.Perspective[3];
  Result.Translate3d(Parts.Translate[0], Parts.Translate[1], Parts.Translate[2]);
  Q := Parts.Rotation;
  if (Q.X = 0) and (Q.Y = 0) then
    { in the plane it stays one of the plane }
    Turn := TTransform.Affine(1 - 2 * Q.Z * Q.Z, 2 * Q.Z * Q.W, -2 * Q.Z * Q.W, 1 - 2 * Q.Z * Q.Z, 0, 0)
  else
    Turn := TTransform.ColMajor([
      1 - 2 * (Q.Y * Q.Y + Q.Z * Q.Z), 2 * (Q.X * Q.Y + Q.Z * Q.W), 2 * (Q.X * Q.Z - Q.Y * Q.W), 0,
      2 * (Q.X * Q.Y - Q.Z * Q.W), 1 - 2 * (Q.X * Q.X + Q.Z * Q.Z), 2 * (Q.Y * Q.Z + Q.X * Q.W), 0,
      2 * (Q.X * Q.Z + Q.Y * Q.W), 2 * (Q.Y * Q.Z - Q.X * Q.W), 1 - 2 * (Q.X * Q.X + Q.Y * Q.Y), 0,
      0, 0, 0, 1]);
  Result.PreConcat(Turn);
  if (Parts.Skew[1] <> 0) or (Parts.Skew[2] <> 0) then
  begin
    Slant := TTransform.ColMajor([1, 0, 0, 0, Parts.Skew[0], 1, 0, 0, Parts.Skew[1], Parts.Skew[2], 1, 0, 0, 0, 0, 1]);
    Result.PreConcat(Slant);
  end
  else if Parts.Skew[0] <> 0 then
    Result.PreConcat(TTransform.Affine(1, 0, Parts.Skew[0], 1, 0, 0));
  Result.Scale3d(Parts.Scale[0], Parts.Scale[1], Parts.Scale[2]);
end;

function BlendDecomposed(const From, Target: TDecomposedTransform; Progress: Double): TDecomposedTransform;
var
  I: LongInt;

  function Blend(A, B: Double): Double;
  begin
    Result := B * Progress + A * (1 - Progress);
  end;

begin
  for I := 0 to 2 do
  begin
    Result.Translate[I] := Blend(From.Translate[I], Target.Translate[I]);
    Result.Scale[I] := Blend(From.Scale[I], Target.Scale[I]);
    Result.Skew[I] := Blend(From.Skew[I], Target.Skew[I]);
  end;
  for I := 0 to 3 do Result.Perspective[I] := Blend(From.Perspective[I], Target.Perspective[I]);
  Result.Rotation := From.Rotation.Slerp(Target.Rotation, Progress);
end;

function BlendTransforms(const From, Target: TTransform; Progress: Double; out Blended: TTransform): Boolean;
var
  A, B: TDecomposedTransform;
begin
  Blended := Target;
  if not DecomposeTransform(From, A) or not DecomposeTransform(Target, B) then Exit(False);
  Blended := ComposeTransform(BlendDecomposed(A, B, Progress));
  Result := True;
end;

function AccumulateTransforms(const First, Second: TTransform; out Sum: TTransform): Boolean;
var
  A, B: TDecomposedTransform;
  I: LongInt;
begin
  Sum := Second;
  if not DecomposeTransform(First, A) or not DecomposeTransform(Second, B) then Exit(False);
  for I := 0 to 2 do
  begin
    A.Translate[I] := A.Translate[I] + B.Translate[I];
    A.Scale[I] := A.Scale[I] + B.Scale[I] - 1;
    A.Skew[I] := A.Skew[I] + B.Skew[I];
  end;
  for I := 0 to 2 do A.Perspective[I] := A.Perspective[I] + B.Perspective[I];
  A.Perspective[3] := A.Perspective[3] + B.Perspective[3] - 1;
  A.Rotation := A.Rotation * B.Rotation;
  Sum := ComposeTransform(A);
  Result := True;
end;

end.
