{ length_unittest - after Chromium 150's third_party/blink/renderer/
  platform/geometry/length_test.cc,
  calculation_expression_node_test.cc and math_functions_test.cc. Copyright 2014 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Added: FmodIsExact, Degrees and SizingKeywords. }
unit length_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blink.layout_unit, blink.math_functions, blink.length;

{ the sizes of which the calculations are made }
const
  TenPx: TPixelsAndPercent = (Pixels: 10; Percent: 0; HasExplicitPixels: True; HasExplicitPercent: False);
  TwentyPx: TPixelsAndPercent = (Pixels: 20; Percent: 0; HasExplicitPixels: True; HasExplicitPercent: False);
  ThirtyPx: TPixelsAndPercent = (Pixels: 30; Percent: 0; HasExplicitPixels: True; HasExplicitPercent: False);
  TenPercent: TPixelsAndPercent = (Pixels: 0; Percent: 10; HasExplicitPixels: True; HasExplicitPercent: True);
  TwentyPercent: TPixelsAndPercent = (Pixels: 0; Percent: 20; HasExplicitPixels: True; HasExplicitPercent: True);
  ThirtyPercent: TPixelsAndPercent = (Pixels: 0; Percent: 30; HasExplicitPixels: True; HasExplicitPercent: True);
  TwentyPxTenPercent: TPixelsAndPercent = (Pixels: 20; Percent: 10; HasExplicitPixels: True;
    HasExplicitPercent: True);

type
  { so that pixels and percent can stand where a part of a calculation is wanted }
  TOperand = record
    Node: TCalculationExpressionNode;
    class operator Implicit(const Value: TPixelsAndPercent): TOperand;
    class operator Implicit(Value: TCalculationExpressionNode): TOperand;
  end;

class operator TOperand.Implicit(const Value: TPixelsAndPercent): TOperand;
begin
  Result.Node := TCalculationExpressionPixelsAndPercentNode.Create(Value);
end;

class operator TOperand.Implicit(Value: TCalculationExpressionNode): TOperand;
begin
  Result.Node := Value;
end;

procedure EXPECT_FLOAT(Wanted, Got: Single);
begin
  EXPECT_DOUBLE_EQ(Wanted, Got);
end;

{ builds calculations as the parser would }
function Operation(const Operands: array of TOperand; Op: TCalculationOperator): TCalculationExpressionNode;
var
  Nodes: TCalculationExpressionNodes;
  I: SizeInt;
begin
  Nodes := nil;
  SetLength(Nodes, Length(Operands));
  for I := 0 to High(Operands) do Nodes[I] := Operands[I].Node;
  Result := TCalculationExpressionOperationNode.Create(Nodes, Op);
end;

function Add(const A, B: TOperand): TCalculationExpressionNode;
begin
  Result := Operation([A, B], TCalculationOperator.kAdd);
end;

function Subtract(const A, B: TOperand): TCalculationExpressionNode;
begin
  Result := Operation([A, B], TCalculationOperator.kSubtract);
end;

{ multiplies only with a plain number }
function Multiply(const A: TOperand; Factor: Single): TCalculationExpressionNode;
begin
  Result := Operation([A, TCalculationExpressionNumberNode.Create(Factor)], TCalculationOperator.kMultiply);
end;

function Min(const Operands: array of TOperand): TCalculationExpressionNode;
begin
  Result := Operation(Operands, TCalculationOperator.kMin);
end;

function Max(const Operands: array of TOperand): TCalculationExpressionNode;
begin
  Result := Operation(Operands, TCalculationOperator.kMax);
end;

function Clamp(const Operands: array of TOperand): TCalculationExpressionNode;
begin
  Result := Operation(Operands, TCalculationOperator.kClamp);
end;

function CreateLength(Expression: TCalculationExpressionNode): TLength;
begin
  { what can be calculated at once is made shorter }
  Result := TLength.Create(TCalculationValue.CreateSimplified(Expression, TLengthValueRange.kAll));
end;

{ numbers without a unit }
function BuildOperationNode(const Numbers: array of Single; Op: TCalculationOperator):
  TCalculationExpressionOperationNode;
var
  Nodes: TCalculationExpressionNodes;
  I: SizeInt;
begin
  Nodes := nil;
  SetLength(Nodes, Length(Numbers));
  for I := 0 to High(Numbers) do Nodes[I] := TCalculationExpressionNumberNode.Create(Numbers[I]);
  Result := TCalculationExpressionOperationNode.Create(Nodes, Op);
end;

{ rounds to a multiple of B, where B can be next to nothing }
procedure MathFunctionsTest_EvaluateSteppedValueFunction_SmallB;
const
  { the smallest with all digits, the smallest of all, and the last digit of 1 }
  Smallest = 2.2250738585072014e-308;
  Tiny = 4.9406564584124654e-324;
  Epsilon = 2.2204460492503131e-16;

  procedure Check(A, B, Wanted: Double);
  begin
    EXPECT_DOUBLE_EQ(Wanted, EvaluateSteppedValueFunction(TCalculationOperator.kRoundNearest, A, B));
    { the same below 0 }
    EXPECT_DOUBLE_EQ(-Wanted, EvaluateSteppedValueFunction(TCalculationOperator.kRoundNearest, -A, B));
  end;

begin
  Check(42, Smallest, 42);
  Check(42, Tiny, 42);
  Check(42, Epsilon, 42);
  Check(Smallest, Smallest, Smallest);
  Check(Smallest, Tiny, Smallest);
  Check(Smallest, Epsilon, 0);
  Check(Tiny, Smallest, 0);
  Check(Tiny, Tiny, Tiny);
  Check(Tiny, Epsilon, 0);
end;

{ the rest of a division, without any mistake by rounding }
procedure MathFunctionsTest_FmodIsExact;
begin
  EXPECT_TRUE(Fmod(18, 5) = 3);
  EXPECT_TRUE(Fmod(-18, 5) = -3);
  EXPECT_TRUE(Fmod(5.5, -2) = 1.5);
  EXPECT_TRUE(Fmod(1e22, 3) = 1);
  EXPECT_TRUE(Fmod(1e300, 7) = 1);
  { the sign stays, even for 0 }
  EXPECT_TRUE(SignBit(Fmod(-6, 3)));
  { dividing by something endless leaves all }
  EXPECT_TRUE(Fmod(3, Infinity) = 3);
  { there is no answer for these }
  EXPECT_TRUE(IsNan(Fmod(3, 0)));
  EXPECT_TRUE(IsNan(Fmod(Infinity, 3)));
end;

{ exact for the angles that everyone uses }
procedure MathFunctionsTest_Degrees;
begin
  EXPECT_TRUE(SinDegrees(180) = 0);
  EXPECT_TRUE(SinDegrees(-90) = -1);
  EXPECT_TRUE(CosDegrees(90) = 0);
  EXPECT_TRUE(CosDegrees(-180) = -1);
  EXPECT_TRUE(TanDegrees(45) = 1);
  EXPECT_TRUE(TanDegrees(-45) = -1);
  { straight up }
  EXPECT_TRUE(IsInfinite(TanDegrees(90)));
  EXPECT_DOUBLE_EQ(0.5, SinDegrees(30));
  EXPECT_DOUBLE_EQ(45, EvaluateTrigonometricFunction(TCalculationOperator.kAtan2, 1, 1));
  EXPECT_TRUE(IsNan(EvaluateTrigonometricFunction(TCalculationOperator.kAsin, 2)));
end;

{ calc-size(fit-content, size * 2 + 10%) }
procedure LengthTest_SizingKeywords;
var
  Size: TLength;
  Input: TEvaluationInput;
  Asked: TLengthType;

  { as if this were the width of the content }
  function Measure(const Kind: TLength): TLayoutUnit;
  begin
    Asked := Kind.LengthType;
    Result := LayoutUnit(50);
  end;

begin
  { the first part says what size is, and the second one what to do with it }
  Size := CreateLength(Operation([TCalculationExpressionSizingKeywordNode.Create(TSizingKeyword.kFitContent),
    Add(Multiply(TCalculationExpressionSizingKeywordNode.Create(TSizingKeyword.kSize), 2), TenPercent)],
    TCalculationOperator.kCalcSize));
  EXPECT_TRUE(Size.HasFitContent);
  EXPECT_TRUE(Size.HasContentOrIntrinsic);
  EXPECT_FALSE(Size.HasMaxContent);
  EXPECT_FALSE(Size.HasOnlyFixedAndPercent);
  Input := NoEvaluationInput;
  Input.IntrinsicEvaluator := Measure;
  Asked := TLengthType.kNone;
  { two times 50, and 10% of 200 }
  EXPECT_FLOAT(120, Size.GetCalculationValue.Evaluate(200, Input));
  EXPECT_TRUE(Asked = TLengthType.kFitContent);
  { percent of an indefinite size are 0 }
  EXPECT_FLOAT(100, Size.GetCalculationValue.Evaluate(-1, Input));
  { the same question, asked for auto }
  Input.CalcSizeKeywordBehavior := TCalcSizeKeywordBehavior.kAsAuto;
  EXPECT_FLOAT(120, Size.GetCalculationValue.Evaluate(200, Input));
  EXPECT_TRUE(Asked = TLengthType.kAuto);
end;

{ the percentages are of the number that follows, so it decides which is smaller }
procedure LengthTest_EvaluateSimpleComparison;
var Subject: TLength;
begin
  Subject := CreateLength(Min([TenPx, TwentyPx]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(200));
  Subject := CreateLength(Min([TenPercent, TwentyPercent]));
  EXPECT_FLOAT(-40.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(-20.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(200));
  Subject := CreateLength(Min([TenPx, TwentyPercent]));
  EXPECT_FLOAT(-40.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(-20.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(200));
  Subject := CreateLength(Max([TenPx, TwentyPx]));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(200));
  Subject := CreateLength(Max([TenPercent, TwentyPercent]));
  EXPECT_FLOAT(-20.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(-10.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(40.0, Subject.GetCalculationValue.Evaluate(200));
  Subject := CreateLength(Max([TenPx, TenPercent]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(-200));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(-100));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(0));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(200));
end;

{ one within the other }
procedure LengthTest_EvaluateNestedComparisons;
var Subject: TLength;
begin
  Subject :=
    CreateLength(Max([TenPx,
      Min([TenPercent, TwentyPx])]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(15.0, Subject.GetCalculationValue.Evaluate(150));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(250));
  Subject :=
    CreateLength(Max([TenPercent,
      Min([TenPx, TwentyPercent])]));
  EXPECT_FLOAT(5.0, Subject.GetCalculationValue.Evaluate(25));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(75));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(12.5, Subject.GetCalculationValue.Evaluate(125));
  Subject :=
    CreateLength(Min([Max([TenPx, TenPercent]),
      TwentyPx]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(15.0, Subject.GetCalculationValue.Evaluate(150));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(250));
  Subject :=
    CreateLength(Min([Max([TenPercent, TenPx]),
      TwentyPercent]));
  EXPECT_FLOAT(5.0, Subject.GetCalculationValue.Evaluate(25));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(75));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(12.5, Subject.GetCalculationValue.Evaluate(125));
end;

{ with something added or taken away }
procedure LengthTest_EvaluateAdditive;
var Subject: TLength;
begin
  Subject :=
    CreateLength(Add(Min([TenPercent, TenPx]),
      TenPx));
  EXPECT_FLOAT(15.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Subtract(Min([TenPercent, TenPx]),
      TenPx));
  EXPECT_FLOAT(-5.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Add(TenPx,
      Max([TenPercent, TenPx])));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(25.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Subtract(TenPx,
      Max([TenPercent, TenPx])));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(0.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(-5.0, Subject.GetCalculationValue.Evaluate(150));
end;

{ with something multiplied }
procedure LengthTest_EvaluateMultiplicative;
var Subject: TLength;
begin
  Subject :=
    CreateLength(Multiply(Min([TenPx, TenPercent]), 2));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Multiply(Max([TenPx, TenPercent]), 0.5));
  EXPECT_FLOAT(5.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(5.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(200));
end;

{ the smallest it may be, what is wanted, and the largest it may be }
procedure LengthTest_EvaluateClamp;
var Subject: TLength;
begin
  Subject :=
    CreateLength(Clamp([TenPx, TwentyPx,
      ThirtyPx]));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(150));
  { below the smallest, so the smallest is taken }
  Subject :=
    CreateLength(Clamp([TwentyPx, TenPx,
      ThirtyPx]));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(150));
  { the smallest is larger than the largest, and then the smallest counts }
  Subject :=
    CreateLength(Clamp([ThirtyPx, TenPx,
      TwentyPx]));
  EXPECT_FLOAT(30.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(30.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(30.0, Subject.GetCalculationValue.Evaluate(150));
  { which of the three counts depends on what the percentages are of }
  Subject :=
    CreateLength(Clamp([TenPercent, TwentyPercent,
      ThirtyPercent]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(30.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Clamp([TwentyPercent, TenPercent,
      ThirtyPercent]));
  EXPECT_FLOAT(10.0, Subject.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(20.0, Subject.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(30.0, Subject.GetCalculationValue.Evaluate(150));
  Subject :=
    CreateLength(Clamp([ThirtyPercent, TenPercent,
      TwentyPercent]));
  EXPECT_FLOAT(45.0, Subject.GetCalculationValue.Evaluate(150));
  EXPECT_FLOAT(90.0, Subject.GetCalculationValue.Evaluate(300));
  EXPECT_FLOAT(135.0, Subject.GetCalculationValue.Evaluate(450));
  Subject :=
    CreateLength(Clamp([TwentyPxTenPercent, TwentyPercent,
      ThirtyPercent]));
  EXPECT_FLOAT(35.0, Subject.GetCalculationValue.Evaluate(150));
  EXPECT_FLOAT(60.0, Subject.GetCalculationValue.Evaluate(300));
  EXPECT_FLOAT(90.0, Subject.GetCalculationValue.Evaluate(450));
end;

{ a quarter of the way from one to the other }
procedure LengthTest_BlendExpressions;
var FromLength, ToLength, Blended: TLength;
begin
  FromLength := CreateLength(Min([TenPx, TwentyPercent]));
  ToLength := CreateLength(Max([TwentyPx, TenPercent]));
  { stays a calculation, as the percentages are not known yet }
  Blended := ToLength.Blend(FromLength, 0.25, TLengthValueRange.kAll);
  EXPECT_FLOAT(8.75, Blended.GetCalculationValue.Evaluate(25));
  EXPECT_FLOAT(12.5, Blended.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(12.5, Blended.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(12.5, Blended.GetCalculationValue.Evaluate(200));
  EXPECT_FLOAT(17.5, Blended.GetCalculationValue.Evaluate(400));
end;

{ only the pixels grow, as the percentages do so by themselves }
procedure LengthTest_ZoomExpression;
var Original, Zoomed: TLength;
begin
  Original := CreateLength(Min([TenPx, TenPercent]));
  Zoomed := Original.Zoom(2);
  EXPECT_FLOAT(10.0, Zoomed.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(20.0, Zoomed.GetCalculationValue.Evaluate(200));
  EXPECT_FLOAT(20.0, Zoomed.GetCalculationValue.Evaluate(400));
  Original := CreateLength(Max([TenPx, TenPercent]));
  Zoomed := Original.Zoom(0.5);
  EXPECT_FLOAT(5.0, Zoomed.GetCalculationValue.Evaluate(25));
  EXPECT_FLOAT(5.0, Zoomed.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(10.0, Zoomed.GetCalculationValue.Evaluate(100));
end;

{ what is left of the whole }
procedure LengthTest_SubtractExpressionFromOneHundredPercent;
var Original, Outcome: TLength;
begin
  Original := CreateLength(Min([TenPx, TwentyPercent]));
  Outcome := Original.SubtractFromOneHundredPercent;
  EXPECT_FLOAT(20.0, Outcome.GetCalculationValue.Evaluate(25));
  EXPECT_FLOAT(40.0, Outcome.GetCalculationValue.Evaluate(50));
  EXPECT_FLOAT(90.0, Outcome.GetCalculationValue.Evaluate(100));
  Original := CreateLength(Max([TwentyPx, TenPercent]));
  Outcome := Original.SubtractFromOneHundredPercent;
  EXPECT_FLOAT(80.0, Outcome.GetCalculationValue.Evaluate(100));
  EXPECT_FLOAT(180.0, Outcome.GetCalculationValue.Evaluate(200));
  EXPECT_FLOAT(360.0, Outcome.GetCalculationValue.Evaluate(400));
end;

{ nothing but pixels can be compared at once }
procedure LengthTest_SimplifiedExpressionFromComparisonCreation;
var Original, Zoomed: TLength; Outcome: TPixelsAndPercent;
begin
  Original :=
    CreateLength(Min([TenPx, TwentyPx,
      ThirtyPx]));
  { a zoom of 1 makes it anew, and shorter }
  Zoomed := Original.Zoom(1);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(10.0, Outcome.Pixels);
  Original :=
    CreateLength(Max([TenPx, TwentyPx,
      ThirtyPx]));
  Zoomed := Original.Zoom(1);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(30.0, Outcome.Pixels);
end;

{ the same as a calculation, and worked out at once }
procedure LengthTest_MultiplyPixelsAndPercent;
var
  NonSimplified, Simplified: TLength; NonSimplifiedCalcValue, SimplifiedCalcValue: TCalculationValue;
  ResultForNonSimplified, ResultForSimplified: Single;
begin
  NonSimplified := CreateLength(Multiply(TwentyPxTenPercent, 2));
  NonSimplifiedCalcValue := NonSimplified.GetCalculationValue;
  EXPECT_TRUE(NonSimplifiedCalcValue.IsExpression);
  ResultForNonSimplified := NonSimplifiedCalcValue.GetOrCreateExpression.Evaluate(100);
  EXPECT_FLOAT(60.0, ResultForNonSimplified);
  Simplified :=
    CreateLength(TCalculationExpressionOperationNode.CreateSimplified([
      TCalculationExpressionPixelsAndPercentNode.Create(TwentyPxTenPercent),
      TCalculationExpressionNumberNode.Create(2)], TCalculationOperator.kMultiply));
  SimplifiedCalcValue := Simplified.GetCalculationValue;
  EXPECT_FALSE(SimplifiedCalcValue.IsExpression);
  ResultForSimplified := SimplifiedCalcValue.Evaluate(100);
  EXPECT_FLOAT(60.0, ResultForSimplified);
end;

{ with a zoom the result is only a number of pixels }
procedure LengthTest_ZoomToOperation;
var Original, Zoomed: TLength; Outcome: TPixelsAndPercent;
begin
  Original := CreateLength(Add(TenPx, TwentyPx));
  Zoomed := Original.Zoom(1);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(30.0, Outcome.Pixels);
  Original := CreateLength(Subtract(TwentyPx, TenPx));
  Zoomed := Original.Zoom(1);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(10.0, Outcome.Pixels);
  Original := CreateLength(Multiply(ThirtyPx, 3));
  Zoomed := Original.Zoom(1);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(90.0, Outcome.Pixels);
  Original :=
    CreateLength(Min([TenPx, TwentyPx,
      ThirtyPx]));
  Zoomed := Original.Zoom(2);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(20.0, Outcome.Pixels);
  Original :=
    CreateLength(Max([TenPx, TwentyPx,
      ThirtyPx]));
  Zoomed := Original.Zoom(2);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(60.0, Outcome.Pixels);
  Original :=
    CreateLength(Clamp([TenPx, TwentyPx,
      ThirtyPx]));
  Zoomed := Original.Zoom(2);
  Outcome := Zoomed.GetCalculationValue.GetPixelsAndPercent;
  EXPECT_FLOAT(40.0, Outcome.Pixels);
end;

{ pixels and percentages can only be added when it is known what the percentages are
  of }
procedure LengthTest_Add;
var NonSimplified: TLength;
begin
  EXPECT_FLOAT(2.0, TLength.FromPixels(1).Add(TLength.FromPixels(1)).Pixels);
  EXPECT_FLOAT(1.0, TLength.FromPixels(1).Add(TLength.FromPixels(0)).Pixels);
  EXPECT_FLOAT(1.0, TLength.FromPixels(0).Add(TLength.FromPixels(1)).Pixels);
  EXPECT_FLOAT(2.0, TLength.FromPercent(1).Add(TLength.FromPercent(1)).Percent);
  EXPECT_FLOAT(1.0, TLength.FromPercent(1).Add(TLength.FromPercent(0)).Percent);
  EXPECT_FLOAT(1.0, TLength.FromPercent(0).Add(TLength.FromPercent(1)).Percent);
  EXPECT_FLOAT(2.0, TLength.FromPixels(1).Add(TLength.FromPercent(10)).GetCalculationValue.Evaluate(10));
  EXPECT_FLOAT(2.0, TLength.FromPercent(10).Add(TLength.FromPixels(1)).GetCalculationValue.Evaluate(10));
  { a calculation with a length }
  NonSimplified := CreateLength(Multiply(TenPx, 3));
  EXPECT_FLOAT(31.0, TLength.FromPixels(1).Add(NonSimplified).GetCalculationValue.Evaluate(123));
  EXPECT_FLOAT(31.0, NonSimplified.Add(TLength.FromPixels(1)).GetCalculationValue.Evaluate(123));
end;

{ an animation can overshoot by any amount }
procedure LengthTest_BlendWithInfiniteProgressShouldNotCrash;
var From, To_, Outcome: TLength;
begin
  From := TLength.Create(0.0, TLengthType.kFixed);
  To_ := TLength.Create(100.0, TLengthType.kFixed);
  Outcome := To_.Blend(From, Infinity, TLengthValueRange.kAll);
  EXPECT_TRUE(not IsInfinite(Outcome.Pixels));
end;

{ max(13, 17) and max(17, 13) give the same, but are not the same }
procedure CalculationExpressionOperationNodeTest_Comparison;
var Operation1, Operation2, Operation3: TCalculationExpressionOperationNode;
begin
  Operation1 := BuildOperationNode([13.0, 17.0], TCalculationOperator.kMax);
  Operation2 := BuildOperationNode([17.0, 13.0], TCalculationOperator.kMax);
  Operation3 := BuildOperationNode([17.0, 13.0], TCalculationOperator.kMax);
  EXPECT_FLOAT(Operation1.Evaluate(kMaxFloat), Operation2.Evaluate(kMaxFloat));
  EXPECT_TRUE(Operation2.SameAs(Operation3));
end;

{ rounding, and the two kinds of rest }
procedure CalculationExpressionOperationNodeTest_SteppedValueFunctions;
var
  OperationNearest11, OperationMod11, OperationRem11, OperationMod185, OperationMod175, OperationRemTwoMods:
    TCalculationExpressionOperationNode;
  OperandsRemTwoMods: TCalculationExpressionNodes;
begin
  OperationNearest11 := BuildOperationNode([1, 1], TCalculationOperator.kRoundNearest);
  OperationMod11 := BuildOperationNode([1, 1], TCalculationOperator.kMod);
  OperationRem11 := BuildOperationNode([1, 1], TCalculationOperator.kRem);
  OperationMod185 := BuildOperationNode([18, 5], TCalculationOperator.kMod);
  OperationMod175 := BuildOperationNode([17, 5], TCalculationOperator.kMod);
  { the rest of 18 and of 17 divided by 5 }
  OperandsRemTwoMods := [OperationMod185, OperationMod175];
  OperationRemTwoMods := TCalculationExpressionOperationNode.Create(OperandsRemTwoMods, TCalculationOperator.kRem);
  EXPECT_FLOAT(OperationNearest11.Evaluate(kMaxFloat), 1.0);
  EXPECT_FLOAT(OperationMod11.Evaluate(kMaxFloat), 0.0);
  EXPECT_FLOAT(OperationRem11.Evaluate(kMaxFloat), 0.0);
  EXPECT_FLOAT(OperationRemTwoMods.Evaluate(kMaxFloat), 1.0);
end;

{ the longest side of a triangle, also with numbers whose squares are too large or
  too small }
procedure CalculationExpressionOperationNodeTest_ExponentialFunctions;
begin
  EXPECT_FLOAT(BuildOperationNode([3.0, 4.0], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 5.0);
  EXPECT_FLOAT(BuildOperationNode([3e37, 4e37], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 5e37);
  EXPECT_FLOAT(BuildOperationNode([8e-46, 15e-46], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 17e-46);
  EXPECT_FLOAT(BuildOperationNode([6e37, 6e37, 17e37], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 19e37);
  EXPECT_FLOAT(BuildOperationNode([-3.0, 4.0], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 5.0);
  EXPECT_FLOAT(BuildOperationNode([-3.0, -4.0], TCalculationOperator.kHypot).Evaluate(kMaxFloat), 5.0);
  EXPECT_FLOAT(BuildOperationNode([-0.0, +0.0], TCalculationOperator.kHypot).Evaluate(kMaxFloat), +0.0);
  EXPECT_FLOAT(BuildOperationNode([6e37, -6e37, -17e37], TCalculationOperator.kHypot).Evaluate(kMaxFloat),
    19e37);
end;

{ the sign is known only when the percentages are, so it stays a calculation }
procedure CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsAndPercent;
var
  PixelsAndPercentNode, PixelsAndPercentOperationAbs: TCalculationExpressionNode;
  Children: TCalculationExpressionNodes;
begin
  PixelsAndPercentNode :=
    TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(-100.0, -100.0, True, True));
  Children := [PixelsAndPercentNode];
  PixelsAndPercentOperationAbs :=
    TCalculationExpressionOperationNode.CreateSimplified(Children, TCalculationOperator.kAbs);
  EXPECT_TRUE(PixelsAndPercentOperationAbs is TCalculationExpressionOperationNode);
  EXPECT_FLOAT(PixelsAndPercentOperationAbs.Evaluate(100.0), 200.0);
end;

{ without percentages it is known at once }
procedure CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsAndZeroPercent;
var
  PixelsAndZeroPercentNode, PixelsAndZeroPercentOperationSign: TCalculationExpressionNode;
  Children: TCalculationExpressionNodes;
begin
  PixelsAndZeroPercentNode :=
    TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(-100.0, 0.0, True, False));
  Children := [PixelsAndZeroPercentNode];
  PixelsAndZeroPercentOperationSign :=
    TCalculationExpressionOperationNode.CreateSimplified(Children, TCalculationOperator.kSign);
  EXPECT_TRUE(PixelsAndZeroPercentOperationSign is TCalculationExpressionNumberNode);
  EXPECT_FLOAT(PixelsAndZeroPercentOperationSign.Evaluate(kMaxFloat), -1.0);
end;

{ the sign of 0 below nothing is the same 0 }
procedure CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsOnly;
var
  PixelsNode, PixelsOperationSign: TCalculationExpressionNode;
  Children: TCalculationExpressionNodes;
begin
  PixelsNode := TCalculationExpressionNumberNode.Create(-0.0);
  Children := [PixelsNode];
  PixelsOperationSign := TCalculationExpressionOperationNode.CreateSimplified(Children, TCalculationOperator.kSign);
  { a plain number 0 is not made shorter, so that its sign is not lost }
  EXPECT_TRUE(PixelsOperationSign is TCalculationExpressionOperationNode);
  EXPECT_TRUE(Signbit(PixelsOperationSign.Evaluate(kMaxFloat)));
end;

{ without a sign, and the sign alone }
procedure CalculationExpressionOperationNodeTest_SignRelatedFunctions;
var
  OperationAbs1, OperationAbsMinus1, OperationAbsMinus0, OperationSign1, OperationSignMinus1, OperationSign0,
    OperationSignMinus0: TCalculationExpressionOperationNode;
begin
  OperationAbs1 := BuildOperationNode([1.0], TCalculationOperator.kAbs);
  OperationAbsMinus1 := BuildOperationNode([-1.0], TCalculationOperator.kAbs);
  OperationAbsMinus0 := BuildOperationNode([-0.0], TCalculationOperator.kAbs);
  OperationSign1 := BuildOperationNode([1.0], TCalculationOperator.kSign);
  OperationSignMinus1 := BuildOperationNode([-1.0], TCalculationOperator.kSign);
  OperationSign0 := BuildOperationNode([0.0], TCalculationOperator.kSign);
  OperationSignMinus0 := BuildOperationNode([-0.0], TCalculationOperator.kSign);
  EXPECT_FLOAT(OperationAbs1.Evaluate(kMaxFloat), 1.0);
  EXPECT_FLOAT(OperationAbsMinus1.Evaluate(kMaxFloat), 1.0);
  EXPECT_FLOAT(OperationAbsMinus0.Evaluate(kMaxFloat), 0.0);
  EXPECT_FLOAT(OperationSign1.Evaluate(kMaxFloat), 1.0);
  EXPECT_FLOAT(OperationSignMinus1.Evaluate(kMaxFloat), -1.0);
  EXPECT_FLOAT(OperationSign0.Evaluate(kMaxFloat), 0.0);
  EXPECT_TRUE(Signbit(OperationSignMinus0.Evaluate(kMaxFloat)));
end;

{ remembers whether the page has written pixels, percentages or both }
procedure CalculationExpressionOperationNodeTest_ExplicitPixelsAndPercent;
var
  Node1, Node2, OperationNode: TCalculationExpressionNode;
  PixelsAndPercentNode: TCalculationExpressionPixelsAndPercentNode;
begin
  Node1 := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(0.0, -100.0, False, True));
  Node2 := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(100.0));
  OperationNode :=
    TCalculationExpressionOperationNode.CreateSimplified([Node1, Node2], TCalculationOperator.kAdd);
  PixelsAndPercentNode := OperationNode as TCalculationExpressionPixelsAndPercentNode;
  EXPECT_TRUE(OperationNode is TCalculationExpressionPixelsAndPercentNode);
  EXPECT_TRUE(PixelsAndPercentNode.Value.HasExplicitPixels);
  EXPECT_TRUE(PixelsAndPercentNode.Value.HasExplicitPercent);
end;

{ there were no percentages in it }
procedure CalculationExpressionOperationNodeTest_NonExplicitPixelsAndPercent;
var
  Node1, Node2, OperationNode: TCalculationExpressionNode;
  PixelsAndPercentNode: TCalculationExpressionPixelsAndPercentNode;
begin
  Node1 := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(10.0));
  Node2 := TCalculationExpressionPixelsAndPercentNode.Create(TPixelsAndPercent.Create(100.0));
  OperationNode :=
    TCalculationExpressionOperationNode.CreateSimplified([Node1, Node2], TCalculationOperator.kAdd);
  PixelsAndPercentNode := OperationNode as TCalculationExpressionPixelsAndPercentNode;
  EXPECT_TRUE(OperationNode is TCalculationExpressionPixelsAndPercentNode);
  EXPECT_TRUE(PixelsAndPercentNode.Value.HasExplicitPixels);
  EXPECT_FALSE(PixelsAndPercentNode.Value.HasExplicitPercent);
end;

{ how far the first number is from the second to the third }
procedure CalculationExpressionOperationNodeTest_ProgressNotation;
begin
  EXPECT_FLOAT(BuildOperationNode([3.0, 0.0, 1.0], TCalculationOperator.kProgress).Evaluate(kMaxFloat), 1.0);
  EXPECT_FLOAT(BuildOperationNode([10.0, 5.0, 10.0], TCalculationOperator.kProgress).Evaluate(kMaxFloat), 1.0);
  { there is no way between a number and itself }
  EXPECT_TRUE(IsNan(BuildOperationNode([0.0, 0.0, 0.0], TCalculationOperator.kProgress).Evaluate(kMaxFloat)));
end;

{ a name for a part of a color, which gets its value only later }
procedure CalculationExpressionOperationNodeTest_ColorChannelKeywordNode;
var Node: TCalculationExpressionColorChannelKeywordNode;
begin
  Node := TCalculationExpressionColorChannelKeywordNode.Create(TColorChannelKeyword.kAlpha);
  EXPECT_TRUE(Node is TCalculationExpressionColorChannelKeywordNode);
  EXPECT_TRUE(Node.Value = TColorChannelKeyword.kAlpha);
  EXPECT_EQ(Node.Zoom(1), Node);
end;

{ the same if the name is the same }
procedure CalculationExpressionOperationNodeTest_ColorChannelKeywordNode_Equals;
var Node1, Node1a, Node2: TCalculationExpressionColorChannelKeywordNode; Node3: TCalculationExpressionNode;
begin
  Node1 := TCalculationExpressionColorChannelKeywordNode.Create(TColorChannelKeyword.kS);
  Node1a := TCalculationExpressionColorChannelKeywordNode.Create(TColorChannelKeyword.kS);
  Node2 := TCalculationExpressionColorChannelKeywordNode.Create(TColorChannelKeyword.kL);
  Node3 := TCalculationExpressionNumberNode.Create(-0.5);
  EXPECT_TRUE(Node1.SameAs(Node1a));
  EXPECT_FALSE(Node1.SameAs(Node2));
  EXPECT_FALSE(Node1.SameAs(Node3));
end;

{ the hue is 120, and half of it is wanted }
procedure CalculationExpressionOperationNodeTest_ColorChannelKeywordNode_Evaluate;
var Node1, Node2, OperationNode: TCalculationExpressionNode; EvaluationInput: TEvaluationInput;
begin
  Node1 := TCalculationExpressionColorChannelKeywordNode.Create(TColorChannelKeyword.kH);
  Node2 := TCalculationExpressionNumberNode.Create(0.5);
  OperationNode :=
    TCalculationExpressionOperationNode.CreateSimplified([Node1, Node2], TCalculationOperator.kMultiply);
  EvaluationInput := NoEvaluationInput;
  EvaluationInput.HasColorChannels := True;
  EvaluationInput.ColorChannels[TColorChannelKeyword.kH] := 120;
  EvaluationInput.ColorChannels[TColorChannelKeyword.kS] := 0.3;
  EvaluationInput.ColorChannels[TColorChannelKeyword.kL] := 0.6;
  EXPECT_FLOAT(OperationNode.Evaluate(kMaxFloat, EvaluationInput), 60.0);
  { without a color all parts are 0 }
  EXPECT_FLOAT(OperationNode.Evaluate(kMaxFloat), 0.0);
end;

procedure RegisterTests;
begin
  TEST('LengthTest', 'EvaluateSimpleComparison', LengthTest_EvaluateSimpleComparison);
  TEST('LengthTest', 'EvaluateNestedComparisons', LengthTest_EvaluateNestedComparisons);
  TEST('LengthTest', 'EvaluateAdditive', LengthTest_EvaluateAdditive);
  TEST('LengthTest', 'EvaluateMultiplicative', LengthTest_EvaluateMultiplicative);
  TEST('LengthTest', 'EvaluateClamp', LengthTest_EvaluateClamp);
  TEST('LengthTest', 'BlendExpressions', LengthTest_BlendExpressions);
  TEST('LengthTest', 'ZoomExpression', LengthTest_ZoomExpression);
  TEST('LengthTest', 'SubtractExpressionFromOneHundredPercent', LengthTest_SubtractExpressionFromOneHundredPercent);
  TEST('LengthTest', 'SimplifiedExpressionFromComparisonCreation',
    LengthTest_SimplifiedExpressionFromComparisonCreation);
  TEST('LengthTest', 'MultiplyPixelsAndPercent', LengthTest_MultiplyPixelsAndPercent);
  TEST('LengthTest', 'ZoomToOperation', LengthTest_ZoomToOperation);
  TEST('LengthTest', 'Add', LengthTest_Add);
  TEST('LengthTest', 'BlendWithInfiniteProgressShouldNotCrash', LengthTest_BlendWithInfiniteProgressShouldNotCrash);
  TEST('CalculationExpressionOperationNodeTest', 'Comparison', CalculationExpressionOperationNodeTest_Comparison);
  TEST('CalculationExpressionOperationNodeTest', 'SteppedValueFunctions',
    CalculationExpressionOperationNodeTest_SteppedValueFunctions);
  TEST('CalculationExpressionOperationNodeTest', 'ExponentialFunctions',
    CalculationExpressionOperationNodeTest_ExponentialFunctions);
  TEST('CalculationExpressionOperationNodeTest', 'SignRelatedFunctionsPixelsAndPercent',
    CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsAndPercent);
  TEST('CalculationExpressionOperationNodeTest', 'SignRelatedFunctionsPixelsAndZeroPercent',
    CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsAndZeroPercent);
  TEST('CalculationExpressionOperationNodeTest', 'SignRelatedFunctionsPixelsOnly',
    CalculationExpressionOperationNodeTest_SignRelatedFunctionsPixelsOnly);
  TEST('CalculationExpressionOperationNodeTest', 'SignRelatedFunctions',
    CalculationExpressionOperationNodeTest_SignRelatedFunctions);
  TEST('CalculationExpressionOperationNodeTest', 'ExplicitPixelsAndPercent',
    CalculationExpressionOperationNodeTest_ExplicitPixelsAndPercent);
  TEST('CalculationExpressionOperationNodeTest', 'NonExplicitPixelsAndPercent',
    CalculationExpressionOperationNodeTest_NonExplicitPixelsAndPercent);
  TEST('CalculationExpressionOperationNodeTest', 'ProgressNotation',
    CalculationExpressionOperationNodeTest_ProgressNotation);
  TEST('CalculationExpressionOperationNodeTest', 'ColorChannelKeywordNode',
    CalculationExpressionOperationNodeTest_ColorChannelKeywordNode);
  TEST('CalculationExpressionOperationNodeTest', 'ColorChannelKeywordNode_Equals',
    CalculationExpressionOperationNodeTest_ColorChannelKeywordNode_Equals);
  TEST('CalculationExpressionOperationNodeTest', 'ColorChannelKeywordNode_Evaluate',
    CalculationExpressionOperationNodeTest_ColorChannelKeywordNode_Evaluate);
  TEST('MathFunctionsTest', 'EvaluateSteppedValueFunction_SmallB',
    MathFunctionsTest_EvaluateSteppedValueFunction_SmallB);
  TEST('MathFunctionsTest', 'FmodIsExact', MathFunctionsTest_FmodIsExact);
  TEST('MathFunctionsTest', 'Degrees', MathFunctionsTest_Degrees);
  TEST('LengthTest', 'SizingKeywords', LengthTest_SizingKeywords);
end;

end.
