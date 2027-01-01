{ blink.css_color_value - colours as they are in style sheets: those that are
  known at once, and those that need the element that has them. After Chromium
  150's third_party/blink/renderer/core/css/css_color.*,
  css_unresolved_color_value.*, css_relative_color_value.*,
  css_color_mix_value.*, css_contrast_color_value.*,
  css_initial_color_value.*, css_light_dark_value_pair.*, color_function.h and
  properties/css_color_function_parser.*. Copyright 2020, 2021, 2022, 2023,
  2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is different here:
  - alpha(), which is an experiment in Chromium 150, is left out. }
unit blink.css_color_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses blink.css_value_keywords, blink.optional, blink.color, blink.css_length_resolver, blink.css_value,
  blink.css_primitive_value;

type
  { a colour that is known }
  TCSSColor = class(TCSSValue)
  private
    FValue: TColor;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Value: TColor);
    function CssText: UnicodeString; override;
    property Value: TColor read FValue;
  end;

  { what color has where nothing says it }
  TCSSInitialColorValue = class(TCSSValue)
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    function CssText: UnicodeString; override;
  end;

  { light-dark(): the second one is for dark pages }
  TCSSLightDarkValuePair = class(TCSSValuePair)
  public
    constructor Create(First, Second: TCSSValue);
    function CssText: UnicodeString; override;
  end;

  { how a number in rgb() or the like was given. kRelative is one with the name of a channel }
  TColorChannelType = (kNone, kPercentage, kNumber, kRelative);
  TColorChannelTypes = array[0..2] of TColorChannelType;
  TColorChannels = array[0..2] of TOptional<Double>;

  { what the function of a space takes }
  TColorFunctionMetadata = record
    ChannelName: array[0..2] of TCSSValueID;
    { what 100% is; no number, if there can be none }
    ChannelPercentage: array[0..2] of Double;
  end;

  { such as rgb(calc(1em / 1px) 0 0) }
  TCSSUnresolvedColorValue = class(TCSSCompoundValue)
  private
    FSpace: TColorSpace;
    FTypes: TColorChannelTypes;
    FAlphaType: TColorChannelType;
    function ChannelText(Index: LongInt): UnicodeString;
    function AlphaText: UnicodeString;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { nil is "none" }
    constructor Create(Space: TColorSpace; Channel0, Channel1, Channel2: TCSSPrimitiveValue;
      const Types: TColorChannelTypes; Alpha: TCSSPrimitiveValue; AlphaType: TColorChannelType);
    function CssText: UnicodeString; override;
    function Resolve(Resolver: TCSSLengthResolver): TColor;
  end;

  { such as rgb(from red r calc(g / 2) 0) }
  TCSSRelativeColorValue = class(TCSSCompoundValue)
  private
    FSpace: TColorSpace;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { Alpha is nil if none was given }
    constructor Create(Origin: TCSSValue; Space: TColorSpace; Channel0, Channel1, Channel2, Alpha: TCSSValue);
    function CssText: UnicodeString; override;
    property OriginColor: TCSSValue index 0 read GetPart;
    property Channel0: TCSSValue index 1 read GetPart;
    property Channel1: TCSSValue index 2 read GetPart;
    property Channel2: TCSSValue index 3 read GetPart;
    property Alpha: TCSSValue index 4 read GetPart;
    property ColorInterpolationSpace: TColorSpace read FSpace;
  end;

  TCSSPercentagePair = array[0..1] of TCSSPrimitiveValue;

  TCSSColorMixValue = class(TCSSCompoundValue)
  private
    FSpace: TColorSpace;
    FMethod: THueInterpolationMethod;
    function GetPercentage(Index: LongInt): TCSSPrimitiveValue;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { a percentage is nil if none was given }
    constructor Create(Color1, Color2: TCSSValue; Percentage1, Percentage2: TCSSPrimitiveValue; Space: TColorSpace;
      Method: THueInterpolationMethod);
    function CssText: UnicodeString; override;
    function Mix(const First, Second: TColor; Resolver: TCSSLengthResolver): TColor;
    { MixAmount is how much there is of the second colour. False if there is nothing of either }
    class function NormalizePercentages(Percentage1, Percentage2: TCSSPrimitiveValue; out MixAmount,
      AlphaMultiplier: Double; Resolver: TCSSLengthResolver): Boolean; static;
    { nil for what need not be written }
    class function PercentageValuesForSerialization(P1, P2: TCSSPrimitiveValue): TCSSPercentagePair; static;
    property Color1: TCSSValue index 0 read GetPart;
    property Color2: TCSSValue index 1 read GetPart;
    property Percentage1: TCSSPrimitiveValue index 2 read GetPercentage;
    property Percentage2: TCSSPrimitiveValue index 3 read GetPercentage;
    property ColorInterpolationSpace: TColorSpace read FSpace;
    property HueInterpolationMethod: THueInterpolationMethod read FMethod;
  end;

  TCSSContrastColorValue = class(TCSSCompoundValue)
  public
    constructor Create(Color: TCSSValue);
    function CssText: UnicodeString; override;
    property Color: TCSSValue index 0 read GetPart;
  end;

function MetadataForColorSpace(Space: TColorSpace): TColorFunctionMetadata;
function ColorChannelIsHue(Space: TColorSpace; Channel: LongInt): Boolean;
{ from the numbers as they were written to those that TColor has. ColorFunctionParser::MakePerColorSpaceAdjustments }
procedure MakePerColorSpaceAdjustments(IsRelativeColor, IsLegacySyntax: Boolean; Space: TColorSpace;
  var Channels: TColorChannels; var Alpha: TOptional<Double>);
{ from doubles }
function ColorFromChannels(Space: TColorSpace; const Channels: TColorChannels; const Alpha: TOptional<Double>): TColor;

implementation

uses Math, blink.string_functions, blink.math_functions, blink.css_unit_type;

{ The names of the three parts, for rgb(from ...), and what 100% of each means. A hue takes no percentages. }
function MetadataForColorSpace(Space: TColorSpace): TColorFunctionMetadata;

  procedure Put(Channel0, Channel1, Channel2: TCSSValueID; Percentage0, Percentage1, Percentage2: Double);
  begin
    Result.ChannelName[0] := Channel0;
    Result.ChannelName[1] := Channel1;
    Result.ChannelName[2] := Channel2;
    Result.ChannelPercentage[0] := Percentage0;
    Result.ChannelPercentage[1] := Percentage1;
    Result.ChannelPercentage[2] := Percentage2;
  end;

begin
  case Space of
    TColorSpace.kSRGBLegacy: Put(TCSSValueID.kR, TCSSValueID.kG, TCSSValueID.kB, 255, 255, 255);
    TColorSpace.kXYZD50, TColorSpace.kXYZD65: Put(TCSSValueID.kX, TCSSValueID.kY, TCSSValueID.kZ, 1, 1, 1);
    TColorSpace.kLab: Put(TCSSValueID.kL, TCSSValueID.kA, TCSSValueID.kB, 100, 125, 125);
    TColorSpace.kOklab: Put(TCSSValueID.kL, TCSSValueID.kA, TCSSValueID.kB, 1, 0.4, 0.4);
    TColorSpace.kLch: Put(TCSSValueID.kL, TCSSValueID.kC, TCSSValueID.kH, 100, 150, NaN);
    TColorSpace.kOklch: Put(TCSSValueID.kL, TCSSValueID.kC, TCSSValueID.kH, 1, 0.4, NaN);
    TColorSpace.kHSL: Put(TCSSValueID.kH, TCSSValueID.kS, TCSSValueID.kL, NaN, 100, 100);
    TColorSpace.kHWB: Put(TCSSValueID.kH, TCSSValueID.kW, TCSSValueID.kB, NaN, 100, 100);
    else
    begin
      Assert(Space in kPredefinedColorSpaces);
      Put(TCSSValueID.kR, TCSSValueID.kG, TCSSValueID.kB, 1, 1, 1);
    end;
  end;
end;

{ An angle, that is, which begins anew after 360. }
function ColorChannelIsHue(Space: TColorSpace; Channel: LongInt): Boolean;
begin
  case Space of
    TColorSpace.kHSL, TColorSpace.kHWB: Result := Channel = 0;
    TColorSpace.kLch, TColorSpace.kOklch: Result := Channel = 2;
    else Result := False;
  end;
end;

function IsFinite(Value: Double): Boolean;
begin
  Result := not IsNan(Value) and not IsInfinite(Value);
end;

{ no number stays so, as with ClampTo<double> }
function ClampDouble(Value, Lowest, Highest: Double): Double;
begin
  if Value >= Highest then Result := Highest
  else if Value <= Lowest then Result := Lowest
  else Result := Value;
end;

{ Brings the parts into the range that TColor expects. }
procedure MakePerColorSpaceAdjustments(IsRelativeColor, IsLegacySyntax: Boolean; Space: TColorSpace;
  var Channels: TColorChannels; var Alpha: TOptional<Double>);
var I: LongInt; Value: Double;
begin
  for I := 0 to 2 do
    if Channels[I].HasValue then
    begin
      Value := Channels[I].Value;
      if ColorChannelIsHue(Space, I) then
      begin
        { 360 is 0 again }
        if IsFinite(Value) then Value := Fmod(Fmod(Value, 360) + 360, 360) else Value := 0;
      end
      else if Space = TColorSpace.kSRGBLegacy then
      begin
        if not IsFinite(Value) then
        begin
          if Value > 0 then Value := 255 else Value := 0;
        end
        else if not IsRelativeColor then Value := ClampDouble(Value, 0, 255);
      end
      else if Space in [TColorSpace.kHSL, TColorSpace.kHWB] then
      begin
        { a number without % is a percentage too }
        Value := Value / 100;
        if IsLegacySyntax then Value := ClampDouble(Value, 0, 1)
        else if not IsRelativeColor then Value := StdMax(0.0, Value);
      end;
      Channels[I] := Value;
    end;
  { as if alpha were a byte: https://crbug.com/1399566 }
  if (Space = TColorSpace.kSRGBLegacy) and not IsRelativeColor and Alpha.HasValue then
    Alpha := Int(Alpha.Value * 255 + 0.5) / 255;
end;

{ A part without a value is "none". }
function ColorFromChannels(Space: TColorSpace; const Channels: TColorChannels; const Alpha: TOptional<Double>): TColor;

  function Param(const Value: TOptional<Double>): TColorParam;
  begin
    if Value.HasValue then Result := Single(Value.Value) else Result := TColorParam.None;
  end;

begin
  Result := TColor.FromColorSpace(Space, Param(Channels[0]), Param(Channels[1]), Param(Channels[2]), Param(Alpha));
end;

{ TCSSColor }

constructor TCSSColor.Create(const Value: TColor);
begin
  inherited Create;
  FValue := Value;
end;

function TCSSColor.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FValue = TCSSColor(Other).FValue;
end;

function TCSSColor.CssText: UnicodeString;
begin
  Result := FValue.SerializeAsCSSColor;
end;

{ TCSSInitialColorValue }

{ There is only one of them. It stands for a colour that was not set. }
function TCSSInitialColorValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := True;
end;

function TCSSInitialColorValue.CssText: UnicodeString;
begin
  Result := '';
end;

{ TCSSLightDarkValuePair }

constructor TCSSLightDarkValuePair.Create(First, Second: TCSSValue);
begin
  inherited Create(First, Second, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

function TCSSLightDarkValuePair.CssText: UnicodeString;
begin
  Result := 'light-dark(' + First.CssText + ', ' + Second.CssText + ')';
end;

{ TCSSUnresolvedColorValue }

{ A colour with something in it that is not known yet, such as sibling-index(). }
constructor TCSSUnresolvedColorValue.Create(Space: TColorSpace; Channel0, Channel1, Channel2: TCSSPrimitiveValue;
  const Types: TColorChannelTypes; Alpha: TCSSPrimitiveValue; AlphaType: TColorChannelType);
begin
  CreateOf([Channel0, Channel1, Channel2, Alpha]);
  FSpace := Space;
  FTypes := Types;
  FAlphaType := AlphaType;
end;

function TCSSUnresolvedColorValue.Equals_(Other: TCSSValue): Boolean;
var C: TCSSUnresolvedColorValue;
begin
  C := TCSSUnresolvedColorValue(Other);
  Result := inherited Equals_(Other) and (FSpace = C.FSpace) and (FTypes[0] = C.FTypes[0]) and
    (FTypes[1] = C.FTypes[1]) and (FTypes[2] = C.FTypes[2]) and (FAlphaType = C.FAlphaType);
end;

{ within the space's limits, and with a percentage as the number that it is }
function ProcessChannelValue(Value: Double; IsPercentage: Boolean; Space: TColorSpace; Index: LongInt): Double;
begin
  case Space of
    TColorSpace.kHSL:
      if Index = 1 then Value := StdMax(0.0, Value);
    TColorSpace.kLab, TColorSpace.kLch:
      if Index = 0 then Value := ClampDouble(Value, 0, 100);
    TColorSpace.kOklab, TColorSpace.kOklch:
      if Index = 0 then Value := ClampDouble(Value, 0, 1);
  end;
  if (Space in kChromaSecondColorSpaces) and (Index = 1) then Value := StdMax(0.0, Value);
  if IsPercentage then
    case Space of
      TColorSpace.kLab:
        if Index > 0 then Value := Value * 125 / 100;
      TColorSpace.kOklab:
        if Index = 0 then Value := Value / 100 else Value := Value * 0.4 / 100;
      TColorSpace.kLch:
        if Index = 1 then Value := Value * 150 / 100;
      TColorSpace.kOklch:
        if Index = 0 then Value := Value / 100
        else if Index = 1 then Value := Value * 0.4 / 100;
      TColorSpace.kSRGB, TColorSpace.kSRGBLegacy: Value := Value * 255 / 100;
    end;
  if Space in [TColorSpace.kSRGB, TColorSpace.kSRGBLegacy] then Value := ClampDouble(Value, 0, 255);
  Result := Value;
end;

{ calc() of one number in rgb() is written without calc():
  https://drafts.csswg.org/css-color-4/#resolving-sRGB-values }
function IsPlainCalc(Value: TCSSValue; Space: TColorSpace): Boolean;
begin
  Result := (Space = TColorSpace.kSRGBLegacy) and (Value is TCSSMathFunctionValue) and
    (TCSSMathFunctionValue(Value).ExpressionNode is TCSSMathExpressionNumericLiteral);
end;

function TCSSUnresolvedColorValue.ChannelText(Index: LongInt): UnicodeString;
var Value: TCSSValue;
begin
  Value := GetPart(Index);
  if Value = nil then Result := 'none'
  else if Value is TCSSNumericLiteralValue then
    Result := NumberToText(ProcessChannelValue(TCSSNumericLiteralValue(Value).DoubleValue,
      TCSSNumericLiteralValue(Value).IsPercentage, FSpace, Index))
  else if IsPlainCalc(Value, FSpace) then
    Result := NumberToText(ClampDouble(TCSSMathFunctionValue(Value).ExpressionNode.DoubleValue, 0, 255))
  else Result := Value.CssText;
end;

{ Not written if it is opaque. }
function TCSSUnresolvedColorValue.AlphaText: UnicodeString;
var Alpha: TCSSPrimitiveValue; Value: Double;
begin
  Alpha := TCSSPrimitiveValue(GetPart(3));
  if Alpha = nil then Exit(' / none');
  if Alpha is TCSSNumericLiteralValue then Value := ClampCSSDouble(TCSSNumericLiteralValue(Alpha).DoubleValue)
  else if IsPlainCalc(Alpha, FSpace) then Value := TCSSMathFunctionValue(Alpha).ExpressionNode.DoubleValue
  else Exit(' / ' + Alpha.CssText);
  if Alpha.IsPercentage then Value := Value / 100;
  if IsFinite(Value) and (Value >= 1) then Result := ''
  else Result := ' / ' + NumberToText(ClampDouble(Value, 0, 1));
end;

function TCSSUnresolvedColorValue.CssText: UnicodeString;
begin
  Result := ColorSpaceToString(FSpace);
  if FSpace in kPredefinedColorSpaces then Result := 'color(' + Result + ' ' else Result := Result + '(';
  Result := Result + ChannelText(0) + ' ' + ChannelText(1) + ' ' + ChannelText(2) + AlphaText + ')';
end;

{ PercentageBase is what 100% means. }
function ResolveColorChannel(Value: TCSSPrimitiveValue; ChannelType: TColorChannelType; PercentageBase: Double;
  Resolver: TCSSLengthResolver): Double;
begin
  Assert(ChannelType in [TColorChannelType.kNumber, TColorChannelType.kPercentage]);
  { of a percentage it is the hundredth }
  if ChannelType = TColorChannelType.kPercentage then Result := Value.ComputeNumber(Resolver) * PercentageBase
  else if Value.IsAngle then Result := Value.ComputeDegrees(Resolver)
  else Result := Value.ComputeNumber(Resolver);
end;

{ The colour itself, once an element is there. }
function TCSSUnresolvedColorValue.Resolve(Resolver: TCSSLengthResolver): TColor;
var Metadata: TColorFunctionMetadata; Channels: TColorChannels; Alpha: TOptional<Double>; I: LongInt;
begin
  Metadata := MetadataForColorSpace(FSpace);
  for I := 0 to 2 do
    if GetPart(I) <> nil then
      Channels[I] := ResolveColorChannel(TCSSPrimitiveValue(GetPart(I)), FTypes[I], Metadata.ChannelPercentage[I],
        Resolver);
  if (GetPart(3) <> nil) and (FAlphaType <> TColorChannelType.kNone) then
    Alpha := ClampDouble(ResolveColorChannel(TCSSPrimitiveValue(GetPart(3)), FAlphaType, 1, Resolver), 0, 1);
  MakePerColorSpaceAdjustments(False, False, FSpace, Channels, Alpha);
  Result := ColorFromChannels(FSpace, Channels, Alpha);
end;

{ TCSSRelativeColorValue }

{ rgb(from red r g calc(b + 10)): its parts are calculated from those of another colour. }
constructor TCSSRelativeColorValue.Create(Origin: TCSSValue; Space: TColorSpace;
  Channel0, Channel1, Channel2, Alpha: TCSSValue);
begin
  CreateOf([Origin, Channel0, Channel1, Channel2, Alpha]);
  FSpace := Space;
end;

function TCSSRelativeColorValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FSpace = TCSSRelativeColorValue(Other).FSpace);
end;

function TCSSRelativeColorValue.CssText: UnicodeString;
begin
  if FSpace in kPredefinedColorSpaces then
    Result := 'color(from ' + OriginColor.CssText + ' ' + ColorSpaceToString(FSpace)
  else Result := ColorSpaceToString(FSpace) + '(from ' + OriginColor.CssText;
  Result := Result + ' ' + Channel0.CssText + ' ' + Channel1.CssText + ' ' + Channel2.CssText;
  if Alpha <> nil then Result := Result + ' / ' + Alpha.CssText;
  Result := Result + ')';
end;

{ TCSSColorMixValue }

constructor TCSSColorMixValue.Create(Color1, Color2: TCSSValue; Percentage1, Percentage2: TCSSPrimitiveValue;
  Space: TColorSpace; Method: THueInterpolationMethod);
begin
  CreateOf([Color1, Color2, Percentage1, Percentage2]);
  FSpace := Space;
  FMethod := Method;
end;

function TCSSColorMixValue.GetPercentage(Index: LongInt): TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(Index));
end;

function TCSSColorMixValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FSpace = TCSSColorMixValue(Other).FSpace) and
    (FMethod = TCSSColorMixValue(Other).FMethod);
end;

{ https://drafts.csswg.org/css-color-5/#color-mix-percent-norm. False if nothing at all is to be mixed. }
class function TCSSColorMixValue.NormalizePercentages(Percentage1, Percentage2: TCSSPrimitiveValue; out MixAmount,
  AlphaMultiplier: Double; Resolver: TCSSLengthResolver): Boolean;
var P1, P2, Sum: Double;
begin
  MixAmount := 0;
  AlphaMultiplier := 1;
  P1 := 0.5;
  P2 := 0.5;
  if Percentage1 <> nil then P1 := ClampDouble(Percentage1.ComputePercentage(Resolver), 0, 100) / 100;
  if Percentage2 <> nil then P2 := ClampDouble(Percentage2.ComputePercentage(Resolver), 0, 100) / 100;
  if (Percentage1 <> nil) and (Percentage2 = nil) then P2 := 1 - P1
  else if (Percentage2 <> nil) and (Percentage1 = nil) then P1 := 1 - P2;
  if (P1 = 0) and (P2 = 0) then Exit(False);
  Sum := P1 + P2;
  { Less than 100% together makes the colour partly transparent. }
  if Sum <= 1 then AlphaMultiplier := Sum;
  if P1 = 0 then MixAmount := 1 else MixAmount := P2 / Sum;
  Result := True;
end;

function TCSSColorMixValue.Mix(const First, Second: TColor; Resolver: TCSSLengthResolver): TColor;
var MixAmount, AlphaMultiplier: Double;
begin
  if not NormalizePercentages(Percentage1, Percentage2, MixAmount, AlphaMultiplier, Resolver) then
    Exit(TColor.FromRGBA32(kTransparentRGB));
  Result := TColor.FromColorMix(FSpace, FMethod, First, Second, MixAmount, AlphaMultiplier);
end;

{ Leaves out what follows from the rest. }
class function TCSSColorMixValue.PercentageValuesForSerialization(P1, P2: TCSSPrimitiveValue): TCSSPercentagePair;

  function IsLiteral(P: TCSSPrimitiveValue): Boolean;
  begin
    Result := P is TCSSNumericLiteralValue;
  end;

  function Percentage(P: TCSSPrimitiveValue): Double;
  begin
    Result := TCSSNumericLiteralValue(P).ComputePercentage(nil);
  end;

begin
  Result[0] := P1;
  Result[1] := P2;
  if IsLiteral(P1) and ((P2 = nil) or IsLiteral(P2)) then
  begin
    if P2 = nil then
    begin
      if Percentage(P1) = 50 then Result[0] := nil;
    end
    else if (Percentage(P1) = 50) and (Percentage(P2) = 50) then
    begin
      Result[0] := nil;
      Result[1] := nil;
    end
    else if Percentage(P1) + Percentage(P2) = 100 then Result[1] := nil;
  end
  else if (P1 = nil) and IsLiteral(P2) then
  begin
    Result[1] := nil;
    if Percentage(P2) <> 50 then Result[0] := P2.SubtractFrom(100, TUnitType.kPercentage);
  end;
end;

function TCSSColorMixValue.CssText: UnicodeString;
var Percentages: TCSSPercentagePair;
begin
  Result := 'color-mix(';
  if (FSpace <> TColorSpace.kOklab) or (FMethod <> THueInterpolationMethod.kShorter) then
    Result := Result + 'in ' + SerializeInterpolationSpace(FSpace, FMethod) + ', ';
  Percentages := PercentageValuesForSerialization(Percentage1, Percentage2);
  Result := Result + Color1.CssText;
  if Percentages[0] <> nil then Result := Result + ' ' + Percentages[0].CssText;
  Result := Result + ', ' + Color2.CssText;
  if Percentages[1] <> nil then Result := Result + ' ' + Percentages[1].CssText;
  Result := Result + ')';
end;

{ TCSSContrastColorValue }

constructor TCSSContrastColorValue.Create(Color: TCSSValue);
begin
  CreateOf([Color]);
end;

function TCSSContrastColorValue.CssText: UnicodeString;
begin
  Result := 'contrast-color(' + Color.CssText + ')';
end;

end.
