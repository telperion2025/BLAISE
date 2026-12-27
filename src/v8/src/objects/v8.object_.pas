{ v8.object_ - what values become when another kind is needed, how they are compared, and arithmetic with them. After
  Chromium 150's v8/src/objects/objects.*, v8/src/builtins/conversion.tq, v8/src/numbers/conversions.* and
  v8/src/strings/string-case. Copyright 2015 the V8 project authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see licences/v8.txt. }
unit v8.object_;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$Q-}{$R-}{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.dictionary, v8.js_objects, v8.message_template;

type
  TPrimitiveHint = (kDefault, kNumber, kString);
  TArithmetic = (kAdd, kSubtract, kMultiply, kDivide, kModulus, kExponentiate, kBitwiseAnd, kBitwiseOr, kBitwiseXor,
    kShiftLeft, kShiftRight, kShiftRightLogical);

const
  { of CompareValues }
  kLess = -1;
  kEqual = 0;
  kGreater = 1;
  { one is no number }
  kUndefined = 2;

{ --- conversions --- }

function ToPrimitive(V: TTagged; Hint: TPrimitiveHint = TPrimitiveHint.kDefault): TTagged;
function OrdinaryToPrimitive(V: TTagged; Hint: TPrimitiveHint): TTagged;
function ToBoolean(V: TTagged): Boolean;
function ToNumber(V: TTagged): TTagged;
function ToNumberValue(V: TTagged): Double; inline;
{ a number or a BIGINT }
function ToNumeric(V: TTagged): TTagged;
{ without a fraction. It may be infinite }
function ToInteger(V: TTagged): Double;
function ToInt32(V: TTagged): LongInt;
function ToUInt32(V: TTagged): LongWord;
function ToLength(V: TTagged): Double;
{ throws if it is not from 0 to 2 ** 53 - 1 }
function ToIndex(V: TTagged; Template: TMessageTemplate = TMessageTemplate.kInvalidIndex): Double;
function ToString(V: TTagged): TTagged; inline;
{ throws for undefined and null }
function ToObject(V: TTagged): TTagged;
function ToBigInt(V: TTagged): TTagged;
{ like RequireObjectCoercible, and then ToString }
function ThisToString(V: TTagged; Method: PAnsiChar): TTagged;

{ --- numbers and strings --- }

{ in base 10 }
function NumberToString(V: TTagged): TTagged;
function NumberToRadixString(Value: Double; Radix: LongInt): TTagged;
{ NaN if it is none }
function StringToNumber(V: TTagged): Double;
{ as parseFloat does: what comes behind does not matter }
function ParseFloat(V: TTagged): Double;
function ParseInt(V: TTagged; Radix: LongInt): Double;
function IsNaN(Value: Double): Boolean; inline;
function IsFinite(Value: Double): Boolean; inline;
{ a whole one, or an infinite one }
function DoubleToInteger(Value: Double): Double; inline;
{ the sign of 0 too }
function IsMinusZero(Value: Double): Boolean; inline;

{ --- asking --- }

{ what typeof gives }
function ObjectTypeOf(V: TTagged): TTagged;
function SameValue(A, B: TTagged): Boolean;
{ 0 and -0 are the same }
function SameValueZero(A, B: TTagged): Boolean;
function StrictEquals(A, B: TTagged): Boolean;
function LooseEquals(A, B: TTagged): Boolean;
{ A first, or with IsReversed the other one }
function CompareValues(A, B: TTagged; IsReversed: Boolean = False): LongInt;
function OrdinaryHasInstance(F, V: TTagged): Boolean;
function InstanceOf(V, F: TTagged): Boolean;

function Add(A, B: TTagged): TTagged;
{ of whatever the two are }
function Arithmetic(Op: TArithmetic; A, B: TTagged): TTagged;
function ArithmeticOnNumbers(Op: TArithmetic; A, B: Double): Double;

{ --- properties of any value --- }

function GetV(V: TTagged; const Key: TPropertyKey): TTagged;
{ the first object in which its properties are looked for. 0 for undefined and null }
function PrototypeForLookup(V: TTagged): TTagged;
procedure ThrowLoadFromNullish(V: TTagged; const Key: TPropertyKey);
function LengthOfArrayLike(V: TTagged): Double;
{ of Symbol.species, or Default_ }
function SpeciesConstructor(V, Default_: TTagged): TTagged;

implementation

uses
  Math, v8.roots, v8.isolate, v8.string_, v8.bigint, v8.contexts, v8.execution, v8.conversions, v8.ieee754,
  v8.char_predicates, v8.heap, base.strings.string_number_conversions;

const
  { of small numbers that became strings }
  kNumberCacheSize = 1024;

type
  { bits of a Double, so that nothing is done to a NaN }
  TDoubleBits = QWord;

var
  NumberCacheKeys: array[0..kNumberCacheSize - 1] of TTagged;
  NumberCache: array[0..kNumberCacheSize - 1] of TTagged;
  IsCacheRegistered: Boolean;

function IsNaN(Value: Double): Boolean;
begin
  Result := PQWord(@Value)^ and QWord($7FFFFFFFFFFFFFFF) > QWord($7FF0000000000000);
end;

function IsFinite(Value: Double): Boolean;
begin
  Result := (PQWord(@Value)^ shr 52) and $7FF <> $7FF;
end;

function IsMinusZero(Value: Double): Boolean;
begin
  Result := PQWord(@Value)^ = QWord($8000000000000000);
end;

function DoubleToInteger(Value: Double): Double;
begin
  if IsNaN(Value) then
    Exit(0);
  if not IsFinite(Value) then
    Exit(Value);
  Result := Int(Value) + 0.0;
  if Result = 0 then
    Result := 0;
end;

{ --- numbers and strings --- }

function ShortStringToTagged(const S: RawByteString): TTagged;
begin
  Result := AsciiString(PAnsiChar(S));
end;

function DoubleToTagged(Value: Double): TTagged;
begin
  Result := ShortStringToTagged(NumberToEcmaString(Value));
end;

function SmiToTagged(Value: LongInt): TTagged;
var
  Text: array[0..11] of Byte;
  I: LongInt;
  Rest: LongWord;
begin
  I := 12;
  Rest := Abs(Value);
  repeat
    Dec(I);
    Text[I] := 48 + Rest mod 10;
    Rest := Rest div 10;
  until Rest = 0;
  if Value < 0 then
  begin
    Dec(I);
    Text[I] := 45;
  end;
  Result := NewOneByteString(@Text[I], 12 - I);
end;

function NumberToString(V: TTagged): TTagged;
var
  Hash: LongInt;
  Value: Double;
begin
  if IsSmi(V) then
  begin
    if LongWord(V) < 20 then
      Exit(SingleCharacters[48 + SmiValue(V)]);
    Hash := (LongWord(V) shr 1) and (kNumberCacheSize - 1);
    if NumberCacheKeys[Hash] = V then
      Exit(NumberCache[Hash]);
    if not IsCacheRegistered then
    begin
      IsCacheRegistered := True;
      RegisterRoots(@NumberCache[0], kNumberCacheSize);
    end;
    Result := SmiToTagged(SmiValue(V));
    NumberCacheKeys[Hash] := V;
    NumberCache[Hash] := Result;
    Exit;
  end;
  Value := NumberValue(V);
  if IsNaN(Value) then
    Exit(Str[sNaN]);
  if not IsFinite(Value) then
  begin
    if Value > 0 then
      Exit(Str[sInfinity]);
    Exit(Str[sMinusInfinity]);
  end;
  if Value = 0 then
    Exit(Str[sZero]);
  Result := DoubleToTagged(Value);
end;

function NumberToRadixString(Value: Double; Radix: LongInt): TTagged;
const
  kChars: array[0..35] of AnsiChar = '0123456789abcdefghijklmnopqrstuvwxyz';
  kSize = 2200;
  kMiddle = kSize div 2;
var
  Buffer: array[0..kSize - 1] of Byte;
  Whole, Fraction, Delta, Rest: Double;
  First, Last, Digit: LongInt;
  IsNegative: Boolean;

  function ExponentOf(X: Double): LongInt; inline;
  begin
    Result := LongInt((PQWord(@X)^ shr 52) and $7FF) - 1075;
  end;

begin
  if IsNaN(Value) then
    Exit(Str[sNaN]);
  if not IsFinite(Value) then
  begin
    if Value > 0 then
      Exit(Str[sInfinity]);
    Exit(Str[sMinusInfinity]);
  end;
  if Value = 0 then
    Exit(SingleCharacters[48]);
  First := kMiddle;
  Last := kMiddle;
  IsNegative := Value < 0;
  Value := Abs(Value);
  Whole := Int(Value);
  Fraction := Value - Whole;
  { only as many digits as the number itself is exact }
  PQWord(@Delta)^ := PQWord(@Value)^ + 1;
  Delta := 0.5 * (Delta - Value);
  if Delta <= 0 then
    PQWord(@Delta)^ := 1;
  if Fraction >= Delta then
  begin
    Buffer[Last] := 46;
    Inc(Last);
    repeat
      Fraction := Fraction * Radix;
      Delta := Delta * Radix;
      Digit := Trunc(Fraction);
      Buffer[Last] := Ord(kChars[Digit]);
      Inc(Last);
      Fraction := Fraction - Digit;
      if ((Fraction > 0.5) or ((Fraction = 0.5) and Odd(Digit))) and (Fraction + Delta > 1) then
      begin
        { up by one, which may go on through those before }
        while True do
        begin
          Dec(Last);
          if Last = kMiddle then
          begin
            Whole := Whole + 1;
            Break;
          end;
          Digit := Buffer[Last];
          if Digit > 57 then
            Digit := Digit - 87
          else
            Digit := Digit - 48;
          if Digit + 1 < Radix then
          begin
            Buffer[Last] := Ord(kChars[Digit + 1]);
            Inc(Last);
            Break;
          end;
        end;
        Break;
      end;
    until Fraction < Delta;
  end;
  while ExponentOf(Whole / Radix) > 0 do
  begin
    Whole := Whole / Radix;
    Dec(First);
    Buffer[First] := 48;
  end;
  repeat
    Rest := Modulo(Whole, Radix);
    Dec(First);
    Buffer[First] := Ord(kChars[Trunc(Rest)]);
    Whole := (Whole - Rest) / Radix;
  until Whole <= 0;
  if IsNegative then
  begin
    Dec(First);
    Buffer[First] := 45;
  end;
  Result := NewOneByteString(@Buffer[First], Last - First);
end;

{ how many characters from First on are a decimal number. Without a sign }
function DecimalLength(const C: TChars; First, Last: LongInt): LongInt;
var
  I, J: LongInt;
  HasDigits: Boolean;
begin
  I := First;
  HasDigits := False;
  while (I < Last) and (LongWord(CharAt(C, I) - 48) <= 9) do
  begin
    Inc(I);
    HasDigits := True;
  end;
  if (I < Last) and (CharAt(C, I) = 46) then
  begin
    J := I + 1;
    while (J < Last) and (LongWord(CharAt(C, J) - 48) <= 9) do
      Inc(J);
    if HasDigits or (J > I + 1) then
    begin
      HasDigits := True;
      I := J;
    end;
  end;
  if not HasDigits then
    Exit(0);
  if (I < Last) and (CharAt(C, I) or 32 = 101) then
  begin
    J := I + 1;
    if (J < Last) and ((CharAt(C, J) = 43) or (CharAt(C, J) = 45)) then
      Inc(J);
    if (J < Last) and (LongWord(CharAt(C, J) - 48) <= 9) then
    begin
      while (J < Last) and (LongWord(CharAt(C, J) - 48) <= 9) do
        Inc(J);
      I := J;
    end;
  end;
  Result := I - First;
end;

function DecimalValue(const C: TChars; First, Length: LongInt): Double;
var
  Small: array[0..63] of WideChar;
  Large: PWideChar;
  I: LongInt;
  Whole: Int64;
begin
  if Length <= 15 then
  begin
    Whole := 0;
    I := 0;
    while (I < Length) and (LongWord(CharAt(C, First + I) - 48) <= 9) do
    begin
      Whole := Whole * 10 + (CharAt(C, First + I) - 48);
      Inc(I);
    end;
    if I = Length then
      Exit(Whole);
  end;
  if Length <= 64 then
  begin
    for I := 0 to Length - 1 do
      Small[I] := WideChar(CharAt(C, First + I));
    Exit(DecimalStringToDouble(@Small[0], Length));
  end;
  Large := GetMem(Length * 2);
  for I := 0 to Length - 1 do
    Large[I] := WideChar(CharAt(C, First + I));
  Result := DecimalStringToDouble(Large, Length);
  FreeMem(Large);
end;

function IsInfinityAt(const C: TChars; First, Last: LongInt): Boolean;
const
  kText: array[0..7] of AnsiChar = 'Infinity';
var
  I: LongInt;
begin
  if Last - First < 8 then
    Exit(False);
  for I := 0 to 7 do
    if CharAt(C, First + I) <> Ord(kText[I]) then
      Exit(False);
  Result := True;
end;

procedure SkipSpaces(const C: TChars; var First, Last: LongInt);
begin
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, First)) do
    Inc(First);
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, Last - 1)) do
    Dec(Last);
end;

function DigitOf(C: LongWord): LongInt;
begin
  case C of
    48..57: Result := C - 48;
    65..90: Result := C - 55;
    97..122: Result := C - 87;
  else
    Result := 99;
  end;
end;

{ of all digits from First on. The base is a power of two }
function PowerOfTwoValue(const C: TChars; First, Last, Bits: LongInt): Double;
var
  Text: PWideChar;
  I: LongInt;
begin
  Text := GetMem((Last - First + 1) * 2);
  for I := First to Last - 1 do
    Text[I - First] := WideChar(CharAt(C, I));
  Result := PowerOfTwoStringToDouble(Text, Last - First, Bits);
  FreeMem(Text);
end;

function StringToNumber(V: TTagged): Double;
var
  C: TChars;
  First, Last, Bits, I: LongInt;
  IsNegative: Boolean;
begin
  C := Chars(V);
  First := 0;
  Last := C.Length;
  SkipSpaces(C, First, Last);
  if First = Last then
    Exit(0);
  if (Last - First > 2) and (CharAt(C, First) = 48) then
  begin
    case CharAt(C, First + 1) or 32 of
      120: Bits := 4;
      111: Bits := 3;
      98: Bits := 1;
    else
      Bits := 0;
    end;
    if Bits > 0 then
    begin
      for I := First + 2 to Last - 1 do
        if DigitOf(CharAt(C, I)) >= 1 shl Bits then
          Exit(NaN);
      Exit(PowerOfTwoValue(C, First + 2, Last, Bits));
    end;
  end;
  IsNegative := CharAt(C, First) = 45;
  if IsNegative or (CharAt(C, First) = 43) then
    Inc(First);
  if First = Last then
    Exit(NaN);
  if (Last - First = 8) and IsInfinityAt(C, First, Last) then
    Result := Infinity
  else if DecimalLength(C, First, Last) = Last - First then
    Result := DecimalValue(C, First, Last - First)
  else
    Exit(NaN);
  if IsNegative then
    Result := -Result;
end;

function ParseFloat(V: TTagged): Double;
var
  C: TChars;
  First, Last, Length: LongInt;
  IsNegative: Boolean;
begin
  C := Chars(V);
  First := 0;
  Last := C.Length;
  SkipSpaces(C, First, Last);
  if First = Last then
    Exit(NaN);
  IsNegative := CharAt(C, First) = 45;
  if IsNegative or (CharAt(C, First) = 43) then
    Inc(First);
  if IsInfinityAt(C, First, Last) then
    Result := Infinity
  else
  begin
    Length := DecimalLength(C, First, Last);
    if Length = 0 then
      Exit(NaN);
    Result := DecimalValue(C, First, Length);
  end;
  if IsNegative then
    Result := -Result;
end;

function ParseInt(V: TTagged; Radix: LongInt): Double;
var
  C: TChars;
  First, Last, I, Bits, Part, Factor: LongInt;
  IsNegative: Boolean;
begin
  C := Chars(V);
  First := 0;
  Last := C.Length;
  SkipSpaces(C, First, Last);
  IsNegative := (First < Last) and (CharAt(C, First) = 45);
  if IsNegative or ((First < Last) and (CharAt(C, First) = 43)) then
    Inc(First);
  if (Radix <> 0) and ((Radix < 2) or (Radix > 36)) then
    Exit(NaN);
  if ((Radix = 0) or (Radix = 16)) and (Last - First >= 2) and (CharAt(C, First) = 48) and
    (CharAt(C, First + 1) or 32 = 120) then
  begin
    Radix := 16;
    Inc(First, 2);
  end;
  if Radix = 0 then
    Radix := 10;
  I := First;
  while (I < Last) and (DigitOf(CharAt(C, I)) < Radix) do
    Inc(I);
  Last := I;
  if First = Last then
    Exit(NaN);
  if Radix = 10 then
    Result := DecimalValue(C, First, Last - First)
  else if (Radix and (Radix - 1) = 0) and (Radix <= 16) then
  begin
    Bits := BsrDWord(Radix);
    Result := PowerOfTwoValue(C, First, Last, Bits);
  end
  else if (Radix = 32) or (Last - First > 10) then
    { exact, and then the nearest }
    Result := BigIntToDouble(BigIntFromDigits(C, First, Last, Radix))
  else
  begin
    Result := 0;
    Part := 0;
    Factor := 1;
    for I := First to Last - 1 do
    begin
      Part := Part * Radix + DigitOf(CharAt(C, I));
      Factor := Factor * Radix;
      if Factor >= 1 shl 24 then
      begin
        Result := Result * Factor + Part;
        Part := 0;
        Factor := 1;
      end;
    end;
    Result := Result * Factor + Part;
  end;
  if IsNegative then
    Result := -Result;
end;

{ --- conversions --- }

function OrdinaryToPrimitive(V: TTagged; Hint: TPrimitiveHint): TTagged;
const
  kOrder: array[Boolean, 0..1] of TRootString = ((sValueOf, sToString), (sToString, sValueOf));
var
  I: LongInt;
  F: TTagged;
begin
  for I := 0 to 1 do
  begin
    F := GetProperty(V, Str[kOrder[Hint = TPrimitiveHint.kString, I]]);
    if IsCallable(F) then
    begin
      Result := Call(F, V);
      if not IsReceiver(Result) then
        Exit;
    end;
  end;
  ThrowTypeError(TMessageTemplate.kCannotConvertToPrimitive);
  Result := 0;
end;

function ToPrimitive(V: TTagged; Hint: TPrimitiveHint): TTagged;
const
  kNames: array[TPrimitiveHint] of TRootString = (sDefault, sNumber, sString);
var
  F: TTagged;
begin
  if not IsReceiver(V) then
    Exit(V);
  F := GetMethod(V, KeyOfName(Sym[yToPrimitive]));
  if F = UndefinedValue then
    Exit(OrdinaryToPrimitive(V, Hint));
  Result := Call(F, V, Str[kNames[Hint]]);
  if IsReceiver(Result) then
    ThrowTypeError(TMessageTemplate.kCannotConvertToPrimitive);
end;

function ToBoolean(V: TTagged): Boolean;
var
  Map: PMap;
  Value: Double;
begin
  if V = TrueValue then
    Exit(True);
  if IsSmi(V) then
    Exit(V <> 0);
  Map := MapOf(V);
  case Map.InstanceType of
    TInstanceType.ODDBALL:
      Result := False;
    TInstanceType.HEAP_NUMBER:
      begin
        Value := NumberValue(V);
        Result := (Value <> 0) and not IsNaN(Value);
      end;
    TInstanceType.BIGINT:
      Result := not BigIntIsZero(V);
    TInstanceType.SYMBOL:
      Result := True;
  else
    if Map.InstanceType < FIRST_NONSTRING then
      Result := StringLength(V) <> 0
    else
      Result := not (TMapFlag.kIsUndetectable in Map.Flags);
  end;
end;

function ToNumber(V: TTagged): TTagged;
begin
  while True do
  begin
    if IsSmi(V) then
      Exit(V);
    case TypeOf(V) of
      TInstanceType.HEAP_NUMBER:
        Exit(V);
      TInstanceType.ODDBALL:
        Exit(POddball(At(V)).ToNumber);
      TInstanceType.SYMBOL:
        ThrowTypeError(TMessageTemplate.kSymbolToNumber);
      TInstanceType.BIGINT:
        ThrowTypeError(TMessageTemplate.kBigIntToNumber);
    end;
    if IsString(V) then
      Exit(NewNumber(StringToNumber(V)));
    V := ToPrimitive(V, TPrimitiveHint.kNumber);
  end;
end;

function ToNumberValue(V: TTagged): Double;
begin
  if IsSmi(V) then
    Result := SmiValue(V)
  else
    Result := NumberValue(ToNumber(V));
end;

function ToNumeric(V: TTagged): TTagged;
begin
  if IsSmi(V) then
    Exit(V);
  Result := ToPrimitive(V, TPrimitiveHint.kNumber);
  if not IsBigInt(Result) then
    Result := ToNumber(Result);
end;

function ToInteger(V: TTagged): Double;
begin
  if IsSmi(V) then
    Exit(SmiValue(V));
  Result := DoubleToInteger(NumberValue(ToNumber(V)));
end;

function ToInt32(V: TTagged): LongInt;
begin
  if IsSmi(V) then
    Exit(SmiValue(V));
  V := ToNumber(V);
  if IsSmi(V) then
    Exit(SmiValue(V));
  Result := DoubleToInt32(PHeapNumber(At(V)).Value);
end;

function ToUInt32(V: TTagged): LongWord;
begin
  Result := LongWord(ToInt32(V));
end;

function ToLength(V: TTagged): Double;
begin
  if IsSmi(V) then
  begin
    if SmiValue(V) < 0 then
      Exit(0);
    Exit(SmiValue(V));
  end;
  Result := ToInteger(V);
  if Result <= 0 then
    Exit(0);
  if Result > kMaxSafeInteger then
    Result := kMaxSafeInteger;
end;

function ToIndex(V: TTagged; Template: TMessageTemplate): Double;
begin
  if V = UndefinedValue then
    Exit(0);
  Result := ToInteger(V);
  if (Result < 0) or (Result > kMaxSafeInteger) then
    ThrowRangeError(Template, V);
end;

function ToStringSlow(V: TTagged): TTagged;
begin
  while True do
  begin
    if IsSmi(V) then
      Exit(NumberToString(V));
    case TypeOf(V) of
      TInstanceType.HEAP_NUMBER:
        Exit(NumberToString(V));
      TInstanceType.ODDBALL:
        Exit(POddball(At(V)).ToString);
      TInstanceType.SYMBOL:
        ThrowTypeError(TMessageTemplate.kSymbolToString);
      TInstanceType.BIGINT:
        Exit(BigIntToString(V));
    end;
    if IsString(V) then
      Exit(V);
    V := ToPrimitive(V, TPrimitiveHint.kString);
  end;
end;

function ToString(V: TTagged): TTagged;
begin
  if IsString(V) then
    Result := V
  else
    Result := ToStringSlow(V);
end;

function ThisToString(V: TTagged; Method: PAnsiChar): TTagged;
begin
  if IsString(V) then
    Exit(V);
  if IsNullOrUndefined(V) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined, AsciiString(Method));
  Result := ToString(V);
end;

function ToObject(V: TTagged): TTagged;
var
  F: TNativeSlot;
begin
  if IsReceiver(V) then
    Exit(V);
  if IsNumber(V) then
    F := TNativeSlot.sNumberFunction
  else
    case TypeOf(V) of
      TInstanceType.SYMBOL: F := TNativeSlot.sSymbolFunction;
      TInstanceType.BIGINT: F := TNativeSlot.sBigIntFunction;
      TInstanceType.ODDBALL:
        begin
          if IsNullOrUndefined(V) then
            ThrowTypeError(TMessageTemplate.kUndefinedOrNullToObject);
          F := TNativeSlot.sBooleanFunction;
        end;
    else
      F := TNativeSlot.sStringFunction;
    end;
  Result := NewJSObjectFromMap(InitialMap(Native(F)));
  PJSPrimitiveWrapper(At(Result)).Value := V;
end;

function ToBigInt(V: TTagged): TTagged;
begin
  V := ToPrimitive(V, TPrimitiveHint.kNumber);
  if IsBigInt(V) then
    Exit(V);
  if IsBoolean(V) then
    Exit(BigIntFromInt64(Ord(V = TrueValue)));
  if IsString(V) then
  begin
    Result := StringToBigInt(V);
    if Result = 0 then
      ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kBigIntFromObject, V);
    Exit;
  end;
  ThrowTypeError(TMessageTemplate.kBigIntFromObject, V);
  Result := 0;
end;

{ --- asking --- }

function ObjectTypeOf(V: TTagged): TTagged;
begin
  if IsSmi(V) then
    Exit(Str[sNumber]);
  case TypeOf(V) of
    TInstanceType.HEAP_NUMBER: Result := Str[sNumber];
    TInstanceType.ODDBALL: Result := POddball(At(V)).TypeOf;
    TInstanceType.SYMBOL: Result := Str[sSymbol];
    TInstanceType.BIGINT: Result := Str[sBigint];
  else
    if IsString(V) then
      Result := Str[sString]
    else if TMapFlag.kIsUndetectable in MapOf(V).Flags then
      Result := Str[sUndefined]
    else if IsCallable(V) then
      Result := Str[sFunction]
    else
      Result := Str[sObject];
  end;
end;

function SameValue(A, B: TTagged): Boolean;
var
  X, Y: Double;
begin
  if A = B then
    Exit(True);
  if IsNumber(A) and IsNumber(B) then
  begin
    X := NumberValue(A);
    Y := NumberValue(B);
    if IsNaN(X) and IsNaN(Y) then
      Exit(True);
    Exit(PQWord(@X)^ = PQWord(@Y)^);
  end;
  if IsString(A) and IsString(B) then
    Exit(StringEquals(A, B));
  if IsBigInt(A) and IsBigInt(B) then
    Exit(BigIntEquals(A, B));
  Result := False;
end;

function SameValueZero(A, B: TTagged): Boolean;
begin
  if A = B then
    Exit(True);
  if IsNumber(A) and IsNumber(B) then
    Exit((NumberValue(A) = NumberValue(B)) or (IsNaN(NumberValue(A)) and IsNaN(NumberValue(B))));
  Result := SameValue(A, B);
end;

function StrictEquals(A, B: TTagged): Boolean;
begin
  if A = B then
    Exit(not (IsHeapNumber(A) and IsNaN(NumberValue(A))));
  if IsNumber(A) then
    Exit(IsNumber(B) and (NumberValue(A) = NumberValue(B)));
  if IsString(A) then
    Exit(IsString(B) and StringEquals(A, B));
  if IsBigInt(A) then
    Exit(IsBigInt(B) and BigIntEquals(A, B));
  Result := False;
end;

function IsNullish(V: TTagged): Boolean; inline;
begin
  Result := IsNullOrUndefined(V) or (IsReceiver(V) and (TMapFlag.kIsUndetectable in MapOf(V).Flags));
end;

function LooseEquals(A, B: TTagged): Boolean;
var
  Other: TTagged;
begin
  while True do
  begin
    if (A = B) or (IsNumber(A) and IsNumber(B)) or (IsString(A) and IsString(B)) then
      Exit(StrictEquals(A, B));
    if IsNullish(A) or IsNullish(B) then
      Exit(IsNullish(A) and IsNullish(B));
    if IsReceiver(A) then
    begin
      if IsReceiver(B) then
        Exit(False);
      Other := A;
      A := B;
      B := Other;
    end;
    { now only B may be an object }
    if IsReceiver(B) then
    begin
      B := ToPrimitive(B);
      Continue;
    end;
    if IsBoolean(A) then
    begin
      A := POddball(At(A)).ToNumber;
      Continue;
    end;
    if IsBoolean(B) then
    begin
      B := POddball(At(B)).ToNumber;
      Continue;
    end;
    if IsSymbol(A) or IsSymbol(B) then
      Exit(False);
    if IsBigInt(B) then
    begin
      Other := A;
      A := B;
      B := Other;
    end;
    if IsBigInt(A) then
    begin
      if IsBigInt(B) then
        Exit(BigIntEquals(A, B));
      if IsString(B) then
      begin
        B := StringToBigInt(B);
        Exit((B <> 0) and BigIntEquals(A, B));
      end;
      Exit(BigIntCompareToDouble(A, NumberValue(B)) = 0);
    end;
    { a number and a string }
    if IsString(A) then
      Exit(StringToNumber(A) = NumberValue(B));
    Exit(NumberValue(A) = StringToNumber(B));
  end;
end;

function CompareNumbers(X, Y: Double): LongInt; inline;
begin
  if X < Y then
    Result := kLess
  else if X > Y then
    Result := kGreater
  else if X = Y then
    Result := kEqual
  else
    Result := kUndefined;
end;

function CompareValues(A, B: TTagged; IsReversed: Boolean): LongInt;
begin
  if IsReversed then
  begin
    B := ToPrimitive(B, TPrimitiveHint.kNumber);
    A := ToPrimitive(A, TPrimitiveHint.kNumber);
  end
  else
  begin
    A := ToPrimitive(A, TPrimitiveHint.kNumber);
    B := ToPrimitive(B, TPrimitiveHint.kNumber);
  end;
  if IsString(A) and IsString(B) then
    Exit(Sign(CompareStrings(A, B)));
  if IsBigInt(A) and IsString(B) then
  begin
    B := StringToBigInt(B);
    if B = 0 then
      Exit(kUndefined);
  end
  else if IsString(A) and IsBigInt(B) then
  begin
    A := StringToBigInt(A);
    if A = 0 then
      Exit(kUndefined);
  end;
  if not IsBigInt(A) then
    A := ToNumber(A);
  if not IsBigInt(B) then
    B := ToNumber(B);
  if IsBigInt(A) then
  begin
    if IsBigInt(B) then
      Exit(BigIntCompare(A, B));
    Exit(BigIntCompareToDouble(A, NumberValue(B)));
  end;
  if IsBigInt(B) then
  begin
    Result := BigIntCompareToDouble(B, NumberValue(A));
    if Result <> kUndefined then
      Result := -Result;
    Exit;
  end;
  Result := CompareNumbers(NumberValue(A), NumberValue(B));
end;

function OrdinaryHasInstance(F, V: TTagged): Boolean;
var
  Prototype: TTagged;
begin
  if not IsCallable(F) then
    Exit(False);
  if TypeOf(F) = TInstanceType.JS_BOUND_FUNCTION then
    Exit(InstanceOf(V, PJSBoundFunction(At(F)).Target));
  if not IsReceiver(V) then
    Exit(False);
  Prototype := GetProperty(F, Str[sPrototype]);
  if not IsReceiver(Prototype) then
    ThrowTypeError(TMessageTemplate.kInstanceofNonobjectProto, Prototype);
  while True do
  begin
    V := GetPrototypeOf(V);
    if V = NullValue then
      Exit(False);
    if V = Prototype then
      Exit(True);
  end;
end;

function InstanceOf(V, F: TTagged): Boolean;
var
  Method: TTagged;
begin
  if not IsReceiver(F) then
    ThrowTypeError(TMessageTemplate.kNonObjectInInstanceOfCheck);
  Method := GetMethod(F, KeyOfName(Sym[yHasInstance]));
  if Method = UndefinedValue then
  begin
    if not IsCallable(F) then
      ThrowTypeError(TMessageTemplate.kNonCallableInInstanceOfCheck);
    Exit(OrdinaryHasInstance(F, V));
  end;
  if Method = Native(TNativeSlot.sFunctionHasInstance) then
    Exit(OrdinaryHasInstance(F, V));
  Result := ToBoolean(Call(Method, F, V));
end;

{ --- arithmetic --- }

function ArithmeticOnNumbers(Op: TArithmetic; A, B: Double): Double;
begin
  case Op of
    TArithmetic.kAdd: Result := A + B;
    TArithmetic.kSubtract: Result := A - B;
    TArithmetic.kMultiply: Result := A * B;
    TArithmetic.kDivide: Result := A / B;
    TArithmetic.kModulus: Result := Modulo(A, B);
    TArithmetic.kExponentiate: Result := Pow(A, B);
    TArithmetic.kBitwiseAnd: Result := DoubleToInt32(A) and DoubleToInt32(B);
    TArithmetic.kBitwiseOr: Result := DoubleToInt32(A) or DoubleToInt32(B);
    TArithmetic.kBitwiseXor: Result := DoubleToInt32(A) xor DoubleToInt32(B);
    TArithmetic.kShiftLeft: Result := LongInt(LongWord(DoubleToInt32(A)) shl (DoubleToInt32(B) and 31));
    TArithmetic.kShiftRight: Result := SarLongint(DoubleToInt32(A), DoubleToInt32(B) and 31);
  else
    Result := LongWord(DoubleToInt32(A)) shr (DoubleToInt32(B) and 31);
  end;
end;

function ArithmeticOnBigInts(Op: TArithmetic; A, B: TTagged): TTagged;
begin
  case Op of
    TArithmetic.kAdd: Result := BigIntAdd(A, B);
    TArithmetic.kSubtract: Result := BigIntSubtract(A, B);
    TArithmetic.kMultiply: Result := BigIntMultiply(A, B);
    TArithmetic.kDivide: Result := BigIntDivide(A, B);
    TArithmetic.kModulus: Result := BigIntRemainder(A, B);
    TArithmetic.kExponentiate: Result := BigIntExponentiate(A, B);
    TArithmetic.kBitwiseAnd: Result := BigIntAnd(A, B);
    TArithmetic.kBitwiseOr: Result := BigIntOr(A, B);
    TArithmetic.kBitwiseXor: Result := BigIntXor(A, B);
    TArithmetic.kShiftLeft: Result := BigIntShiftLeft(A, B);
    TArithmetic.kShiftRight: Result := BigIntShiftRight(A, B);
  else
    ThrowTypeError(TMessageTemplate.kBigIntShr);
    Result := 0;
  end;
end;

function Add(A, B: TTagged): TTagged;
begin
  if IsNumber(A) and IsNumber(B) then
    Exit(NewNumber(NumberValue(A) + NumberValue(B)));
  A := ToPrimitive(A);
  B := ToPrimitive(B);
  if IsString(A) then
    Exit(Concat(A, ToString(B)));
  if IsString(B) then
    Exit(Concat(ToString(A), B));
  Result := Arithmetic(TArithmetic.kAdd, A, B);
end;

function Arithmetic(Op: TArithmetic; A, B: TTagged): TTagged;
begin
  if not IsNumber(A) then
    A := ToNumeric(A);
  if not IsNumber(B) then
    B := ToNumeric(B);
  if IsNumber(A) and IsNumber(B) then
    Exit(NewNumber(ArithmeticOnNumbers(Op, NumberValue(A), NumberValue(B))));
  if IsNumber(A) or IsNumber(B) then
    ThrowTypeError(TMessageTemplate.kBigIntMixedTypes);
  Result := ArithmeticOnBigInts(Op, A, B);
end;

{ --- properties of any value --- }

function PrototypeForLookup(V: TTagged): TTagged;
begin
  if IsReceiver(V) then
    Exit(V);
  if IsNumber(V) then
    Exit(Native(TNativeSlot.sNumberPrototype));
  case TypeOf(V) of
    TInstanceType.SYMBOL: Result := Native(TNativeSlot.sSymbolPrototype);
    TInstanceType.BIGINT: Result := Native(TNativeSlot.sBigIntPrototype);
    TInstanceType.ODDBALL:
      if IsBoolean(V) then
        Result := Native(TNativeSlot.sBooleanPrototype)
      else
        Result := 0;
  else
    if IsString(V) then
      Result := Native(TNativeSlot.sStringPrototype)
    else
      Result := 0;
  end;
end;

procedure ThrowLoadFromNullish(V: TTagged; const Key: TPropertyKey);
begin
  ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoadWithProperty, V, KeyToValue(Key));
end;

function GetV(V: TTagged; const Key: TPropertyKey): TTagged;
var
  Start: TTagged;
begin
  if IsReceiver(V) then
    Exit(GetProperty(V, Key, V));
  if IsString(V) then
  begin
    if Key.Name = Str[sLength] then
      Exit(Smi(StringLength(V)));
    if (Key.Name = 0) and (Key.Index < LongWord(StringLength(V))) then
      Exit(StringFromCharCode(CharCodeAt(V, Key.Index)));
  end;
  Start := PrototypeForLookup(V);
  if Start = 0 then
    ThrowLoadFromNullish(V, Key);
  Result := GetProperty(Start, Key, V);
end;

function LengthOfArrayLike(V: TTagged): Double;
begin
  if IsJSArray(V) then
    Exit(ArrayLength(V));
  Result := ToLength(GetProperty(V, Str[sLength]));
end;

function SpeciesConstructor(V, Default_: TTagged): TTagged;
var
  C: TTagged;
begin
  C := GetProperty(V, Str[sConstructor]);
  if C = UndefinedValue then
    Exit(Default_);
  if not IsReceiver(C) then
    ThrowTypeError(TMessageTemplate.kConstructorNotReceiver);
  Result := GetProperty(C, Sym[ySpecies]);
  if IsNullOrUndefined(Result) then
    Exit(Default_);
  if not IsConstructor(Result) then
    ThrowTypeError(TMessageTemplate.kSpeciesNotConstructor);
end;

end.
