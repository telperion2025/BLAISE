{ v8_numbers_unittest - after Chromium 150's v8/test/unittests/numbers/conversions-unittest.cc and
  v8/test/mjsunit/math-pow.js. Copyright 2011 the V8 project authors. Modulo and the large whole numbers are written for
  BLAISE. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  Not here: what is not in v8.conversions yet. }
unit v8_numbers_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.conversions, v8.ieee754;

{ numbers that are too large, and what is no number at all }
const
  Inf = 1.0 / 0.0;
  kNaN = 0.0 / 0.0;
  kMaxSafeInteger = 9007199254740991.0;

{ the very same number, with the sign of 0. All that are none are the same }
procedure CheckSame(Expected, Value: Double; const What: string);
begin
  { compared bit by bit, as 0 and -0 are equal otherwise }
  EXPECT_TRUE((PQWord(@Expected)^ = PQWord(@Value)^) or ((Expected <> Expected) and (Value <> Value)),
    What + ' gives ' + FloatToStr(Value) + ', not ' + FloatToStr(Expected));
end;

{ the rules of the language, which differ from those of C in some places }
procedure MathPow;
var
  MinusZero: Double;

  procedure Check(Expected, X, Y: Double);
  begin
    CheckSame(Expected, Pow(X, Y), FloatToStr(X) + ' ** ' + FloatToStr(Y));
  end;

begin
  { only the bit for the sign is set }
  PQWord(@MinusZero)^ := QWord(1) shl 63;
  Check(4, 2, 2);
  Check(2147483648, 2, 31);
  Check(0.25, 2, -2);
  Check(0.0625, 2, -4);
  Check(1, 1, 100);
  Check(0, 0, 1000);
  { anything with no number gives no number }
  Check(kNaN, 2, kNaN);
  Check(kNaN, 0, kNaN);
  Check(kNaN, MinusZero, kNaN);
  Check(kNaN, Inf, kNaN);
  Check(kNaN, -Inf, kNaN);
  { but whatever is raised to 0 is 1 }
  Check(1, kNaN, 0);
  Check(1, kNaN, MinusZero);
  Check(kNaN, kNaN, kNaN);
  Check(kNaN, kNaN, 2.2);
  Check(kNaN, kNaN, 1);
  Check(kNaN, kNaN, -1);
  Check(kNaN, kNaN, -2.2);
  Check(kNaN, kNaN, Inf);
  Check(kNaN, kNaN, -Inf);
  { more than 1 grows without end, less than 1 goes to 0 }
  Check(Inf, 1.1, Inf);
  Check(Inf, -1.1, Inf);
  Check(Inf, 2, Inf);
  Check(Inf, -2, Inf);
  Check(0, 1.1, -Inf);
  Check(0, -1.1, -Inf);
  Check(0, 2, -Inf);
  Check(0, -2, -Inf);
  { in C this is 1 }
  Check(kNaN, 1, Inf);
  Check(kNaN, 1, -Inf);
  Check(kNaN, -1, Inf);
  Check(kNaN, -1, -Inf);
  Check(0, 0.1, Inf);
  Check(0, -0.1, Inf);
  Check(0, 0.999, Inf);
  Check(0, -0.999, Inf);
  Check(Inf, 0.1, -Inf);
  Check(Inf, -0.1, -Inf);
  Check(Inf, 0.999, -Inf);
  Check(Inf, -0.999, -Inf);
  { from a number without end }
  Check(Inf, Inf, 0.1);
  Check(Inf, Inf, 2);
  Check(0, Inf, -0.1);
  Check(0, Inf, -2);
  { only an odd whole number keeps the sign }
  Check(-Inf, -Inf, 3);
  Check(-Inf, -Inf, 13);
  Check(Inf, -Inf, 3.1);
  Check(Inf, -Inf, 2);
  Check(MinusZero, -Inf, -3);
  Check(MinusZero, -Inf, -13);
  Check(0, -Inf, -3.1);
  Check(0, -Inf, -2);
  { from 0 }
  Check(0, 0, 1.1);
  Check(0, 0, 2);
  Check(Inf, 0, -1.1);
  Check(Inf, 0, -2);
  Check(MinusZero, MinusZero, 3);
  Check(MinusZero, MinusZero, 13);
  Check(0, MinusZero, 3.1);
  Check(0, MinusZero, 2);
  Check(-Inf, MinusZero, -3);
  Check(-Inf, MinusZero, -13);
  Check(Inf, MinusZero, -3.1);
  Check(Inf, MinusZero, -2);
  { there is no such root of a number below 0 }
  Check(kNaN, -0.00001, 1.1);
  Check(kNaN, -0.00001, -1.1);
  Check(kNaN, -1.1, 1.1);
  Check(kNaN, -1.1, -1.1);
  Check(kNaN, -2, 1.1);
  Check(kNaN, -2, -1.1);
  Check(kNaN, -1000, 1.1);
  Check(kNaN, -1000, -1.1);
  { a half is not quite the same as a square root }
  Check(0, MinusZero, 0.5);
  Check(0, MinusZero, 0.6);
  Check(MinusZero, MinusZero, 1);
  Check(MinusZero, MinusZero, 10000000001);
  Check(Inf, MinusZero, -0.5);
  Check(Inf, MinusZero, -0.6);
  Check(-Inf, MinusZero, -1);
  Check(-Inf, MinusZero, -10000000001);
  Check(4, 16, 0.5);
  Check(kNaN, -16, 0.5);
  Check(0.25, 16, -0.5);
  Check(kNaN, -16, -0.5);
  Check(Inf, -Inf, Inf);
  Check(0, -Inf, -Inf);
  Check(1, 0, 0);
  Check(0, 0, Inf);
  Check(kNaN, kNaN, 0.5);
  Check(kNaN, kNaN, -0.5);
  { 2 ** -1074 is the smallest number above 0 that there is }
  CheckSame(4.4501477170144023e-308, (Pow(2, 53) - 1) * Pow(2, -1074), '2 ** 53');
  CheckSame(2.2250738585072014e-308, Pow(2, 52) * Pow(2, -1074), '2 ** 52');
end;

{ what is left after dividing, with the sign of the first }
procedure MathModulo;
var
  MinusZero: Double;

  procedure Check(Expected, X, Y: Double);
  begin
    CheckSame(Expected, Modulo(X, Y), FloatToStr(X) + ' % ' + FloatToStr(Y));
  end;

begin
  PQWord(@MinusZero)^ := QWord(1) shl 63;
  { the second one's sign does not count }
  Check(1, 7, 3);
  Check(-1, -7, 3);
  Check(1, 7, -3);
  { also when nothing is left }
  Check(MinusZero, -6, 3);
  Check(MinusZero, MinusZero, 3);
  Check(1.5, 5.5, 2);
  { nothing to divide }
  Check(5, 5, Inf);
  Check(kNaN, Inf, 5);
  Check(kNaN, 5, 0);
  Check(kNaN, kNaN, 5);
  { exact, however large the first is }
  Check(1, 1e300, 7);
  Check(0, 5e-324 * 3, 5e-324);
end;

{ only the lowest 32 bits stay }
procedure TestDoubleToInt32;
const
  kPairs: array[0..12] of record
    Number: Double;
    Value: LongInt;
  end = ((Number: 0; Value: 0), (Number: kNaN; Value: 0), (Number: Inf; Value: 0), (Number: -Inf; Value: 0),
    (Number: 3.14; Value: 3), (Number: 1.99; Value: 1), (Number: -1.99; Value: -1),
    (Number: Low(LongInt); Value: Low(LongInt)), (Number: High(LongInt); Value: High(LongInt)),
    (Number: kMaxSafeInteger; Value: -1), (Number: -kMaxSafeInteger; Value: 1),
    (Number: kMaxSafeInteger + 1; Value: 0), (Number: -kMaxSafeInteger - 1; Value: 0));
var
  I: LongInt;
begin
  for I := 0 to High(kPairs) do
    EXPECT_EQ(kPairs[I].Value, DoubleToInt32(kPairs[I].Number));
end;

{ numbers of any length, to the base 16, 8, 2 and 10 }
procedure TestBigIntLiteralToDecimal;
begin
  EXPECT_EQ('0', string(BigIntLiteralToDecimal('0x0')));
  EXPECT_EQ('255', string(BigIntLiteralToDecimal('0xfF')));
  EXPECT_EQ('8', string(BigIntLiteralToDecimal('0o10')));
  EXPECT_EQ('5', string(BigIntLiteralToDecimal('0b101')));
  EXPECT_EQ('12345678901234567890123', string(BigIntLiteralToDecimal('12345678901234567890123')));
  { one more than fits into 128 bits }
  EXPECT_EQ('340282366920938463463374607431768211456',
    string(BigIntLiteralToDecimal('0x100000000000000000000000000000000')));
end;

procedure RegisterTests;
begin
  TEST('ConversionsTest', 'DoubleToInt32', TestDoubleToInt32);
  TEST('ConversionsTest', 'BigIntLiteralToDecimal', TestBigIntLiteralToDecimal);
  TEST('Ieee754', 'MathPow', MathPow);
  TEST('Ieee754', 'MathModulo', MathModulo);
end;

end.
