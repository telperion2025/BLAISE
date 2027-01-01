{ blink.computed_value - from the value that a style sheet has to the one that an
  element has: 2em becomes 32px, and red its number. After Chromium 150's
  third_party/blink/renderer/core/css/resolver/style_builder_converter.cc.
  Copyright (C) 2013 Google Inc. All rights reserved. Pascal version copyright
  (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Chromium has a type of its own for what comes out of each property. Here most stay a TCSSValue, with every part
    worked out, as getComputedStyle gives it. So there is one class for all of them. What single properties need
    besides is in blink.style_builder. }
unit blink.computed_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value, blink.css_primitive_value, blink.css_length_resolver, blink.style_color;

type
  TValueComputer = class(TCSSValueMap)
  private
    FHasColors, FInGradient, FHasPositions: Boolean;
    function OfPrimitive(Value: TCSSPrimitiveValue): TCSSValue;
  public
    { Resolver is without zoom }
    Context: TColorContext;
    function Map(Value: TCSSValue): TCSSValue; override;
    { HasColors: are words such as mark and menu colours in the property? }
    function Compute(Value: TCSSValue; HasColors: Boolean): TCSSValue;
    { of one direction: left is 0%, and `right 10px` is calc(100% - 10px) }
    function ComputePosition(Value: TCSSValue): TCSSValue;
  end;

{ a length in pixels, an angle in degrees, and so on. A calculation stays one if there is a percentage in it }
function ComputePrimitive(Value: TCSSPrimitiveValue; Resolver: TCSSLengthResolver): TCSSPrimitiveValue;

implementation

uses
  blink.length, blink.css_unit_type, blink.css_value_keywords, blink.css_color_value,
  blink.css_image_values;

{ The same in the unit that computed values have. }
function ComputePrimitive(Value: TCSSPrimitiveValue; Resolver: TCSSLengthResolver): TCSSPrimitiveValue;

  function New(Number: Double; UnitType: TUnitType): TCSSPrimitiveValue;
  begin
    Result := TCSSNumericLiteralValue.Create(Number, UnitType);
  end;

begin
  if Value.IsLength then
    Result := New(Value.ComputeLength(Resolver), TUnitType.kPixels)
  else if not Value.IsResolvableBeforeLayout then
    Result := TCSSPrimitiveValue.CreateFromLength(Value.ConvertToLength(Resolver), 1)
  else if Value.IsAngle then
    Result := New(Value.ComputeDegrees(Resolver), TUnitType.kDegrees)
  else if Value.IsTime then
    Result := New(Value.ComputeSeconds(Resolver), TUnitType.kSeconds)
  else if Value.IsResolution then
    Result := New(Value.ComputeDotsPerPixel(Resolver), TUnitType.kDotsPerPixel)
  else if not Value.IsCalculated then
    Result := Value
  else if Value.IsPercentage then
    Result := New(Value.ComputePercentage(Resolver), TUnitType.kPercentage)
  else if Value.IsInteger and (TCSSMathFunctionValue(Value).PermittedValueRange in
    [TCSSValueRange.kInteger, TCSSValueRange.kNonNegativeInteger, TCSSValueRange.kPositiveInteger]) then
    Result := New(Value.ComputeInteger(Resolver), TUnitType.kInteger)
  else if Value.IsNumber then
    Result := New(Value.ComputeNumber(Resolver), TUnitType.kNumber)
  else
    Result := Value;
end;

function TValueComputer.OfPrimitive(Value: TCSSPrimitiveValue): TCSSValue;
begin
  { of a conic gradient, whose circle is the whole }
  if (Value is TCSSMathFunctionValue) and
    (TCSSMathFunctionValue(Value).Category = TCalculationResultCategory.kCalcPercentAngle) then
    Exit(TCSSNumericLiteralValue.Create(TCSSMathFunctionValue(Value).ToCalcValue(Context.Resolver).Evaluate(360),
      TUnitType.kDegrees));
  Result := ComputePrimitive(Value, Context.Resolver);
end;

{ an address is kept as it is after it is put together with that of the page }
function WithResolvedUrl(Value: TCSSURIValue): TCSSValue;
type TURIClass = class of TCSSURIValue;
var Data: TCSSUrlData;
begin
  Data := Value.UrlData;
  if Data.IsLocal or Data.UnresolvedUrl.IsEmpty then Exit(Value);
  Data.UnresolvedUrl := Data.ResolvedUrl;
  Result := TURIClass(Value.ClassType).Create(Data);
end;

{ A place in a picture, as a percentage or a length from the left or top. }
function TValueComputer.ComputePosition(Value: TCSSValue): TCSSValue;
type Kw = TCSSValueID;

  function Percent(Number: Double): TCSSValue;
  begin
    Result := TCSSNumericLiteralValue.Create(Number, TUnitType.kPercentage);
  end;

var
  Pair: TCSSValuePair;
  Length: TLength;
  Side: TCSSValueID;
begin
  if Value is TCSSValuePair then
  begin
    Pair := TCSSValuePair(Value);
    if not (Pair.Second is TCSSPrimitiveValue) then Exit(Compute(Value, False));
    Side := Kw.kInvalid;
    if Pair.First is TCSSIdentifierValue then Side := TCSSIdentifierValue(Pair.First).ValueID;
    if (Side <> Kw.kRight) and (Side <> Kw.kBottom) then Exit(OfPrimitive(TCSSPrimitiveValue(Pair.Second)));
    { "right 10px" is all of it less 10px. }
    Length := TCSSPrimitiveValue(Pair.Second).ConvertToLength(Context.Resolver);
    Exit(TCSSPrimitiveValue.CreateFromLength(Length.SubtractFromOneHundredPercent, 1));
  end;
  if Value is TCSSPrimitiveValue then Exit(OfPrimitive(TCSSPrimitiveValue(Value)));
  if Value is TCSSIdentifierValue then
    case TCSSIdentifierValue(Value).ValueID of
      Kw.kLeft, Kw.kTop: Exit(Percent(0));
      Kw.kCenter: Exit(Percent(50));
      Kw.kRight, Kw.kBottom: Exit(Percent(100));
    end;
  Result := Value;
end;

{ What a value within the value becomes; called for all of them by the value that holds them. }
function TValueComputer.Map(Value: TCSSValue): TCSSValue;
begin
  if Value = nil then Exit(nil);
  if (Value is TCSSColor) or (Value is TCSSUnresolvedColorValue) or (Value is TCSSRelativeColorValue) or
    (Value is TCSSColorMixValue) or (Value is TCSSContrastColorValue) then
    Exit(ComputeColor(Value, Context));
  if Value is TCSSLightDarkValuePair then
  begin
    if Context.IsDark then Exit(Map(TCSSValuePair(Value).Second));
    Exit(Map(TCSSValuePair(Value).First));
  end;
  if FInGradient and FHasPositions and ((Value is TCSSValuePair) or (Value is TCSSIdentifierValue) and
    not IsColorKeyword(TCSSIdentifierValue(Value).ValueID)) then Exit(ComputePosition(Value));
  if Value is TCSSIdentifierValue then
  begin
    if (FHasColors or FInGradient) and IsColorKeyword(TCSSIdentifierValue(Value).ValueID) then
      Exit(ComputeColor(Value, Context));
    Exit(Value);
  end;
  if Value is TCSSPrimitiveValue then Exit(OfPrimitive(TCSSPrimitiveValue(Value)));
  if Value is TCSSURIValue then Exit(WithResolvedUrl(TCSSURIValue(Value)));
  if Value is TCSSGradientValue then
  begin
    FInGradient := True;
    { the words of a linear one are the side that it goes to }
    FHasPositions := not (Value is TCSSLinearGradientValue);
    Result := Value.Mapped(Self);
    FInGradient := False;
    Exit;
  end;
  Result := Value.Mapped(Self);
end;

{ HasColors: words that may be the names of colours are meant as such. }
function TValueComputer.Compute(Value: TCSSValue; HasColors: Boolean): TCSSValue;
begin
  FHasColors := HasColors;
  FInGradient := False;
  Result := Map(Value);
end;

end.
