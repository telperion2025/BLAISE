{ safe_numerics_unittest - tests of base.numerics.checked_math, clamped_math and
  safe_conversions. Ported from base/safe_numerics_unittest.cc, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is not here: FloatingPointMath and all else with checked or clamped
  numbers with a point; what the compiler checks (static_assert, StrictNumeric,
  the class deductions); IsValidAnd, IsInvalidOr, UnsignedAbs, Cast, and
  TemplatedSafeMath, which are about functions and kinds that are not ported.
  Results have the kind of the first number here, so tests that rely on a wider
  one say what is right here. }
unit safe_numerics_unittest;

{$mode delphi}{$H+}{$Q-}{$R-}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.numerics.checked_math, base.numerics.clamped_math, base.numerics.safe_conversions, blaise.testing;

const
  kInfinity: Double = 1.0 / 0.0;
  kNaN: Double = 0.0 / 0.0;

type
  { all that is the same for each kind of number }
  TArithmetic<T> = class
    class function X(A: T): TCheckedNumeric<T>; static;
    class function Y(A: T): TClampedNumeric<T>; static;
    class procedure Same(Wanted: T; const Got: TCheckedNumeric<T>); overload; static;
    class procedure Same(Wanted: T; const Got: TClampedNumeric<T>); overload; static;
    class procedure Good(const Got: TCheckedNumeric<T>); static;
    class procedure Bad(const Got: TCheckedNumeric<T>); static;
    class procedure TestAll; static;
  end;

  TSignedArithmetic<T> = class(TArithmetic<T>)
    class procedure TestSigned; static;
  end;

  TUnsignedArithmetic<T> = class(TArithmetic<T>)
    class procedure TestUnsigned; static;
  end;

var
  { counts within one test, to find it in the file }
  Checks: LongInt;

function Where(Size: SizeInt): string;
begin
  Inc(Checks);
  Result := Format('%d bits, check %d', [Size * 8, Checks]);
end;

{ a number that knows when it has become too large }
class function TArithmetic<T>.X(A: T): TCheckedNumeric<T>;
begin
  if IsSignedType<T> then Result := Int64(A) else Result := QWord(A);
end;

{ a number that stops at the largest one }
class function TArithmetic<T>.Y(A: T): TClampedNumeric<T>;
begin
  if IsSignedType<T> then Result := Int64(A) else Result := QWord(A);
end;

class procedure TArithmetic<T>.Same(Wanted: T; const Got: TCheckedNumeric<T>);
begin
  EXPECT_TRUE(Got.IsValid, Where(SizeOf(T)));
  { 99 shows that there was no valid result }
  EXPECT_EQ(Int64(Wanted), Int64(Got.ValueOrDefault(T(99))), Where(SizeOf(T)));
end;

class procedure TArithmetic<T>.Same(Wanted: T; const Got: TClampedNumeric<T>);
begin
  EXPECT_EQ(Int64(Wanted), Int64(Got.RawValue), Where(SizeOf(T)));
end;

{ fits }
class procedure TArithmetic<T>.Good(const Got: TCheckedNumeric<T>);
begin
  EXPECT_TRUE(Got.IsValid, Where(SizeOf(T)));
end;

{ does not fit }
class procedure TArithmetic<T>.Bad(const Got: TCheckedNumeric<T>);
begin
  EXPECT_FALSE(Got.IsValid, Where(SizeOf(T)));
end;

class procedure TArithmetic<T>.TestAll;
var Lowest, Highest: T; New: array of TCheckedNumeric<T>;
begin
  { as this kind of number has them }
  Lowest := LowestOf<T>;
  Highest := HighestOf<T>;
  { nobody has set it }
  New := nil;
  SetLength(New, 1);
  Same(0, New[0]);
  EXPECT_EQ(0, Int64(New[0].ValueOrDie));
  EXPECT_EQ(0, Int64(New[0].ValueOrDefault(1)));
  { too large, so it is the other value }
  EXPECT_EQ(1, Int64((X(Highest) * Highest).ValueOrDefault(1)));
  { with both numbers of the new kind, and then with one of them on either
    side }
  Same(2, X(1) + X(1));
  Same(0, X(1) - X(1));
  Same(1, X(1) * X(1));
  Same(1, X(1) div X(1));
  Same(2, 1 + X(1));
  Same(0, 1 - X(1));
  Same(1, 1 * X(1));
  Same(1, 1 div X(1));
  Same(2, X(1) + 1);
  Same(0, X(1) - 1);
  Same(1, X(1) * 1);
  Same(1, X(1) div 1);
  { the same with numbers that stop at the end }
  Same(2, Y(1) + Y(1));
  Same(0, Y(1) - Y(1));
  Same(1, Y(1) * Y(1));
  Same(1, Y(1) div Y(1));
  Same(2, 1 + Y(1));
  Same(0, 1 - Y(1));
  Same(1, 1 * Y(1));
  Same(1, 1 div Y(1));
  Same(2, Y(1) + 1);
  Same(0, Y(1) - 1);
  Same(1, Y(1) * 1);
  Same(1, Y(1) div 1);
  { without the sign }
  Same(0, X(0).Abs());
  Same(1, X(1).Abs());
  Same(Highest, X(Highest).Abs());
  Same(0, Y(0).Abs());
  Same(1, Y(1).Abs());
  Same(Highest, Y(Highest).Abs());
  { near the ends of the range }
  Same(1, (X(0) + 1));
  Same(2, (X(1) + 1));
  Good(X(Lowest) + 1);
  Bad(X(Highest) + Highest);
  Same(1, (Y(0) + 1));
  Same(2, (Y(1) + 1));
  Same(Lowest + 1, Y(Lowest) + 1);
  Same(Highest, Y(Highest) + Highest);
  Same(0, (X(1) - 1));
  Good(X(Highest) - 1);
  Same(0, (Y(1) - 1));
  Same(Highest - 1, Y(Highest) - 1);
  Same(0, (X(0) * 1));
  Same(1, (X(1) * 1));
  Same(0, (X(0) * 0));
  Bad(X(Highest) * Highest);
  Same(0, (Y(0) * 1));
  Same(1, (Y(1) * 1));
  Same(0, (Y(0) * 0));
  Same(Highest, Y(Highest) * Highest);
  Same(0, X(0) div 1);
  Same(Lowest div 2, X(Lowest) div 2);
  Same(Highest div 2, X(Highest) div 2);
  { there is no result, so it is not valid }
  Bad(X(1) div 0);
  Same(0, Y(0) div 1);
  Same(Lowest div 2, Y(Lowest) div 2);
  Same(Highest div 2, Y(Highest) div 2);
  { but here it is the largest number }
  Same(Highest, Y(1) div 0);
  { and 0 for this one }
  Same(0, Y(0) div 0);
end;

class procedure TSignedArithmetic<T>.TestSigned;
{ for numbers with a sign }
var Lowest, Highest: T; Bits: LongInt;
begin
  Lowest := LowestOf<T>;
  Highest := HighestOf<T>;
  Bits := IntegerBitsPlusSign<T>;
  { with the sign turned }
  Same(0, -X(0));
  Same(-1, -X(1));
  Same(1, -X(-1));
  Same(T(Highest * (-1)), -X(Highest));
  Same(0, -Y(0));
  Same(-1, -Y(1));
  Same(1, -Y(-1));
  Same(T(Highest * (-1)), -Y(Highest));
  Same(0, -Y(T(0)));
  Same(-1, -Y(T(1)));
  Same(-2, -Y(T(2)));
  Same(1, -Y(T(-1)));
  Same(2, -Y(T(-2)));
  Same(Highest, -Y(T(-1 * Highest)));
  { the lowest number has no counterpart, as there is one less above 0 }
  Same(Highest, -Y(Lowest));
  Same(0, (X(-1) + 1));
  Same(0, (Y(-1) + 1));
  Same(-1, (X(0) - 1));
  Same(-2, (X(-1) - 1));
  Same(-1, (Y(0) - 1));
  Same(-2, (Y(-1) - 1));
  Same(0, (X(-1) * 0));
  Same(0, (X(0) * (-1)));
  Same(-2, (X(-1) * 2));
  Same(0, (Y(-1) * 0));
  Same(0, (Y(0) * (-1)));
  Same(-2, (Y(-1) * 2));
  Same(Lowest, Y(-1) div 0);
  { the same, but here it is an error }
  Bad(-X(Lowest));
  Bad(X(Lowest).Abs());
  Same(1, X(-1).Abs());
  Same(Highest, X(-Highest).Abs());
  Same(Highest, Y(Lowest).Abs());
  Same(1, Y(-1).Abs());
  Same(Highest, Y(-Highest).Abs());
  { at both ends, into the range and out of it }
  Good(X(Highest) + (-1));
  Bad(X(Lowest) + (-1));
  Bad(X(Lowest) + Lowest);
  Same(Highest - 1, Y(Highest) + (-1));
  Same(Lowest, Y(Lowest) + (-1));
  Same( Lowest, Y(Lowest) + Lowest);
  Bad(X(Lowest) - 1);
  Good(X(Lowest) - (-1));
  Bad(X(Highest) - Lowest);
  Bad(X(Lowest) - Highest);
  Same(Lowest, Y(Lowest) - 1);
  Same(Lowest + 1, Y(Lowest) - (-1));
  Same( Highest, Y(Highest) - Lowest);
  Same( Lowest, Y(Lowest) - Highest);
  Bad(X(Lowest) * 2);
  Same(Lowest, Y(Lowest) * 2);
  { this too would be one more than the highest }
  Bad(X(Lowest) div (-1));
  Same(0, X(-1) div 2);
  Bad(X(Lowest) * (-1));
  Same(Highest, X(Lowest + 1) * T(-1));
  Same(Highest, X(-1) * T(Lowest + 1));
  Same(Lowest, X(Lowest) * T(1));
  Same(Lowest, X(1) * T(Lowest));
  Same(Highest, Y(Lowest) div (-1));
  Same(0, Y(-1) div 2);
  Same(Highest, Y(Lowest) * (-1));
  Same(Highest, Y(Lowest + 1) * T(-1));
  Same(Highest, Y(-1) * T(Lowest + 1));
  Same(Lowest, Y(Lowest) * T(1));
  Same(Lowest, Y(1) * T(Lowest));
  { the rest has the sign of the first number }
  Same(0, X(0) mod 2);
  Same(0, X(0) mod 1);
  Same(0, X(0) mod (-1));
  Same(0, X(0) mod (-2));
  Same(1, X(1) mod 2);
  Same(0, X(1) mod 1);
  Same(0, X(1) mod (-1));
  Same(1, X(1) mod (-2));
  Same(-1, X(-1) mod 2);
  Same(0, X(-1) mod 1);
  Same(0, X(-1) mod (-1));
  Same(-1, X(-1) mod (-2));
  Same(0, X(Lowest) mod 2);
  Same(0, X(Lowest) mod 1);
  Same(0, X(Lowest) mod (-1));
  Same(0, X(Lowest) mod (-2));
  Same(1, X(Highest) mod 2);
  Same(0, X(Highest) mod 1);
  Same(0, X(Highest) mod (-1));
  Same(1, X(Highest) mod (-2));
  Same(0, X(1) mod X(1));
  Same(0, 1 mod X(1));
  Bad(X(1) mod 0);
  { shifting by less than nothing, or by all bits }
  Bad(X(1) shl (-1));
  Bad(X(1) shl (Bits - 1));
  Bad(X(0) shl Bits);
  Bad(X(Highest) shl 1);
  { as far as it goes without touching the sign }
  Same(T(1) shl (Bits - 2), X(1) shl (Bits - 2));
  Same(0, X(0) shl (Bits - 1));
  Same(1, X(1) shl 0);
  Same(2, X(1) shl 1);
  Bad(X(1) shr Bits);
  Same( 0, X(1) shr (Bits - 1));
  Bad(X(1) shr (-1));
  { the same again with numbers that stop at the end }
  Same(0, Y(0) mod 2);
  Same(0, Y(0) mod 1);
  Same(0, Y(0) mod (-1));
  Same(0, Y(0) mod (-2));
  Same(1, Y(1) mod 2);
  Same(0, Y(1) mod 1);
  Same(0, Y(1) mod (-1));
  Same(1, Y(1) mod (-2));
  Same(-1, Y(-1) mod 2);
  Same(0, Y(-1) mod 1);
  Same(0, Y(-1) mod (-1));
  Same(-1, Y(-1) mod (-2));
  Same(0, Y(Lowest) mod 2);
  Same(0, Y(Lowest) mod 1);
  Same(0, Y(Lowest) mod (-1));
  Same(0, Y(Lowest) mod (-2));
  Same(1, Y(Highest) mod 2);
  Same(0, Y(Highest) mod 1);
  Same(0, Y(Highest) mod (-1));
  Same(1, Y(Highest) mod (-2));
  Same(0, Y(1) mod Y(1));
  Same(0, 1 mod Y(1));
  Same(T(1), Y(1) mod 0);
  Same(Highest, Y(1) shl (Bits - 1));
  Same(T(0), Y(0) shl Bits);
  Same(Highest, Y(Highest) shl 1);
  Same(T(1) shl (Bits - 2), Y(1) shl (Bits - 2));
  Same(0, Y(0) shl (Bits - 1));
  Same(1, Y(1) shl 0);
  Same(2, Y(1) shl 1);
  Same( 0, Y(1) shr Bits);
  Same( 0, Y(1) shr (Bits - 1));
  { the sign comes in from the left }
  Same( -1, Y(-1) shr (Bits - 1));
  Same(-1, Y(Lowest) shr Bits);
end;

class procedure TUnsignedArithmetic<T>.TestUnsigned;
{ for numbers without a sign }
var Lowest, Highest: T; Bits: LongInt;
begin
  Lowest := LowestOf<T>;
  Highest := HighestOf<T>;
  Bits := IntegerBitsPlusSign<T>;
  { numbers below 0 on the other side }
  Bad(X(Highest) - (-1));
  Same(Highest, Y(Highest) - (-1));
  Bad(X(Highest) * (-2));
  Bad(X(Highest) * QWord($FFFFFFFFFFFFFFFE));
  Same(Lowest, Y(Highest) * (-2));
  Same(0, Y(Highest) * TClampedNumeric<QWord>(Int64(-2)).RawValue);
  Good(-X(Lowest));
  Good(X(Lowest).Abs());
  Bad(X(Lowest) + (-1));
  Bad(X(Lowest) - 1);
  Same(0, X(Lowest) * 2);
  Same(0, X(1) div 2);
  Same(0, -Y(Lowest));
  Same(0, Y(Lowest).Abs());
  Same(Lowest, Y(Lowest) + (-1));
  Same(Lowest, Y(Lowest) - 1);
  Same(0, Y(Lowest) * 2);
  Same(0, Y(1) div 2);
  Same(0, X(0) mod 1);
  Same(0, X(1) mod 1);
  Same(1, X(1) mod 2);
  Same(0, X(Lowest) mod 2);
  Same(1, X(Highest) mod 2);
  Same(0, X(1) mod X(1));
  Same(0, 1 mod X(1));
  Bad(X(1) mod 0);
  Bad(X(1) shl Bits);
  Bad(X(1) shl (-1));
  Bad(X(0) shl Bits);
  Bad(X(Highest) shl 1);
  Same(T(1) shl (Bits - 1), X(1) shl (Bits - 1));
  Same(1, X(1) shl 0);
  Same(2, X(1) shl 1);
  Bad(X(1) shr Bits);
  Same( 0, X(1) shr (Bits - 1));
  Bad(X(1) shr (-1));
  { the single bits }
  Same(1, X(1) and 1);
  Same(0, X(1) and 0);
  Same(0, X(0) and 1);
  Same(Highest, X(Highest) and -1);
  Same(1, X(1) or 1);
  Same(1, X(1) or 0);
  Same(1, X(0) or 1);
  Same(0, X(0) or 0);
  Same(Highest, X(0) or (-1));
  Same(0, X(1) xor 1);
  Same(1, X(1) xor 0);
  Same(1, X(0) xor 1);
  Same(0, X(0) xor 0);
  Same(Highest, X(0) xor (-1));
  Same(Highest, not X(0));
  Same(0, Y(0) mod 1);
  Same(0, Y(1) mod 1);
  Same(1, Y(1) mod 2);
  Same(0, Y(Lowest) mod 2);
  Same(1, Y(Highest) mod 2);
  Same(0, Y(1) mod Y(1));
  Same(0, 1 mod Y(1));
  Same(T(1), Y(1) mod 0);
  Same(Highest, Y(1) shl Bits);
  Same(T(0), Y(0) shl Bits);
  Same(Highest, Y(Highest) shl 1);
  Same(T(1) shl (Bits - 1), Y(1) shl (Bits - 1));
  Same(1, Y(1) shl 0);
  Same(2, Y(1) shl 1);
  Same( 0, Y(1) shr Bits);
  Same( 0, Y(1) shr (Bits - 1));
  Same(1, Y(1) and 1);
  Same(0, Y(1) and 0);
  Same(0, Y(0) and 1);
  Same(Highest, Y(Highest) and -1);
  Same(1, Y(1) or 1);
  Same(1, Y(1) or 0);
  Same(1, Y(0) or 1);
  Same(0, Y(0) or 0);
  Same(Highest, Y(0) or (-1));
  Same(0, Y(1) xor 1);
  Same(1, Y(1) xor 0);
  Same(1, Y(0) xor 1);
  Same(0, Y(0) xor 0);
  Same(Highest, Y(0) xor (-1));
  Same(Highest, not Y(0));
end;

{ for each size of numbers with a sign }
procedure SignedIntegerMath;
begin
  Checks := 0;
  TArithmetic<ShortInt>.TestAll;
  TArithmetic<SmallInt>.TestAll;
  TArithmetic<LongInt>.TestAll;
  TArithmetic<Int64>.TestAll;
  Checks := 0;
  TSignedArithmetic<ShortInt>.TestSigned;
  TSignedArithmetic<SmallInt>.TestSigned;
  TSignedArithmetic<LongInt>.TestSigned;
  TSignedArithmetic<Int64>.TestSigned;
end;

{ and without one }
procedure UnsignedIntegerMath;
begin
  Checks := 0;
  TArithmetic<Byte>.TestAll;
  TArithmetic<Word>.TestAll;
  TArithmetic<LongWord>.TestAll;
  TArithmetic<QWord>.TestAll;
  Checks := 0;
  TUnsignedArithmetic<Byte>.TestUnsigned;
  TUnsignedArithmetic<Word>.TestUnsigned;
  TUnsignedArithmetic<LongWord>.TestUnsigned;
  TUnsignedArithmetic<QWord>.TestUnsigned;
end;

type
  { values of kind S as kind D, and calculating with both }
  TConversion<D, S> = record
    class procedure Test; static;
  end;

  TFloatConversion<D, S> = record
    class procedure Test; static;
  end;

class procedure TConversion<D, S>.Test;
var
  Name: string; HighS, LowS: S; HighFits, LowFits,
    { the result without any limit, to compare with }
    Fits: Boolean; Sum: TWideNumber; Checked: TCheckedNumeric<D>; Clamped: TClampedNumeric<D>;

  function W(A: S): TWideNumber;
  begin
    if IsSignedType<S> then Result := Wide(Int64(A)) else Result := Wide(QWord(A));
  end;

begin
  Name := Format('to %d from %d bits', [SizeOf(D) * 8, SizeOf(S) * 8]);
  HighS := HighestOf<S>;
  LowS := LowestOf<S>;
  { as the ends of the ranges are }
  HighFits := (SizeOf(D) > SizeOf(S)) or (SizeOf(D) = SizeOf(S)) and (IsSignedType<S> or not IsSignedType<D>);
  LowFits := not IsSignedType<S> or IsSignedType<D> and (SizeOf(D) >= SizeOf(S));
  EXPECT_EQ(HighFits, IsValueInRangeForNumericType<D>(W(HighS)), Name);
  EXPECT_EQ(LowFits, IsValueInRangeForNumericType<D>(W(LowS)), Name);
  EXPECT_TRUE(IsValueInRangeForNumericType<D>(W(S(1))), Name);
  if IsSignedType<S> then
    EXPECT_EQ(IsSignedType<D>, IsValueInRangeForNumericType<D>(W(S(-1))), Name);

  { saturated_cast }
  if HighFits then EXPECT_EQ(Int64(HighS), Int64(saturated_cast<D>(W(HighS))), Name)
  else EXPECT_EQ(Int64(HighestOf<D>), Int64(saturated_cast<D>(W(HighS))), Name);
  if LowFits then EXPECT_EQ(Int64(LowS), Int64(saturated_cast<D>(W(LowS))), Name)
  else EXPECT_EQ(Int64(LowestOf<D>), Int64(saturated_cast<D>(W(LowS))), Name);

  { a number of kind D, and then one of kind S }
  Checked := 0;
  EXPECT_EQ(1, Int64((Checked + S(1)).ValueOrDie), Name);
  EXPECT_EQ(HighFits, (Checked + HighS).IsValid, Name);
  EXPECT_EQ(LowFits, (Checked + LowS).IsValid, Name);
  EXPECT_EQ(IsSignedType<D>, (Checked - S(1)).IsValid, Name);
  EXPECT_TRUE((Checked * HighS).IsValid, Name);
  EXPECT_EQ(0, Int64((Checked div S(1)).ValueOrDie), Name);
  { 1 more, as numbers of any size }
  Fits := Operate(TWideOperation.Plus, Wide(Int64(1)), W(HighS), Sum) and IsValueInRangeForNumericType<D>(Sum);
  Checked := 1;
  EXPECT_EQ(HighFits, (Checked * HighS).IsValid, Name);
  EXPECT_EQ(Fits, (Checked + HighS).IsValid, Name);

  Clamped := 0;
  EXPECT_EQ(1, Int64((Clamped + S(1)).RawValue), Name);
  EXPECT_EQ(Int64(saturated_cast<D>(W(HighS))), Int64((Clamped + HighS).RawValue), Name);
  EXPECT_EQ(Int64(saturated_cast<D>(W(LowS))), Int64((Clamped + LowS).RawValue), Name);
  Clamped := 1;
  EXPECT_EQ(Int64(saturated_cast<D>(Sum)), Int64((Clamped + HighS).RawValue), Name);
  Clamped := Clamped.Max(TClampedNumeric<D>(Int64(5)));
  EXPECT_EQ(5, Int64(Clamped.RawValue), Name);
  EXPECT_EQ(3, Int64(Clamped.Min(TClampedNumeric<D>(Int64(3))).RawValue), Name);
end;

{ from Single or Double }
class procedure TFloatConversion<D, S>.Test;
{ numbers with a point have more to them: endless ones, and what is no number }
var Name: string; High_, Low_: S;
begin
  Name := Format('to %d bits', [SizeOf(D) * 8]);
  High_ := HighestOf<D>;
  Low_ := LowestOf<D>;
  { as a number with fewer digits it may have become too large }
  EXPECT_EQ(Double(High_) <> 2.0 * Double(QWord(1) shl (SizeOf(D) * 8 - 1 - Ord(IsSignedType<D>))),
    IsValueInRangeForNumericType<D>(Double(High_)), Name);
  EXPECT_TRUE(IsValueInRangeForNumericType<D>(Double(Low_)), Name);
  EXPECT_TRUE(IsValueInRangeForNumericType<D>(1.0), Name);
  EXPECT_EQ(IsSignedType<D>, IsValueInRangeForNumericType<D>(-1.0), Name);
  { none of these fits }
  EXPECT_FALSE(IsValueInRangeForNumericType<D>(kInfinity), Name);
  EXPECT_FALSE(IsValueInRangeForNumericType<D>(-kInfinity), Name);
  EXPECT_FALSE(IsValueInRangeForNumericType<D>(kNaN), Name);
  EXPECT_EQ(Int64(HighestOf<D>), Int64(saturated_cast<D>(kInfinity)), Name);
  EXPECT_EQ(Int64(HighestOf<D>), Int64(saturated_cast<D>(1e30)), Name);
  EXPECT_EQ(Int64(LowestOf<D>), Int64(saturated_cast<D>(-kInfinity)), Name);
  EXPECT_EQ(Int64(LowestOf<D>), Int64(saturated_cast<D>(-1e30)), Name);
  { what is no number becomes 0 }
  EXPECT_EQ(0, Int64(saturated_cast<D>(kNaN)), Name);
end;

{ kinds with 8 bits }
procedure IntMinOperations;
begin
  TConversion<ShortInt, ShortInt>.Test;
  TConversion<Byte, Byte>.Test;
  TConversion<ShortInt, SmallInt>.Test;
  TConversion<ShortInt, LongInt>.Test;
  TConversion<Byte, Word>.Test;
  TConversion<Byte, LongWord>.Test;
  TFloatConversion<ShortInt, Single>.Test;
  TConversion<Byte, ShortInt>.Test;
  TConversion<Byte, SmallInt>.Test;
  TConversion<Byte, LongInt>.Test;
  TConversion<Byte, Int64>.Test;
  TFloatConversion<Byte, Single>.Test;
  TConversion<ShortInt, Word>.Test;
  TConversion<ShortInt, LongWord>.Test;
  TConversion<ShortInt, QWord>.Test;
end;

{ with 16 bits }
procedure Int16Operations;
begin
  TConversion<SmallInt, SmallInt>.Test;
  TConversion<Word, Word>.Test;
  TConversion<SmallInt, LongInt>.Test;
  TConversion<Word, LongWord>.Test;
  TFloatConversion<SmallInt, Single>.Test;
  TConversion<Word, SmallInt>.Test;
  TConversion<Word, LongInt>.Test;
  TConversion<Word, Int64>.Test;
  TFloatConversion<Word, Single>.Test;
  TConversion<SmallInt, LongWord>.Test;
  TConversion<SmallInt, QWord>.Test;
end;

{ with 32 bits }
procedure IntOperations;
begin
  TConversion<LongInt, LongInt>.Test;
  TConversion<LongWord, LongWord>.Test;
  TConversion<LongInt, ShortInt>.Test;
  TConversion<LongWord, Byte>.Test;
  TConversion<LongInt, Byte>.Test;
  TConversion<LongInt, Int64>.Test;
  TConversion<LongWord, QWord>.Test;
  TFloatConversion<LongInt, Single>.Test;
  TFloatConversion<LongInt, Double>.Test;
  TConversion<LongWord, LongInt>.Test;
  TConversion<LongWord, ShortInt>.Test;
  TConversion<LongWord, Int64>.Test;
  TFloatConversion<LongWord, Single>.Test;
  TFloatConversion<LongWord, Double>.Test;
  TConversion<LongInt, LongWord>.Test;
  TConversion<LongInt, QWord>.Test;
end;

{ with 64 bits }
procedure IntMaxOperations;
begin
  TConversion<Int64, Int64>.Test;
  TConversion<QWord, QWord>.Test;
  TConversion<Int64, LongInt>.Test;
  TConversion<QWord, LongWord>.Test;
  TConversion<Int64, LongWord>.Test;
  TConversion<Int64, Byte>.Test;
  TFloatConversion<Int64, Single>.Test;
  TFloatConversion<Int64, Double>.Test;
  TConversion<QWord, LongInt>.Test;
  TConversion<QWord, ShortInt>.Test;
  TFloatConversion<QWord, Single>.Test;
  TFloatConversion<QWord, Double>.Test;
  TConversion<Int64, QWord>.Test;
end;

{ the kind for sizes, which has 32 or 64 bits }
procedure SizeTOperations;
begin
  TConversion<SizeUInt, LongInt>.Test;
  TConversion<LongInt, SizeUInt>.Test;
end;


{ the result must be as if it had been calculated with numbers of any size }
procedure AddendOutOfRange;
var n1, n2: TCheckedNumeric<Int64>;
begin
  { far above the range, but the sum is within it again }
  n1 := Low(Int64) + 2;
  n1 := n1 + (High(QWord) - 5);
  EXPECT_EQ(High(Int64) - 3, n1.ValueOrDefault(0));
  { but not if it does not fit }
  n2 := -2;
  n2 := n2 + (QWord(High(Int64)) + 5);
  EXPECT_FALSE(n2.IsValid);
end;

procedure CastTests;
var
  double_large: Double; Value: LongInt; Small: Byte; Checked: TCheckedNumeric<Byte>;

  { stops the program, as the number does not fit }
  procedure CastNegative;
  begin
    checked_cast<LongWord>(-1);
  end;

  procedure CastLarge;
  begin
    checked_cast<LongInt>(double_large);
  end;

  { asks for a value that is not there }
  procedure DieForInvalid;
  begin
    Checked.ValueOrDie;
  end;

begin
  double_large := 1.7e308;
  { what fits stays as it is }
  EXPECT_EQ(0, checked_cast<LongInt>(QWord(0)));
  EXPECT_EQ(-1, saturated_cast<LongInt>(-1));
  EXPECT_EQ(1, saturated_cast<LongInt>(1));
  { below 0 becomes 0 }
  EXPECT_EQ(0, saturated_cast<LongWord>(-1));
  EXPECT_EQ(1, saturated_cast<LongInt>(1.0));
  EXPECT_EQ(High(LongInt), saturated_cast<LongInt>(double_large));
  EXPECT_TRUE(saturated_cast_float(double_large) = kInfinity);
  EXPECT_TRUE(saturated_cast_float(-double_large) = -kInfinity);
  EXPECT_EQ(Low(LongInt), saturated_cast<LongInt>(Double(Low(LongInt))));
  EXPECT_EQ(High(LongInt), saturated_cast<LongInt>(Double(High(LongInt))));
  EXPECT_EQ(0, saturated_cast<LongInt>(kNaN));
  { this one fits only without a sign }
  EXPECT_TRUE(checked_cast<QWord>(Double(9223372036854775808.0)) = QWord($8000000000000000));
  EXPECT_CHECK_DEATH(CastNegative);
  EXPECT_CHECK_DEATH(CastLarge);

  { what is taken out of a checked number }
  Checked := 255;
  Small := 7;
  EXPECT_TRUE(Checked.AssignIfValid(Small));
  EXPECT_EQ(255, Small);
  Checked := Checked + 1;
  Small := 7;
  { the variable keeps what it had }
  EXPECT_FALSE(Checked.AssignIfValid(Small));
  EXPECT_EQ(7, Small);
  EXPECT_CHECK_DEATH(DieForInvalid);
  Checked := -1;
  EXPECT_FALSE(Checked.IsValid);

  Value := Low(LongInt);
  { the lowest number has no counterpart with a sign }
  EXPECT_TRUE(SafeUnsignedAbs(Value) = 2147483648);
  EXPECT_TRUE(SafeUnsignedAbs(Low(Int64)) = QWord($8000000000000000));
end;

{ at the ends of each range, one within and one outside }
procedure TestIsValueInRangeForNumericType;
begin
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>(0));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>(1));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>(2));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(-1));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>($ffffffff));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>(QWord($ffffffff)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(QWord($100000000)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(QWord($100000001)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(Low(LongInt)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(Low(Int64)));
  { the part behind the point is cut off, which leaves 0 }
  EXPECT_TRUE(IsValueInRangeForNumericType<LongWord>(-0.9));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongWord>(-1.0));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(0));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(1));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(2));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(-1));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>($7fffffff));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>($80000000));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>($ffffffff));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>(Int64($80000000)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>(Int64($ffffffff)));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>(Int64($100000000)));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(Low(LongInt)));
  EXPECT_TRUE(IsValueInRangeForNumericType<LongInt>(Int64(Low(LongInt))));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>(Int64(Low(LongInt)) - 1));
  EXPECT_FALSE(IsValueInRangeForNumericType<LongInt>(Low(Int64)));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(0));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(1));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(2));
  EXPECT_FALSE(IsValueInRangeForNumericType<QWord>(-1));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>($ffffffff));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(QWord($ffffffff)));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(QWord($100000000)));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(QWord($100000001)));
  EXPECT_FALSE(IsValueInRangeForNumericType<QWord>(Low(LongInt)));
  EXPECT_FALSE(IsValueInRangeForNumericType<QWord>(Int64(-1)));
  EXPECT_FALSE(IsValueInRangeForNumericType<QWord>(Low(Int64)));
  EXPECT_TRUE(IsValueInRangeForNumericType<QWord>(-0.9));
  EXPECT_FALSE(IsValueInRangeForNumericType<QWord>(-1.0));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(0));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(1));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(2));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(-1));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>($7fffffff));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>($80000000));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>($ffffffff));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Int64($80000000)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Int64($ffffffff)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Int64($100000000)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Int64($7fffffffffffffff)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(QWord($7fffffffffffffff)));
  EXPECT_FALSE(IsValueInRangeForNumericType<Int64>(QWord($8000000000000000)));
  EXPECT_FALSE(IsValueInRangeForNumericType<Int64>(QWord($ffffffffffffffff)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Low(LongInt)));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Int64(Low(LongInt))));
  EXPECT_TRUE(IsValueInRangeForNumericType<Int64>(Low(Int64)));
end;

{ calculating on with the result }
procedure CompoundNumericOperations;
var a, b, c, d, too_large: TCheckedNumeric<LongInt>;
begin
  a := 1;
  b := 2;
  c := 3;
  d := 4;
  a := a + b;
  EXPECT_EQ(3, a.ValueOrDie);
  a := a - c;
  EXPECT_EQ(0, a.ValueOrDie);
  d := d div b;
  EXPECT_EQ(2, d.ValueOrDie);
  d := d * d;
  EXPECT_EQ(4, d.ValueOrDie);

  too_large := High(LongInt);
  EXPECT_TRUE(too_large.IsValid);
  too_large := too_large + d;
  EXPECT_FALSE(too_large.IsValid);
  { once wrong, it stays wrong, even if it would fit again }
  too_large := too_large - d;
  EXPECT_FALSE(too_large.IsValid);
  too_large := too_large div d;
  EXPECT_FALSE(too_large.IsValid);
end;

{ the ends of the range, as near as such a number comes to them }
const
  kMax: Single = 2147483647.0;
  kMin: Single = -2147483648.0;
  { the ones next to a half on the side of 0 }
  kBelowHalf: Single = 0.49999997;

{ up to the next whole number }
procedure CeilInt;
begin
  EXPECT_EQ(High(LongInt), ClampCeil(kInfinity));
  EXPECT_EQ(High(LongInt), ClampCeil(kMax));
  EXPECT_EQ(High(LongInt), ClampCeil(kMax + 100.0));
  EXPECT_EQ(0, ClampCeil(kNaN));
  EXPECT_EQ(-100, ClampCeil(-100.5));
  EXPECT_EQ(0, ClampCeil(0.0));
  EXPECT_EQ(101, ClampCeil(100.5));
  EXPECT_EQ(Low(LongInt), ClampCeil(-kInfinity));
  EXPECT_EQ(Low(LongInt), ClampCeil(kMin));
  EXPECT_EQ(Low(LongInt), ClampCeil(kMin - 100.0));
  EXPECT_EQ(0, ClampCeil(-kNaN));
end;

{ down to the next whole number }
procedure FloorInt;
begin
  EXPECT_EQ(High(LongInt), ClampFloor(kInfinity));
  EXPECT_EQ(High(LongInt), ClampFloor(kMax));
  EXPECT_EQ(High(LongInt), ClampFloor(kMax + 100.0));
  EXPECT_EQ(0, ClampFloor(kNaN));
  EXPECT_EQ(-101, ClampFloor(-100.5));
  EXPECT_EQ(0, ClampFloor(0.0));
  EXPECT_EQ(100, ClampFloor(100.5));
  EXPECT_EQ(Low(LongInt), ClampFloor(-kInfinity));
  EXPECT_EQ(Low(LongInt), ClampFloor(kMin));
  EXPECT_EQ(Low(LongInt), ClampFloor(kMin - 100.0));
  EXPECT_EQ(0, ClampFloor(-kNaN));
end;

{ to the nearest one, and from the middle away from 0 }
procedure RoundInt;
begin
  EXPECT_EQ(High(LongInt), ClampRound(kInfinity));
  EXPECT_EQ(High(LongInt), ClampRound(kMax));
  EXPECT_EQ(High(LongInt), ClampRound(kMax + 100.0));
  EXPECT_EQ(0, ClampRound(kNaN));
  EXPECT_EQ(-100, ClampRound(-100.1));
  EXPECT_EQ(-101, ClampRound(-100.5));
  EXPECT_EQ(-101, ClampRound(-100.9));
  EXPECT_EQ(0, ClampRound(-kBelowHalf));
  EXPECT_EQ(0, ClampRound(0.0));
  EXPECT_EQ(0, ClampRound(kBelowHalf));
  EXPECT_EQ(100, ClampRound(100.1));
  EXPECT_EQ(101, ClampRound(100.5));
  EXPECT_EQ(101, ClampRound(100.9));
  EXPECT_EQ(Low(LongInt), ClampRound(-kInfinity));
  EXPECT_EQ(Low(LongInt), ClampRound(kMin));
  EXPECT_EQ(Low(LongInt), ClampRound(kMin - 100.0));
  EXPECT_EQ(0, ClampRound(-kNaN));
end;

{ the same with 64 bits }
procedure TestInt64;
const
  kMax: Double = 9223372036854775807.0;
  kMin: Double = -9223372036854775808.0;
begin
  EXPECT_EQ(High(Int64), ClampFloor<Int64>(kInfinity));
  EXPECT_EQ(High(Int64), ClampCeil<Int64>(kInfinity));
  EXPECT_EQ(High(Int64), ClampRound<Int64>(kInfinity));
  EXPECT_EQ(High(Int64), ClampFloor<Int64>(kMax));
  EXPECT_EQ(High(Int64), ClampCeil<Int64>(kMax));
  EXPECT_EQ(High(Int64), ClampRound<Int64>(kMax));
  EXPECT_EQ(High(Int64), ClampFloor<Int64>(kMax + 100.0));
  EXPECT_EQ(High(Int64), ClampCeil<Int64>(kMax + 100.0));
  EXPECT_EQ(High(Int64), ClampRound<Int64>(kMax + 100.0));
  EXPECT_EQ(0, ClampFloor<Int64>(kNaN));
  EXPECT_EQ(0, ClampCeil<Int64>(kNaN));
  EXPECT_EQ(0, ClampRound<Int64>(kNaN));
  EXPECT_EQ(Low(Int64), ClampFloor<Int64>(-kInfinity));
  EXPECT_EQ(Low(Int64), ClampCeil<Int64>(-kInfinity));
  EXPECT_EQ(Low(Int64), ClampRound<Int64>(-kInfinity));
  EXPECT_EQ(Low(Int64), ClampFloor<Int64>(kMin));
  EXPECT_EQ(Low(Int64), ClampCeil<Int64>(kMin));
  EXPECT_EQ(Low(Int64), ClampRound<Int64>(kMin));
  EXPECT_EQ(Low(Int64), ClampFloor<Int64>(kMin - 100.0));
  EXPECT_EQ(Low(Int64), ClampCeil<Int64>(kMin - 100.0));
  EXPECT_EQ(Low(Int64), ClampRound<Int64>(kMin - 100.0));
  EXPECT_EQ(0, ClampFloor<Int64>(-kNaN));
  EXPECT_EQ(0, ClampCeil<Int64>(-kNaN));
  EXPECT_EQ(0, ClampRound<Int64>(-kNaN));
end;

type
  TWrapping<T> = record
    class procedure Test; static;
  end;

{ here numbers go round: after the highest comes the lowest }
class procedure TWrapping<T>.Test;
var Highest, Lowest: T;

  procedure Same(Wanted, Got: T);
  begin
    EXPECT_EQ(Int64(Wanted), Int64(Got), IntToStr(SizeOf(T)));
  end;

begin
  Highest := HighestOf<T>;
  Lowest := LowestOf<T>;
  Same(3, WrappingAdd<T>(1, 2));
  { one more than the highest }
  Same(Lowest, WrappingAdd<T>(Highest, 1));
  Same(T(Lowest + 1), WrappingAdd<T>(Highest, 2));
  Same(T(-2), WrappingAdd<T>(Highest, Highest));
  Same(0, WrappingAdd<T>(Lowest, Lowest));
  Same(1, WrappingSub<T>(2, 1));
  Same(T(-1), WrappingSub<T>(1, 2));
  { one less than the lowest }
  Same(Highest, WrappingSub<T>(Lowest, 1));
  Same(T(Highest - 1), WrappingSub<T>(Lowest, 2));
  Same(T(-1), WrappingSub<T>(Highest, Lowest));
  Same(1, WrappingSub<T>(Lowest, Highest));
end;

procedure WrappingMath;
begin
  TWrapping<ShortInt>.Test;
  TWrapping<Byte>.Test;
  TWrapping<SmallInt>.Test;
  TWrapping<Word>.Test;
  TWrapping<LongInt>.Test;
  TWrapping<LongWord>.Test;
  TWrapping<Int64>.Test;
  TWrapping<QWord>.Test;
end;

procedure RegisterTests;
begin
  TEST('SafeNumerics', 'SignedIntegerMath', SignedIntegerMath);
  TEST('SafeNumerics', 'UnsignedIntegerMath', UnsignedIntegerMath);
  TEST('SafeNumerics', 'IntMinOperations', IntMinOperations);
  TEST('SafeNumerics', 'Int16Operations', Int16Operations);
  TEST('SafeNumerics', 'IntOperations', IntOperations);
  TEST('SafeNumerics', 'IntMaxOperations', IntMaxOperations);
  TEST('SafeNumerics', 'SizeTOperations', SizeTOperations);
  TEST('CheckedNumeric', 'AddendOutOfRange', AddendOutOfRange);
  TEST('SafeNumerics', 'CastTests', CastTests);
  TEST('SafeNumerics', 'IsValueInRangeForNumericType', TestIsValueInRangeForNumericType);
  TEST('SafeNumerics', 'CompoundNumericOperations', CompoundNumericOperations);
  TEST('SafeNumerics', 'CeilInt', CeilInt);
  TEST('SafeNumerics', 'FloorInt', FloorInt);
  TEST('SafeNumerics', 'RoundInt', RoundInt);
  TEST('SafeNumerics', 'Int64', TestInt64);
  TEST('SafeNumerics', 'WrappingMath', WrappingMath);
end;

end.
