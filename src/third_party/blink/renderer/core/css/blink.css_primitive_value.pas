{ blink.css_primitive_value - numbers, lengths, angles and the like in a style
  sheet, and what calc(), min(), round() and their kind make of them. After
  Chromium 150's third_party/blink/renderer/core/css/css_primitive_value.h, .cc,
  css_numeric_literal_value.h, .cc, css_math_function_value.h, .cc,
  css_math_expression_node.h, .cc and css_math_operator.h, .cc.
  (C) 1999-2003 Lars Knoll, (C) 2004-2012 Apple Inc., Copyright (C) 2011, 2012
  Google Inc., Copyright 2018, 2020 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt, and BSD licence,
  see LICENSE.

  What is different here:
  - A calculation has the operators of TCalculationOperator, the same as when it
    is worked out for a box.
  - Where the original has a value or none (std::optional), a function here
    answers whether there is one and gives it in Value.
  - anchor() and anchor-size() are still to come, and so is what animations need:
    CSSLengthArray, arithmetic between values, and that with calc-size().
  - random(), media-progress() and container-progress() are experiments in
    Chromium 150, and are left out.
  - A calculation with pow() or atan2() can be made from the one for a box; the
    original stops the program there.

  The reading of calculations is in blink.css_math_expression_node_parser. }
unit blink.css_primitive_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses
  blink.heap, blink.css_unit_type, blink.css_value_keywords, blink.math_functions, blink.length,
  blink.css_length_resolver, blink.css_value;

const
  { how many calculations may be within each other }
  kMaxExpressionDepth = 100;

type
  { which numbers a property takes }
  TCSSValueRange = (kAll, kNonNegative, kInteger, kNonNegativeInteger, kPositiveInteger);

  TCSSUnitTypes = set of TUnitType;

  { what a calculation comes to }
  TCalculationResultCategory = (
    kCalcNumber, kCalcLength, kCalcPercent,
    { a length that is not known before the layout, as there are percentages in it. sign(1% - 1px) is one too }
    kCalcLengthFunction,
    { on the way to something else, as 1px * 1px }
    kCalcIntermediate,
    kCalcAngle, kCalcTime, kCalcFrequency, kCalcResolution, kCalcIdent,
    { an angle with percentages }
    kCalcPercentAngle,
    kCalcOther);
  TCalculationResultCategories = set of TCalculationResultCategory;

  TCSSNumericLiteralValue = class;

  TCSSMathExpressionNode = class;

  TCSSPrimitiveValue = class(TCSSValue)
  protected
    { the lengths of the original, before they are clamped }
    function ComputeLengthDouble(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    function DegreesOf(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    function SecondsOf(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    function DotsPerPixelOf(Resolver: TCSSLengthResolver): Double; virtual; abstract;
  public
    { what becomes a TCSSNumericLiteralValue or a TCSSMathFunctionValue }
    class function CreateFromLength(const Length: TLength; Zoom: Single): TCSSPrimitiveValue; static;
    function ToMathExpressionNode: TCSSMathExpressionNode;
    { Value less this one, worked out if that is possible }
    function SubtractFrom(Value: Double; UnitType: TUnitType): TCSSPrimitiveValue;
    function MultipliedBy(Number: Double): TCSSPrimitiveValue;

    function IsNumber: Boolean; virtual; abstract;
    { calc() may come to a number where one without a fraction is needed }
    function IsInteger: Boolean; virtual; abstract;
    { with nothing in it that depends on the layout }
    function IsLength: Boolean; virtual; abstract;
    function IsPx: Boolean; virtual; abstract;
    function IsPercentage: Boolean; virtual; abstract;
    function IsAngle: Boolean; virtual; abstract;
    function IsTime: Boolean; virtual; abstract;
    function IsResolution: Boolean; virtual; abstract;
    function IsFlex: Boolean; virtual; abstract;
    function IsCalculated: Boolean;
    { a percentage, or a calculation with one }
    function HasPercentage: Boolean; virtual; abstract;
    function InvolvesLayout: Boolean; virtual; abstract;
    function IsResolvableLength: Boolean;
    function IsResolvableBeforeLayout: Boolean; virtual; abstract;
    { does it not depend on other properties of the element? }
    function IsComputationallyIndependent: Boolean; virtual; abstract;
    function IsElementDependent: Boolean; virtual; abstract;
    { the units of lengths in it; kPixels stands for all that have a fixed length }
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); virtual; abstract;
    function HasContainerRelativeUnits: Boolean;

    function ComputeDegrees(Resolver: TCSSLengthResolver): Double;
    function ComputeSeconds(Resolver: TCSSLengthResolver): Double;
    function ComputeDotsPerPixel(Resolver: TCSSLengthResolver): Double;
    { in pixels, with zoom }
    function ComputeLength(Resolver: TCSSLengthResolver): Double;
    { nearly a whole number is one; 0 if it is outside of Lowest and Highest }
    function ComputeLengthAsInteger(Resolver: TCSSLengthResolver; Lowest: Int64 = Low(LongInt);
      Highest: Int64 = High(LongInt)): LongInt;
    function ConvertToLength(Resolver: TCSSLengthResolver): TLength; virtual; abstract;
    function ComputeInteger(Resolver: TCSSLengthResolver): LongInt; virtual; abstract;
    { 0.5 for 50% too }
    function ComputeNumber(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    { 50 for 50% }
    function ComputePercentage(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    { only for what is resolvable before layout }
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    { True if it can be known without an element }
    function GetValueIfKnown(out Value: Double): Boolean; virtual; abstract;
  end;

  { such as 12px }
  TCSSNumericLiteralValue = class(TCSSPrimitiveValue)
  private
    FNumber: Double;
    FUnit: TUnitType;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
    function ComputeLengthDouble(Resolver: TCSSLengthResolver): Double; override;
    function DegreesOf(Resolver: TCSSLengthResolver): Double; override;
    function SecondsOf(Resolver: TCSSLengthResolver): Double; override;
    function DotsPerPixelOf(Resolver: TCSSLengthResolver): Double; override;
  public
    { small whole numbers, pixels and percentages are the same object each time }
    class function Create(Number: Double; UnitType: TUnitType): TCSSNumericLiteralValue; static;
    constructor CreateNew(Number: Double; UnitType: TUnitType);
    function CssText: UnicodeString; override;
    function IsNumber: Boolean; override;
    function IsInteger: Boolean; override;
    function IsLength: Boolean; override;
    function IsPx: Boolean; override;
    function IsPercentage: Boolean; override;
    function IsAngle: Boolean; override;
    function IsTime: Boolean; override;
    function IsResolution: Boolean; override;
    function IsFlex: Boolean; override;
    function HasPercentage: Boolean; override;
    function InvolvesLayout: Boolean; override;
    function IsResolvableBeforeLayout: Boolean; override;
    function IsComputationallyIndependent: Boolean; override;
    function IsElementDependent: Boolean; override;
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); override;
    function ConvertToLength(Resolver: TCSSLengthResolver): TLength; override;
    function ComputeInteger(Resolver: TCSSLengthResolver): LongInt; override;
    function ComputeNumber(Resolver: TCSSLengthResolver): Double; override;
    function ComputePercentage(Resolver: TCSSLengthResolver): Double; override;
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver): Double; override;
    function GetValueIfKnown(out Value: Double): Boolean; override;
    { it is a length that depends on a font }
    function IsFontRelativeLength: Boolean;
    function CreateCanonicalUnitValue: TCSSNumericLiteralValue;
    property DoubleValue: Double read FNumber;
    property UnitType: TUnitType read FUnit;
  end;

  { a unit to its power for each kind, as 2 for that of px * px
    https://drafts.css-houdini.org/css-typed-om-1/#numeric-typing }
  TCSSMathType = record
  private type
    { kPercent is the last one }
    TBaseType = (kLength, kAngle, kTime, kFrequency, kResolution, kPercent);
  private
    FIsValid, FHasHint: Boolean;
    FHint: TBaseType;
    FPowers: array[TBaseType] of ShortInt;
    procedure ApplyHint(Hint: TBaseType);
    { gives the hint of each to the other. False if both have one that differ }
    class function ShareHints(var A, B: TCSSMathType): Boolean; static;
    function HasOtherThanPercent: Boolean;
  public
    class function Create(Category: TCalculationResultCategory): TCSSMathType; static;
    class function InvalidType: TCSSMathType; static;
    function Category: TCalculationResultCategory;
    function IsIntermediateResult: Boolean;
    class operator Equal(const A, B: TCSSMathType): Boolean;
    class operator Add(const A, B: TCSSMathType): TCSSMathType;
    class operator Multiply(const A, B: TCSSMathType): TCSSMathType;
    class operator Divide(const A, B: TCSSMathType): TCSSMathType;
    class operator Negative(const A: TCSSMathType): TCSSMathType;
    property IsValid: Boolean read FIsValid;
  end;

  { a part of a calculation. Only IsNestedCalc changes after it is made }
  TCSSMathExpressionNode = class(TGarbageCollected)
  private
    FCategory: TCalculationResultCategory;
    FIsNestedCalc: Boolean;
  protected
    function Equals_(Other: TCSSMathExpressionNode): Boolean; virtual; abstract;
  public
    class function Create(Calculation: TCalculationValue): TCSSMathExpressionNode; overload; static;
    class function Create(const Value: TPixelsAndPercent): TCSSMathExpressionNode; overload; static;
    class function Create(Node: TCalculationExpressionNode): TCSSMathExpressionNode; overload; static;
    constructor CreateNode(Category: TCalculationResultCategory);
    class function Same(A, B: TCSSMathExpressionNode): Boolean; static;
    function SameAs(Other: TCSSMathExpressionNode): Boolean;
    function Copy: TCSSMathExpressionNode; virtual; abstract;
    { it needs no calc() around it }
    function IsMathFunction: Boolean; virtual;
    function IsCalcSize: Boolean; virtual;
    { its number as it is written; 0 if there would be units to convert }
    function DoubleValue: Double; virtual;
    { True if there is one: in pixels, degrees and so on, or a percentage. Without Resolver it is only for what
      does not depend on an element }
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver; out Value: Double): Boolean; virtual;
    { the same, for what surely has a value }
    function ComputeDouble(Resolver: TCSSLengthResolver): Double; virtual; abstract;
    { for layout }
    function ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode; virtual; abstract;
    { False if it is not as simple as that }
    function ToPixelsAndPercent(Resolver: TCSSLengthResolver; out Value: TPixelsAndPercent): Boolean; virtual;
    function ToCalcValue(Resolver: TCSSLengthResolver; Range: TLengthValueRange;
      AllowsNegativePercentageReference: Boolean): TCalculationValue;
    { as in a style sheet, with ( and ) around sums and products }
    function CssText: UnicodeString; virtual; abstract;
    function IsComputationallyIndependent: Boolean; virtual;
    function IsElementDependent: Boolean; virtual;
    function MayHaveRelativeUnit: Boolean; virtual;
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); virtual;
    { is what comes out one? }
    function HasPercentage: Boolean; virtual;
    { is there any in it, or something else that the layout decides? }
    function InvolvesLayout: Boolean; virtual;
    { kUnknown if there are units to convert }
    function ResolvedUnitType: TUnitType; virtual; abstract;
    { with kNumber for kInteger }
    function ResolvedUnitTypeForSimplification: TUnitType;
    { 50% becomes 0.5 }
    function ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode; virtual;
    property Category: TCalculationResultCategory read FCategory;
    { it was in parentheses }
    property IsNestedCalc: Boolean read FIsNestedCalc write FIsNestedCalc;
  end;

  TCSSMathExpressionNodes = array of TCSSMathExpressionNode;

  TCSSMathExpressionNumericLiteral = class(TCSSMathExpressionNode)
  private
    FValue: TCSSNumericLiteralValue;
  protected
    function Equals_(Other: TCSSMathExpressionNode): Boolean; override;
  public
    constructor Create(Value: TCSSNumericLiteralValue); overload;
    constructor Create(Number: Double; UnitType: TUnitType); overload;
    procedure Trace(Visitor: TVisitor); override;
    function Copy: TCSSMathExpressionNode; override;
    function DoubleValue: Double; override;
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver; out Value: Double): Boolean; override;
    function ComputeDouble(Resolver: TCSSLengthResolver): Double; override;
    function ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode; override;
    function ToPixelsAndPercent(Resolver: TCSSLengthResolver; out Value: TPixelsAndPercent): Boolean; override;
    function CssText: UnicodeString; override;
    function IsComputationallyIndependent: Boolean; override;
    function MayHaveRelativeUnit: Boolean; override;
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); override;
    function ResolvedUnitType: TUnitType; override;
    function ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode; override;
    property Value: TCSSNumericLiteralValue read FValue;
  end;

  TKeywordLiteralContext = (kCalcSize, kColorChannel, kClamp);

  { a word in a calculation: size in calc-size(), none in clamp(), or the channel of a colour }
  TCSSMathExpressionKeywordLiteral = class(TCSSMathExpressionNode)
  private
    FKeyword: TCSSValueID;
    FContext: TKeywordLiteralContext;
  protected
    function Equals_(Other: TCSSMathExpressionNode): Boolean; override;
  public
    constructor Create(Keyword: TCSSValueID; Context: TKeywordLiteralContext);
    function Copy: TCSSMathExpressionNode; override;
    function ComputeDouble(Resolver: TCSSLengthResolver): Double; override;
    function ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode; override;
    function CssText: UnicodeString; override;
    function ResolvedUnitType: TUnitType; override;
    property Value: TCSSValueID read FKeyword;
    property Context: TKeywordLiteralContext read FContext;
  end;

  { sibling-index() and sibling-count() }
  TCSSMathExpressionSiblingFunction = class(TCSSMathExpressionNode)
  private
    FFunction: TCSSValueID;
  protected
    function Equals_(Other: TCSSMathExpressionNode): Boolean; override;
  public
    constructor Create(FunctionID: TCSSValueID);
    function Copy: TCSSMathExpressionNode; override;
    function IsMathFunction: Boolean; override;
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver; out Value: Double): Boolean; override;
    function ComputeDouble(Resolver: TCSSLengthResolver): Double; override;
    function ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode; override;
    function CssText: UnicodeString; override;
    function IsComputationallyIndependent: Boolean; override;
    function IsElementDependent: Boolean; override;
    function ResolvedUnitType: TUnitType; override;
  end;

  { These answer nil if the types of the operands do not fit }
  TCSSMathExpressionOperation = class(TCSSMathExpressionNode)
  private
    FOperands: TCSSMathExpressionNodes;
    FOperator: TCalculationOperator;
    FType: TCSSMathType;
    FHasNestedIntermediateResult: Boolean;
    function AllOperandsAreNumeric: Boolean;
    function SumOrProductText: UnicodeString;
  protected
    function Equals_(Other: TCSSMathExpressionNode): Boolean; override;
  public
    { without a look at the operands: what follows is for all others }
    constructor CreateNew(Category: TCalculationResultCategory; const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator; const AType: TCSSMathType); overload;
    constructor CreateNew(Category: TCalculationResultCategory; const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator); overload;
    { kAdd, kSubtract, kMultiply or kDivide }
    class function CreateArithmeticOperation(Left, Right: TCSSMathExpressionNode;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { and works out what can be }
    class function CreateArithmeticOperationSimplified(Left, Right: TCSSMathExpressionNode;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { kMin, kMax or kClamp }
    class function CreateComparisonFunction(const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { kSin to kAtan2 }
    class function CreateTrigonometricFunction(const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { kRoundNearest to kRem; two operands }
    class function CreateSteppedValueFunction(const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { kPow, kSqrt, kHypot, kLog or kExp }
    class function CreateExponentialFunction(const Operands: TCSSMathExpressionNodes;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { kAbs or kSign }
    class function CreateSignRelatedFunction(Operand: TCSSMathExpressionNode;
      Op: TCalculationOperator): TCSSMathExpressionNode; static;
    { progress(), with three operands }
    class function CreateProgressFunction(const Operands: TCSSMathExpressionNodes): TCSSMathExpressionNode; static;
    class function CreateInvertFunction(Operand: TCSSMathExpressionNode): TCSSMathExpressionNode; static;
    class function CreateCalcSizeOperation(Basis, Calculation: TCSSMathExpressionNode): TCSSMathExpressionNode;
      static;
    { NaN if any operand is }
    class function EvaluateOperator(const Values: array of Double; Op: TCalculationOperator): Double; static;
    procedure Trace(Visitor: TVisitor); override;
    function Copy: TCSSMathExpressionNode; override;
    function IsAddOrSubtract: Boolean;
    function IsMultiply: Boolean;
    function IsInvert: Boolean;
    function IsArithmeticOperation: Boolean;
    function IsMathFunction: Boolean; override;
    function IsCalcSize: Boolean; override;
    function DoubleValue: Double; override;
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver; out Value: Double): Boolean; override;
    function ComputeDouble(Resolver: TCSSLengthResolver): Double; override;
    function ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode; override;
    function ToPixelsAndPercent(Resolver: TCSSLengthResolver; out Value: TPixelsAndPercent): Boolean; override;
    function CssText: UnicodeString; override;
    function IsComputationallyIndependent: Boolean; override;
    function IsElementDependent: Boolean; override;
    function MayHaveRelativeUnit: Boolean; override;
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); override;
    function HasPercentage: Boolean; override;
    function InvolvesLayout: Boolean; override;
    function ResolvedUnitType: TUnitType; override;
    function ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode; override;
    property Operands: TCSSMathExpressionNodes read FOperands;
    property OperatorType: TCalculationOperator read FOperator;
    property MathType: TCSSMathType read FType;
    { 1px * 1px is somewhere in it, so it stays as it is }
    property HasNestedIntermediateResult: Boolean read FHasNestedIntermediateResult;
  end;

  { such as calc(1em + 2px) or min(1em, 5%) }
  TCSSMathFunctionValue = class(TCSSPrimitiveValue)
  private
    FExpression: TCSSMathExpressionNode;
    FRange: TCSSValueRange;
    FAllowsNegativePercentageReference: Boolean;
    function ClampToPermittedRange(Value: Double): Double;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
    function ComputeLengthDouble(Resolver: TCSSLengthResolver): Double; override;
    function DegreesOf(Resolver: TCSSLengthResolver): Double; override;
    function SecondsOf(Resolver: TCSSLengthResolver): Double; override;
    function DotsPerPixelOf(Resolver: TCSSLengthResolver): Double; override;
  public
    { nil for no expression }
    class function Create(Expression: TCSSMathExpressionNode; Range: TCSSValueRange): TCSSMathFunctionValue; overload;
      static;
    { a calculated one }
    class function Create(const Length: TLength; Zoom: Single): TCSSMathFunctionValue; overload; static;
    constructor CreateNew(Expression: TCSSMathExpressionNode; Range: TCSSValueRange);
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString; override;
    function Category: TCalculationResultCategory;
    function MayHaveRelativeUnit: Boolean;
    function IsNumber: Boolean; override;
    function IsInteger: Boolean; override;
    function IsLength: Boolean; override;
    function IsPx: Boolean; override;
    function IsPercentage: Boolean; override;
    function IsAngle: Boolean; override;
    function IsTime: Boolean; override;
    function IsResolution: Boolean; override;
    function IsFlex: Boolean; override;
    function HasPercentage: Boolean; override;
    function InvolvesLayout: Boolean; override;
    function IsResolvableBeforeLayout: Boolean; override;
    function IsComputationallyIndependent: Boolean; override;
    function IsElementDependent: Boolean; override;
    procedure AccumulateLengthUnitTypes(var Types: TCSSUnitTypes); override;
    function ToCalcValue(Resolver: TCSSLengthResolver): TCalculationValue;
    function ConvertToLength(Resolver: TCSSLengthResolver): TLength; override;
    function ComputeInteger(Resolver: TCSSLengthResolver): LongInt; override;
    function ComputeNumber(Resolver: TCSSLengthResolver): Double; override;
    function ComputePercentage(Resolver: TCSSLengthResolver): Double; override;
    function ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver): Double; override;
    function GetValueIfKnown(out Value: Double): Boolean; override;
    property ExpressionNode: TCSSMathExpressionNode read FExpression;
    property PermittedValueRange: TCSSValueRange read FRange;
    { for background-position, where 100% may be less than 0. Then min(10%, 20%) is not known before }
    property AllowsNegativePercentageReference: Boolean read FAllowsNegativePercentageReference
      write FAllowsNegativePercentageReference;
  end;

function ConversionToLengthValueRange(Range: TCSSValueRange): TLengthValueRange;
function ValueRangeForLengthValueRange(Range: TLengthValueRange): TCSSValueRange;
function CanonicalUnit(UnitType: TUnitType): TUnitType;
{ kCalcOther if it cannot be in a calculation }
function UnitCategory(UnitType: TUnitType): TCalculationResultCategory;
{ a + b * c becomes as short as it can be }
function MaybeSimplifySumOrProduct(Node: TCSSMathExpressionNode; IsProduct: Boolean): TCSSMathExpressionNode;
{ the word for a channel of a colour }
function ColorChannelKeywordToCSSValueID(Keyword: TColorChannelKeyword): TCSSValueID;
{ is it the none of clamp()? }
function IsClampKeywordLiteral(Node: TCSSMathExpressionNode): Boolean;

implementation

uses Math, base.strings.string_number_conversions, blink.string_functions;

type
  TNodes = TCSSMathExpressionNodes;
  TNumeric = TCSSMathExpressionNumericLiteral;
  TOperation = TCSSMathExpressionOperation;

const
  { of these, only the ones with the same unit are added up }
  kUnitsWithoutDoubleValue = [TUnitType.kUnknown, TUnitType.kViewportInlineSize, TUnitType.kViewportBlockSize,
    TUnitType.kSmallViewportWidth..TUnitType.kDynamicViewportMax, TUnitType.kIdent, TUnitType.kQuirkyEms];
  kTrigonometricWithAngle = [TCalculationOperator.kSin, TCalculationOperator.kCos, TCalculationOperator.kTan];

function HasDoubleValue(UnitType: TUnitType): Boolean; inline;
begin
  Result := not (UnitType in kUnitsWithoutDoubleValue);
end;

{ What kind of quantity a unit measures. }
function UnitCategory(UnitType: TUnitType): TCalculationResultCategory;
begin
  case UnitType of
    TUnitType.kNumber, TUnitType.kInteger: Result := TCalculationResultCategory.kCalcNumber;
    TUnitType.kPercentage: Result := TCalculationResultCategory.kCalcPercent;
    TUnitType.kEms..TUnitType.kUserUnits: Result := TCalculationResultCategory.kCalcLength;
    TUnitType.kDegrees..TUnitType.kTurns: Result := TCalculationResultCategory.kCalcAngle;
    TUnitType.kMilliseconds, TUnitType.kSeconds: Result := TCalculationResultCategory.kCalcTime;
    TUnitType.kHertz, TUnitType.kKilohertz: Result := TCalculationResultCategory.kCalcFrequency;
    TUnitType.kDotsPerPixel..TUnitType.kDotsPerCentimeter: Result := TCalculationResultCategory.kCalcResolution;
    else Result := TCalculationResultCategory.kCalcOther;
  end;
end;

{ The unit to which others of the same kind are converted: pixels, degrees, seconds and so on. }
function CanonicalUnit(UnitType: TUnitType): TUnitType;
begin
  Result := CanonicalUnitTypeForCategory(UnitTypeToUnitCategory(UnitType));
end;

function ConversionToLengthValueRange(Range: TCSSValueRange): TLengthValueRange;
begin
  Assert(Range in [TCSSValueRange.kAll, TCSSValueRange.kNonNegative]);
  if Range = TCSSValueRange.kNonNegative then Result := TLengthValueRange.kNonNegative
  else Result := TLengthValueRange.kAll;
end;

function ValueRangeForLengthValueRange(Range: TLengthValueRange): TCSSValueRange;
begin
  if Range = TLengthValueRange.kNonNegative then Result := TCSSValueRange.kNonNegative
  else Result := TCSSValueRange.kAll;
end;

{ TCSSPrimitiveValue }

{ A plain number becomes a node, so that it can be part of an expression. }
function TCSSPrimitiveValue.ToMathExpressionNode: TCSSMathExpressionNode;
begin
  if Self is TCSSMathFunctionValue then Result := TCSSMathFunctionValue(Self).ExpressionNode
  else Result := TCSSMathExpressionNumericLiteral.Create(TCSSNumericLiteralValue(Self));
end;

{ nil for nil }
function ValueOfNode(Node: TCSSMathExpressionNode): TCSSPrimitiveValue;
begin
  if Node = nil then Exit(nil);
  if Node is TCSSMathExpressionNumericLiteral then
    Result := TCSSNumericLiteralValue.Create(Node.DoubleValue, Node.ResolvedUnitType)
  else Result := TCSSMathFunctionValue.Create(Node, TCSSValueRange.kAll);
end;

{ Value - this. }
function TCSSPrimitiveValue.SubtractFrom(Value: Double; UnitType: TUnitType): TCSSPrimitiveValue;
begin
  Result := ValueOfNode(TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(
    TCSSMathExpressionNumericLiteral.Create(Value, UnitType), ToMathExpressionNode, TCalculationOperator.kSubtract));
end;

function TCSSPrimitiveValue.MultipliedBy(Number: Double): TCSSPrimitiveValue;
begin
  Result := ValueOfNode(TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(ToMathExpressionNode,
    TCSSMathExpressionNumericLiteral.Create(Number, TUnitType.kNumber), TCalculationOperator.kMultiply));
end;

{ Back from the length that the layout uses to what scripts see. The zoom of the page is taken out again. }
class function TCSSPrimitiveValue.CreateFromLength(const Length: TLength; Zoom: Single): TCSSPrimitiveValue;
var
  Calculation: TCalculationValue;
  Percent: Double;
begin
  case Length.LengthType of
    TLengthType.kPercent: Result := TCSSNumericLiteralValue.Create(Length.Percent, TUnitType.kPercentage);
    TLengthType.kFixed: Result := TCSSNumericLiteralValue.Create(Single(Length.Pixels / Zoom), TUnitType.kPixels);
    TLengthType.kFlex: Result := TCSSNumericLiteralValue.Create(Length.Flex, TUnitType.kFlex);
    TLengthType.kCalculated:
    begin
      Calculation := Length.GetCalculationValue;
      if Calculation.IsExpression or (Calculation.GetPixelsAndPercent.Pixels <> 0) then
        Exit(TCSSMathFunctionValue.Create(Length, Zoom));
      Percent := Calculation.GetPixelsAndPercent.Percent;
      { A width of calc(-10%) is 0. }
      if (Percent < 0) and Calculation.IsNonNegative then Percent := 0;
      Result := TCSSNumericLiteralValue.Create(Percent, TUnitType.kPercentage);
    end;
    else
    begin
      Assert(False, 'this length is no number');
      Result := nil;
    end;
  end;
end;

function TCSSPrimitiveValue.IsCalculated: Boolean;
begin
  Result := Self is TCSSMathFunctionValue;
end;

{ A length without percentages is known before the layout. }
function TCSSPrimitiveValue.IsResolvableLength: Boolean;
begin
  Result := IsLength and not InvolvesLayout;
end;

function TCSSPrimitiveValue.HasContainerRelativeUnits: Boolean;
var Types: TCSSUnitTypes;
begin
  Types := [];
  AccumulateLengthUnitTypes(Types);
  Result := Types * [TUnitType.kContainerWidth..TUnitType.kContainerMax] <> [];
end;

function TCSSPrimitiveValue.ComputeDegrees(Resolver: TCSSLengthResolver): Double;
begin
  Result := ClampCSSAngle(DegreesOf(Resolver));
end;

function TCSSPrimitiveValue.ComputeSeconds(Resolver: TCSSLengthResolver): Double;
begin
  Result := ClampCSSDouble(SecondsOf(Resolver));
end;

function TCSSPrimitiveValue.ComputeDotsPerPixel(Resolver: TCSSLengthResolver): Double;
begin
  Result := ClampCSSDouble(DotsPerPixelOf(Resolver));
end;

function TCSSPrimitiveValue.ComputeLength(Resolver: TCSSLengthResolver): Double;
begin
  Result := ClampCSSDouble(ComputeLengthDouble(Resolver));
end;

{  }
function TCSSPrimitiveValue.ComputeLengthAsInteger(Resolver: TCSSLengthResolver; Lowest, Highest: Int64): LongInt;
var Value: Double;
begin
  Value := ComputeLengthDouble(Resolver);
  { A little is added, as 2.9999999 stands for 3. Too large ones become 0, as in the original. }
  if Value < 0 then Value := Value - 0.01 else Value := Value + 0.01;
  if (Value >= Lowest) and (Value <= Highest) then Result := LongInt(Trunc(Value)) else Result := 0;
end;

{ TCSSNumericLiteralValue }

const kMaximumCacheableIntegerValue = 255;

type TNumberCache = array[0..kMaximumCacheableIntegerValue] of TPersistent<TCSSNumericLiteralValue>;

var PixelCache, PercentCache, NumberCache: TNumberCache;

{ Small whole numbers are so frequent that there is one object for each of them. }
class function TCSSNumericLiteralValue.Create(Number: Double; UnitType: TUnitType): TCSSNumericLiteralValue;

  function Cached(var Cache: TNumberCache; I: LongInt; AUnit: TUnitType): TCSSNumericLiteralValue;
  begin
    Result := Cache[I].Obj;
    if Result <> nil then Exit;
    Result := TCSSNumericLiteralValue.CreateNew(I, AUnit);
    Cache[I].Obj := Result;
  end;

begin
  { NaN is neither }
  if (Number >= 0) and (Number <= kMaximumCacheableIntegerValue) and (Frac(Number) = 0) and not SignBit(Number) then
    case UnitType of
      TUnitType.kPixels: Exit(Cached(PixelCache, Trunc(Number), UnitType));
      TUnitType.kPercentage: Exit(Cached(PercentCache, Trunc(Number), UnitType));
      TUnitType.kNumber, TUnitType.kInteger: Exit(Cached(NumberCache, Trunc(Number), TUnitType.kInteger));
    end;
  Result := TCSSNumericLiteralValue.CreateNew(Number, UnitType);
end;

constructor TCSSNumericLiteralValue.CreateNew(Number: Double; UnitType: TUnitType);
begin
  inherited Create;
  Assert(UnitType <> TUnitType.kUnknown);
  FNumber := Number;
  FUnit := UnitType;
end;

function TCSSNumericLiteralValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FUnit = TCSSNumericLiteralValue(Other).FUnit) and (FUnit <> TUnitType.kQuirkyEms) and
    EqualsPreservingZeroSign(FNumber, TCSSNumericLiteralValue(Other).FNumber);
end;

{ as %.6g does in C }
function FormatNumber(Value: Double): UnicodeString;
var
  Text: UnicodeString;
  Digits: UnicodeString;
  I, Exponent: LongInt;
begin
  if (Abs(Value) >= 0.0001) and (Abs(Value) < 999999.5) or (Value = 0) then Exit(NumberToText(Value));
  { d.ddddde-7 or 0.0000123456 }
  Text := UnicodeString(NumberToPrecisionString(Abs(Value), 6));
  Digits := '';
  Exponent := 0;
  I := Pos('e', Text);
  if I > 0 then
  begin
    Val(Copy(Text, I + 1, MaxInt), Exponent);
    SetLength(Text, I - 1);
  end
  else while Text[1] in ['0', '.'] do
  begin
    if Text[1] = '0' then Dec(Exponent);
    Delete(Text, 1, 1);
  end;
  for I := 1 to Length(Text) do
    if Text[I] <> '.' then Digits := Digits + Text[I];
  while (Length(Digits) > 1) and (Digits[Length(Digits)] = '0') do SetLength(Digits, Length(Digits) - 1);
  if Length(Digits) > 1 then Insert('.', Digits, 2);
  if Exponent < 0 then Digits := Digits + 'e-' else Digits := Digits + 'e+';
  if Abs(Exponent) < 10 then Digits := Digits + '0';
  Result := Digits + NumberToString16(LongInt(Abs(Exponent)));
  if Value < 0 then Result := '-' + Result;
end;

{ Numbers that are none can only come from calc(), and must be written so that it is seen. }
function TCSSNumericLiteralValue.CssText: UnicodeString;
begin
  if FUnit = TUnitType.kInteger then Result := NumberToString16(ClampToInteger(FNumber))
  else if IsNan(FNumber) or IsInfinite(FNumber) then
  begin
    if IsNan(FNumber) then Result := 'NaN'
    else if FNumber > 0 then Result := 'infinity'
    else Result := '-infinity';
    if UnitTypeToString(FUnit) <> '' then Result := Result + ' * 1' + UnitTypeToString(FUnit);
  end
  { there is no -0 in a style sheet }
  else if FNumber = 0 then Result := '0' + UnitTypeToString(FUnit)
  else Result := FormatNumber(FNumber) + UnitTypeToString(FUnit);
end;

function TCSSNumericLiteralValue.IsNumber: Boolean;
begin
  Result := FUnit in [TUnitType.kNumber, TUnitType.kInteger];
end;

function TCSSNumericLiteralValue.IsInteger: Boolean;
begin
  Result := FUnit = TUnitType.kInteger;
end;

function TCSSNumericLiteralValue.IsLength: Boolean;
begin
  Result := UnitIsLength(FUnit);
end;

function TCSSNumericLiteralValue.IsPx: Boolean;
begin
  Result := FUnit = TUnitType.kPixels;
end;

function TCSSNumericLiteralValue.IsPercentage: Boolean;
begin
  Result := FUnit = TUnitType.kPercentage;
end;

function TCSSNumericLiteralValue.IsAngle: Boolean;
begin
  Result := UnitIsAngle(FUnit);
end;

function TCSSNumericLiteralValue.IsTime: Boolean;
begin
  Result := UnitIsTime(FUnit);
end;

function TCSSNumericLiteralValue.IsResolution: Boolean;
begin
  Result := UnitIsResolution(FUnit);
end;

function TCSSNumericLiteralValue.IsFlex: Boolean;
begin
  Result := FUnit = TUnitType.kFlex;
end;

function TCSSNumericLiteralValue.HasPercentage: Boolean;
begin
  Result := IsPercentage;
end;

function TCSSNumericLiteralValue.InvolvesLayout: Boolean;
begin
  Result := IsPercentage;
end;

function TCSSNumericLiteralValue.IsResolvableBeforeLayout: Boolean;
begin
  Result := True;
end;

{ Does it stay the same, whatever the fonts of the element are? }
function TCSSNumericLiteralValue.IsComputationallyIndependent: Boolean;
begin
  Result := not IsLength or UnitIsViewportPercentageLength(FUnit) or not UnitIsRelative(FUnit);
end;

function TCSSNumericLiteralValue.IsElementDependent: Boolean;
begin
  Result := False;
end;

function TCSSNumericLiteralValue.IsFontRelativeLength: Boolean;
begin
  Result := FUnit in [TUnitType.kQuirkyEms, TUnitType.kEms, TUnitType.kExs, TUnitType.kRems..TUnitType.kRcaps];
end;

{ Which units there are in a value. All absolute ones count as pixels. }
procedure TCSSNumericLiteralValue.AccumulateLengthUnitTypes(var Types: TCSSUnitTypes);
begin
  if not IsLength then Exit;
  if FUnit = TUnitType.kQuirkyEms then Include(Types, TUnitType.kEms)
  else if UnitIsRelative(FUnit) then Include(Types, FUnit)
  else Include(Types, TUnitType.kPixels);
end;

function TCSSNumericLiteralValue.ComputeLengthDouble(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsLength);
  Result := Resolver.ZoomedComputedPixels(FNumber, FUnit);
end;

function TCSSNumericLiteralValue.DegreesOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsAngle);
  case FUnit of
    TUnitType.kRadians: Result := Rad2deg(FNumber);
    TUnitType.kGradians: Result := FNumber * 360 / 400;
    TUnitType.kTurns: Result := FNumber * 360;
    else Result := FNumber;
  end;
end;

function TCSSNumericLiteralValue.SecondsOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsTime);
  if FUnit = TUnitType.kMilliseconds then Result := FNumber / 1000 else Result := FNumber;
end;

function TCSSNumericLiteralValue.DotsPerPixelOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsResolution);
  Result := FNumber * ConversionToCanonicalUnitsScaleFactor(FUnit);
end;

function TCSSNumericLiteralValue.ConvertToLength(Resolver: TCSSLengthResolver): TLength;
begin
  if IsPercentage then Result := TLength.FromPercent(ComputePercentage(Resolver))
  else Result := TLength.FromPixels(ClampToCSSLengthRange(ComputeLengthDouble(Resolver)));
end;

function TCSSNumericLiteralValue.ComputeInteger(Resolver: TCSSLengthResolver): LongInt;
begin
  Assert(IsNumber);
  Result := ClampToInteger(FNumber);
end;

{ A percentage becomes a part of 1. }
function TCSSNumericLiteralValue.ComputeNumber(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsNumber or IsPercentage);
  Result := FNumber;
  if IsPercentage then Result := Result / 100;
end;

function TCSSNumericLiteralValue.ComputePercentage(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsPercentage);
  Result := ClampCSSDouble(FNumber);
end;

function TCSSNumericLiteralValue.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver): Double;
begin
  if IsLength then Result := ComputeLengthDouble(Resolver)
  else Result := FNumber * ConversionToCanonicalUnitsScaleFactor(FUnit);
end;

{ A number that does not depend on anything. }
function TCSSNumericLiteralValue.GetValueIfKnown(out Value: Double): Boolean;
begin
  Value := FNumber * ConversionToCanonicalUnitsScaleFactor(FUnit);
  Result := True;
end;

function TCSSNumericLiteralValue.CreateCanonicalUnitValue: TCSSNumericLiteralValue;
begin
  Result := TCSSNumericLiteralValue.Create(FNumber * ConversionToCanonicalUnitsScaleFactor(FUnit),
    CanonicalUnit(FUnit));
end;

{ TCSSMathType }

{ What an expression measures, as powers of the basic quantities: width times height would have a length to the power 2.
  }
class function TCSSMathType.Create(Category: TCalculationResultCategory): TCSSMathType;
begin
  Result := Default(TCSSMathType);
  Result.FIsValid := True;
  case Category of
    TCalculationResultCategory.kCalcLength, TCalculationResultCategory.kCalcLengthFunction:
      Result.FPowers[TBaseType.kLength] := 1;
    TCalculationResultCategory.kCalcPercent: Result.FPowers[TBaseType.kPercent] := 1;
    TCalculationResultCategory.kCalcAngle, TCalculationResultCategory.kCalcPercentAngle:
      Result.FPowers[TBaseType.kAngle] := 1;
    TCalculationResultCategory.kCalcTime: Result.FPowers[TBaseType.kTime] := 1;
    TCalculationResultCategory.kCalcFrequency: Result.FPowers[TBaseType.kFrequency] := 1;
    TCalculationResultCategory.kCalcResolution: Result.FPowers[TBaseType.kResolution] := 1;
    TCalculationResultCategory.kCalcNumber: ;
    { there is no unit for a word }
    else Result.FIsValid := False;
  end;
  if Category = TCalculationResultCategory.kCalcLengthFunction then
  begin
    Result.FHasHint := True;
    Result.FHint := TBaseType.kLength;
  end
  else if Category = TCalculationResultCategory.kCalcPercentAngle then
  begin
    Result.FHasHint := True;
    Result.FHint := TBaseType.kAngle;
  end;
end;

class function TCSSMathType.InvalidType: TCSSMathType;
begin
  Result := Default(TCSSMathType);
end;

{ The kind of the result if it can stand in a property, or that it is only something in between. }
function TCSSMathType.Category: TCalculationResultCategory;
const
  Categories: array[TBaseType] of TCalculationResultCategory = (TCalculationResultCategory.kCalcLength,
    TCalculationResultCategory.kCalcAngle, TCalculationResultCategory.kCalcTime,
    TCalculationResultCategory.kCalcFrequency, TCalculationResultCategory.kCalcResolution,
    TCalculationResultCategory.kCalcPercent);
var
  I, Found: TBaseType;
  Sum: LongInt;
begin
  if not FIsValid then Exit(TCalculationResultCategory.kCalcOther);
  Sum := 0;
  Found := TBaseType.kLength;
  for I := Low(TBaseType) to High(TBaseType) do
  begin
    if FPowers[I] = 0 then Continue;
    if (Sum <> 0) and (I <> TBaseType.kPercent) then Exit(TCalculationResultCategory.kCalcIntermediate);
    if Sum = 0 then Found := I;
    Inc(Sum, FPowers[I]);
  end;
  if Sum = 0 then Result := TCalculationResultCategory.kCalcNumber
  else if Sum <> 1 then Result := TCalculationResultCategory.kCalcIntermediate
  else if not FHasHint then Result := Categories[Found]
  else if FPowers[TBaseType.kLength] <> 0 then Result := TCalculationResultCategory.kCalcLengthFunction
  else if FPowers[TBaseType.kAngle] <> 0 then Result := TCalculationResultCategory.kCalcPercentAngle
  else Result := TCalculationResultCategory.kCalcOther;
end;

function TCSSMathType.IsIntermediateResult: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcIntermediate;
end;

{ Says what percentages stand for: Hint is a length for a width, as 50% + 1px is one then. }
procedure TCSSMathType.ApplyHint(Hint: TBaseType);
begin
  if FHasHint then Exit;
  FHasHint := True;
  FHint := Hint;
  if Hint = TBaseType.kPercent then Exit;
  Inc(FPowers[Hint], FPowers[TBaseType.kPercent]);
  FPowers[TBaseType.kPercent] := 0;
end;

{ Two types can only be combined if percentages mean the same in both. }
class function TCSSMathType.ShareHints(var A, B: TCSSMathType): Boolean;
begin
  Assert(A.FIsValid and B.FIsValid);
  if A.FHasHint and B.FHasHint and (A.FHint <> B.FHint) then Exit(False);
  if A.FHasHint then B.ApplyHint(A.FHint)
  else if B.FHasHint then A.ApplyHint(B.FHint);
  Result := True;
end;

function TCSSMathType.HasOtherThanPercent: Boolean;
var
  I: TBaseType;
  Sum: LongInt;
begin
  Sum := 0;
  for I := Low(TBaseType) to High(TBaseType) do Inc(Sum, FPowers[I]);
  Result := Sum <> FPowers[TBaseType.kPercent];
end;

class operator TCSSMathType.Equal(const A, B: TCSSMathType): Boolean;
var I: TBaseType;
begin
  if (A.FIsValid <> B.FIsValid) or (A.FHasHint <> B.FHasHint) or A.FHasHint and (A.FHint <> B.FHint) then Exit(False);
  for I := Low(TBaseType) to High(TBaseType) do
    if A.FPowers[I] <> B.FPowers[I] then Exit(False);
  Result := True;
end;

{ A sum: both sides must be of the same type, perhaps after it was found what percentages stand for. }
class operator TCSSMathType.Add(const A, B: TCSSMathType): TCSSMathType;
var
  Left, Right, HintedLeft, HintedRight: TCSSMathType;
  I: TBaseType;
begin
  Left := A;
  Right := B;
  if not ShareHints(Left, Right) then Exit(InvalidType);
  if Left = Right then Exit(Left);
  { what is measured by the percentages? }
  if ((Left.FPowers[TBaseType.kPercent] <> 0) or (Right.FPowers[TBaseType.kPercent] <> 0)) and
    (Left.HasOtherThanPercent or Right.HasOtherThanPercent) then
    for I := Low(TBaseType) to Pred(TBaseType.kPercent) do
    begin
      HintedLeft := Left;
      HintedRight := Right;
      HintedLeft.ApplyHint(I);
      HintedRight.ApplyHint(I);
      if HintedLeft = HintedRight then Exit(HintedLeft);
    end;
  Result := InvalidType;
end;

{ The powers are added up. }
class operator TCSSMathType.Multiply(const A, B: TCSSMathType): TCSSMathType;
var
  Right: TCSSMathType;
  I: TBaseType;
begin
  Result := A;
  Right := B;
  if not ShareHints(Result, Right) then Exit(InvalidType);
  for I := Low(TBaseType) to High(TBaseType) do Inc(Result.FPowers[I], Right.FPowers[I]);
end;

{ Times one over the other. }
class operator TCSSMathType.Divide(const A, B: TCSSMathType): TCSSMathType;
begin
  Result := A * -B;
end;

class operator TCSSMathType.Negative(const A: TCSSMathType): TCSSMathType;
var I: TBaseType;
begin
  Result := A;
  for I := Low(TBaseType) to High(TBaseType) do Result.FPowers[I] := -A.FPowers[I];
end;

{ Only sums and products keep a full type; for anything else it follows from the kind of quantity. }
function TypeOf_(Node: TCSSMathExpressionNode): TCSSMathType;
begin
  if (Node is TOperation) and TOperation(Node).IsArithmeticOperation then Result := TOperation(Node).FType
  else Result := TCSSMathType.Create(Node.FCategory);
end;

{ The type of Left Op Right. }
function DetermineType(Left, Right: TCSSMathExpressionNode; Op: TCalculationOperator): TCSSMathType;
var LeftType, RightType: TCSSMathType;
begin
  if Left.IsCalcSize or Right.IsCalcSize then Exit(TCSSMathType.InvalidType);
  LeftType := TypeOf_(Left);
  RightType := TypeOf_(Right);
  if not (LeftType.IsValid and RightType.IsValid) then Exit(TCSSMathType.InvalidType);
  case Op of
    TCalculationOperator.kMultiply: Result := LeftType * RightType;
    TCalculationOperator.kDivide: Result := LeftType / RightType;
    else Result := LeftType + RightType;
  end;
end;

{ what two can be compared as }
function AddSubtractResult(A, B: TCalculationResultCategory): TCalculationResultCategory;
const
  Lengths = [TCalculationResultCategory.kCalcLength, TCalculationResultCategory.kCalcPercent,
    TCalculationResultCategory.kCalcLengthFunction];
  Angles = [TCalculationResultCategory.kCalcAngle, TCalculationResultCategory.kCalcPercent,
    TCalculationResultCategory.kCalcPercentAngle];
  Alone = [TCalculationResultCategory.kCalcIntermediate, TCalculationResultCategory.kCalcIdent,
    TCalculationResultCategory.kCalcOther];
begin
  if (A in Alone) or (B in Alone) then Result := TCalculationResultCategory.kCalcOther
  else if A = B then Result := A
  else if (A in Lengths) and (B in Lengths) then Result := TCalculationResultCategory.kCalcLengthFunction
  else if (A in Angles) and (B in Angles) then Result := TCalculationResultCategory.kCalcPercentAngle
  else Result := TCalculationResultCategory.kCalcOther;
end;

{ For min(), max() and the like: all parts must be of kinds that can be compared. }
function DetermineComparisonCategory(const Operands: TNodes): TCalculationResultCategory;
var I: SizeInt;
begin
  Result := Operands[0].FCategory;
  for I := 0 to High(Operands) do
  begin
    if Operands[I].IsCalcSize then Exit(TCalculationResultCategory.kCalcOther);
    if I > 0 then Result := AddSubtractResult(Result, Operands[I].FCategory);
  end;
end;

{ can it be worked out while the style sheet is read? }
function CanEagerlySimplify(Operand: TCSSMathExpressionNode): Boolean; overload;
var Value: Double;
begin
  if Operand.InvolvesLayout or (Operand is TOperation) then Exit(False);
  case Operand.FCategory of
    TCalculationResultCategory.kCalcNumber, TCalculationResultCategory.kCalcAngle,
    TCalculationResultCategory.kCalcTime, TCalculationResultCategory.kCalcFrequency,
    TCalculationResultCategory.kCalcResolution:
      Result := Operand.ComputeValueInCanonicalUnit(nil, Value);
    TCalculationResultCategory.kCalcLength: Result := not UnitIsRelative(Operand.ResolvedUnitType);
    else Result := False;
  end;
end;

function CanEagerlySimplify(const Operands: TNodes): Boolean; overload;
var Operand: TCSSMathExpressionNode;
begin
  for Operand in Operands do
    if not CanEagerlySimplify(Operand) then Exit(False);
  Result := True;
end;

{ Only for nodes of which it is known that they have a value. }
function CanonicalValue(Node: TCSSMathExpressionNode): Double;
var Found: Boolean;
begin
  Found := Node.ComputeValueInCanonicalUnit(nil, Result);
  Assert(Found);
end;

{ A number that can be added up with others of its unit. }
function IsNumericNodeWithDoubleValue(Node: TCSSMathExpressionNode): Boolean;
begin
  Result := (Node is TNumeric) and HasDoubleValue(Node.ResolvedUnitType);
end;

{ the one that is a number, or nil }
function GetNumericLiteralSide(Left, Right: TCSSMathExpressionNode): TCSSMathExpressionNode;
begin
  if (Left.FCategory = TCalculationResultCategory.kCalcNumber) and (Left is TNumeric) then Result := Left
  else if (Right.FCategory = TCalculationResultCategory.kCalcNumber) and (Right is TNumeric) then Result := Right
  else Result := nil;
end;

{ Sums and products as one list }

type
  TTerm = record
    Op: TCalculationOperator;
    Node: TCSSMathExpressionNode;
  end;
  TTerms = array of TTerm;

procedure AddTerm(var Terms: TTerms; Op: TCalculationOperator; Node: TCSSMathExpressionNode);
begin
  SetLength(Terms, Length(Terms) + 1);
  Terms[High(Terms)].Op := Op;
  Terms[High(Terms)].Node := Node;
end;

{ a - (b + c) becomes +a, -b, -c }
procedure CollectTerms(Root: TCSSMathExpressionNode; Op: TCalculationOperator; IsInNesting: Boolean;
  var Terms: TTerms);
var
  Operation: TOperation;
  SecondOp: TCalculationOperator;
begin
  if Root is TOperation then
  begin
    Operation := TOperation(Root);
    { where there is something as 1px * 1px, its unit is not known }
    if not Operation.FHasNestedIntermediateResult and (
      (Op = TCalculationOperator.kMultiply) and Operation.IsMultiply or
      (Op <> TCalculationOperator.kMultiply) and Operation.IsAddOrSubtract) then
    begin
      IsInNesting := IsInNesting or Operation.FIsNestedCalc;
      SecondOp := Operation.FOperator;
      if IsInNesting and (Op = TCalculationOperator.kSubtract) then
        if SecondOp = TCalculationOperator.kAdd then SecondOp := TCalculationOperator.kSubtract
        else SecondOp := TCalculationOperator.kAdd;
      CollectTerms(Operation.FOperands[0], Op, IsInNesting, Terms);
      CollectTerms(Operation.FOperands[1], SecondOp, IsInNesting, Terms);
      Exit;
    end;
  end;
  AddTerm(Terms, Op, Root);
end;

{ The first of a sum has no operator before it, so the minus goes into the number. }
function MaybeNegateFirstNode(const Term: TTerm): TCSSMathExpressionNode;
begin
  if (Term.Op = TCalculationOperator.kSubtract) and IsNumericNodeWithDoubleValue(Term.Node) then
    Result := TNumeric.Create(-Term.Node.DoubleValue, Term.Node.ResolvedUnitType)
  else Result := Term.Node;
end;

{ Puts together what has the same unit: 1px + 2em + 3px becomes 4px + 2em. }
function SimplifySumOrProduct(Root: TOperation): TCSSMathExpressionNode;
var
  Terms: TTerms;
  { what comes together of each unit }
  Units: array[TUnitType] of Double;
  Found, Used: TCSSUnitTypes;
  IsProduct: Boolean;
  Term: TTerm;
  UnitType: TUnitType;
  Value: Double;
  I: SizeInt;
begin
  IsProduct := Root.IsMultiply;
  Terms := nil;
  if IsProduct then CollectTerms(Root, TCalculationOperator.kMultiply, False, Terms)
  else CollectTerms(Root, TCalculationOperator.kAdd, False, Terms);
  Found := [];
  { The first round adds up. The second one, below, builds the expression again with each unit where it first was. }
  for I := 0 to High(Terms) do
    if IsNumericNodeWithDoubleValue(Terms[I].Node) then
    begin
      UnitType := Terms[I].Node.ResolvedUnitTypeForSimplification;
      Value := Terms[I].Node.DoubleValue;
      if Terms[I].Op = TCalculationOperator.kSubtract then Value := -Value;
      if not (UnitType in Found) then Units[UnitType] := Value
      else if IsProduct then Units[UnitType] := Units[UnitType] * Value
      else Units[UnitType] := Units[UnitType] + Value;
      Include(Found, UnitType);
    end;
  Used := [];
  Result := nil;
  for I := 0 to High(Terms) do
  begin
    Term := Terms[I];
    UnitType := Term.Node.ResolvedUnitTypeForSimplification;
    if (Term.Node is TNumeric) and (UnitType in Found) then
    begin
      if UnitType in Used then Continue;
      Include(Used, UnitType);
      Value := Units[UnitType];
      if not IsProduct then
      begin
        if Value < 0 then Term.Op := TCalculationOperator.kSubtract else Term.Op := TCalculationOperator.kAdd;
        Value := Abs(Value);
      end
      { a factor of 1 is not needed }
      else if (UnitType = TUnitType.kNumber) and (Value = 1) and (Length(Terms) > 1) then Continue;
      Term.Node := TNumeric.Create(Value, UnitType);
    end;
    if Result = nil then Result := MaybeNegateFirstNode(Term).Copy
    else Result := TOperation.CreateArithmeticOperationSimplified(Result, Term.Node, Term.Op);
  end;
  if Result = nil then Result := TNumeric.Create(1, TUnitType.kNumber);
  { a sum may be all that is left, and then it is as if in parentheses }
  Result.FIsNestedCalc := True;
end;

{ Leaves alone what is neither, and what has an unknown unit in it. }
function MaybeSimplifySumOrProduct(Node: TCSSMathExpressionNode; IsProduct: Boolean): TCSSMathExpressionNode;
begin
  Result := Node;
  if not (Node is TOperation) or TOperation(Node).FHasNestedIntermediateResult then Exit;
  if IsProduct and TOperation(Node).IsMultiply or not IsProduct and TOperation(Node).IsAddOrSubtract then
    Result := SimplifySumOrProduct(TOperation(Node));
end;

{ (2em + 3px) * 2 becomes 4em + 6px; nil if it is not like that }
function MaybeDistributeArithmeticOperation(Left, Right: TCSSMathExpressionNode;
  Op: TCalculationOperator): TCSSMathExpressionNode;

  function IsNumericSum(Node: TCSSMathExpressionNode): Boolean;
  begin
    Result := (Node is TOperation) and TOperation(Node).IsAddOrSubtract and TOperation(Node).AllOperandsAreNumeric;
  end;

  function IsNumber(Node: TCSSMathExpressionNode): Boolean;
  begin
    Result := (Node is TNumeric) and (Node.FCategory = TCalculationResultCategory.kCalcNumber);
  end;

var
  First, Second: TCSSMathExpressionNode;
  Sum: TOperation;
begin
  Result := nil;
  if not (Op in [TCalculationOperator.kMultiply, TCalculationOperator.kDivide]) or
    (Left.FCategory = TCalculationResultCategory.kCalcIntermediate) or
    (Right.FCategory = TCalculationResultCategory.kCalcIntermediate) then
    Exit;
  if IsNumericSum(Left) and IsNumber(Right) then
  begin
    Sum := TOperation(Left);
    First := TOperation.CreateArithmeticOperationSimplified(Sum.FOperands[0], Right, Op);
    Second := TOperation.CreateArithmeticOperationSimplified(Sum.FOperands[1], Right, Op);
  end
  { not 2 / (1em + 1px) }
  else if IsNumericSum(Right) and IsNumber(Left) and (Op = TCalculationOperator.kMultiply) then
  begin
    Sum := TOperation(Right);
    First := TOperation.CreateArithmeticOperationSimplified(Left, Sum.FOperands[0], Op);
    Second := TOperation.CreateArithmeticOperationSimplified(Left, Sum.FOperands[1], Op);
  end
  else Exit;
  Result := TOperation.CreateArithmeticOperationSimplified(First, Second, Sum.FOperator);
  { there may be a minus before it }
  Result.FIsNestedCalc := True;
end;

{ TCSSMathExpressionNode }

constructor TCSSMathExpressionNode.CreateNode(Category: TCalculationResultCategory);
begin
  inherited Create;
  Assert(Category <> TCalculationResultCategory.kCalcOther);
  FCategory := Category;
end;

class function TCSSMathExpressionNode.Same(A, B: TCSSMathExpressionNode): Boolean;
begin
  if (A = nil) or (B = nil) then Result := A = B
  else Result := (A = B) or (A.ClassType = B.ClassType) and A.Equals_(B);
end;

function TCSSMathExpressionNode.SameAs(Other: TCSSMathExpressionNode): Boolean;
begin
  Result := Same(Self, Other);
end;

function TCSSMathExpressionNode.IsMathFunction: Boolean;
begin
  Result := False;
end;

function TCSSMathExpressionNode.IsCalcSize: Boolean;
begin
  Result := False;
end;

function TCSSMathExpressionNode.DoubleValue: Double;
begin
  Assert(False, 'not a number');
  Result := 0;
end;

{ False if the value is not known without a layout. The classes for which it can be known have their own. }
function TCSSMathExpressionNode.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver; out Value: Double): Boolean;
begin
  Value := 0;
  Result := False;
end;

{ The simple form that most expressions have: some pixels and some percent. False if it does not fit. }
function TCSSMathExpressionNode.ToPixelsAndPercent(Resolver: TCSSLengthResolver;
  out Value: TPixelsAndPercent): Boolean;
begin
  Value := TPixelsAndPercent.Create(0);
  Result := False;
end;

function TCSSMathExpressionNode.IsComputationallyIndependent: Boolean;
begin
  Result := True;
end;

function TCSSMathExpressionNode.IsElementDependent: Boolean;
begin
  Result := False;
end;

function TCSSMathExpressionNode.MayHaveRelativeUnit: Boolean;
begin
  Result := False;
end;

procedure TCSSMathExpressionNode.AccumulateLengthUnitTypes(var Types: TCSSUnitTypes);
begin
end;

function TCSSMathExpressionNode.HasPercentage: Boolean;
begin
  Result := FCategory = TCalculationResultCategory.kCalcPercent;
end;

function TCSSMathExpressionNode.InvolvesLayout: Boolean;
begin
  Result := FCategory in [TCalculationResultCategory.kCalcPercent, TCalculationResultCategory.kCalcLengthFunction];
end;

function TCSSMathExpressionNode.ResolvedUnitTypeForSimplification: TUnitType;
begin
  Result := ResolvedUnitType;
  if Result = TUnitType.kInteger then Result := TUnitType.kNumber;
end;

function TCSSMathExpressionNode.ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode;
begin
  Result := Self;
end;

{ What the layout calculates with, once the sizes of fonts are known. }
function TCSSMathExpressionNode.ToCalcValue(Resolver: TCSSLengthResolver; Range: TLengthValueRange;
  AllowsNegativePercentageReference: Boolean): TCalculationValue;

  { both the same, and no more than what fits }
  function Clamped(Value: Single): TCalculationValue;
  begin
    Value := ClampCSSDouble(Value);
    Result := TCalculationValue.Create(TPixelsAndPercent.Create(Value, Value, True, True), Range);
  end;

  function IsFinite(Value: Single): Boolean;
  begin
    Result := not (IsNan(Value) or IsInfinite(Value));
  end;

var
  Simple: TPixelsAndPercent;
  Expression: TCalculationExpressionNode;
  Value: Single;
begin
  if ToPixelsAndPercent(Resolver, Simple) then
  begin
    { infinity% of a negative length and infinity px would be NaN }
    if IsNan(Simple.Pixels + Simple.Percent) or AllowsNegativePercentageReference and IsInfinite(Simple.Percent) then
      Exit(Clamped(NaN));
    Simple.Pixels := ClampToFloat(ClampCSSDouble(Simple.Pixels));
    Simple.Percent := ClampToFloat(ClampCSSDouble(Simple.Percent));
    Exit(TCalculationValue.Create(Simple, Range));
  end;
  Expression := ToCalculationExpression(Resolver);
  { where a channel of a colour is needed, nothing is known yet }
  { Tried out once, to find what is infinite or no number at all. }
  if not Expression.HasColorChannelKeyword then
  begin
    Value := Expression.Evaluate(1);
    if not IsFinite(Value) then Exit(Clamped(Value));
    if AllowsNegativePercentageReference then
    begin
      Value := Expression.Evaluate(-1);
      if not IsFinite(Value) then Exit(Clamped(Value));
    end;
  end;
  Result := TCalculationValue.CreateSimplified(Expression, Range);
end;

{ The way back, from the computed value to an expression that can be shown. }
class function TCSSMathExpressionNode.Create(Calculation: TCalculationValue): TCSSMathExpressionNode;
begin
  if Calculation.IsExpression then Result := Create(Calculation.GetOrCreateExpression)
  else Result := Create(Calculation.GetPixelsAndPercent);
end;

class function TCSSMathExpressionNode.Create(const Value: TPixelsAndPercent): TCSSMathExpressionNode;
var
  Pixels: Double;
  Op: TCalculationOperator;
begin
  Pixels := Value.Pixels;
  if not Value.HasExplicitPixels then Exit(TNumeric.Create(Value.Percent, TUnitType.kPercentage));
  if not Value.HasExplicitPercent then Exit(TNumeric.Create(Pixels, TUnitType.kPixels));
  Op := TCalculationOperator.kAdd;
  if Pixels < 0 then
  begin
    Pixels := -Pixels;
    Op := TCalculationOperator.kSubtract;
  end;
  Result := TOperation.CreateArithmeticOperation(TNumeric.Create(Value.Percent, TUnitType.kPercentage),
    TNumeric.Create(Pixels, TUnitType.kPixels), Op);
end;

{ The words within calc-size(). }
function SizingKeywordToCSSValueID(Keyword: TSizingKeyword): TCSSValueID;
const
  IDs: array[TSizingKeyword] of TCSSValueID = (TCSSValueID.kSize, TCSSValueID.kAny, TCSSValueID.kAuto,
    TCSSValueID.kContent, TCSSValueID.kMinContent, TCSSValueID.kWebkitMinContent, TCSSValueID.kMaxContent,
    TCSSValueID.kWebkitMaxContent, TCSSValueID.kFitContent, TCSSValueID.kWebkitFitContent, TCSSValueID.kStretch,
    TCSSValueID.kWebkitFillAvailable);
begin
  Result := IDs[Keyword];
end;

{ The names for the parts of a colour. }
function ColorChannelKeywordToCSSValueID(Keyword: TColorChannelKeyword): TCSSValueID;
const
  IDs: array[TColorChannelKeyword] of TCSSValueID = (TCSSValueID.kA, TCSSValueID.kB, TCSSValueID.kC, TCSSValueID.kG,
    TCSSValueID.kH, TCSSValueID.kL, TCSSValueID.kR, TCSSValueID.kS, TCSSValueID.kW, TCSSValueID.kX, TCSSValueID.kY,
    TCSSValueID.kZ, TCSSValueID.kAlpha);
begin
  Result := IDs[Keyword];
end;

class function TCSSMathExpressionNode.Create(Node: TCalculationExpressionNode): TCSSMathExpressionNode;
var
  Operation: TCalculationExpressionOperationNode;
  Children: TNodes;
  I: SizeInt;
begin
  if Node is TCalculationExpressionPixelsAndPercentNode then
    Exit(Create(TCalculationExpressionPixelsAndPercentNode(Node).Value));
  if Node is TCalculationExpressionSizingKeywordNode then
    Exit(TCSSMathExpressionKeywordLiteral.Create(
      SizingKeywordToCSSValueID(TCalculationExpressionSizingKeywordNode(Node).Value),
      TKeywordLiteralContext.kCalcSize));
  if Node is TCalculationExpressionColorChannelKeywordNode then
    Exit(TCSSMathExpressionKeywordLiteral.Create(
      ColorChannelKeywordToCSSValueID(TCalculationExpressionColorChannelKeywordNode(Node).Value),
      TKeywordLiteralContext.kColorChannel));
  if Node is TCalculationExpressionNumberNode then
    Exit(TNumeric.Create(TCalculationExpressionNumberNode(Node).Value, TUnitType.kNumber));
  Operation := Node as TCalculationExpressionOperationNode;
  SetLength(Children, Length(Operation.Children));
  for I := 0 to High(Children) do Children[I] := Create(Operation.Children[I]);
  case Operation.CalculationOperator of
    TCalculationOperator.kAdd, TCalculationOperator.kSubtract, TCalculationOperator.kMultiply:
      Result := TOperation.CreateArithmeticOperation(Children[0], Children[1], Operation.CalculationOperator);
    TCalculationOperator.kInvert: Result := TOperation.CreateInvertFunction(Children[0]);
    TCalculationOperator.kMin..TCalculationOperator.kClamp:
      Result := TOperation.CreateComparisonFunction(Children, Operation.CalculationOperator);
    TCalculationOperator.kRoundNearest..TCalculationOperator.kRem:
      Result := TOperation.CreateSteppedValueFunction(Children, Operation.CalculationOperator);
    TCalculationOperator.kLog..TCalculationOperator.kHypot, TCalculationOperator.kPow:
      Result := TOperation.CreateExponentialFunction(Children, Operation.CalculationOperator);
    TCalculationOperator.kAbs, TCalculationOperator.kSign:
      Result := TOperation.CreateSignRelatedFunction(Children[0], Operation.CalculationOperator);
    TCalculationOperator.kProgress:
      Result := TOperation.CreateNew(TCalculationResultCategory.kCalcNumber, Children, TCalculationOperator.kProgress);
    TCalculationOperator.kCalcSize: Result := TOperation.CreateCalcSizeOperation(Children[0], Children[1]);
    TCalculationOperator.kSin..TCalculationOperator.kAtan2:
      Result := TOperation.CreateTrigonometricFunction(Children, Operation.CalculationOperator);
    else
    begin
      Assert(False, 'no style sheet has this operator');
      Result := nil;
    end;
  end;
end;

{ TCSSMathExpressionNumericLiteral }

{ A number with a unit. If it can be converted now, it is. }
constructor TCSSMathExpressionNumericLiteral.Create(Value: TCSSNumericLiteralValue);
begin
  inherited CreateNode(UnitCategory(Value.FUnit));
  FValue := Value;
  { whole numbers would not stay so }
  if not Value.IsNumber and CanEagerlySimplify(Self) then FValue := Value.CreateCanonicalUnitValue;
end;

constructor TCSSMathExpressionNumericLiteral.Create(Number: Double; UnitType: TUnitType);
begin
  Create(TCSSNumericLiteralValue.Create(Number, UnitType));
end;

procedure TCSSMathExpressionNumericLiteral.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FValue);
end;

function TCSSMathExpressionNumericLiteral.Copy: TCSSMathExpressionNode;
begin
  Result := TNumeric.Create(FValue);
end;

function TCSSMathExpressionNumericLiteral.Equals_(Other: TCSSMathExpressionNode): Boolean;
begin
  Result := FValue.SameAs(TNumeric(Other).FValue);
end;

function TCSSMathExpressionNumericLiteral.DoubleValue: Double;
begin
  if HasDoubleValue(FValue.FUnit) then Result := FValue.FNumber else Result := 0;
end;

function TCSSMathExpressionNumericLiteral.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver;
  out Value: Double): Boolean;
begin
  Result := (Resolver <> nil) or (FCategory <> TCalculationResultCategory.kCalcLength) or
    not UnitIsRelative(FValue.FUnit);
  if not Result then Value := 0
  else if Resolver <> nil then Value := FValue.ComputeValueInCanonicalUnit(Resolver)
  else Value := FValue.FNumber * ConversionToCanonicalUnitsScaleFactor(FValue.FUnit);
end;

{ The value in the canonical unit of its kind. }
function TCSSMathExpressionNumericLiteral.ComputeDouble(Resolver: TCSSLengthResolver): Double;
begin
  case FCategory of
    TCalculationResultCategory.kCalcLength: Result := FValue.ComputeLengthDouble(Resolver);
    TCalculationResultCategory.kCalcAngle: Result := FValue.DegreesOf(Resolver);
    TCalculationResultCategory.kCalcTime: Result := FValue.SecondsOf(Resolver);
    TCalculationResultCategory.kCalcResolution: Result := FValue.DotsPerPixelOf(Resolver);
    TCalculationResultCategory.kCalcFrequency: Result := FValue.ComputeValueInCanonicalUnit(Resolver);
    else Result := FValue.FNumber;
  end;
end;

function TCSSMathExpressionNumericLiteral.ToPixelsAndPercent(Resolver: TCSSLengthResolver;
  out Value: TPixelsAndPercent): Boolean;
var Zoom: Single;
begin
  Result := True;
  Zoom := 1;
  { there is none for the channels of a colour that were computed before }
  if Resolver <> nil then Zoom := Resolver.Zoom;
  case FCategory of
    TCalculationResultCategory.kCalcLength:
      Value := TPixelsAndPercent.Create(FValue.ComputeLengthDouble(Resolver), 0, True, False);
    TCalculationResultCategory.kCalcPercent: Value := TPixelsAndPercent.Create(0, FValue.FNumber, False, True);
    { for border-image-width, a number is so many pixels }
    TCalculationResultCategory.kCalcNumber:
      Value := TPixelsAndPercent.Create(ClampToFloat(ClampCSSDouble(FValue.FNumber)) * Zoom, 0, True, False);
    { and an angle, for the hue of a colour }
    TCalculationResultCategory.kCalcAngle:
      Value := TPixelsAndPercent.Create(ClampToFloat(ClampCSSDouble(FValue.FNumber)), 0, True, False);
    else Result := inherited ToPixelsAndPercent(Resolver, Value);
  end;
end;

function TCSSMathExpressionNumericLiteral.ToCalculationExpression(
  Resolver: TCSSLengthResolver): TCalculationExpressionNode;
var Value: TPixelsAndPercent;
begin
  case FCategory of
    TCalculationResultCategory.kCalcNumber: Result := TCalculationExpressionNumberNode.Create(FValue.FNumber);
    TCalculationResultCategory.kCalcTime, TCalculationResultCategory.kCalcFrequency,
    TCalculationResultCategory.kCalcResolution:
      Result := TCalculationExpressionNumberNode.Create(CanonicalValue(Self));
    else
    begin
      ToPixelsAndPercent(Resolver, Value);
      Result := TCalculationExpressionPixelsAndPercentNode.Create(Value);
    end;
  end;
end;

function TCSSMathExpressionNumericLiteral.CssText: UnicodeString;
begin
  Result := FValue.CssText;
end;

function TCSSMathExpressionNumericLiteral.IsComputationallyIndependent: Boolean;
begin
  Result := FValue.IsComputationallyIndependent;
end;

function TCSSMathExpressionNumericLiteral.MayHaveRelativeUnit: Boolean;
begin
  Result := UnitIsRelative(FValue.FUnit);
end;

procedure TCSSMathExpressionNumericLiteral.AccumulateLengthUnitTypes(var Types: TCSSUnitTypes);
begin
  FValue.AccumulateLengthUnitTypes(Types);
end;

function TCSSMathExpressionNumericLiteral.ResolvedUnitType: TUnitType;
begin
  Result := FValue.FUnit;
end;

{ For properties where 50% and 0.5 are the same, such as opacity. }
function TCSSMathExpressionNumericLiteral.ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode;
begin
  if FCategory <> TCalculationResultCategory.kCalcPercent then Result := Self
  else Result := TNumeric.Create(FValue.FNumber / 100, TUnitType.kNumber);
end;

{ TCSSMathExpressionKeywordLiteral }

{ A word that stands for a number: a size, a part of a colour, or none in clamp(). }
constructor TCSSMathExpressionKeywordLiteral.Create(Keyword: TCSSValueID; Context: TKeywordLiteralContext);
const
  Categories: array[TKeywordLiteralContext] of TCalculationResultCategory = (
    TCalculationResultCategory.kCalcLengthFunction, TCalculationResultCategory.kCalcNumber,
    TCalculationResultCategory.kCalcIdent);
begin
  inherited CreateNode(Categories[Context]);
  FKeyword := Keyword;
  FContext := Context;
end;

function TCSSMathExpressionKeywordLiteral.Copy: TCSSMathExpressionNode;
begin
  Result := TCSSMathExpressionKeywordLiteral.Create(FKeyword, FContext);
end;

function TCSSMathExpressionKeywordLiteral.Equals_(Other: TCSSMathExpressionNode): Boolean;
begin
  Result := (FKeyword = TCSSMathExpressionKeywordLiteral(Other).FKeyword) and
    (FContext = TCSSMathExpressionKeywordLiteral(Other).FContext);
end;

function TCSSMathExpressionKeywordLiteral.ComputeDouble(Resolver: TCSSLengthResolver): Double;
begin
  Assert(False, 'this word has no value yet');
  Result := 0;
end;

function TCSSMathExpressionKeywordLiteral.ToCalculationExpression(
  Resolver: TCSSLengthResolver): TCalculationExpressionNode;
var
  Sizing: TSizingKeyword;
  Channel: TColorChannelKeyword;
begin
  if FContext = TKeywordLiteralContext.kCalcSize then
  begin
    for Sizing := Low(TSizingKeyword) to High(TSizingKeyword) do
      if SizingKeywordToCSSValueID(Sizing) = FKeyword then
        Exit(TCalculationExpressionSizingKeywordNode.Create(Sizing));
  end
  else if FContext = TKeywordLiteralContext.kColorChannel then
    for Channel := Low(TColorChannelKeyword) to High(TColorChannelKeyword) do
      if ColorChannelKeywordToCSSValueID(Channel) = FKeyword then
        Exit(TCalculationExpressionColorChannelKeywordNode.Create(Channel));
  Assert(False, 'this word is not for a calculation');
  Result := nil;
end;

function TCSSMathExpressionKeywordLiteral.CssText: UnicodeString;
begin
  Result := GetCSSValueName(FKeyword);
end;

function TCSSMathExpressionKeywordLiteral.ResolvedUnitType: TUnitType;
begin
  Result := TUnitType.kIdent;
end;

function IsNoneKeywordLiteral(Node: TCSSMathExpressionNode): Boolean;
begin
  Result := (Node is TCSSMathExpressionKeywordLiteral) and
    (TCSSMathExpressionKeywordLiteral(Node).FKeyword = TCSSValueID.kNone);
end;

{ In clamp(none, 5px, 10px) there is no lower limit. }
function IsClampKeywordLiteral(Node: TCSSMathExpressionNode): Boolean;
begin
  Result := IsNoneKeywordLiteral(Node) and
    (TCSSMathExpressionKeywordLiteral(Node).FContext = TKeywordLiteralContext.kClamp);
end;

{ TCSSMathExpressionSiblingFunction }

{ sibling-index() and sibling-count(). }
constructor TCSSMathExpressionSiblingFunction.Create(FunctionID: TCSSValueID);
begin
  inherited CreateNode(TCalculationResultCategory.kCalcNumber);
  FFunction := FunctionID;
end;

function TCSSMathExpressionSiblingFunction.Copy: TCSSMathExpressionNode;
begin
  Result := TCSSMathExpressionSiblingFunction.Create(FFunction);
end;

function TCSSMathExpressionSiblingFunction.Equals_(Other: TCSSMathExpressionNode): Boolean;
begin
  Result := FFunction = TCSSMathExpressionSiblingFunction(Other).FFunction;
end;

function TCSSMathExpressionSiblingFunction.IsMathFunction: Boolean;
begin
  Result := True;
end;

function TCSSMathExpressionSiblingFunction.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver;
  out Value: Double): Boolean;
begin
  if Resolver = nil then Value := 0 else Value := ComputeDouble(Resolver);
  { there is no element where it is 0 }
  Result := Value > 0;
end;

function TCSSMathExpressionSiblingFunction.ComputeDouble(Resolver: TCSSLengthResolver): Double;
begin
  if FFunction = TCSSValueID.kSiblingIndex then Result := Resolver.SiblingIndex else Result := Resolver.SiblingCount;
end;

function TCSSMathExpressionSiblingFunction.ToCalculationExpression(
  Resolver: TCSSLengthResolver): TCalculationExpressionNode;
begin
  Result := TCalculationExpressionNumberNode.Create(ComputeDouble(Resolver));
end;

function TCSSMathExpressionSiblingFunction.CssText: UnicodeString;
begin
  Result := GetCSSValueName(FFunction) + '()';
end;

function TCSSMathExpressionSiblingFunction.IsComputationallyIndependent: Boolean;
begin
  Result := False;
end;

function TCSSMathExpressionSiblingFunction.IsElementDependent: Boolean;
begin
  Result := True;
end;

function TCSSMathExpressionSiblingFunction.ResolvedUnitType: TUnitType;
begin
  Result := TUnitType.kNumber;
end;

{ TCSSMathExpressionOperation }

{ There is no node for a division: the caller has made a multiplication by an inverse of it. }
constructor TCSSMathExpressionOperation.CreateNew(Category: TCalculationResultCategory; const Operands: TNodes;
  Op: TCalculationOperator; const AType: TCSSMathType);
var Operand: TCSSMathExpressionNode;
begin
  inherited CreateNode(Category);
  Assert(Op <> TCalculationOperator.kDivide);
  FOperands := Operands;
  FOperator := Op;
  FType := AType;
  FHasNestedIntermediateResult := AType.IsIntermediateResult;
  if IsArithmeticOperation or (Op = TCalculationOperator.kCalcSize) then
    for Operand in Operands do
      if (Operand is TOperation) and TOperation(Operand).FHasNestedIntermediateResult then
        FHasNestedIntermediateResult := True;
end;

constructor TCSSMathExpressionOperation.CreateNew(Category: TCalculationResultCategory; const Operands: TNodes;
  Op: TCalculationOperator);
begin
  CreateNew(Category, Operands, Op, TCSSMathType.Create(TCalculationResultCategory.kCalcNumber));
end;

procedure TCSSMathExpressionOperation.Trace(Visitor: TVisitor);
var Operand: TCSSMathExpressionNode;
begin
  inherited Trace(Visitor);
  for Operand in FOperands do Visitor.Trace(Operand);
end;

function TCSSMathExpressionOperation.Copy: TCSSMathExpressionNode;
begin
  Result := TOperation.CreateNew(FCategory, FOperands, FOperator, FType);
end;

function TCSSMathExpressionOperation.Equals_(Other: TCSSMathExpressionNode): Boolean;
var
  Operation: TOperation;
  I: SizeInt;
begin
  Operation := TOperation(Other);
  if (FOperator <> Operation.FOperator) or (Length(FOperands) <> Length(Operation.FOperands)) then Exit(False);
  for I := 0 to High(FOperands) do
    if not Same(FOperands[I], Operation.FOperands[I]) then Exit(False);
  Result := True;
end;

function TCSSMathExpressionOperation.AllOperandsAreNumeric: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  for Operand in FOperands do
    if not (Operand is TNumeric) then Exit(False);
  Result := True;
end;

function TCSSMathExpressionOperation.IsAddOrSubtract: Boolean;
begin
  Result := FOperator in [TCalculationOperator.kAdd, TCalculationOperator.kSubtract];
end;

function TCSSMathExpressionOperation.IsMultiply: Boolean;
begin
  Result := FOperator = TCalculationOperator.kMultiply;
end;

function TCSSMathExpressionOperation.IsInvert: Boolean;
begin
  Result := FOperator = TCalculationOperator.kInvert;
end;

function TCSSMathExpressionOperation.IsArithmeticOperation: Boolean;
begin
  Result := IsAddOrSubtract or IsMultiply or IsInvert;
end;

function TCSSMathExpressionOperation.IsCalcSize: Boolean;
begin
  Result := FOperator = TCalculationOperator.kCalcSize;
end;

function TCSSMathExpressionOperation.IsMathFunction: Boolean;
begin
  { the others are written with calc() around them }
  Result := FOperator in [TCalculationOperator.kMin..TCalculationOperator.kRem, TCalculationOperator.kHypot,
    TCalculationOperator.kAbs, TCalculationOperator.kSign, TCalculationOperator.kProgress,
    TCalculationOperator.kCalcSize];
end;

{ The node as it stands, without putting anything together. Nil where the types do not fit. }
class function TCSSMathExpressionOperation.CreateArithmeticOperation(Left, Right: TCSSMathExpressionNode;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var
  NewType: TCSSMathType;
  Category: TCalculationResultCategory;
begin
  NewType := DetermineType(Left, Right, Op);
  Category := NewType.Category;
  if Category = TCalculationResultCategory.kCalcOther then Exit(nil);
  { a / b becomes a * (1 / b) }
  if Op = TCalculationOperator.kDivide then
  begin
    Right := CreateInvertFunction(Right);
    if (Left is TNumeric) and (Left.FCategory = TCalculationResultCategory.kCalcNumber) and
      (Left.DoubleValue = 1) then
      Exit(Right);
    Op := TCalculationOperator.kMultiply;
  end;
  Result := TOperation.CreateNew(Category, TNodes.Create(Left, Right), Op, NewType);
end;

{ Calculates at once what can be: 1px + 2px is 3px. Used by the parser for each operator it meets. }
class function TCSSMathExpressionOperation.CreateArithmeticOperationSimplified(Left, Right: TCSSMathExpressionNode;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var
  LeftUnit, RightUnit, Canonical: TUnitType;
  NumberSide, OtherSide: TCSSMathExpressionNode;
begin
  if IsClampKeywordLiteral(Left) or IsClampKeywordLiteral(Right) then Exit(nil);
  Result := MaybeDistributeArithmeticOperation(Left, Right, Op);
  if Result <> nil then Exit;
  if not (Left is TNumeric) or not (Right is TNumeric) then Exit(CreateArithmeticOperation(Left, Right, Op));
  if DetermineType(Left, Right, Op).IsIntermediateResult then Exit(CreateArithmeticOperation(Left, Right, Op));

  if (Left.FCategory = TCalculationResultCategory.kCalcNumber) and
    (Right.FCategory = TCalculationResultCategory.kCalcNumber) then
    Exit(TNumeric.Create(EvaluateOperator([Left.DoubleValue, Right.DoubleValue], Op), TUnitType.kNumber));

  if Op in [TCalculationOperator.kAdd, TCalculationOperator.kSubtract] then
  begin
    LeftUnit := Left.ResolvedUnitTypeForSimplification;
    RightUnit := Right.ResolvedUnitTypeForSimplification;
    if (Left.FCategory = Right.FCategory) and HasDoubleValue(LeftUnit) then
    begin
      if LeftUnit = RightUnit then
        Exit(TNumeric.Create(EvaluateOperator([Left.DoubleValue, Right.DoubleValue], Op), LeftUnit));
      Canonical := CanonicalUnit(LeftUnit);
      if (Canonical <> TUnitType.kUnknown) and (Canonical = CanonicalUnit(RightUnit)) then
        Exit(TNumeric.Create(EvaluateOperator([Left.DoubleValue * ConversionToCanonicalUnitsScaleFactor(LeftUnit),
          Right.DoubleValue * ConversionToCanonicalUnitsScaleFactor(RightUnit)], Op), Canonical));
    end;
  end
  else
  begin
    { One side must be a plain number, the other keeps its unit. }
    { 2px * 2px and 2px / 2px stay }
    if (Left.FCategory <> TCalculationResultCategory.kCalcNumber) and
      (Right.FCategory <> TCalculationResultCategory.kCalcNumber) then
      Exit(CreateArithmeticOperation(Left, Right, Op));
    if (Op = TCalculationOperator.kDivide) and (Right.FCategory <> TCalculationResultCategory.kCalcNumber) then
      Exit(nil);
    NumberSide := GetNumericLiteralSide(Left, Right);
    if NumberSide = Left then OtherSide := Right else OtherSide := Left;
    LeftUnit := OtherSide.ResolvedUnitTypeForSimplification;
    if HasDoubleValue(LeftUnit) then
      Exit(TNumeric.Create(EvaluateOperator([OtherSide.DoubleValue, NumberSide.DoubleValue], Op), LeftUnit));
  end;
  Result := CreateArithmeticOperation(Left, Right, Op);
end;

{ min(), max() and clamp(). }
class function TCSSMathExpressionOperation.CreateComparisonFunction(const Operands: TNodes;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var
  Category: TCalculationResultCategory;
  Values: array of Double;
  I: SizeInt;
begin
  if Op = TCalculationOperator.kClamp then
  begin
    { none is no limit }
    if IsNoneKeywordLiteral(Operands[1]) then Exit(nil);
    if IsNoneKeywordLiteral(Operands[0]) and IsNoneKeywordLiteral(Operands[2]) then Exit(Operands[1].Copy);
    if IsNoneKeywordLiteral(Operands[0]) then
      Exit(CreateComparisonFunction(TNodes.Create(Operands[1], Operands[2]), TCalculationOperator.kMin));
    if IsNoneKeywordLiteral(Operands[2]) then
      Exit(CreateComparisonFunction(TNodes.Create(Operands[0], Operands[1]), TCalculationOperator.kMax));
  end;
  Category := DetermineComparisonCategory(Operands);
  if Category = TCalculationResultCategory.kCalcOther then Exit(nil);
  if CanEagerlySimplify(Operands) then
  begin
    SetLength(Values, Length(Operands));
    for I := 0 to High(Operands) do Values[I] := CanonicalValue(Operands[I]);
    Exit(TNumeric.Create(EvaluateOperator(Values, Op), CanonicalUnit(Operands[0].ResolvedUnitType)));
  end;
  if Length(Operands) = 1 then Result := Operands[0].Copy
  else Result := TOperation.CreateNew(Category, Operands, Op);
end;

{ sin(), cos() and tan() take an angle or a number in radians, the others give an angle. }
class function TCSSMathExpressionOperation.CreateTrigonometricFunction(const Operands: TNodes;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var
  A, B: Double;
  First: TCalculationResultCategory;
begin
  First := Operands[0].FCategory;
  if Length(Operands) = 2 then
  begin
    if First <> Operands[1].FCategory then Exit(nil);
  end
  else if (First <> TCalculationResultCategory.kCalcNumber) and
    not ((First = TCalculationResultCategory.kCalcAngle) and (Op in kTrigonometricWithAngle)) then
    Exit(nil);
  if not CanEagerlySimplify(Operands) then
  begin
    if Op in kTrigonometricWithAngle then Result := TOperation.CreateNew(TCalculationResultCategory.kCalcNumber,
      Operands, Op)
    else Result := TOperation.CreateNew(TCalculationResultCategory.kCalcAngle, Operands, Op);
    Exit;
  end;
  A := CanonicalValue(Operands[0]);
  B := 0;
  if Op in kTrigonometricWithAngle then
  begin
    if First = TCalculationResultCategory.kCalcNumber then A := Rad2deg(A);
    Exit(TNumeric.Create(EvaluateTrigonometricFunction(Op, A), TUnitType.kNumber));
  end;
  if Op = TCalculationOperator.kAtan2 then B := CanonicalValue(Operands[1]);
  Result := TNumeric.Create(EvaluateTrigonometricFunction(Op, A, B), TUnitType.kDegrees);
end;

{ round(), mod() and rem(). }
class function TCSSMathExpressionOperation.CreateSteppedValueFunction(const Operands: TNodes;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var Category: TCalculationResultCategory;
begin
  Assert(Length(Operands) = 2);
  Category := DetermineComparisonCategory(Operands);
  if Category = TCalculationResultCategory.kCalcOther then Exit(nil);
  if CanEagerlySimplify(Operands) then
    Result := TNumeric.Create(EvaluateSteppedValueFunction(Op, CanonicalValue(Operands[0]),
      CanonicalValue(Operands[1])), CanonicalUnit(Operands[0].ResolvedUnitType))
  else Result := TOperation.CreateNew(Category, Operands, Op);
end;

{ pow(), sqrt(), hypot(), log() and exp(). Only hypot() takes and gives values with a unit. }
class function TCSSMathExpressionOperation.CreateExponentialFunction(const Operands: TNodes;
  Op: TCalculationOperator): TCSSMathExpressionNode;
var
  Category: TCalculationResultCategory;
  Values: array of Double;
  I: SizeInt;
  UnitType: TUnitType;
begin
  if Operands[0].IsCalcSize or (Operands[0].FCategory = TCalculationResultCategory.kCalcIntermediate) then Exit(nil);
  Category := DetermineComparisonCategory(Operands);
  if Category = TCalculationResultCategory.kCalcOther then Exit(nil);
  UnitType := TUnitType.kNumber;
  case Op of
    TCalculationOperator.kHypot: UnitType := CanonicalUnit(Operands[0].ResolvedUnitType);
    TCalculationOperator.kPow, TCalculationOperator.kLog:
      if Category <> TCalculationResultCategory.kCalcNumber then Exit(nil);
  end;
  if not CanEagerlySimplify(Operands) then
  begin
    { this is so in the original even for exp(1em) }
    if Op = TCalculationOperator.kExp then Category := TCalculationResultCategory.kCalcNumber;
    Exit(TOperation.CreateNew(Category, Operands, Op));
  end;
  if (Op in [TCalculationOperator.kExp, TCalculationOperator.kSqrt]) and
    (Category <> TCalculationResultCategory.kCalcNumber) then
    Exit(nil);
  SetLength(Values, Length(Operands));
  for I := 0 to High(Operands) do Values[I] := CanonicalValue(Operands[I]);
  Result := TNumeric.Create(EvaluateOperator(Values, Op), UnitType);
end;

{ abs() keeps the unit, sign() gives a number. }
class function TCSSMathExpressionOperation.CreateSignRelatedFunction(Operand: TCSSMathExpressionNode;
  Op: TCalculationOperator): TCSSMathExpressionNode;
begin
  if Operand.IsCalcSize or TypeOf_(Operand).IsIntermediateResult then Exit(nil);
  if Op = TCalculationOperator.kAbs then
  begin
    if CanEagerlySimplify(Operand) then
      Result := TNumeric.Create(Abs(CanonicalValue(Operand)), Operand.ResolvedUnitType)
    else Result := TOperation.CreateNew(Operand.FCategory, TNodes.Create(Operand), Op);
  end
  else if CanEagerlySimplify(Operand) then
    Result := TNumeric.Create(EvaluateSignFunction(CanonicalValue(Operand)), TUnitType.kNumber)
  else Result := TOperation.CreateNew(TCalculationResultCategory.kCalcNumber, TNodes.Create(Operand), Op);
end;

{ progress(value, from, to): how far a value is on the way. All three are of one kind. }
class function TCSSMathExpressionOperation.CreateProgressFunction(const Operands: TNodes): TCSSMathExpressionNode;
var
  Category: TCalculationResultCategory;
  Values: array[0..2] of Double;
  AllCanonical, AllSameUnit: Boolean;
  I: SizeInt;
begin
  Assert(Length(Operands) = 3);
  Category := Operands[0].FCategory;
  if Operands[0].IsCalcSize or (Category = TCalculationResultCategory.kCalcIntermediate) or
    (Category <> Operands[1].FCategory) or (Category <> Operands[2].FCategory) then
    Exit(nil);
  AllCanonical := True;
  AllSameUnit := True;
  for I := 0 to 2 do
  begin
    if not (Operands[I] is TNumeric) or not Operands[I].ComputeValueInCanonicalUnit(nil, Values[I]) then
      AllCanonical := False;
    if not (Operands[I] is TNumeric) or
      (Operands[I].ResolvedUnitTypeForSimplification <> Operands[0].ResolvedUnitTypeForSimplification) then
      AllSameUnit := False;
  end;
  { Such as three times em: the size of it does not matter for the quotient. }
  if AllSameUnit and not AllCanonical then
    for I := 0 to 2 do Values[I] := TNumeric(Operands[I]).FValue.FNumber;
  if AllCanonical or AllSameUnit then
    Result := TNumeric.Create(EvaluateOperator(Values, TCalculationOperator.kProgress), TUnitType.kNumber)
  else Result := TOperation.CreateNew(TCalculationResultCategory.kCalcNumber, Operands,
    TCalculationOperator.kProgress);
end;

{ One divided by the operand. Twice is the operand itself. }
class function TCSSMathExpressionOperation.CreateInvertFunction(
  Operand: TCSSMathExpressionNode): TCSSMathExpressionNode;
var
  Value: Double;
  Category: TCalculationResultCategory;
begin
  if not (Operand is TOperation) and (Operand.FCategory = TCalculationResultCategory.kCalcNumber) and
    Operand.ComputeValueInCanonicalUnit(nil, Value) and (Value <> 0) then
    Exit(TNumeric.Create(1 / Value, TUnitType.kNumber));
  if (Operand is TOperation) and TOperation(Operand).IsInvert then Exit(TOperation(Operand).FOperands[0].Copy);
  if Operand.FCategory = TCalculationResultCategory.kCalcNumber then
    Category := TCalculationResultCategory.kCalcNumber
  else Category := TCalculationResultCategory.kCalcIntermediate;
  Result := TOperation.CreateNew(Category, TNodes.Create(Operand), TCalculationOperator.kInvert, -TypeOf_(Operand));
end;

{ calc-size(auto, size * 2): the basis, and what is done with it. }
class function TCSSMathExpressionOperation.CreateCalcSizeOperation(Basis,
  Calculation: TCSSMathExpressionNode): TCSSMathExpressionNode;
const
  Lengths = [TCalculationResultCategory.kCalcLength, TCalculationResultCategory.kCalcPercent,
    TCalculationResultCategory.kCalcLengthFunction];
begin
  if not (Basis.FCategory in Lengths) or not (Calculation.FCategory in Lengths) or Calculation.IsCalcSize then
    Exit(nil);
  Result := TOperation.CreateNew(TCalculationResultCategory.kCalcLengthFunction, TNodes.Create(Basis, Calculation),
    TCalculationOperator.kCalcSize);
end;

{ The calculation itself, for numbers in one unit. }
class function TCSSMathExpressionOperation.EvaluateOperator(const Values: array of Double;
  Op: TCalculationOperator): Double;

  { -0 is less than 0 }
  function Lesser(A, B: Double): Double;
  begin
    if (A = 0) and (B = 0) and (SignBit(A) <> SignBit(B)) then Result := CopySign(0, -1) else Result := StdMin(A, B);
  end;

  function Greater(A, B: Double): Double;
  begin
    if (A = 0) and (B = 0) and (SignBit(A) <> SignBit(B)) then Result := 0 else Result := StdMax(A, B);
  end;

var
  Value: Double;
  I: SizeInt;
begin
  for Value in Values do
    if IsNan(Value) then Exit(Value);
  Result := Values[0];
  case Op of
    TCalculationOperator.kAdd: Result := Values[0] + Values[1];
    TCalculationOperator.kSubtract: Result := Values[0] - Values[1];
    TCalculationOperator.kMultiply: Result := Values[0] * Values[1];
    TCalculationOperator.kDivide: Result := Values[0] / Values[1];
    TCalculationOperator.kInvert: Result := 1 / Values[0];
    TCalculationOperator.kMin:
      for I := 1 to High(Values) do Result := Lesser(Result, Values[I]);
    TCalculationOperator.kMax:
      for I := 1 to High(Values) do Result := Greater(Result, Values[I]);
    TCalculationOperator.kClamp: Result := Greater(Values[0], Lesser(Values[1], Values[2]));
    TCalculationOperator.kRoundNearest..TCalculationOperator.kRem:
      Result := EvaluateSteppedValueFunction(Op, Values[0], Values[1]);
    TCalculationOperator.kLog:
      if Length(Values) = 2 then Result := StdLog2(Values[0]) / StdLog2(Values[1]) else Result := StdLog(Values[0]);
    TCalculationOperator.kExp: Result := Exp(Values[0]);
    TCalculationOperator.kSqrt: if Values[0] < 0 then Result := NaN else Result := Sqrt(Values[0]);
    TCalculationOperator.kHypot:
    begin
      Result := 0;
      for Value in Values do Result := StdHypot(Result, Value);
    end;
    TCalculationOperator.kAbs: Result := Abs(Values[0]);
    TCalculationOperator.kSign: Result := EvaluateSignFunction(Values[0]);
    TCalculationOperator.kProgress:
    begin
      Result := (Values[0] - Values[1]) / (Values[2] - Values[1]);
      if Result < 0 then Result := 0
      else if Result > 1 then Result := 1;
    end;
    { only where the calculation has no size in it }
    TCalculationOperator.kCalcSize: Result := Values[1];
    TCalculationOperator.kPow: Result := StdPow(Values[0], Values[1]);
    TCalculationOperator.kSin..TCalculationOperator.kAtan: Result := EvaluateTrigonometricFunction(Op, Values[0]);
    TCalculationOperator.kAtan2: Result := EvaluateTrigonometricFunction(Op, Values[0], Values[1]);
    else Assert(False, 'no style sheet has this operator');
  end;
end;

{ The same three times: here with the values as written, then in canonical units if possible, and below with a resolver
  that knows the sizes of fonts and window. }
function TCSSMathExpressionOperation.DoubleValue: Double;
var
  Values: array of Double;
  I: SizeInt;
begin
  SetLength(Values, Length(FOperands));
  for I := 0 to High(FOperands) do
  begin
    Values[I] := FOperands[I].DoubleValue;
    if (FOperator in kTrigonometricWithAngle) and
      (FOperands[I].FCategory = TCalculationResultCategory.kCalcNumber) then
      Values[I] := Rad2deg(Values[I]);
  end;
  Result := EvaluateOperator(Values, FOperator);
end;

function TCSSMathExpressionOperation.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver;
  out Value: Double): Boolean;
var
  Values: array of Double;
  I: SizeInt;
begin
  Value := 0;
  if FCategory in [TCalculationResultCategory.kCalcLengthFunction, TCalculationResultCategory.kCalcIdent,
    TCalculationResultCategory.kCalcPercentAngle] then
    Exit(False);
  SetLength(Values, Length(FOperands));
  for I := 0 to High(FOperands) do
  begin
    if not FOperands[I].ComputeValueInCanonicalUnit(Resolver, Values[I]) then Exit(False);
    { the original does not do this without a resolver }
    if (Resolver <> nil) and (FOperator in kTrigonometricWithAngle) and
      (FOperands[I].FCategory = TCalculationResultCategory.kCalcNumber) then
      Values[I] := Rad2deg(Values[I]);
  end;
  Value := EvaluateOperator(Values, FOperator);
  Result := True;
end;

function TCSSMathExpressionOperation.ComputeDouble(Resolver: TCSSLengthResolver): Double;
var
  Values: array of Double;
  I: SizeInt;
begin
  SetLength(Values, Length(FOperands));
  for I := 0 to High(FOperands) do
  begin
    Values[I] := FOperands[I].ComputeDouble(Resolver);
    if (FOperator in kTrigonometricWithAngle) and
      (FOperands[I].FCategory = TCalculationResultCategory.kCalcNumber) then
      Values[I] := Rad2deg(Values[I]);
  end;
  Result := EvaluateOperator(Values, FOperator);
end;

{ Fits for sums and for products with a number; everything else needs the whole expression. }
function TCSSMathExpressionOperation.ToPixelsAndPercent(Resolver: TCSSLengthResolver;
  out Value: TPixelsAndPercent): Boolean;
var
  Other: TPixelsAndPercent;
  NumberSide, OtherSide: TCSSMathExpressionNode;
begin
  Result := False;
  Value := TPixelsAndPercent.Create(0);
  if IsAddOrSubtract then
  begin
    if not FOperands[0].ToPixelsAndPercent(Resolver, Value) or not FOperands[1].ToPixelsAndPercent(Resolver, Other) then
      Exit;
    if FOperator = TCalculationOperator.kAdd then Value := Value + Other else Value := Value - Other;
    Result := True;
  end
  else if IsMultiply then
  begin
    NumberSide := GetNumericLiteralSide(FOperands[0], FOperands[1]);
    if NumberSide = nil then Exit;
    if NumberSide = FOperands[0] then OtherSide := FOperands[1] else OtherSide := FOperands[0];
    if not OtherSide.ToPixelsAndPercent(Resolver, Value) then Exit;
    Value := Value * Single(NumberSide.DoubleValue);
    Result := True;
  end;
end;

type
  TArithmeticTree = (kNotPure, kPure, kPureWithTypedLiteral);

{ is there only arithmetic, and are there seconds or the like in it, as in 1s * (1 / 1s)? }
function CheckArithmeticTree(Node: TCSSMathExpressionNode): TArithmeticTree;
var Operand: TCSSMathExpressionNode;
begin
  Result := TArithmeticTree.kPure;
  if Node is TCSSMathExpressionKeywordLiteral then Result := TArithmeticTree.kNotPure
  else if Node is TNumeric then
  begin
    if Node.FCategory in [TCalculationResultCategory.kCalcAngle..TCalculationResultCategory.kCalcResolution] then
      Result := TArithmeticTree.kPureWithTypedLiteral;
  end
  else if Node is TOperation then
  begin
    if not TOperation(Node).IsArithmeticOperation then Exit(TArithmeticTree.kNotPure);
    for Operand in TOperation(Node).FOperands do
      case CheckArithmeticTree(Operand) of
        TArithmeticTree.kNotPure: Exit(TArithmeticTree.kNotPure);
        TArithmeticTree.kPureWithTypedLiteral: Result := TArithmeticTree.kPureWithTypedLiteral;
      end;
  end;
end;

{ Lengths with percentages are left for the layout as an expression of its own kind. }
function TCSSMathExpressionOperation.ToCalculationExpression(Resolver: TCSSLengthResolver): TCalculationExpressionNode;
var
  Children: TCalculationExpressionNodes;
  Value: Double;
  I: SizeInt;
begin
  if (FCategory in [TCalculationResultCategory.kCalcNumber, TCalculationResultCategory.kCalcLength,
    TCalculationResultCategory.kCalcPercent]) and (CheckArithmeticTree(Self) = TArithmeticTree.kPureWithTypedLiteral)
    and ComputeValueInCanonicalUnit(Resolver, Value) then
    case FCategory of
      TCalculationResultCategory.kCalcNumber: Exit(TCalculationExpressionNumberNode.Create(ClampToFloat(Value)));
      TCalculationResultCategory.kCalcLength:
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(
          TPixelsAndPercent.Create(ClampToFloat(Value), 0, True, False)));
      else
        Exit(TCalculationExpressionPixelsAndPercentNode.Create(
          TPixelsAndPercent.Create(0, ClampToFloat(Value), False, True)));
    end;
  SetLength(Children, Length(FOperands));
  for I := 0 to High(FOperands) do Children[I] := FOperands[I].ToCalculationExpression(Resolver);
  if IsArithmeticOperation and FHasNestedIntermediateResult then
    Result := TCalculationExpressionOperationNode.Create(Children, FOperator)
  else Result := TCalculationExpressionOperationNode.CreateSimplified(Children, FOperator);
end;

function TCSSMathExpressionOperation.IsComputationallyIndependent: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  for Operand in FOperands do
    if not Operand.IsComputationallyIndependent then Exit(False);
  Result := True;
end;

function TCSSMathExpressionOperation.IsElementDependent: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  for Operand in FOperands do
    if Operand.IsElementDependent then Exit(True);
  Result := False;
end;

function TCSSMathExpressionOperation.MayHaveRelativeUnit: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  for Operand in FOperands do
    if Operand.MayHaveRelativeUnit then Exit(True);
  Result := False;
end;

procedure TCSSMathExpressionOperation.AccumulateLengthUnitTypes(var Types: TCSSUnitTypes);
var Operand: TCSSMathExpressionNode;
begin
  for Operand in FOperands do Operand.AccumulateLengthUnitTypes(Types);
end;

{ Does the value depend on a percentage? }
function TCSSMathExpressionOperation.HasPercentage: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  if FCategory = TCalculationResultCategory.kCalcPercent then Exit(True);
  if (FCategory <> TCalculationResultCategory.kCalcLengthFunction) or
    (FOperator = TCalculationOperator.kProgress) then
    Exit(False);
  if IsCalcSize then Exit(FOperands[0].HasPercentage);
  for Operand in FOperands do
    if Operand.HasPercentage then Exit(True);
  Result := False;
end;

function TCSSMathExpressionOperation.InvolvesLayout: Boolean;
var Operand: TCSSMathExpressionNode;
begin
  if inherited InvolvesLayout then Exit(True);
  for Operand in FOperands do
    if Operand.InvolvesLayout then Exit(True);
  Result := False;
end;

{ The unit of the result, kUnknown if there is no single one. }
function TCSSMathExpressionOperation.ResolvedUnitType: TUnitType;
var I: SizeInt;
begin
  case FCategory of
    TCalculationResultCategory.kCalcNumber: Exit(TUnitType.kNumber);
    TCalculationResultCategory.kCalcIdent: Exit(TUnitType.kIdent);
    TCalculationResultCategory.kCalcLengthFunction, TCalculationResultCategory.kCalcPercentAngle,
    TCalculationResultCategory.kCalcIntermediate, TCalculationResultCategory.kCalcOther:
      Exit(TUnitType.kUnknown);
  end;
  case FOperator of
    TCalculationOperator.kMultiply:
      if FOperands[0].FCategory = TCalculationResultCategory.kCalcNumber then
        Result := FOperands[1].ResolvedUnitType
      else if FOperands[1].FCategory = TCalculationResultCategory.kCalcNumber then
        Result := FOperands[0].ResolvedUnitType
      else Result := TUnitType.kUnknown;
    TCalculationOperator.kSign, TCalculationOperator.kProgress, TCalculationOperator.kPow, TCalculationOperator.kSin,
    TCalculationOperator.kCos, TCalculationOperator.kTan, TCalculationOperator.kLog, TCalculationOperator.kExp:
      Result := TUnitType.kNumber;
    TCalculationOperator.kAsin..TCalculationOperator.kAtan2: Result := TUnitType.kDegrees;
    TCalculationOperator.kCalcSize:
    begin
      Result := FOperands[1].ResolvedUnitType;
      if Result = TUnitType.kIdent then Result := TUnitType.kUnknown;
    end;
    else
    begin
      Result := FOperands[0].ResolvedUnitType;
      for I := 1 to High(FOperands) do
        if FOperands[I].ResolvedUnitType <> Result then Exit(TUnitType.kUnknown);
    end;
  end;
end;

function TCSSMathExpressionOperation.ConvertLiteralsFromPercentageToNumber: TCSSMathExpressionNode;
var
  Converted: TNodes;
  I: SizeInt;
  Category: TCalculationResultCategory;
begin
  SetLength(Converted, Length(FOperands));
  for I := 0 to High(FOperands) do Converted[I] := FOperands[I].ConvertLiteralsFromPercentageToNumber;
  Category := FCategory;
  if Category = TCalculationResultCategory.kCalcPercent then Category := TCalculationResultCategory.kCalcNumber;
  Result := TOperation.CreateNew(Category, Converted, FOperator, FType);
end;

{ Numbers first, then percentages, then the other units by their names, and at last what is no number.
  https://drafts.csswg.org/css-values-4/#sort-a-calculations-children }
function SortTerms(const Terms: TTerms): TTerms;

  { A string to compare by, built so that the groups follow each other. }
  function KeyOf(const Term: TTerm): UnicodeString;
  var UnitType: TUnitType;
  begin
    if not IsNumericNodeWithDoubleValue(Term.Node) then Exit(#$FFFF);
    UnitType := Term.Node.ResolvedUnitTypeForSimplification;
    case UnitType of
      TUnitType.kNumber: Result := '';
      TUnitType.kPercentage: Result := #1;
      else Result := #2 + ToAsciiLowerString(UnitTypeToString(UnitType));
    end;
  end;

var
  Keys: array of UnicodeString;
  Key: UnicodeString;
  I, J: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Terms));
  SetLength(Keys, Length(Terms));
  { those that are the same stay in their order }
  for I := 0 to High(Terms) do
  begin
    Key := KeyOf(Terms[I]);
    J := I;
    while (J > 0) and (Keys[J - 1] > Key) do
    begin
      Keys[J] := Keys[J - 1];
      Result[J] := Result[J - 1];
      Dec(J);
    end;
    Keys[J] := Key;
    Result[J] := Terms[I];
  end;
end;

function OperatorText(Op: TCalculationOperator): UnicodeString;
const
  Names: array[TCalculationOperator] of UnicodeString = ('+', '-', '*', '', '/', 'min', 'max', 'clamp', 'round',
    'round', 'round', 'round', 'mod', 'rem', 'log', 'exp', 'sqrt', 'hypot', 'abs', 'sign', 'progress',
    'container-progress', 'calc-size', 'media-progress', 'pow', 'sin', 'cos', 'tan', 'asin', 'acos', 'atan', 'atan2',
    'random');
begin
  Result := Names[Op];
end;

{ How a sum or product is written, in the order that the standard demands, with brackets. }
function TCSSMathExpressionOperation.SumOrProductText: UnicodeString;
var
  Terms: TTerms;
  Term: TTerm;
  I: SizeInt;
begin
  Terms := nil;
  if IsMultiply then CollectTerms(Self, TCalculationOperator.kMultiply, False, Terms)
  else CollectTerms(Self, TCalculationOperator.kAdd, False, Terms);
  { such as 1px * 1px }
  if Length(Terms) = 1 then
  begin
    Terms := nil;
    AddTerm(Terms, TCalculationOperator.kMultiply, FOperands[0]);
    AddTerm(Terms, FOperator, FOperands[1]);
  end
  else Terms := SortTerms(Terms);
  Result := '(' + MaybeNegateFirstNode(Terms[0]).CssText;
  for I := 1 to High(Terms) do
  begin
    Term := Terms[I];
    { a + -1px is a - 1px }
    if (Term.Op <> TCalculationOperator.kMultiply) and IsNumericNodeWithDoubleValue(Term.Node) and
      (Term.Node.DoubleValue < 0) then
    begin
      if Term.Op = TCalculationOperator.kAdd then Term.Op := TCalculationOperator.kSubtract
      else Term.Op := TCalculationOperator.kAdd;
      Term.Node := TNumeric.Create(-Term.Node.DoubleValue, Term.Node.ResolvedUnitType);
    end;
    Result := Result + #32 + OperatorText(Term.Op) + #32 + Term.Node.CssText;
  end;
  Result := Result + ')';
end;

{ within a function there are no parentheses around everything }
function TextWithoutParentheses(Node: TCSSMathExpressionNode): UnicodeString;
begin
  Result := Node.CssText;
  if (Result <> '') and (Result[1] = '(') then Result := System.Copy(Result, 2, Length(Result) - 2);
end;

function TCSSMathExpressionOperation.CssText: UnicodeString;

  { round(a) is round(a, 1) }
  function StepIsDefault: Boolean;
  begin
    Result := (FOperands[0].FCategory = TCalculationResultCategory.kCalcNumber) and (FOperands[1] is TNumeric) and
      TNumeric(FOperands[1]).FValue.IsNumber and (TNumeric(FOperands[1]).FValue.FNumber = 1);
  end;

var I: SizeInt;
begin
  if IsAddOrSubtract or IsMultiply then Exit(SumOrProductText);
  if IsInvert then Exit('(1 / ' + FOperands[0].CssText + ')');
  Result := OperatorText(FOperator) + '(';
  case FOperator of
    TCalculationOperator.kRoundUp: Result := Result + 'up, ';
    TCalculationOperator.kRoundDown: Result := Result + 'down, ';
    TCalculationOperator.kRoundToZero: Result := Result + 'to-zero, ';
  end;
  for I := 0 to High(FOperands) do
  begin
    if (I = 1) and (FOperator in [TCalculationOperator.kRoundNearest..TCalculationOperator.kRoundToZero]) and
      StepIsDefault then
      Break;
    if I > 0 then Result := Result + ', ';
    Result := Result + TextWithoutParentheses(FOperands[I]);
  end;
  Result := Result + ')';
end;

{ TCSSMathFunctionValue }

class function TCSSMathFunctionValue.Create(Expression: TCSSMathExpressionNode;
  Range: TCSSValueRange): TCSSMathFunctionValue;
begin
  if Expression = nil then Result := nil else Result := TCSSMathFunctionValue.CreateNew(Expression, Range);
end;

class function TCSSMathFunctionValue.Create(const Length: TLength; Zoom: Single): TCSSMathFunctionValue;
var Calculation: TCalculationValue;
begin
  Calculation := Length.GetCalculationValue.Zoom(1 / Double(Zoom));
  Result := Create(TCSSMathExpressionNode.Create(Calculation), ValueRangeForLengthValueRange(Calculation.ValueRange));
end;

constructor TCSSMathFunctionValue.CreateNew(Expression: TCSSMathExpressionNode; Range: TCSSValueRange);
begin
  inherited Create;
  FExpression := Expression;
  FRange := Range;
end;

procedure TCSSMathFunctionValue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FExpression);
end;

function TCSSMathFunctionValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FExpression.SameAs(TCSSMathFunctionValue(Other).FExpression);
end;

function TCSSMathFunctionValue.CssText: UnicodeString;
begin
  Result := FExpression.CssText;
  if FExpression.IsMathFunction then Exit;
  if (Result <> '') and (Result[1] = '(') then Result := 'calc' + Result else Result := 'calc(' + Result + ')';
end;

function TCSSMathFunctionValue.Category: TCalculationResultCategory;
begin
  Result := FExpression.FCategory;
end;

function TCSSMathFunctionValue.MayHaveRelativeUnit: Boolean;
begin
  Result := FExpression.MayHaveRelativeUnit;
end;

function TCSSMathFunctionValue.IsNumber: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcNumber;
end;

function TCSSMathFunctionValue.IsInteger: Boolean;
begin
  Result := IsNumber;
end;

function TCSSMathFunctionValue.IsLength: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcLength;
end;

function TCSSMathFunctionValue.IsPx: Boolean;
begin
  Result := IsLength;
end;

function TCSSMathFunctionValue.IsPercentage: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcPercent;
end;

function TCSSMathFunctionValue.IsAngle: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcAngle;
end;

function TCSSMathFunctionValue.IsTime: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcTime;
end;

function TCSSMathFunctionValue.IsResolution: Boolean;
begin
  Result := Category = TCalculationResultCategory.kCalcResolution;
end;

function TCSSMathFunctionValue.IsFlex: Boolean;
begin
  Result := False;
end;

function TCSSMathFunctionValue.HasPercentage: Boolean;
begin
  Result := FExpression.HasPercentage;
end;

function TCSSMathFunctionValue.InvolvesLayout: Boolean;
begin
  Result := FExpression.InvolvesLayout;
end;

function TCSSMathFunctionValue.IsResolvableBeforeLayout: Boolean;
begin
  Result := Category <> TCalculationResultCategory.kCalcLengthFunction;
end;

function TCSSMathFunctionValue.IsComputationallyIndependent: Boolean;
begin
  Result := FExpression.IsComputationallyIndependent;
end;

function TCSSMathFunctionValue.IsElementDependent: Boolean;
begin
  Result := FExpression.IsElementDependent;
end;

procedure TCSSMathFunctionValue.AccumulateLengthUnitTypes(var Types: TCSSUnitTypes);
begin
  FExpression.AccumulateLengthUnitTypes(Types);
end;

function TCSSMathFunctionValue.ClampToPermittedRange(Value: Double): Double;
begin
  if IsNan(Value) then Value := 0;
  case FRange of
    TCSSValueRange.kNonNegative, TCSSValueRange.kNonNegativeInteger: Value := StdMax(Value, 0.0);
    TCSSValueRange.kPositiveInteger: Value := StdMax(Value, 1.0);
  end;
  if FRange in [TCSSValueRange.kInteger..TCSSValueRange.kPositiveInteger] then
    { from 2 to the 52nd on there are no fractions }
    if Abs(Value) < 4503599627370496 then Value := Floor64(Value + 0.5);
  Result := Value;
end;

function TCSSMathFunctionValue.ComputeLengthDouble(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsLength and not HasPercentage);
  Result := ClampToPermittedRange(FExpression.ComputeDouble(Resolver));
end;

function TCSSMathFunctionValue.DegreesOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsAngle);
  Result := ClampToPermittedRange(FExpression.ComputeDouble(Resolver));
end;

function TCSSMathFunctionValue.SecondsOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsTime);
  Result := ClampToPermittedRange(FExpression.ComputeDouble(Resolver));
end;

function TCSSMathFunctionValue.DotsPerPixelOf(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsResolution);
  Result := ClampToPermittedRange(FExpression.ComputeDouble(Resolver));
end;

function TCSSMathFunctionValue.ToCalcValue(Resolver: TCSSLengthResolver): TCalculationValue;
begin
  Result := FExpression.ToCalcValue(Resolver, ConversionToLengthValueRange(FRange),
    FAllowsNegativePercentageReference);
end;

function TCSSMathFunctionValue.ConvertToLength(Resolver: TCSSLengthResolver): TLength;
begin
  if IsResolvableLength then Result := TLength.FromPixels(ClampToCSSLengthRange(ComputeLengthDouble(Resolver)))
  else if IsPercentage and not FAllowsNegativePercentageReference then
    Result := TLength.FromPercent(ComputePercentage(Resolver))
  else Result := TLength.Create(ToCalcValue(Resolver));
end;

function TCSSMathFunctionValue.ComputeInteger(Resolver: TCSSLengthResolver): LongInt;
begin
  Assert(IsNumber);
  Result := ClampToInteger(ClampToPermittedRange(FExpression.ComputeDouble(Resolver)));
end;

function TCSSMathFunctionValue.ComputeNumber(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsNumber or IsPercentage);
  Result := ClampToPermittedRange(FExpression.ComputeDouble(Resolver));
  if IsPercentage then Result := Result / 100;
  Result := ClampCSSDouble(Result);
end;

function TCSSMathFunctionValue.ComputePercentage(Resolver: TCSSLengthResolver): Double;
begin
  Assert(IsPercentage);
  Result := ClampCSSDouble(ClampToPermittedRange(FExpression.ComputeDouble(Resolver)));
end;

function TCSSMathFunctionValue.ComputeValueInCanonicalUnit(Resolver: TCSSLengthResolver): Double;
var Found: Boolean;
begin
  Assert(IsResolvableBeforeLayout);
  Found := FExpression.ComputeValueInCanonicalUnit(Resolver, Result);
  Assert(Found);
  Result := ClampToPermittedRange(Result);
end;

function TCSSMathFunctionValue.GetValueIfKnown(out Value: Double): Boolean;
begin
  Result := FExpression.ComputeValueInCanonicalUnit(nil, Value);
  if Result then Value := ClampToPermittedRange(ClampCSSDouble(Value));
end;

end.
