{ blink.style_transform - how the style moves, scales and turns a box. After Chromium 150's
  third_party/blink/renderer/core/css/resolver/transform_builder.cc,
  third_party/blink/renderer/core/style/style_*_transform_operation.h and
  third_party/blink/renderer/platform/transforms/*_operation.cc. Copyright (C) 1999-2011 Lars Knoll, Antti Koivisto,
  Dirk Mueller, Apple Inc., Torch Mobile Inc., Google Inc. and others; Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - The matrix is made from the CSS value at once; there are no operations in between, since nothing is animated.
  - offset-path and what goes with it isn't here yet. }
unit blink.style_transform;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, gfx.transform, blink.css_value, blink.computed_style;

{ each does its own part before what M does already. Size is that of the reference box }
type
  { kDepthThatDoesNothing: there is a function for it, like translateZ(0) }
  TTransformDepth = (kNoDepth, kDepthThatDoesNothing, kDepth);

  { What an animation has between two lists of functions that do not go together. Both are worked out to a matrix, and
    these are blended. That needs the size of the box, so it is only done here, where that is known. }
  TCSSInterpolatedTransform = class(TCSSFunctionValue)
  public
    { InSpace: something in one of the lists leaves the plane. Each list may also be the word none }
    constructor CreateBetween(From, Target: TCSSValue; Progress: Double; InSpace: Boolean);
    { both together, as "animation-composition: accumulate" wants it }
    constructor CreateSum(First, Second: TCSSValue; InSpace: Boolean);
  end;

procedure ApplyTranslate(Style: TComputedStyle; const Size: TSizeF; var M: TTransform);
procedure ApplyRotate(Style: TComputedStyle; var M: TTransform);
procedure ApplyScale(Style: TComputedStyle; var M: TTransform);
{ of the property transform }
procedure ApplyTransformList(Style: TComputedStyle; const Size: TSizeF; var M: TTransform);
procedure ApplyTransformValue(Value: TCSSValue; Zoom: Single; const Size: TSizeF; var M: TTransform);
{ is there one that leaves the plane? }
function Has3dTransform(Style: TComputedStyle): Boolean;
{ Z comes from transform-origin only }
{ does the property transform move anything out of the plane? }
function DepthOfTransformList(Style: TComputedStyle): TTransformDepth;
function TransformListHasPerspective(Style: TComputedStyle): Boolean;
{ the same for the properties translate, rotate and scale }
function TranslatesInDepth(Style: TComputedStyle): Boolean;
function RotatesInDepth(Style: TComputedStyle): Boolean;
function ScalesInDepth(Style: TComputedStyle): Boolean;
function TransformOriginOf(Style: TComputedStyle; const Box: TRectF; out Z: Single): TPointF;
function PerspectiveOriginOf(Style: TComputedStyle; const Size: TSizeF): TPointF;
function UsedPerspective(Style: TComputedStyle): Single;

implementation

uses
  Math, blink.css_value_keywords, blink.css_unit_type, blink.css_primitive_value, blink.css_length_resolver,
  blink.length, blink.length_functions, blink.layout_style, gfx.decomposed_transform;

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
    function Length(Index: LongInt; Whole: Single): Single;
    function Pixels(Index: LongInt): Double;
  end;

{ A property with a single value has no list around it. }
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

{ Whole is what a percentage refers to: the width or the height of the box. }
function TArguments.Length(Index: LongInt; Whole: Single): Single;
begin
  Result := FloatValueForLength(TCSSPrimitiveValue(At(Index)).ConvertToLength(Resolver), Whole);
end;

function TArguments.Pixels(Index: LongInt): Double;
begin
  Result := TCSSPrimitiveValue(At(Index)).ComputeLength(Resolver);
end;

function ArgumentsOf(Value: TCSSValue; Style: TComputedStyle): TArguments;
begin
  Result.Value := Value;
  Result.Resolver := PixelResolver(Style.EffectiveZoom);
end;

{ No value at all is the same as the word none. }
function IsNone(Value: TCSSValue): Boolean;
begin
  Result := (Value = nil) or IsWordValue(Value, Kw.kNone);
end;

{ The properties translate, rotate and scale come before transform, in this order, whatever order the style sheet has
  them in. }
procedure ApplyTranslate(Style: TComputedStyle; const Size: TSizeF; var M: TTransform);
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

{ One number turns in the plane of the page; four are an axis and an angle. }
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

{ One number is for both directions, but not for the depth. }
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

{ For all others it looks like the matrix that it is going to be. }
constructor TCSSInterpolatedTransform.CreateBetween(From, Target: TCSSValue; Progress: Double; InSpace: Boolean);
begin
  if InSpace then
    Create(Kw.kMatrix3d)
  else
    Create(Kw.kMatrix);
  Append(From);
  Append(Target);
  Append(TCSSNumericLiteralValue.Create(Progress, TUnitType.kNumber));
end;

constructor TCSSInterpolatedTransform.CreateSum(First, Second: TCSSValue; InSpace: Boolean);
begin
  CreateBetween(First, Second, 0, InSpace);
  { what a sum is known by }
  Append(TCSSNumericLiteralValue.Create(1, TUnitType.kNumber));
end;

procedure ApplyInterpolated(F: TCSSInterpolatedTransform; Zoom: Single; const Size: TSizeF; var M: TTransform);
var
  From, Target, Blended: TTransform;
  Progress: Double;
begin
  Progress := TCSSNumericLiteralValue(F[2]).DoubleValue;
  ApplyTransformValue(F[0], Zoom, Size, From);
  ApplyTransformValue(F[1], Zoom, Size, Target);
  { one that makes all flat has no parts, so it changes over at half of the way }
  if F.Count > 3 then
  begin
    if not AccumulateTransforms(From, Target, Blended) then
      Blended := Target;
  end
  else if not BlendTransforms(From, Target, Progress, Blended) then
    if Progress < 0.5 then
      Blended := From
    else
      Blended := Target;
  M.PreConcat(Blended);
end;

{ One of the functions of the property transform. Each of them works within what those before it have done. }
procedure ApplyFunction(F: TCSSFunctionValue; Zoom: Single; const Size: TSizeF; var M: TTransform);
var
  A: TArguments;
  X, Y: Double;
  Values: array[0..15] of Double;
  I: LongInt;
begin
  if F is TCSSInterpolatedTransform then
  begin
    ApplyInterpolated(TCSSInterpolatedTransform(F), Zoom, Size, M);
    Exit;
  end;
  A.Value := F;
  A.Resolver := PixelResolver(Zoom);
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
    { The form with three numbers is only there in SVG, where a drawing can turn about any point. }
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
        { Less than a pixel counts as one, or the picture would grow without limit. }
        M.ApplyPerspectiveDepth(Max(Single(A.Pixels(0)), Single(1)));
  end;
end;

{ A single function, or a list of them. }
procedure ApplyTransformValue(Value: TCSSValue; Zoom: Single; const Size: TSizeF; var M: TTransform);
var
  I: LongInt;
begin
  if IsNone(Value) then
    Exit;
  if Value is TCSSFunctionValue then
    ApplyFunction(TCSSFunctionValue(Value), Zoom, Size, M)
  else
    for I := 0 to TCSSValueList(Value).Count - 1 do
      ApplyFunction(TCSSValueList(Value)[I] as TCSSFunctionValue, Zoom, Size, M);
end;

procedure ApplyTransformList(Style: TComputedStyle; const Size: TSizeF; var M: TTransform);
begin
  ApplyTransformValue(Style.Transform, Style.EffectiveZoom, Size, M);
end;

{ Does the style name anything three-dimensional? Whether it has an effect is another question. }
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

{ This and the next two ask whether anything really moves out of the plane. }
function TranslatesInDepth(Style: TComputedStyle): Boolean;
var
  A: TArguments;
begin
  if IsNone(Style.Translate) then
    Exit(False);
  A := ArgumentsOf(Style.Translate, Style);
  Result := (A.Count > 2) and (A.Pixels(2) <> 0);
end;

function RotatesInDepth(Style: TComputedStyle): Boolean;
var
  A: TArguments;
begin
  if IsNone(Style.Rotate) then
    Exit(False);
  A := ArgumentsOf(Style.Rotate, Style);
  Result := (A.Count > 1) and ((A.Number(0) <> 0) or (A.Number(1) <> 0));
end;

function ScalesInDepth(Style: TComputedStyle): Boolean;
var
  A: TArguments;
begin
  if IsNone(Style.Scale) then
    Exit(False);
  A := ArgumentsOf(Style.Scale, Style);
  Result := (A.Count > 2) and (A.Factor(2) <> 1);
end;

{ translateZ(0) does nothing to the picture, but pages use it to ask for a layer of its own, and Chromium treats it
  differently from nothing. }
function DepthOf(F: TCSSFunctionValue; Style: TComputedStyle): TTransformDepth;
var
  A: TArguments;
  HasEffect: Boolean;
begin
  A := ArgumentsOf(F, Style);
  case F.FunctionType of
    Kw.kScaleZ: HasEffect := A.Factor(0) <> 1;
    Kw.kScale3d: HasEffect := A.Factor(2) <> 1;
    Kw.kTranslateZ: HasEffect := A.Pixels(0) <> 0;
    Kw.kTranslate3d: HasEffect := A.Pixels(2) <> 0;
    Kw.kRotateX, Kw.kRotateY: HasEffect := A.Degrees(0) <> 0;
    Kw.kRotate3d: HasEffect := (A.Degrees(3) <> 0) and ((A.Number(0) <> 0) or (A.Number(1) <> 0));
    Kw.kMatrix3d: HasEffect := True;
  else
    Exit(kNoDepth);
  end;
  if HasEffect then
    Result := kDepth
  else
    Result := kDepthThatDoesNothing;
end;

{ The largest of them all. }
function DepthOfTransformList(Style: TComputedStyle): TTransformDepth;
var
  Value: TCSSValue;
  I: LongInt;
  Next: TTransformDepth;
begin
  Result := kNoDepth;
  Value := Style.Transform;
  if IsNone(Value) then
    Exit;
  if Value is TCSSFunctionValue then
    Exit(DepthOf(TCSSFunctionValue(Value), Style));
  for I := 0 to TCSSValueList(Value).Count - 1 do
  begin
    Next := DepthOf(TCSSValueList(Value)[I] as TCSSFunctionValue, Style);
    if Next > Result then
      Result := Next;
  end;
end;

function TransformListHasPerspective(Style: TComputedStyle): Boolean;
var
  Value: TCSSValue;
  I: LongInt;
begin
  Value := Style.Transform;
  if IsNone(Value) then
    Exit(False);
  if Value is TCSSFunctionValue then
    Exit(TCSSFunctionValue(Value).FunctionType = Kw.kPerspective);
  for I := 0 to TCSSValueList(Value).Count - 1 do
    if (TCSSValueList(Value)[I] as TCSSFunctionValue).FunctionType = Kw.kPerspective then
      Exit(True);
  Result := False;
end;

{ Without a value it is the middle of the box. }
function PointOf(Value: TCSSValue; Style: TComputedStyle; const Size: TSizeF; out Z: Single): TPointF;
var
  A: TArguments;
  First, Second: TCSSValue;
begin
  Z := 0;
  Result := TPointF.Create(Size.Width / 2, Size.Height / 2);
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
  Result.X := FloatValueForLength(ComputedLength(First, Style.EffectiveZoom), Size.Width);
  if Second <> nil then
    Result.Y := FloatValueForLength(ComputedLength(Second, Style.EffectiveZoom), Size.Height);
end;

{ Counted from the corner of Box, and given in the coordinates that Box is in. }
function TransformOriginOf(Style: TComputedStyle; const Box: TRectF; out Z: Single): TPointF;
begin
  Result := PointOf(Style.TransformOrigin, Style, Box.Size, Z);
  Result.X := Result.X + Box.X;
  Result.Y := Result.Y + Box.Y;
end;

function PerspectiveOriginOf(Style: TComputedStyle; const Size: TSizeF): TPointF;
var
  Z: Single;
begin
  Result := PointOf(Style.PerspectiveOrigin, Style, Size, Z);
end;

{ In pixels, and at least one. }
function UsedPerspective(Style: TComputedStyle): Single;
begin
  Result := ComputedLength(Style.Perspective, Style.EffectiveZoom).Pixels;
  if Result < 1 then
    Result := 1;
end;

end.
