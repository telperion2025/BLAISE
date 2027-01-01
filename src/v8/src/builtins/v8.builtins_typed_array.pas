{ v8.builtins_typed_array - Uint8Array and the other eleven, and what they have in common. After Chromium 150's
  v8/src/builtins/typed-array*.tq, builtins-typed-array.cc and builtins-typed-array-gen.cc, and
    v8/src/objects/elements.cc.
  Copyright 2017 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.
  What is different here: every array has its numbers in an ArrayBuffer from the beginning, where V8 keeps a few of them
  in the object. Sorting without a function goes by the bytes of the numbers. The texts of base 64 are read as the
  standard describes it, not with simdutf: so setFromBase64 does not look at what comes behind the last byte that fits,
  where V8 sometimes does. }
unit v8.builtins_typed_array;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.elements_kind, v8.objects;

{ %TypedArray%, and then those that scripts find }
procedure InstallTypedArrays;
procedure InstallFloat16Array;

{ throws if it is none, or if its buffer is not there any more, or too short. How many elements it has }
function ValidateTypedArray(V: TTagged; Method: PAnsiChar): LongWord;
{ of the current context, with zeros }
function NewUint8Array(Length: LongInt): TTagged;
{ A typed array of the current context that shows Length elements of Buffer from the byte Offset on. They are there. }
function NewTypedArrayOn(Kind: TElementsKind; Buffer: TTagged; Offset, Length: LongInt): TTagged;
{ -1 if it is not from 0 to 2 ** 53 - 1 }
function TryIndex(V: TTagged): Double;

implementation

uses
  v8.builtins, v8.builtins_array, v8.contexts, v8.execution, v8.dictionary, v8.install, v8.isolate,
  v8.iterator, v8.js_array_buffer, v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.bigint,
  v8.roots, v8.string_;

const
  kNames: array[TElementsKind.UINT8_ELEMENTS..TElementsKind.FLOAT16_ELEMENTS] of PAnsiChar = ('Uint8Array',
    'Int8Array', 'Uint16Array', 'Int16Array', 'Uint32Array', 'Int32Array', 'BigUint64Array', 'BigInt64Array',
    'Uint8ClampedArray', 'Float32Array', 'Float64Array', 'Float16Array');
  { bytes. V8 refuses more at once }
  kMaximumLength = 34359738368.0;

function Min(A, B: LongInt): LongInt; inline;
begin
  Result := A;
  if B < A then
    Result := B;
end;

function Max(A, B: LongInt): LongInt; inline;
begin
  Result := A;
  if B > A then
    Result := B;
end;

{ A typed array only says how a part of an ArrayBuffer is to be read. The bytes are in the buffer, and several can share
  one. }
function View(V: TTagged): PJSTypedArray; inline;
begin
  Result := At(V);
end;

procedure CheckTypedArray(V: TTagged);
begin
  if not HasType(V, TInstanceType.JS_TYPED_ARRAY) then
    ThrowTypeError(TMessageTemplate.kNotTypedArray);
end;

procedure CheckThis(V: TTagged; Method: PAnsiChar);
begin
  if not HasType(V, TInstanceType.JS_TYPED_ARRAY) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
end;

{ Its buffer may have been given away with postMessage(), or have become too small. Then it has no elements any more.
  The result is how many it has. }
function ValidateTypedArray(V: TTagged; Method: PAnsiChar): LongWord;
begin
  CheckTypedArray(V);
  if IsOutOfBounds(V) then
    ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(Method));
  Result := TypedArrayLength(V);
end;

{ the same with another message }
function ValidateThis(V: TTagged; Method: PAnsiChar): LongWord;
begin
  CheckThis(V, Method);
  Result := ValidateTypedArray(V, Method);
end;

{ -1 if it cannot be an index. }
function TryIndex(V: TTagged): Double;
begin
  Result := ToInteger(V);
  if (Result < 0) or (Result > kMaxSafeInteger) then
    Result := -1;
end;

function ElementAt(V: TTagged; Index: LongWord): TTagged; inline;
begin
  if Index < TypedArrayLength(V) then
    Result := TypedArrayGet(V, Index)
  else
    Result := UndefinedValue;
end;

{ --- new ones --- }

{ The one of the page itself, and not one that a script has put into its place. }
function DefaultConstructor(V: TTagged): TTagged;
begin
  Result := Native(TNativeSlot(Ord(TNativeSlot.sUint8Array) + Ord(KindOf(V)) - Ord(TElementsKind.UINT8_ELEMENTS)));
end;

{ Length is undefined for one that follows its buffer }
function NewView(Map, Buffer: TTagged; Offset, ByteLength: Double; Length: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(Map);
  View(Result).Buffer := Buffer;
  View(Result).ByteOffset := NewNumber(Offset);
  View(Result).ByteLength := NewNumber(ByteLength);
  View(Result).Length := Length;
end;

{ Everything in it is 0. }
function NewWithLength(Map: TTagged; Length: Double; Shown: TTagged): TTagged;
var
  Size: Double;
begin
  Size := Length * ElementSize(PMap(At(Map)).ElementsKind);
  if Size > kMaximumLength then
    ThrowRangeError(TMessageTemplate.kInvalidTypedArrayLength, Shown);
  Result := NewView(Map, NewPlainArrayBuffer(Size), 0, Size, NewNumber(Length));
end;

function NewWithLengthOf(Map: TTagged; Length: Double): TTagged; inline;
begin
  Result := NewWithLength(Map, Length, NewNumber(Length));
end;

function NewOfSameType(V: TTagged; Length: LongWord): TTagged;
begin
  Result := NewWithLengthOf(InitialMap(DefaultConstructor(V)), Length);
end;

{ Numbers and BigInts cannot be turned into each other without being asked to. }
procedure CheckSameContent(A, B: TElementsKind);
begin
  if IsBigIntKind(A) <> IsBigIntKind(B) then
    ThrowTypeError(TMessageTemplate.kBigIntMixedTypes);
end;

{  }
procedure CopyFromTypedArray(Target, Source: TTagged; Count, Offset: LongWord);
var
  From, To_: PByte;
  Bytes: PtrUInt;
  Kind, TargetKind: TElementsKind;
  Copy_: TTagged;
begin
  if Count = 0 then
    Exit;
  Kind := KindOf(Source);
  TargetKind := KindOf(Target);
  From := TypedArrayData(Source);
  To_ := TypedArrayData(Target) + PtrUInt(Offset) * ElementSize(TargetKind);
  Bytes := PtrUInt(Count) * ElementSize(Kind);
  { Move copes with parts that overlap. }
  if Kind = TargetKind then
  begin
    Move(From^, To_^, Bytes);
    Exit;
  end;
  if (To_ < From + Bytes) and (From < To_ + PtrUInt(Count) * ElementSize(TargetKind)) then
  begin
    { its numbers are read before anything is written }
    Copy_ := NewPlainArrayBuffer(Bytes);
    Move(From^, BufferData(Copy_)^, Bytes);
    From := BufferData(Copy_);
  end;
  CopyNumbers(From, Kind, To_, TargetKind, Count);
end;

{  }
procedure CopyFromObject(Target, Source: TTagged; Count, Offset: LongWord);
var
  I: LongWord;
begin
  if Count = 0 then
    Exit;
  if (TypeOf(Source) = TInstanceType.JS_TYPED_ARRAY) and not IsDetached(View(Source).Buffer) then
  begin
    CheckSameContent(KindOf(Source), KindOf(Target));
    if (Count <= TypedArrayLength(Source)) and (Offset + QWord(Count) <= TypedArrayLength(Target)) then
    begin
      CopyFromTypedArray(Target, Source, Count, Offset);
      Exit;
    end;
  end;
  for I := 0 to Count - 1 do
    { A getter may make the target smaller on the way; TypedArraySet does nothing then. }
    TypedArraySet(Target, Offset + I, GetElement(Source, I));
end;

procedure CopyFromList(Target, List: TTagged; Count: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    TypedArraySet(Target, I, FixedArray(List).Items[I]);
end;

{ --- constructors --- }

procedure ThrowInvalidAlignment(Kind: TElementsKind; What: PAnsiChar);
begin
  ThrowRangeError(TMessageTemplate.kInvalidTypedArrayAlignment, AsciiString(What), AsciiString(kNames[Kind]),
    Smi(ElementSize(Kind)));
end;

{  }
function ConstructByArrayBuffer(const A: TArguments): TTagged;
var
  Map, Buffer: TTagged;
  Kind: TElementsKind;
  Offset, Length, Size, Available: Double;
begin
  Buffer := A[0];
  Map := DerivedMap(A.Callee, A.NewTarget);
  Kind := PMap(At(Map)).ElementsKind;
  Size := ElementSize(Kind);
  Offset := TryIndex(A[1]);
  if Offset < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidOffset, A[1]);
  if Frac(Offset / Size) <> 0 then
    ThrowInvalidAlignment(Kind, 'start offset');
  Length := TryIndex(A[2]);
  if Length < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidTypedArrayLength, A[2]);
  if IsDetached(Buffer) then
    ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, AsciiString('Construct'));
  Available := BufferLength(Buffer);
  { Without a length it goes to the end of the buffer. If the buffer can grow, so does the array. }
  if A[2] = UndefinedValue then
  begin
    if not IsResizable(Buffer) and (Frac(Available / Size) <> 0) then
      ThrowInvalidAlignment(Kind, 'byte length');
    if Available < Offset then
      ThrowRangeError(TMessageTemplate.kInvalidOffset, A[1]);
    if IsResizable(Buffer) then
      Exit(NewView(Map, Buffer, Offset, 0, UndefinedValue));
    Length := (Available - Offset) / Size;
  end
  else if Offset + Length * Size > Available then
    ThrowRangeError(TMessageTemplate.kInvalidTypedArrayLength, A[2]);
  Result := NewView(Map, Buffer, Offset, Length * Size, NewNumber(Length));
end;

{ There are four ways: a length, a buffer, another typed array, and anything else with elements. }
function TypedArrayConstructor(const A: TArguments): TTagged;
var
  Method, List: TTagged;
  Length: Double;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, FunctionName(A.Callee));
  if not IsReceiver(A[0]) then
  begin
    Length := TryIndex(A[0]);
    if Length < 0 then
      ThrowRangeError(TMessageTemplate.kInvalidTypedArrayLength, A[0]);
    Exit(NewWithLength(DerivedMap(A.Callee, A.NewTarget), Length, A[0]));
  end;
  case TypeOf(A[0]) of
    TInstanceType.JS_ARRAY_BUFFER, TInstanceType.JS_SHARED_ARRAY_BUFFER:
      Exit(ConstructByArrayBuffer(A));
    TInstanceType.JS_TYPED_ARRAY:
      begin
        Length := TypedArrayLength(A[0]);
        Result := NewWithLengthOf(DerivedMap(A.Callee, A.NewTarget), Length);
        if IsOutOfBounds(A[0]) then
          ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString('Construct'));
        CheckSameContent(KindOf(A[0]), KindOf(Result));
        CopyFromObject(Result, A[0], Trunc(Length), 0);
        Exit;
      end;
  end;
  Method := GetProperty(A[0], Sym[yIterator]);
  if not IsNullOrUndefined(Method) then
  begin
    if not IsCallable(Method) then
      ThrowTypeError(TMessageTemplate.kFirstArgumentIteratorSymbolNonCallable,
        AsciiString('TypedArray''s constructor'));
    List := IterableToList(A[0], Method);
    Result := NewWithLengthOf(DerivedMap(A.Callee, A.NewTarget), FixedArray(List).Length);
    CopyFromList(Result, List, FixedArray(List).Length);
    Exit;
  end;
  Length := LengthOfArrayLike(A[0]);
  Result := NewWithLengthOf(DerivedMap(A.Callee, A.NewTarget), Length);
  CopyFromObject(Result, A[0], Trunc(Length), 0);
end;

{ %TypedArray% is only there for others to descend from it. }
function AbstractConstructor(const A: TArguments): TTagged;
begin
  Result := 0;
  ThrowTypeError(TMessageTemplate.kConstructAbstractClass, AsciiString('TypedArray'));
end;

procedure CheckLongEnough(V: TTagged; Length: Double);
begin
  if TypedArrayLength(V) < Length then
    ThrowTypeError(TMessageTemplate.kTypedArrayTooShort);
end;

{ with a function that somebody gave us }
function CreateByLength(Constructor_: TTagged; Length: Double; Method: PAnsiChar): TTagged;
begin
  Result := Construct(Constructor_, [NewNumber(Length)]);
  ValidateThis(Result, Method);
  CheckLongEnough(Result, Length);
end;

{ A class that descends from a typed array gets one of its own kind from slice() and map(). }
function SpeciesCreate(V: TTagged; Length: LongWord; Method: PAnsiChar): TTagged;
begin
  Result := Construct(SpeciesConstructor(V, DefaultConstructor(V)), [NewNumber(Length)]);
  CheckThis(Result, Method);
  if IsDetached(View(Result).Buffer) then
    ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(Method));
  CheckLongEnough(Result, Length);
end;

{ --- of the constructor --- }

procedure CheckConstructor(V: TTagged);
begin
  if not IsConstructor(V) then
    ThrowTypeError(TMessageTemplate.kNotConstructor, V);
end;

{  }
function TypedArrayFrom(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.from';
var
  Method, List, Source, Value: TTagged;
  Length: Double;
  I: LongWord;
begin
  CheckConstructor(A.Receiver);
  if A[1] <> UndefinedValue then
    CheckCallable(A[1]);
  List := 0;
  Source := 0;
  if IsNullOrUndefined(A[0]) then
    ThrowNotIterable(A[0]);
  Method := GetV(A[0], KeyOfName(Sym[yIterator]));
  if not IsNullOrUndefined(Method) then
  begin
    if not IsCallable(Method) then
      ThrowTypeError(TMessageTemplate.kFirstArgumentIteratorSymbolNonCallable, AsciiString(kMethod));
    List := IterableToList(A[0], Method);
    Length := FixedArray(List).Length;
  end
  else
  begin
    Source := ToObject(A[0]);
    Length := LengthOfArrayLike(Source);
  end;
  Result := CreateByLength(A.Receiver, Length, kMethod);
  if A[1] = UndefinedValue then
  begin
    if List <> 0 then
      CopyFromList(Result, List, Trunc(Length))
    else
      CopyFromObject(Result, Source, Trunc(Length), 0);
    Exit;
  end;
  { With a function that changes each value on its way. }
  I := 0;
  while I < Length do
  begin
    if List <> 0 then
      Value := FixedArray(List).Items[I]
    else
      Value := GetElement(Source, I);
    TypedArraySet(Result, I, Call(A[1], A[2], Value, NewNumberFromInt(I)));
    Inc(I);
  end;
end;

function TypedArrayOf(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  CheckConstructor(A.Receiver);
  Result := CreateByLength(A.Receiver, A.Count, '%TypedArray%.of');
  for I := 0 to A.Count - 1 do
    TypedArraySet(Result, I, A[I]);
end;

{ --- the prototype: what it is --- }

function TypedArrayBuffer(const A: TArguments): TTagged;
begin
  CheckThis(A.Receiver, 'get %TypedArray%.prototype.buffer');
  Result := View(A.Receiver).Buffer;
end;

function TypedArrayByteLength(const A: TArguments): TTagged;
begin
  CheckThis(A.Receiver, 'get TypedArray.prototype.byteLength');
  Result := NewNumber(Double(TypedArrayLength(A.Receiver)) * ElementSize(KindOf(A.Receiver)));
end;

function TypedArrayByteOffset(const A: TArguments): TTagged;
begin
  CheckThis(A.Receiver, 'get TypedArray.prototype.byteOffset');
  if IsOutOfBounds(A.Receiver) then
    Result := Smi(0)
  else
    Result := View(A.Receiver).ByteOffset;
end;

function TypedArrayGetLength(const A: TArguments): TTagged;
begin
  CheckThis(A.Receiver, 'get TypedArray.prototype.length');
  Result := NewNumberFromInt(TypedArrayLength(A.Receiver));
end;

function TypedArrayToStringTag(const A: TArguments): TTagged;
begin
  if HasType(A.Receiver, TInstanceType.JS_TYPED_ARRAY) then
    Result := InternalizeAscii(kNames[KindOf(A.Receiver)])
  else
    Result := UndefinedValue;
end;

{ --- the prototype: iterators --- }

function TypedArrayEntries(const A: TArguments): TTagged;
begin
  ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.entries');
  Result := NewArrayIterator(A.Receiver, kIterateEntries);
end;

function TypedArrayKeys(const A: TArguments): TTagged;
begin
  CheckTypedArray(A.Receiver);
  if IsOutOfBounds(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, AsciiString('%TypedArray%.prototype.keys'));
  Result := NewArrayIterator(A.Receiver, kIterateKeys);
end;

function TypedArrayValues(const A: TArguments): TTagged;
begin
  ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.values');
  Result := NewArrayIterator(A.Receiver, kIterateValues);
end;

{ --- the prototype: single elements --- }

function TypedArrayAt(const A: TArguments): TTagged;
var
  Length: LongWord;
  K: Double;
begin
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.at');
  K := ToInteger(A[0]);
  if K < 0 then
    K := K + Length;
  if (K < 0) or (K >= Length) then
    Exit(UndefinedValue);
  Result := ElementAt(A.Receiver, Trunc(K));
end;

{  }
function TypedArrayWith(const A: TArguments): TTagged;
var
  Length, Current, K: LongWord;
  Index: Double;
  Value: TTagged;
begin
  Length := ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.with');
  Index := ToInteger(A[0]);
  if Index < 0 then
    Index := Index + Length;
  Value := ToElement(A[1], KindOf(A.Receiver));
  Current := TypedArrayLength(A.Receiver);
  if (Index < 0) or (Index >= Current) then
    ThrowRangeError(TMessageTemplate.kInvalidTypedArrayIndex);
  Result := NewOfSameType(A.Receiver, Length);
  if Current > Length then
    Current := Length;
  CopyFromTypedArray(Result, A.Receiver, Current, 0);
  if Index < Length then
    TypedArraySet(Result, Trunc(Index), Value);
  { The conversion of the value may have made the array shorter, and what is missing is undefined by now. }
  for K := Current + 1 to Length do
    TypedArraySet(Result, K - 1, UndefinedValue);
end;

{ --- the prototype: what changes it --- }

{ counted from the end if it is below 0 }
function Relative(V: TTagged; Minimum, Length: LongInt): LongInt;
var
  Value: Double;
begin
  Value := ToInteger(V);
  if Value < 0 then
  begin
    Value := Value + Length;
    if Value < Minimum then
      Value := Minimum;
  end
  else if Value > Length then
    Value := Length;
  Result := Trunc(Value);
end;

{ after functions of scripts ran }
procedure CheckStillThere(V: TTagged; Method: PAnsiChar);
begin
  if IsDetached(View(V).Buffer) then
    ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, AsciiString(Method));
  if IsOutOfBounds(V) then
    ThrowTypeError(TMessageTemplate.kTypedArrayOOBErrorOperation, AsciiString(Method));
end;

function TypedArrayCopyWithin(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.copyWithin';
var
  Length, Current, To_, From, Final, Count, Size: LongInt;
  Data: PByte;
begin
  Length := ValidateTypedArray(A.Receiver, kMethod);
  Result := A.Receiver;
  To_ := Relative(A[0], 0, Length);
  From := Relative(A[1], 0, Length);
  Final := Length;
  if A[2] <> UndefinedValue then
    Final := Relative(A[2], 0, Length);
  Count := Min(Final - From, Length - To_);
  if Count <= 0 then
    Exit;
  CheckStillThere(A.Receiver, kMethod);
  Current := TypedArrayLength(A.Receiver);
  if Current < Length then
    Count := Min(Min(Final, Current) - From, Current - To_);
  if Count <= 0 then
    Exit;
  Size := ElementSize(KindOf(A.Receiver));
  Data := TypedArrayData(A.Receiver);
  Move(Data[PtrUInt(From) * Size], Data[PtrUInt(To_) * Size], PtrUInt(Count) * Size);
end;

{  }
function TypedArrayFill(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.fill';
var
  Length, Start, Stop, Size: LongInt;
  Value: TTagged;
  Kind: TElementsKind;
  First, Next, Last: PByte;
begin
  Length := ValidateTypedArray(A.Receiver, kMethod);
  Result := A.Receiver;
  Kind := KindOf(A.Receiver);
  Value := ToElement(A[0], Kind);
  Start := Relative(A[1], 0, Length);
  Stop := Length;
  if A[2] <> UndefinedValue then
    Stop := Relative(A[2], 0, Length);
  CheckStillThere(A.Receiver, kMethod);
  Stop := Min(Stop, TypedArrayLength(A.Receiver));
  if Stop <= Start then
    Exit;
  Size := ElementSize(Kind);
  First := TypedArrayData(A.Receiver) + PtrUInt(Start) * Size;
  Last := TypedArrayData(A.Receiver) + PtrUInt(Stop) * Size;
  { The value is turned into bytes once, and then only bytes are copied. }
  StoreNumber(First, Kind, Value);
  if Size = 1 then
  begin
    FillChar(First^, Last - First, First^);
    Exit;
  end;
  Next := First + Size;
  while Next < Last do
  begin
    Move(First^, Next^, Size);
    Inc(Next, Size);
  end;
end;

procedure ReverseElements(V: TTagged);
var
  First, Last: PByte;
  Size: LongInt;
  Length: LongWord;
  Kept: array[0..7] of Byte;
begin
  Length := TypedArrayLength(V);
  if Length < 2 then
    Exit;
  Size := ElementSize(KindOf(V));
  First := TypedArrayData(V);
  Last := First + PtrUInt(Length - 1) * Size;
  while First < Last do
  begin
    Move(First^, Kept, Size);
    Move(Last^, First^, Size);
    Move(Kept, Last^, Size);
    Inc(First, Size);
    Dec(Last, Size);
  end;
end;

function TypedArrayReverse(const A: TArguments): TTagged;
begin
  ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.reverse');
  ReverseElements(A.Receiver);
  Result := A.Receiver;
end;

function TypedArrayToReversed(const A: TArguments): TTagged;
var
  Length: LongWord;
begin
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.toReversed');
  Result := NewOfSameType(A.Receiver, Length);
  CopyFromTypedArray(Result, A.Receiver, Length, 0);
  ReverseElements(Result);
end;

function TypedArraySet_(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.set';
var
  Offset, Length: Double;
  Room, Count: LongWord;
  Source: TTagged;
begin
  CheckTypedArray(A.Receiver);
  Offset := ToInteger(A[1]);
  if Offset < 0 then
    ThrowRangeError(TMessageTemplate.kTypedArraySetOffsetOutOfBounds);
  Room := ValidateTypedArray(A.Receiver, kMethod);
  Result := UndefinedValue;
  if HasType(A[0], TInstanceType.JS_TYPED_ARRAY) then
  begin
    Count := ValidateTypedArray(A[0], kMethod);
    if Offset + Count > Room then
      ThrowRangeError(TMessageTemplate.kTypedArraySetOffsetOutOfBounds);
    CheckSameContent(KindOf(A[0]), KindOf(A.Receiver));
    CopyFromTypedArray(A.Receiver, A[0], Count, Trunc(Offset));
    Exit;
  end;
  Source := ToObject(A[0]);
  Length := LengthOfArrayLike(Source);
  if Offset + Length > Room then
    ThrowRangeError(TMessageTemplate.kTypedArraySetOffsetOutOfBounds);
  CopyFromObject(A.Receiver, Source, Trunc(Length), Trunc(Offset));
end;

{ --- the prototype: parts --- }

{ A copy of a part. }
function TypedArraySlice(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.slice';
var
  Length, Start, Stop: LongInt;
  Source: PByte;
begin
  Length := ValidateThis(A.Receiver, kMethod);
  Start := 0;
  if A[0] <> UndefinedValue then
    Start := Relative(A[0], 0, Length);
  Stop := Length;
  if A[1] <> UndefinedValue then
    Stop := Relative(A[1], 0, Length);
  Result := SpeciesCreate(A.Receiver, Max(Stop - Start, 0), kMethod);
  if Stop <= Start then
    Exit;
  if IsOutOfBounds(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(kMethod));
  Length := TypedArrayLength(A.Receiver);
  if Start >= Length then
    Exit;
  Stop := Min(Stop, Length);
  CheckSameContent(KindOf(A.Receiver), KindOf(Result));
  Source := TypedArrayData(A.Receiver) + PtrUInt(Start) * ElementSize(KindOf(A.Receiver));
  CopyNumbers(Source, KindOf(A.Receiver), TypedArrayData(Result), KindOf(Result), Stop - Start);
end;

{ Another view of the same bytes: a change in one is seen in the other. }
function TypedArraySubarray(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.subarray';
var
  Buffer, NewLength, F: TTagged;
  Length, Start, Stop: LongInt;
  Offset: Double;
begin
  CheckThis(A.Receiver, kMethod);
  Buffer := View(A.Receiver).Buffer;
  Length := TypedArrayLength(A.Receiver);
  Start := 0;
  if A[0] <> UndefinedValue then
    Start := Relative(A[0], 0, Length);
  NewLength := UndefinedValue;
  if (View(A.Receiver).Length <> UndefinedValue) or (A[1] <> UndefinedValue) then
  begin
    Stop := Length;
    if A[1] <> UndefinedValue then
      Stop := Relative(A[1], 0, Length);
    NewLength := Smi(Max(Stop - Start, 0));
  end;
  Offset := NumberValue(View(A.Receiver).ByteOffset) + Double(Start) * ElementSize(KindOf(A.Receiver));
  F := SpeciesConstructor(A.Receiver, DefaultConstructor(A.Receiver));
  if NewLength = UndefinedValue then
    Result := Construct(F, [Buffer, NewNumber(Offset)])
  else
    Result := Construct(F, [Buffer, NewNumber(Offset), NewLength]);
  CheckThis(Result, kMethod);
  if IsDetached(View(Result).Buffer) then
    ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(kMethod));
end;

{ --- the prototype: looking for a value --- }

{ whether an array of that kind may have it. For BIGINT these are its bits }
function IsSearchable(Value: TTagged; Kind: TElementsKind; out Number: Double; out Bits: QWord): Boolean;
var
  Signed: Int64;
begin
  Number := 0;
  Bits := 0;
  if not IsBigIntKind(Kind) then
  begin
    Result := IsNumber(Value);
    if Result then
      Number := NumberValue(Value);
    Exit;
  end;
  if not HasType(Value, TInstanceType.BIGINT) then
    Exit(False);
  if Kind = TElementsKind.BIGUINT64_ELEMENTS then
  begin
    Bits := BigIntAsUInt64(Value, Result);
    Exit;
  end;
  Signed := BigIntAsInt64(Value, Result);
  Bits := QWord(Signed);
end;

{ includes() finds NaN, and indexOf() does not. That is the only difference between them. }
function FindValue(V, Value: TTagged; Start, Stop, Step: LongInt; FindsNaN: Boolean): LongInt;
var
  Kind: TElementsKind;
  Number, Other: Double;
  Bits: QWord;
  Data: PByte;
  Size: LongInt;
begin
  Kind := KindOf(V);
  Result := Start;
  if IsSearchable(Value, Kind, Number, Bits) then
  begin
    Size := ElementSize(Kind);
    Data := TypedArrayData(V);
    if IsNaN(Number) and not FindsNaN then
      Exit(-1);
    while Result <> Stop do
    begin
      if IsBigIntKind(Kind) then
      begin
        if unaligned(PQWord(Data + PtrUInt(Result) * Size)^) = Bits then
          Exit;
      end
      else
      begin
        Other := LoadDouble(Data + PtrUInt(Result) * Size, Kind);
        if (Other = Number) or (FindsNaN and IsNaN(Number) and IsNaN(Other)) then
          Exit;
      end;
      Inc(Result, Step);
    end;
  end;
  Result := -1;
end;

function TypedArrayIncludes(const A: TArguments): TTagged;
var
  Length, Index, Current: LongInt;
begin
  Length := ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.includes');
  Result := FalseValue;
  if (A.Count = 0) or (Length = 0) then
    Exit;
  Index := Relative(A[1], 0, Length);
  Current := TypedArrayLength(A.Receiver);
  if Current < Length then
  begin
    { those that are gone are undefined }
    if (A[0] = UndefinedValue) and (Length > Index) then
      Exit(TrueValue);
    Length := Current;
  end;
  if Index < Length then
    Result := ToBoolean_(FindValue(A.Receiver, A[0], Index, Length, 1, True) >= 0);
end;

function TypedArrayIndexOf(const A: TArguments): TTagged;
var
  Length, Index: LongInt;
begin
  Length := ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.indexOf');
  Result := Smi(-1);
  if Length = 0 then
    Exit;
  Index := Relative(A[1], 0, Length);
  Length := Min(Length, TypedArrayLength(A.Receiver));
  if Index < Length then
    Result := Smi(FindValue(A.Receiver, A[0], Index, Length, 1, False));
end;

function TypedArrayLastIndexOf(const A: TArguments): TTagged;
var
  Length, Index: LongInt;
begin
  Length := ValidateTypedArray(A.Receiver, '%TypedArray%.prototype.lastIndexOf');
  Result := Smi(-1);
  if Length = 0 then
    Exit;
  Index := Length - 1;
  if A.Count > 1 then
    Index := Min(Relative(A[1], -1, Length), Index);
  Index := Min(Index, LongInt(TypedArrayLength(A.Receiver)) - 1);
  if Index >= 0 then
    Result := Smi(FindValue(A.Receiver, A[0], Index, -1, -1, False));
end;

{ --- the prototype: what calls a function for each --- }

type
  TVisit = (kForEach, kEvery, kSome, kFilter, kMap);

{  }
function Visit(const A: TArguments; Kind: TVisit; Method: PAnsiChar): TTagged;
var
  V, Value, R, Kept: TTagged;
  Length, K: LongWord;
begin
  V := A.Receiver;
  Length := ValidateTypedArray(V, Method);
  if Kind <> TVisit.kMap then
    CheckCallable(A[0])
  else if not IsCallable(A[0]) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, A[0]);
  Kept := 0;
  case Kind of
    TVisit.kForEach: Result := UndefinedValue;
    TVisit.kEvery: Result := TrueValue;
    TVisit.kSome: Result := FalseValue;
    TVisit.kMap: Result := SpeciesCreate(V, Length, Method);
  else
    Kept := NewArray([]);
    Result := Kept;
  end;
  { Whatever the function does to the array, it is called as often as there were elements at first. }
  K := 0;
  while K < Length do
  begin
    Value := ElementAt(V, K);
    R := Call(A[0], A[1], Value, NewNumberFromInt(K), V);
    case Kind of
      TVisit.kForEach: ;
      TVisit.kEvery:
        if not ToBoolean(R) then
          Exit(FalseValue);
      TVisit.kSome:
        if ToBoolean(R) then
          Exit(TrueValue);
      TVisit.kFilter:
        if ToBoolean(R) then
          ArrayPush(Kept, Value);
      TVisit.kMap:
        begin
          R := ToElement(R, MapOf(Result).ElementsKind);
          { the standard says nothing here. V8 does, if both are of the same kind }
          if K < TypedArrayLength(Result) then
            TypedArraySet(Result, K, R)
          else if (MapOf(V).ElementsKind = MapOf(Result).ElementsKind) and
            (IsResizable(PJSTypedArray(At(V)).Buffer) = IsResizable(PJSTypedArray(At(Result)).Buffer)) then
            ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(Method));
        end;
    end;
    Inc(K);
  end;
  if Kind <> TVisit.kFilter then
    Exit;
  Length := ArrayLength(Kept);
  Result := SpeciesCreate(V, Length, Method);
  CopyFromObject(Result, Kept, Length, 0);
end;

function TypedArrayForEach(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kForEach, '%TypedArray%.prototype.forEach');
end;

function TypedArrayEvery(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kEvery, '%TypedArray%.prototype.every');
end;

function TypedArraySome(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kSome, '%TypedArray%.prototype.some');
end;

function TypedArrayFilter(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kFilter, '%TypedArray%.prototype.filter');
end;

function TypedArrayMap(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kMap, '%TypedArray%.prototype.map');
end;

{ All four of find, findIndex, findLast and findLastIndex. }
function Find(const A: TArguments; IsForward, WantsIndex: Boolean; Method: PAnsiChar): TTagged;
var
  Value: TTagged;
  Length, K, Index: LongWord;
begin
  Length := ValidateTypedArray(A.Receiver, Method);
  CheckCallable(A[0]);
  K := 0;
  while K < Length do
  begin
    Index := K;
    if not IsForward then
      Index := Length - 1 - K;
    Value := ElementAt(A.Receiver, Index);
    if ToBoolean(Call(A[0], A[1], Value, NewNumberFromInt(Index), A.Receiver)) then
      if WantsIndex then
        Exit(NewNumberFromInt(Index))
      else
        Exit(Value);
    Inc(K);
  end;
  if WantsIndex then
    Result := Smi(-1)
  else
    Result := UndefinedValue;
end;

function TypedArrayFind(const A: TArguments): TTagged;
begin
  Result := Find(A, True, False, '%TypedArray%.prototype.find');
end;

function TypedArrayFindIndex(const A: TArguments): TTagged;
begin
  Result := Find(A, True, True, '%TypedArray%.prototype.findIndex');
end;

function TypedArrayFindLast(const A: TArguments): TTagged;
begin
  Result := Find(A, False, False, '%TypedArray%.prototype.findLast');
end;

function TypedArrayFindLastIndex(const A: TArguments): TTagged;
begin
  Result := Find(A, False, True, '%TypedArray%.prototype.findIndexLast');
end;

{  }
function Reduce(const A: TArguments; IsForward: Boolean; Method: PAnsiChar): TTagged;
var
  Value: TTagged;
  Length, K, Index: LongWord;
begin
  Length := ValidateTypedArray(A.Receiver, Method);
  CheckCallable(A[0]);
  { The hole stands for "nothing yet": undefined would be a value that somebody can give. }
  Result := TheHoleValue;
  if A.Count > 1 then
    Result := A[1];
  K := 0;
  while K < Length do
  begin
    Index := K;
    if not IsForward then
      Index := Length - 1 - K;
    Value := ElementAt(A.Receiver, Index);
    if Result = TheHoleValue then
      Result := Value
    else
      Result := Call(A[0], UndefinedValue, Result, Value, NewNumberFromInt(Index), A.Receiver);
    Inc(K);
  end;
  if Result = TheHoleValue then
    ThrowTypeError(TMessageTemplate.kReduceNoInitial, AsciiString(Method));
end;

function TypedArrayReduce(const A: TArguments): TTagged;
const
  kMethod = '%TypedArray%.prototype.reduce';
begin
  CheckTypedArray(A.Receiver);
  if IsOutOfBounds(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, AsciiString(kMethod));
  Result := Reduce(A, True, kMethod);
end;

function TypedArrayReduceRight(const A: TArguments): TTagged;
begin
  Result := Reduce(A, False, '%TypedArray%.prototype.reduceRight');
end;

{ --- the prototype: sorting --- }

{ With such keys it is enough to sort plain numbers, and a radix sort can do that without comparing any two. }
function SortKey(Bits: QWord; Kind: TElementsKind; IsBack: Boolean): QWord;
var
  Sign, Infinite: QWord;
begin
  Sign := QWord(1) shl (ElementSize(Kind) * 8 - 1);
  case Kind of
    TElementsKind.INT8_ELEMENTS, TElementsKind.INT16_ELEMENTS, TElementsKind.INT32_ELEMENTS,
    TElementsKind.BIGINT64_ELEMENTS:
      Exit(Bits xor Sign);
    TElementsKind.FLOAT16_ELEMENTS: Infinite := $7C00;
    TElementsKind.FLOAT32_ELEMENTS: Infinite := $7F800000;
    TElementsKind.FLOAT64_ELEMENTS: Infinite := QWord($7FF0000000000000);
  else
    Exit(Bits);
  end;
  if IsBack then
  begin
    if Bits and Sign <> 0 then
      Result := Bits xor Sign
    else
      Result := Bits xor (Sign or (Sign - 1));
    Exit;
  end;
  if Bits and (Sign - 1) > Infinite then
    { the quiet one, whose highest bit below the exponent is set }
    Result := Sign or Infinite or (Infinite and (not Infinite + 1)) shr 1
  else if Bits and Sign <> 0 then
    Result := Bits xor (Sign or (Sign - 1))
  else
    Result := Bits xor Sign;
end;

{ byte by byte, the lowest first }
procedure SortNumbers(V: TTagged);
var
  Kind: TElementsKind;
  Length, I, Sum, Count: LongWord;
  Size, Pass: LongInt;
  Data: PByte;
  Keys, Others, Swapped: PQWord;
  Counts: array[0..255] of LongWord;
  Bits: QWord;
  Memory: TTagged;
begin
  Length := TypedArrayLength(V);
  if Length < 2 then
    Exit;
  Kind := KindOf(V);
  Size := ElementSize(Kind);
  Memory := NewPlainArrayBuffer(Double(Length) * 16);
  Keys := Pointer(BufferData(Memory));
  Others := Keys + Length;
  Data := TypedArrayData(V);
  for I := 0 to Length - 1 do
  begin
    Bits := 0;
    Move(Data[PtrUInt(I) * Size], Bits, Size);
    Keys[I] := SortKey(Bits, Kind, False);
  end;
  for Pass := 0 to Size - 1 do
  begin
    FillChar(Counts, SizeOf(Counts), 0);
    for I := 0 to Length - 1 do
      Inc(Counts[Byte(Keys[I] shr (Pass * 8))]);
    Sum := 0;
    for I := 0 to 255 do
    begin
      Count := Counts[I];
      Counts[I] := Sum;
      Inc(Sum, Count);
    end;
    for I := 0 to Length - 1 do
    begin
      Sum := Byte(Keys[I] shr (Pass * 8));
      Others[Counts[Sum]] := Keys[I];
      Inc(Counts[Sum]);
    end;
    Swapped := Keys;
    Keys := Others;
    Others := Swapped;
  end;
  for I := 0 to Length - 1 do
  begin
    Bits := SortKey(Keys[I], Kind, True);
    Move(Bits, Data[PtrUInt(I) * Size], Size);
  end;
end;

procedure MergeSort(Source: TTagged; From, To_: LongInt; Target, Comparator: TTagged);
var
  Middle, Left, Right, I: LongInt;
  Order: Double;
  A, B: TTagged;
begin
  Middle := From + (To_ - From) shr 1;
  if Middle - From > 1 then
    MergeSort(Target, From, Middle, Source, Comparator);
  if To_ - Middle > 1 then
    MergeSort(Target, Middle, To_, Source, Comparator);
  Left := From;
  Right := Middle;
  for I := From to To_ - 1 do
  begin
    A := 0;
    if Left < Middle then
    begin
      A := FixedArray(Source).Items[Left];
      Order := 0;
      if Right < To_ then
      begin
        B := FixedArray(Source).Items[Right];
        Order := ToNumberValue(Call(Comparator, UndefinedValue, A, B));
        if Order > 0 then
          A := 0;
      end;
      { NaN counts as 0 }
      if not (Order > 0) then
      begin
        FixedArray(Target).Items[I] := A;
        Inc(Left);
        Continue;
      end;
    end;
    FixedArray(Target).Items[I] := FixedArray(Source).Items[Right];
    Inc(Right);
  end;
end;

procedure Sort(V: TTagged; Length: LongWord; Comparator: TTagged);
var
  Work, Sorted, Value: TTagged;
  I: LongWord;
begin
  if Length < 2 then
    Exit;
  if Comparator = UndefinedValue then
  begin
    SortNumbers(V);
    Exit;
  end;
  if Length > 1 shl 27 then
    ThrowTypeError(TMessageTemplate.kTypedArrayTooLargeToSort);
  Sorted := NewFixedArray(Length);
  Work := NewFixedArray(Length);
  for I := 0 to Length - 1 do
  begin
    Value := TypedArrayGet(V, I);
    FixedArray(Sorted).Items[I] := Value;
    FixedArray(Work).Items[I] := Value;
  end;
  MergeSort(Work, 0, Length, Sorted, Comparator);
  if TypedArrayLength(V) < Length then
    Length := TypedArrayLength(V);
  for I := 1 to Length do
    TypedArraySet(V, I - 1, FixedArray(Sorted).Items[I - 1]);
end;

function TypedArraySort(const A: TArguments): TTagged;
var
  Length: LongWord;
begin
  CheckComparator(A[0]);
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.sort');
  Sort(A.Receiver, Length, A[0]);
  Result := A.Receiver;
end;

function TypedArrayToSorted(const A: TArguments): TTagged;
var
  Length: LongWord;
begin
  CheckComparator(A[0]);
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.toSorted');
  Result := NewOfSameType(A.Receiver, Length);
  CopyFromTypedArray(Result, A.Receiver, Length, 0);
  Sort(Result, Length, A[0]);
end;

{ --- the prototype: text --- }

function TypedArrayJoin(const A: TArguments): TTagged;
var
  Length: LongWord;
  Separator: TTagged;
begin
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.join');
  Separator := Str[sComma];
  if A[0] <> UndefinedValue then
    Separator := ToString(A[0]);
  Result := JoinElements(A.Receiver, Length, Separator, 0, 0, False);
end;

function TypedArrayToLocaleString(const A: TArguments): TTagged;
var
  Length: LongWord;
begin
  Length := ValidateThis(A.Receiver, '%TypedArray%.prototype.toLocaleString');
  Result := JoinElements(A.Receiver, Length, Str[sComma], A[0], A[1], True);
end;

{ --- Uint8Array: base 64 and base 16 --- }

type
  TLastChunk = (kLoose, kStrict, kStopBeforePartial);
  TTextError = (kNone, kCharacter, kRemainder, kExtraBits);

const
  kDigits: array[0..63] of AnsiChar = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  kHexDigits: array[0..15] of AnsiChar = '0123456789abcdef';

procedure CheckText(V: TTagged);
begin
  if not IsString(V) then
    ThrowTypeError(TMessageTemplate.kArgumentIsNonString, AsciiString('input'));
end;

procedure CheckOptions(V: TTagged);
begin
  if (V <> UndefinedValue) and not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kInvalidArgument);
end;

{ which of the texts it is. Default_ if it is not given }
function TextOption(Options: TTagged; Name: PAnsiChar; const Texts: array of PAnsiChar; Default_: LongInt): LongInt;
var
  V: TTagged;
begin
  if Options = UndefinedValue then
    Exit(Default_);
  V := GetProperty(Options, InternalizeAscii(Name));
  if V = UndefinedValue then
    Exit(Default_);
  if IsString(V) then
    for Result := 0 to High(Texts) do
      if StringEquals(V, AsciiString(Texts[Result])) then
        Exit;
  Result := Default_;
  ThrowTypeError(TMessageTemplate.kInvalidOption, V);
end;

function IsUrlOption(Options: TTagged): Boolean;
begin
  Result := TextOption(Options, 'alphabet', ['base64', 'base64url'], 0) = 1;
end;

function LastChunkOption(Options: TTagged): TLastChunk;
begin
  Result := TLastChunk(TextOption(Options, 'lastChunkHandling', ['loose', 'strict', 'stop-before-partial'], 0));
end;

procedure CheckBytes(V: TTagged; Method: PAnsiChar);
begin
  if KindOf(V) <> TElementsKind.UINT8_ELEMENTS then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method));
end;

{ -1 if it is none }
function DigitValue(C: LongWord; IsUrl: Boolean): LongInt;
begin
  Result := -1;
  case C of
    Ord('A')..Ord('Z'): Result := C - Ord('A');
    Ord('a')..Ord('z'): Result := C - Ord('a') + 26;
    Ord('0')..Ord('9'): Result := C - Ord('0') + 52;
    Ord('+'):
      if not IsUrl then
        Result := 62;
    Ord('/'):
      if not IsUrl then
        Result := 63;
    Ord('-'):
      if IsUrl then
        Result := 62;
    Ord('_'):
      if IsUrl then
        Result := 63;
  end;
end;

{ up to Room bytes. ReadCount is how many characters they took }
function DecodeBase64(const C: TChars; IsUrl: Boolean; LastChunk: TLastChunk; Target: PByte; Room: LongInt;
  out ReadCount, Written: LongInt): TTextError;
var
  Index, Count, Value: LongInt;
  Bits, Char_: LongWord;
  { as many characters as there should be }
  IsComplete: Boolean;

  procedure SkipSpaces;
  begin
    while Index < C.Length do
      case CharAt(C, Index) of
        9, 10, 12, 13, 32: Inc(Index);
      else
        Break;
      end;
  end;

  { of two or three digits }
  function FinishChunk(IsStrict: Boolean): TTextError;
  begin
    Result := TTextError.kNone;
    if Count = 2 then
    begin
      if IsStrict and (Bits and 15 <> 0) then
        Exit(TTextError.kExtraBits);
      Target[Written] := Byte(Bits shr 4);
      Inc(Written);
    end
    else
    begin
      if IsStrict and (Bits and 3 <> 0) then
        Exit(TTextError.kExtraBits);
      Target[Written] := Byte(Bits shr 10);
      Target[Written + 1] := Byte(Bits shr 2);
      Inc(Written, 2);
    end;
    ReadCount := C.Length;
  end;

begin
  Result := TTextError.kNone;
  ReadCount := 0;
  Written := 0;
  if Room = 0 then
    Exit;
  Index := 0;
  Count := 0;
  Bits := 0;
  repeat
    SkipSpaces;
    if Index = C.Length then
    begin
      if Count > 0 then
      begin
        if LastChunk = TLastChunk.kStopBeforePartial then
          Exit;
        if (LastChunk = TLastChunk.kStrict) or (Count = 1) then
          Exit(TTextError.kRemainder);
        Exit(FinishChunk(False));
      end;
      ReadCount := C.Length;
      Exit;
    end;
    Char_ := CharAt(C, Index);
    Inc(Index);
    if Char_ = Ord('=') then
    begin
      if Count = 0 then
        Exit(TTextError.kCharacter);
      SkipSpaces;
      IsComplete := Count = 3;
      if (Count < 3) and (Index < C.Length) and (CharAt(C, Index) = Ord('=')) then
      begin
        IsComplete := Count = 2;
        Inc(Index);
        SkipSpaces;
      end;
      if Index < C.Length then
        Exit(TTextError.kCharacter);
      if not IsComplete then
      begin
        if (Count = 2) and (LastChunk = TLastChunk.kStopBeforePartial) then
          Exit;
        if (Count = 2) and (LastChunk = TLastChunk.kLoose) then
          Exit(TTextError.kCharacter);
        Exit(TTextError.kRemainder);
      end;
      Exit(FinishChunk(LastChunk = TLastChunk.kStrict));
    end;
    Value := DigitValue(Char_, IsUrl);
    if Value < 0 then
      Exit(TTextError.kCharacter);
    if (Count >= 2) and (Room - Written = Count - 1) then
      { the next bytes would not fit }
      Exit;
    Bits := Bits shl 6 or LongWord(Value);
    Inc(Count);
    if Count = 4 then
    begin
      Target[Written] := Byte(Bits shr 16);
      Target[Written + 1] := Byte(Bits shr 8);
      Target[Written + 2] := Byte(Bits);
      Inc(Written, 3);
      Bits := 0;
      Count := 0;
      ReadCount := Index;
      if Written = Room then
        Exit;
    end;
  until False;
end;

procedure ThrowTextError(Error: TTextError);
begin
  case Error of
    TTextError.kCharacter: ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidBase64Character);
    TTextError.kRemainder: ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kBase64InputRemainder);
    TTextError.kExtraBits: ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kBase64ExtraBits);
  end;
end;

function NewUint8Array(Length: LongInt): TTagged;
begin
  Result := NewWithLengthOf(InitialMap(Native(TNativeSlot.sUint8Array)), Length);
end;

function NewTypedArrayOn(Kind: TElementsKind; Buffer: TTagged; Offset, Length: LongInt): TTagged;
begin
  Result := NewView(InitialMap(Native(TNativeSlot(Ord(TNativeSlot.sUint8Array) + Ord(Kind) -
    Ord(TElementsKind.UINT8_ELEMENTS)))), Buffer, Offset, Double(Length) * ElementSize(Kind), Smi(Length));
end;

{  }
function FromBase64(const A: TArguments): TTagged;
var
  IsUrl: Boolean;
  LastChunk: TLastChunk;
  C: TChars;
  ReadCount, Written: LongInt;
  All: TTagged;
begin
  CheckText(A[0]);
  CheckOptions(A[1]);
  IsUrl := IsUrlOption(A[1]);
  LastChunk := LastChunkOption(A[1]);
  C := Chars(A[0]);
  { As many bytes as there can be at most. Spaces do not count, so it is only known at the end how many there are. }
  All := NewPlainArrayBuffer(C.Length div 4 * 3 + 3);
  ThrowTextError(DecodeBase64(C, IsUrl, LastChunk, BufferData(All), BufferLength(All), ReadCount, Written));
  Result := NewUint8Array(Written);
  Move(BufferData(All)^, TypedArrayData(Result)^, Written);
end;

{ How much was read and written, as the array may be too short for all of it. }
function NewSetResult(ReadCount, Written: LongInt): TTagged;
begin
  Result := NewPlainObject;
  PutProperty(Result, InternalizeAscii('read'), Smi(ReadCount));
  PutProperty(Result, InternalizeAscii('written'), Smi(Written));
end;

function SetFromBase64(const A: TArguments): TTagged;
const
  kMethod = 'Uint8Array.prototype.setFromBase64';
var
  IsUrl: Boolean;
  LastChunk: TLastChunk;
  Length: LongWord;
  ReadCount, Written: LongInt;
begin
  ValidateTypedArray(A.Receiver, kMethod);
  CheckBytes(A.Receiver, kMethod);
  CheckText(A[0]);
  CheckOptions(A[1]);
  IsUrl := IsUrlOption(A[1]);
  LastChunk := LastChunkOption(A[1]);
  Length := ValidateTypedArray(A.Receiver, kMethod);
  ThrowTextError(DecodeBase64(Chars(A[0]), IsUrl, LastChunk, TypedArrayData(A.Receiver), Length, ReadCount, Written));
  Result := NewSetResult(ReadCount, Written);
end;

procedure CheckBytesReceiver(V: TTagged; Method: PAnsiChar);
begin
  CheckThis(V, Method);
  CheckBytes(V, Method);
end;

{  }
function ToBase64(const A: TArguments): TTagged;
const
  kMethod = 'Uint8Array.prototype.toBase64';
var
  IsUrl, OmitsPadding: Boolean;
  Length, Total: Int64;
  P, Source: PByte;
  Bits: LongWord;
  Left: LongInt;

  procedure Put(Index: LongInt);
  var
    C: AnsiChar;
  begin
    C := kDigits[Index and 63];
    if IsUrl then
      if C = '+' then
        C := '-'
      else if C = '/' then
        C := '_';
    P^ := Ord(C);
    Inc(P);
  end;

begin
  CheckBytesReceiver(A.Receiver, kMethod);
  CheckOptions(A[0]);
  IsUrl := IsUrlOption(A[0]);
  OmitsPadding := (A[0] <> UndefinedValue) and ToBoolean(GetProperty(A[0], InternalizeAscii('omitPadding')));
  Length := ValidateTypedArray(A.Receiver, kMethod);
  if OmitsPadding then
    Total := (Length * 4 + 2) div 3
  else
    Total := (Length + 2) div 3 * 4;
  if Total > kMaxStringLength then
    ThrowTypeError(TMessageTemplate.kInvalidStringLength);
  if Total = 0 then
    Exit(EmptyString);
  Result := AllocateOneByte(Total, P);
  Source := TypedArrayData(A.Receiver);
  while Length >= 3 do
  begin
    Bits := LongWord(Source[0]) shl 16 or LongWord(Source[1]) shl 8 or Source[2];
    { Three bytes become four characters of six bits each. }
    Put(Bits shr 18);
    Put(Bits shr 12);
    Put(Bits shr 6);
    Put(Bits);
    Inc(Source, 3);
    Dec(Length, 3);
  end;
  if Length = 0 then
    Exit;
  Bits := LongWord(Source[0]) shl 16;
  if Length = 2 then
    Bits := Bits or LongWord(Source[1]) shl 8;
  Put(Bits shr 18);
  Put(Bits shr 12);
  if Length = 2 then
    Put(Bits shr 6);
  if not OmitsPadding then
    for Left := Length to 2 do
    begin
      P^ := Ord('=');
      Inc(P);
    end;
end;

{ -1 for anything that is no hexadecimal digit. }
function HexValue(C: LongWord): LongInt; inline;
begin
  case C of
    Ord('0')..Ord('9'): Result := C - Ord('0');
    Ord('a')..Ord('f'): Result := C - Ord('a') + 10;
    Ord('A')..Ord('F'): Result := C - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

procedure DecodeHex(const C: TChars; Target: PByte; Count: LongInt);
var
  I, First, Second: LongInt;
begin
  for I := 0 to Count - 1 do
  begin
    First := HexValue(CharAt(C, I * 2));
    Second := HexValue(CharAt(C, I * 2 + 1));
    if (First or Second) < 0 then
      ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidHexString);
    Target[I] := First shl 4 or Second;
  end;
end;

procedure CheckHexLength(V: TTagged);
begin
  if Odd(StringLength(V)) then
    ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidHexString);
end;

function FromHex(const A: TArguments): TTagged;
var
  Length: LongInt;
begin
  CheckText(A[0]);
  CheckHexLength(A[0]);
  Length := StringLength(A[0]) div 2;
  Result := NewUint8Array(Length);
  DecodeHex(Chars(A[0]), TypedArrayData(Result), Length);
end;

function SetFromHex(const A: TArguments): TTagged;
const
  kMethod = 'Uint8Array.prototype.setFromHex';
var
  Length: LongInt;
begin
  Length := ValidateTypedArray(A.Receiver, kMethod);
  CheckBytes(A.Receiver, kMethod);
  CheckText(A[0]);
  CheckHexLength(A[0]);
  Length := Min(Length, StringLength(A[0]) div 2);
  if Length > 0 then
    DecodeHex(Chars(A[0]), TypedArrayData(A.Receiver), Length);
  Result := NewSetResult(Length * 2, Length);
end;

function ToHex(const A: TArguments): TTagged;
const
  kMethod = 'Uint8Array.prototype.toHex';
var
  Length, I: LongInt;
  P, Source: PByte;
begin
  CheckBytesReceiver(A.Receiver, kMethod);
  Length := ValidateTypedArray(A.Receiver, kMethod);
  if Length > kMaxStringLength div 2 then
    ThrowTypeError(TMessageTemplate.kInvalidStringLength);
  if Length = 0 then
    Exit(EmptyString);
  Result := AllocateOneByte(Length * 2, P);
  Source := TypedArrayData(A.Receiver);
  for I := 0 to Length - 1 do
  begin
    P[I * 2] := Ord(kHexDigits[Source[I] shr 4]);
    P[I * 2 + 1] := Ord(kHexDigits[Source[I] and 15]);
  end;
end;

{ --- installing --- }

{ Only Uint8Array has the methods for base64 and hexadecimal text. }
procedure InstallKind(Kind: TElementsKind);
var
  P, F: TTagged;
begin
  P := NewObjectWithPrototype(Native(TNativeSlot.sTypedArrayPrototype));
  F := InstallConstructor(Global, kNames[Kind], TypedArrayConstructor, 3, P, TInstanceType.JS_TYPED_ARRAY,
    SizeOf(TJSTypedArray), 0);
  PMap(At(InitialMap(F))).ElementsKind := Kind;
  SetConstructorParent(F, Native(TNativeSlot.sTypedArrayFunction));
  SetNative(TNativeSlot(Ord(TNativeSlot.sUint8Array) + Ord(Kind) - Ord(TElementsKind.UINT8_ELEMENTS)), F);
  InstallConstant(F, 'BYTES_PER_ELEMENT', Smi(ElementSize(Kind)));
  InstallConstant(P, 'BYTES_PER_ELEMENT', Smi(ElementSize(Kind)));
  if Kind <> TElementsKind.UINT8_ELEMENTS then
    Exit;
  InstallFunction(F, 'fromBase64', FromBase64, 1);
  InstallFunction(F, 'fromHex', FromHex, 1);
  InstallFunction(P, 'toBase64', ToBase64, 0);
  InstallFunction(P, 'setFromBase64', SetFromBase64, 1);
  InstallFunction(P, 'toHex', ToHex, 0);
  InstallFunction(P, 'setFromHex', SetFromHex, 1);
end;

procedure InstallTypedArrays;
var
  F, P, Values: TTagged;
  Kind: TElementsKind;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sTypedArrayPrototype, P);
  F := InstallConstructor(0, 'TypedArray', AbstractConstructor, 0, P);
  SetNative(TNativeSlot.sTypedArrayFunction, F);
  InstallFunction(F, 'of', TypedArrayOf, 0);
  InstallFunction(F, 'from', TypedArrayFrom, 1);
  InstallSpecies(F);
  InstallAccessor(P, 'buffer', TypedArrayBuffer);
  InstallAccessor(P, 'byteLength', TypedArrayByteLength);
  InstallAccessor(P, 'byteOffset', TypedArrayByteOffset);
  InstallAccessor(P, 'length', TypedArrayGetLength);
  InstallFunction(P, 'entries', TypedArrayEntries, 0);
  InstallFunction(P, 'keys', TypedArrayKeys, 0);
  Values := InstallFunction(P, 'values', TypedArrayValues, 0);
  InstallFunction(P, 'at', TypedArrayAt, 1);
  InstallFunction(P, 'copyWithin', TypedArrayCopyWithin, 2);
  InstallFunction(P, 'every', TypedArrayEvery, 1);
  InstallFunction(P, 'fill', TypedArrayFill, 1);
  InstallFunction(P, 'filter', TypedArrayFilter, 1);
  InstallFunction(P, 'find', TypedArrayFind, 1);
  InstallFunction(P, 'findIndex', TypedArrayFindIndex, 1);
  InstallFunction(P, 'findLast', TypedArrayFindLast, 1);
  InstallFunction(P, 'findLastIndex', TypedArrayFindLastIndex, 1);
  InstallFunction(P, 'forEach', TypedArrayForEach, 1);
  InstallFunction(P, 'includes', TypedArrayIncludes, 1);
  InstallFunction(P, 'indexOf', TypedArrayIndexOf, 1);
  InstallFunction(P, 'join', TypedArrayJoin, 1);
  InstallFunction(P, 'lastIndexOf', TypedArrayLastIndexOf, 1);
  InstallFunction(P, 'map', TypedArrayMap, 1);
  InstallFunction(P, 'reverse', TypedArrayReverse, 0);
  InstallFunction(P, 'reduce', TypedArrayReduce, 1);
  InstallFunction(P, 'reduceRight', TypedArrayReduceRight, 1);
  InstallFunction(P, 'set', TypedArraySet_, 1);
  InstallFunction(P, 'slice', TypedArraySlice, 2);
  InstallFunction(P, 'some', TypedArraySome, 1);
  InstallFunction(P, 'sort', TypedArraySort, 1);
  InstallFunction(P, 'subarray', TypedArraySubarray, 2);
  InstallFunction(P, 'toReversed', TypedArrayToReversed, 0);
  InstallFunction(P, 'toSorted', TypedArrayToSorted, 1);
  InstallFunction(P, 'with', TypedArrayWith, 2);
  InstallFunction(P, 'toLocaleString', TypedArrayToLocaleString, 0);
  InstallValue(P, 'toString', GetProperty(Native(TNativeSlot.sArrayPrototype), Str[sToString]));
  InstallAccessor(P, Sym[yToStringTag], '[Symbol.toStringTag]', TypedArrayToStringTag);
  AddProperty(P, KeyOfName(Sym[yIterator]), Values, kDontEnum);
  for Kind := TElementsKind.UINT8_ELEMENTS to TElementsKind.FLOAT64_ELEMENTS do
    InstallKind(Kind);
end;

procedure InstallFloat16Array;
begin
  InstallKind(TElementsKind.FLOAT16_ELEMENTS);
end;

end.
