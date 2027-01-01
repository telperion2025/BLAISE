{ blink.media_query - the media queries of @media and its like, with the
  questions in them, which @container has too. After Chromium 150's
  third_party/blink/renderer/core/css/media_query_exp.*, media_query.*,
  media_query_set.h and media_list.*. Copyright (C) 1999-2003 Lars Knoll, (C)
  2005, 2006 Kimmo Kinnunen, (C) 2010 Nokia Corporation and/or its
  subsidiary(-ies), (C) 2004-2012 Apple Inc., (C) 2013 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence and LGPL 2 or
  later, see LICENSE and licences/lgpl-2.txt.

  What is different here:
  - A feature is one of a type, and not known by its name. min- and max- are
    apart from it.
  - (--name), which @custom-media gives a meaning, is not here: this version
    has it off.
  - MediaList, which scripts see, comes with the scripts.
  - What a query depends on, to know when to ask again, is left out but for
    the size. }
unit blink.media_query;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.css_value_keywords, blink.css_length_resolver, blink.css_value, blink.css_primitive_value,
  blink.css_unparsed_values, blink.conditional_exp_node;

type
  TMediaFeature = (
    kUnknown,
    { of style(): a property that the page made }
    kCustomProperty,
    kAnyHover, kAnyPointer, kAspectRatio, kBlockSize, kColor, kColorGamut, kColorIndex, kDeviceAspectRatio,
    kDeviceHeight, kDevicePixelRatio, kDevicePosture, kDeviceWidth, kDisplayMode, kDynamicRange, kFallback,
    kForcedColors, kGrid, kHeight, kHorizontalViewportSegments, kHover, kInlineSize, kMonochrome, kOrientation,
    kOverflowBlock, kOverflowInline, kPointer, kPrefersColorScheme, kPrefersContrast, kPrefersReducedMotion,
    kPrefersReducedTransparency, kResolution, kScan, kScripting, kScrollable, kScrolled, kSnapped, kStuck,
    kTransform3d, kUpdate, kVerticalViewportSegments, kWidth);
  TMediaFeatures = set of TMediaFeature;

  { min- or max- before the name }
  TMediaFeaturePrefix = (kNone, kMin, kMax);

  { in this order, so that those that go with each other are next to each other }
  TMediaQueryOperator = (kNone, kEq, kLt, kLe, kGt, kGe);

  TMediaQueryExpValue = record
  private
    FValue, FDenominator: TCSSValue;
  public
    class operator Initialize(var V: TMediaQueryExpValue);
    constructor Create(Value: TCSSValue); overload;
    constructor Create(Numerator, Denominator: TCSSPrimitiveValue); overload;
    { is there one? }
    function IsValid: Boolean; inline;
    function IsId: Boolean;
    function IsRatio: Boolean; inline;
    function IsNumber: Boolean;
    function IsResolution: Boolean;
    function IsDotsPerCentimeter: Boolean;
    { kInvalid if it is no word }
    function Id: TCSSValueID;
    { a number, or in pixels, degrees and so on }
    function Number(Resolver: TCSSLengthResolver): Double;
    { of a ratio }
    function Numerator(Resolver: TCSSLengthResolver): Double;
    function Denominator(Resolver: TCSSLengthResolver): Double;
    function CssText: UnicodeString;
    { of a ratio the first number }
    property Value: TCSSValue read FValue;
  end;

  TMediaQueryExpComparison = record
    Value: TMediaQueryExpValue;
    Op: TMediaQueryOperator;
    class operator Initialize(var C: TMediaQueryExpComparison);
    constructor Create(const AValue: TMediaQueryExpValue; AOp: TMediaQueryOperator);
    function IsValid: Boolean; inline;
  end;

  { such as width: 100px, width > 100px, or 100px < width < 200px }
  TMediaQueryFeatureExpNode = class(TConditionalExpNode)
  private
    FName: UnicodeString;
    FFeature: TMediaFeature;
    FPrefix: TMediaFeaturePrefix;
    FReferenceValue: TCSSUnparsedDeclarationValue;
    FLeft, FRight: TMediaQueryExpComparison;
  public
    constructor Create(const Name: UnicodeString; const Left, Right: TMediaQueryExpComparison); overload;
    { of style(): compares the value of anything }
    constructor Create(ReferenceValue: TCSSUnparsedDeclarationValue; const Left, Right: TMediaQueryExpComparison);
      overload;
    procedure Trace(Visitor: TVisitor); override;
    function Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue; override;
    function Serialize: UnicodeString; override;
    { is there an operator, and not a colon or nothing? }
    function IsRange: Boolean;
    function IsWidthDependent: Boolean;
    function IsHeightDependent: Boolean;
    property Name: UnicodeString read FName;
    property Feature: TMediaFeature read FFeature;
    property Prefix: TMediaFeaturePrefix read FPrefix;
    property ReferenceValue: TCSSUnparsedDeclarationValue read FReferenceValue;
    { of width: 100px it is the right one, with no operator }
    property Left: TMediaQueryExpComparison read FLeft;
    property Right: TMediaQueryExpComparison read FRight;
  end;

  TMediaQueryRestrictor = (kOnly, kNot, kNone);

  TMediaQuery = class(TGarbageCollected)
  private
    FRestrictor: TMediaQueryRestrictor;
    FMediaType: UnicodeString;
    FExpNode: TConditionalExpNode;
  public
    { ExpNode may be nil }
    constructor Create(Restrictor: TMediaQueryRestrictor; const MediaType: UnicodeString; ExpNode:
      TConditionalExpNode);
    { what a query becomes that could not be read }
    class function CreateNotAll: TMediaQuery; static;
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString;
    property Restrictor: TMediaQueryRestrictor read FRestrictor;
    { in small letters }
    property MediaType: UnicodeString read FMediaType;
    property ExpNode: TConditionalExpNode read FExpNode;
  end;

  TMediaQueries = array of TMediaQuery;

  { those with commas between them. If there is none, it is true }
  TMediaQuerySet = class(TGarbageCollected)
  private
    FQueries: TMediaQueries;
  public
    constructor Create(const Queries: TMediaQueries);
    procedure Trace(Visitor: TVisitor); override;
    function MediaText: UnicodeString;
    property Queries: TMediaQueries read FQueries;
  end;

const
  { these may have min- or max- }
  kFeaturesWithPrefix = [TMediaFeature.kAspectRatio, TMediaFeature.kBlockSize, TMediaFeature.kColor,
    TMediaFeature.kColorIndex, TMediaFeature.kDeviceAspectRatio, TMediaFeature.kDeviceHeight,
    TMediaFeature.kDevicePixelRatio, TMediaFeature.kDeviceWidth, TMediaFeature.kHeight, TMediaFeature.kInlineSize,
    TMediaFeature.kMonochrome, TMediaFeature.kResolution, TMediaFeature.kWidth];

{ Name is in small letters, but for that of a property }
function MediaFeatureOf(const Name: UnicodeString; out Prefix: TMediaFeaturePrefix): TMediaFeature;

implementation

uses blink.css_unit_type, blink.string_view, blink.string_functions, blink.css_markup, blink.css_variable_parser;

const
  kFeatureNames: array[TMediaFeature.kAnyHover..High(TMediaFeature)] of UnicodeString = (
    'any-hover', 'any-pointer', 'aspect-ratio', 'block-size', 'color', 'color-gamut', 'color-index',
    'device-aspect-ratio', 'device-height', '-webkit-device-pixel-ratio', 'device-posture', 'device-width',
    'display-mode', 'dynamic-range', 'fallback', 'forced-colors', 'grid', 'height', 'horizontal-viewport-segments',
    'hover', 'inline-size', 'monochrome', 'orientation', 'overflow-block', 'overflow-inline', 'pointer',
    'prefers-color-scheme', 'prefers-contrast', 'prefers-reduced-motion', 'prefers-reduced-transparency',
    'resolution', 'scan', 'scripting', 'scrollable', 'scrolled', 'snapped', 'stuck', '-webkit-transform-3d',
    'update', 'vertical-viewport-segments', 'width');

  kOperatorTexts: array[TMediaQueryOperator] of UnicodeString = ('', '=', '<', '<=', '>', '>=');

function StartsWithText(const Text, Start: UnicodeString): Boolean;
begin
  Result := Copy(Text, 1, Length(Start)) = Start;
end;

{ Prefix is what stood before the name: min- or max-. }
function MediaFeatureOf(const Name: UnicodeString; out Prefix: TMediaFeaturePrefix): TMediaFeature;
const
  kWebkit = '-webkit-';
var
  Base, Before: UnicodeString;
  First: SizeInt;
begin
  Prefix := TMediaFeaturePrefix.kNone;
  if IsValidVariableName(Name) then Exit(TMediaFeature.kCustomProperty);
  Base := Name;
  First := 1;
  if StartsWithText(Name, kWebkit) then First := Length(kWebkit) + 1;
  Before := Copy(Name, First, 4);
  if Before = 'min-' then Prefix := TMediaFeaturePrefix.kMin
  else if Before = 'max-' then Prefix := TMediaFeaturePrefix.kMax;
  if Prefix <> TMediaFeaturePrefix.kNone then
  begin
    Delete(Base, First, 4);
    { min--webkit- is none }
    if (First = 1) and StartsWithText(Base, kWebkit) then Exit(TMediaFeature.kUnknown);
  end;
  for Result := Low(kFeatureNames) to High(kFeatureNames) do
    if kFeatureNames[Result] = Base then
    begin
      if (Prefix <> TMediaFeaturePrefix.kNone) and not (Result in kFeaturesWithPrefix) then Break;
      Exit;
    end;
  Result := TMediaFeature.kUnknown;
end;

{ --- TMediaQueryExpValue --- }

class operator TMediaQueryExpValue.Initialize(var V: TMediaQueryExpValue);
begin
  V.FValue := nil;
  V.FDenominator := nil;
end;

constructor TMediaQueryExpValue.Create(Value: TCSSValue);
begin
  FValue := Value;
  FDenominator := nil;
end;

constructor TMediaQueryExpValue.Create(Numerator, Denominator: TCSSPrimitiveValue);
begin
  FValue := Numerator;
  FDenominator := Denominator;
end;

function TMediaQueryExpValue.IsValid: Boolean;
begin
  Result := FValue <> nil;
end;

function TMediaQueryExpValue.IsId: Boolean;
begin
  Result := FValue is TCSSIdentifierValue;
end;

function TMediaQueryExpValue.IsRatio: Boolean;
begin
  Result := FDenominator <> nil;
end;

function TMediaQueryExpValue.IsNumber: Boolean;
begin
  Result := (FDenominator = nil) and (FValue is TCSSPrimitiveValue) and TCSSPrimitiveValue(FValue).IsNumber;
end;

function TMediaQueryExpValue.IsResolution: Boolean;
begin
  Result := (FDenominator = nil) and (FValue is TCSSPrimitiveValue) and TCSSPrimitiveValue(FValue).IsResolution;
end;

{ The one unit of resolution that is compared less exactly. }
function TMediaQueryExpValue.IsDotsPerCentimeter: Boolean;
begin
  Result := (FValue is TCSSNumericLiteralValue) and
    (TCSSNumericLiteralValue(FValue).UnitType = TUnitType.kDotsPerCentimeter);
end;

function TMediaQueryExpValue.Id: TCSSValueID;
begin
  if IsId then Result := TCSSIdentifierValue(FValue).ValueID else Result := TCSSValueID.kInvalid;
end;

{ In pixels, or in dots per pixel. Resolver knows how large an em is. }
function TMediaQueryExpValue.Number(Resolver: TCSSLengthResolver): Double;
begin
  Result := (FValue as TCSSPrimitiveValue).ComputeValueInCanonicalUnit(Resolver);
end;

function TMediaQueryExpValue.Numerator(Resolver: TCSSLengthResolver): Double;
begin
  Result := Number(Resolver);
end;

function TMediaQueryExpValue.Denominator(Resolver: TCSSLengthResolver): Double;
begin
  Result := (FDenominator as TCSSPrimitiveValue).ComputeValueInCanonicalUnit(Resolver);
end;

function TMediaQueryExpValue.CssText: UnicodeString;
begin
  if FValue = nil then Exit('');
  Result := FValue.CssText;
  if IsRatio then Result := Result + ' / ' + FDenominator.CssText;
end;

{ --- TMediaQueryExpComparison --- }

class operator TMediaQueryExpComparison.Initialize(var C: TMediaQueryExpComparison);
begin
  C.Op := TMediaQueryOperator.kNone;
end;

constructor TMediaQueryExpComparison.Create(const AValue: TMediaQueryExpValue; AOp: TMediaQueryOperator);
begin
  Value := AValue;
  Op := AOp;
end;

function TMediaQueryExpComparison.IsValid: Boolean;
begin
  Result := Value.IsValid;
end;

{ --- TMediaQueryFeatureExpNode --- }

{ Left and Right are the comparisons on both sides of the name. In (width: 5px) there is only Right, without a sign. }
constructor TMediaQueryFeatureExpNode.Create(const Name: UnicodeString; const Left, Right:
  TMediaQueryExpComparison);
begin
  FName := Name;
  FFeature := MediaFeatureOf(Name, FPrefix);
  FLeft := Left;
  FRight := Right;
end;

constructor TMediaQueryFeatureExpNode.Create(ReferenceValue: TCSSUnparsedDeclarationValue; const Left, Right:
  TMediaQueryExpComparison);
begin
  FReferenceValue := ReferenceValue;
  FLeft := Left;
  FRight := Right;
end;

{ All that this node leads to on the heap. }
procedure TMediaQueryFeatureExpNode.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FReferenceValue);
  Visitor.Trace(FLeft.Value.FValue);
  Visitor.Trace(FLeft.Value.FDenominator);
  Visitor.Trace(FRight.Value.FValue);
  Visitor.Trace(FRight.Value.FDenominator);
end;

function TMediaQueryFeatureExpNode.Evaluate(Visitor: TConditionalExpNodeVisitor): TKleeneValue;
begin
  Result := Visitor.EvaluateFeature(Self);
end;

function TMediaQueryFeatureExpNode.IsRange: Boolean;
begin
  Result := (FLeft.Op <> TMediaQueryOperator.kNone) or (FRight.Op <> TMediaQueryOperator.kNone);
end;

{ Must the query be asked again when the window becomes wider? }
function TMediaQueryFeatureExpNode.IsWidthDependent: Boolean;
begin
  Result := FFeature in [TMediaFeature.kWidth, TMediaFeature.kAspectRatio, TMediaFeature.kOrientation];
end;

function TMediaQueryFeatureExpNode.IsHeightDependent: Boolean;
begin
  Result := FFeature in [TMediaFeature.kHeight, TMediaFeature.kAspectRatio, TMediaFeature.kOrientation];
end;

{ As it is shown to scripts. }
function TMediaQueryFeatureExpNode.Serialize: UnicodeString;
begin
  if FReferenceValue <> nil then Result := FReferenceValue.CssText else Result := FName;
  if not IsRange then
  begin
    if FRight.IsValid then Result := Result + ': ' + FRight.Value.CssText;
    Exit;
  end;
  if FLeft.IsValid then Result := FLeft.Value.CssText + ' ' + kOperatorTexts[FLeft.Op] + ' ' + Result;
  if FRight.IsValid then Result := Result + ' ' + kOperatorTexts[FRight.Op] + ' ' + FRight.Value.CssText;
end;

{ --- TMediaQuery --- }

constructor TMediaQuery.Create(Restrictor: TMediaQueryRestrictor; const MediaType: UnicodeString; ExpNode:
  TConditionalExpNode);
begin
  FRestrictor := Restrictor;
  FMediaType := ToAsciiLowerString(MediaType);
  FExpNode := ExpNode;
end;

{ What a query that cannot be read is replaced by. }
class function TMediaQuery.CreateNotAll: TMediaQuery;
begin
  Result := TMediaQuery.Create(TMediaQueryRestrictor.kNot, 'all', nil);
end;

procedure TMediaQuery.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FExpNode);
end;

{ The word all is left out if there is something else to say. }
function TMediaQuery.CssText: UnicodeString;
begin
  case FRestrictor of
    TMediaQueryRestrictor.kOnly: Result := 'only ';
    TMediaQueryRestrictor.kNot: Result := 'not ';
  else
    Result := '';
  end;
  if FExpNode = nil then
  begin
    SerializeIdentifier(FMediaType, Result);
    Exit;
  end;
  if (FMediaType <> 'all') or (FRestrictor <> TMediaQueryRestrictor.kNone) then
    Result := Result + FMediaType + ' and ';
  Result := Result + FExpNode.Serialize;
end;

{ --- TMediaQuerySet --- }

constructor TMediaQuerySet.Create(const Queries: TMediaQueries);
begin
  FQueries := Queries;
end;

procedure TMediaQuerySet.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to High(FQueries) do Visitor.Trace(FQueries[I]);
end;

function TMediaQuerySet.MediaText: UnicodeString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to High(FQueries) do
  begin
    if I > 0 then Result := Result + ', ';
    Result := Result + FQueries[I].CssText;
  end;
end;

end.
