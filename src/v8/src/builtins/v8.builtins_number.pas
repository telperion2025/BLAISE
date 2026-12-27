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

{ the prototype of Number is itself a Number with 0 in it, that of Boolean one with false }
function NewWrapperPrototype(Value: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(NewMap(TInstanceType.JS_PRIMITIVE_WRAPPER, SizeOf(TJSPrimitiveWrapper), 4,
    Native(TNativeSlot.sObjectPrototype)));
  PJSPrimitiveWrapper(At(Result)).Value := Value;
end;

{ the simple value in an object like new Number(1). A simple value stays, and any other object gives a hole }
function Unwrap(V: TTagged): TTagged;
begin
  if HasType(V, TInstanceType.JS_PRIMITIVE_WRAPPER) then
    Exit(PJSPrimitiveWrapper(At(V)).Value);
  if IsReceiver(V) then
    Exit(TheHoleValue);
  Result := V;
end;

{ a method was called on something of another kind }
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
  { Number('1') is a number, new Number('1') an object around one }
  if not A.IsConstructCall then
    Exit(Value);
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  PJSPrimitiveWrapper(At(Result)).Value := Value;
end;

{ Number.isFinite(x) converts nothing: a text is not finite }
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

{ Number.isInteger(x). 1.0 is one too }
function NumberIsInteger(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsWhole(A[0]));
end;

{ Number.isNaN(x). A small number is none, and need not be looked at }
function NumberIsNaN(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsHeapNumber(A[0]) and IsNaN(NumberValue(A[0])));
end;

{ up to here each whole number is different from the next one }
function NumberIsSafeInteger(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsWhole(A[0]) and (Abs(NumberValue(A[0])) <= kMaxSafeInteger));
end;

{ Number.parseFloat(text) }
function NumberParseFloat(const A: TArguments): TTagged;
begin
  if IsSmi(A[0]) then
    Exit(A[0]);
  Result := NewNumber(ParseFloat(ToString(A[0])));
end;

{ Number.parseInt(text, radix) }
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

{ toExponential(digits), like 1.5e+3 }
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

{ toFixed(digits), like 1500.00 }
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

{ toPrecision(digits), with so many digits in all }
function NumberToPrecision(const A: TArguments): TTagged;
var
  Value: TTagged;
  Digits: Double;
  IsRight: Boolean;
begin
  Value := ThisNumber(A, 'Number.prototype.toPrecision');
  { without digits it is the same as toString }
  if A[0] = UndefinedValue then
    Exit(NumberToString(Value));
  IsRight := FormatRange(A[0], 1, Digits);
  { NaN and the infinities are never refused, whatever the digits are }
  Result := SpecialText(NumberValue(Value));
  if Result <> 0 then
    Exit;
  if not IsRight then
    ThrowRangeError(TMessageTemplate.kToPrecisionFormatRange);
  Result := DoubleToPrecision(NumberValue(Value), Trunc(Digits));
end;

{ the base for the digits }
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

{ toString(radix) }
function NumberProtoToString(const A: TArguments): TTagged;
var
  Value: TTagged;
  Radix: LongInt;
begin
  Value := ThisNumber(A, 'Number.prototype.toString');
  Radix := RadixOf(A[0]);
  { 10 has a way of its own, which gives the shortest text that is still exact }
  if Radix = 10 then
    Exit(NumberToString(Value));
  Result := SpecialText(NumberValue(Value));
  if Result = 0 then
    Result := NumberToRadixString(NumberValue(Value), Radix);
end;

{ valueOf() }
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
  { NaN has a name and no digits }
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
  { now the parts are written: the sign, the digits before the point in groups of three, and the rest }
  First := 0;
  if (Value < 0) or IsMinusZero(Value) then
    B.AddChar(Ord('-'));
  AddGroups(B, C, First, Point);
  B.AddPart(Text, Point, Last);
  Result := B.Finish;
end;

{ makes Number, and the constants of the global object }
procedure InstallNumber;
var
  F, P: TTagged;
begin
  P := NewWrapperPrototype(Smi(0));
  SetNative(TNativeSlot.sNumberPrototype, P);
  { the class and what it can do itself }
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
  { the constants }
  InstallConstant(F, 'MAX_VALUE', NewNumber(1.7976931348623157e308));
  InstallConstant(F, 'MIN_VALUE', NewNumber(4.9406564584124654e-324));
  InstallConstant(F, 'NaN', NaNValue);
  InstallConstant(F, 'NEGATIVE_INFINITY', MinusInfinityValue);
  InstallConstant(F, 'POSITIVE_INFINITY', InfinityValue);
  InstallConstant(F, 'MAX_SAFE_INTEGER', NewNumber(kMaxSafeInteger));
  InstallConstant(F, 'MIN_SAFE_INTEGER', NewNumber(-kMaxSafeInteger));
  InstallConstant(F, 'EPSILON', NewNumber(2.220446049250313e-16));
  { these three are properties of the global object, and no words of the language }
  InstallConstant(Global, 'Infinity', InfinityValue);
  InstallConstant(Global, 'NaN', NaNValue);
  InstallConstant(Global, 'undefined', UndefinedValue);

  { what a number can do }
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

{ isNaN('x') is true, Number.isNaN('x') is false }
function GlobalIsNaN(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsNaN(ToNumberValue(A[0])));
end;

{ the two old functions of the global object }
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

{ the value of a method of Boolean, or an error }
function ThisBoolean(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsBoolean(Result) then
    ThrowNotGeneric(Method, 'Boolean');
end;

{ toString() of true and false }
function BooleanToString(const A: TArguments): TTagged;
begin
  Result := ToString(ThisBoolean(A, 'Boolean.prototype.toString'));
end;

{ valueOf() of true and false }
function BooleanValueOf(const A: TArguments): TTagged;
begin
  Result := ThisBoolean(A, 'Boolean.prototype.valueOf');
end;

{ makes Boolean }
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
  { how many bits are kept }
  Bits := ToIndex(A[0], TMessageTemplate.kInvalidIndex);
  Result := BigIntAsUintN(Trunc(Bits), ToBigInt(A[1]));
end;

{ BigInt.asIntN(bits, value): the highest of the bits is the sign }
function BigIntAsIntN_(const A: TArguments): TTagged;
var
  Bits: Double;
begin
  Bits := ToIndex(A[0], TMessageTemplate.kInvalidIndex);
  Result := BigIntAsIntN(Trunc(Bits), ToBigInt(A[1]));
end;

{ the value of a method of BigInt, or an error }
function ThisBigInt(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsBigInt(Result) then
    ThrowNotGeneric(Method, 'BigInt');
end;

{ toString(radix) of a BigInt }
function BigIntProtoToString(const A: TArguments): TTagged;
begin
  Result := ThisBigInt(A, 'BigInt.prototype.toString');
  Result := BigIntToString(Result, RadixOf(A[0]));
end;

{ toLocaleString() of a BigInt, with a comma after each three digits }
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
  { the sign belongs to no group }
  if CharAt(C, 0) = Ord('-') then
  begin
    First := 1;
    B.AddChar(Ord('-'));
  end;
  AddGroups(B, C, First, C.Length);
  Result := B.Finish;
end;

{ valueOf() of a BigInt }
function BigIntValueOf(const A: TArguments): TTagged;
begin
  Result := ThisBigInt(A, 'BigInt.prototype.valueOf');
end;

{ makes BigInt }
procedure InstallBigInt;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sBigIntPrototype, P);
  F := InstallConstructor(Global, 'BigInt', BigIntConstructor, 1, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sBigIntFunction, F);
  { the class has no constants, only two functions }
  InstallFunction(F, 'asUintN', BigIntAsUintN_, 2);
  InstallFunction(F, 'asIntN', BigIntAsIntN_, 2);
  InstallFunction(P, 'toLocaleString', BigIntToLocaleString, 0);
  InstallFunction(P, 'toString', BigIntProtoToString, 0);
  InstallFunction(P, 'valueOf', BigIntValueOf, 0);
  InstallToStringTag(P, 'BigInt');
end;

end.
