{ blink.style_transform - how the style moves, scales and turns a box. After Chromium 150's
  third_party/blink/renderer/core/css/resolver/transform_builder.cc,
  third_party/blink/renderer/core/style/style_*_transform_operation.h and
  third_party/blink/renderer/platform/transforms/*_operation.cc. Copyright (C) 1999-2011 Lars Knoll, Antti Koivisto,
  Dirk Mueller, Apple Inc., Torch Mobile Inc., Google Inc. and others; Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - The matrix is made from the CSS value at once; there are no operations in between, since nothing is animated.
  - offset-path and what goes with it isn't here yet. }
unit blink.style_transform;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, gfx.transform, blink.computed_style, blink.layout_geometry;

{ each does its own part before what M does already. Size is that of the reference box }
procedure ApplyTranslate(Style: TComputedStyle; const Size: TPhysicalSize; var M: TTransform);
procedure ApplyRotate(Style: TComputedStyle; var M: TTransform);
procedure ApplyScale(Style: TComputedStyle; var M: TTransform);
{ of the property transform }
procedure ApplyTransformList(Style: TComputedStyle; const Size: TPhysicalSize; var M: TTransform);
{ is there one that leaves the plane? }
function Has3dTransform(Style: TComputedStyle): Boolean;
{ Z comes from transform-origin only }
function TransformOriginOf(Style: TComputedStyle; const Box: TPhysicalRect; out Z: Single): TPointF;
function PerspectiveOriginOf(Style: TComputedStyle; const Size: TPhysicalSize): TPointF;
function UsedPerspective(Style: TComputedStyle): Single;

implementation

uses
  Math, blink.css_value, blink.css_value_keywords, blink.css_primitive_value, blink.css_length_resolver, blink.length,
  blink.length_functions, blink.layout_unit, blink.layout_style;

type
  Kw = TCSSValueID;

  { reads the arguments of a function, or the parts of a value that may be one or a list }
  TArguments = record
    Value: TCSSValue;
    Resolver: TCSSLengthResolver;
    function Count: LongInt;
    function At(Index: LongInt): TCSSValue;
    function Number(Index: LongInt): Double;
    { percentages are parts of 1 }
    function Factor(Index: LongInt): Double;
    function Degrees(Index: LongInt): Double;
    function Length(Index: LongInt; const Whole: TLayoutUnit): Single;
    function Pixels(Index: LongInt): Double;
  end;

function TArguments.Count: LongInt;
begin
  if Value is TCSSValueList then
    Result := TCSSValueList(Value).Count
  else
    Result := 1;
end;

function TArguments.At(Index: LongInt): TCSSValue;
begin
  if Value is TCSSValueList then
    Result := TCSSValueList(Value)[Index]
  else
    Result := Value;
end;

function TArguments.Number(Index: LongInt): Double;
begin
  Result := TCSSPrimitiveValue(At(Index)).ComputeNumber(Resolver);
end;

function TArguments.Factor(Index: LongInt): Double;
begin
  Result := Number(Index);
end;

function TArguments.Degrees(Index: LongInt): Double;
begin
  Result := TCSSPrimitiveValue(At(Index)).ComputeDegrees(Resolver);
end;

function TArguments.Length(Index: LongInt; const Whole: TLayoutUnit): Single;
begin
  Result := FloatValueForLength(TCSSPrimitiveValue(At(Index)).ConvertToLength(Resolver), Whole.ToFloat);
end;

function TArguments.Pixels(Index: LongInt): Double;
begin
  Result := TCSSPrimitiveValue(At(Index)).ComputeLength(Resolver);
end;

function ArgumentsOf(Value: TCSSValue; Style: TComputedStyle): TArguments;
begin
  Result.Value := Value;
  Result.Resolver := NewPixelResolver(Style.EffectiveZoom);
end;

function IsNone(Value: TCSSValue): Boolean;
begin
  Result := (Value = nil) or IsWordValue(Value, Kw.kNone);
end;

procedure ApplyTranslate(Style: TComputedStyle; const Size: TPhysicalSize; var M: TTransform);
var
  A: TArguments;
  X, Y, Z: Single;
begin
  if IsNone(Style.Translate) then
    Exit;
  A := ArgumentsOf(Style.Translate, Style);
  X := A.Length(0, Size.Width);
  Y := 0;
  Z := 0;
  if A.Count > 1 then
    Y := A.Length(1, Size.Height);
  if A.Count > 2 then
    Z := A.Pixels(2);
  M.Translate3d(X, Y, Z);
end;

procedure ApplyRotate(Style: TComputedStyle; var M: TTransform);
var
  A: TArguments;
begin
  if IsNone(Style.Rotate) then
    Exit;
  A := ArgumentsOf(Style.Rotate, Style);
  if A.Count = 1 then
    M.RotateAboutZAxis(A.Degrees(0))
  else
    M.RotateAbout(A.Number(0), A.Number(1), A.Number(2), A.Degrees(3));
end;

procedure ApplyScale(Style: TComputedStyle; var M: TTransform);
var
  A: TArguments;
  X, Y, Z: Double;
begin
  if IsNone(Style.Scale) then
    Exit;
  A := ArgumentsOf(Style.Scale, Style);
  X := A.Factor(0);
  Y := X;
  Z := 1;
  if A.Count > 1 then
    Y := A.Factor(1);
  if A.Count > 2 then
    Z := A.Factor(2);
  M.Scale3d(X, Y, Z);
end;

procedure ApplyFunction(F: TCSSFunctionValue; Style: TComputedStyle; const Size: TPhysicalSize; var M: TTransform);
var
  A: TArguments;
  X, Y: Double;
  Values: array[0..15] of Double;
  Zoom: Single;
  I: LongInt;
begin
  A := ArgumentsOf(F, Style);
  Zoom := Style.EffectiveZoom;
  case F.FunctionType of
    Kw.kScale:
      begin
        X := A.Factor(0);
        Y := X;
        if A.Count > 1 then
          Y := A.Factor(1);
        M.Scale3d(X, Y, 1);
      end;
    Kw.kScaleX:
      M.Scale3d(A.Factor(0), 1, 1);
    Kw.kScaleY:
      M.Scale3d(1, A.Factor(0), 1);
    Kw.kScaleZ:
      M.Scale3d(1, 1, A.Factor(0));
    Kw.kScale3d:
      begin
        X := A.Factor(0);
        Y := A.Factor(1);
        M.Scale3d(X, Y, A.Factor(2));
      end;
    Kw.kTranslate:
      begin
        X := A.Length(0, Size.Width);
        Y := 0;
        if A.Count > 1 then
          Y := A.Length(1, Size.Height);
        M.Translate3d(X, Y, 0);
      end;
    Kw.kTranslateX:
      M.Translate3d(A.Length(0, Size.Width), 0, 0);
    Kw.kTranslateY:
      M.Translate3d(0, A.Length(0, Size.Height), 0);
    Kw.kTranslateZ:
      M.Translate3d(0, 0, A.Pixels(0));
    Kw.kTranslate3d:
      begin
        X := A.Length(0, Size.Width);
        Y := A.Length(1, Size.Height);
        M.Translate3d(X, Y, A.Pixels(2));
      end;
    Kw.kRotate:
      begin
        X := 0;
        Y := 0;
        if A.Count = 3 then
        begin
          X := A.Pixels(1);
          Y := A.Pixels(2);
          M.Translate(X, Y);
        end;
        M.RotateAboutZAxis(A.Degrees(0));
        if A.Count = 3 then
          M.Translate(-X, -Y);
      end;
    Kw.kRotateZ:
      M.RotateAboutZAxis(A.Degrees(0));
    Kw.kRotateX:
      M.RotateAbout(1, 0, 0, A.Degrees(0));
    Kw.kRotateY:
      M.RotateAbout(0, 1, 0, A.Degrees(0));
    Kw.kRotate3d:
      M.RotateAbout(A.Number(0), A.Number(1), A.Number(2), A.Degrees(3));
    Kw.kSkew:
      begin
        X := A.Degrees(0);
        Y := 0;
        if A.Count > 1 then
          Y := A.Degrees(1);
        M.Skew(X, Y);
      end;
    Kw.kSkewX:
      M.Skew(A.Degrees(0), 0);
    Kw.kSkewY:
      M.Skew(0, A.Degrees(0));
    Kw.kMatrix:
      begin
        for I := 0 to 5 do
          Values[I] := A.Number(I);
        M.PreConcat(TTransform.Affine(Values[0], Values[1], Values[2], Values[3], Zoom * Values[4], Zoom * Values[5]));
      end;
    Kw.kMatrix3d:
      begin
        for I := 0 to 15 do
          Values[I] := A.Number(I);
        { as if the lengths in it were larger }
        if Zoom <> 1 then
          for I := 0 to 2 do
          begin
            Values[4 * I + 3] := Values[4 * I + 3] / Zoom;
            Values[12 + I] := Values[12 + I] * Zoom;
          end;
        M.PreConcat(TTransform.ColMajor(Values));
      end;
    Kw.kPerspective:
      if not IsWordValue(A.At(0), Kw.kNone) then
        M.ApplyPerspectiveDepth(Max(Single(A.Pixels(0)), Single(1)));
  end;
end;

procedure ApplyTransformList(Style: TComputedStyle; const Size: TPhysicalSize; var M: TTransform);
var
  Value: TCSSValue;
  I: LongInt;
begin
  Value := Style.Transform;
  if IsNone(Value) then
    Exit;
  if Value is TCSSFunctionValue then
    ApplyFunction(TCSSFunctionValue(Value), Style, Size, M)
  else
    for I := 0 to TCSSValueList(Value).Count - 1 do
      ApplyFunction(TCSSValueList(Value)[I] as TCSSFunctionValue, Style, Size, M);
end;

function Has3dTransform(Style: TComputedStyle): Boolean;
var
  Value: TCSSValue;
  I: LongInt;

  function Is3d(F: TCSSFunctionValue): Boolean;
  begin
    case F.FunctionType of
      Kw.kScaleZ, Kw.kScale3d, Kw.kTranslateZ, Kw.kTranslate3d, Kw.kRotateX, Kw.kRotateY, Kw.kRotate3d,
      Kw.kMatrix3d, Kw.kPerspective:
        Result := True;
    else
      Result := False;
    end;
  end;

begin
  Result := not IsNone(Style.Translate) and (ArgumentsOf(Style.Translate, Style).Count > 2)
    or not IsNone(Style.Rotate) and (ArgumentsOf(Style.Rotate, Style).Count > 1)
    or not IsNone(Style.Scale) and (ArgumentsOf(Style.Scale, Style).Count > 2);
  Value := Style.Transform;
  if Result or IsNone(Value) then
    Exit;
  if Value is TCSSFunctionValue then
    Exit(Is3d(TCSSFunctionValue(Value)));
  for I := 0 to TCSSValueList(Value).Count - 1 do
    if Is3d(TCSSValueList(Value)[I] as TCSSFunctionValue) then
      Exit(True);
end;

{ left, center, 30% and so on are lengths by now }
function PointOf(Value: TCSSValue; Style: TComputedStyle; const Size: TPhysicalSize; out Z: Single): TPointF;
var
  A: TArguments;
  First, Second: TCSSValue;
begin
  Z := 0;
  Result := TPointF.Create(Size.Width.ToFloat / 2, Size.Height.ToFloat / 2);
  if Value = nil then
    Exit;
  if Value is TCSSValuePair then
  begin
    First := TCSSValuePair(Value).First;
    Second := TCSSValuePair(Value).Second;
  end
  else
  begin
    A := ArgumentsOf(Value, Style);
    First := A.At(0);
    Second := nil;
    if A.Count > 1 then
      Second := A.At(1);
    if A.Count > 2 then
      Z := A.Pixels(2);
  end;
  Result.X := FloatValueForLength(ComputedLength(First, Style.EffectiveZoom), Size.Width.ToFloat);
  if Second <> nil then
    Result.Y := FloatValueForLength(ComputedLength(Second, Style.EffectiveZoom), Size.Height.ToFloat);
end;

function TransformOriginOf(Style: TComputedStyle; const Box: TPhysicalRect; out Z: Single): TPointF;
begin
  Result := PointOf(Style.TransformOrigin, Style, Box.Size, Z);
  Result.X := Result.X + Box.Left.ToFloat;
  Result.Y := Result.Y + Box.Top.ToFloat;
end;

function PerspectiveOriginOf(Style: TComputedStyle; const Size: TPhysicalSize): TPointF;
var
  Z: Single;
begin
  Result := PointOf(Style.PerspectiveOrigin, Style, Size, Z);
end;

function UsedPerspective(Style: TComputedStyle): Single;
begin
  Result := ComputedLength(Style.Perspective, Style.EffectiveZoom).Pixels;
  if Result < 1 then
    Result := 1;
end;

end.
