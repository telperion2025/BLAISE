{ layout_unit_unittest - after Chromium 150's third_party/blink/renderer/
  platform/geometry/layout_unit_test.cc. Copyright 2014 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: what is about TextRunLayoutUnit and InlineLayoutUnit, and
  ConstExprCtor, which is for the C++ compiler; and that kIntMax without a sign
  becomes the largest of all. }
unit layout_unit_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blink.layout_unit, blink.math_functions;

{ compares the bits, so that nothing is rounded }
procedure EXPECT_EQ(const Wanted, Got: TLayoutUnit); overload;
begin
  blaise.testing.EXPECT_EQ(Wanted.RawValue, Got.RawValue);
end;

{ about the same is enough }
procedure EXPECT_NEAR(Wanted, Got, Tolerance: Double);
begin
  EXPECT_TRUE(Abs(Wanted - Got) <= Tolerance);
end;

{ numbers that are too large become the largest one there is }
procedure LayoutUnitTest_LayoutUnitInt;
var MaxInternalRepresentation: LongInt;
begin
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(Low(LongInt)).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(Low(LongInt) div 2).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(TLayoutUnit.kIntMin - 1).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(TLayoutUnit.kIntMin).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin + 1, LayoutUnit(TLayoutUnit.kIntMin + 1).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin div 2, LayoutUnit(TLayoutUnit.kIntMin div 2).ToInt);
  EXPECT_EQ(-10000, LayoutUnit(-10000).ToInt);
  EXPECT_EQ(-1000, LayoutUnit(-1000).ToInt);
  EXPECT_EQ(-100, LayoutUnit(-100).ToInt);
  EXPECT_EQ(-10, LayoutUnit(-10).ToInt);
  EXPECT_EQ(-1, LayoutUnit(-1).ToInt);
  EXPECT_EQ(0, LayoutUnit(0).ToInt);
  EXPECT_EQ(1, LayoutUnit(1).ToInt);
  EXPECT_EQ(100, LayoutUnit(100).ToInt);
  EXPECT_EQ(1000, LayoutUnit(1000).ToInt);
  EXPECT_EQ(10000, LayoutUnit(10000).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax div 2, LayoutUnit(TLayoutUnit.kIntMax div 2).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax - 1, LayoutUnit(TLayoutUnit.kIntMax - 1).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(TLayoutUnit.kIntMax).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(TLayoutUnit.kIntMax + 1).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(High(LongInt) div 2).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(High(LongInt)).ToInt);
  EXPECT_EQ(0, LayoutUnit(0).RawValue);
  { the largest without a fraction }
  MaxInternalRepresentation := High(LongInt) xor (1 shl TLayoutUnit.kFractionalBits - 1);
  EXPECT_EQ(MaxInternalRepresentation, LayoutUnit(TLayoutUnit.kIntMax).RawValue);
  EXPECT_EQ(TLayoutUnit.kRawValueMax, LayoutUnit(TLayoutUnit.kIntMax + 100).RawValue);
  EXPECT_EQ((TLayoutUnit.kIntMax - 100) shl TLayoutUnit.kFractionalBits,
    LayoutUnit(TLayoutUnit.kIntMax - 100).RawValue);
  EXPECT_EQ(TLayoutUnit.kRawValueMin, LayoutUnit(TLayoutUnit.kIntMin).RawValue);
  EXPECT_EQ(TLayoutUnit.kRawValueMin, LayoutUnit(TLayoutUnit.kIntMin - 100).RawValue);
  EXPECT_EQ((TLayoutUnit.kIntMin + 100) * (1 shl TLayoutUnit.kFractionalBits),
    LayoutUnit(TLayoutUnit.kIntMin + 100).RawValue);
end;

{ also those that have no sign }
procedure LayoutUnitTest_LayoutUnitUnsigned;
const kOverflowed = TLayoutUnit.kIntMax + 100; kNotOverflowed = TLayoutUnit.kIntMax - 100;
begin
  EXPECT_EQ(0, LayoutUnit(LongWord(0)).RawValue);
  EXPECT_EQ(TLayoutUnit.kRawValueMax, LayoutUnit(kOverflowed).RawValue);
  EXPECT_EQ((TLayoutUnit.kIntMax - 100) shl TLayoutUnit.kFractionalBits, LayoutUnit(kNotOverflowed).RawValue);
end;

{ and those with 64 bits }
procedure LayoutUnitTest_Int64;
var RawMin, RawMax: LongInt;
begin
  RawMin := Low(LongInt);
  EXPECT_EQ(LayoutUnit(Int64(RawMin) - 100), TLayoutUnit.Min);
  RawMax := High(LongInt);
  EXPECT_EQ(LayoutUnit(Int64(RawMax) + 100), TLayoutUnit.Max);
  EXPECT_EQ(LayoutUnit(QWord(RawMax) + 100), TLayoutUnit.Max);
end;

{ one is cut into 64 parts, and what is finer than that is lost }
procedure LayoutUnitTest_LayoutUnitFloat;
const kTolerance = 1.0 / TLayoutUnit.kFixedPointDenominator;
begin
  EXPECT_DOUBLE_EQ(1.0, LayoutUnit(1.0).ToFloat);
  EXPECT_DOUBLE_EQ(1.25, LayoutUnit(1.25).ToFloat);
  EXPECT_EQ(LayoutUnit(1.25), LayoutUnit(1.25 + kTolerance / 2));
  EXPECT_EQ(LayoutUnit(-2.0), LayoutUnit(-2.0 - kTolerance / 2));
  EXPECT_NEAR(LayoutUnit(1.1).ToFloat, 1.1, kTolerance);
  EXPECT_NEAR(LayoutUnit(1.33).ToFloat, 1.33, kTolerance);
  EXPECT_NEAR(LayoutUnit(1.3333).ToFloat, 1.3333, kTolerance);
  EXPECT_NEAR(LayoutUnit(1.53434).ToFloat, 1.53434, kTolerance);
  EXPECT_NEAR(LayoutUnit(345634).ToFloat, 345634.0, kTolerance);
  EXPECT_NEAR(LayoutUnit(345634.12335).ToFloat, 345634.12335, kTolerance);
  EXPECT_NEAR(LayoutUnit(-345634.12335).ToFloat, -345634.12335, kTolerance);
  EXPECT_NEAR(LayoutUnit(-345634).ToFloat, -345634.0, kTolerance);
  
  { there is no infinity, and what is no number becomes 0 }
  EXPECT_EQ(TLayoutUnit.Max, LayoutUnit(kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Max, LayoutUnit(Infinity));
  EXPECT_EQ(TLayoutUnit.Min, LayoutUnit(-kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Min, LayoutUnit(-Infinity));
  EXPECT_EQ(LayoutUnit(0), TLayoutUnit.Clamp(NaN));
end;

{ to the next part above }
procedure LayoutUnitTest_FromFloatCeil;
const kTolerance = 1.0 / TLayoutUnit.kFixedPointDenominator;
begin
  EXPECT_EQ(LayoutUnit(1.25), TLayoutUnit.FromFloatCeil(1.25));
  EXPECT_EQ(LayoutUnit(1.25 + kTolerance), TLayoutUnit.FromFloatCeil(1.25 + kTolerance / 2));
  EXPECT_EQ(LayoutUnit(0), TLayoutUnit.FromFloatCeil((-kTolerance) / 2));
  
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatCeil(kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatCeil(Infinity));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatCeil(-kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatCeil(-Infinity));
  EXPECT_EQ(LayoutUnit(0), TLayoutUnit.FromFloatCeil(NaN));
end;

{ to the next part below }
procedure LayoutUnitTest_FromFloatFloor;
const kTolerance = 1.0 / TLayoutUnit.kFixedPointDenominator;
begin
  EXPECT_EQ(LayoutUnit(1.25), TLayoutUnit.FromFloatFloor(1.25));
  EXPECT_EQ(LayoutUnit(1.25), TLayoutUnit.FromFloatFloor(1.25 + kTolerance / 2));
  EXPECT_EQ(LayoutUnit(-kTolerance), TLayoutUnit.FromFloatFloor((-kTolerance) / 2));
  
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatFloor(kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatFloor(Infinity));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatFloor(-kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatFloor(-Infinity));
  EXPECT_EQ(LayoutUnit(0), TLayoutUnit.FromFloatFloor(NaN));
end;

{ to the nearest part }
procedure LayoutUnitTest_FromFloatRound;
const kTolerance = 1.0 / TLayoutUnit.kFixedPointDenominator;
begin
  EXPECT_EQ(LayoutUnit(1.25), TLayoutUnit.FromFloatRound(1.25));
  EXPECT_EQ(LayoutUnit(1.25), TLayoutUnit.FromFloatRound(1.25 + kTolerance / 4));
  EXPECT_EQ(LayoutUnit(1.25 + kTolerance), TLayoutUnit.FromFloatRound(1.25 + kTolerance * 3 / 4));
  EXPECT_EQ(LayoutUnit(-kTolerance), TLayoutUnit.FromFloatRound((-kTolerance) * 3 / 4));
  
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatRound(kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.FromFloatRound(Infinity));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatRound(-kMaxFloat));
  EXPECT_EQ(TLayoutUnit.Min, TLayoutUnit.FromFloatRound(-Infinity));
  EXPECT_EQ(LayoutUnit(0), TLayoutUnit.FromFloatRound(NaN));
end;

{ a half goes up, also for numbers below 0 }
procedure LayoutUnitTest_LayoutUnitRounding;
var Epsilon: TLayoutUnit;
begin
  EXPECT_EQ(-2, LayoutUnit(-1.9).Round);
  EXPECT_EQ(-2, LayoutUnit(-1.6).Round);
  EXPECT_EQ(-2, TLayoutUnit.FromFloatRound(-1.51).Round);
  EXPECT_EQ(-1, TLayoutUnit.FromFloatRound(-1.5).Round);
  EXPECT_EQ(-1, TLayoutUnit.FromFloatRound(-1.49).Round);
  EXPECT_EQ(-1, LayoutUnit(-1.0).Round);
  EXPECT_EQ(-1, TLayoutUnit.FromFloatRound(-0.99).Round);
  EXPECT_EQ(-1, TLayoutUnit.FromFloatRound(-0.51).Round);
  EXPECT_EQ(0, TLayoutUnit.FromFloatRound(-0.50).Round);
  EXPECT_EQ(0, TLayoutUnit.FromFloatRound(-0.49).Round);
  EXPECT_EQ(0, LayoutUnit(-0.1).Round);
  EXPECT_EQ(0, LayoutUnit(0.0).Round);
  EXPECT_EQ(0, LayoutUnit(0.1).Round);
  EXPECT_EQ(0, TLayoutUnit.FromFloatRound(0.49).Round);
  EXPECT_EQ(1, TLayoutUnit.FromFloatRound(0.50).Round);
  EXPECT_EQ(1, TLayoutUnit.FromFloatRound(0.51).Round);
  EXPECT_EQ(1, LayoutUnit(0.99).Round);
  EXPECT_EQ(1, LayoutUnit(1.0).Round);
  EXPECT_EQ(1, TLayoutUnit.FromFloatRound(1.49).Round);
  EXPECT_EQ(2, TLayoutUnit.FromFloatRound(1.5).Round);
  EXPECT_EQ(2, TLayoutUnit.FromFloatRound(1.51).Round);
  EXPECT_EQ(High(LongInt) div TLayoutUnit.kFixedPointDenominator + 1, TLayoutUnit.Max.Round);
  { the smallest part there is }
  Epsilon.RawValue := 1;
  EXPECT_EQ(Low(LongInt) div TLayoutUnit.kFixedPointDenominator, (TLayoutUnit.Min + Epsilon).Round);
end;

{ two sides, of which one goes down and the other up, but not if they are the
  same }
procedure LayoutUnitTest_FromFloatEncompassRound;
var First, Second: TLayoutUnit;
begin
  TLayoutUnit.FromFloatEncompassRound(55.152481, 55.152481, First, Second);
  EXPECT_EQ(LayoutUnit(55.140625), First);
  EXPECT_EQ(LayoutUnit(55.140625), Second);
  TLayoutUnit.FromFloatEncompassRound(55.152481, 56.25, First, Second);
  EXPECT_EQ(LayoutUnit(55.140625), First);
  EXPECT_EQ(LayoutUnit(56.25), Second);
  TLayoutUnit.FromFloatEncompassRound(54.25, 55.152481, First, Second);
  EXPECT_EQ(LayoutUnit(54.25), First);
  EXPECT_EQ(LayoutUnit(55.156250), Second);
end;

{ the whole pixels that something takes depend on where it begins }
procedure LayoutUnitTest_LayoutUnitSnapSizeToPixel;
begin
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1), LayoutUnit(0)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1), LayoutUnit(0.5)));
  EXPECT_EQ(2, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(0)));
  EXPECT_EQ(2, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(0.49)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(0.5)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(0.75)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(0.99)));
  EXPECT_EQ(2, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(1)));
  { almost nothing is no pixel }
  EXPECT_EQ(0, SnapSizeToPixel(LayoutUnit(0.046875), LayoutUnit(0)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(0.078125), LayoutUnit(0)));
  EXPECT_EQ(0, SnapSizeToPixel(LayoutUnit(-0.046875), LayoutUnit(0)));
  EXPECT_EQ(-1, SnapSizeToPixel(LayoutUnit(-0.078125), LayoutUnit(0)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(0.5), LayoutUnit(1.5)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(0.99), LayoutUnit(1.5)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.0), LayoutUnit(1.5)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.49), LayoutUnit(1.5)));
  EXPECT_EQ(1, SnapSizeToPixel(LayoutUnit(1.5), LayoutUnit(1.5)));
  EXPECT_EQ(101, SnapSizeToPixel(LayoutUnit(100.5), LayoutUnit(100)));
  { at the ends of the range }
  EXPECT_EQ(TLayoutUnit.kIntMax, SnapSizeToPixel(LayoutUnit(TLayoutUnit.kIntMax), LayoutUnit(0.3)));
  EXPECT_EQ(TLayoutUnit.kIntMin, SnapSizeToPixel(LayoutUnit(TLayoutUnit.kIntMin), LayoutUnit(-0.3)));
end;

{ what comes out must stay in the range }
procedure LayoutUnitTest_LayoutUnitMultiplication;
var AHundredSizeT, OverflowIntSizeT: SizeInt; QuarterMax: LongInt; Source, Updated: TLayoutUnit;
begin
  EXPECT_EQ(1, (LayoutUnit(1) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(1) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(2) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(1, (LayoutUnit(2) * LayoutUnit(0.5)).ToInt);
  EXPECT_EQ(1, (LayoutUnit(0.5) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(100, (LayoutUnit(100) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(-1, (LayoutUnit(-1) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(-2, (LayoutUnit(-1) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(-2, (LayoutUnit(-2) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(-1, (LayoutUnit(-2) * LayoutUnit(0.5)).ToInt);
  EXPECT_EQ(-1, (LayoutUnit(-0.5) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(-100, (LayoutUnit(-100) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(1, (LayoutUnit(-1) * LayoutUnit(-1)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(-1) * LayoutUnit(-2)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(-2) * LayoutUnit(-1)).ToInt);
  EXPECT_EQ(1, (LayoutUnit(-2) * LayoutUnit(-0.5)).ToInt);
  EXPECT_EQ(1, (LayoutUnit(-0.5) * LayoutUnit(-2)).ToInt);
  EXPECT_EQ(100, (LayoutUnit(-100) * LayoutUnit(-1)).ToInt);
  { not exact, so it is rounded }
  EXPECT_EQ(333, (LayoutUnit(100) * LayoutUnit(3.33)).Round);
  EXPECT_EQ(-333, (LayoutUnit(-100) * LayoutUnit(3.33)).Round);
  EXPECT_EQ(333, (LayoutUnit(-100) * LayoutUnit(-3.33)).Round);
  AHundredSizeT := 100;
  EXPECT_EQ(100, (LayoutUnit(AHundredSizeT) * LayoutUnit(1)).ToInt);
  EXPECT_EQ(400, (AHundredSizeT * LayoutUnit(4)).ToInt);
  EXPECT_EQ(400, (LayoutUnit(4) * AHundredSizeT).ToInt);
  QuarterMax := TLayoutUnit.kIntMax div 4;
  EXPECT_EQ(QuarterMax * 2, (LayoutUnit(QuarterMax) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(QuarterMax * 3, (LayoutUnit(QuarterMax) * LayoutUnit(3)).ToInt);
  EXPECT_EQ(QuarterMax * 4, (LayoutUnit(QuarterMax) * LayoutUnit(4)).ToInt);
  { a little too much }
  EXPECT_EQ(TLayoutUnit.kIntMax, (LayoutUnit(QuarterMax) * LayoutUnit(5)).ToInt);
  OverflowIntSizeT := TLayoutUnit.kIntMax * 4;
  EXPECT_EQ(TLayoutUnit.kIntMax, (LayoutUnit(OverflowIntSizeT) * LayoutUnit(2)).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, (OverflowIntSizeT * LayoutUnit(4)).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, (LayoutUnit(4) * OverflowIntSizeT).ToInt);
  { so large that a number with 32 bits loses the last digits }
  Source := TLayoutUnit.FromRawValue(2147483009);
  EXPECT_FALSE(Source = LayoutUnit(Source * Single(1.0)));
  Updated := Source;
  Updated := LayoutUnit(Updated * Single(1.0));
  EXPECT_FALSE(Source = Updated);
end;

{ by a whole number, which needs no fraction }
procedure LayoutUnitTest_MultiplicationByInt;
var QuarterMax: LongInt;
begin
  QuarterMax := TLayoutUnit.kIntMax div 4;
  EXPECT_EQ(LayoutUnit(QuarterMax * 2), LayoutUnit(QuarterMax) * 2);
  EXPECT_EQ(LayoutUnit(QuarterMax * 3), LayoutUnit(QuarterMax) * 3);
  EXPECT_EQ(LayoutUnit(QuarterMax * 4), LayoutUnit(QuarterMax) * 4);
  EXPECT_EQ(TLayoutUnit.Max, LayoutUnit(QuarterMax) * 5);
end;

{ what is finer than a part is cut off }
procedure LayoutUnitTest_LayoutUnitDivision;
var AHundredSizeT: SizeInt;
begin
  EXPECT_EQ(1, (LayoutUnit(1) / LayoutUnit(1)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(1) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(2) / LayoutUnit(1)).ToInt);
  EXPECT_EQ(4, (LayoutUnit(2) / LayoutUnit(0.5)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(0.5) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(10, (LayoutUnit(100) / LayoutUnit(10)).ToInt);
  EXPECT_DOUBLE_EQ(0.5, (LayoutUnit(1) / LayoutUnit(2)).ToFloat);
  EXPECT_DOUBLE_EQ(0.25, (LayoutUnit(0.5) / LayoutUnit(2)).ToFloat);
  EXPECT_EQ(-1, (LayoutUnit(-1) / LayoutUnit(1)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(-1) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(-2, (LayoutUnit(-2) / LayoutUnit(1)).ToInt);
  EXPECT_EQ(-4, (LayoutUnit(-2) / LayoutUnit(0.5)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(-0.5) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(-10, (LayoutUnit(-100) / LayoutUnit(10)).ToInt);
  EXPECT_DOUBLE_EQ(-0.5, (LayoutUnit(-1) / LayoutUnit(2)).ToFloat);
  EXPECT_DOUBLE_EQ(-0.25, (LayoutUnit(-0.5) / LayoutUnit(2)).ToFloat);
  EXPECT_EQ(1, (LayoutUnit(-1) / LayoutUnit(-1)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(-1) / LayoutUnit(-2)).ToInt);
  EXPECT_EQ(2, (LayoutUnit(-2) / LayoutUnit(-1)).ToInt);
  EXPECT_EQ(4, (LayoutUnit(-2) / LayoutUnit(-0.5)).ToInt);
  EXPECT_EQ(0, (LayoutUnit(-0.5) / LayoutUnit(-2)).ToInt);
  EXPECT_EQ(10, (LayoutUnit(-100) / LayoutUnit(-10)).ToInt);
  EXPECT_DOUBLE_EQ(0.5, (LayoutUnit(-1) / LayoutUnit(-2)).ToFloat);
  EXPECT_DOUBLE_EQ(0.25, (LayoutUnit(-0.5) / LayoutUnit(-2)).ToFloat);
  AHundredSizeT := 100;
  EXPECT_EQ(50, (LayoutUnit(AHundredSizeT) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(25, (AHundredSizeT / LayoutUnit(4)).ToInt);
  EXPECT_EQ(4, (LayoutUnit(400) / AHundredSizeT).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax div 2, (LayoutUnit(TLayoutUnit.kIntMax) / LayoutUnit(2)).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, (LayoutUnit(TLayoutUnit.kIntMax) / LayoutUnit(0.5)).ToInt);
end;

procedure LayoutUnitTest_LayoutUnitDivisionByInt;
begin
  EXPECT_EQ(LayoutUnit(1), LayoutUnit(1) / 1);
  EXPECT_EQ(LayoutUnit(0.5), LayoutUnit(1) / 2);
  EXPECT_EQ(LayoutUnit(-0.5), LayoutUnit(1) / -2);
  EXPECT_EQ(LayoutUnit(-0.5), LayoutUnit(-1) / 2);
  EXPECT_EQ(LayoutUnit(0.5), LayoutUnit(-1) / -2);
  EXPECT_DOUBLE_EQ(Double(TLayoutUnit.kIntMax) / 2, (LayoutUnit(TLayoutUnit.kIntMax) / 2).ToDouble);
end;

{ multiplies and divides at once, so that what is in between may be larger than
  the range }
procedure LayoutUnitTest_LayoutUnitMulDiv;
var kMaxValue, kMinValue, kEpsilon, kLargerInt, kLargerInt2: TLayoutUnit;
begin
  kMaxValue := TLayoutUnit.Max;
  kMinValue := TLayoutUnit.Min;
  kEpsilon := LayoutUnit(0).AddEpsilon;
  EXPECT_EQ(kMaxValue, kMaxValue.MulDiv(kMaxValue, kMaxValue));
  EXPECT_EQ(kMinValue, kMinValue.MulDiv(kMinValue, kMinValue));
  EXPECT_EQ(kMinValue, kMaxValue.MulDiv(kMinValue, kMaxValue));
  EXPECT_EQ(kMaxValue, kMinValue.MulDiv(kMinValue, kMaxValue));
  EXPECT_EQ(kMinValue + kEpsilon * 2, kMaxValue.MulDiv(kMaxValue, kMinValue));
  { more than there is room for }
  EXPECT_EQ(kMaxValue, kMaxValue.MulDiv(LayoutUnit(2), kEpsilon));
  EXPECT_EQ(kMinValue, kMinValue.MulDiv(LayoutUnit(2), kEpsilon));
  kLargerInt := LayoutUnit(16384);
  kLargerInt2 := LayoutUnit(32768);
  EXPECT_EQ(LayoutUnit(8192), kLargerInt.MulDiv(kLargerInt, kLargerInt2));
end;

{ to the next whole number above }
procedure LayoutUnitTest_LayoutUnitCeil;
begin
  EXPECT_EQ(0, LayoutUnit(0).Ceil);
  EXPECT_EQ(1, LayoutUnit(0.1).Ceil);
  EXPECT_EQ(1, LayoutUnit(0.5).Ceil);
  EXPECT_EQ(1, LayoutUnit(0.9).Ceil);
  EXPECT_EQ(1, LayoutUnit(1.0).Ceil);
  EXPECT_EQ(2, LayoutUnit(1.1).Ceil);
  EXPECT_EQ(0, LayoutUnit(-0.1).Ceil);
  EXPECT_EQ(0, LayoutUnit(-0.5).Ceil);
  EXPECT_EQ(0, LayoutUnit(-0.9).Ceil);
  EXPECT_EQ(-1, LayoutUnit(-1.0).Ceil);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(TLayoutUnit.kIntMax).Ceil);
  { the largest one cannot go further up }
  EXPECT_EQ(TLayoutUnit.kIntMax, (LayoutUnit(TLayoutUnit.kIntMax) - LayoutUnit(0.5)).Ceil);
  EXPECT_EQ(TLayoutUnit.kIntMax - 1, (LayoutUnit(TLayoutUnit.kIntMax) - LayoutUnit(1)).Ceil);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(TLayoutUnit.kIntMin).Ceil);
end;

{ to the next whole number below }
procedure LayoutUnitTest_LayoutUnitFloor;
begin
  EXPECT_EQ(0, LayoutUnit(0).Floor);
  EXPECT_EQ(0, LayoutUnit(0.1).Floor);
  EXPECT_EQ(0, LayoutUnit(0.5).Floor);
  EXPECT_EQ(0, LayoutUnit(0.9).Floor);
  EXPECT_EQ(1, LayoutUnit(1.0).Floor);
  EXPECT_EQ(1, LayoutUnit(1.1).Floor);
  EXPECT_EQ(-1, LayoutUnit(-0.1).Floor);
  EXPECT_EQ(-1, LayoutUnit(-0.5).Floor);
  EXPECT_EQ(-1, LayoutUnit(-0.9).Floor);
  EXPECT_EQ(-1, LayoutUnit(-1.0).Floor);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(TLayoutUnit.kIntMax).Floor);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(TLayoutUnit.kIntMin).Floor);
  EXPECT_EQ(TLayoutUnit.kIntMin, (LayoutUnit(TLayoutUnit.kIntMin) + LayoutUnit(0.5)).Floor);
  EXPECT_EQ(TLayoutUnit.kIntMin + 1, (LayoutUnit(TLayoutUnit.kIntMin) + LayoutUnit(1)).Floor);
end;

{ far too large }
procedure LayoutUnitTest_LayoutUnitFloatOverflow;
begin
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(176972000.0).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(-176972000.0).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMax, LayoutUnit(176972000.0).ToInt);
  EXPECT_EQ(TLayoutUnit.kIntMin, LayoutUnit(-176972000.0).ToInt);
end;

{ the smallest one has no counterpart, as in all such numbers }
procedure LayoutUnitTest_UnaryMinus;
var NegativeMax: TLayoutUnit;
begin
  EXPECT_EQ(LayoutUnit(0), -LayoutUnit(0));
  EXPECT_EQ(LayoutUnit(999), -LayoutUnit(-999));
  EXPECT_EQ(LayoutUnit(-999), -LayoutUnit(999));
  NegativeMax.RawValue := TLayoutUnit.Min.RawValue + 1;
  EXPECT_EQ(NegativeMax, -TLayoutUnit.Max);
  EXPECT_EQ(TLayoutUnit.Max, -NegativeMax);
  EXPECT_EQ(TLayoutUnit.Max, -TLayoutUnit.Min);
end;

{ one more, and at the end no more }
procedure LayoutUnitTest_LayoutUnitPlusPlus;
begin
  EXPECT_EQ(LayoutUnit(-1), LayoutUnit(-2) + 1);
  EXPECT_EQ(LayoutUnit(0), LayoutUnit(-1) + 1);
  EXPECT_EQ(LayoutUnit(1), LayoutUnit(0) + 1);
  EXPECT_EQ(LayoutUnit(2), LayoutUnit(1) + 1);
  EXPECT_EQ(TLayoutUnit.Max, TLayoutUnit.Max + 1);
end;

{ the rest has the sign of the first number }
procedure LayoutUnitTest_IntMod;
begin
  EXPECT_EQ(LayoutUnit(5), LayoutUnit(55) mod LayoutUnit(10));
  EXPECT_EQ(LayoutUnit(5), LayoutUnit(55) mod LayoutUnit(-10));
  EXPECT_EQ(LayoutUnit(-5), LayoutUnit(-55) mod LayoutUnit(10));
  EXPECT_EQ(LayoutUnit(-5), LayoutUnit(-55) mod LayoutUnit(-10));
  EXPECT_EQ(LayoutUnit(1.5), LayoutUnit(7.5) mod LayoutUnit(3));
  EXPECT_EQ(LayoutUnit(1.25), LayoutUnit(7.5) mod LayoutUnit(3.125));
  EXPECT_EQ(LayoutUnit(0), LayoutUnit(7.5) mod LayoutUnit(2.5));
  EXPECT_EQ(LayoutUnit(0), LayoutUnit(0) mod LayoutUnit(123));
end;

{ is there anything after the point? }
procedure LayoutUnitTest_Fraction;
begin
  EXPECT_TRUE(LayoutUnit(-1.9).HasFraction);
  EXPECT_TRUE(LayoutUnit(-1.6).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-1.51).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-1.5).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-1.49).HasFraction);
  EXPECT_FALSE(LayoutUnit(-1.0).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-0.95).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-0.51).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-0.50).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(-0.49).HasFraction);
  EXPECT_TRUE(LayoutUnit(-0.1).HasFraction);
  EXPECT_FALSE(LayoutUnit(-1.0).HasFraction);
  EXPECT_FALSE(LayoutUnit(0.0).HasFraction);
  EXPECT_TRUE(LayoutUnit(0.1).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(0.49).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(0.50).HasFraction);
  EXPECT_TRUE(TLayoutUnit.FromFloatRound(0.51).HasFraction);
  EXPECT_TRUE(LayoutUnit(0.95).HasFraction);
  EXPECT_FALSE(LayoutUnit(1.0).HasFraction);
end;

{ 64 parts }
procedure LayoutUnitTest_FixedConsts;
begin
  EXPECT_EQ(TLayoutUnit.kFractionalBits, 6);
end;

procedure RegisterTests;
begin
  TEST('LayoutUnitTest', 'LayoutUnitInt', LayoutUnitTest_LayoutUnitInt);
  TEST('LayoutUnitTest', 'LayoutUnitUnsigned', LayoutUnitTest_LayoutUnitUnsigned);
  TEST('LayoutUnitTest', 'Int64', LayoutUnitTest_Int64);
  TEST('LayoutUnitTest', 'LayoutUnitFloat', LayoutUnitTest_LayoutUnitFloat);
  TEST('LayoutUnitTest', 'FromFloatCeil', LayoutUnitTest_FromFloatCeil);
  TEST('LayoutUnitTest', 'FromFloatFloor', LayoutUnitTest_FromFloatFloor);
  TEST('LayoutUnitTest', 'FromFloatRound', LayoutUnitTest_FromFloatRound);
  TEST('LayoutUnitTest', 'LayoutUnitRounding', LayoutUnitTest_LayoutUnitRounding);
  TEST('LayoutUnitTest', 'FromFloatEncompassRound', LayoutUnitTest_FromFloatEncompassRound);
  TEST('LayoutUnitTest', 'LayoutUnitSnapSizeToPixel', LayoutUnitTest_LayoutUnitSnapSizeToPixel);
  TEST('LayoutUnitTest', 'LayoutUnitMultiplication', LayoutUnitTest_LayoutUnitMultiplication);
  TEST('LayoutUnitTest', 'MultiplicationByInt', LayoutUnitTest_MultiplicationByInt);
  TEST('LayoutUnitTest', 'LayoutUnitDivision', LayoutUnitTest_LayoutUnitDivision);
  TEST('LayoutUnitTest', 'LayoutUnitDivisionByInt', LayoutUnitTest_LayoutUnitDivisionByInt);
  TEST('LayoutUnitTest', 'LayoutUnitMulDiv', LayoutUnitTest_LayoutUnitMulDiv);
  TEST('LayoutUnitTest', 'LayoutUnitCeil', LayoutUnitTest_LayoutUnitCeil);
  TEST('LayoutUnitTest', 'LayoutUnitFloor', LayoutUnitTest_LayoutUnitFloor);
  TEST('LayoutUnitTest', 'LayoutUnitFloatOverflow', LayoutUnitTest_LayoutUnitFloatOverflow);
  TEST('LayoutUnitTest', 'UnaryMinus', LayoutUnitTest_UnaryMinus);
  TEST('LayoutUnitTest', 'LayoutUnitPlusPlus', LayoutUnitTest_LayoutUnitPlusPlus);
  TEST('LayoutUnitTest', 'IntMod', LayoutUnitTest_IntMod);
  TEST('LayoutUnitTest', 'Fraction', LayoutUnitTest_Fraction);
  TEST('LayoutUnitTest', 'FixedConsts', LayoutUnitTest_FixedConsts);
end;

end.
