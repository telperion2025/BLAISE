{ blink.length - the lengths of style: so many pixels or percent, words such as
  auto, and calculations that wait for the size of the box around. After
  Chromium 150's third_party/blink/renderer/platform/geometry/length.h, .cc,
  calculation_value.h, .cc, calculation_expression_node.h, .cc,
  evaluation_input.h and color_channel_keyword.h.
  Copyright (C) 1999 Lars Knoll, (C) 2006-2008 Apple Inc., (C) 2011, 2020
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - These are one unit, as each needs the others.
  - A calculation is a field of TLength. In the original it is a number, for a
    table that counts how often each is used. So what has a TLength in it must
    call its Trace, like that of any other object.
  - What makes a length is called FromPixels and FromPercent. }
unit blink.length;

{$mode delphi}{$modeswitch nestedprocvars}{$H+}{$Q-}{$R-}{$scopedenums on}{$excessprecision off}

interface

uses blink.heap, blink.atomic_string, blink.layout_unit, blink.math_functions;

type
  { what a length can be }
  TLengthType = (
    kAuto, kPercent, kFixed, kMinContent, kMaxContent, kMinIntrinsic, kStretch, kFitContent, kCalculated, kFlex,
    { only for max-width, max-height and contain-intrinsic-size }
    kNone,
    { only for flex-basis }
    kContent,
    { only for the insets of what is drawn in gaps }
    kOverlapJoin);

  { a width cannot be below 0, but a margin can }
  TLengthValueRange = (kAll, kNonNegative);

  { the parts of a color, which a calculation within a color can name }
  TColorChannelKeyword = (kA, kB, kC, kG, kH, kL, kR, kS, kW, kX, kY, kZ, kAlpha);

  { most calculations come down to these two: calc(100% - 20px) }
  TPixelsAndPercent = record
    Pixels, Percent: Single;
    { whether the text had them at all, since 0% is not the same as no
      percentage }
    HasExplicitPixels, HasExplicitPercent: Boolean;
    class function Create(APixels: Single): TPixelsAndPercent; overload; static;
    class function Create(APixels, APercent: Single; AHasPixels, AHasPercent: Boolean): TPixelsAndPercent; overload;
      static;
    { percent and pixels are added apart from each other }
    class operator Add(const A, B: TPixelsAndPercent): TPixelsAndPercent;
    class operator Subtract(const A, B: TPixelsAndPercent): TPixelsAndPercent;
    class operator Multiply(const A: TPixelsAndPercent; Factor: Single): TPixelsAndPercent;
  end;

  TCalculationValue = class;

  TLength = record
  private
    { the number, of pixels or percent }
    FValue: Single;
    FType: TLengthType;
    FQuirk: Boolean;
    FCalculation: TCalculationValue;
    function GetFloatValue: Single;
    function BlendMixedTypes(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
    function BlendSameTypes(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
  public
    { not kCalculated }
    class function Create(AType: TLengthType): TLength; overload; static;
    class function Create(Value: Double; AType: TLengthType): TLength; overload; static;
    class function Create(Calculation: TCalculationValue): TLength; overload; static;
    class function FromPixels(Value: Double): TLength; static;
    class function FromPercent(Value: Double): TLength; static;
    class function FromFlex(Value: Double): TLength; static;
    class operator Equal(const A, B: TLength): Boolean;
    class operator NotEqual(const A, B: TLength): Boolean;
    procedure Trace(Visitor: TVisitor);

    { only for a length of that kind }
    function Pixels: Single;
    function Percent: Single;
    function Flex: Single;
    function GetPixelsAndPercent: TPixelsAndPercent;
    function GetCalculationValue: TCalculationValue;
    { a new one, if it is no calculation }
    function AsCalculationValue: TCalculationValue;

    function IsNone: Boolean; inline;
    function IsZero: Boolean;
    function IsAuto: Boolean; inline;
    function IsFixed: Boolean; inline;
    function IsCalculated: Boolean; inline;
    function IsMinContent: Boolean; inline;
    function IsMaxContent: Boolean; inline;
    function IsMinIntrinsic: Boolean; inline;
    function IsStretch: Boolean; inline;
    function IsFitContent: Boolean; inline;
    function IsPercent: Boolean; inline;
    function IsOverlapJoin: Boolean; inline;
    function IsFlex: Boolean; inline;
    { the size of the box around may matter }
    function MayHavePercentDependence: Boolean; inline;
    function CanConvertToCalculation: Boolean; inline;
    { these look into calculations too }
    function HasAuto: Boolean;
    function HasContentOrIntrinsic: Boolean;
    function HasAutoOrContentOrIntrinsic: Boolean;
    function HasPercent: Boolean;
    function HasPercentOrStretch: Boolean;
    function HasStretch: Boolean;
    function HasMinContent: Boolean;
    function HasMaxContent: Boolean;
    function HasFitContent: Boolean;
    function HasOnlyFixedAndPercent: Boolean;

    { what lies between From (0) and this one (1) }
    function Blend(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
    function SubtractFromOneHundredPercent: TLength;
    function Add(const Other: TLength): TLength;
    { the zoom of the page changes pixels, but no percentages }
    function Zoom(Factor: Double): TLength;
    function Multiplied(MaxValue: Single; Factor: Double): TLength;
    function ToString: UnicodeString;
    property LengthType: TLengthType read FType;
    { __qem, a margin that may go away in quirks mode }
    property Quirk: Boolean read FQuirk write FQuirk;
  end;
  PLength = ^TLength;

  { fit-content and stretch count as auto for some widths }
  TCalcSizeKeywordBehavior = (kAsSpecified, kAsAuto);
  TIntrinsicLengthEvaluator = function(const Length: TLength): TLayoutUnit is nested;

  { what a calculation needs to know besides the size around }
  TEvaluationInput = record
    { the size that calc-size() begins with }
    HasSizeKeywordBasis: Boolean;
    SizeKeywordBasis: Single;
    { finds out how large auto, min-content and others are for this box }
    IntrinsicEvaluator: TIntrinsicLengthEvaluator;
    CalcSizeKeywordBehavior: TCalcSizeKeywordBehavior;
    { without them all channels are 0 }
    HasColorChannels: Boolean;
    ColorChannels: array[TColorChannelKeyword] of Single;
  end;

  { A part of a calculation. It never changes }
  TCalculationExpressionNode = class(TGarbageCollected)
  protected
    { set once at the beginning, as these are asked very often }
    FHasContentOrIntrinsic, FHasAuto, FHasPercent, FHasStretch, FHasColorChannelKeyword: Boolean;
  public
    { 100% is MaxValue }
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; overload; virtual; abstract;
    { the same without anything else to be known }
    function Evaluate(MaxValue: Single): Single; overload;
    function EvaluatesToNumber: Boolean; virtual;
    { are they the same calculation? }
    function SameAs(Other: TCalculationExpressionNode): Boolean; virtual; abstract;
    function Zoom(Factor: Double): TCalculationExpressionNode; virtual;
    function HasAutoOrContentOrIntrinsicSize: Boolean;
    function HasPercentOrStretch: Boolean;
    function HasMinContent: Boolean; virtual;
    function HasMaxContent: Boolean; virtual;
    function HasFitContent: Boolean; virtual;
    property HasAuto: Boolean read FHasAuto;
    property HasContentOrIntrinsicSize: Boolean read FHasContentOrIntrinsic;
    property HasStretch: Boolean read FHasStretch;
    property HasPercent: Boolean read FHasPercent;
    property HasColorChannelKeyword: Boolean read FHasColorChannelKeyword;
  end;

  TCalculationExpressionNodes = array of TCalculationExpressionNode;

  { a number without a unit }
  TCalculationExpressionNumberNode = class(TCalculationExpressionNode)
  private
    FValue: Single;
  public
    constructor Create(AValue: Single);
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function EvaluatesToNumber: Boolean; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    property Value: Single read FValue;
  end;

  { a word that means something only to others }
  TCalculationExpressionIdentifierNode = class(TCalculationExpressionNode)
  private
    FIdentifier: TAtomicString;
  public
    constructor Create(const Identifier: TAtomicString);
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    property Value: TAtomicString read FIdentifier;
  end;

  TSizingKeyword = (
    kSize, kAny, kAuto, kContent, kMinContent, kWebkitMinContent, kMaxContent, kWebkitMaxContent, kFitContent,
    kWebkitFitContent, kStretch, kWebkitFillAvailable);

  { within calc-size() }
  TCalculationExpressionSizingKeywordNode = class(TCalculationExpressionNode)
  private
    FKeyword: TSizingKeyword;
  public
    constructor Create(Keyword: TSizingKeyword);
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    function HasMinContent: Boolean; override;
    function HasMaxContent: Boolean; override;
    function HasFitContent: Boolean; override;
    property Value: TSizingKeyword read FKeyword;
  end;

  { within a colour that is made from another }
  TCalculationExpressionColorChannelKeywordNode = class(TCalculationExpressionNode)
  private
    FChannel: TColorChannelKeyword;
  public
    constructor Create(Channel: TColorChannelKeyword);
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function EvaluatesToNumber: Boolean; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    property Value: TColorChannelKeyword read FChannel;
  end;

  TCalculationExpressionPixelsAndPercentNode = class(TCalculationExpressionNode)
  private
    FValue: TPixelsAndPercent;
  public
    constructor Create(const Value: TPixelsAndPercent);
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    function Zoom(Factor: Double): TCalculationExpressionNode; override;
    property Value: TPixelsAndPercent read FValue;
  end;

  { a function or an operator, with what it works on }
  TCalculationExpressionOperationNode = class(TCalculationExpressionNode)
  private
    FChildren: TCalculationExpressionNodes;
    FOperator: TCalculationOperator;
  public
    constructor Create(const Children: TCalculationExpressionNodes; Op: TCalculationOperator);
    { worked out already, if everything is known }
    class function CreateSimplified(const Children: TCalculationExpressionNodes;
      Op: TCalculationOperator): TCalculationExpressionNode; static;
    procedure Trace(Visitor: TVisitor); override;
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; override;
    function EvaluatesToNumber: Boolean; override;
    function SameAs(Other: TCalculationExpressionNode): Boolean; override;
    function Zoom(Factor: Double): TCalculationExpressionNode; override;
    function HasMinContent: Boolean; override;
    function HasMaxContent: Boolean; override;
    function HasFitContent: Boolean; override;
    property Children: TCalculationExpressionNodes read FChildren;
    property CalculationOperator: TCalculationOperator read FOperator;
  end;

  { pixels and percent, or a longer calculation. It never changes }
  TCalculationValue = class(TGarbageCollected)
  private
    FValue: TPixelsAndPercent;
    FExpression: TCalculationExpressionNode;
    FIsNonNegative: Boolean;
  public
    { CreateSimplified is the one to call }
    constructor CreateExpression(Expression: TCalculationExpressionNode; Range: TLengthValueRange);
    constructor Create(const Value: TPixelsAndPercent; Range: TLengthValueRange);
    class function CreateSimplified(Expression: TCalculationExpressionNode;
      Range: TLengthValueRange): TCalculationValue; static;
    procedure Trace(Visitor: TVisitor); override;
    function Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single; overload;
    function Evaluate(MaxValue: Single): Single; overload;
    { 0 instead of NaN }
    function NonNanEvaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
    function SameAs(Other: TCalculationValue): Boolean;
    function IsExpression: Boolean; inline;
    function ValueRange: TLengthValueRange;
    function HasAuto: Boolean;
    function HasContentOrIntrinsicSize: Boolean;
    function HasAutoOrContentOrIntrinsicSize: Boolean;
    function HasPercent: Boolean;
    function HasPercentOrStretch: Boolean;
    function HasStretch: Boolean;
    function HasMinContent: Boolean;
    function HasMaxContent: Boolean;
    function HasFitContent: Boolean;
    function HasOnlyFixedAndPercent: Boolean;
    { only if it is no expression }
    function GetPixelsAndPercent: TPixelsAndPercent;
    function GetOrCreateExpression: TCalculationExpressionNode;
    function Blend(From: TCalculationValue; Progress: Double; Range: TLengthValueRange): TCalculationValue;
    function SubtractFromOneHundredPercent: TCalculationValue;
    function Add(Other: TCalculationValue): TCalculationValue;
    function Zoom(Factor: Double): TCalculationValue;
    property IsNonNegative: Boolean read FIsNonNegative;
  end;

{ no basis, no evaluator, no channels }
function NoEvaluationInput: TEvaluationInput;

function BlendNumbers(From, Target: Double; Progress: Double): Double; inline;
function BlendFloats(From, Target: Single; Progress: Double): Single;

implementation

uses Math, blink.string_functions;

function NoEvaluationInput: TEvaluationInput;
begin
  { all False, 0 and nil }
  Result := Default(TEvaluationInput);
end;

function BlendNumbers(From, Target: Double; Progress: Double): Double;
begin
  Result := From + (Target - From) * Progress;
end;

function BlendFloats(From, Target: Single; Progress: Double): Single;
var Distance: Single;
begin
  { this way it is the same as C++ does it, to the last bit }
  Distance := Target - From;
  Result := From + Distance * Progress;
end;

{ TPixelsAndPercent }

class function TPixelsAndPercent.Create(APixels: Single): TPixelsAndPercent;
begin
  Result := Create(APixels, 0, True, False);
end;

class function TPixelsAndPercent.Create(APixels, APercent: Single; AHasPixels, AHasPercent: Boolean):
  TPixelsAndPercent;
begin
  Result.Pixels := APixels;
  Result.Percent := APercent;
  Result.HasExplicitPixels := AHasPixels;
  Result.HasExplicitPercent := AHasPercent;
end;

class operator TPixelsAndPercent.Add(const A, B: TPixelsAndPercent): TPixelsAndPercent;
begin
  { it has percent if one of them has }
  Result := Create(A.Pixels + B.Pixels, A.Percent + B.Percent, A.HasExplicitPixels or B.HasExplicitPixels,
    A.HasExplicitPercent or B.HasExplicitPercent);
end;

class operator TPixelsAndPercent.Subtract(const A, B: TPixelsAndPercent): TPixelsAndPercent;
begin
  Result := Create(A.Pixels - B.Pixels, A.Percent - B.Percent, A.HasExplicitPixels or B.HasExplicitPixels,
    A.HasExplicitPercent or B.HasExplicitPercent);
end;

class operator TPixelsAndPercent.Multiply(const A: TPixelsAndPercent; Factor: Single): TPixelsAndPercent;
begin
  Result := Create(A.Pixels * Factor, A.Percent * Factor, A.HasExplicitPixels, A.HasExplicitPercent);
end;

{ TLength }

class function TLength.Create(AType: TLengthType): TLength;
begin
  { those need a calculation with them }
  Assert(AType <> TLengthType.kCalculated);
  Result.FValue := 0;
  Result.FType := AType;
  Result.FQuirk := False;
  Result.FCalculation := nil;
end;

class function TLength.Create(Value: Double; AType: TLengthType): TLength;
begin
  Result := Create(AType);
  Result.FValue := ClampToFloat(Value);
end;

class function TLength.Create(Calculation: TCalculationValue): TLength;
begin
  Result.FValue := 0;
  Result.FType := TLengthType.kCalculated;
  Result.FQuirk := False;
  Result.FCalculation := Calculation;
end;

class function TLength.FromPixels(Value: Double): TLength;
begin
  Result := Create(Value, TLengthType.kFixed);
end;

class function TLength.FromPercent(Value: Double): TLength;
begin
  Result := Create(Value, TLengthType.kPercent);
end;

class function TLength.FromFlex(Value: Double): TLength;
begin
  Result := Create(Value, TLengthType.kFlex);
end;

class operator TLength.Equal(const A, B: TLength): Boolean;
begin
  if (A.FType <> B.FType) or (A.FQuirk <> B.FQuirk) then Result := False
  else if A.FType = TLengthType.kCalculated then
    { two calculations may be the same though they were made twice }
    Result := (A.FCalculation = B.FCalculation) or A.FCalculation.SameAs(B.FCalculation)
  else Result := A.FValue = B.FValue;
end;

class operator TLength.NotEqual(const A, B: TLength): Boolean;
begin
  Result := not (A = B);
end;

procedure TLength.Trace(Visitor: TVisitor);
begin
  { the collector must see it }
  Visitor.Trace(FCalculation);
end;

function TLength.GetFloatValue: Single;
begin
  { those two have no number }
  Assert(not IsNone and not IsCalculated);
  Result := FValue;
end;

function TLength.Pixels: Single;
begin
  Assert(FType = TLengthType.kFixed);
  Result := FValue;
end;

function TLength.Percent: Single;
begin
  Assert(FType = TLengthType.kPercent);
  Result := FValue;
end;

function TLength.Flex: Single;
begin
  Assert(FType = TLengthType.kFlex);
  Result := FValue;
end;

function TLength.GetPixelsAndPercent: TPixelsAndPercent;
begin
  case FType of
    TLengthType.kFixed: Result := TPixelsAndPercent.Create(FValue);
    { only percent, which is why 0 pixels do not count as given }
    TLengthType.kPercent: Result := TPixelsAndPercent.Create(0, FValue, False, True);
    else Result := GetCalculationValue.GetPixelsAndPercent;
  end;
end;

function TLength.GetCalculationValue: TCalculationValue;
begin
  Assert(IsCalculated);
  Result := FCalculation;
end;

function TLength.AsCalculationValue: TCalculationValue;
begin
  if IsCalculated then Result := FCalculation
  { nothing is lost by it }
  else Result := TCalculationValue.Create(GetPixelsAndPercent, TLengthValueRange.kAll);
end;

function TLength.IsNone: Boolean;
begin
  Result := FType = TLengthType.kNone;
end;

function TLength.IsZero: Boolean;
begin
  Assert(not IsNone);
  Result := not IsCalculated and (FValue = 0);
end;

function TLength.IsAuto: Boolean;
begin
  Result := FType = TLengthType.kAuto;
end;

function TLength.IsFixed: Boolean;
begin
  Result := FType = TLengthType.kFixed;
end;

function TLength.IsCalculated: Boolean;
begin
  Result := FType = TLengthType.kCalculated;
end;

function TLength.IsMinContent: Boolean;
begin
  Result := FType = TLengthType.kMinContent;
end;

function TLength.IsMaxContent: Boolean;
begin
  Result := FType = TLengthType.kMaxContent;
end;

function TLength.IsMinIntrinsic: Boolean;
begin
  Result := FType = TLengthType.kMinIntrinsic;
end;

function TLength.IsStretch: Boolean;
begin
  Result := FType = TLengthType.kStretch;
end;

function TLength.IsFitContent: Boolean;
begin
  Result := FType = TLengthType.kFitContent;
end;

function TLength.IsPercent: Boolean;
begin
  Result := FType = TLengthType.kPercent;
end;

function TLength.IsOverlapJoin: Boolean;
begin
  Result := FType = TLengthType.kOverlapJoin;
end;

function TLength.IsFlex: Boolean;
begin
  Result := FType = TLengthType.kFlex;
end;

function TLength.MayHavePercentDependence: Boolean;
begin
  Result := FType in [TLengthType.kPercent, TLengthType.kCalculated];
end;

function TLength.CanConvertToCalculation: Boolean;
begin
  Result := FType in [TLengthType.kFixed, TLengthType.kPercent, TLengthType.kCalculated];
end;

{ all of these ask the calculation, if there is one }
function TLength.HasAuto: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasAuto else Result := IsAuto;
end;

function TLength.HasContentOrIntrinsic: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasContentOrIntrinsicSize
  else
    Result := FType in [TLengthType.kMinContent, TLengthType.kMaxContent, TLengthType.kFitContent,
      TLengthType.kMinIntrinsic, TLengthType.kContent];
end;

function TLength.HasAutoOrContentOrIntrinsic: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasAutoOrContentOrIntrinsicSize
  else Result := IsAuto or HasContentOrIntrinsic;
end;

function TLength.HasPercent: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasPercent else Result := IsPercent;
end;

function TLength.HasPercentOrStretch: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasPercentOrStretch else Result := IsPercent or IsStretch;
end;

function TLength.HasStretch: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasStretch else Result := IsStretch;
end;

function TLength.HasMinContent: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasMinContent else Result := IsMinContent;
end;

function TLength.HasMaxContent: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasMaxContent else Result := IsMaxContent;
end;

function TLength.HasFitContent: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasFitContent else Result := IsFitContent;
end;

function TLength.HasOnlyFixedAndPercent: Boolean;
begin
  if IsCalculated then Result := FCalculation.HasOnlyFixedAndPercent else Result := IsFixed or IsPercent;
end;

function TLength.Blend(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
begin
  { a word such as auto cannot be blended }
  Assert(CanConvertToCalculation and From.CanConvertToCalculation);
  { at the ends there is nothing to calculate }
  if Progress = 0 then Result := From
  else if Progress = 1 then Result := Self
  else if From.IsCalculated or IsCalculated then Result := BlendMixedTypes(From, Progress, Range)
  { pixels and percent become a calculation }
  else if not From.IsZero and not IsZero and (From.FType <> FType) then
    Result := BlendMixedTypes(From, Progress, Range)
  { both 0, so nothing changes }
  else if From.IsZero and IsZero then Result := Self
  else Result := BlendSameTypes(From, Progress, Range);
end;

function TLength.BlendMixedTypes(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
begin
  Result := Create(AsCalculationValue.Blend(From.AsCalculationValue, Progress, Range));
end;

function TLength.BlendSameTypes(const From: TLength; Progress: Double; Range: TLengthValueRange): TLength;
var
  ResultType: TLengthType;
  Blended: Single;
begin
  { 0px takes the unit of the other one }
  if IsZero then ResultType := From.FType else ResultType := FType;
  Blended := BlendFloats(From.GetFloatValue, GetFloatValue, Progress);
  { an animation can overshoot }
  if (Range = TLengthValueRange.kNonNegative) and (Blended < 0) then Blended := 0;
  Result := Create(Blended, ResultType);
end;

function TLength.SubtractFromOneHundredPercent: TLength;
begin
  { for positions that count from the other side }
  if IsPercent then Result := FromPercent(Single(100.0) - FValue)
  else Result := Create(AsCalculationValue.SubtractFromOneHundredPercent);
end;

function TLength.Add(const Other: TLength): TLength;
begin
  Assert(CanConvertToCalculation);
  { the same unit: simply add }
  if IsFixed and Other.IsFixed or IsPercent and Other.IsPercent then Result := Create(FValue + Other.FValue, FType)
  else Result := Create(AsCalculationValue.Add(Other.AsCalculationValue));
end;

function TLength.Zoom(Factor: Double): TLength;
begin
  case FType of
    TLengthType.kFixed: Result := FromPixels(FValue * Factor);
    TLengthType.kCalculated: Result := Create(FCalculation.Zoom(Factor));
    else Result := Self;
  end;
end;

{ for text-size-adjust and the like: a calculation is worked out first }
function TLength.Multiplied(MaxValue: Single; Factor: Double): TLength;
begin
  if IsCalculated then Result := FromPixels(FCalculation.NonNanEvaluate(MaxValue, NoEvaluationInput))
  else Result := Self;
  Result.FValue := Result.FValue * Factor;
end;

function TLength.ToString: UnicodeString;
const
  Names: array[TLengthType] of UnicodeString = ('Auto', 'Percent', 'Fixed', 'MinContent', 'MaxContent',
    'MinIntrinsic', 'Stretch', 'FitContent', 'Calculated', 'Flex', 'None', 'Content', 'OverlapJoin');
begin
  Result := 'Length(' + Names[FType];
  if not IsCalculated then Result := Result + ', ' + NumberToText(FValue);
  if FQuirk then Result := Result + ', Quirk';
  Result := Result + ')';
end;

{ TCalculationExpressionNode }

function TCalculationExpressionNode.Evaluate(MaxValue: Single): Single;
begin
  Result := Evaluate(MaxValue, NoEvaluationInput);
end;

{ what a node is made of. Most have none of it }
function TCalculationExpressionNode.EvaluatesToNumber: Boolean;
begin
  Result := False;
end;

function TCalculationExpressionNode.Zoom(Factor: Double): TCalculationExpressionNode;
begin
  Result := Self;
end;

function TCalculationExpressionNode.HasAutoOrContentOrIntrinsicSize: Boolean;
begin
  Result := FHasAuto or FHasContentOrIntrinsic;
end;

{ stretch depends on the size around as percent do }
function TCalculationExpressionNode.HasPercentOrStretch: Boolean;
begin
  Result := FHasPercent or FHasStretch;
end;

function TCalculationExpressionNode.HasMinContent: Boolean;
begin
  Result := False;
end;

function TCalculationExpressionNode.HasMaxContent: Boolean;
begin
  Result := False;
end;

function TCalculationExpressionNode.HasFitContent: Boolean;
begin
  Result := False;
end;

{ TCalculationExpressionNumberNode }

constructor TCalculationExpressionNumberNode.Create(AValue: Single);
begin
  inherited Create;
  FValue := AValue;
end;

{ a number does not depend on anything }
function TCalculationExpressionNumberNode.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
begin
  Result := FValue;
end;

function TCalculationExpressionNumberNode.EvaluatesToNumber: Boolean;
begin
  Result := True;
end;

function TCalculationExpressionNumberNode.SameAs(Other: TCalculationExpressionNode): Boolean;
begin
  { 0 and -0 differ, since 1 / 0 does }
  Result := (Other is TCalculationExpressionNumberNode) and
    EqualsPreservingZeroSign(FValue, TCalculationExpressionNumberNode(Other).FValue);
end;

{ TCalculationExpressionIdentifierNode }

constructor TCalculationExpressionIdentifierNode.Create(const Identifier: TAtomicString);
begin
  inherited Create;
  FIdentifier := Identifier;
end;

function TCalculationExpressionIdentifierNode.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
begin
  { nobody asks for it }
  Result := 0;
end;

function TCalculationExpressionIdentifierNode.SameAs(Other: TCalculationExpressionNode): Boolean;
begin
  Result := (Other is TCalculationExpressionIdentifierNode) and
    (FIdentifier = TCalculationExpressionIdentifierNode(Other).FIdentifier);
end;

{ TCalculationExpressionSizingKeywordNode }

constructor TCalculationExpressionSizingKeywordNode.Create(Keyword: TSizingKeyword);
begin
  inherited Create;
  FKeyword := Keyword;
  case Keyword of
    { size and any say nothing about what the box contains }
    TSizingKeyword.kSize, TSizingKeyword.kAny: ;
    TSizingKeyword.kAuto: FHasAuto := True;
    TSizingKeyword.kStretch, TSizingKeyword.kWebkitFillAvailable: FHasStretch := True;
    else FHasContentOrIntrinsic := True;
  end;
end;

function TCalculationExpressionSizingKeywordNode.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
{ the kinds of lengths that the evaluator is asked for }
const
  Types: array[TSizingKeyword] of TLengthType = (TLengthType.kFixed, TLengthType.kFixed, TLengthType.kAuto,
    TLengthType.kContent, TLengthType.kMinContent, TLengthType.kMinContent, TLengthType.kMaxContent,
    TLengthType.kMaxContent, TLengthType.kFitContent, TLengthType.kFitContent, TLengthType.kStretch,
    TLengthType.kStretch);
var IntrinsicType: TLengthType;
begin
  if FKeyword = TSizingKeyword.kSize then
  begin
    Assert(Input.HasSizeKeywordBasis);
    { the first argument of calc-size, which was worked out before }
    Exit(Input.SizeKeywordBasis);
  end;
  { without an evaluator it is only asked whether percent matter }
  if (FKeyword = TSizingKeyword.kAny) or not Assigned(Input.IntrinsicEvaluator) then Exit(0);
  IntrinsicType := Types[FKeyword];
  { for some boxes these behave as auto }
  if (Input.CalcSizeKeywordBehavior = TCalcSizeKeywordBehavior.kAsAuto) and
    (IntrinsicType in [TLengthType.kContent, TLengthType.kFitContent, TLengthType.kStretch]) then
    IntrinsicType := TLengthType.kAuto;
  Result := Input.IntrinsicEvaluator(TLength.Create(IntrinsicType)).ToFloat;
end;

function TCalculationExpressionSizingKeywordNode.SameAs(Other: TCalculationExpressionNode): Boolean;
begin
  Result := (Other is TCalculationExpressionSizingKeywordNode) and
    (FKeyword = TCalculationExpressionSizingKeywordNode(Other).FKeyword);
end;

function TCalculationExpressionSizingKeywordNode.HasMinContent: Boolean;
begin
  Result := FKeyword in [TSizingKeyword.kMinContent, TSizingKeyword.kWebkitMinContent];
end;

function TCalculationExpressionSizingKeywordNode.HasMaxContent: Boolean;
begin
  Result := FKeyword in [TSizingKeyword.kMaxContent, TSizingKeyword.kWebkitMaxContent];
end;

function TCalculationExpressionSizingKeywordNode.HasFitContent: Boolean;
begin
  Result := FKeyword in [TSizingKeyword.kFitContent, TSizingKeyword.kWebkitFitContent];
end;

{ TCalculationExpressionColorChannelKeywordNode }

constructor TCalculationExpressionColorChannelKeywordNode.Create(Channel: TColorChannelKeyword);
begin
  inherited Create;
  FChannel := Channel;
  FHasColorChannelKeyword := True;
end;

function TCalculationExpressionColorChannelKeywordNode.Evaluate(MaxValue: Single;
  const Input: TEvaluationInput): Single;
begin
  { all channels were given by the one who makes the color }
  if Input.HasColorChannels then Result := Input.ColorChannels[FChannel] else Result := 0;
end;

function TCalculationExpressionColorChannelKeywordNode.EvaluatesToNumber: Boolean;
begin
  Result := True;
end;

function TCalculationExpressionColorChannelKeywordNode.SameAs(Other: TCalculationExpressionNode): Boolean;
begin
  Result := (Other is TCalculationExpressionColorChannelKeywordNode) and
    (FChannel = TCalculationExpressionColorChannelKeywordNode(Other).FChannel);
end;

{ TCalculationExpressionPixelsAndPercentNode }

constructor TCalculationExpressionPixelsAndPercentNode.Create(const Value: TPixelsAndPercent);
begin
  inherited Create;
  FValue := Value;
  FHasPercent := Value.HasExplicitPercent;
end;

function TCalculationExpressionPixelsAndPercentNode.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
begin
  { in this order, and with a Single at each step, so that it is rounded as in
    Chromium }
  Result := FValue.Percent / Single(100.0);
  Result := Result * MaxValue;
  Result := FValue.Pixels + Result;
end;

function TCalculationExpressionPixelsAndPercentNode.SameAs(Other: TCalculationExpressionNode): Boolean;
begin
  Result := (Other is TCalculationExpressionPixelsAndPercentNode) and
    EqualsPreservingZeroSign(FValue.Pixels, TCalculationExpressionPixelsAndPercentNode(Other).FValue.Pixels) and
    EqualsPreservingZeroSign(FValue.Percent, TCalculationExpressionPixelsAndPercentNode(Other).FValue.Percent);
end;

function TCalculationExpressionPixelsAndPercentNode.Zoom(Factor: Double): TCalculationExpressionNode;
begin
  Result := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(FValue.Pixels * Factor,
    { percent of a zoomed box are zoomed with it }
    FValue.Percent, FValue.HasExplicitPixels, FValue.HasExplicitPercent));
end;

{ TCalculationExpressionOperationNode }

constructor TCalculationExpressionOperationNode.Create(const Children: TCalculationExpressionNodes;
  Op: TCalculationOperator);
var Child: TCalculationExpressionNode;
begin
  inherited Create;
  FChildren := Children;
  FOperator := Op;
  if Op = TCalculationOperator.kCalcSize then
  begin
    { the calculation, which is the second, cannot have any of these }
    FHasContentOrIntrinsic := Children[0].FHasContentOrIntrinsic;
    FHasAuto := Children[0].FHasAuto;
    FHasPercent := Children[0].FHasPercent;
    FHasStretch := Children[0].FHasStretch;
  end
  else
    { what is in one of them is in all of it }
    for Child in Children do
    begin
      FHasPercent := FHasPercent or Child.FHasPercent;
      FHasColorChannelKeyword := FHasColorChannelKeyword or Child.FHasColorChannelKeyword;
    end;
end;

procedure TCalculationExpressionOperationNode.Trace(Visitor: TVisitor);
var Child: TCalculationExpressionNode;
begin
  inherited Trace(Visitor);
  for Child in FChildren do Visitor.Trace(Child);
end;

{ the values of the children }
type TOperands = array of Single;

{ the pixels of all, if none has percent }
function AllPixels(const Children: TCalculationExpressionNodes; out Pixels: TOperands): Boolean;
var
  Value: TPixelsAndPercent;
  I: SizeInt;
begin
  Pixels := nil;
  SetLength(Pixels, Length(Children));
  for I := 0 to High(Children) do
  begin
    if not (Children[I] is TCalculationExpressionPixelsAndPercentNode) then Exit(False);
    Value := TCalculationExpressionPixelsAndPercentNode(Children[I]).FValue;
    { a percentage is not known yet, so it cannot be worked out now }
    if Value.Percent <> 0 then Exit(False);
    Pixels[I] := Value.Pixels;
  end;
  Result := True;
end;

function LogOf(const A: TOperands): Single;
begin
  { with a base there are two }
  if Length(A) = 2 then Result := Single(StdLog2(A[0])) / Single(StdLog2(A[1])) else Result := StdLog(A[0]);
end;

function HypotOf(const A: TOperands): Single;
var Operand: Single;
{ step by step, for any number of them }
begin
  Result := 0;
  for Operand in A do Result := StdHypot(Result, Operand);
end;

{ where a value lies between two others, from 0 to 1 }
function ProgressOf(const A: TOperands): Single;
var Above, Below: Single;
begin
  Above := A[0] - A[1];
  Below := A[2] - A[1];
  Result := Above / Below;
  if Result < 0 then Result := 0
  else if Result > 1 then Result := 1;
end;

{ most calculations need no tree, since all parts are known when the style is
  read }
class function TCalculationExpressionOperationNode.CreateSimplified(const Children: TCalculationExpressionNodes;
  Op: TCalculationOperator): TCalculationExpressionNode;

  { the names of these say what they make or ask }
  function FromPixels(Value: Single): TCalculationExpressionNode;
  begin
    Result := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(Value));
  end;

  function FromNumber(Value: Single): TCalculationExpressionNode;
  begin
    Result := TCalculationExpressionNumberNode.Create(Value);
  end;

  function Both(I: SizeInt): TPixelsAndPercent;
  begin
    Result := TCalculationExpressionPixelsAndPercentNode(Children[I]).FValue;
  end;

  function IsBoth(I: SizeInt): Boolean;
  begin
    Result := Children[I] is TCalculationExpressionPixelsAndPercentNode;
  end;

  function IsNumber(I: SizeInt): Boolean;
  begin
    Result := Children[I] is TCalculationExpressionNumberNode;
  end;

  function Number(I: SizeInt): Single;
  begin
    Result := TCalculationExpressionNumberNode(Children[I]).FValue;
  end;

var
  Pixels: TOperands;
  Value: Single;
  I: SizeInt;
begin
  { only if all children are of the right kind. Otherwise it falls through to
    the tree at the end }
  case Op of
    TCalculationOperator.kAdd:
      if IsBoth(0) and IsBoth(1) then
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(Both(0) + Both(1)));
    TCalculationOperator.kSubtract:
      if IsBoth(0) and IsBoth(1) then
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(Both(0) - Both(1)));
    TCalculationOperator.kMultiply:
      { the number may come first or second }
      if IsNumber(0) and IsBoth(1) then
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(Both(1) * Number(0)))
      else if IsBoth(0) and IsNumber(1) then
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(Both(0) * Number(1)));
    TCalculationOperator.kInvert:
      { a division is a multiplication with this }
      if IsNumber(0) then Exit(FromNumber(1 / Double(Number(0))));
    TCalculationOperator.kMin, TCalculationOperator.kMax:
      if AllPixels(Children, Pixels) then
      begin
        { of all arguments }
        Value := Pixels[0];
        for I := 1 to High(Pixels) do
          if Op = TCalculationOperator.kMin then Value := StdMin(Value, Pixels[I])
          else Value := StdMax(Value, Pixels[I]);
        Exit(FromPixels(Value));
      end;
    TCalculationOperator.kClamp:
      { clamp(min, value, max): the lower limit wins }
      if AllPixels(Children, Pixels) then Exit(FromPixels(StdMax(Pixels[0], StdMin(Pixels[1], Pixels[2]))));
    TCalculationOperator.kRoundNearest..TCalculationOperator.kRem:
      if AllPixels(Children, Pixels) then
        Exit(FromPixels(EvaluateSteppedValueFunction(Op, Pixels[0], Pixels[1])));
    TCalculationOperator.kLog:
      if AllPixels(Children, Pixels) then Exit(FromPixels(LogOf(Pixels)));
    TCalculationOperator.kHypot:
      if AllPixels(Children, Pixels) then Exit(FromPixels(HypotOf(Pixels)));
    TCalculationOperator.kAbs:
      if AllPixels(Children, Pixels) then Exit(FromPixels(System.Abs(Pixels[0])));
    TCalculationOperator.kSign:
      if AllPixels(Children, Pixels) then Exit(FromNumber(EvaluateSignFunction(Pixels[0])));
    TCalculationOperator.kExp:
      if AllPixels(Children, Pixels) then Exit(FromNumber(Exp(Pixels[0])));
    TCalculationOperator.kSqrt:
      if AllPixels(Children, Pixels) then Exit(FromNumber(Sqrt(Pixels[0])));
    TCalculationOperator.kSin..TCalculationOperator.kAtan:
      if AllPixels(Children, Pixels) then Exit(FromNumber(EvaluateTrigonometricFunction(Op, Pixels[0])));
    TCalculationOperator.kProgress, TCalculationOperator.kMediaProgress, TCalculationOperator.kContainerProgress:
      if AllPixels(Children, Pixels) then Exit(FromNumber(ProgressOf(Pixels)));
    TCalculationOperator.kPow:
      if IsNumber(0) and IsNumber(1) then Exit(FromNumber(StdPow(Number(0), Number(1))));
    TCalculationOperator.kAtan2:
      if AllPixels(Children, Pixels) then
        Exit(FromPixels(EvaluateTrigonometricFunction(Op, Pixels[0], Pixels[1])));
  end;
  { not known yet: it stays an operation }
  Result := TCalculationExpressionOperationNode.Create(Children, Op);
end;

function TCalculationExpressionOperationNode.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
var
  Values: TOperands;
  WithSize: TEvaluationInput;
  I: SizeInt;
begin
  { calc-size(auto, size + 10px): first the basis, and then the calculation with
    it }
  if FOperator = TCalculationOperator.kCalcSize then
  begin
    WithSize := Input;
    WithSize.HasSizeKeywordBasis := True;
    WithSize.SizeKeywordBasis := FChildren[0].Evaluate(MaxValue, Input);
    { percent of a size that is not known are 0 here }
    if MaxValue = kIndefiniteSize.ToFloat then MaxValue := 0;
    Exit(FChildren[1].Evaluate(MaxValue, WithSize));
  end;

  { all others need the values of all their children first }
  Values := nil;
  SetLength(Values, Length(FChildren));
  { a value that depends on nothing comes out the same each time }
  for I := 0 to High(FChildren) do Values[I] := FChildren[I].Evaluate(MaxValue, Input);
  Result := Values[0];
  case FOperator of
    TCalculationOperator.kAdd: Result := Values[0] + Values[1];
    TCalculationOperator.kSubtract: Result := Values[0] - Values[1];
    TCalculationOperator.kMultiply: Result := Values[0] * Values[1];
    TCalculationOperator.kInvert: Result := 1 / Double(Values[0]);
    TCalculationOperator.kMin:
      for I := 1 to High(Values) do Result := StdMin(Result, Values[I]);
    TCalculationOperator.kMax:
      for I := 1 to High(Values) do Result := StdMax(Result, Values[I]);
    TCalculationOperator.kClamp: Result := StdMax(Values[0], StdMin(Values[1], Values[2]));
    TCalculationOperator.kRoundNearest..TCalculationOperator.kRem:
      Result := EvaluateSteppedValueFunction(FOperator, Values[0], Values[1]);
    TCalculationOperator.kLog: Result := LogOf(Values);
    TCalculationOperator.kHypot: Result := HypotOf(Values);
    TCalculationOperator.kAbs: Result := System.Abs(Values[0]);
    TCalculationOperator.kExp: Result := Exp(Values[0]);
    TCalculationOperator.kSqrt: Result := Sqrt(Values[0]);
    TCalculationOperator.kSign: Result := EvaluateSignFunction(Values[0]);
    TCalculationOperator.kProgress, TCalculationOperator.kMediaProgress, TCalculationOperator.kContainerProgress:
      Result := ProgressOf(Values);
    TCalculationOperator.kPow: Result := StdPow(Values[0], Values[1]);
    TCalculationOperator.kSin, TCalculationOperator.kCos, TCalculationOperator.kTan:
      begin
        { a number means radians, and an angle is in degrees already }
        if FChildren[0].EvaluatesToNumber then Values[0] := Rad2deg(Values[0]);
        Result := EvaluateTrigonometricFunction(FOperator, Values[0]);
      end;
    TCalculationOperator.kAsin, TCalculationOperator.kAcos, TCalculationOperator.kAtan:
      Result := EvaluateTrigonometricFunction(FOperator, Values[0]);
    TCalculationOperator.kAtan2: Result := EvaluateTrigonometricFunction(FOperator, Values[0], Values[1]);
    TCalculationOperator.kRandom:
      { with a step there is one argument more }
      if Length(Values) = 4 then Result := ComputeCSSRandomValue(Values[0], Values[1], Values[2], True, Values[3])
      else Result := ComputeCSSRandomValue(Values[0], Values[1], Values[2]);
  end;
end;

{ whether the result has no unit }
function TCalculationExpressionOperationNode.EvaluatesToNumber: Boolean;
begin
  case FOperator of
    TCalculationOperator.kLog, TCalculationOperator.kExp, TCalculationOperator.kSqrt, TCalculationOperator.kSign,
    TCalculationOperator.kPow, TCalculationOperator.kSin, TCalculationOperator.kCos, TCalculationOperator.kTan,
    TCalculationOperator.kProgress, TCalculationOperator.kMediaProgress, TCalculationOperator.kContainerProgress:
      Result := True;
    TCalculationOperator.kCalcSize, TCalculationOperator.kAsin, TCalculationOperator.kAcos,
    TCalculationOperator.kAtan, TCalculationOperator.kAtan2:
      Result := False;
    { a length times a number is a length }
    TCalculationOperator.kMultiply: Result := FChildren[0].EvaluatesToNumber and FChildren[1].EvaluatesToNumber;
    { the first says which random number it is }
    TCalculationOperator.kRandom: Result := FChildren[1].EvaluatesToNumber;
    else Result := FChildren[0].EvaluatesToNumber;
  end;
end;

function TCalculationExpressionOperationNode.SameAs(Other: TCalculationExpressionNode): Boolean;
var
  Theirs: TCalculationExpressionNodes;
  I: SizeInt;
begin
  if not (Other is TCalculationExpressionOperationNode) then Exit(False);
  Theirs := TCalculationExpressionOperationNode(Other).FChildren;
  if (FOperator <> TCalculationExpressionOperationNode(Other).FOperator) or (Length(FChildren) <> Length(Theirs)) then
    Exit(False);
  for I := 0 to High(FChildren) do
    if not FChildren[I].SameAs(Theirs[I]) then Exit(False);
  Result := True;
end;

{ the leaves are zoomed, and with them all of it }
function TCalculationExpressionOperationNode.Zoom(Factor: Double): TCalculationExpressionNode;
var
  Zoomed: TCalculationExpressionNodes;
  I: SizeInt;
begin
  Zoomed := nil;
  SetLength(Zoomed, Length(FChildren));
  for I := 0 to High(FChildren) do Zoomed[I] := FChildren[I].Zoom(Factor);
  Result := CreateSimplified(Zoomed, FOperator);
end;

function TCalculationExpressionOperationNode.HasMinContent: Boolean;
begin
  { only calc-size may have such words }
  Result := (FOperator = TCalculationOperator.kCalcSize) and FChildren[0].HasMinContent;
end;

function TCalculationExpressionOperationNode.HasMaxContent: Boolean;
begin
  Result := (FOperator = TCalculationOperator.kCalcSize) and FChildren[0].HasMaxContent;
end;

function TCalculationExpressionOperationNode.HasFitContent: Boolean;
begin
  Result := (FOperator = TCalculationOperator.kCalcSize) and FChildren[0].HasFitContent;
end;

{ TCalculationValue }

constructor TCalculationValue.Create(const Value: TPixelsAndPercent; Range: TLengthValueRange);
begin
  inherited Create;
  FValue := Value;
  FIsNonNegative := Range = TLengthValueRange.kNonNegative;
end;

constructor TCalculationValue.CreateExpression(Expression: TCalculationExpressionNode; Range: TLengthValueRange);
begin
  inherited Create;
  FExpression := Expression;
  FIsNonNegative := Range = TLengthValueRange.kNonNegative;
end;

class function TCalculationValue.CreateSimplified(Expression: TCalculationExpressionNode;
  Range: TLengthValueRange): TCalculationValue;
begin
  { only pixels and percent, so no tree is needed }
  if Expression is TCalculationExpressionPixelsAndPercentNode then
    Result := TCalculationValue.Create(TCalculationExpressionPixelsAndPercentNode(Expression).Value, Range)
  else Result := TCalculationValue.CreateExpression(Expression, Range);
end;

procedure TCalculationValue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FExpression);
end;

function TCalculationValue.Evaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
begin
  if FExpression <> nil then Result := FExpression.Evaluate(MaxValue, Input)
  else
  begin
    { the usual case, without a tree }
    Result := FValue.Percent / Single(100.0);
    Result := Result * MaxValue;
    Result := FValue.Pixels + Result;
  end;
  { never infinite }
  Result := ClampToFloat(Result);
  { only the result is limited, not what comes before it }
  if FIsNonNegative and (Result < 0) then Result := 0;
end;

function TCalculationValue.Evaluate(MaxValue: Single): Single;
begin
  Result := Evaluate(MaxValue, NoEvaluationInput);
end;

function TCalculationValue.NonNanEvaluate(MaxValue: Single; const Input: TEvaluationInput): Single;
begin
  Result := Evaluate(MaxValue, Input);
  { 0 / 0 must not get into the layout }
  if IsNan(Result) then Result := 0;
end;

function TCalculationValue.SameAs(Other: TCalculationValue): Boolean;
begin
  { both have either a tree or the two numbers }
  Result := EqualsPreservingZeroSign(FValue.Pixels, Other.FValue.Pixels) and
    EqualsPreservingZeroSign(FValue.Percent, Other.FValue.Percent) and (FIsNonNegative = Other.FIsNonNegative) and
    ((FExpression = Other.FExpression) or
      (FExpression <> nil) and (Other.FExpression <> nil) and FExpression.SameAs(Other.FExpression));
end;

function TCalculationValue.IsExpression: Boolean;
begin
  Result := FExpression <> nil;
end;

function TCalculationValue.ValueRange: TLengthValueRange;
begin
  if FIsNonNegative then Result := TLengthValueRange.kNonNegative else Result := TLengthValueRange.kAll;
end;

function TCalculationValue.HasAuto: Boolean;
begin
  Result := IsExpression and FExpression.HasAuto;
end;

function TCalculationValue.HasContentOrIntrinsicSize: Boolean;
begin
  Result := IsExpression and FExpression.HasContentOrIntrinsicSize;
end;

function TCalculationValue.HasAutoOrContentOrIntrinsicSize: Boolean;
begin
  Result := IsExpression and FExpression.HasAutoOrContentOrIntrinsicSize;
end;

function TCalculationValue.HasPercent: Boolean;
begin
  if IsExpression then Result := FExpression.HasPercent else Result := FValue.HasExplicitPercent;
end;

function TCalculationValue.HasPercentOrStretch: Boolean;
begin
  if IsExpression then Result := FExpression.HasPercentOrStretch else Result := FValue.HasExplicitPercent;
end;

function TCalculationValue.HasStretch: Boolean;
begin
  Result := IsExpression and FExpression.HasStretch;
end;

function TCalculationValue.HasMinContent: Boolean;
begin
  Result := IsExpression and FExpression.HasMinContent;
end;

function TCalculationValue.HasMaxContent: Boolean;
begin
  Result := IsExpression and FExpression.HasMaxContent;
end;

function TCalculationValue.HasFitContent: Boolean;
begin
  Result := IsExpression and FExpression.HasFitContent;
end;

function TCalculationValue.HasOnlyFixedAndPercent: Boolean;
begin
  { no words in it }
  Result := not IsExpression or not (FExpression.HasAutoOrContentOrIntrinsicSize or FExpression.HasStretch);
end;

function TCalculationValue.GetPixelsAndPercent: TPixelsAndPercent;
begin
  Assert(not IsExpression);
  Result := FValue;
end;

function TCalculationValue.GetOrCreateExpression: TCalculationExpressionNode;
begin
  { for calculations with others, a leaf is made of the two numbers }
  if IsExpression then Result := FExpression
  else Result := TCalculationExpressionPixelsAndPercentNode.Create(FValue);
end;

function TCalculationValue.Blend(From: TCalculationValue; Progress: Double; Range: TLengthValueRange):
  TCalculationValue;

  { a part of the way from one to the other }
  function Part(Value: TCalculationValue; Factor: Double): TCalculationExpressionNode;
  begin
    Result := TCalculationExpressionOperationNode.CreateSimplified([Value.GetOrCreateExpression,
      TCalculationExpressionNumberNode.Create(Factor)], TCalculationOperator.kMultiply);
  end;

var A, B: TPixelsAndPercent;
begin
  { both are simple, so the numbers are blended }
  if not IsExpression and not From.IsExpression then
  begin
    A := From.FValue;
    B := FValue;
    Exit(TCalculationValue.Create(TPixelsAndPercent.Create(BlendFloats(A.Pixels, B.Pixels, Progress),
      BlendFloats(A.Percent, B.Percent, Progress), A.HasExplicitPixels or B.HasExplicitPixels,
      A.HasExplicitPercent or B.HasExplicitPercent), Range));
  end;
  { from * (1 - p) + to * p }
  Result := CreateSimplified(TCalculationExpressionOperationNode.CreateSimplified(
    [Part(From, 1 - Progress), Part(Self, Progress)], TCalculationOperator.kAdd), Range);
end;

function TCalculationValue.SubtractFromOneHundredPercent: TCalculationValue;
begin
  if not IsExpression then
    { the pixels change their sign, and the percentage is what is left }
    Exit(TCalculationValue.Create(TPixelsAndPercent.Create(-FValue.Pixels, Single(100.0) - FValue.Percent,
      FValue.HasExplicitPixels, True), TLengthValueRange.kAll));
  Result := CreateSimplified(TCalculationExpressionOperationNode.CreateSimplified(
    [TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(0, 100, False, True)), FExpression],
    TCalculationOperator.kSubtract), TLengthValueRange.kAll);
end;

function TCalculationValue.Add(Other: TCalculationValue): TCalculationValue;
begin
  Result := CreateSimplified(TCalculationExpressionOperationNode.CreateSimplified(
    [GetOrCreateExpression, Other.GetOrCreateExpression], TCalculationOperator.kAdd), TLengthValueRange.kAll);
end;

function TCalculationValue.Zoom(Factor: Double): TCalculationValue;
begin
  if IsExpression then Result := CreateSimplified(FExpression.Zoom(Factor), ValueRange)
  else
    Result := TCalculationValue.Create(TPixelsAndPercent.Create(FValue.Pixels * Factor, FValue.Percent,
      FValue.HasExplicitPixels, FValue.HasExplicitPercent), ValueRange);
end;

end.
