{ v8.js_array_buffer - memory that scripts read and write as numbers. After Chromium 150's
  v8/src/objects/js-array-buffer.*, backing-store.* and the typed parts of elements.cc. Copyright 2018 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: one that can grow has all its memory from the beginning. }
unit v8.js_array_buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$Q-}{$R-}{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.elements_kind;

const
  { a FOREIGN with memory that goes when the object goes }
  kForeignBackingStore = 1;
  { lengths and offsets are LongInts here }
  kMaximumByteLength = High(LongInt) - 15;
  { what V8 allows if there is room }
  kMaximumAnywhere = 34359738368.0;

  { bytes for one element, in the order of the kinds }
  kElementSizes: array[TElementsKind.UINT8_ELEMENTS..TElementsKind.FLOAT16_ELEMENTS] of Byte = (1, 1, 2, 2, 4, 4, 8,
    8, 1, 4, 8, 2);

{ --- buffers --- }

{ Map is of JS_ARRAY_BUFFER or JS_SHARED_ARRAY_BUFFER. MaximumLength is -1 if it stays as long as it is. Throws if there
  is not enough memory }
function NewArrayBuffer(Map: TTagged; Length, MaximumLength: Double): TTagged;
{ like new ArrayBuffer(Length) }
function NewPlainArrayBuffer(Length: Double): TTagged;
function BufferData(Buffer: TTagged): PByte; inline;
{ 0 if it is detached }
function BufferLength(Buffer: TTagged): LongInt; inline;
function BufferFlags(Buffer: TTagged): LongInt; inline;
function IsDetached(Buffer: TTagged): Boolean; inline;
function IsSharedBuffer(Buffer: TTagged): Boolean; inline;
function IsResizable(Buffer: TTagged): Boolean; inline;
{ takes the memory away, as when the buffer is sent to another thread }
procedure DetachBuffer(Buffer: TTagged);

{ --- typed arrays, and views --- }

function KindOf(V: TTagged): TElementsKind; inline;
function ElementSize(Kind: TElementsKind): LongInt; inline;
{ whether its elements are BigInts }
function IsBigIntKind(Kind: TElementsKind): Boolean; inline;
{ or its buffer is detached }
function IsOutOfBounds(V: TTagged): Boolean;
{ 0 if it is out of bounds }
function TypedArrayLength(V: TTagged): LongWord;
{ in bytes. 0 if it is out of bounds }
function ViewByteLength(V: TTagged): LongInt;
function ViewByteOffset(V: TTagged): LongInt; inline;
{ where its first element is }
function TypedArrayData(V: TTagged): PByte; inline;
{ Index is within }
function TypedArrayGet(V: TTagged; Index: LongWord): TTagged;
{ makes a number of it first, whose functions may do anything, and forgets it if the index is not within then }
procedure TypedArraySet(V: TTagged; Index: LongWord; Value: TTagged);
{ True if it can neither grow nor shrink }
function IsFixedLength(V: TTagged): Boolean;
{ its buffer cannot be written }
function IsImmutable(V: TTagged): Boolean;

{ --- single numbers --- }

function LoadNumber(P: PByte; Kind: TElementsKind): TTagged;
{ Value is a number or BIGINT, whichever belongs to the kind }
procedure StoreNumber(P: PByte; Kind: TElementsKind; Value: TTagged);
{ the same for the kinds that are not of BIGINT }
function LoadDouble(P: PByte; Kind: TElementsKind): Double;
procedure StoreDouble(P: PByte; Kind: TElementsKind; Value: Double);
{ from one memory to another, which may overlap: from the first one on. Both kinds are of BIGINT or neither is }
procedure CopyNumbers(Source: PByte; SourceKind: TElementsKind; Target: PByte; TargetKind: TElementsKind;
  Count: LongWord);
{ the kind of number that belongs to it }
function ToElement(Value: TTagged; Kind: TElementsKind): TTagged; inline;
{ numbers of 16 bits: 1 for the sign, 5 for the exponent, 10 for the mantissa }
function Float16ToDouble(Value: Word): Double;
function DoubleToFloat16(Value: Double): Word;

implementation

uses
  v8.roots, v8.heap, v8.isolate, v8.message_template, v8.contexts, v8.js_objects, v8.object_, v8.bigint,
  v8.conversions;

{ --- buffers --- }

{ the garbage collector calls it once the buffer is gone }
procedure FreeBackingStore(Address: Pointer; Size: PtrUInt);
begin
  FreeMem(Address);
end;

function NewArrayBuffer(Map: TTagged; Length, MaximumLength: Double): TTagged;
var
  B: PJSArrayBuffer;
  Size, Flags: LongInt;
  Data: Pointer;
  OldSetting: Boolean;
begin
  { V8 throws different errors for a length that is never allowed and for one that there is no memory for }
  if Length > kMaximumAnywhere then
    ThrowRangeError(TMessageTemplate.kInvalidArrayBufferLength);
  if (Length > kMaximumByteLength) or (MaximumLength > kMaximumByteLength) then
    ThrowRangeError(TMessageTemplate.kArrayBufferAllocationFailed);
  Size := Trunc(Length);
  { one that can grow gets all it may ever need, so that it never moves }
  if MaximumLength >= 0 then
    Size := Trunc(MaximumLength);
  Result := NewJSObjectFromMap(Map);
  { the memory manager is to give nil instead of ending the program }
  OldSetting := ReturnNilIfGrowHeapFails;
  ReturnNilIfGrowHeapFails := True;
  { the memory is filled with 0. A few bytes more let code read a little too far }
  Data := AllocMem(Size + 8);
  if Data = nil then
  begin
    { buffers that nobody uses any more may still hold memory }
    CollectGarbage;
    Data := AllocMem(Size + 8);
  end;
  ReturnNilIfGrowHeapFails := OldSetting;
  if Data = nil then
    ThrowRangeError(TMessageTemplate.kArrayBufferAllocationFailed);
  ForeignFinalizers[kForeignBackingStore] := FreeBackingStore;
  B := At(Result);
  { the object owns the memory from here on }
  B.Store := NewForeign(kForeignBackingStore, Data, Size);
  B.ByteLength := NewNumber(Length);
  B.MaxByteLength := NewNumber(Size);
  B.DetachKey := UndefinedValue;
  Flags := 0;
  { a shared one can never be detached }
  if TypeOf(Result) = TInstanceType.JS_SHARED_ARRAY_BUFFER then
    Flags := kBufferIsShared
  else
    Flags := kBufferIsDetachable;
  if MaximumLength >= 0 then
    Flags := Flags or kBufferIsResizable;
  B.Flags := Smi(Flags);
end;

function NewPlainArrayBuffer(Length: Double): TTagged;
begin
  Result := NewArrayBuffer(InitialMap(Native(TNativeSlot.sArrayBufferFunction)), Length, -1);
end;

function BufferData(Buffer: TTagged): PByte;
var
  Store: TTagged;
begin
  Store := PJSArrayBuffer(At(Buffer)).Store;
  if Store = 0 then
    Result := nil
  else
    Result := PForeign(At(Store)).Address;
end;

function BufferLength(Buffer: TTagged): LongInt;
var
  Length: TTagged;
begin
  Length := PJSArrayBuffer(At(Buffer)).ByteLength;
  if IsSmi(Length) then
    Result := SmiValue(Length)
  else
    Result := Trunc(NumberValue(Length));
end;

function BufferFlags(Buffer: TTagged): LongInt;
begin
  Result := SmiValue(PJSArrayBuffer(At(Buffer)).Flags);
end;

function IsDetached(Buffer: TTagged): Boolean;
begin
  Result := BufferFlags(Buffer) and kBufferWasDetached <> 0;
end;

function IsSharedBuffer(Buffer: TTagged): Boolean;
begin
  Result := TypeOf(Buffer) = TInstanceType.JS_SHARED_ARRAY_BUFFER;
end;

function IsResizable(Buffer: TTagged): Boolean;
begin
  Result := BufferFlags(Buffer) and kBufferIsResizable <> 0;
end;

procedure DetachBuffer(Buffer: TTagged);
var
  B: PJSArrayBuffer;
begin
  B := At(Buffer);
  B.Store := 0;
  { the lengths become 0, so that every view of it is out of bounds }
  B.ByteLength := Smi(0);
  B.MaxByteLength := Smi(0);
  B.Flags := Smi(SmiValue(B.Flags) or kBufferWasDetached);
end;

{ --- views --- }

function KindOf(V: TTagged): TElementsKind;
begin
  Result := MapOf(V).ElementsKind;
end;

function ElementSize(Kind: TElementsKind): LongInt;
begin
  Result := kElementSizes[Kind];
end;

function IsBigIntKind(Kind: TElementsKind): Boolean;
begin
  Result := (Kind = TElementsKind.BIGUINT64_ELEMENTS) or (Kind = TElementsKind.BIGINT64_ELEMENTS);
end;

function ViewByteOffset(V: TTagged): LongInt;
begin
  Result := Trunc(NumberValue(PJSTypedArray(At(V)).ByteOffset));
end;

function IsOutOfBounds(V: TTagged): Boolean;
var
  T: PJSTypedArray;
  Offset: Double;
begin
  T := At(V);
  if IsDetached(T.Buffer) then
    Exit(True);
  { a buffer of a fixed length was checked when the view was made }
  if not IsResizable(T.Buffer) then
    Exit(False);
  Offset := NumberValue(T.ByteOffset);
  { a view without a length of its own reaches to the end of the buffer }
  if T.Length = UndefinedValue then
    Exit(Offset > BufferLength(T.Buffer));
  Result := Offset + NumberValue(T.ByteLength) > BufferLength(T.Buffer);
{ otherwise the end of the view has to be within as well }
end;

function ViewByteLength(V: TTagged): LongInt;
var
  T: PJSTypedArray;
begin
  T := At(V);
  if IsOutOfBounds(V) then
    Exit(0);
  if T.Length <> UndefinedValue then
    Exit(Trunc(NumberValue(T.ByteLength)));
  { all that is behind its beginning }
  Result := BufferLength(T.Buffer) - ViewByteOffset(V);
end;

function TypedArrayLength(V: TTagged): LongWord;
var
  T: PJSTypedArray;
begin
  T := At(V);
  { this is by far the most common case }
  if BufferFlags(T.Buffer) and (kBufferWasDetached or kBufferIsResizable) = 0 then
  begin
    if IsSmi(T.Length) then
      Exit(SmiValue(T.Length));
    Exit(Trunc(NumberValue(T.Length)));
  end;
  if T.Length <> UndefinedValue then
  begin
    if IsOutOfBounds(V) then
      Exit(0);
    Exit(Trunc(NumberValue(T.Length)));
  end;
  { a part of an element at the end does not count }
  Result := ViewByteLength(V) div ElementSize(KindOf(V));
end;

function TypedArrayData(V: TTagged): PByte;
begin
  Result := BufferData(PJSTypedArray(At(V)).Buffer) + ViewByteOffset(V);
end;

function IsFixedLength(V: TTagged): Boolean;
var
  T: PJSTypedArray;
begin
  T := At(V);
  { a shared buffer can grow but never shrink, so the view stays within }
  Result := (T.Length <> UndefinedValue) and (not IsResizable(T.Buffer) or IsSharedBuffer(T.Buffer));
end;

function IsImmutable(V: TTagged): Boolean;
begin
  Result := BufferFlags(PJSTypedArray(At(V)).Buffer) and kBufferIsImmutable <> 0;
end;

{ --- numbers --- }

function Float16ToDouble(Value: Word): Double;
var
  Exponent, Mantissa: LongInt;
  Bits: QWord;
begin
  Exponent := (Value shr 10) and 31;
  Mantissa := Value and $3FF;
  { numbers near 0 have no hidden bit. The smallest one is 2 ** -24 }
  if Exponent = 0 then
  begin
    Result := Mantissa / 16777216.0;
    if Value and $8000 <> 0 then
      Result := -Result;
    Exit;
  end;
  { infinite, or no number: these have the highest exponent in a Double too }
  if Exponent = 31 then
    Exponent := 2047 - 1008;
  { 1008 is the difference between 1023 and 15, the biases of the two formats }
  Bits := QWord(Value shr 15) shl 63 or QWord(Exponent + 1008) shl 52 or QWord(Mantissa) shl 42;
  Result := PDouble(@Bits)^;
end;

function DoubleToFloat16(Value: Double): Word;
var
  Bits, Mantissa, Rest, Half: QWord;
  Sign: Word;
  Exponent, Shift: LongInt;
begin
  Bits := PQWord(@Value)^;
  Sign := Word(Bits shr 63) shl 15;
  Exponent := LongInt((Bits shr 52) and $7FF);
  Mantissa := Bits and QWord($FFFFFFFFFFFFF);
  if Exponent = 2047 then
  begin
    { any NaN becomes the same one }
    if Mantissa <> 0 then
      Exit($7E00);
    Exit(Sign or $7C00);
  end;
  Dec(Exponent, 1008);
  { too large, so it becomes infinite }
  if Exponent >= 31 then
    Exit(Sign or $7C00);
  Shift := 42;
  { too small for the usual form, so the hidden bit has to be written out }
  if Exponent <= 0 then
  begin
    { it is even less than half of the smallest number }
    if Exponent < -10 then
      Exit(Sign);
    Mantissa := Mantissa or QWord($10000000000000);
    Shift := 43 - Exponent;
    Exponent := 0;
  end;
  { what is cut off decides how to round }
  Rest := Mantissa and ((QWord(1) shl Shift) - 1);
  Half := QWord(1) shl (Shift - 1);
  Result := LongWord(Exponent) shl 10 + LongWord(Mantissa shr Shift);
  { up from more than a half, and from a half if the result would be odd }
  if (Rest > Half) or ((Rest = Half) and (Result and 1 <> 0)) then
    Inc(Result);
  Result := Result or Sign;
end;

function LoadNumber(P: PByte; Kind: TElementsKind): TTagged;
begin
  case Kind of
    TElementsKind.UINT8_ELEMENTS, TElementsKind.UINT8_CLAMPED_ELEMENTS: Result := Smi(P^);
    TElementsKind.INT8_ELEMENTS: Result := Smi(PShortInt(P)^);
    TElementsKind.UINT16_ELEMENTS: Result := Smi(unaligned(PWord(P)^));
    TElementsKind.INT16_ELEMENTS: Result := Smi(unaligned(PSmallInt(P)^));
    TElementsKind.UINT32_ELEMENTS: Result := NewNumberFromInt(unaligned(PLongWord(P)^));
    TElementsKind.INT32_ELEMENTS: Result := NewNumberFromInt(unaligned(PLongInt(P)^));
    TElementsKind.BIGUINT64_ELEMENTS: Result := BigIntFromUInt64(unaligned(PQWord(P)^));
    TElementsKind.BIGINT64_ELEMENTS: Result := BigIntFromInt64(unaligned(PInt64(P)^));
    TElementsKind.FLOAT32_ELEMENTS: Result := NewNumber(unaligned(PSingle(P)^));
    TElementsKind.FLOAT64_ELEMENTS: Result := NewNumber(unaligned(PDouble(P)^));
  else
    Result := NewNumber(Float16ToDouble(unaligned(PWord(P)^)));
  end;
end;

function LoadDouble(P: PByte; Kind: TElementsKind): Double;
begin
  case Kind of
    TElementsKind.UINT8_ELEMENTS, TElementsKind.UINT8_CLAMPED_ELEMENTS: Result := P^;
    TElementsKind.INT8_ELEMENTS: Result := PShortInt(P)^;
    TElementsKind.UINT16_ELEMENTS: Result := unaligned(PWord(P)^);
    TElementsKind.INT16_ELEMENTS: Result := unaligned(PSmallInt(P)^);
    TElementsKind.UINT32_ELEMENTS: Result := unaligned(PLongWord(P)^);
    TElementsKind.INT32_ELEMENTS: Result := unaligned(PLongInt(P)^);
    TElementsKind.FLOAT32_ELEMENTS: Result := unaligned(PSingle(P)^);
    TElementsKind.FLOAT64_ELEMENTS: Result := unaligned(PDouble(P)^);
  else
    Result := Float16ToDouble(unaligned(PWord(P)^));
  end;
end;

{ the lowest bytes of it }
procedure StoreWhole(P: PByte; Kind: TElementsKind; Whole: LongInt); inline;
begin
  case kElementSizes[Kind] of
    1: P^ := Byte(Whole);
    2: unaligned(PWord(P)^) := Word(Whole);
  else
    unaligned(PLongInt(P)^) := Whole;
  end;
end;

procedure StoreDouble(P: PByte; Kind: TElementsKind; Value: Double);
var
  Whole: LongInt;
begin
  case Kind of
    TElementsKind.FLOAT32_ELEMENTS: unaligned(PSingle(P)^) := Value;
    TElementsKind.FLOAT64_ELEMENTS: unaligned(PDouble(P)^) := Value;
    TElementsKind.FLOAT16_ELEMENTS: unaligned(PWord(P)^) := DoubleToFloat16(Value);
    TElementsKind.UINT8_CLAMPED_ELEMENTS:
      { this is also true for NaN }
      if not (Value > 0) then
        P^ := 0
      else if Value >= 255 then
        P^ := 255
      else
      begin
        { to the nearest, and to the even one }
        Whole := Trunc(Value);
        if (Value - Whole > 0.5) or ((Value - Whole = 0.5) and Odd(Whole)) then
          Inc(Whole);
        P^ := Whole;
      end;
  else
    { other whole numbers wrap around }
    StoreWhole(P, Kind, DoubleToInt32(Value));
  end;
end;

procedure StoreNumber(P: PByte; Kind: TElementsKind; Value: TTagged);
begin
  if IsBigIntKind(Kind) then
    unaligned(PQWord(P)^) := BigIntAsUInt64(Value)
  { small numbers are the usual case and need no Double. A clamped one has to be limited first }
  else if IsSmi(Value) and (Kind < TElementsKind.UINT8_CLAMPED_ELEMENTS) then
    StoreWhole(P, Kind, SmiValue(Value))
  else
    StoreDouble(P, Kind, NumberValue(Value));
end;

procedure CopyNumbers(Source: PByte; SourceKind: TElementsKind; Target: PByte; TargetKind: TElementsKind;
  Count: LongWord);
var
  Size, OtherSize: LongInt;
  I: LongWord;
begin
  if Count = 0 then
    Exit;
  Size := kElementSizes[SourceKind];
  { each number is converted }
  if (SourceKind <> TargetKind) and not IsBigIntKind(SourceKind) then
  begin
    OtherSize := kElementSizes[TargetKind];
    for I := 1 to Count do
    begin
      StoreDouble(Target, TargetKind, LoadDouble(Source, SourceKind));
      Inc(Source, Size);
      Inc(Target, OtherSize);
    end;
  end
  { the target begins within the source. Copying one by one from the front repeats what was written, and this is
    wanted }
  else if (Target > Source) and (Target < Source + PtrUInt(Count) * Size) then
    for I := 1 to Count do
    begin
      Move(Source^, Target^, Size);
      Inc(Source, Size);
      Inc(Target, Size);
    end
  else
    Move(Source^, Target^, PtrUInt(Count) * Size);
end;

function ToElement(Value: TTagged; Kind: TElementsKind): TTagged;
begin
  if IsBigIntKind(Kind) then
    Result := ToBigInt(Value)
  else
    Result := ToNumber(Value);
end;

function TypedArrayGet(V: TTagged; Index: LongWord): TTagged;
var
  Kind: TElementsKind;
begin
  Kind := KindOf(V);
  Result := LoadNumber(TypedArrayData(V) + PtrUInt(Index) * kElementSizes[Kind], Kind);
end;

{ the conversion comes first, because the scripts it runs can detach or shrink the buffer }
procedure TypedArraySet(V: TTagged; Index: LongWord; Value: TTagged);
var
  Kind: TElementsKind;
begin
  Kind := KindOf(V);
  Value := ToElement(Value, Kind);
  if (Index < TypedArrayLength(V)) and not IsImmutable(V) then
    StoreNumber(TypedArrayData(V) + PtrUInt(Index) * kElementSizes[Kind], Kind, Value);
end;

end.
