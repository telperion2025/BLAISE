{ v8.builtins_number - Number, Boolean, BigInt, and the functions of the global object for numbers. After Chromium 150's
  v8/src/builtins/builtins-number.cc, number.tq, boolean.tq, builtins-bigint.cc and builtins-global.cc. Copyright 2016
  the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt. }
unit v8.builtins_number;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallNumber;
procedure InstallBoolean;
procedure InstallBigInt;
{ isFinite, isNaN }
procedure InstallGlobalNumbers;
{ an object with one value, and its prototype }
function NewWrapperPrototype(Value: TTagged): TTagged;
{ the value of A itself, or of the object around it. The hole if it is neither }
function Unwrap(V: TTagged): TTagged;
{ of toString. 10 if it is undefined }
function RadixOf(V: TTagged): LongInt;

implementation

uses
  v8.bigint, v8.builtins, v8.contexts, v8.dictionary, v8.dtoa, v8.install, v8.isolate, v8.js_objects, v8.map,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

function NewWrapperPrototype(Value: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(NewMap(TInstanceType.JS_PRIMITIVE_WRAPPER, SizeOf(TJSPrimitiveWrapper), 4,
    Native(TNativeSlot.sObjectPrototype)));
  PJSPrimitiveWrapper(At(Result)).Value := Value;
end;

function Unwrap(V: TTagged): TTagged;
begin
  if HasType(V, TInstanceType.JS_PRIMITIVE_WRAPPER) then
    Exit(PJSPrimitiveWrapper(At(V)).Value);
  if IsReceiver(V) then
    Exit(TheHoleValue);
  Result := V;
end;

procedure ThrowNotGeneric(Method: PAnsiChar; Kind: PAnsiChar);
begin
  ThrowTypeError(TMessageTemplate.kNotGeneric, InternalizeAscii(Method), InternalizeAscii(Kind));
end;

{ the number itself, or out of its object }
function ThisNumber(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsNumber(Result) then
    ThrowNotGeneric(Method, 'Number');
end;

{ --- Number --- }

function NumberConstructor(const A: TArguments): TTagged;
var
  { without an argument it is 0 }
  Value: TTagged;
begin
  Value := Smi(0);
  if A.Count > 0 then
  begin
    Value := ToNumeric(A[0]);
    { here a BigInt may become a number, though otherwise the two do not mix }
    if IsBigInt(Value) then
      Value := NewNumber(BigIntToDouble(Value));
  end;
  if not A.IsConstructCall then
    Exit(Value);
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  PJSPrimitiveWrapper(At(Result)).Value := Value;
end;

function NumberIsFinite(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsNumber(A[0]) and IsFinite(NumberValue(A[0])));
end;

{ without a fraction }
function IsWhole(V: TTagged): Boolean;
begin
  if IsSmi(V) then
    Exit(True);
  Result := IsHeapNumber(V) and IsFinite(NumberValue(V)) and (NumberValue(V) = DoubleToInteger(NumberValue(V)));
end;

function NumberIsInteger(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsWhole(A[0]));
end;

function NumberIsNaN(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsHeapNumber(A[0]) and IsNaN(NumberValue(A[0])));
end;

{ up to here each whole number is different from the next one }
function NumberIsSafeInteger(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsWhole(A[0]) and (Abs(NumberValue(A[0])) <= kMaxSafeInteger));
end;

function NumberParseFloat(const A: TArguments): TTagged;
begin
  if IsSmi(A[0]) then
    Exit(A[0]);
  Result := NewNumber(ParseFloat(ToString(A[0])));
end;

function NumberParseInt(const A: TArguments): TTagged;
var
  Text: TTagged;
begin
  { it would only be made text and read again }
  if IsSmi(A[0]) and ((A[1] = UndefinedValue) or (A[1] = Smi(10)) or (A[1] = Smi(0))) then
    Exit(A[0]);
  Text := ToString(A[0]);
  Result := NewNumber(ParseInt(Text, ToInt32(A[1])));
end;

{ of numbers that have no digits: 0 if it does }
function SpecialText(Value: Double): TTagged;
begin
  if IsNaN(Value) then
    Exit(Str[sNaN]);
  if IsFinite(Value) then
    Exit(0);
  if Value < 0 then
    Result := Str[sMinusInfinity]
  else
    Result := Str[sInfinity];
end;

{ at most 100 digits }
function FormatRange(V: TTagged; Low_: Double; out Digits: Double): Boolean;
begin
  Digits := ToInteger(V);
  Result := (Digits >= Low_) and (Digits <= 100);
end;

function NumberToExponential(const A: TArguments): TTagged;
var
  Value: Double;
  Digits: Double;
  IsRight: Boolean;
begin
  Value := NumberValue(ThisNumber(A, 'Number.prototype.toExponential'));
  { the error waits, as NaN is written in any case }
  IsRight := FormatRange(A[0], 0, Digits);
  Result := SpecialText(Value);
  if Result <> 0 then
    Exit;
  if not IsRight then
    ThrowRangeError(TMessageTemplate.kNumberFormatRange, InternalizeAscii('toExponential()'));
  { as many digits as it needs }
  if A[0] = UndefinedValue then
    Digits := -1;
  Result := DoubleToExponential(Value, Trunc(Digits));
end;

function NumberToFixed(const A: TArguments): TTagged;
var
  Value: TTagged;
  Digits: Double;
begin
  Value := ThisNumber(A, 'Number.prototype.toFixed');
  if not FormatRange(A[0], 0, Digits) then
    ThrowRangeError(TMessageTemplate.kNumberFormatRange, InternalizeAscii('toFixed() digits'));
  { too large to be written without an exponent }
  if not (Abs(NumberValue(Value)) < 1e21) then
    Exit(NumberToString(Value));
  Result := DoubleToFixed(NumberValue(Value), Trunc(Digits));
end;

function NumberToPrecision(const A: TArguments): TTagged;
var
  Value: TTagged;
  Digits: Double;
  IsRight: Boolean;
begin
  Value := ThisNumber(A, 'Number.prototype.toPrecision');
  if A[0] = UndefinedValue then
    Exit(NumberToString(Value));
  IsRight := FormatRange(A[0], 1, Digits);
  Result := SpecialText(NumberValue(Value));
  if Result <> 0 then
    Exit;
  if not IsRight then
    ThrowRangeError(TMessageTemplate.kToPrecisionFormatRange);
  Result := DoubleToPrecision(NumberValue(Value), Trunc(Digits));
end;

function RadixOf(V: TTagged): LongInt;
var
  Radix: Double;
begin
  if V = UndefinedValue then
    Exit(10);
  Radix := ToInteger(V);
  { digits and letters give 36 signs }
  if (Radix < 2) or (Radix > 36) then
    ThrowRangeError(TMessageTemplate.kToRadixFormatRange);
  Result := Trunc(Radix);
end;

function NumberProtoToString(const A: TArguments): TTagged;
var
  Value: TTagged;
  Radix: LongInt;
begin
  Value := ThisNumber(A, 'Number.prototype.toString');
  Radix := RadixOf(A[0]);
  if Radix = 10 then
    Exit(NumberToString(Value));
  Result := SpecialText(NumberValue(Value));
  if Result = 0 then
    Result := NumberToRadixString(NumberValue(Value), Radix);
end;

function NumberProtoValueOf(const A: TArguments): TTagged;
begin
  Result := ThisNumber(A, 'Number.prototype.valueOf');
end;

{ digits in groups of three, as in English }
procedure AddGroups(var B: TStringBuilder; const C: TChars; First, Last: LongInt);
var
  I: LongInt;
begin
  for I := First to Last - 1 do
  begin
    if (I > First) and ((Last - I) mod 3 = 0) then
      B.AddChar(Ord(','));
    B.AddChar(CharAt(C, I));
  end;
end;

{ for English, with at most three digits behind the point }
function NumberToLocaleString(const A: TArguments): TTagged;
var
  Value: Double;
  C: TChars;
  Text: TTagged;
  B: TStringBuilder;
  First, Point, Last: LongInt;
begin
  Value := NumberValue(ThisNumber(A, 'Number.prototype.toLocaleString'));
  B.Init;
  if IsNaN(Value) then
    Exit(Str[sNaN]);
  if not IsFinite(Value) then
  begin
    if Value < 0 then
      B.AddChar(Ord('-'));
    { the sign for infinity }
    B.AddCodePoint($221E);
    Exit(B.Finish);
  end;
  Text := DoubleToFixed(Abs(Value), 3);
  C := Chars(Text);
  Last := C.Length;
  { the point and three digits }
  Point := Last - 4;
  { zeros at the end are not written, and the point goes too if there is nothing behind it }
  while (Last > Point) and ((CharAt(C, Last - 1) = Ord('0')) or (Last - 1 = Point)) do
    Dec(Last);
  First := 0;
  if (Value < 0) or IsMinusZero(Value) then
    B.AddChar(Ord('-'));
  AddGroups(B, C, First, Point);
  B.AddPart(Text, Point, Last);
  Result := B.Finish;
end;

procedure InstallNumber;
var
  F, P: TTagged;
begin
  P := NewWrapperPrototype(Smi(0));
  SetNative(TNativeSlot.sNumberPrototype, P);
  F := InstallConstructor(Global, 'Number', NumberConstructor, 1, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sNumberFunction, F);
  InstallFunction(F, 'isFinite', NumberIsFinite, 1);
  InstallFunction(F, 'isInteger', NumberIsInteger, 1);
  InstallFunction(F, 'isNaN', NumberIsNaN, 1);
  InstallFunction(F, 'isSafeInteger', NumberIsSafeInteger, 1);
  { both are the same function }
  InstallValue(Global, 'parseFloat', InstallFunction(F, 'parseFloat', NumberParseFloat, 1));
  InstallValue(Global, 'parseInt', InstallFunction(F, 'parseInt', NumberParseInt, 2));
  InstallConstant(F, 'MAX_VALUE', NewNumber(1.7976931348623157e308));
  InstallConstant(F, 'MIN_VALUE', NewNumber(4.9406564584124654e-324));
  InstallConstant(F, 'NaN', NaNValue);
  InstallConstant(F, 'NEGATIVE_INFINITY', MinusInfinityValue);
  InstallConstant(F, 'POSITIVE_INFINITY', InfinityValue);
  InstallConstant(F, 'MAX_SAFE_INTEGER', NewNumber(kMaxSafeInteger));
  InstallConstant(F, 'MIN_SAFE_INTEGER', NewNumber(-kMaxSafeInteger));
  InstallConstant(F, 'EPSILON', NewNumber(2.220446049250313e-16));
  InstallConstant(Global, 'Infinity', InfinityValue);
  InstallConstant(Global, 'NaN', NaNValue);
  InstallConstant(Global, 'undefined', UndefinedValue);

  InstallFunction(P, 'toExponential', NumberToExponential, 1);
  InstallFunction(P, 'toFixed', NumberToFixed, 1);
  InstallFunction(P, 'toPrecision', NumberToPrecision, 1);
  InstallFunction(P, 'toString', NumberProtoToString, 1);
  InstallFunction(P, 'valueOf', NumberProtoValueOf, 0);
  InstallFunction(P, 'toLocaleString', NumberToLocaleString, 0);
end;

{ --- the global object --- }

{ unlike those of Number these two convert what they get }
function GlobalIsFinite(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsFinite(ToNumberValue(A[0])));
end;

function GlobalIsNaN(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsNaN(ToNumberValue(A[0])));
end;

procedure InstallGlobalNumbers;
begin
  InstallFunction(Global, 'isFinite', GlobalIsFinite, 1);
  InstallFunction(Global, 'isNaN', GlobalIsNaN, 1);
end;

{ --- Boolean --- }

function BooleanConstructor(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(ToBoolean(A[0]));
  { only a new Boolean is an object }
  if not A.IsConstructCall then
    Exit;
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  PJSPrimitiveWrapper(At(Result)).Value := ToBoolean_(ToBoolean(A[0]));
end;

function ThisBoolean(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsBoolean(Result) then
    ThrowNotGeneric(Method, 'Boolean');
end;

function BooleanToString(const A: TArguments): TTagged;
begin
  Result := ToString(ThisBoolean(A, 'Boolean.prototype.toString'));
end;

function BooleanValueOf(const A: TArguments): TTagged;
begin
  Result := ThisBoolean(A, 'Boolean.prototype.valueOf');
end;

procedure InstallBoolean;
var
  F, P: TTagged;
begin
  P := NewWrapperPrototype(FalseValue);
  SetNative(TNativeSlot.sBooleanPrototype, P);
  F := InstallConstructor(Global, 'Boolean', BooleanConstructor, 1, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sBooleanFunction, F);
  InstallFunction(P, 'toString', BooleanToString, 0);
  InstallFunction(P, 'valueOf', BooleanValueOf, 0);
end;

{ --- BigInt --- }

{ it is called without new }
function BigIntConstructor(const A: TArguments): TTagged;
var
  Value: Double;
begin
  if A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kNotConstructor, InternalizeAscii('BigInt'));
  Result := ToPrimitive(A[0], TPrimitiveHint.kNumber);
  if not IsNumber(Result) then
    Exit(ToBigInt(Result));
  Value := NumberValue(Result);
  { something would be lost }
  if not IsWhole(Result) then
    ThrowRangeError(TMessageTemplate.kBigIntFromNumber, Result);
  Result := BigIntFromDouble(Value);
end;

{ only the lower bits, read without a sign or with it }
function BigIntAsUintN_(const A: TArguments): TTagged;
var
  Bits: Double;
begin
  Bits := ToIndex(A[0], TMessageTemplate.kInvalidIndex);
  Result := BigIntAsUintN(Trunc(Bits), ToBigInt(A[1]));
end;

function BigIntAsIntN_(const A: TArguments): TTagged;
var
  Bits: Double;
begin
  Bits := ToIndex(A[0], TMessageTemplate.kInvalidIndex);
  Result := BigIntAsIntN(Trunc(Bits), ToBigInt(A[1]));
end;

function ThisBigInt(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsBigInt(Result) then
    ThrowNotGeneric(Method, 'BigInt');
end;

function BigIntProtoToString(const A: TArguments): TTagged;
begin
  Result := ThisBigInt(A, 'BigInt.prototype.toString');
  Result := BigIntToString(Result, RadixOf(A[0]));
end;

function BigIntToLocaleString(const A: TArguments): TTagged;
var
  Text: TTagged;
  C: TChars;
  B: TStringBuilder;
  First: LongInt;
begin
  Text := BigIntToString(ThisBigInt(A, 'BigInt.prototype.toLocaleString'));
  C := Chars(Text);
  B.Init;
  First := 0;
  if CharAt(C, 0) = Ord('-') then
  begin
    First := 1;
    B.AddChar(Ord('-'));
  end;
  AddGroups(B, C, First, C.Length);
  Result := B.Finish;
end;

function BigIntValueOf(const A: TArguments): TTagged;
begin
  Result := ThisBigInt(A, 'BigInt.prototype.valueOf');
end;

procedure InstallBigInt;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sBigIntPrototype, P);
  F := InstallConstructor(Global, 'BigInt', BigIntConstructor, 1, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sBigIntFunction, F);
  InstallFunction(F, 'asUintN', BigIntAsUintN_, 2);
  InstallFunction(F, 'asIntN', BigIntAsIntN_, 2);
  InstallFunction(P, 'toLocaleString', BigIntToLocaleString, 0);
  InstallFunction(P, 'toString', BigIntProtoToString, 0);
  InstallFunction(P, 'valueOf', BigIntValueOf, 0);
  InstallToStringTag(P, 'BigInt');
end;

end.
