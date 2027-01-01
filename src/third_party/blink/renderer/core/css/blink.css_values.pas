{ blink.css_values - the smaller kinds of values, each for one property or a
  few. After Chromium 150's
  third_party/blink/renderer/core/css/css_quad_value.*, css_counter_value.*,
  css_counter_content_value.*, css_content_distribution_value.*,
  css_repeat_style_value.*, css_border_image_slice_value.*,
  css_reflect_value.*, css_ratio_value.*, css_shadow_value.*,
  css_superellipse_value.*, css_font_family_value.*, css_font_feature_value.*,
  css_font_variation_value.*, css_font_style_range_value.*,
  css_palette_mix_value.*, css_axis_value.*, css_repeat_value.* and
  css_timing_function_value.*. (C) 1999-2003 Lars Knoll, Copyright (C)
  2004-2012 Apple Inc., Copyright 2013-2025 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt. }
unit blink.css_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.atomic_string, blink.css_value_keywords, blink.css_value, blink.css_primitive_value, blink.color;

type
  { four, for the sides from the top on clockwise }
  TCSSQuadValue = class(TCSSCompoundValue)
  private
    FIsRect: Boolean;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { IsRect: the rect() of clip }
    constructor Create(Top, Right, Bottom, Left: TCSSValue; IsRect: Boolean = False); overload;
    constructor Create(Value: TCSSValue); overload;
    function CssText: UnicodeString; override;
    property Top: TCSSValue index 0 read GetPart;
    property Right: TCSSValue index 1 read GetPart;
    property Bottom: TCSSValue index 2 read GetPart;
    property Left: TCSSValue index 3 read GetPart;
  end;

  { one of counter-reset and its kind }
  TCSSCounterValue = class(TCSSCompoundValue)
  private
    FIsReversed: Boolean;
    function GetIdentifier: TCSSCustomIdentValue;
    function GetValue: TCSSPrimitiveValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { Value may be nil }
    constructor Create(Identifier: TCSSCustomIdentValue; Value: TCSSPrimitiveValue; IsReversed: Boolean);
    function CssText: UnicodeString; override;
    property Identifier: TCSSCustomIdentValue read GetIdentifier;
    property Value: TCSSPrimitiveValue read GetValue;
    property IsReversed: Boolean read FIsReversed;
  end;

  { counter() and counters() in content }
  TCSSCounterContentValue = class(TCSSCompoundValue)
  private
    function GetIdentifier: TAtomicString;
    function GetListStyle: TAtomicString;
    function GetSeparator: UnicodeString;
  public
    { Separator is empty in counter() }
    constructor Create(Identifier, ListStyle: TCSSCustomIdentValue; Separator: TCSSStringValue);
    function CssText: UnicodeString; override;
    property Identifier: TAtomicString read GetIdentifier;
    property ListStyle: TAtomicString read GetListStyle;
    property Separator: UnicodeString read GetSeparator;
  end;

  { of align-content and justify-content. What is not there is kInvalid }
  TCSSContentDistributionValue = class(TCSSValue)
  private
    FDistribution, FPosition, FOverflow: TCSSValueID;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Distribution, Position, Overflow: TCSSValueID);
    function CssText: UnicodeString; override;
    property Distribution: TCSSValueID read FDistribution;
    property Position: TCSSValueID read FPosition;
    property Overflow: TCSSValueID read FOverflow;
  end;

  TCSSRepeatStyleValue = class(TCSSValue)
  private
    FX, FY: TCSSValueID;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { kRepeatX and kRepeatY are for both }
    constructor Create(ID: TCSSValueID); overload;
    constructor Create(X, Y: TCSSValueID); overload;
    function CssText: UnicodeString; override;
    function IsRepeat: Boolean;
    property X: TCSSValueID read FX;
    property Y: TCSSValueID read FY;
  end;

  TCSSBorderImageSliceValue = class(TCSSCompoundValue)
  private
    FFill: Boolean;
    function GetSlices: TCSSQuadValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Slices: TCSSQuadValue; Fill: Boolean);
    function CssText: UnicodeString; override;
    property Slices: TCSSQuadValue read GetSlices;
    property Fill: Boolean read FFill;
  end;

  { -webkit-box-reflect }
  TCSSReflectValue = class(TCSSCompoundValue)
  private
    function GetDirection: TCSSIdentifierValue;
    function GetOffset: TCSSPrimitiveValue;
  public
    { Mask may be nil }
    constructor Create(Direction: TCSSIdentifierValue; Offset: TCSSPrimitiveValue; Mask: TCSSValue);
    function CssText: UnicodeString; override;
    property Direction: TCSSIdentifierValue read GetDirection;
    property Offset: TCSSPrimitiveValue read GetOffset;
    property Mask: TCSSValue index 2 read GetPart;
  end;

  TCSSRatioValue = class(TCSSCompoundValue)
  private
    function GetNumber(Index: LongInt): TCSSPrimitiveValue;
  public
    constructor Create(First, Second: TCSSPrimitiveValue);
    function CssText: UnicodeString; override;
    property First: TCSSPrimitiveValue index 0 read GetNumber;
    property Second: TCSSPrimitiveValue index 1 read GetNumber;
  end;

  { of box-shadow, text-shadow and drop-shadow() }
  TCSSShadowValue = class(TCSSCompoundValue)
  private
    function GetLength(Index: LongInt): TCSSPrimitiveValue;
    function GetStyle: TCSSIdentifierValue;
  public
    { all but X and Y may be nil. Style is "inset" }
    constructor Create(X, Y, Blur, Spread: TCSSPrimitiveValue; Style: TCSSIdentifierValue; Color: TCSSValue);
    function CssText: UnicodeString; override;
    property X: TCSSPrimitiveValue index 0 read GetLength;
    property Y: TCSSPrimitiveValue index 1 read GetLength;
    property Blur: TCSSPrimitiveValue index 2 read GetLength;
    property Spread: TCSSPrimitiveValue index 3 read GetLength;
    property Style: TCSSIdentifierValue read GetStyle;
    property Color: TCSSValue index 5 read GetPart;
  end;

  { of corner-shape }
  TCSSSuperellipseValue = class(TCSSCompoundValue)
  private
    function GetParam: TCSSPrimitiveValue;
  public
    constructor Create(Param: TCSSPrimitiveValue);
    function CssText: UnicodeString; override;
    property Param: TCSSPrimitiveValue read GetParam;
  end;

  { the name of a font; a generic one, such as serif, is a word }
  TCSSFontFamilyValue = class(TCSSValue)
  private
    FValue: TAtomicString;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Value: TAtomicString);
    function CssText: UnicodeString; override;
    property Value: TAtomicString read FValue;
  end;

  { of font-feature-settings: a name of four letters, and its value }
  TCSSFontFeatureValue = class(TCSSCompoundValue)
  private
    FTag: TAtomicString;
    function GetValue: TCSSPrimitiveValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Tag: TAtomicString; Value: TCSSPrimitiveValue);
    function CssText: UnicodeString; override;
    property Tag: TAtomicString read FTag;
    property Value: TCSSPrimitiveValue read GetValue;
  end;

  { of font-variation-settings }
  TCSSFontVariationValue = class(TCSSFontFeatureValue)
  public
    function CssText: UnicodeString; override;
  end;

  { of font-style: "oblique" with one angle or two }
  TCSSFontStyleRangeValue = class(TCSSValueList)
  public
    { Finish may be nil }
    constructor Create(Start, Finish: TCSSPrimitiveValue);
  end;

  { palette-mix() of font-palette }
  TCSSPaletteMixValue = class(TCSSCompoundValue)
  private
    FSpace: TColorSpace;
    FMethod: THueInterpolationMethod;
    function GetPercentage(Index: LongInt): TCSSPrimitiveValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Palette1, Palette2: TCSSValue; Percentage1, Percentage2: TCSSPrimitiveValue; Space: TColorSpace;
      Method: THueInterpolationMethod);
    function CssText: UnicodeString; override;
    property Palette1: TCSSValue index 0 read GetPart;
    property Palette2: TCSSValue index 1 read GetPart;
    property Percentage1: TCSSPrimitiveValue index 2 read GetPercentage;
    property Percentage2: TCSSPrimitiveValue index 3 read GetPercentage;
    property ColorInterpolationSpace: TColorSpace read FSpace;
    property HueInterpolationMethod: THueInterpolationMethod read FMethod;
  end;

  { what rotate turns around: three numbers }
  TCSSAxisValue = class(TCSSValueList)
  private
    FAxisName: TCSSValueID;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
  public
    constructor Create(AxisName: TCSSValueID); overload;
    constructor Create(X, Y, Z: TCSSPrimitiveValue); overload;
    function CssText: UnicodeString; override;
    { kX, kY or kZ, or else kInvalid }
    property AxisName: TCSSValueID read FAxisName;
  end;

  { repeat() of column-rule-width and its kind }
  TCSSRepeatValue = class(TCSSCompoundValue)
  private
    function GetRepetitions: TCSSPrimitiveValue;
    function GetValues: TCSSValueList;
  public
    { Repetitions is nil for auto }
    constructor Create(Repetitions: TCSSPrimitiveValue; Values: TCSSValueList);
    function CssText: UnicodeString; override;
    property Repetitions: TCSSPrimitiveValue read GetRepetitions;
    property Values: TCSSValueList read GetValues;
  end;

  { --- how an animation goes on }
  TLinearEasingPoint = record
    { in per cent }
    Input: Double;
    Output: Double;
  end;

  TCSSLinearTimingFunctionValue = class(TCSSValue)
  private
    FPoints: array of TLinearEasingPoint;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Points: array of TLinearEasingPoint);
    function CssText: UnicodeString; override;
    function PointCount: SizeInt;
    function Point(Index: SizeInt): TLinearEasingPoint;
  end;

  TCSSCubicBezierTimingFunctionValue = class(TCSSValue)
  private
    FX1, FY1, FX2, FY2: Double;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(X1, Y1, X2, Y2: Double);
    function CssText: UnicodeString; override;
    property X1: Double read FX1;
    property Y1: Double read FY1;
    property X2: Double read FX2;
    property Y2: Double read FY2;
  end;

  TStepPosition = (kStart, kEnd, kJumpBoth, kJumpEnd, kJumpNone, kJumpStart);

  TCSSStepsTimingFunctionValue = class(TCSSCompoundValue)
  private
    FPosition: TStepPosition;
    function GetSteps: TCSSPrimitiveValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Steps: TCSSPrimitiveValue; Position: TStepPosition);
    function CssText: UnicodeString; override;
    property Steps: TCSSPrimitiveValue read GetSteps;
    property Position: TStepPosition read FPosition;
  end;

{ is it one of CSS's own names, that would mean something else without quotes? }
function FontFamilyNeedsQuoting(const Name: UnicodeString): Boolean;
function SerializeFontFamily(const Name: UnicodeString): UnicodeString;

implementation

uses blink.string_functions, blink.string_view, blink.math_functions, blink.css_unit_type, blink.css_markup,
  blink.css_length_resolver, blink.css_color_value;

{ TCSSQuadValue }

constructor TCSSQuadValue.Create(Top, Right, Bottom, Left: TCSSValue; IsRect: Boolean);
begin
  CreateOf([Top, Right, Bottom, Left]);
  FIsRect := IsRect;
end;

constructor TCSSQuadValue.Create(Value: TCSSValue);
begin
  CreateOf([Value, Value, Value, Value]);
end;

procedure TCSSQuadValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FIsRect := TCSSQuadValue(Source).FIsRect;
end;

function TCSSQuadValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FIsRect = TCSSQuadValue(Other).FIsRect);
end;

{ As short as it can be: a side that is the same as the one opposite is left out. }
function TCSSQuadValue.CssText: UnicodeString;
var T, R, B, L: UnicodeString;
begin
  T := Top.CssText;
  R := Right.CssText;
  B := Bottom.CssText;
  L := Left.CssText;
  if FIsRect then Exit('rect(' + T + ', ' + R + ', ' + B + ', ' + L + ')');
  Result := T;
  if (R = T) and (B = T) and (L = T) then Exit;
  Result := Result + ' ' + R;
  if (B = T) and (R = L) then Exit;
  Result := Result + ' ' + B;
  if L <> R then Result := Result + ' ' + L;
end;

{ TCSSCounterValue }

constructor TCSSCounterValue.Create(Identifier: TCSSCustomIdentValue; Value: TCSSPrimitiveValue; IsReversed: Boolean);
begin
  CreateOf([Identifier, Value]);
  FIsReversed := IsReversed;
end;

function TCSSCounterValue.GetIdentifier: TCSSCustomIdentValue;
begin
  Result := TCSSCustomIdentValue(GetPart(0));
end;

function TCSSCounterValue.GetValue: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(1));
end;

procedure TCSSCounterValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FIsReversed := TCSSCounterValue(Source).FIsReversed;
end;

function TCSSCounterValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FIsReversed = TCSSCounterValue(Other).FIsReversed);
end;

{ For counter-increment, counter-set and counter-reset. }
function TCSSCounterValue.CssText: UnicodeString;
begin
  Result := SerializeIdentifier(Identifier.Value);
  if FIsReversed then Result := 'reversed(' + Result + ')';
  if Value <> nil then Result := Result + ' ' + Value.CssText;
end;

{ TCSSCounterContentValue }

constructor TCSSCounterContentValue.Create(Identifier, ListStyle: TCSSCustomIdentValue; Separator: TCSSStringValue);
begin
  CreateOf([Identifier, ListStyle, Separator]);
end;

function TCSSCounterContentValue.GetIdentifier: TAtomicString;
begin
  Result := TCSSCustomIdentValue(GetPart(0)).Value;
end;

function TCSSCounterContentValue.GetListStyle: TAtomicString;
begin
  Result := TCSSCustomIdentValue(GetPart(1)).Value;
end;

function TCSSCounterContentValue.GetSeparator: UnicodeString;
begin
  Result := TCSSStringValue(GetPart(2)).Value;
end;

{ For content. With a separator it is counters(), which shows all levels. }
function TCSSCounterContentValue.CssText: UnicodeString;
begin
  Result := SerializeIdentifier(Identifier);
  if Separator = '' then Result := 'counter(' + Result
  else Result := 'counters(' + Result + ', ' + GetPart(2).CssText;
  if UnicodeString(ListStyle) <> 'decimal' then Result := Result + ', ' + GetPart(1).CssText;
  Result := Result + ')';
end;

{ TCSSContentDistributionValue }

constructor TCSSContentDistributionValue.Create(Distribution, Position, Overflow: TCSSValueID);
begin
  inherited Create;
  FDistribution := Distribution;
  FPosition := Position;
  FOverflow := Overflow;
end;

function TCSSContentDistributionValue.Equals_(Other: TCSSValue): Boolean;
var C: TCSSContentDistributionValue;
begin
  C := TCSSContentDistributionValue(Other);
  Result := (FDistribution = C.FDistribution) and (FPosition = C.FPosition) and (FOverflow = C.FOverflow);
end;

{ For align-content and justify-content. }
function TCSSContentDistributionValue.CssText: UnicodeString;

  { Adds a word, if there is one. }
  procedure Add(ID: TCSSValueID);
  begin
    if ID = TCSSValueID.kInvalid then Exit;
    if Result <> '' then Result := Result + ' ';
    Result := Result + kCSSValueNames[ID];
  end;

begin
  Result := '';
  Add(FDistribution);
  if FPosition = TCSSValueID.kFirstBaseline then Add(TCSSValueID.kFirst)
  else if FPosition = TCSSValueID.kLastBaseline then Add(TCSSValueID.kLast)
  else if FPosition <> TCSSValueID.kInvalid then
  begin
    Add(FOverflow);
    Add(FPosition);
    Exit;
  end
  else Exit;
  Add(TCSSValueID.kBaseline);
end;

{ TCSSRepeatStyleValue }

{ repeat-x and repeat-y are short for two words. }
constructor TCSSRepeatStyleValue.Create(ID: TCSSValueID);
begin
  inherited Create;
  FX := ID;
  FY := ID;
  if ID = TCSSValueID.kRepeatX then
  begin
    FX := TCSSValueID.kRepeat;
    FY := TCSSValueID.kNoRepeat;
  end
  else if ID = TCSSValueID.kRepeatY then
  begin
    FX := TCSSValueID.kNoRepeat;
    FY := TCSSValueID.kRepeat;
  end;
end;

constructor TCSSRepeatStyleValue.Create(X, Y: TCSSValueID);
begin
  inherited Create;
  FX := X;
  FY := Y;
end;

function TCSSRepeatStyleValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FX = TCSSRepeatStyleValue(Other).FX) and (FY = TCSSRepeatStyleValue(Other).FY);
end;

function TCSSRepeatStyleValue.CssText: UnicodeString;
begin
  if FX = FY then Result := kCSSValueNames[FX]
  else if (FX = TCSSValueID.kRepeat) and (FY = TCSSValueID.kNoRepeat) then Result := 'repeat-x'
  else if (FX = TCSSValueID.kNoRepeat) and (FY = TCSSValueID.kRepeat) then Result := 'repeat-y'
  else Result := UnicodeString(kCSSValueNames[FX]) + ' ' + kCSSValueNames[FY];
end;

function TCSSRepeatStyleValue.IsRepeat: Boolean;
begin
  Result := (FX = TCSSValueID.kRepeat) and (FY = TCSSValueID.kRepeat);
end;

{ TCSSBorderImageSliceValue }

constructor TCSSBorderImageSliceValue.Create(Slices: TCSSQuadValue; Fill: Boolean);
begin
  CreateOf([Slices]);
  FFill := Fill;
end;

function TCSSBorderImageSliceValue.GetSlices: TCSSQuadValue;
begin
  Result := TCSSQuadValue(GetPart(0));
end;

procedure TCSSBorderImageSliceValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FFill := TCSSBorderImageSliceValue(Source).FFill;
end;

function TCSSBorderImageSliceValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FFill = TCSSBorderImageSliceValue(Other).FFill);
end;

{ Four distances and perhaps the word fill. }
function TCSSBorderImageSliceValue.CssText: UnicodeString;
begin
  Result := Slices.CssText;
  if FFill then Result := Result + ' fill';
end;

{ TCSSReflectValue }

constructor TCSSReflectValue.Create(Direction: TCSSIdentifierValue; Offset: TCSSPrimitiveValue; Mask: TCSSValue);
begin
  CreateOf([Direction, Offset, Mask]);
end;

function TCSSReflectValue.GetDirection: TCSSIdentifierValue;
begin
  Result := TCSSIdentifierValue(GetPart(0));
end;

function TCSSReflectValue.GetOffset: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(1));
end;

function TCSSReflectValue.CssText: UnicodeString;
begin
  Result := Direction.CssText + ' ' + Offset.CssText;
  if Mask <> nil then Result := Result + ' ' + Mask.CssText;
end;

{ TCSSRatioValue }

constructor TCSSRatioValue.Create(First, Second: TCSSPrimitiveValue);
begin
  CreateOf([First, Second]);
end;

function TCSSRatioValue.GetNumber(Index: LongInt): TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(Index));
end;

function TCSSRatioValue.CssText: UnicodeString;
begin
  Result := First.CssText + ' / ' + Second.CssText;
end;

{ TCSSShadowValue }

constructor TCSSShadowValue.Create(X, Y, Blur, Spread: TCSSPrimitiveValue; Style: TCSSIdentifierValue;
  Color: TCSSValue);
begin
  CreateOf([X, Y, Blur, Spread, Style, Color]);
end;

function TCSSShadowValue.GetLength(Index: LongInt): TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(Index));
end;

function TCSSShadowValue.GetStyle: TCSSIdentifierValue;
begin
  Result := TCSSIdentifierValue(GetPart(4));
end;

{ The colour comes first in the computed value, although pages mostly write it last. }
function TCSSShadowValue.CssText: UnicodeString;
begin
  Result := X.CssText + ' ' + Y.CssText;
  if Color <> nil then Result := Color.CssText + ' ' + Result;
  if Blur <> nil then Result := Result + ' ' + Blur.CssText;
  if Spread <> nil then Result := Result + ' ' + Spread.CssText;
  if Style <> nil then Result := Result + ' ' + Style.CssText;
end;

{ TCSSSuperellipseValue }

constructor TCSSSuperellipseValue.Create(Param: TCSSPrimitiveValue);
begin
  CreateOf([Param]);
end;

function TCSSSuperellipseValue.GetParam: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(0));
end;

function TCSSSuperellipseValue.CssText: UnicodeString;
begin
  Result := 'superellipse(' + Param.CssText + ')';
end;

{ --- fonts }

function FontFamilyNeedsQuoting(const Name: UnicodeString): Boolean;
begin
  { FontFamily::InferredTypeFor takes the generic ones as they are; for CSS's own words case makes no difference }
  if (Name = 'cursive') or (Name = 'fantasy') or (Name = 'monospace') or (Name = 'sans-serif') or (Name = 'serif') or
    (Name = 'system-ui') or (Name = 'math') then
    Exit(True);
  case CSSValueKeywordID(TStringView.Create(Name)) of
    TCSSValueID.kInitial, TCSSValueID.kInherit, TCSSValueID.kUnset, TCSSValueID.kRevert, TCSSValueID.kRevertLayer,
    TCSSValueID.kRevertRule, TCSSValueID.kDefault: Result := True;
    else Result := not IsCSSTokenizerIdentifier(TStringView.Create(Name));
  end;
end;

{ A name that is an ordinary word needs no quotes, unless it would then mean something else. }
function SerializeFontFamily(const Name: UnicodeString): UnicodeString;
begin
  if FontFamilyNeedsQuoting(Name) then Result := SerializeString(Name) else Result := Name;
end;

constructor TCSSFontFamilyValue.Create(const Value: TAtomicString);
begin
  inherited Create;
  FValue := Value;
end;

function TCSSFontFamilyValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FValue = TCSSFontFamilyValue(Other).FValue;
end;

function TCSSFontFamilyValue.CssText: UnicodeString;
begin
  Result := SerializeFontFamily(FValue);
end;

constructor TCSSFontFeatureValue.Create(const Tag: TAtomicString; Value: TCSSPrimitiveValue);
begin
  CreateOf([Value]);
  FTag := Tag;
end;

function TCSSFontFeatureValue.GetValue: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(0));
end;

procedure TCSSFontFeatureValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FTag := TCSSFontFeatureValue(Source).FTag;
end;

function TCSSFontFeatureValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FTag = TCSSFontFeatureValue(Other).FTag);
end;

{ "liga" alone is the same as "liga" 1. }
function TCSSFontFeatureValue.CssText: UnicodeString;
begin
  Result := '"' + UnicodeString(FTag) + '"';
  if not (Value is TCSSNumericLiteralValue) or (ClampToInteger(TCSSNumericLiteralValue(Value).DoubleValue) <> 1) then
    Result := Result + ' ' + Value.CssText;
end;

function TCSSFontVariationValue.CssText: UnicodeString;
begin
  Result := SerializeString(FTag) + ' ' + Value.CssText;
end;

{ TCSSFontStyleRangeValue }

{ oblique with one or two angles. }
constructor TCSSFontStyleRangeValue.Create(Start, Finish: TCSSPrimitiveValue);
begin
  inherited Create(TCSSValueListSeparator.kSpace);
  Append(TCSSIdentifierValue.Create(TCSSValueID.kOblique));
  Append(Start);
  if Finish <> nil then Append(Finish);
end;

{ TCSSPaletteMixValue }

constructor TCSSPaletteMixValue.Create(Palette1, Palette2: TCSSValue; Percentage1, Percentage2: TCSSPrimitiveValue;
  Space: TColorSpace; Method: THueInterpolationMethod);
begin
  CreateOf([Palette1, Palette2, Percentage1, Percentage2]);
  FSpace := Space;
  FMethod := Method;
end;

function TCSSPaletteMixValue.GetPercentage(Index: LongInt): TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(Index));
end;

procedure TCSSPaletteMixValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FSpace := TCSSPaletteMixValue(Source).FSpace;
  FMethod := TCSSPaletteMixValue(Source).FMethod;
end;

function TCSSPaletteMixValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FSpace = TCSSPaletteMixValue(Other).FSpace) and
    (FMethod = TCSSPaletteMixValue(Other).FMethod);
end;

{ A percentage that follows from the other one is not written. }
function TCSSPaletteMixValue.CssText: UnicodeString;
var Percentages: TCSSPercentagePair;
begin
  Percentages := TCSSColorMixValue.PercentageValuesForSerialization(Percentage1, Percentage2);
  Result := 'palette-mix(in ' + SerializeInterpolationSpace(FSpace, FMethod) + ', ' + Palette1.CssText;
  if Percentages[0] <> nil then Result := Result + ' ' + Percentages[0].CssText;
  Result := Result + ', ' + Palette2.CssText;
  if Percentages[1] <> nil then Result := Result + ' ' + Percentages[1].CssText;
  Result := Result + ')';
end;

{ TCSSAxisValue }

{ The axis of rotate3d(). One along x, y or z has a name, which is how it is shown. }
constructor TCSSAxisValue.Create(AxisName: TCSSValueID);

  procedure Add(ID: TCSSValueID);
  begin
    Append(TCSSNumericLiteralValue.Create(Ord(AxisName = ID), TUnitType.kNumber));
  end;

begin
  inherited Create(TCSSValueListSeparator.kSpace);
  FAxisName := AxisName;
  Add(TCSSValueID.kX);
  Add(TCSSValueID.kY);
  Add(TCSSValueID.kZ);
end;

constructor TCSSAxisValue.Create(X, Y, Z: TCSSPrimitiveValue);

  function Number(Value: TCSSPrimitiveValue; out N: Double): Boolean;
  begin
    N := 0;
    Result := Value is TCSSNumericLiteralValue;
    if Result then N := TCSSNumericLiteralValue(Value).DoubleValue;
  end;

var A, B, C: Double;
begin
  FAxisName := TCSSValueID.kInvalid;
  if Number(X, A) and Number(Y, B) and Number(Z, C) then
  begin
    if (A > 0) and (B = 0) and (C = 0) then FAxisName := TCSSValueID.kX
    else if (A = 0) and (B > 0) and (C = 0) then FAxisName := TCSSValueID.kY
    else if (A = 0) and (B = 0) and (C > 0) then FAxisName := TCSSValueID.kZ;
    if FAxisName <> TCSSValueID.kInvalid then
    begin
      { with a length of 1 }
      Create(FAxisName);
      Exit;
    end;
  end;
  inherited Create(TCSSValueListSeparator.kSpace);
  Append(X);
  Append(Y);
  Append(Z);
end;

procedure TCSSAxisValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FAxisName := TCSSAxisValue(Source).FAxisName;
end;

function TCSSAxisValue.CssText: UnicodeString;
begin
  if FAxisName = TCSSValueID.kInvalid then Result := inherited CssText else Result := kCSSValueNames[FAxisName];
end;

{ TCSSRepeatValue }

constructor TCSSRepeatValue.Create(Repetitions: TCSSPrimitiveValue; Values: TCSSValueList);
begin
  CreateOf([Repetitions, Values]);
end;

function TCSSRepeatValue.GetRepetitions: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(0));
end;

function TCSSRepeatValue.GetValues: TCSSValueList;
begin
  Result := TCSSValueList(GetPart(1));
end;

function TCSSRepeatValue.CssText: UnicodeString;
begin
  if Repetitions = nil then Result := 'auto' else Result := Repetitions.CssText;
  Result := 'repeat(' + Result + ', ' + Values.CssText + ')';
end;

{ --- how an animation goes on }

{ linear(): the points between which an animation goes on evenly. }
constructor TCSSLinearTimingFunctionValue.Create(const Points: array of TLinearEasingPoint);
var I: SizeInt;
begin
  inherited Create;
  SetLength(FPoints, Length(Points));
  for I := 0 to High(Points) do FPoints[I] := Points[I];
end;

function TCSSLinearTimingFunctionValue.PointCount: SizeInt;
begin
  Result := Length(FPoints);
end;

function TCSSLinearTimingFunctionValue.Point(Index: SizeInt): TLinearEasingPoint;
begin
  Result := FPoints[Index];
end;

function TCSSLinearTimingFunctionValue.Equals_(Other: TCSSValue): Boolean;
var O: TCSSLinearTimingFunctionValue; I: SizeInt;
begin
  O := TCSSLinearTimingFunctionValue(Other);
  if Length(FPoints) <> Length(O.FPoints) then Exit(False);
  for I := 0 to High(FPoints) do
    if (FPoints[I].Input <> O.FPoints[I].Input) or (FPoints[I].Output <> O.FPoints[I].Output) then Exit(False);
  Result := True;
end;

function TCSSLinearTimingFunctionValue.CssText: UnicodeString;
var P: TLinearEasingPoint;
begin
  Result := '';
  for P in FPoints do
  begin
    if Result <> '' then Result := Result + ', ';
    Result := Result + NumberToText(P.Output) + ' ' + NumberToText(P.Input) + '%';
  end;
  Result := 'linear(' + Result + ')';
end;

constructor TCSSCubicBezierTimingFunctionValue.Create(X1, Y1, X2, Y2: Double);
begin
  inherited Create;
  FX1 := X1;
  FY1 := Y1;
  FX2 := X2;
  FY2 := Y2;
end;

function TCSSCubicBezierTimingFunctionValue.Equals_(Other: TCSSValue): Boolean;
var O: TCSSCubicBezierTimingFunctionValue;
begin
  O := TCSSCubicBezierTimingFunctionValue(Other);
  Result := (FX1 = O.FX1) and (FY1 = O.FY1) and (FX2 = O.FX2) and (FY2 = O.FY2);
end;

function TCSSCubicBezierTimingFunctionValue.CssText: UnicodeString;
begin
  Result := 'cubic-bezier(' + NumberToText(FX1) + ', ' + NumberToText(FY1) + ', ' + NumberToText(FX2) + ', ' +
    NumberToText(FY2) + ')';
end;

constructor TCSSStepsTimingFunctionValue.Create(Steps: TCSSPrimitiveValue; Position: TStepPosition);
begin
  CreateOf([Steps]);
  FPosition := Position;
end;

function TCSSStepsTimingFunctionValue.GetSteps: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(0));
end;

procedure TCSSStepsTimingFunctionValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FPosition := TCSSStepsTimingFunctionValue(Source).FPosition;
end;

function TCSSStepsTimingFunctionValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FPosition = TCSSStepsTimingFunctionValue(Other).FPosition);
end;

function TCSSStepsTimingFunctionValue.CssText: UnicodeString;
{ nothing for what is so without a word }
const Names: array[TStepPosition] of PWideChar = (', start', '', ', jump-both', '', ', jump-none', ', jump-start');
begin
  Result := 'steps(' + Steps.CssText + Names[FPosition] + ')';
end;

end.
