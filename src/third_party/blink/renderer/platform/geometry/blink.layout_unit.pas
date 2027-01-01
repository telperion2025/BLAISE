{ blink.layout_unit - 64ths of a pixel, in which boxes are laid out. After
  Chromium 150's third_party/blink/renderer/platform/geometry/layout_unit.h.
  Copyright (c) 2012, Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Only LayoutUnit itself is here. TextRunLayoutUnit and InlineLayoutUnit, of
    which text is made, come with it.
  - LayoutUnit(X) is a function. An unsigned X is as good as any other: the
    original makes the largest one even of kIntMax.
  - 32-bit ARM saturates like the others.
  - With a Single a sum or product is a Single, with a Double a Double, as in
    the original; so mind the kind of a constant. }
unit blink.layout_unit;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

type
  { a whole number of 64ths in 32 bits. Sums that are too large stay at the
    largest number and do not overflow }
  TLayoutUnit = record
  public const
    { 2 to the 6th is 64 }
    kFractionalBits = 6;
    kFixedPointDenominator = 1 shl kFractionalBits;
    kRawValueMax = High(LongInt);
    kRawValueMin = Low(LongInt);
    kIntMax = kRawValueMax div kFixedPointDenominator;
    kIntMin = kRawValueMin div kFixedPointDenominator;
  private
    FValue: LongInt;
  public
    { these take the number of 64ths itself }
    class function FromRawValue(Raw: LongInt): TLayoutUnit; static; inline;
    class function FromRawValueWithClamp(Raw: Int64): TLayoutUnit; overload; static;
    class function FromRawValueWithClamp(Raw: Double): TLayoutUnit; overload; static;
    { up, down, and to the nearest }
    class function FromFloatCeil(Value: Single): TLayoutUnit; static;
    class function FromFloatFloor(Value: Single): TLayoutUnit; static;
    class function FromFloatRound(Value: Single): TLayoutUnit; static;
    class function FromDoubleRound(Value: Double): TLayoutUnit; static;
    class function Clamp(Value: Double): TLayoutUnit; static;
    { rounded so that both given ones are within; equal ones stay equal }
    class procedure FromFloatEncompassRound(StartValue, EndValue: Single; out AStart, AEnd: TLayoutUnit); static;
    class function Max: TLayoutUnit; static; inline;
    class function Min: TLayoutUnit; static; inline;
    { half a pixel before the ends, so that they can be rounded }
    class function NearlyMax: TLayoutUnit; static; inline;
    class function NearlyMin: TLayoutUnit; static; inline;
    class function Epsilon: Single; static; inline;

    { the whole pixels, cut off towards 0 }
    function ToInt: LongInt; inline;
    function ToFloat: Single; inline;
    function ToDouble: Double; inline;
    function ToUnsigned: LongWord; inline;
    function IsZero: Boolean; inline;
    function Abs: TLayoutUnit;
    function Ceil: LongInt;
    function Floor: LongInt;
    function Round: LongInt; inline;
    function ClampNegativeToZero: TLayoutUnit; inline;
    function ClampPositiveToZero: TLayoutUnit; inline;
    function ClampIndefiniteToZero: TLayoutUnit; inline;
    function HasFraction: Boolean; inline;
    function IsInteger: Boolean; inline;
    { with the sign of the whole }
    function Fraction: TLayoutUnit; inline;
    function MightBeSaturated: Boolean; inline;
    function AddEpsilon: TLayoutUnit;
    { * M / D, with nothing lost in between }
    function MulDiv(const M, D: TLayoutUnit): TLayoutUnit;
    function ToString: UnicodeString;
    property RawValue: LongInt read FValue write FValue;

    class operator Negative(const A: TLayoutUnit): TLayoutUnit;
    class operator Add(const A, B: TLayoutUnit): TLayoutUnit; inline;
    class operator Add(const A: TLayoutUnit; B: Int64): TLayoutUnit; inline;
    class operator Add(A: Int64; const B: TLayoutUnit): TLayoutUnit; inline;
    class operator Add(const A: TLayoutUnit; B: Single): Single; inline;
    class operator Add(A: Single; const B: TLayoutUnit): Single; inline;
    class operator Add(const A: TLayoutUnit; B: Double): Double; inline;
    class operator Add(A: Double; const B: TLayoutUnit): Double; inline;
    class operator Subtract(const A, B: TLayoutUnit): TLayoutUnit; inline;
    class operator Subtract(const A: TLayoutUnit; B: Int64): TLayoutUnit; inline;
    class operator Subtract(A: Int64; const B: TLayoutUnit): TLayoutUnit; inline;
    class operator Subtract(const A: TLayoutUnit; B: Single): Single; inline;
    class operator Subtract(A: Single; const B: TLayoutUnit): Single; inline;
    class operator Subtract(const A: TLayoutUnit; B: Double): Double; inline;
    class operator Subtract(A: Double; const B: TLayoutUnit): Double; inline;
    class operator Multiply(const A, B: TLayoutUnit): TLayoutUnit;
    class operator Multiply(const A: TLayoutUnit; B: Int64): TLayoutUnit; inline;
    class operator Multiply(A: Int64; const B: TLayoutUnit): TLayoutUnit; inline;
    class operator Multiply(const A: TLayoutUnit; B: Single): Single; inline;
    class operator Multiply(A: Single; const B: TLayoutUnit): Single; inline;
    class operator Multiply(const A: TLayoutUnit; B: Double): Double; inline;
    class operator Multiply(A: Double; const B: TLayoutUnit): Double; inline;
    class operator Divide(const A, B: TLayoutUnit): TLayoutUnit;
    class operator Divide(const A: TLayoutUnit; B: Int64): TLayoutUnit; inline;
    class operator Divide(A: Int64; const B: TLayoutUnit): TLayoutUnit; inline;
    class operator Divide(const A: TLayoutUnit; B: Single): Single; inline;
    class operator Divide(A: Single; const B: TLayoutUnit): Single; inline;
    class operator Divide(const A: TLayoutUnit; B: Double): Double; inline;
    class operator Divide(A: Double; const B: TLayoutUnit): Double; inline;
    class operator Modulus(const A, B: TLayoutUnit): TLayoutUnit; inline;

    { comparisons are simply those of the raw values }
    class operator Equal(const A, B: TLayoutUnit): Boolean; inline;
    class operator NotEqual(const A, B: TLayoutUnit): Boolean; inline;
    class operator LessThan(const A, B: TLayoutUnit): Boolean; inline;
    class operator LessThanOrEqual(const A, B: TLayoutUnit): Boolean; inline;
    class operator GreaterThan(const A, B: TLayoutUnit): Boolean; inline;
    class operator GreaterThanOrEqual(const A, B: TLayoutUnit): Boolean; inline;
    class operator Equal(const A: TLayoutUnit; B: Int64): Boolean; inline;
    class operator NotEqual(const A: TLayoutUnit; B: Int64): Boolean; inline;
    class operator LessThan(const A: TLayoutUnit; B: Int64): Boolean; inline;
    class operator LessThanOrEqual(const A: TLayoutUnit; B: Int64): Boolean; inline;
    class operator GreaterThan(const A: TLayoutUnit; B: Int64): Boolean; inline;
    class operator GreaterThanOrEqual(const A: TLayoutUnit; B: Int64): Boolean; inline;
  end;
  PLayoutUnit = ^TLayoutUnit;

const
  { -1, a size that is not known. All others are 0 or more }
  kIndefiniteSize: TLayoutUnit = (FValue: -TLayoutUnit.kFixedPointDenominator);

{ cut off to 64ths, towards 0, and the nearest that fits. 0 for NaN }
function LayoutUnit(Value: Int64): TLayoutUnit; overload;
function LayoutUnit(Value: Double): TLayoutUnit; overload;

function MinLayoutUnit(const A, B: TLayoutUnit): TLayoutUnit; inline;
function MaxLayoutUnit(const A, B: TLayoutUnit): TLayoutUnit; inline;

{ how many pixels Size covers from Location on. Only what is at most 4 / 64 wide goes away }
function SnapSizeToPixel(const Size, Location: TLayoutUnit): LongInt;
function SnapSizeToPixelAllowingZero(const Size, Location: TLayoutUnit): LongInt;

implementation

uses base.numerics.clamped_math, base.numerics.safe_conversions, blink.string_functions;

function LayoutUnit(Value: Int64): TLayoutUnit;
begin
  if Value > TLayoutUnit.kIntMax then Result.FValue := TLayoutUnit.kRawValueMax
  else if Value < TLayoutUnit.kIntMin then Result.FValue := TLayoutUnit.kRawValueMin
  else Result.FValue := Value * TLayoutUnit.kFixedPointDenominator;
end;

function LayoutUnit(Value: Double): TLayoutUnit;
begin
  Result.FValue := saturated_cast<LongInt>(Value * TLayoutUnit.kFixedPointDenominator);
end;

function MinLayoutUnit(const A, B: TLayoutUnit): TLayoutUnit;
begin
  if B.FValue < A.FValue then Result := B else Result := A;
end;

function MaxLayoutUnit(const A, B: TLayoutUnit): TLayoutUnit;
begin
  if B.FValue > A.FValue then Result := B else Result := A;
end;

class function TLayoutUnit.FromRawValue(Raw: LongInt): TLayoutUnit;
begin
  Result.FValue := Raw;
end;

class function TLayoutUnit.FromRawValueWithClamp(Raw: Int64): TLayoutUnit;
begin
  if Raw > kRawValueMax then Result.FValue := kRawValueMax
  else if Raw < kRawValueMin then Result.FValue := kRawValueMin
  else Result.FValue := Raw;
end;

class function TLayoutUnit.FromRawValueWithClamp(Raw: Double): TLayoutUnit;
begin
  Result.FValue := saturated_cast<LongInt>(Raw);
end;

{ all of these stay within the range of 32 bits }
class function TLayoutUnit.FromFloatCeil(Value: Single): TLayoutUnit;
begin
  Result.FValue := ClampCeil(Double(Value) * kFixedPointDenominator);
end;

class function TLayoutUnit.FromFloatFloor(Value: Single): TLayoutUnit;
begin
  Result.FValue := ClampFloor(Double(Value) * kFixedPointDenominator);
end;

class function TLayoutUnit.FromFloatRound(Value: Single): TLayoutUnit;
begin
  Result.FValue := ClampRound(Double(Value) * kFixedPointDenominator);
end;

class function TLayoutUnit.FromDoubleRound(Value: Double): TLayoutUnit;
begin
  Result.FValue := ClampRound(Value * kFixedPointDenominator);
end;

class function TLayoutUnit.Clamp(Value: Double): TLayoutUnit;
begin
  Result := FromFloatFloor(Value);
end;

class procedure TLayoutUnit.FromFloatEncompassRound(StartValue, EndValue: Single; out AStart, AEnd: TLayoutUnit);
begin
  if StartValue < EndValue then
  begin
    AStart := FromFloatFloor(StartValue);
    { so nothing of the range is cut off at either end }
    AEnd := FromFloatCeil(EndValue);
  end
  else if StartValue > EndValue then
  begin
    AStart := FromFloatCeil(StartValue);
    AEnd := FromFloatFloor(EndValue);
  end
  else
  begin
    AStart := FromFloatFloor(StartValue);
    AEnd := AStart;
  end;
end;

class function TLayoutUnit.Max: TLayoutUnit;
begin
  Result.FValue := kRawValueMax;
end;

class function TLayoutUnit.Min: TLayoutUnit;
begin
  Result.FValue := kRawValueMin;
end;

class function TLayoutUnit.NearlyMax: TLayoutUnit;
begin
  { half a pixel less than the largest }
  Result.FValue := kRawValueMax - kFixedPointDenominator div 2;
end;

class function TLayoutUnit.NearlyMin: TLayoutUnit;
begin
  Result.FValue := kRawValueMin + kFixedPointDenominator div 2;
end;

class function TLayoutUnit.Epsilon: Single;
begin
  Result := 1 / kFixedPointDenominator;
end;

function TLayoutUnit.ToInt: LongInt;
begin
  { the division cuts off towards 0 }
  Result := FValue div kFixedPointDenominator;
end;

function TLayoutUnit.ToFloat: Single;
begin
  Result := Single(FValue) / Single(64.0);
end;

function TLayoutUnit.ToDouble: Double;
begin
  Result := Double(FValue) / 64;
end;

function TLayoutUnit.ToUnsigned: LongWord;
begin
  Result := LongWord(ToInt);
end;

function TLayoutUnit.IsZero: Boolean;
begin
  Result := FValue = 0;
end;

function TLayoutUnit.Abs: TLayoutUnit;
begin
  if FValue < 0 then Result.FValue := -FValue else Result.FValue := FValue;
end;

function TLayoutUnit.Ceil: LongInt;
begin
  { the largest numbers would overflow below }
  if FValue >= kRawValueMax - kFixedPointDenominator + 1 then Result := kIntMax
  else if FValue >= 0 then Result := (FValue + kFixedPointDenominator - 1) div kFixedPointDenominator
  { below 0, cutting off is rounding up already }
  else Result := ToInt;
end;

function TLayoutUnit.Floor: LongInt;
begin
  if FValue <= kRawValueMin + kFixedPointDenominator - 1 then Result := kIntMin
  { a shift rounds down, also below 0 }
  else Result := SarLongint(FValue, kFractionalBits);
end;

function TLayoutUnit.Round: LongInt;
begin
  { halves go up, also those below 0 }
  Result := ToInt + SarLongint(FValue mod kFixedPointDenominator + kFixedPointDenominator div 2, kFractionalBits);
end;

function TLayoutUnit.ClampNegativeToZero: TLayoutUnit;
begin
  if FValue < 0 then Result.FValue := 0 else Result.FValue := FValue;
end;

function TLayoutUnit.ClampPositiveToZero: TLayoutUnit;
begin
  if FValue > 0 then Result.FValue := 0 else Result.FValue := FValue;
end;

function TLayoutUnit.ClampIndefiniteToZero: TLayoutUnit;
begin
  { -1 pixel stands for a size that nobody knows yet }
  if FValue = -kFixedPointDenominator then Result.FValue := 0
  else
  begin
    Assert(FValue >= 0);
    Result.FValue := FValue;
  end;
end;

function TLayoutUnit.HasFraction: Boolean;
begin
  { the lowest 6 bits are the fraction }
  Result := FValue and (kFixedPointDenominator - 1) <> 0;
end;

function TLayoutUnit.IsInteger: Boolean;
begin
  Result := not HasFraction;
end;

function TLayoutUnit.Fraction: TLayoutUnit;
begin
  Result.FValue := FValue mod kFixedPointDenominator;
end;

{ the true result may have been larger }
function TLayoutUnit.MightBeSaturated: Boolean;
begin
  Result := (FValue = kRawValueMax) or (FValue = kRawValueMin);
end;

function TLayoutUnit.AddEpsilon: TLayoutUnit;
begin
  if FValue < kRawValueMax then Result.FValue := FValue + 1 else Result.FValue := FValue;
end;

function TLayoutUnit.MulDiv(const M, D: TLayoutUnit): TLayoutUnit;
begin
  { 64 bits have room for the product }
  Result := FromRawValueWithClamp(Int64(FValue) * M.FValue div D.FValue);
end;

function TLayoutUnit.ToString: UnicodeString;
begin
  Result := NumberToText(ToDouble, 14);
  if FValue = kRawValueMax then Result := 'Max(' + Result + ')'
  else if FValue = kRawValueMin then Result := 'Min(' + Result + ')'
  else if FValue = NearlyMax.FValue then Result := 'NearlyMax(' + Result + ')'
  else if FValue = NearlyMin.FValue then Result := 'NearlyMin(' + Result + ')';
end;

class operator TLayoutUnit.Negative(const A: TLayoutUnit): TLayoutUnit;
begin
  { there is one number more below 0 than above it }
  if A.FValue = kRawValueMin then Result.FValue := kRawValueMax else Result.FValue := -A.FValue;
end;

class operator TLayoutUnit.Add(const A, B: TLayoutUnit): TLayoutUnit;
begin
  { in 64 bits, and then back into the range }
  Result := FromRawValueWithClamp(Int64(A.FValue) + B.FValue);
end;

class operator TLayoutUnit.Add(const A: TLayoutUnit; B: Int64): TLayoutUnit;
begin
  Result := A + LayoutUnit(B);
end;

class operator TLayoutUnit.Add(A: Int64; const B: TLayoutUnit): TLayoutUnit;
begin
  Result := LayoutUnit(A) + B;
end;

class operator TLayoutUnit.Add(const A: TLayoutUnit; B: Single): Single;
begin
  Result := A.ToFloat + B;
end;

class operator TLayoutUnit.Add(A: Single; const B: TLayoutUnit): Single;
begin
  Result := A + B.ToFloat;
end;

class operator TLayoutUnit.Add(const A: TLayoutUnit; B: Double): Double;
begin
  Result := A.ToDouble + B;
end;

class operator TLayoutUnit.Add(A: Double; const B: TLayoutUnit): Double;
begin
  Result := A + B.ToDouble;
end;

class operator TLayoutUnit.Subtract(const A, B: TLayoutUnit): TLayoutUnit;
begin
  Result := FromRawValueWithClamp(Int64(A.FValue) - B.FValue);
end;

class operator TLayoutUnit.Subtract(const A: TLayoutUnit; B: Int64): TLayoutUnit;
begin
  Result := A - LayoutUnit(B);
end;

class operator TLayoutUnit.Subtract(A: Int64; const B: TLayoutUnit): TLayoutUnit;
begin
  Result := LayoutUnit(A) - B;
end;

class operator TLayoutUnit.Subtract(const A: TLayoutUnit; B: Single): Single;
begin
  Result := A.ToFloat - B;
end;

class operator TLayoutUnit.Subtract(A: Single; const B: TLayoutUnit): Single;
begin
  Result := A - B.ToFloat;
end;

class operator TLayoutUnit.Subtract(const A: TLayoutUnit; B: Double): Double;
begin
  Result := A.ToDouble - B;
end;

class operator TLayoutUnit.Subtract(A: Double; const B: TLayoutUnit): Double;
begin
  Result := A - B.ToDouble;
end;

class operator TLayoutUnit.Multiply(const A, B: TLayoutUnit): TLayoutUnit;
begin
  { both have a factor of 64, and one of them must go }
  Result := FromRawValueWithClamp(Int64(A.FValue) * B.FValue div kFixedPointDenominator);
end;

class operator TLayoutUnit.Multiply(const A: TLayoutUnit; B: Int64): TLayoutUnit;
begin
  Result := FromRawValueWithClamp(ClampMul(A.FValue, B));
end;

class operator TLayoutUnit.Multiply(A: Int64; const B: TLayoutUnit): TLayoutUnit;
begin
  Result := FromRawValueWithClamp(ClampMul(A, B.FValue));
end;

class operator TLayoutUnit.Multiply(const A: TLayoutUnit; B: Single): Single;
begin
  Result := A.ToFloat * B;
end;

class operator TLayoutUnit.Multiply(A: Single; const B: TLayoutUnit): Single;
begin
  Result := A * B.ToFloat;
end;

class operator TLayoutUnit.Multiply(const A: TLayoutUnit; B: Double): Double;
begin
  Result := A.ToDouble * B;
end;

class operator TLayoutUnit.Multiply(A: Double; const B: TLayoutUnit): Double;
begin
  Result := A * B.ToDouble;
end;

class operator TLayoutUnit.Divide(const A, B: TLayoutUnit): TLayoutUnit;
begin
  { here the factor would get lost, so it is put in before }
  Result := FromRawValueWithClamp(Int64(A.FValue) * kFixedPointDenominator div B.FValue);
end;

class operator TLayoutUnit.Divide(const A: TLayoutUnit; B: Int64): TLayoutUnit;
begin
  Result := FromRawValueWithClamp(Int64(A.FValue) div B);
end;

class operator TLayoutUnit.Divide(A: Int64; const B: TLayoutUnit): TLayoutUnit;
begin
  Result := LayoutUnit(A) / B;
end;

class operator TLayoutUnit.Divide(const A: TLayoutUnit; B: Single): Single;
begin
  Result := A.ToFloat / B;
end;

class operator TLayoutUnit.Divide(A: Single; const B: TLayoutUnit): Single;
begin
  Result := A / B.ToFloat;
end;

class operator TLayoutUnit.Divide(const A: TLayoutUnit; B: Double): Double;
begin
  Result := A.ToDouble / B;
end;

class operator TLayoutUnit.Divide(A: Double; const B: TLayoutUnit): Double;
begin
  Result := A / B.ToDouble;
end;

class operator TLayoutUnit.Modulus(const A, B: TLayoutUnit): TLayoutUnit;
begin
  { by way of 64 bits: the smallest one modulo -1 stops an Intel processor }
  Result.FValue := Int64(A.FValue) mod B.FValue;
end;

class operator TLayoutUnit.Equal(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue = B.FValue;
end;

class operator TLayoutUnit.NotEqual(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue <> B.FValue;
end;

class operator TLayoutUnit.LessThan(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue < B.FValue;
end;

class operator TLayoutUnit.LessThanOrEqual(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue <= B.FValue;
end;

class operator TLayoutUnit.GreaterThan(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue > B.FValue;
end;

class operator TLayoutUnit.GreaterThanOrEqual(const A, B: TLayoutUnit): Boolean;
begin
  Result := A.FValue >= B.FValue;
end;

class operator TLayoutUnit.Equal(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue = LayoutUnit(B).FValue;
end;

class operator TLayoutUnit.NotEqual(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue <> LayoutUnit(B).FValue;
end;

class operator TLayoutUnit.LessThan(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue < LayoutUnit(B).FValue;
end;

class operator TLayoutUnit.LessThanOrEqual(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue <= LayoutUnit(B).FValue;
end;

class operator TLayoutUnit.GreaterThan(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue > LayoutUnit(B).FValue;
end;

class operator TLayoutUnit.GreaterThanOrEqual(const A: TLayoutUnit; B: Int64): Boolean;
begin
  Result := A.FValue >= LayoutUnit(B).FValue;
end;

function SnapSizeToPixel(const Size, Location: TLayoutUnit): LongInt;
begin
  Result := SnapSizeToPixelAllowingZero(Size, Location);
  { a thin line should not vanish, however it lies }
  if (Result = 0) and ((Size.FValue > 4) or (Size.FValue < -4)) then
    if Size.FValue > 0 then Result := 1 else Result := -1;
end;

function SnapSizeToPixelAllowingZero(const Size, Location: TLayoutUnit): LongInt;
var Fraction: TLayoutUnit;
begin
  Fraction := Location.Fraction;
  { both edges are rounded, and the size is what lies between them. So
    neighbours leave no gap }
  Result := (Fraction + Size).Round - Fraction.Round;
end;

end.
