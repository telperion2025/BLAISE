{ blink.media_query_evaluator - whether a media query, or what @container asks,
  is true. After Chromium 150's
  third_party/blink/renderer/core/css/media_query_evaluator.* Copyright (C)
  2005, 2006 Kimmo Kinnunen, (C) 2007, 2013 Apple Inc., (C) 2013 Intel
  Corporation, (C) 2013-2022 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE and licences/blink-
  apple.txt.

  What is different here:
  - One function for all features, by kind, and not a table with one for each.
  - style() needs the style of the container: a class that descends from this
    one answers it.
  - What the answer depends on is not noted, nor is anything counted for
    statistics. }
unit blink.media_query_evaluator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value, blink.conditional_exp_node, blink.media_query, blink.media_values;

type
  { it holds nothing: free it after use }
  TMediaQueryEvaluator = class(TConditionalExpNodeVisitor)
  private
    FMediaValues: TMediaValues;
    function EvalBound(Feature: TMediaFeature; const Value: TMediaQueryExpValue; Op: TMediaQueryOperator): Boolean;
  protected
    { of a property that the page made }
    function EvalStyleFeature(Node: TMediaQueryFeatureExpNode): TKleeneValue; virtual;
  public
    { MediaValues must stay longer than this object }
    constructor Create(MediaValues: TMediaValues);
    function EvaluateFeature(ANode: TConditionalExpNode): TKleeneValue; override;
    function MediaTypeMatch(const MediaType: UnicodeString): Boolean;
    function Eval(Query: TMediaQuery): TKleeneValue; overload;
    function Eval(QuerySet: TMediaQuerySet): Boolean; overload;
    property MediaValues: TMediaValues read FMediaValues;
  end;

{ is Reference Op Query? Both are numbers with units; they are compared if they are of one kind }
function EvalStyleRange(ReferenceValue, QueryValue: TCSSValue; Op: TMediaQueryOperator): TKleeneValue;
function ReverseOperator(Op: TMediaQueryOperator): TMediaQueryOperator;

implementation

uses blink.string_view, blink.string_functions, blink.css_value_keywords, blink.css_unit_type,
  blink.css_length_resolver, blink.css_primitive_value;

type
  Kw = TCSSValueID;
  F = TMediaFeature;

const
  { 1/64 pixel }
  kLayoutUnitEpsilon = 0.015625;
  kPrintDotsPerInch = 300;

{ 100px < width is the same as width > 100px. }
function ReverseOperator(Op: TMediaQueryOperator): TMediaQueryOperator;
const
  kReversed: array[TMediaQueryOperator] of TMediaQueryOperator = (TMediaQueryOperator.kNone, TMediaQueryOperator.kEq,
    TMediaQueryOperator.kGt, TMediaQueryOperator.kGe, TMediaQueryOperator.kLt, TMediaQueryOperator.kLe);
begin
  Result := kReversed[Op];
end;

{ is Actual Op Query? Nothing here is less than 0 }
function CompareNumbers(Actual, Query: Double; Op: TMediaQueryOperator; Precision: Double = 0): Boolean;
begin
  if Query < 0 then Exit(Op in [TMediaQueryOperator.kGt, TMediaQueryOperator.kGe]);
  case Op of
    TMediaQueryOperator.kGe: Result := Actual >= Query - Precision;
    TMediaQueryOperator.kLe: Result := Actual <= Query + Precision;
    TMediaQueryOperator.kLt: Result := Actual < Query;
    TMediaQueryOperator.kGt: Result := Actual > Query;
  else
    Result := Abs(Actual - Query) <= Precision;
  end;
end;

{ to 1/64 pixel }
function CompareSizes(Actual, Query: Double; Op: TMediaQueryOperator): Boolean;
begin
  Result := CompareNumbers(Actual, Query, Op, kLayoutUnitEpsilon);
end;

function ClampToInteger(Value: Double): LongInt;
begin
  if Value >= High(LongInt) then Result := High(LongInt)
  else if Value <= Low(LongInt) then Result := Low(LongInt)
  else
    Result := Trunc(Value);
end;

{ style(--size > 10px). Both sides must be plain values of the same kind. }
function EvalStyleRange(ReferenceValue, QueryValue: TCSSValue; Op: TMediaQueryOperator): TKleeneValue;
var
  Reference, Query: TCSSNumericLiteralValue;

  { which are not the same if one is a number and one a percentage }
  function KindOf(Value: TCSSNumericLiteralValue): TUnitCategory;
  begin
    if Value.IsNumber then Result := TUnitCategory.kUNumber else Result := UnitTypeToUnitCategory(Value.UnitType);
  end;

  { 0 goes with every length }
  function IsZero(Value: TCSSNumericLiteralValue): Boolean;
  begin
    Result := Value.IsNumber and (Value.DoubleValue = 0);
  end;

begin
  if not (ReferenceValue is TCSSNumericLiteralValue) or not (QueryValue is TCSSNumericLiteralValue) then
    Exit(TKleeneValue.kFalse);
  Reference := TCSSNumericLiteralValue(ReferenceValue);
  Query := TCSSNumericLiteralValue(QueryValue);
  if (KindOf(Reference) <> KindOf(Query)) and not (IsZero(Reference) and Query.IsLength) and
    not (IsZero(Query) and Reference.IsLength) then Exit(TKleeneValue.kFalse);
  if CompareSizes(Reference.DoubleValue, Query.DoubleValue, Op) then Result := TKleeneValue.kTrue
  else
    Result := TKleeneValue.kFalse;
end;

{ --- TMediaQueryEvaluator --- }

constructor TMediaQueryEvaluator.Create(MediaValues: TMediaValues);
begin
  FMediaValues := MediaValues;
end;

{ screen, print or all. }
function TMediaQueryEvaluator.MediaTypeMatch(const MediaType: UnicodeString): Boolean;
begin
  Result := (MediaType = '') or EqualIgnoringAsciiCase(MediaType, 'all') or
    EqualIgnoringAsciiCase(MediaType, FMediaValues.Data.MediaType);
end;

{ Something unknown stays unknown with not in front of it, so it is false either way. }
function TMediaQueryEvaluator.Eval(Query: TMediaQuery): TKleeneValue;
begin
  if not MediaTypeMatch(Query.MediaType) then Result := TKleeneValue.kFalse
  else if Query.ExpNode = nil then Result := TKleeneValue.kTrue
  else
    Result := Query.ExpNode.Evaluate(Self);
  if Query.Restrictor = TMediaQueryRestrictor.kNot then Result := KleeneNot(Result);
end;

function TMediaQueryEvaluator.Eval(QuerySet: TMediaQuerySet): Boolean;
var Query: TMediaQuery;
begin
  if QuerySet.Queries = nil then Exit(True);
  for Query in QuerySet.Queries do
    if Eval(Query) = TKleeneValue.kTrue then Exit(True);
  Result := False;
end;

{ Only a container query knows an element whose style it could ask about. }
function TMediaQueryEvaluator.EvalStyleFeature(Node: TMediaQueryFeatureExpNode): TKleeneValue;
begin
  Result := TKleeneValue.kUnknown;
end;

{  }
function TMediaQueryEvaluator.EvaluateFeature(ANode: TConditionalExpNode): TKleeneValue;
var
  Node: TMediaQueryFeatureExpNode;
  Unused: Double;
  Matches: Boolean;
begin
  Node := ANode as TMediaQueryFeatureExpNode;
  if (Node.ReferenceValue <> nil) or (Node.Feature = F.kCustomProperty) then Exit(EvalStyleFeature(Node));
  { A container may be one that does not tell its size in this direction. }
  if ((Node.IsWidthDependent or ((Node.Feature = F.kInlineSize) and FMediaValues.IsHorizontal) or
    ((Node.Feature = F.kBlockSize) and not FMediaValues.IsHorizontal)) and not FMediaValues.GetWidth(Unused)) or
    ((Node.IsHeightDependent or ((Node.Feature = F.kBlockSize) and FMediaValues.IsHorizontal) or
    ((Node.Feature = F.kInlineSize) and not FMediaValues.IsHorizontal)) and not FMediaValues.GetHeight(Unused))
    then Exit(TKleeneValue.kUnknown);
  Matches := True;
  { min-width: 5px is width >= 5px. There may be a comparison on both sides. }
  if not Node.IsRange or Node.Right.IsValid then
  begin
    case Node.Prefix of
      TMediaFeaturePrefix.kMin: Matches := EvalBound(Node.Feature, Node.Right.Value, TMediaQueryOperator.kGe);
      TMediaFeaturePrefix.kMax: Matches := EvalBound(Node.Feature, Node.Right.Value, TMediaQueryOperator.kLe);
    else
      Matches := EvalBound(Node.Feature, Node.Right.Value, Node.Right.Op);
    end;
  end;
  if Matches and Node.Left.IsValid then
    Matches := EvalBound(Node.Feature, Node.Left.Value, ReverseOperator(Node.Left.Op));
  if Matches then Result := TKleeneValue.kTrue else Result := TKleeneValue.kFalse;
end;

{ Is Feature Op Value true? }
function TMediaQueryEvaluator.EvalBound(Feature: TMediaFeature; const Value: TMediaQueryExpValue; Op:
  TMediaQueryOperator): Boolean;
var
  HasValue: Boolean;
  Id: TCSSValueID;

  { WithoutValue is the answer to the question in its short form, such as (color). }
  function EvalInteger(Actual: LongInt; WithoutValue: Boolean): Boolean;
  begin
    if not HasValue then Exit(WithoutValue);
    Result := Value.IsNumber and CompareNumbers(Actual, ClampToInteger(Value.Number(FMediaValues)), Op);
  end;

  {  }
  function EvalLength(Actual: Double; WithoutValue: Boolean): Boolean;
  var Size: Double;
  begin
    if not HasValue then Exit(WithoutValue);
    if Value.IsRatio or Value.IsId then Exit(False);
    Size := Value.Number(FMediaValues);
    { A number without a unit is right only if it is 0, except in old pages. }
    if Value.IsNumber then
    begin
      Size := ClampToInteger(Size);
      if FMediaValues.Data.StrictMode and (Size <> 0) then Exit(False);
    end;
    Result := CompareSizes(Actual, Size, Op);
  end;

  { Multiplied out, so that nothing is divided by 0. }
  function EvalRatio(Width, Height: Double): Boolean;
  begin
    if not HasValue then Exit(True);
    Result := Value.IsRatio and CompareSizes(Trunc(Width) * Value.Denominator(FMediaValues), Trunc(Height) *
      Value.Numerator(FMediaValues), Op);
  end;

  { How many dots there are to an inch or a pixel. A resolution in dpcm rarely comes out even, so it is rounded. }
  function EvalResolution: Boolean;
  var Actual, Query: Single;
  begin
    Actual := 0;
    if EqualIgnoringAsciiCase(FMediaValues.Data.MediaType, 'screen') then
      Actual := FMediaValues.Data.DevicePixelRatio
    else if EqualIgnoringAsciiCase(FMediaValues.Data.MediaType, 'print') then
      Actual := kPrintDotsPerInch / kCssPixelsPerInch;
    if not HasValue then Exit(Actual <> 0);
    Query := Value.Number(FMediaValues);
    if Value.IsDotsPerCentimeter then
    begin
      { to two digits }
      Actual := Int(0.5 + 100 * Actual) / 100;
      Query := Int(0.5 + 100 * Query) / 100;
    end;
    Result := CompareNumbers(Actual, Query, Op);
  end;

  { a word such as print, with the value for a feature that has none }
  function Matches(Actual: TCSSValueID; WithoutValue: Boolean): Boolean;
  begin
    if HasValue then Result := Id = Actual else Result := WithoutValue;
  end;

  { For features that are either so or so. }
  function OneOrOther(Actual: Boolean; IfTrue, IfFalse: TCSSValueID): Boolean;
  begin
    if Actual then Result := Matches(IfTrue, True) else Result := Matches(IfFalse, False);
  end;

  { A finger is coarse and a mouse is fine. }
  function WordOfPointer(Pointer: TPointerKind): TCSSValueID;
  begin
    case Pointer of
      TPointerKind.kCoarse: Result := Kw.kCoarse;
      TPointerKind.kFine: Result := Kw.kFine;
    else
      Result := Kw.kNone;
    end;
  end;

  { There may be several, for example a mouse and a touch screen. }
  function EvalAnyPointer: Boolean;
  var Pointer: TPointerKind;
  begin
    if not HasValue then Exit(FMediaValues.Data.AvailablePointers * [TPointerKind.kCoarse, TPointerKind.kFine] <> []);
    for Pointer in FMediaValues.Data.AvailablePointers do
      if WordOfPointer(Pointer) = Id then Exit(True);
    Result := False;
  end;

var
  Width, Height: Double;
  IsPrint: Boolean;
begin
  HasValue := Value.IsValid;
  Id := Value.Id;
  Width := 0;
  Height := 0;
  FMediaValues.GetWidth(Width);
  FMediaValues.GetHeight(Height);
  IsPrint := EqualIgnoringAsciiCase(FMediaValues.Data.MediaType, 'print');
  case Feature of
    F.kWidth: Result := EvalLength(Width, Width <> 0);
    F.kHeight: Result := EvalLength(Height, Height <> 0);
    F.kInlineSize, F.kBlockSize:
      if (Feature = F.kInlineSize) = FMediaValues.IsHorizontal then Result := EvalLength(Width, Width <> 0)
      else
        Result := EvalLength(Height, Height <> 0);
    F.kDeviceWidth: Result := EvalLength(FMediaValues.Data.DeviceWidth, True);
    F.kDeviceHeight: Result := EvalLength(FMediaValues.Data.DeviceHeight, True);
    F.kAspectRatio: Result := EvalRatio(Width, Height);
    F.kDeviceAspectRatio: Result := EvalRatio(FMediaValues.Data.DeviceWidth, FMediaValues.Data.DeviceHeight);
    F.kOrientation:
      { a square one is portrait }
      if Width > Height then Result := Matches(Kw.kLandscape, True) else Result := Matches(Kw.kPortrait, True);
    F.kColor:
      Result := EvalInteger(FMediaValues.Data.ColorBitsPerComponent, FMediaValues.Data.ColorBitsPerComponent <> 0);
    F.kColorIndex: Result := EvalInteger(0, False);
    F.kMonochrome:
      Result := EvalInteger(FMediaValues.Data.MonochromeBitsPerComponent,
        FMediaValues.Data.MonochromeBitsPerComponent <> 0);
    F.kGrid: Result := HasValue and EvalInteger(0, False);
    F.kTransform3d: Result := EvalInteger(Ord(FMediaValues.Data.ThreeDEnabled), FMediaValues.Data.ThreeDEnabled);
    F.kHorizontalViewportSegments, F.kVerticalViewportSegments: Result := EvalInteger(1, True);
    F.kResolution, F.kDevicePixelRatio: Result := EvalResolution;
    F.kDisplayMode: Result := Matches(FMediaValues.Data.DisplayMode, True);
    F.kDynamicRange: Result := (Id = Kw.kStandard) or ((Id = Kw.kHigh) and FMediaValues.Data.SupportsHDR);
    F.kColorGamut:
      Result := not HasValue or (Id = Kw.kSRGB) or
        ((Id = Kw.kP3) and (FMediaValues.Data.ColorGamut >= TColorGamut.kP3)) or
        ((Id = Kw.kRec2020) and (FMediaValues.Data.ColorGamut = TColorGamut.kRec2020));
    F.kPointer:
      Result := Matches(WordOfPointer(FMediaValues.Data.PrimaryPointer), FMediaValues.Data.PrimaryPointer <>
        TPointerKind.kNone);
    F.kAnyPointer: Result := EvalAnyPointer;
    F.kHover: Result := OneOrOther(FMediaValues.Data.PrimaryHover, Kw.kHover, Kw.kNone);
    F.kAnyHover:
      if Id = Kw.kNone then Result := FMediaValues.Data.AnyWithoutHover else Result := FMediaValues.Data.AnyHover;
    F.kScan:
      Result := EqualIgnoringAsciiCase(FMediaValues.Data.MediaType, 'tv') and Matches(Kw.kProgressive, True);
    F.kPrefersColorScheme: Result := Matches(FMediaValues.Data.PreferredColorScheme, True);
    F.kPrefersContrast:
      Result := Matches(FMediaValues.Data.PreferredContrast, FMediaValues.Data.PreferredContrast <>
        Kw.kNoPreference);
    F.kPrefersReducedMotion:
      Result := OneOrOther(FMediaValues.Data.PrefersReducedMotion, Kw.kReduce, Kw.kNoPreference);
    F.kPrefersReducedTransparency:
      Result := OneOrOther(FMediaValues.Data.PrefersReducedTransparency, Kw.kReduce, Kw.kNoPreference);
    F.kForcedColors: Result := OneOrOther(FMediaValues.Data.ForcedColors, Kw.kActive, Kw.kNone);
    F.kDevicePosture: Result := Matches(Kw.kContinuous, True);
    F.kOverflowInline: Result := OneOrOther(not IsPrint, Kw.kScroll, Kw.kNone);
    F.kOverflowBlock: if IsPrint then Result := Matches(Kw.kPaged, True) else Result := Matches(Kw.kScroll, True);
    F.kUpdate: if IsPrint then Result := Matches(Kw.kNone, False)
      else
        Result := Matches(FMediaValues.Data.Update, True);
    F.kScripting: Result := Matches(FMediaValues.Data.Scripting, FMediaValues.Data.Scripting = Kw.kEnabled);
    F.kStuck, F.kSnapped, F.kScrollable, F.kScrolled: Result := FMediaValues.MatchesScrollState(Feature, Id);
    { of anchored(): the place that was given first is the one in use }
    F.kFallback: Result := Id = Kw.kNone;
  else
    Result := False;
  end;
end;

end.
