{ css_math_expression_node_unittest - after Chromium 150's
  third_party/blink/renderer/core/css/css_math_expression_node_test.cc and
  css_primitive_value_test.cc, and tests written for BLAISE. Copyright (C) 2011
  Google Inc., Copyright 2017 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  Left out, as what they test is: AddToLengthUnitValues, CSSLengthArrayUnits and
  CSSPrimitiveValueOperations (for animations), RefCount (a length here is not
  counted), IdentifierLiteralConversion, InvalidRandomFunction, ValidRandomFunction
  and ContainerProgressTreeScope (experiments). }
unit css_math_expression_node_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blink.heap, blink.css_unit_type, blink.css_value_keywords, blink.math_functions, blink.length,
  blink.css_length_resolver, blink.css_tokenizer, blink.css_value, blink.css_primitive_value,
  blink.css_math_expression_node_parser;

type
  TNumeric = TCSSMathExpressionNumericLiteral;
  TOperation = TCSSMathExpressionOperation;
  TNode = TCSSMathExpressionNode;

  { all fonts are 10 pixels high, and the window is 100 by 100 }
  TResolver = class(TCSSLengthResolver)
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  public
    function SiblingIndex: LongInt; override;
    function SiblingCount: LongInt; override;
  end;

  TWithResolver = procedure(Resolver: TCSSLengthResolver);

function TResolver.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
begin
  Result := 10 * Zoom;
end;

function TResolver.ViewportWidth(Kind: TViewportKind): Double;
begin
  Result := 100;
end;

function TResolver.ViewportHeight(Kind: TViewportKind): Double;
begin
  Result := 100;
end;

function TResolver.ContainerWidth: Double;
begin
  Result := 100;
end;

function TResolver.ContainerHeight: Double;
begin
  Result := 100;
end;

function TResolver.IsHorizontalWritingMode: Boolean;
begin
  Result := True;
end;

{ as if it was the third of seven children }
function TResolver.SiblingIndex: LongInt;
begin
  Result := 3;
end;

function TResolver.SiblingCount: LongInt;
begin
  Result := 7;
end;

{ the tests need a resolver, which is freed whatever happens }
procedure WithResolver(Zoom: Single; Proc: TWithResolver);
var Resolver: TResolver;
begin
  Resolver := TResolver.Create(Zoom);
  try
    Proc(Resolver);
  finally
    Resolver.Free;
  end;
end;

{ reads what is in a calc() }
function Parse(const Text: UnicodeString; Flags: TMathParsingFlags = [TMathParsingFlag.kAllowPercent];
  const Channels: TCSSColorChannelMap = nil): TNode;
var Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Result := ParseMathFunction(TCSSValueID.kCalc, Stream, Flags, Channels);
end;

{ as a value of a property that takes everything }
function ParseValue(const Text: UnicodeString): TCSSPrimitiveValue;
begin
  Result := TCSSMathFunctionValue.Create(Parse(Text), TCSSValueRange.kAll);
end;

function Number(Value: Double; UnitType: TUnitType): TCSSNumericLiteralValue;
begin
  Result := TCSSNumericLiteralValue.Create(Value, UnitType);
end;

{ a calculation that adds two values of different units }
function Sum(A: Double; UnitA: TUnitType; B: Double; UnitB: TUnitType): TCSSPrimitiveValue;
begin
  Result := TCSSMathFunctionValue.Create(TOperation.CreateArithmeticOperation(TNumeric.Create(A, UnitA),
    TNumeric.Create(B, UnitB), TCalculationOperator.kAdd), TCSSValueRange.kAll);
end;

{ one whose result must not be less than 0 }
function NonNegativeDifference(A: Double; UnitA: TUnitType; B: Double; UnitB: TUnitType): TCSSPrimitiveValue;
begin
  Result := TCSSMathFunctionValue.Create(TOperation.CreateArithmeticOperation(TNumeric.Create(A, UnitA),
    TNumeric.Create(B, UnitB), TCalculationOperator.kSubtract), TCSSValueRange.kNonNegative);
end;

{ of css_math_expression_node_test.cc }

{ a sum of pixels and percent is the simplest kind of calculation }
procedure AccumulatePixelsAndPercent(Resolver: TCSSLengthResolver);

  function Value(A: Double; UnitType: TUnitType): TNode;
  begin
    Result := TNumeric.Create(A, UnitType);
  end;

  function Make(Left, Right: TNode; Op: TCalculationOperator): TNode;
  begin
    Result := TOperation.CreateArithmeticOperation(Left, Right, Op);
  end;

  procedure Check(Node: TNode; Pixels, Percent: Double);
  var
    Expression: TCalculationExpressionNode;
    Simple: TPixelsAndPercent;
  begin
    Expression := Node.ToCalculationExpression(Resolver);
    { it became the simple kind, and not a tree }
    EXPECT_TRUE(Expression is TCalculationExpressionPixelsAndPercentNode);
    Simple := TCalculationExpressionPixelsAndPercentNode(Expression).Value;
    EXPECT_DOUBLE_EQ(Pixels, Simple.Pixels);
    EXPECT_DOUBLE_EQ(Percent, Simple.Percent);
    EXPECT_TRUE(Node.ToPixelsAndPercent(Resolver, Simple));
    EXPECT_DOUBLE_EQ(Pixels, Simple.Pixels);
    EXPECT_DOUBLE_EQ(Percent, Simple.Percent);
  end;

begin
  { the zoom is 5, so all lengths are five times as long }
  Check(Value(10, TUnitType.kPixels), 50, 0);
  Check(Make(Value(10, TUnitType.kPixels), Value(20, TUnitType.kPixels), TCalculationOperator.kAdd), 150, 0);
  Check(Make(Value(1, TUnitType.kInches), Value(2, TUnitType.kNumber), TCalculationOperator.kMultiply), 960, 0);
  Check(Make(
    Make(Value(50, TUnitType.kPixels), Value(0.25, TUnitType.kNumber), TCalculationOperator.kMultiply),
    Make(Value(20, TUnitType.kPixels), Value(40, TUnitType.kPercentage), TCalculationOperator.kSubtract),
    TCalculationOperator.kSubtract), -37.5, 40);
end;

procedure CSSCalculationValue_AccumulatePixelsAndPercent;
begin
  WithResolver(5, AccumulatePixelsAndPercent);
end;

{ https://bugs.chromium.org/p/chromium/issues/detail?id=1211283 }
procedure CSSMathExpressionNode_TestParseDeeplyNestedExpression;
const
  Kinds: array[0..3] of UnicodeString = ('calc(1px', 'min(1px, 1px', 'max(1px, 1px', 'clamp(1px, 1px, 1px');
  Depths: array[0..4] of LongInt = (1, 10, kMaxExpressionDepth - 1, kMaxExpressionDepth, kMaxExpressionDepth + 1);
var
  Kind, Text: UnicodeString;
  Depth, I: LongInt;
  Node: TNode;
begin
  for Kind in Kinds do
    for Depth in Depths do
    begin
      Text := Kind;
      for I := 2 to Depth do Text := Text + ' + ' + Kind;
      for I := 1 to Depth do Text := Text + ')';
      Node := Parse(Text);
      EXPECT_EQ(Depth < kMaxExpressionDepth, Node <> nil);
      if Node <> nil then EXPECT_FALSE(Node.HasPercentage);
    end;
end;

{ the same number from the parser and from what the layout uses }
procedure CheckNumber(Resolver: TCSSLengthResolver; const Text: UnicodeString; Wanted: Double;
  CanHavePercentage: Boolean = False);
var Node: TNode;
begin
  Node := Parse(Text);
  EXPECT_TRUE(Node <> nil, string(Text));
  if Node = nil then Exit;
  EXPECT_DOUBLE_EQ(Wanted, Node.DoubleValue, string(Text));
  EXPECT_DOUBLE_EQ(Wanted, Node.ToCalculationExpression(Resolver).Evaluate(kMaxFloat), string(Text));
  if not CanHavePercentage then EXPECT_FALSE(Node.HasPercentage);
end;

{ rounding to steps, and what is left over }
procedure SteppedValueFunctions(Resolver: TCSSLengthResolver);
begin
  CheckNumber(Resolver, 'round(10, 10)', 10);
  CheckNumber(Resolver, 'calc(round(up, 101, 10))', 110);
  CheckNumber(Resolver, 'calc(round(down, 106, 10))', 100);
  { mod and rem differ only for numbers below 0 }
  CheckNumber(Resolver, 'mod(18,5)', 3);
  CheckNumber(Resolver, 'rem(18,5)', 3);
end;

procedure CSSMathExpressionNode_TestSteppedValueFunctions;
begin
  WithResolver(1, SteppedValueFunctions);
end;

{ there and back }
procedure SteppedValueFunctionsToCalculationExpression(Resolver: TCSSLengthResolver);
var
  Op: TCalculationOperator;
  Node: TNode;
  Expression: TCalculationExpressionNode;
begin
  for Op := TCalculationOperator.kRoundNearest to TCalculationOperator.kRem do
  begin
    Node := TOperation.CreateSteppedValueFunction(TCSSMathExpressionNodes.Create(
      TNumeric.Create(1, TUnitType.kEms), TNumeric.Create(10, TUnitType.kPixels)), Op);
    EXPECT_TRUE(Node is TOperation);
    Expression := Node.ToCalculationExpression(Resolver);
    if Op in [TCalculationOperator.kMod, TCalculationOperator.kRem] then
      EXPECT_DOUBLE_EQ(0, Expression.Evaluate(kMaxFloat))
    else EXPECT_DOUBLE_EQ(10, Expression.Evaluate(kMaxFloat));
    EXPECT_TRUE(TNode.Create(Expression) <> nil);
  end;
end;

procedure CSSMathExpressionNode_TestSteppedValueFunctionsToCalculationExpression;
begin
  WithResolver(1, SteppedValueFunctionsToCalculationExpression);
end;

{ percent are not known yet, so the function is written back as it was }
procedure CSSMathExpressionNode_TestSteppedValueFunctionsSerialization;
const
  Texts: array[0..5] of UnicodeString = ('round(10%, 10%)', 'round(up, 10%, 10%)', 'round(down, 10%, 10%)',
    'round(to-zero, 10%, 10%)', 'mod(10%, 10%)', 'rem(10%, 10%)');
var Text: UnicodeString;
begin
  for Text in Texts do EXPECT_EQ(Text, Parse(Text).CssText);
end;

{ roots, powers and logarithms }
procedure ExponentialFunctions(Resolver: TCSSLengthResolver);
begin
  CheckNumber(Resolver, 'hypot(3, 4)', 5);
  CheckNumber(Resolver, 'log(100, 10)', 2);
  CheckNumber(Resolver, 'sqrt(144)', 12);
  CheckNumber(Resolver, 'exp(0)', 1);
  CheckNumber(Resolver, 'pow(2, 2)', 4);
end;

procedure CSSMathExpressionNode_TestExponentialFunctions;
begin
  WithResolver(1, ExponentialFunctions);
end;

{ what can be calculated only later stays as it is }
procedure CSSMathExpressionNode_TestExponentialFunctionsSerialization;
begin
  EXPECT_EQ('hypot(3em, 4rem)', Parse('hypot(3em, 4rem)').CssText);
  EXPECT_FALSE(Parse('hypot(3em, 4rem)').HasPercentage);
  EXPECT_EQ('hypot(3%, 4%)', Parse('hypot(3%, 4%)').CssText);
  EXPECT_TRUE(Parse('hypot(3%, 4%)').HasPercentage);
  EXPECT_EQ('hypot(hypot(3%, 4%), 5em)', Parse('hypot(hypot(3%, 4%), 5em)').CssText);
  EXPECT_TRUE(Parse('hypot(hypot(3%, 4%), 5em)').HasPercentage);
end;

{ 30 and 40 pixels, once em is known }
procedure ExponentialFunctionsToCalculationExpression(Resolver: TCSSLengthResolver);
var Expression: TCalculationExpressionNode;
begin
  Expression := Parse('hypot(3em, 40px)').ToCalculationExpression(Resolver);
  EXPECT_DOUBLE_EQ(50, Expression.Evaluate(kMaxFloat));
  EXPECT_TRUE(TNode.Create(Expression) <> nil);
end;

procedure CSSMathExpressionNode_TestExponentialFunctionsToCalculationExpression;
begin
  WithResolver(1, ExponentialFunctionsToCalculationExpression);
end;

{ a part of a colour by its name, there and back }
procedure ColorChannelKeywordConversion(Resolver: TCSSLengthResolver);
var
  Node, Back: TNode;
  Expression: TCalculationExpressionNode;
begin
  Node := TCSSMathExpressionKeywordLiteral.Create(TCSSValueID.kAlpha, TKeywordLiteralContext.kColorChannel);
  EXPECT_TRUE(Node.Category = TCalculationResultCategory.kCalcNumber);
  Expression := Node.ToCalculationExpression(Resolver);
  EXPECT_TRUE((Expression as TCalculationExpressionColorChannelKeywordNode).Value = TColorChannelKeyword.kAlpha);
  Back := TNode.Create(Expression);
  EXPECT_TRUE(Back.SameAs(Node));
end;

procedure CSSMathExpressionNode_ColorChannelKeywordConversion;
begin
  WithResolver(1, ColorChannelKeywordConversion);
end;

{ how far a value is between two others, from 0 to 1 }
procedure ProgressNotation(Resolver: TCSSLengthResolver);
begin
  CheckNumber(Resolver, 'progress(1px, 0px, 4px)', 0.25);
  CheckNumber(Resolver, 'progress(10deg, 0deg, 10deg)', 1);
  { it does not go below 0 or above 1 }
  CheckNumber(Resolver, 'progress(progress(10%, 0%, 40%) * 1px, 0.5px, 1px)', 0);
end;

procedure CSSMathExpressionNode_TestProgressNotation;
begin
  WithResolver(1, ProgressNotation);
end;

{ other functions within it, with percent }
procedure ProgressNotationComplex(Resolver: TCSSLengthResolver);
var Node: TNode;
begin
  Node := Parse('progress(abs(5%), hypot(3%, 4%), 10%)');
  EXPECT_TRUE(Node is TOperation);
  EXPECT_TRUE(Abs(Node.ToCalculationExpression(Resolver).Evaluate(kMaxFloat)) < 0.001);
end;

procedure CSSMathExpressionNode_TestProgressNotationComplex;
begin
  WithResolver(1, ProgressNotationComplex);
end;

{ the old way to write it, and units that do not fit together }
procedure CSSMathExpressionNode_TestInvalidProgressNotation;
begin
  EXPECT_TRUE(Parse('progress(1px from 0px to 4px)') = nil);
  EXPECT_TRUE(Parse('progress(1%, 0px, 4px)') = nil);
  EXPECT_TRUE(Parse('progress(10deg from 0 to 10deg)') = nil);
end;

{ a function of percent that gives a plain number }
procedure FunctionsWithNumberReturn(Resolver: TCSSLengthResolver);

  procedure Check(const Text, Serialized: UnicodeString; Category: TCalculationResultCategory; Wanted: Double);
  var
    Node: TNode;
    Expression: TCalculationExpressionNode;
  begin
    Node := Parse(Text);
    EXPECT_EQ(Serialized, Node.CssText);
    EXPECT_TRUE(Node.Category = Category);
    EXPECT_TRUE(Node is TOperation);
    Expression := Node.ToCalculationExpression(Resolver);
    EXPECT_TRUE(Expression is TCalculationExpressionOperationNode);
    EXPECT_DOUBLE_EQ(Wanted, Expression.Evaluate(100));
    EXPECT_EQ(Serialized, TNode.Create(Expression).CssText);
  end;

begin
  Check('10 * sign(10%)', '(10 * sign(10%))', TCalculationResultCategory.kCalcNumber, 10);
  Check('10px * sign(10%)', '(10px * sign(10%))', TCalculationResultCategory.kCalcLength, 10);
  Check('10 + 2 * (1 + sign(10%))', '(10 + (2 * (1 + sign(10%))))', TCalculationResultCategory.kCalcNumber, 14);
end;

procedure CSSMathExpressionNode_TestFunctionsWithNumberReturn;
begin
  WithResolver(1, FunctionsWithNumberReturn);
end;

{ the channels of hsl(240 50 75) }
function HslChannels(HasValues: Boolean): TCSSColorChannelMap;
const
  IDs: array[0..3] of TCSSValueID = (TCSSValueID.kH, TCSSValueID.kS, TCSSValueID.kL, TCSSValueID.kAlpha);
  Values: array[0..3] of Double = (240, 50, 75, 1);
var I: LongInt;
begin
  Result := nil;
  SetLength(Result, 4);
  for I := 0 to 3 do
  begin
    Result[I].ID := IDs[I];
    Result[I].HasValue := HasValues;
    Result[I].Value := Values[I];
  end;
end;

{ the parts are known, so the calculation is done at once }
procedure ColorChannelExpressionWithSubstitution(Resolver: TCSSLengthResolver);
var
  Node: TNode;
  Expression: TCalculationExpressionNode;
begin
  Node := Parse('h / 2', [], HslChannels(True));
  EXPECT_TRUE(Node.Category = TCalculationResultCategory.kCalcNumber);
  EXPECT_TRUE(Node is TNumeric);
  Expression := Node.ToCalculationExpression(Resolver);
  EXPECT_TRUE(Expression is TCalculationExpressionNumberNode);
  EXPECT_DOUBLE_EQ(120, Expression.Evaluate(kMaxFloat));
end;

procedure CSSMathExpressionNode_TestColorChannelExpressionWithSubstitution;
begin
  WithResolver(1, ColorChannelExpressionWithSubstitution);
end;

{ hsl has no part that is called r }
procedure CSSMathExpressionNode_TestColorChannelExpressionWithInvalidChannelName;
begin
  EXPECT_TRUE(Parse('r / 2', [], HslChannels(True)) = nil);
end;

{ the parts are not known yet, so their names stay in the tree }
procedure ColorChannelExpressionWithoutSubstitution(Resolver: TCSSLengthResolver);
var
  Node, Keyword: TNode;
  Expression, Inner: TCalculationExpressionOperationNode;
begin
  Node := Parse('(h / 360) * 360deg', [], HslChannels(False));
  EXPECT_TRUE(Node.Category = TCalculationResultCategory.kCalcAngle);
  Keyword := ((Node as TOperation).Operands[0] as TOperation).Operands[0];
  EXPECT_TRUE((Keyword as TCSSMathExpressionKeywordLiteral).Value = TCSSValueID.kH);
  EXPECT_TRUE(TCSSMathExpressionKeywordLiteral(Keyword).Context = TKeywordLiteralContext.kColorChannel);

  Expression := Node.ToCalculationExpression(Resolver) as TCalculationExpressionOperationNode;
  EXPECT_TRUE(Expression.CalculationOperator = TCalculationOperator.kMultiply);
  EXPECT_TRUE(Length(Expression.Children) = 2);
  Inner := Expression.Children[0] as TCalculationExpressionOperationNode;
  { dividing became multiplying with the reciprocal }
  EXPECT_TRUE(Inner.CalculationOperator = TCalculationOperator.kMultiply);
  EXPECT_TRUE(Length(Inner.Children) = 2);
  EXPECT_TRUE((Inner.Children[0] as TCalculationExpressionColorChannelKeywordNode).Value = TColorChannelKeyword.kH);
  EXPECT_DOUBLE_EQ(Single(1 / 360), (Inner.Children[1] as TCalculationExpressionNumberNode).Value);
  EXPECT_DOUBLE_EQ(360, (Expression.Children[1] as TCalculationExpressionPixelsAndPercentNode).Value.Pixels);
end;

procedure CSSMathExpressionNode_TestColorChannelExpressionWithoutSubstitution;
begin
  WithResolver(1, ColorChannelExpressionWithoutSubstitution);
end;

const
  kNumber = TCalculationResultCategory.kCalcNumber;
  kLength = TCalculationResultCategory.kCalcLength;
  kPercent = TCalculationResultCategory.kCalcPercent;
  kAngle = TCalculationResultCategory.kCalcAngle;
  kPercentAngle = TCalculationResultCategory.kCalcPercentAngle;
  kIntermediate = TCalculationResultCategory.kCalcIntermediate;
  kOther = TCalculationResultCategory.kCalcOther;

{ the order must not matter for a sum }
procedure CheckTypeSum(A, B: TCalculationResultCategory; IsValid: Boolean; Wanted: TCalculationResultCategory);
var X, Y: TCSSMathType;
begin
  X := TCSSMathType.Create(A) + TCSSMathType.Create(B);
  Y := TCSSMathType.Create(B) + TCSSMathType.Create(A);
  EXPECT_EQ(IsValid, X.IsValid);
  EXPECT_EQ(IsValid, Y.IsValid);
  EXPECT_TRUE(X.Category = Wanted);
  EXPECT_TRUE(Y.Category = Wanted);
end;

{ a length and percent can be added, but not a length and a number }
procedure CSSMathExpressionNode_CSSMathTypeSum;
begin
  CheckTypeSum(kNumber, kLength, False, kOther);
  CheckTypeSum(kNumber, kPercent, False, kOther);
  CheckTypeSum(kPercent, kLength, True, TCalculationResultCategory.kCalcLengthFunction);
  CheckTypeSum(kNumber, kNumber, True, kNumber);
  CheckTypeSum(kLength, kLength, True, kLength);
  CheckTypeSum(kPercent, kPercent, True, kPercent);
end;

{ units are multiplied and cancelled like numbers }
procedure CSSMathExpressionNode_CSSMathTypeProduct;
var N, L, P: TCSSMathType;
begin
  N := TCSSMathType.Create(kNumber);
  L := TCSSMathType.Create(kLength);
  P := TCSSMathType.Create(kPercent);
  EXPECT_TRUE((N * N).Category = kNumber);
  EXPECT_TRUE((N * N / N).Category = kNumber);
  EXPECT_TRUE((N * L).Category = kLength);
  EXPECT_TRUE((L / N).Category = kLength);
  EXPECT_TRUE((L / L).Category = kNumber);
  EXPECT_TRUE((L / L * L).Category = kLength);
  EXPECT_TRUE((L * L / L).Category = kLength);
  EXPECT_TRUE((L * L / L / L).Category = kNumber);
  EXPECT_TRUE((L * L / (L * L)).Category = kNumber);
  EXPECT_TRUE((L * (L / L) * N).Category = kLength);
  { a square of a length is allowed on the way, but not as a result }
  EXPECT_TRUE((L * L).Category = kIntermediate);
  EXPECT_TRUE((P * L).Category = kIntermediate);
  EXPECT_TRUE((P * P).Category = kIntermediate);
  EXPECT_TRUE((N / L).Category = kIntermediate);
end;

{ sums and products together }
procedure CSSMathExpressionNode_CSSMathTypeComplex;
var N, L: TCSSMathType;
begin
  N := TCSSMathType.Create(kNumber);
  L := TCSSMathType.Create(kLength);
  EXPECT_TRUE(((L + L) / L).Category = kNumber);
  EXPECT_TRUE(((L + L) * (N + N)).Category = kLength);
end;

{ percent can also stand for a part of an angle }
procedure CSSMathExpressionNode_CSSMathTypePercentAngle;
var N, A, PA: TCSSMathType;
begin
  CheckTypeSum(kPercent, kAngle, True, kPercentAngle);
  CheckTypeSum(kPercentAngle, kPercent, True, kPercentAngle);
  CheckTypeSum(kPercentAngle, kAngle, True, kPercentAngle);
  CheckTypeSum(kPercentAngle, kPercentAngle, True, kPercentAngle);
  CheckTypeSum(kPercentAngle, kLength, False, kOther);
  CheckTypeSum(kPercentAngle, kNumber, False, kOther);
  N := TCSSMathType.Create(kNumber);
  A := TCSSMathType.Create(kAngle);
  PA := TCSSMathType.Create(kPercentAngle);
  EXPECT_TRUE((PA * N).Category = kPercentAngle);
  EXPECT_TRUE((PA / N).Category = kPercentAngle);
  EXPECT_TRUE((PA / A).Category = kNumber);
  EXPECT_TRUE((PA * A).Category = kIntermediate);
end;

{ no unit fits, and it must not crash }
procedure CSSMathExpressionNode_ResolvedUnitTypeSafeFallback;
begin
  EXPECT_TRUE(Parse('10% * 10px').ResolvedUnitType = TUnitType.kUnknown);
end;

{ of css_primitive_value_test.cc }

{ which units are for time }
procedure CSSPrimitiveValueTest_IsTime;
begin
  EXPECT_FALSE(Number(5, TUnitType.kNumber).IsTime);
  EXPECT_FALSE(Number(5, TUnitType.kDegrees).IsTime);
  EXPECT_TRUE(Number(5, TUnitType.kSeconds).IsTime);
  EXPECT_TRUE(Number(5, TUnitType.kMilliseconds).IsTime);
end;

{ the units of a calculation count too }
procedure CSSPrimitiveValueTest_IsTimeCalc;
begin
  EXPECT_TRUE(Sum(1, TUnitType.kSeconds, 1000, TUnitType.kMilliseconds).IsTime);
  EXPECT_FALSE(Sum(1, TUnitType.kDegrees, 1000, TUnitType.kGradians).IsTime);
end;

{ a property that takes no less than 0 gets 0 }
procedure ClampToNonNegative(Resolver: TCSSLengthResolver);
begin
  EXPECT_DOUBLE_EQ(0, NonNegativeDifference(4926, TUnitType.kMilliseconds, 5, TUnitType.kSeconds)
    .ComputeSeconds(Resolver));
  EXPECT_DOUBLE_EQ(0, NonNegativeDifference(89, TUnitType.kDegrees, 0.25, TUnitType.kTurns).ComputeDegrees(Resolver));
end;

procedure CSSPrimitiveValueTest_ClampToNonNegative;
begin
  WithResolver(1, ClampToNonNegative);
end;

{ which units are for how fine a screen is }
procedure CSSPrimitiveValueTest_IsResolution;
begin
  EXPECT_FALSE(Number(5, TUnitType.kNumber).IsResolution);
  EXPECT_FALSE(Number(5, TUnitType.kDegrees).IsResolution);
  EXPECT_TRUE(Number(5, TUnitType.kDotsPerPixel).IsResolution);
  EXPECT_TRUE(Number(5, TUnitType.kX).IsResolution);
  EXPECT_TRUE(Number(5, TUnitType.kDotsPerInch).IsResolution);
  EXPECT_TRUE(Number(5, TUnitType.kDotsPerCentimeter).IsResolution);
end;

{ https://crbug.com/999875 }
procedure Zooming(Resolver: TCSSLengthResolver);
var
  Length: TLength;
  Converted: TCSSPrimitiveValue;
begin
  Length := Sum(100, TUnitType.kPixels, 10, TUnitType.kPercentage).ConvertToLength(Resolver);
  EXPECT_TRUE(Length.IsCalculated);
  EXPECT_DOUBLE_EQ(50, Length.GetPixelsAndPercent.Pixels);
  EXPECT_DOUBLE_EQ(10, Length.GetPixelsAndPercent.Percent);
  { back again, without the zoom }
  Converted := TCSSPrimitiveValue.CreateFromLength(Length, Resolver.Zoom);
  EXPECT_TRUE(Converted.IsCalculated);
  EXPECT_EQ('calc(10% + 100px)', Converted.CssText);
end;

procedure CSSPrimitiveValueTest_Zooming;
begin
  WithResolver(0.5, Zooming);
end;

{ units that cancel each other leave the length alone }
procedure TypedArithmeticCancels(Resolver: TCSSLengthResolver);
var Simple: TPixelsAndPercent;
begin
  Simple := ParseValue('10px * 1% * 1s / 1% / 1s').ConvertToLength(Resolver).GetPixelsAndPercent;
  EXPECT_DOUBLE_EQ(10, Simple.Pixels);
  EXPECT_DOUBLE_EQ(0, Simple.Percent);
end;

procedure CSSPrimitiveValueTest_ConvertToLengthTypedArithmeticCancelsTimeAndPercent;
begin
  WithResolver(1, TypedArithmeticCancels);
end;

{ these once made the browser crash }
procedure TypedArithmeticMixedUnits(Resolver: TCSSLengthResolver);
const
  Texts: array[0..12] of UnicodeString = ('(1px + 1%) * 2s / 1ms', '((1px + 1%) / 2s) * 1ms',
    '(1px + 1%) * 5kHz / 10kHz', '((1px + 1%) / 5kHz) * 10kHz', '(1px + 1%) * 10dpi / 2dpi',
    '((1px + 1%) / 10dpi) * 2dpi', 'max(1px, 1%) * 5s / 1s', '(max(1px, 1%) / 5s) * 1s',
    'max(1px, 1%) * 1kHz / 10kHz', '(max(1px, 1%) / 1kHz) * 10kHz', 'max(1px, 1%) * 2dpi / 3dpi',
    '(max(1px, 1%) / 2dpi) * 3dpi',
    '((((10px * (3 / 0.5)) / (2dppx / 2dpcm)) * (5% / 50%)) * (20kHz / 20kHz))');
var
  Text: UnicodeString;
  Value: TCSSPrimitiveValue;
begin
  for Text in Texts do
  begin
    Value := ParseValue(Text);
    EXPECT_TRUE(Value <> nil, string(Text));
    if Value = nil then Continue;
    EXPECT_TRUE(TCSSPrimitiveValue.CreateFromLength(Value.ConvertToLength(Resolver), 1) <> nil, string(Text));
  end;
end;

procedure CSSPrimitiveValueTest_ConvertToLengthTypedArithmeticMixedUnitsDoesNotCrash;
begin
  WithResolver(1, TypedArithmeticMixedUnits);
end;

{ what is infinite or no number becomes the largest there is, or 0 }
procedure LengthClamp(Resolver: TCSSLengthResolver);
begin
  EXPECT_DOUBLE_EQ(kMaxDouble, Sum(Infinity, TUnitType.kPixels, 1, TUnitType.kPixels).ComputeLength(Resolver));
  EXPECT_DOUBLE_EQ(-kMaxDouble, Sum(NegInfinity, TUnitType.kPixels, 1, TUnitType.kPixels).ComputeLength(Resolver));
  EXPECT_DOUBLE_EQ(0, Sum(NaN, TUnitType.kPixels, 1, TUnitType.kPixels).ComputeLength(Resolver));
  EXPECT_DOUBLE_EQ(kMaxFloat, Number(Infinity, TUnitType.kPercentage).ConvertToLength(Resolver).Percent);
  EXPECT_DOUBLE_EQ(-kMaxFloat, Number(NegInfinity, TUnitType.kPercentage).ConvertToLength(Resolver).Percent);
  EXPECT_DOUBLE_EQ(0, Number(NaN, TUnitType.kPercentage).ConvertToLength(Resolver).Percent);
end;

procedure CSSPrimitiveValueTest_LengthClamp;
begin
  WithResolver(1, LengthClamp);
end;

{ the value itself is not changed }
procedure CSSPrimitiveValueTest_GetDoubleValueWithoutClamping;
begin
  EXPECT_TRUE(IsNan(Number(NaN, TUnitType.kPixels).DoubleValue));
  EXPECT_TRUE(Number(Infinity, TUnitType.kPixels).DoubleValue = Infinity);
  EXPECT_TRUE(Number(NegInfinity, TUnitType.kPixels).DoubleValue = NegInfinity);
end;

procedure CSSPrimitiveValueTest_TestCanonicalizingNumberUnitCategory;
begin
  EXPECT_TRUE(CanonicalUnit(TUnitType.kNumber) = TUnitType.kNumber);
  EXPECT_TRUE(CanonicalUnit(TUnitType.kInteger) = TUnitType.kNumber);
end;

function UnitsIn(const Text: UnicodeString): TCSSUnitTypes;
begin
  Result := [];
  ParseValue(Text).AccumulateLengthUnitTypes(Result);
end;

{ units that depend on the box around it }
procedure CSSPrimitiveValueTest_HasContainerRelativeUnits;
const
  With_: array[0..7] of UnicodeString = ('1cqw', '1cqh', '1cqi', '1cqb', '1cqmin', '1cqmax', '1px + 1cqw',
    'min(1px, 1cqw)');
  Without: array[0..6] of UnicodeString = ('1px', '1em', '1vh', '1svh', '1px + 1px', '1px + 1em', '1px + 1svh');
var Text: UnicodeString;
begin
  for Text in With_ do EXPECT_TRUE(ParseValue(Text).HasContainerRelativeUnits, string(Text));
  for Text in Without do EXPECT_FALSE(ParseValue(Text).HasContainerRelativeUnits, string(Text));
end;

{ which units occur in a calculation }
procedure CSSPrimitiveValueTest_HasViewportUnits;
begin
  EXPECT_TRUE(UnitsIn('min(1px, 1vw) + 1dvh') = [TUnitType.kPixels, TUnitType.kViewportWidth,
    TUnitType.kDynamicViewportHeight]);
  EXPECT_TRUE(UnitsIn('1cm + 2em + 1lvmax') = [TUnitType.kPixels, TUnitType.kEms, TUnitType.kLargeViewportMax]);
end;

{ em is 10 pixels here, so the sign is that of 2 }
procedure ComputeMethodsWithLengthResolver(Resolver: TCSSLengthResolver);
var Value: TCSSPrimitiveValue;
begin
  Value := ParseValue('sign(12px - 1em) * 10deg');
  EXPECT_DOUBLE_EQ(10, Value.ComputeDegrees(Resolver));
  EXPECT_EQ('calc(10deg * sign(-1em + 12px))', Value.CssText);
end;

procedure CSSPrimitiveValueTest_ComputeMethodsWithLengthResolver;
begin
  WithResolver(1, ComputeMethodsWithLengthResolver);
end;

{ everything in the unit that its kind is counted in }
procedure ComputeValueToCanonicalUnit(Resolver: TCSSLengthResolver);
begin
  EXPECT_DOUBLE_EQ(0, ParseValue('20px - 2em').ComputeValueInCanonicalUnit(Resolver));
  EXPECT_DOUBLE_EQ(10, Number(10, TUnitType.kPercentage).ComputeValueInCanonicalUnit(Resolver));
end;

procedure CSSPrimitiveValueTest_ComputeValueToCanonicalUnit;
begin
  WithResolver(1, ComputeValueToCanonicalUnit);
end;

{ BLAISE's own }

{ numbers are written with six digits, as the original does }
procedure CSSPrimitiveValueTest_CssText;
begin
  EXPECT_EQ('1.5px', Number(1.5, TUnitType.kPixels).CssText);
  EXPECT_EQ('0em', Number(-0.0, TUnitType.kEms).CssText);
  { from a million on with an exponent }
  EXPECT_EQ('1e+06px', Number(1000000, TUnitType.kPixels).CssText);
  EXPECT_EQ('999999px', Number(999999, TUnitType.kPixels).CssText);
  EXPECT_EQ('-1.23457e+12px', Number(-1234567890123, TUnitType.kPixels).CssText);
  EXPECT_EQ('1.2345e-05px', Number(0.000012345, TUnitType.kPixels).CssText);
  EXPECT_EQ('0.0001px', Number(0.0001, TUnitType.kPixels).CssText);
  EXPECT_EQ('1e-20px', Number(1e-20, TUnitType.kPixels).CssText);
  EXPECT_EQ('0.333333%', Number(1 / Double(3), TUnitType.kPercentage).CssText);
  EXPECT_EQ('infinity * 1px', Number(Infinity, TUnitType.kPixels).CssText);
  EXPECT_EQ('NaN', Number(NaN, TUnitType.kNumber).CssText);
  { usual numbers are shared, so it is the very same object }
  EXPECT_TRUE(Number(12, TUnitType.kPixels) = Number(12, TUnitType.kPixels));
  EXPECT_TRUE(Number(12.5, TUnitType.kPixels).SameAs(Number(12.5, TUnitType.kPixels)));
  { the same number with another unit is something else }
  EXPECT_FALSE(Number(12, TUnitType.kPixels).SameAs(Number(12, TUnitType.kEms)));
  EXPECT_TRUE(ParseValue('1em + 2px').SameAs(ParseValue('1em + 2px')));
  EXPECT_FALSE(ParseValue('1em + 2px').SameAs(ParseValue('1em + 3px')));
end;

{ how many children there are and which one it is, known only for an element }
procedure Siblings(Resolver: TCSSLengthResolver);
var Node: TNode;
begin
  Node := Parse('10px * sibling-index() / sibling-count()', [TMathParsingFlag.kInElementContext]);
  EXPECT_EQ('(10px * sibling-index() * (1 / sibling-count()))', Node.CssText);
  EXPECT_TRUE(Node.IsElementDependent);
  EXPECT_DOUBLE_EQ(Double(30) / 7, Node.ComputeDouble(Resolver));
  { not allowed where there is no element }
  EXPECT_TRUE(Parse('sibling-index()') = nil);
end;

procedure CSSPrimitiveValueTest_Siblings;
begin
  WithResolver(1, Siblings);
end;

{ calculations keep what they are made of }
procedure CSSPrimitiveValueTest_Heap;
var Value: TPersistent<TCSSPrimitiveValue>;
begin
  Value.Obj := ParseValue('min(1em, 20%) + 3 * (2ex - 5vh)');
  CollectAllGarbage;
  EXPECT_EQ('calc(6ex - 15vh + min(1em, 20%))', Value.Obj.CssText);
end;

{ what comes in calc-size( ) }
function ParseCalcSize(const Text: UnicodeString; Flags: TMathParsingFlags): TNode;
var Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Result := ParseMathFunction(TCSSValueID.kCalcSize, Stream, Flags + [TMathParsingFlag.kAllowPercent,
    TMathParsingFlag.kAllowCalcSize]);
end;

{ a size that is calculated from auto or the content }
procedure CalcSize(Resolver: TCSSLengthResolver);
var Node: TNode;
begin
  Node := ParseCalcSize('auto, size * 2', [TMathParsingFlag.kAllowAutoInCalcSize]);
  EXPECT_EQ('calc-size(auto, 2 * size)', Node.CssText);
  EXPECT_TRUE(Node.ToCalcValue(Resolver, TLengthValueRange.kNonNegative, False).HasAuto);
  EXPECT_EQ('calc-size(any, 3px)', ParseCalcSize('any, 1px + 2px', []).CssText);
  EXPECT_EQ('calc-size(10px, 20% + size)', ParseCalcSize('10px, size + 20%', []).CssText);
  { auto only where it is allowed, and any has no size }
  EXPECT_TRUE(ParseCalcSize('auto, size * 2', []) = nil);
  EXPECT_TRUE(ParseCalcSize('any, size', []) = nil);
  EXPECT_TRUE(ParseCalcSize('-webkit-min-content, size', [TMathParsingFlag.kAllowContentInCalcSize]) = nil);
  { only alone }
  EXPECT_TRUE(Parse('calc-size(10px, size)', [TMathParsingFlag.kAllowCalcSize]) = nil);
  EXPECT_TRUE(Parse('1px + calc-size(10px, size)', [TMathParsingFlag.kAllowCalcSize]) = nil);
end;

procedure CSSPrimitiveValueTest_CalcSize;
begin
  WithResolver(1, CalcSize);
end;

procedure RegisterTests;
begin
  TEST('CSSCalculationValue', 'AccumulatePixelsAndPercent', CSSCalculationValue_AccumulatePixelsAndPercent);
  TEST('CSSMathExpressionNode', 'TestParseDeeplyNestedExpression',
    CSSMathExpressionNode_TestParseDeeplyNestedExpression);
  TEST('CSSMathExpressionNode', 'TestSteppedValueFunctions', CSSMathExpressionNode_TestSteppedValueFunctions);
  TEST('CSSMathExpressionNode', 'TestSteppedValueFunctionsToCalculationExpression',
    CSSMathExpressionNode_TestSteppedValueFunctionsToCalculationExpression);
  TEST('CSSMathExpressionNode', 'TestSteppedValueFunctionsSerialization',
    CSSMathExpressionNode_TestSteppedValueFunctionsSerialization);
  TEST('CSSMathExpressionNode', 'TestExponentialFunctions', CSSMathExpressionNode_TestExponentialFunctions);
  TEST('CSSMathExpressionNode', 'TestExponentialFunctionsSerialization',
    CSSMathExpressionNode_TestExponentialFunctionsSerialization);
  TEST('CSSMathExpressionNode', 'TestExponentialFunctionsToCalculationExpression',
    CSSMathExpressionNode_TestExponentialFunctionsToCalculationExpression);
  TEST('CSSMathExpressionNode', 'ColorChannelKeywordConversion', CSSMathExpressionNode_ColorChannelKeywordConversion);
  TEST('CSSMathExpressionNode', 'TestProgressNotation', CSSMathExpressionNode_TestProgressNotation);
  TEST('CSSMathExpressionNode', 'TestProgressNotationComplex', CSSMathExpressionNode_TestProgressNotationComplex);
  TEST('CSSMathExpressionNode', 'TestInvalidProgressNotation', CSSMathExpressionNode_TestInvalidProgressNotation);
  TEST('CSSMathExpressionNode', 'TestFunctionsWithNumberReturn', CSSMathExpressionNode_TestFunctionsWithNumberReturn);
  TEST('CSSMathExpressionNode', 'TestColorChannelExpressionWithSubstitution',
    CSSMathExpressionNode_TestColorChannelExpressionWithSubstitution);
  TEST('CSSMathExpressionNode', 'TestColorChannelExpressionWithInvalidChannelName',
    CSSMathExpressionNode_TestColorChannelExpressionWithInvalidChannelName);
  TEST('CSSMathExpressionNode', 'TestColorChannelExpressionWithoutSubstitution',
    CSSMathExpressionNode_TestColorChannelExpressionWithoutSubstitution);
  TEST('CSSMathExpressionNode', 'CSSMathTypeSum', CSSMathExpressionNode_CSSMathTypeSum);
  TEST('CSSMathExpressionNode', 'CSSMathTypeProduct', CSSMathExpressionNode_CSSMathTypeProduct);
  TEST('CSSMathExpressionNode', 'CSSMathTypeComplex', CSSMathExpressionNode_CSSMathTypeComplex);
  TEST('CSSMathExpressionNode', 'CSSMathTypePercentAngle', CSSMathExpressionNode_CSSMathTypePercentAngle);
  TEST('CSSMathExpressionNode', 'ResolvedUnitTypeSafeFallback', CSSMathExpressionNode_ResolvedUnitTypeSafeFallback);
  TEST('CSSPrimitiveValueTest', 'IsTime', CSSPrimitiveValueTest_IsTime);
  TEST('CSSPrimitiveValueTest', 'IsTimeCalc', CSSPrimitiveValueTest_IsTimeCalc);
  TEST('CSSPrimitiveValueTest', 'ClampToNonNegative', CSSPrimitiveValueTest_ClampToNonNegative);
  TEST('CSSPrimitiveValueTest', 'IsResolution', CSSPrimitiveValueTest_IsResolution);
  TEST('CSSPrimitiveValueTest', 'Zooming', CSSPrimitiveValueTest_Zooming);
  TEST('CSSPrimitiveValueTest', 'ConvertToLengthTypedArithmeticCancelsTimeAndPercent',
    CSSPrimitiveValueTest_ConvertToLengthTypedArithmeticCancelsTimeAndPercent);
  TEST('CSSPrimitiveValueTest', 'ConvertToLengthTypedArithmeticMixedUnitsDoesNotCrash',
    CSSPrimitiveValueTest_ConvertToLengthTypedArithmeticMixedUnitsDoesNotCrash);
  TEST('CSSPrimitiveValueTest', 'LengthClamp', CSSPrimitiveValueTest_LengthClamp);
  TEST('CSSPrimitiveValueTest', 'GetDoubleValueWithoutClamping', CSSPrimitiveValueTest_GetDoubleValueWithoutClamping);
  TEST('CSSPrimitiveValueTest', 'TestCanonicalizingNumberUnitCategory',
    CSSPrimitiveValueTest_TestCanonicalizingNumberUnitCategory);
  TEST('CSSPrimitiveValueTest', 'HasContainerRelativeUnits', CSSPrimitiveValueTest_HasContainerRelativeUnits);
  TEST('CSSPrimitiveValueTest', 'HasViewportUnits', CSSPrimitiveValueTest_HasViewportUnits);
  TEST('CSSPrimitiveValueTest', 'ComputeMethodsWithLengthResolver',
    CSSPrimitiveValueTest_ComputeMethodsWithLengthResolver);
  TEST('CSSPrimitiveValueTest', 'ComputeValueToCanonicalUnit', CSSPrimitiveValueTest_ComputeValueToCanonicalUnit);
  TEST('CSSPrimitiveValueTest', 'CssText', CSSPrimitiveValueTest_CssText);
  TEST('CSSPrimitiveValueTest', 'Siblings', CSSPrimitiveValueTest_Siblings);
  TEST('CSSPrimitiveValueTest', 'Heap', CSSPrimitiveValueTest_Heap);
  TEST('CSSPrimitiveValueTest', 'CalcSize', CSSPrimitiveValueTest_CalcSize);
end;

end.
