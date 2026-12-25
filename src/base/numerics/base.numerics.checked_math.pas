{ base.numerics.checked_math - numbers that know whether everything that was
  calculated with them has fitted. Ported from base/numerics/checked_math.h and
  its _impl.h, Chromium 150.0.7871.323. Copyright 2017 The Chromium Authors;
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - A result has the kind of the checked number that it comes from, also if the
    other number is of a wider kind. In the original it has the wider one.
  - Numbers with a point are not here; they have infinity.
  - CheckAdd and the like are written with operators, which are those of whole
    numbers: div, mod, shl. Cast, UnsignedAbs
    and IsValidAnd are not here yet. }
unit base.numerics.checked_math;

{$mode delphi}{$H+}{$Q-}{$R-}{$scopedenums on}
{ whether T has a sign is known when it is compiled }
{$warn 6018 off}

interface

uses base.numerics.safe_conversions;

type
  { T is a whole number of any size }
  TCheckedNumeric<T> = record
  private
    FValue: T;
    FValid: Boolean;
    function Wide: TWideNumber; inline;
    class function Make(OK: Boolean; const R: TWideNumber): TCheckedNumeric<T>; static;
  public
    class operator Initialize(var X: TCheckedNumeric<T>);
    class operator Implicit(A: Int64): TCheckedNumeric<T>;
    class operator Implicit(A: QWord): TCheckedNumeric<T>;
    function IsValid: Boolean; inline;
    { ends the program if something has not fitted }
    function ValueOrDie: T;
    function ValueOrDefault(Default: T): T;
    { leaves it alone if something has not fitted }
    function AssignIfValid(var Value: T): Boolean;
    function Abs: TCheckedNumeric<T>;
    function Max(const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    function Min(const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Add(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Add(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator Add(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
    class operator Add(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Subtract(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Subtract(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator Subtract(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
    class operator Subtract(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Multiply(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Multiply(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator Multiply(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
    class operator Multiply(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator IntDivide(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator IntDivide(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator IntDivide(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
    class operator IntDivide(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Modulus(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Modulus(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator Modulus(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
    class operator Modulus(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    { of B only as many bits count as A has }
    class operator BitwiseAnd(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator BitwiseAnd(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator BitwiseOr(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator BitwiseOr(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator BitwiseXor(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator BitwiseXor(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
    class operator LeftShift(const A: TCheckedNumeric<T>; Shift: Int64): TCheckedNumeric<T>;
    class operator RightShift(const A: TCheckedNumeric<T>; Shift: Int64): TCheckedNumeric<T>;
    class operator LogicalNot(const A: TCheckedNumeric<T>): TCheckedNumeric<T>;
    class operator Negative(const A: TCheckedNumeric<T>): TCheckedNumeric<T>;
  end;

  TWideOperation = (Plus, Minus, Times, Divided, Modulo);

{ False if the result has more than 64 bits, or was divided by 0. R is then the
  nearest there is, or for Modulo A }
function Operate(Op: TWideOperation; const A, B: TWideNumber; out R: TWideNumber): Boolean;

implementation

uses base.strings.string_view;

{ ------------------------------------------------------- calculating --- }

function Operate(Op: TWideOperation; const A, B: TWideNumber; out R: TWideNumber): Boolean;
var Other: Boolean;
begin
  Result := True;
  R := A;
  Other := B.Negative;
  if Op = TWideOperation.Minus then
  begin
    Other := not Other;
    Op := TWideOperation.Plus;
  end;
  case Op of
    TWideOperation.Plus:
      if A.Negative = Other then
      begin
        R.Magnitude := A.Magnitude + B.Magnitude;
        Result := R.Magnitude >= A.Magnitude;
      end
      else if A.Magnitude >= B.Magnitude then R.Magnitude := A.Magnitude - B.Magnitude
      else
      begin
        R.Magnitude := B.Magnitude - A.Magnitude;
        R.Negative := Other;
      end;
    TWideOperation.Times:
      begin
        R.Negative := A.Negative <> B.Negative;
        Result := (B.Magnitude = 0) or (A.Magnitude <= High(QWord) div B.Magnitude);
        R.Magnitude := A.Magnitude * B.Magnitude;
      end;
    TWideOperation.Divided:
      if B.Magnitude = 0 then Result := A.Magnitude = 0
      else
      begin
        R.Negative := A.Negative <> B.Negative;
        R.Magnitude := A.Magnitude div B.Magnitude;
      end;
  else
    { the sign is that of A }
    if B.Magnitude = 0 then Exit(False);
    R.Magnitude := A.Magnitude mod B.Magnitude;
  end;
  if not Result then R.Magnitude := High(QWord);
  if R.Magnitude = 0 then
  begin
    R.Negative := False;
    { nothing divided by nothing }
    if (Op = TWideOperation.Divided) and (B.Magnitude = 0) then Result := False;
  end;
end;

{ ------------------------------------------------- TCheckedNumeric --- }

function TCheckedNumeric<T>.Wide: TWideNumber;
begin
  if T(-1) < T(0) then Result := base.numerics.safe_conversions.Wide(Int64(FValue))
  else Result := base.numerics.safe_conversions.Wide(QWord(FValue));
end;

class function TCheckedNumeric<T>.Make(OK: Boolean; const R: TWideNumber): TCheckedNumeric<T>;
begin
  Result.FValid := OK and IsValueInRangeForNumericType<T>(R);
  if Result.FValid then Result.FValue := saturated_cast<T>(R) else Result.FValue := T(0);
end;

class operator TCheckedNumeric<T>.Initialize(var X: TCheckedNumeric<T>);
begin
  X.FValue := T(0);
  X.FValid := True;
end;

class operator TCheckedNumeric<T>.Implicit(A: Int64): TCheckedNumeric<T>;
begin
  Result := Make(True, base.numerics.safe_conversions.Wide(A));
end;

class operator TCheckedNumeric<T>.Implicit(A: QWord): TCheckedNumeric<T>;
begin
  Result := Make(True, base.numerics.safe_conversions.Wide(A));
end;

function TCheckedNumeric<T>.IsValid: Boolean;
begin
  Result := FValid;
end;

function TCheckedNumeric<T>.ValueOrDie: T;
begin
  CHECK(FValid);
  Result := FValue;
end;

function TCheckedNumeric<T>.ValueOrDefault(Default: T): T;
begin
  if FValid then Result := FValue else Result := Default;
end;

function TCheckedNumeric<T>.AssignIfValid(var Value: T): Boolean;
begin
  if FValid then Value := FValue;
  Result := FValid;
end;

function TCheckedNumeric<T>.Abs: TCheckedNumeric<T>;
var R: TWideNumber;
begin
  R := Wide;
  R.Negative := False;
  Result := Make(FValid, R);
end;

function TCheckedNumeric<T>.Max(const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  if FValue > B.FValue then Result.FValue := FValue else Result.FValue := B.FValue;
  Result.FValid := FValid and B.FValid;
end;

function TCheckedNumeric<T>.Min(const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  if FValue < B.FValue then Result.FValue := FValue else Result.FValue := B.FValue;
  Result.FValid := FValid and B.FValid;
end;

class operator TCheckedNumeric<T>.Add(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and B.FValid and Operate(TWideOperation.Plus, A.Wide, B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Add(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Plus, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Add(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Plus, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Add(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(B.FValid and Operate(TWideOperation.Plus, base.numerics.safe_conversions.Wide(A), B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Subtract(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and B.FValid and Operate(TWideOperation.Minus, A.Wide, B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Subtract(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Minus, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Subtract(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Minus, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Subtract(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(B.FValid and Operate(TWideOperation.Minus, base.numerics.safe_conversions.Wide(A), B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Multiply(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and B.FValid and Operate(TWideOperation.Times, A.Wide, B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Multiply(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Times, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Multiply(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Times, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Multiply(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(B.FValid and Operate(TWideOperation.Times, base.numerics.safe_conversions.Wide(A), B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.IntDivide(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and B.FValid and Operate(TWideOperation.Divided, A.Wide, B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.IntDivide(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Divided, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.IntDivide(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Divided, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.IntDivide(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(B.FValid and Operate(TWideOperation.Divided, base.numerics.safe_conversions.Wide(A), B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Modulus(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and B.FValid and Operate(TWideOperation.Modulo, A.Wide, B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.Modulus(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Modulo, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Modulus(const A: TCheckedNumeric<T>; B: QWord): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(A.FValid and Operate(TWideOperation.Modulo, A.Wide, base.numerics.safe_conversions.Wide(B), R), R);
end;

class operator TCheckedNumeric<T>.Modulus(A: Int64; const B: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(B.FValid and Operate(TWideOperation.Modulo, base.numerics.safe_conversions.Wide(A), B.Wide, R), R);
end;

class operator TCheckedNumeric<T>.BitwiseAnd(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid and B.FValid;
  Result.FValue := T(QWord(A.FValue) and QWord(B.FValue));
end;

class operator TCheckedNumeric<T>.BitwiseAnd(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid;
  Result.FValue := T(QWord(A.FValue) and QWord(B));
end;

class operator TCheckedNumeric<T>.BitwiseOr(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid and B.FValid;
  Result.FValue := T(QWord(A.FValue) or QWord(B.FValue));
end;

class operator TCheckedNumeric<T>.BitwiseOr(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid;
  Result.FValue := T(QWord(A.FValue) or QWord(B));
end;

class operator TCheckedNumeric<T>.BitwiseXor(const A, B: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid and B.FValid;
  Result.FValue := T(QWord(A.FValue) xor QWord(B.FValue));
end;

class operator TCheckedNumeric<T>.BitwiseXor(const A: TCheckedNumeric<T>; B: Int64): TCheckedNumeric<T>;
begin
  Result.FValid := A.FValid;
  Result.FValue := T(QWord(A.FValue) xor QWord(B));
end;

class operator TCheckedNumeric<T>.LeftShift(const A: TCheckedNumeric<T>; Shift: Int64): TCheckedNumeric<T>;
var Digits: LongInt; W: TWideNumber;
begin
  Digits := SizeOf(T) * 8 - Ord(T(-1) < T(0));
  W := A.Wide;
  Result.FValue := T(0);
  { 0 may also go into the sign }
  Result.FValid := A.FValid and not W.Negative and
    ((QWord(Shift) < Digits) or (T(-1) < T(0)) and (W.Magnitude = 0) and (Shift = Digits));
  if Result.FValid and (W.Magnitude <> 0) then
  begin
    Result.FValid := W.Magnitude <= High(QWord) shr (64 - Digits + Shift);
    if Result.FValid then Result.FValue := T(W.Magnitude shl Shift);
  end;
end;

class operator TCheckedNumeric<T>.RightShift(const A: TCheckedNumeric<T>; Shift: Int64): TCheckedNumeric<T>;
begin
  Result.FValue := T(0);
  Result.FValid := A.FValid and (QWord(Shift) < SizeOf(T) * 8);
  if Result.FValid then
    if A.Wide.Negative then Result.FValue := T(SarInt64(Int64(A.FValue), Shift))
    else Result.FValue := T(QWord(A.FValue) shr Shift);
end;

class operator TCheckedNumeric<T>.LogicalNot(const A: TCheckedNumeric<T>): TCheckedNumeric<T>;
begin
  Result.FValue := T(not QWord(A.FValue));
  Result.FValid := A.FValid;
end;

class operator TCheckedNumeric<T>.Negative(const A: TCheckedNumeric<T>): TCheckedNumeric<T>;
var R: TWideNumber;
begin
  Result := Make(Operate(TWideOperation.Minus, base.numerics.safe_conversions.Wide(Int64(0)), A.Wide, R) and A.FValid,
    R);
end;

end.
