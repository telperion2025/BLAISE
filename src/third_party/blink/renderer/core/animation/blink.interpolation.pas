{ blink.interpolation - what lies between two values of a property. After Chromium 150's
  third_party/blink/renderer/core/animation/, there above all the many *_interpolation_type.cc,
  interpolable_transform_list.cc, interpolable_filter.cc, interpolable_shadow.cc, interpolable_color.cc and
  list_interpolation_functions.cc, and platform/transforms/transform_operations.cc. Copyright 2013-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/chromium.txt.

  https://drafts.csswg.org/css-values-4/#combining-values says for each kind of value how its middle is found: numbers
  and lengths by counting, colours in a space of colours, lists item by item, transforms function by function as long
  as these are the same ones, and all that has no middle changes over at half of the way.

  What is different here:
  - The original has a class for the values of nearly each property. Here all of it works on the computed values of CSS
    as they are, and most of them need no code of their own: two values that are alike but for their parts have a
    middle that is made of the middles of the parts.
  - Pictures, gradients among them, change over at half of the way. They do not fade into each other. }
unit blink.interpolation;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.css_property_names, blink.css_value;

{ T is 0 at A and 1 at B, and may be beyond either. A and B are computed values, as ComputedStyleValue gives them.
  nil if there is nothing between the two }
function InterpolateValues(ID: TCSSPropertyID; A, B: TCSSValue; T: Double): TCSSValue;
{ the same, but what has no middle changes over at half of the way }
function InterpolateOrSwap(ID: TCSSPropertyID; A, B: TCSSValue; T: Double): TCSSValue;
{ Both together, as "composite: add" says. B alone if the two cannot be added }
function AddValues(ID: TCSSPropertyID; A, B: TCSSValue; IsAccumulated: Boolean = False): TCSSValue;

implementation

uses
  Math, blink.css_value_keywords, blink.css_unit_type, blink.css_primitive_value, blink.css_values, blink.color,
  blink.css_color_value, blink.css_path_values, blink.svg_path, blink.math_functions,
  blink.style_transform, gfx.geometry, gfx.decomposed_transform, skia.color;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

var
  { All goes the same way when two values are added, only that both of them count in full. }
  IsAdding: Boolean = False;
  { while IsAdding: "accumulate" instead of "add". Lists are not put behind each other, but added item by item. And as
    something of its own size is scaled by 1, twice as large and three times as large are four times as large }
  IsAccumulating: Boolean = False;

function Between(A, B, T: Double): Double; inline;
begin
  if IsAdding then Result := A + B else Result := A * (1 - T) + B * T;
end;

function IsWord(Value: TCSSValue; ID: TCSSValueID): Boolean; inline;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = ID);
end;

function Literal(Value: Double; UnitType: TUnitType = TUnitType.kNumber): TCSSPrimitiveValue; inline;
begin
  Result := TCSSNumericLiteralValue.Create(Value, UnitType);
end;

{ --- single numbers --- }

{ Numbers of the same unit are simple. A length and a percentage meet in calc(). }
function BetweenPrimitives(A, B: TCSSPrimitiveValue; T: Double): TCSSValue;

  function UnitOf(Value: TCSSPrimitiveValue): TUnitType;
  begin
    Result := TCSSNumericLiteralValue(Value).UnitType;
    if Result = TUnitType.kInteger then Result := TUnitType.kNumber;
  end;

  function Times(Value: TCSSPrimitiveValue; Factor: Double): TCSSMathExpressionNode;
  begin
    Result := TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(Value.ToMathExpressionNode,
      TCSSMathExpressionNumericLiteral.Create(Factor, TUnitType.kNumber), TCalculationOperator.kMultiply);
  end;

var
  Left, Right: TCSSMathExpressionNode;
  Sum: TCSSMathExpressionNode;
  { 0px is as good as 0% }
  function IsZeroPixels(Value: TCSSPrimitiveValue): Boolean;
  begin
    Result := (Value is TCSSNumericLiteralValue) and (UnitOf(Value) = TUnitType.kPixels) and
      (TCSSNumericLiteralValue(Value).DoubleValue = 0);
  end;

begin
  if IsZeroPixels(A) and (B is TCSSNumericLiteralValue) and B.IsPercentage then A := Literal(0, TUnitType.kPercentage)
  else if IsZeroPixels(B) and (A is TCSSNumericLiteralValue) and A.IsPercentage then
    B := Literal(0, TUnitType.kPercentage);
  if (A is TCSSNumericLiteralValue) and (B is TCSSNumericLiteralValue) and (UnitOf(A) = UnitOf(B)) then
    Exit(Literal(Between(TCSSNumericLiteralValue(A).DoubleValue, TCSSNumericLiteralValue(B).DoubleValue, T),
      UnitOf(A)));
  if IsAdding then
  begin
    Left := A.ToMathExpressionNode;
    Right := B.ToMathExpressionNode;
  end
  else
  begin
    Left := Times(A, 1 - T);
    Right := Times(B, T);
  end;
  if (Left = nil) or (Right = nil) then Exit(nil);
  { nil if the two are not of the same kind, such as a number and a length }
  Sum := TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(Left, Right, TCalculationOperator.kAdd);
  if Sum = nil then Exit(nil);
  Result := TCSSMathFunctionValue.Create(Sum, TCSSValueRange.kAll);
end;

{ Colours as they have been since the beginning of the web are mixed in sRGB, and all others in Oklab, which goes more
  evenly for the eye. }
function BetweenColors(A, B: TCSSColor; T: Double): TCSSValue;
var
  First, Second: TSkColor4f;
  Alpha: Double;

  function Part(X, Y: Double): LongInt;
  begin
    Result := Round(Max(0.0, Min(1.0, (X * First.A + Y * Second.A) / Alpha)) * 255);
  end;

var
  Space: TColorSpace;
  NoHue: TColorHueMethod;
begin
  if IsAdding then
  begin
    { as light: each part, as much as its share of the colour is }
    First := A.Value.ToSkColor4f;
    Second := B.Value.ToSkColor4f;
    Alpha := Min(1.0, First.A + Second.A);
    if Alpha = 0 then Exit(B);
    Exit(TCSSColor.Create(TColor.FromRGBA(Part(First.R, Second.R), Part(First.G, Second.G), Part(First.B, Second.B),
      Round(Alpha * 255))));
  end;
  Space := TColorSpace.kOklab;
  if (A.Value.ColorSpace in kLegacyColorSpaces) and (B.Value.ColorSpace in kLegacyColorSpaces) then
    Space := TColorSpace.kSRGBLegacy;
  NoHue.Reset;
  Result := TCSSColor.Create(TColor.InterpolateColors(Space, NoHue, A.Value, B.Value, T));
end;

{ --- values that are made of others --- }

function BetweenValues(A, B: TCSSValue; T: Double): TCSSValue; forward;

type
  { writes down the parts }
  TPartCollector = class(TCSSValueMap)
  public
    Parts: TCSSValues;
    Count: SizeInt;
    function Map(Value: TCSSValue): TCSSValue; override;
  end;

  { puts the same word in the place of each, so that only what is around them remains to be compared }
  TPartEraser = class(TCSSValueMap)
  public
    function Map(Value: TCSSValue): TCSSValue; override;
  end;

  { puts others in their places }
  TPartReplacer = class(TCSSValueMap)
  public
    Parts: TCSSValues;
    Next: SizeInt;
    function Map(Value: TCSSValue): TCSSValue; override;
  end;

function TPartCollector.Map(Value: TCSSValue): TCSSValue;
begin
  if Count = Length(Parts) then SetLength(Parts, 2 * Count + 4);
  Parts[Count] := Value;
  Inc(Count);
  Result := Value;
end;

function TPartEraser.Map(Value: TCSSValue): TCSSValue;
begin
  if Value = nil then Result := nil else Result := TCSSIdentifierValue.Create(Kw.kNone);
end;

function TPartReplacer.Map(Value: TCSSValue): TCSSValue;
begin
  Result := Parts[Next];
  Inc(Next);
end;

{ The same around the parts, and as many of them? }
function HaveSameFrame(A, B: TCSSValue): Boolean;
var
  Eraser: TPartEraser;
begin
  Eraser := TPartEraser.Create;
  try
    Result := TCSSValue.Same(A.Mapped(Eraser), B.Mapped(Eraser));
  finally
    Eraser.Free;
  end;
end;

function PartsOf(Value: TCSSValue): TCSSValues;
var
  Collector: TPartCollector;
begin
  Collector := TPartCollector.Create;
  try
    Value.Mapped(Collector);
    Result := Copy(Collector.Parts, 0, Collector.Count);
  finally
    Collector.Free;
  end;
end;

{ Works for all of them: pairs, lists, functions, shapes and so on. }
function BetweenParts(A, B: TCSSValue; T: Double): TCSSValue;
var
  First, Second: TCSSValues;
  Replacer: TPartReplacer;
  I: SizeInt;
begin
  if not HaveSameFrame(A, B) then Exit(nil);
  First := PartsOf(A);
  Second := PartsOf(B);
  if (First = nil) or (Length(First) <> Length(Second)) then Exit(nil);
  for I := 0 to High(First) do
    if First[I] <> nil then
    begin
      First[I] := BetweenValues(First[I], Second[I], T);
      if First[I] = nil then Exit(nil);
    end;
  Replacer := TPartReplacer.Create;
  try
    Replacer.Parts := First;
    Replacer.Next := 0;
    Result := A.Mapped(Replacer);
  finally
    Replacer.Free;
  end;
end;

{ Two paths have something between them if they go by the same commands. }
function BetweenPaths(A, B: TCSSPathValue; T: Double): TCSSValue;
var
  First, Second: TSVGPathSegments;
  I: SizeInt;

  function Point(const X, Y: TPointF): TPointF;
  begin
    Result.X := Between(X.X, Y.X, T);
    Result.Y := Between(X.Y, Y.Y, T);
  end;

begin
  if (A.IsEvenOdd <> B.IsEvenOdd) or (Length(A.Segments) <> Length(B.Segments)) then Exit(nil);
  First := AbsoluteSegments(A.Segments);
  Second := AbsoluteSegments(B.Segments);
  if Length(First) <> Length(Second) then Exit(nil);
  for I := 0 to High(First) do
  begin
    if First[I].Command <> Second[I].Command then Exit(nil);
    First[I].TargetPoint := Point(First[I].TargetPoint, Second[I].TargetPoint);
    First[I].Point1 := Point(First[I].Point1, Second[I].Point1);
    First[I].Point2 := Point(First[I].Point2, Second[I].Point2);
    { the two switches of an arc change over at half of the way }
    if T >= 0.5 then
    begin
      First[I].ArcLarge := Second[I].ArcLarge;
      First[I].ArcSweep := Second[I].ArcSweep;
    end;
  end;
  Result := TCSSPathValue.Create(First, A.IsEvenOdd, True);
end;

{ 1/1 and 4/1 meet at 2/1, as each step makes it as many times as wide }
function BetweenRatios(A, B: TCSSRatioValue; T: Double): TCSSValue;
var
  First, Second: Double;

  function RatioOf(Value: TCSSRatioValue): Double;
  var
    Width, Height: Double;
  begin
    if not Value.First.GetValueIfKnown(Width) or not Value.Second.GetValueIfKnown(Height) or (Width <= 0) or
      (Height <= 0) then Exit(0);
    Result := Width / Height;
  end;

begin
  First := RatioOf(A);
  Second := RatioOf(B);
  if (First = 0) or (Second = 0) then Exit(nil);
  Result := TCSSRatioValue.Create(Literal(Exp(Between(Ln(First), Ln(Second), T))), Literal(1));
end;

function BetweenValues(A, B: TCSSValue; T: Double): TCSSValue;
begin
  if TCSSValue.Same(A, B) and not IsAdding then Exit(B);
  if (A = nil) or (B = nil) then Exit(nil);
  if (A is TCSSPrimitiveValue) and (B is TCSSPrimitiveValue) then
    Exit(BetweenPrimitives(TCSSPrimitiveValue(A), TCSSPrimitiveValue(B), T));
  if A.ClassType <> B.ClassType then Exit(nil);
  if A is TCSSColor then Exit(BetweenColors(TCSSColor(A), TCSSColor(B), T));
  if A is TCSSPathValue then Exit(BetweenPaths(TCSSPathValue(A), TCSSPathValue(B), T));
  if A is TCSSRatioValue then Exit(BetweenRatios(TCSSRatioValue(A), TCSSRatioValue(B), T));
  Result := BetweenParts(A, B, T);
end;

{ --- lists --- }

{ the items, also if there is only one. None for the word none }
function ItemsOf(Value: TCSSValue): TCSSValues;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  Result := nil;
  if (Value = nil) or IsWord(Value, Kw.kNone) then Exit;
  if (Value is TCSSValueList) and not (Value is TCSSFunctionValue) then
  begin
    List := TCSSValueList(Value);
    SetLength(Result, List.Count);
    for I := 0 to List.Count - 1 do Result[I] := List[I];
  end
  else
  begin
    SetLength(Result, 1);
    Result[0] := Value;
  end;
end;

function ListOf(const Items: TCSSValues; Separator: TCSSValueListSeparator): TCSSValue;
var
  List: TCSSValueList;
  Item: TCSSValue;
begin
  if Items = nil then Exit(TCSSIdentifierValue.Create(Kw.kNone));
  List := TCSSValueList.Create(Separator);
  for Item in Items do List.Append(Item);
  Result := List;
end;

{ Lists of positions and sizes of backgrounds start again from the beginning until both are of the same length. }
function BetweenRepeatedLists(A, B: TCSSValue; T: Double): TCSSValue;
var
  First, Second, Items: TCSSValues;
  I, Count: SizeInt;
begin
  First := ItemsOf(A);
  Second := ItemsOf(B);
  if (First = nil) or (Second = nil) then Exit(nil);
  Count := Length(First);
  while Count mod Length(Second) <> 0 do Inc(Count, Length(First));
  if Count > 1000 then Exit(nil);
  Items := nil;
  SetLength(Items, Count);
  for I := 0 to Count - 1 do
  begin
    Items[I] := BetweenValues(First[I mod Length(First)], Second[I mod Length(Second)], T);
    if Items[I] = nil then Exit(nil);
  end;
  Result := ListOf(Items, TCSSValueListSeparator.kComma);
end;

{ --- shadows and filters --- }

{ one that nobody sees, of the same kind as Other }
function EmptyShadow(Other: TCSSShadowValue): TCSSShadowValue;
var
  Zero, Spread: TCSSPrimitiveValue;
  Color: TCSSValue;
begin
  Zero := Literal(0, TUnitType.kPixels);
  Spread := nil;
  if Other.Spread <> nil then Spread := Zero;
  Color := nil;
  if Other.Color <> nil then Color := TCSSColor.Create(TColor.FromRGBA(0, 0, 0, 0));
  Result := TCSSShadowValue.Create(Zero, Zero, Zero, Spread, Other.Style, Color);
end;

{ Its edge cannot be sharper than sharp, however far an animation shoots beyond its end. }
function WithoutNegativeBlur(Value: TCSSValue): TCSSValue;
var
  Shadow: TCSSShadowValue;
begin
  Result := Value;
  Shadow := Value as TCSSShadowValue;
  if (Shadow.Blur is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(Shadow.Blur).DoubleValue < 0) then
    Result := TCSSShadowValue.Create(Shadow.X, Shadow.Y, Literal(0, TUnitType.kPixels), Shadow.Spread, Shadow.Style,
      Shadow.Color);
end;

function BetweenShadows(A, B: TCSSValue; T: Double): TCSSValue;
var
  First, Second: TCSSValues;
  X, Y: TCSSValue;
  I: SizeInt;
begin
  First := ItemsOf(A);
  Second := ItemsOf(B);
  SetLength(First, Max(Length(First), Length(Second)));
  for I := 0 to High(First) do
  begin
    X := First[I];
    Y := nil;
    if I < Length(Second) then Y := Second[I];
    if X = nil then X := EmptyShadow(Y as TCSSShadowValue)
    else if Y = nil then Y := EmptyShadow(X as TCSSShadowValue);
    First[I] := BetweenValues(X, Y, T);
    if First[I] = nil then Exit(nil);
    First[I] := WithoutNegativeBlur(First[I]);
  end;
  Result := ListOf(First, TCSSValueListSeparator.kComma);
end;

{ The filter of this kind that does nothing. nil if there is none. }
function EmptyFilter(Filter: TCSSValue): TCSSValue;
var
  F: TCSSFunctionValue;
begin
  if not (Filter is TCSSFunctionValue) then Exit(nil);
  F := TCSSFunctionValue.Create(TCSSFunctionValue(Filter).FunctionType);
  case F.FunctionType of
    Kw.kBlur: F.Append(Literal(0, TUnitType.kPixels));
    Kw.kGrayscale, Kw.kInvert, Kw.kSepia: F.Append(Literal(0));
    Kw.kBrightness, Kw.kContrast, Kw.kOpacity, Kw.kSaturate: F.Append(Literal(1));
    Kw.kHueRotate: F.Append(Literal(0, TUnitType.kDegrees));
    Kw.kDropShadow:
      begin
        if (TCSSFunctionValue(Filter).Count = 0) or not (TCSSFunctionValue(Filter)[0] is TCSSShadowValue) then
          Exit(nil);
        F.Append(EmptyShadow(TCSSShadowValue(TCSSFunctionValue(Filter)[0])));
      end;
    else Exit(nil);
  end;
  Result := F;
end;

{ blur() is the same as blur(0), and brightness() as brightness(1); 50% is 0.5 }
function FullFilter(Filter: TCSSValue): TCSSValue;
var
  F, Full: TCSSFunctionValue;
  Value: Double;
begin
  Result := Filter;
  if not (Filter is TCSSFunctionValue) then Exit;
  F := TCSSFunctionValue(Filter);
  if F.Count = 0 then
  begin
    Full := TCSSFunctionValue.Create(F.FunctionType);
    case F.FunctionType of
      Kw.kGrayscale, Kw.kInvert, Kw.kSepia: Full.Append(Literal(1));
      else Exit(EmptyFilter(Filter));
    end;
    Exit(Full);
  end;
  if (F[0] is TCSSPrimitiveValue) and TCSSPrimitiveValue(F[0]).IsPercentage and
    TCSSPrimitiveValue(F[0]).GetValueIfKnown(Value) then
  begin
    Full := TCSSFunctionValue.Create(F.FunctionType);
    Full.Append(Literal(Value / 100));
    Result := Full;
  end;
end;

{ Only opacity and the like may not go below 0, and some not above 1; what draws them sees to the second. }
function BetweenFilters(A, B: TCSSValue; T: Double): TCSSValue;
var
  First, Second: TCSSValues;
  X, Y: TCSSValue;
  F: TCSSFunctionValue;
  I: SizeInt;
begin
  First := ItemsOf(A);
  Second := ItemsOf(B);
  SetLength(First, Max(Length(First), Length(Second)));
  for I := 0 to High(First) do
  begin
    X := First[I];
    Y := nil;
    if I < Length(Second) then Y := Second[I];
    if X = nil then X := EmptyFilter(Y) else X := FullFilter(X);
    if Y = nil then Y := EmptyFilter(X) else Y := FullFilter(Y);
    First[I] := BetweenValues(X, Y, T);
    if First[I] = nil then Exit(nil);
    if First[I] is TCSSFunctionValue then
    begin
      F := TCSSFunctionValue(First[I]);
      if (F.FunctionType <> Kw.kHueRotate) and (F.Count = 1) and (F[0] is TCSSNumericLiteralValue) and
        (TCSSNumericLiteralValue(F[0]).DoubleValue < 0) then
      begin
        X := Literal(0, TCSSNumericLiteralValue(F[0]).UnitType);
        F := TCSSFunctionValue.Create(F.FunctionType);
        F.Append(X);
        First[I] := F;
      end;
    end;
  end;
  Result := ListOf(First, TCSSValueListSeparator.kSpace);
end;

{ --- transforms --- }

type
  TTransformFamily = (kOther, kTranslate, kScale, kRotate, kSkew, kPerspective, kMatrix);
  { a function of three values, or a turn with an axis and an angle }
  TThree = array[0..2] of TCSSPrimitiveValue;
  TTurn = record
    X, Y, Z, Degrees: Double;
  end;

function FamilyOf(F: TCSSFunctionValue): TTransformFamily;
begin
  if F is TCSSInterpolatedTransform then Exit(TTransformFamily.kOther);
  case F.FunctionType of
    Kw.kTranslate, Kw.kTranslateX, Kw.kTranslateY, Kw.kTranslateZ, Kw.kTranslate3d:
      Result := TTransformFamily.kTranslate;
    Kw.kScale, Kw.kScaleX, Kw.kScaleY, Kw.kScaleZ, Kw.kScale3d: Result := TTransformFamily.kScale;
    Kw.kRotate, Kw.kRotateX, Kw.kRotateY, Kw.kRotateZ, Kw.kRotate3d:
      { the one about a point is only in SVG }
      if (F.FunctionType = Kw.kRotate) and (F.Count > 1) then Result := TTransformFamily.kOther
      else Result := TTransformFamily.kRotate;
    Kw.kSkew, Kw.kSkewX, Kw.kSkewY: Result := TTransformFamily.kSkew;
    Kw.kPerspective: Result := TTransformFamily.kPerspective;
    Kw.kMatrix, Kw.kMatrix3d: Result := TTransformFamily.kMatrix;
    else Result := TTransformFamily.kOther;
  end;
end;

function IsInSpace(F: TCSSFunctionValue): Boolean;
begin
  case F.FunctionType of
    Kw.kTranslateZ, Kw.kTranslate3d, Kw.kScaleZ, Kw.kScale3d, Kw.kRotateX, Kw.kRotateY, Kw.kRotate3d, Kw.kMatrix3d,
    Kw.kPerspective: Result := True;
    else Result := False;
  end;
end;

{ what a function that moves, scales or slants does along each axis. nil for F gives one that does nothing }
function ThreeOf(F: TCSSFunctionValue; Family: TTransformFamily): TThree;
var
  I: LongInt;
begin
  for I := 0 to 2 do
    case Family of
      TTransformFamily.kScale: Result[I] := Literal(1);
      TTransformFamily.kSkew: Result[I] := Literal(0, TUnitType.kDegrees);
      else Result[I] := Literal(0, TUnitType.kPixels);
    end;
  if F = nil then Exit;
  case F.FunctionType of
    Kw.kTranslateX, Kw.kScaleX, Kw.kSkewX: Result[0] := TCSSPrimitiveValue(F[0]);
    Kw.kTranslateY, Kw.kScaleY, Kw.kSkewY: Result[1] := TCSSPrimitiveValue(F[0]);
    Kw.kTranslateZ, Kw.kScaleZ: Result[2] := TCSSPrimitiveValue(F[0]);
    else
      begin
        for I := 0 to Min(2, F.Count - 1) do Result[I] := TCSSPrimitiveValue(F[I]);
        if (F.FunctionType = Kw.kScale) and (F.Count = 1) then Result[1] := Result[0];
      end;
  end;
end;

function KnownNumber(Value: TCSSValue): Double;
begin
  Result := 0;
  if Value is TCSSPrimitiveValue then TCSSPrimitiveValue(Value).GetValueIfKnown(Result);
end;

{ In degrees, whatever the unit. }
function DegreesOf(Value: TCSSValue): Double;
begin
  if Value is TCSSNumericLiteralValue then
    Value := TCSSNumericLiteralValue(Value).CreateCanonicalUnitValue;
  Result := KnownNumber(Value);
end;

function TurnOf(F: TCSSFunctionValue): TTurn;
begin
  Result.X := 0;
  Result.Y := 0;
  Result.Z := 0;
  case F.FunctionType of
    Kw.kRotateX: Result.X := 1;
    Kw.kRotateY: Result.Y := 1;
    Kw.kRotate3d:
      begin
        Result.X := KnownNumber(F[0]);
        Result.Y := KnownNumber(F[1]);
        Result.Z := KnownNumber(F[2]);
        Result.Degrees := DegreesOf(F[3]);
        Exit;
      end;
    else Result.Z := 1;
  end;
  Result.Degrees := DegreesOf(F[0]);
end;

{ About the same axis the angles are counted through, so that one from 0 to 720 degrees goes round twice. About
  different ones it goes the shortest way. }
function BetweenTurns(A, B: TTurn; T: Double): TTurn;
var
  LengthA, LengthB: Double;
begin
  LengthA := Sqrt(Sqr(A.X) + Sqr(A.Y) + Sqr(A.Z));
  LengthB := Sqrt(Sqr(B.X) + Sqr(B.Y) + Sqr(B.Z));
  { one that does not turn takes the axis of the other }
  if (LengthA = 0) or (A.Degrees = 0) then
  begin
    A := B;
    A.Degrees := 0;
    LengthA := LengthB;
  end
  else if (LengthB = 0) or (B.Degrees = 0) then
  begin
    B := A;
    B.Degrees := 0;
    LengthB := LengthA;
  end;
  if (LengthA = 0) or (LengthB = 0) then
  begin
    Result := B;
    Exit;
  end;
  if (A.X * B.X + A.Y * B.Y + A.Z * B.Z) / (LengthA * LengthB) > 1 - 1E-6 then
  begin
    Result := B;
    Result.Degrees := Between(A.Degrees, B.Degrees, T);
  end
  else if IsAdding then
    (TQuaternion.FromAxisAngle(A.X, A.Y, A.Z, A.Degrees) * TQuaternion.FromAxisAngle(B.X, B.Y, B.Z, B.Degrees)).
      ToAxisAngle(Result.X, Result.Y, Result.Z, Result.Degrees)
  else TQuaternion.FromAxisAngle(A.X, A.Y, A.Z, A.Degrees).Slerp(TQuaternion.FromAxisAngle(B.X, B.Y, B.Z, B.Degrees),
    T).ToAxisAngle(Result.X, Result.Y, Result.Z, Result.Degrees);
end;

function FunctionOf(ID: TCSSValueID; const Arguments: array of TCSSValue): TCSSFunctionValue;
var
  Argument: TCSSValue;
begin
  Result := TCSSFunctionValue.Create(ID);
  for Argument in Arguments do Result.Append(Argument);
end;

{ Between two functions of the same family. One of the two may be nil, and is then the one that does nothing. nil if
  they must be taken as matrices }
function BetweenFunctions(A, B: TCSSFunctionValue; T: Double): TCSSFunctionValue;
var
  Family: TTransformFamily;
  Some: TCSSFunctionValue;
  First, Second: TThree;
  Mid: array[0..2] of TCSSValue;
  Turn, OtherTurn: TTurn;
  I: LongInt;
  InSpace: Boolean;

  { 1 / d, and 0 for none }
  function InverseDepth(F: TCSSFunctionValue): Double;
  begin
    if (F = nil) or IsWord(F[0], Kw.kNone) then Exit(0);
    Result := 1 / Max(1.0, KnownNumber(F[0]));
  end;

begin
  Result := nil;
  Some := A;
  if Some = nil then Some := B;
  Family := FamilyOf(Some);
  if (A <> nil) and (B <> nil) then
  begin
    if FamilyOf(B) <> Family then Exit;
    if (A.FunctionType = B.FunctionType) and (A.Count = B.Count) and
      not (IsAdding and (Family = TTransformFamily.kScale)) then
      { what is written the same way at both ends stays so in between }
      case Family of
        TTransformFamily.kTranslate, TTransformFamily.kScale, TTransformFamily.kSkew:
          Exit(TCSSFunctionValue(BetweenParts(A, B, T)));
      end
    { skewX() and skewY() have no function in common }
    else if Family = TTransformFamily.kSkew then Exit;
  end;
  InSpace := (A <> nil) and IsInSpace(A) or (B <> nil) and IsInSpace(B);
  case Family of
    TTransformFamily.kTranslate, TTransformFamily.kScale, TTransformFamily.kSkew:
      begin
        First := ThreeOf(A, Family);
        Second := ThreeOf(B, Family);
        for I := 0 to 2 do
        begin
          if IsAdding and (Family = TTransformFamily.kScale) then
            Mid[I] := Literal(KnownNumber(First[I]) + KnownNumber(Second[I]) - 1)
          else Mid[I] := BetweenValues(First[I], Second[I], T);
          if Mid[I] = nil then Exit;
        end;
        case Family of
          TTransformFamily.kTranslate:
            if InSpace then Result := FunctionOf(Kw.kTranslate3d, Mid)
            else Result := FunctionOf(Kw.kTranslate, [Mid[0], Mid[1]]);
          TTransformFamily.kScale:
            if InSpace then Result := FunctionOf(Kw.kScale3d, Mid)
            else Result := FunctionOf(Kw.kScale, [Mid[0], Mid[1]]);
          { skew(a, b) is not skewX(a) skewY(b), so the plain ones stay as they are }
          else
            if Some.FunctionType = Kw.kSkew then Result := FunctionOf(Kw.kSkew, [Mid[0], Mid[1]])
            else if Some.FunctionType = Kw.kSkewX then Result := FunctionOf(Kw.kSkewX, [Mid[0]])
            else Result := FunctionOf(Kw.kSkewY, [Mid[1]]);
        end;
      end;
    TTransformFamily.kRotate:
      begin
        Turn := TurnOf(Some);
        OtherTurn := Turn;
        if (A <> nil) and (B <> nil) then OtherTurn := TurnOf(B)
        else if A = nil then Turn.Degrees := 0
        else OtherTurn.Degrees := 0;
        Turn := BetweenTurns(Turn, OtherTurn, T);
        if InSpace then
          Result := FunctionOf(Kw.kRotate3d, [Literal(Turn.X), Literal(Turn.Y), Literal(Turn.Z),
            Literal(Turn.Degrees, TUnitType.kDegrees)])
        else Result := FunctionOf(Kw.kRotate, [Literal(Turn.Degrees, TUnitType.kDegrees)]);
      end;
    TTransformFamily.kPerspective:
      begin
        T := Between(InverseDepth(A), InverseDepth(B), T);
        if T <= 0 then Result := FunctionOf(Kw.kPerspective, [TCSSIdentifierValue.Create(Kw.kNone)])
        else Result := FunctionOf(Kw.kPerspective, [Literal(1 / T, TUnitType.kPixels)]);
      end;
  end;
end;

{ all functions from Start on, as one list }
function RestOf(const Items: TCSSValues; Start: SizeInt): TCSSValue;
begin
  Result := ListOf(Copy(Items, Start, Length(Items)), TCSSValueListSeparator.kSpace);
end;

{ https://drafts.csswg.org/css-transforms-1/#interpolation-of-transforms: as long as both lists have functions of the
  same family at the same place these are blended one by one. The rest of both is worked out to one matrix each.
  For that the size of the box may be needed, so it is put off until something is painted. }
function BetweenTransforms(A, B: TCSSValue; T: Double): TCSSValue;
var
  First, Second, Items: TCSSValues;
  X, Y, Mid: TCSSFunctionValue;
  I, J: SizeInt;
  InSpace: Boolean;
begin
  First := ItemsOf(A);
  Second := ItemsOf(B);
  Items := nil;
  for I := 0 to Max(Length(First), Length(Second)) - 1 do
  begin
    X := nil;
    Y := nil;
    if I < Length(First) then X := First[I] as TCSSFunctionValue;
    if I < Length(Second) then Y := Second[I] as TCSSFunctionValue;
    Mid := BetweenFunctions(X, Y, T);
    SetLength(Items, I + 1);
    Items[I] := Mid;
    if Mid = nil then
    begin
      InSpace := False;
      for J := I to High(First) do InSpace := InSpace or IsInSpace(TCSSFunctionValue(First[J]));
      for J := I to High(Second) do InSpace := InSpace or IsInSpace(TCSSFunctionValue(Second[J]));
      if IsAdding then
        Items[I] := TCSSInterpolatedTransform.CreateSum(RestOf(First, I), RestOf(Second, I), InSpace)
      else Items[I] := TCSSInterpolatedTransform.CreateBetween(RestOf(First, I), RestOf(Second, I), T, InSpace);
      Break;
    end;
  end;
  Result := ListOf(Items, TCSSValueListSeparator.kSpace);
end;

{ transform-origin has a third length only where it is not 0. Both get as many as the longer one has. }
procedure MakeEven(var A, B: TCSSValue);

  procedure Fill(var Value: TCSSValue; Count: SizeInt);
  var
    Items: TCSSValues;
  begin
    Items := ItemsOf(Value);
    while Length(Items) < Count do Insert(Literal(0, TUnitType.kPixels), Items, Length(Items));
    Value := ListOf(Items, TCSSValueListSeparator.kSpace);
  end;

var
  Count: SizeInt;
begin
  Count := Max(Length(ItemsOf(A)), Length(ItemsOf(B)));
  if Length(ItemsOf(A)) < Count then Fill(A, Count);
  if Length(ItemsOf(B)) < Count then Fill(B, Count);
end;

{ --- the properties translate, rotate and scale --- }

{ none, or one to three values }
function BetweenThrees(A, B: TCSSValue; T: Double; IsScale: Boolean): TCSSValue;
var
  Count: SizeInt;

  function Full(Value: TCSSValue): TCSSValues;
  var
    I, Given: SizeInt;
  begin
    Result := ItemsOf(Value);
    Given := Length(Result);
    SetLength(Result, 3);
    for I := Given to 2 do
      if not IsScale then Result[I] := Literal(0, TUnitType.kPixels)
      { one number is for both directions }
      else if (I = 1) and (Given = 1) then Result[I] := Result[0]
      else Result[I] := Literal(1);
    if IsScale then
      for I := 0 to 2 do
        if TCSSPrimitiveValue(Result[I]).IsPercentage then Result[I] := Literal(KnownNumber(Result[I]) / 100);
  end;

  function IsPlain(Value: TCSSValue; Number: Double): Boolean;
  begin
    Result := (Value is TCSSNumericLiteralValue) and not TCSSNumericLiteralValue(Value).IsPercentage and
      (TCSSNumericLiteralValue(Value).DoubleValue = Number);
  end;

var
  First, Second: TCSSValues;
  I: SizeInt;
begin
  Count := Max(2, Max(Length(ItemsOf(A)), Length(ItemsOf(B))));
  First := Full(A);
  Second := Full(B);
  SetLength(First, Count);
  for I := 0 to Count - 1 do
  begin
    First[I] := BetweenValues(First[I], Second[I], T);
    if First[I] = nil then Exit(nil);
  end;
  { what is not needed is not told }
  if (Count = 3) and IsPlain(First[2], Ord(IsScale)) then Dec(Count);
  if Count = 2 then
    if not IsScale and IsPlain(First[1], 0) or IsScale and TCSSValue.Same(First[0], First[1]) then Dec(Count);
  SetLength(First, Count);
  Result := ListOf(First, TCSSValueListSeparator.kSpace);
end;

function BetweenRotates(A, B: TCSSValue; T: Double): TCSSValue;
  function Turn(Value: TCSSValue): TTurn;
  var
    Items: TCSSValues;
  begin
    Result.X := 0;
    Result.Y := 0;
    Result.Z := 1;
    Result.Degrees := 0;
    Items := ItemsOf(Value);
    if Items = nil then Exit;
    Result.Degrees := DegreesOf(Items[High(Items)]);
    if not (Items[0] is TCSSAxisValue) then Exit;
    Items := ItemsOf(Items[0]);
    Result.X := KnownNumber(Items[0]);
    Result.Y := KnownNumber(Items[1]);
    Result.Z := KnownNumber(Items[2]);
  end;

var
  Mid: TTurn;
  Long: Double;
begin
  Mid := BetweenTurns(Turn(A), Turn(B), T);
  if (Mid.X = 0) and (Mid.Y = 0) and (Mid.Z >= 0) then Exit(Literal(Mid.Degrees, TUnitType.kDegrees));
  Long := Sqrt(Sqr(Mid.X) + Sqr(Mid.Y) + Sqr(Mid.Z));
  Result := TCSSValueList.SpaceSeparatedOf([TCSSAxisValue.Create(Literal(Mid.X / Long), Literal(Mid.Y / Long),
    Literal(Mid.Z / Long)), Literal(Mid.Degrees, TUnitType.kDegrees)]);
end;

{ --- all of them --- }

{ These may be less than nothing. All other lengths and numbers stop at 0, where an animation shoots beyond its end. }
function MayBeNegative(ID: TCSSPropertyID): Boolean;
begin
  case ID of
    P.kMarginTop, P.kMarginRight, P.kMarginBottom, P.kMarginLeft, P.kTop, P.kRight, P.kBottom, P.kLeft,
    P.kLetterSpacing, P.kWordSpacing, P.kTextIndent, P.kOutlineOffset, P.kBackgroundPositionX,
    P.kBackgroundPositionY, P.kWebkitMaskPositionX, P.kWebkitMaskPositionY, P.kZIndex, P.kOrder, P.kVerticalAlign,
    P.kBaselineShift, P.kStrokeDashoffset, P.kTextUnderlineOffset, P.kScrollMarginTop, P.kScrollMarginRight,
    P.kScrollMarginBottom, P.kScrollMarginLeft, P.kX, P.kY, P.kCx, P.kCy, P.kOffsetDistance, P.kOffsetRotate,
    P.kFontSizeAdjust, P.kVariable: Result := True;
    else Result := False;
  end;
end;

{ What is not a list has to be in its bounds, and whole where only whole numbers are. }
function InBounds(ID: TCSSPropertyID; Value: TCSSValue): TCSSValue;
var
  Number, Bounded: Double;
begin
  Result := Value;
  if Value is TCSSMathFunctionValue then
  begin
    { the percentage is only known in the layout, so it is told to stop there }
    if not MayBeNegative(ID) and (TCSSMathFunctionValue(Value).PermittedValueRange = TCSSValueRange.kAll) then
      Result := TCSSMathFunctionValue.Create(TCSSMathFunctionValue(Value).ExpressionNode,
        TCSSValueRange.kNonNegative);
    Exit;
  end;
  if not (Value is TCSSNumericLiteralValue) then Exit;
  Number := TCSSNumericLiteralValue(Value).DoubleValue;
  Bounded := Number;
  if (Bounded < 0) and not MayBeNegative(ID) then Bounded := 0;
  case ID of
    P.kZIndex, P.kOrder: Exit(Literal(Floor(Bounded + 0.5), TUnitType.kInteger));
    P.kOrphans, P.kWidows, P.kColumnCount, P.kWebkitLineClamp:
      Exit(Literal(Max(1, Floor(Bounded + 0.5)), TUnitType.kInteger));
    P.kOpacity, P.kFillOpacity, P.kStrokeOpacity, P.kStopOpacity, P.kFloodOpacity, P.kShapeImageThreshold:
      Bounded := Min(Bounded, 1.0);
    P.kFontWeight: Bounded := Max(1.0, Min(Bounded, 1000.0));
  end;
  if Bounded <> Number then Result := Literal(Bounded, TCSSNumericLiteralValue(Value).UnitType);
end;

{ One of two words wins as long as it is not quite over: a thing that fades away is there until it has. }
function BetweenWords(A, B: TCSSValue; Winner: TCSSValueID; IsWinner: Boolean; T: Double): TCSSValue;
begin
  if T <= 0 then Result := A
  else if T >= 1 then Result := B
  else if IsWord(A, Winner) = IsWinner then Result := A
  else if IsWord(B, Winner) = IsWinner then Result := B
  else Result := nil;
end;

{ Of a page's own properties those can be blended that have a type. The others are a text, for which there is nothing in
  between anyway. }
function IsInterpolable(ID: TCSSPropertyID): Boolean; inline;
begin
  Result := (ID = P.kVariable) or (TCSSPropertyFlag.kInterpolable in PropertyData(ID).Flags);
end;

function InterpolateValues(ID: TCSSPropertyID; A, B: TCSSValue; T: Double): TCSSValue;
begin
  if (A = nil) or (B = nil) then Exit(nil);
  if TCSSValue.Same(A, B) then Exit(B);
  case ID of
    P.kTransformOrigin: MakeEven(A, B);
    { either of them is there, or it is not }
    P.kVisibility:
      if IsWord(A, Kw.kVisible) or IsWord(B, Kw.kVisible) then
        Exit(BetweenWords(A, B, Kw.kVisible, True, T))
      else Exit(nil);
    P.kBackgroundImage, P.kMaskImage, P.kBorderImageSource, P.kListStyleImage, P.kContent, P.kCursor,
    P.kWebkitMaskBoxImageSource, P.kFontFamily, P.kFontFeatureSettings: Exit(nil);
    P.kTransform: Exit(BetweenTransforms(A, B, T));
    P.kTranslate: Exit(BetweenThrees(A, B, T, False));
    P.kScale: Exit(BetweenThrees(A, B, T, True));
    P.kRotate: Exit(BetweenRotates(A, B, T));
    P.kBoxShadow, P.kTextShadow: Exit(BetweenShadows(A, B, T));
    P.kFilter, P.kBackdropFilter: Exit(BetweenFilters(A, B, T));
    P.kBackgroundPositionX, P.kBackgroundPositionY, P.kBackgroundSize, P.kWebkitMaskPositionX,
    P.kWebkitMaskPositionY, P.kMaskSize:
      if (A is TCSSValueList) or (B is TCSSValueList) then Exit(BetweenRepeatedLists(A, B, T));
  end;
  if not IsInterpolable(ID) then Exit(nil);
  Result := BetweenValues(A, B, T);
  if Result <> nil then Result := InBounds(ID, Result);
end;

function InterpolateOrSwap(ID: TCSSPropertyID; A, B: TCSSValue; T: Double): TCSSValue;
begin
  { what is not shown at one end is shown all the way in between }
  if (ID = P.kDisplay) and (IsWord(A, Kw.kNone) <> IsWord(B, Kw.kNone)) then
    Exit(BetweenWords(A, B, Kw.kNone, False, T));
  if (ID = P.kContentVisibility) and (IsWord(A, Kw.kHidden) <> IsWord(B, Kw.kHidden)) then
    Exit(BetweenWords(A, B, Kw.kHidden, False, T));
  Result := InterpolateValues(ID, A, B, T);
  if Result = nil then
    if T < 0.5 then Result := A else Result := B;
end;

function AddValues(ID: TCSSPropertyID; A, B: TCSSValue; IsAccumulated: Boolean): TCSSValue;

  function Added: TCSSValue;
  var
    First, Second: TCSSValues;
    I: SizeInt;
  begin
    if IsAccumulating and (ID = P.kTransform) then Exit(BetweenTransforms(A, B, 0));
    case ID of
      { one after the other }
      P.kTransform, P.kFilter, P.kBackdropFilter:
        begin
          First := ItemsOf(A);
          Second := ItemsOf(B);
          Exit(ListOf(Concat(First, Second), TCSSValueListSeparator.kSpace));
        end;
      P.kBoxShadow, P.kTextShadow:
        Exit(ListOf(Concat(ItemsOf(A), ItemsOf(B)), TCSSValueListSeparator.kComma));
      P.kTranslate: Exit(BetweenThrees(A, B, 0, False));
      P.kRotate:
        begin
          { one turn after the other }
          Exit(BetweenRotates(A, B, 0));
        end;
      { twice as large and then three times as large is six times as large }
      P.kScale:
        begin
          First := ItemsOf(A);
          Second := ItemsOf(B);
          if Length(First) < Length(Second) then
          begin
            Second := First;
            First := ItemsOf(B);
          end;
          if Length(First) = 0 then Exit(B);
          if Length(First) = 1 then First := [First[0], First[0]];
          if Length(Second) = 1 then Second := [Second[0], Second[0]];
          for I := 0 to High(Second) do
            if IsAccumulating then First[I] := Literal(KnownNumber(First[I]) + KnownNumber(Second[I]) - 1)
            else First[I] := Literal(KnownNumber(First[I]) * KnownNumber(Second[I]));
          Exit(ListOf(First, TCSSValueListSeparator.kSpace));
        end;
    end;
    if not IsInterpolable(ID) then Exit(nil);
    if ID = P.kTransformOrigin then MakeEven(A, B);
    Result := BetweenValues(A, B, 0);
    if Result <> nil then Result := InBounds(ID, Result);
  end;

begin
  if (A = nil) or (B = nil) or IsWord(A, Kw.kNone) then Exit(B);
  if IsWord(B, Kw.kNone) then
    case ID of
      P.kTransform, P.kFilter, P.kBackdropFilter, P.kBoxShadow, P.kTextShadow, P.kTranslate, P.kRotate, P.kScale:
        Exit(A);
    end;
  IsAdding := True;
  IsAccumulating := IsAccumulated;
  try
    Result := Added;
  finally
    IsAdding := False;
    IsAccumulating := False;
  end;
  if Result = nil then Result := B;
end;

end.
