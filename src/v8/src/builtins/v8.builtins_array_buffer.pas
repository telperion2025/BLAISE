{ v8.builtins_array_buffer - ArrayBuffer, SharedArrayBuffer, DataView and Atomics. After Chromium 150's
  v8/src/builtins/builtins-arraybuffer.cc, arraybuffer.tq, data-view.tq, builtins-dataview.cc,
  builtins-sharedarraybuffer.cc and builtins-sharedarraybuffer-gen.cc, and v8/src/execution/futex-emulation.cc.
  Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/v8.txt.
  What is different here: there is one thread. So Atomics has nothing to guard, nobody can wake one that waits with
  Atomics.wait, and those that wait with waitAsync are in a list that RunWaiters goes through. }
unit v8.builtins_array_buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallArrayBuffer;
procedure InstallAtomics;
procedure InstallDataView;
procedure InstallSharedArrayBuffer;

var
  { False where a program must not stand still }
  AllowAtomicsWait: Boolean = True;

{ settles the promises of Atomics.waitAsync that were woken or whose time is over. False if there was none. To be
  called between tasks }
function RunWaiters: Boolean;
{ of those that wait with waitAsync for something at Address, how many. With OfWoken those that were woken and do not
  know it yet }
function CountWaiters(Address: PByte; OfWoken: Boolean): LongInt;

implementation

uses
  v8.bigint, v8.builtins, v8.builtins_typed_array, v8.contexts, v8.conversions, v8.dictionary, v8.elements_kind,
  v8.execution, v8.heap, v8.install, v8.isolate, v8.js_array_buffer, v8.js_objects, v8.message_template, v8.object_,
  v8.objects, v8.promise, v8.roots, v8.string_, blaise.platform;

const
  { bytes. V8 refuses more at once }
  kMaximumLength = 34359738368.0;

function Buffer(V: TTagged): PJSArrayBuffer; inline;
begin
  Result := At(V);
end;

function View(V: TTagged): PJSTypedArray; inline;
begin
  Result := At(V);
end;

procedure ThrowIncompatible(Method: PAnsiChar; V: TTagged);
begin
  ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
end;

{ the two kinds are not to be mixed up }
procedure CheckBuffer(V: TTagged; IsShared: Boolean; Method: PAnsiChar);
begin
  if IsShared then
  begin
    if not HasType(V, TInstanceType.JS_SHARED_ARRAY_BUFFER) then
      ThrowIncompatible(Method, V);
  end
  else if not HasType(V, TInstanceType.JS_ARRAY_BUFFER) then
    ThrowIncompatible(Method, V);
end;

{ its memory went to somebody else }
procedure CheckNotDetached(V: TTagged; Method: PAnsiChar);
begin
  if IsDetached(V) then
    ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, AsciiString(Method));
end;

{ it is there to be read only }
procedure CheckNotImmutable(V: TTagged; Method: PAnsiChar);
begin
  if BufferFlags(V) and kBufferIsImmutable <> 0 then
    ThrowTypeError(TMessageTemplate.kTypedArrayImmutableBufferErrorOperation, AsciiString(Method));
end;

{ --- ArrayBuffer and SharedArrayBuffer --- }

{ of both }
function BufferConstructor(const A: TArguments): TTagged;
var
  Length, MaximumLength: Double;
  Maximum, Map: TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, FunctionName(A.Callee));
  Length := ToInteger(A[0]);
  if Length < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidArrayBufferLength);
  { it has one size for ever }
  MaximumLength := -1;
  if IsReceiver(A[1]) then
  begin
    Maximum := GetProperty(A[1], InternalizeAscii('maxByteLength'));
    if Maximum <> UndefinedValue then
    begin
      MaximumLength := ToInteger(Maximum);
      if Length > MaximumLength then
        ThrowRangeError(TMessageTemplate.kInvalidArrayBufferMaxLength);
    end;
  end;
  { finds the prototype, which can run a script. The order of these steps can be seen }
  Map := DerivedMap(A.Callee, A.NewTarget);
  if Length > kMaximumLength then
    ThrowRangeError(TMessageTemplate.kInvalidArrayBufferLength);
  if MaximumLength > kMaximumLength then
    ThrowRangeError(TMessageTemplate.kInvalidArrayBufferMaxLength);
  Result := NewArrayBuffer(Map, Length, MaximumLength);
end;

function BufferIsView(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(HasType(A[0], TInstanceType.JS_TYPED_ARRAY) or HasType(A[0], TInstanceType.JS_DATA_VIEW));
end;

function BufferByteLength(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, False, 'get ArrayBuffer.prototype.byteLength');
  Result := Buffer(A.Receiver).ByteLength;
end;

function BufferMaxByteLength(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, False, 'get ArrayBuffer.prototype.maxByteLength');
  Result := Buffer(A.Receiver).MaxByteLength;
end;

function BufferResizable(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, False, 'get ArrayBuffer.prototype.resizable');
  Result := ToBoolean_(IsResizable(A.Receiver));
end;

function BufferDetached(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, False, 'get ArrayBuffer.prototype.detached');
  Result := ToBoolean_(IsDetached(A.Receiver));
end;

function SharedByteLength(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, True, 'get SharedArrayBuffer.prototype.byteLength');
  Result := Buffer(A.Receiver).ByteLength;
end;

function SharedMaxByteLength(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, True, 'get SharedArrayBuffer.prototype.maxByteLength');
  Result := Buffer(A.Receiver).MaxByteLength;
end;

function SharedGrowable(const A: TArguments): TTagged;
begin
  CheckBuffer(A.Receiver, True, 'get SharedArrayBuffer.prototype.growable');
  Result := ToBoolean_(IsResizable(A.Receiver));
end;

{ counted from the end if it is below 0 }
function Relative(V: TTagged; Length: LongInt): LongInt;
var
  Value: Double;
begin
  Value := ToInteger(V);
  if Value < 0 then
    Value := Value + Length;
  if Value < 0 then
    Value := 0
  else if Value > Length then
    Value := Length;
  Result := Trunc(Value);
end;

{ a part of the buffer as a new one }
function Slice(const A: TArguments; IsShared: Boolean; Method: PAnsiChar): TTagged;
var
  V, F: TTagged;
  Length, First, Last, Count: LongInt;
  TooShort: TMessageTemplate;
begin
  V := A.Receiver;
  CheckBuffer(V, IsShared, Method);
  CheckNotDetached(V, Method);
  Length := BufferLength(V);
  First := Relative(A[0], Length);
  Last := Length;
  if A[1] <> UndefinedValue then
    Last := Relative(A[1], Length);
  Count := Last - First;
  if Count < 0 then
    Count := 0;
  { a class of the script may make the new one, so everything has to be checked }
  F := Native(TNativeSlot.sArrayBufferFunction);
  TooShort := TMessageTemplate.kArrayBufferTooShort;
  if IsShared then
  begin
    F := Native(TNativeSlot.sSharedArrayBufferFunction);
    TooShort := TMessageTemplate.kSharedArrayBufferTooShort;
  end;
  { the script could give back anything }
  Result := Construct(SpeciesConstructor(V, F), [Smi(Count)]);
  CheckBuffer(Result, IsShared, Method);
  CheckNotDetached(Result, Method);
  CheckNotImmutable(Result, Method);
  if not IsShared and (Result = V) then
    ThrowTypeError(TMessageTemplate.kArrayBufferSpeciesThis);
  if IsShared and (BufferData(Result) = BufferData(V)) then
    ThrowTypeError(TMessageTemplate.kSharedArrayBufferSpeciesThis);
  if BufferLength(Result) < Count then
    ThrowTypeError(TooShort);
  CheckNotDetached(V, Method);
  { it may even have made this one smaller }
  if Last > BufferLength(V) then
    Count := BufferLength(V) - First;
  if Count > 0 then
    Move(BufferData(V)[First], BufferData(Result)^, Count);
end;

function BufferSlice(const A: TArguments): TTagged;
begin
  Result := Slice(A, False, 'ArrayBuffer.prototype.slice');
end;

function SharedSlice(const A: TArguments): TTagged;
begin
  Result := Slice(A, True, 'SharedArrayBuffer.prototype.slice');
end;

{ larger is only allowed up to the maximum, and shared ones never get smaller }
function Resize(const A: TArguments; IsShared: Boolean; Method: PAnsiChar): TTagged;
var
  V: TTagged;
  Length: Double;
  OldLength, NewLength: LongInt;
begin
  V := A.Receiver;
  if not HasType(V, TInstanceType.JS_ARRAY_BUFFER) and not HasType(V, TInstanceType.JS_SHARED_ARRAY_BUFFER) or not
    IsResizable(V) then
    ThrowIncompatible(Method, V);
  CheckBuffer(V, IsShared, Method);
  Length := ToInteger(A[0]);
  CheckNotDetached(V, Method);
  CheckNotImmutable(V, Method);
  OldLength := BufferLength(V);
  if (Length < 0) or (Length > NumberValue(Buffer(V).MaxByteLength)) or (IsShared and (Length < OldLength)) then
    ThrowRangeError(TMessageTemplate.kInvalidArrayBufferResizeLength, AsciiString(Method));
  NewLength := Trunc(Length);
  { what comes back later is 0 }
  if NewLength < OldLength then
    FillChar(BufferData(V)[NewLength], OldLength - NewLength, 0);
  { the memory was set aside for the maximum from the beginning }
  Buffer(V).ByteLength := NewNumber(NewLength);
  Result := UndefinedValue;
end;

function BufferResize(const A: TArguments): TTagged;
begin
  Result := Resize(A, False, 'ArrayBuffer.prototype.resize');
end;

function SharedGrow(const A: TArguments): TTagged;
begin
  Result := Resize(A, True, 'SharedArrayBuffer.prototype.grow');
end;

{ the bytes go to a new buffer, and this one cannot be used any more }
function Transfer(const A: TArguments; KeepsResizable: Boolean; Method: PAnsiChar): TTagged;
var
  V: TTagged;
  Length, MaximumLength: Double;
  Count: LongInt;
begin
  V := A.Receiver;
  CheckBuffer(V, False, Method);
  Length := BufferLength(V);
  if A[0] <> UndefinedValue then
  begin
    Length := ToInteger(A[0]);
    if Length < 0 then
      ThrowRangeError(TMessageTemplate.kInvalidArrayBufferLength);
    if Length > kMaximumLength then
      ThrowRangeError(TMessageTemplate.kInvalidArrayBufferResizeLength, AsciiString(Method));
  end;
  CheckNotDetached(V, Method);
  CheckNotImmutable(V, Method);
  { some belong to somebody who needs them }
  if (Buffer(V).DetachKey <> UndefinedValue) or (BufferFlags(V) and kBufferIsDetachable = 0) then
    ThrowTypeError(TMessageTemplate.kDataCloneErrorNonDetachableArrayBuffer);
  MaximumLength := -1;
  if KeepsResizable and IsResizable(V) then
  begin
    MaximumLength := NumberValue(Buffer(V).MaxByteLength);
    if Length > MaximumLength then
      ThrowRangeError(TMessageTemplate.kInvalidArrayBufferLength);
  end;
  { nothing has to be copied if the size stays }
  if not IsResizable(V) and (Length = BufferLength(V)) then
  begin
    { the memory itself }
    Result := NewPlainArrayBuffer(0);
    Buffer(Result).Store := Buffer(V).Store;
    Buffer(Result).ByteLength := Buffer(V).ByteLength;
    Buffer(Result).MaxByteLength := Buffer(V).MaxByteLength;
  end
  else
  begin
    Result := NewArrayBuffer(InitialMap(Native(TNativeSlot.sArrayBufferFunction)), Length, MaximumLength);
    Count := BufferLength(V);
    if Count > Length then
      Count := Trunc(Length);
    Move(BufferData(V)^, BufferData(Result)^, Count);
  end;
  DetachBuffer(V);
end;

function BufferTransfer(const A: TArguments): TTagged;
begin
  Result := Transfer(A, True, 'ArrayBuffer.prototype.transfer');
end;

function BufferTransferToFixedLength(const A: TArguments): TTagged;
begin
  Result := Transfer(A, False, 'ArrayBuffer.prototype.transferToFixedLength');
end;

procedure InstallArrayBuffer;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sArrayBufferPrototype, P);
  F := InstallConstructor(Global, 'ArrayBuffer', BufferConstructor, 1, P, TInstanceType.JS_ARRAY_BUFFER,
    SizeOf(TJSArrayBuffer), 0);
  SetNative(TNativeSlot.sArrayBufferFunction, F);
  InstallFunction(F, 'isView', BufferIsView, 1);
  InstallSpecies(F);
  InstallAccessor(P, 'byteLength', BufferByteLength);
  InstallFunction(P, 'slice', BufferSlice, 2);
  InstallAccessor(P, 'maxByteLength', BufferMaxByteLength);
  InstallAccessor(P, 'resizable', BufferResizable);
  InstallFunction(P, 'resize', BufferResize, 1);
  InstallFunction(P, 'transfer', BufferTransfer, 0);
  InstallFunction(P, 'transferToFixedLength', BufferTransferToFixedLength, 0);
  InstallAccessor(P, 'detached', BufferDetached);
  InstallToStringTag(P, 'ArrayBuffer');
end;

{ much the same as above, but it cannot be detached }
procedure InstallSharedArrayBuffer;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sSharedArrayBufferPrototype, P);
  F := InstallConstructor(Global, 'SharedArrayBuffer', BufferConstructor, 1, P, TInstanceType.JS_SHARED_ARRAY_BUFFER,
    SizeOf(TJSArrayBuffer), 0);
  SetNative(TNativeSlot.sSharedArrayBufferFunction, F);
  InstallSpecies(F);
  InstallAccessor(P, 'byteLength', SharedByteLength);
  InstallFunction(P, 'slice', SharedSlice, 2);
  InstallAccessor(P, 'maxByteLength', SharedMaxByteLength);
  InstallAccessor(P, 'growable', SharedGrowable);
  InstallFunction(P, 'grow', SharedGrow, 1);
  InstallToStringTag(P, 'SharedArrayBuffer');
end;

{ --- DataView --- }

function DataViewConstructor(const A: TArguments): TTagged;
const
  kMethod = 'DataView constructor';
var
  B, Map: TTagged;
  Offset, Length: Double;
  FollowsBuffer: Boolean;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString('DataView'));
  B := A[0];
  if not HasType(B, TInstanceType.JS_ARRAY_BUFFER) and not HasType(B, TInstanceType.JS_SHARED_ARRAY_BUFFER) then
    ThrowTypeError(TMessageTemplate.kDataViewNotArrayBuffer);
  { it must not be below 0 or too large }
  Offset := TryIndex(A[1]);
  if Offset < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidOffset, A[1]);
  CheckNotDetached(B, kMethod);
  if Offset > BufferLength(B) then
    ThrowRangeError(TMessageTemplate.kInvalidOffset, NewNumber(Offset));
  { without a length it reaches to the end, wherever that is }
  FollowsBuffer := False;
  if A[2] = UndefinedValue then
  begin
    Length := BufferLength(B) - Offset;
    FollowsBuffer := IsResizable(B);
  end
  else
  begin
    Length := ToInteger(A[2]);
    if TryIndex(NewNumber(Length)) < 0 then
      ThrowRangeError(TMessageTemplate.kInvalidDataViewLength, NewNumber(Length));
    { the length was asked for with a function, which may have taken the memory away }
    CheckNotDetached(B, kMethod);
    if Offset + Length > BufferLength(B) then
      ThrowRangeError(TMessageTemplate.kInvalidDataViewLength, NewNumber(Length));
  end;
  Map := DerivedMap(A.Callee, A.NewTarget);
  { the prototype may have been found with a function }
  CheckNotDetached(B, kMethod);
  if Offset > BufferLength(B) then
    ThrowRangeError(TMessageTemplate.kInvalidOffset, NewNumber(Offset));
  if not FollowsBuffer and (Offset + Length > BufferLength(B)) then
    ThrowRangeError(TMessageTemplate.kInvalidDataViewLength);
  Result := NewJSObjectFromMap(Map);
  View(Result).Buffer := B;
  View(Result).ByteOffset := NewNumber(Offset);
  { 0 and undefined say that it follows the buffer }
  View(Result).ByteLength := Smi(0);
  View(Result).Length := UndefinedValue;
  if not FollowsBuffer then
  begin
    View(Result).ByteLength := NewNumber(Length);
    View(Result).Length := View(Result).ByteLength;
  end;
end;

{ it is certain from here on that the fields are there }
procedure CheckView(V: TTagged; Method: PAnsiChar);
begin
  if not HasType(V, TInstanceType.JS_DATA_VIEW) then
    ThrowIncompatible(Method, V);
end;

{ a buffer that got smaller can leave the view without ground }
procedure CheckInBounds(V: TTagged; Method: PAnsiChar);
begin
  if IsOutOfBounds(V) then
    ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(Method));
end;

function DataViewBuffer(const A: TArguments): TTagged;
begin
  CheckView(A.Receiver, 'get DataView.prototype.buffer');
  Result := View(A.Receiver).Buffer;
end;

function DataViewByteLength(const A: TArguments): TTagged;
const
  kMethod = 'get DataView.prototype.byteLength';
begin
  CheckView(A.Receiver, kMethod);
  CheckInBounds(A.Receiver, kMethod);
  Result := NewNumber(ViewByteLength(A.Receiver));
end;

function DataViewByteOffset(const A: TArguments): TTagged;
const
  kMethod = 'get DataView.prototype.byteOffset';
begin
  CheckView(A.Receiver, kMethod);
  CheckInBounds(A.Receiver, kMethod);
  Result := View(A.Receiver).ByteOffset;
end;

type
  TNumberBytes = array[0..7] of Byte;

{ where the number is }
function Locate(V: TTagged; Index: Double; Kind: TElementsKind; Method: PAnsiChar): PByte;
begin
  CheckInBounds(V, Method);
  if Index + ElementSize(Kind) > ViewByteLength(V) then
    ThrowRangeError(TMessageTemplate.kInvalidDataViewAccessorOffset);
  Result := TypedArrayData(V) + Trunc(Index);
end;

{ an index is checked before anything else is }
function CheckedIndex(V: TTagged): Double;
begin
  Result := TryIndex(V);
  if Result < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidDataViewAccessorOffset);
end;

{ this machine has the lowest byte first, so for the other order they are turned round }
procedure CopyBytes(Source, Target: PByte; Size: LongInt; IsLittleEndian: Boolean); inline;
var
  I: LongInt;
begin
  if IsLittleEndian then
    Move(Source^, Target^, Size)
  else
    for I := 0 to Size - 1 do
      Target[I] := Source[Size - 1 - I];
end;

function GetNumber(const A: TArguments; Kind: TElementsKind; Method: PAnsiChar): TTagged;
var
  Index: Double;
  Bytes: TNumberBytes;
begin
  CheckView(A.Receiver, Method);
  Index := CheckedIndex(A[0]);
  { without the second argument the highest byte comes first }
  CopyBytes(Locate(A.Receiver, Index, Kind, Method), @Bytes, ElementSize(Kind), ToBoolean(A[1]));
  Result := LoadNumber(@Bytes, Kind);
end;

function SetNumber(const A: TArguments; Kind: TElementsKind; Method: PAnsiChar): TTagged;
var
  Index: Double;
  Value: TTagged;
  Bytes: TNumberBytes;
begin
  CheckView(A.Receiver, Method);
  CheckNotImmutable(View(A.Receiver).Buffer, Method);
  Index := CheckedIndex(A[0]);
  { the value is converted first, and may change the buffer }
  Value := ToElement(A[1], Kind);
  StoreNumber(@Bytes, Kind, Value);
  CopyBytes(@Bytes, Locate(A.Receiver, Index, Kind, Method), ElementSize(Kind), ToBoolean(A[2]));
  Result := UndefinedValue;
end;

function GetInt8(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.INT8_ELEMENTS, 'DataView.prototype.getInt8');
end;

function SetInt8(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.INT8_ELEMENTS, 'DataView.prototype.setInt8');
end;

function GetUint8(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.UINT8_ELEMENTS, 'DataView.prototype.getUint8');
end;

function SetUint8(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.UINT8_ELEMENTS, 'DataView.prototype.setUint8');
end;

function GetInt16(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.INT16_ELEMENTS, 'DataView.prototype.getInt16');
end;

function SetInt16(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.INT16_ELEMENTS, 'DataView.prototype.setInt16');
end;

function GetUint16(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.UINT16_ELEMENTS, 'DataView.prototype.getUint16');
end;

function SetUint16(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.UINT16_ELEMENTS, 'DataView.prototype.setUint16');
end;

function GetInt32(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.INT32_ELEMENTS, 'DataView.prototype.getInt32');
end;

function SetInt32(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.INT32_ELEMENTS, 'DataView.prototype.setInt32');
end;

function GetUint32(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.UINT32_ELEMENTS, 'DataView.prototype.getUint32');
end;

function SetUint32(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.UINT32_ELEMENTS, 'DataView.prototype.setUint32');
end;

function GetFloat32(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.FLOAT32_ELEMENTS, 'DataView.prototype.getFloat32');
end;

function SetFloat32(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.FLOAT32_ELEMENTS, 'DataView.prototype.setFloat32');
end;

function GetFloat64(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.FLOAT64_ELEMENTS, 'DataView.prototype.getFloat64');
end;

function SetFloat64(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.FLOAT64_ELEMENTS, 'DataView.prototype.setFloat64');
end;

function GetBigInt64(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.BIGINT64_ELEMENTS, 'DataView.prototype.getBigInt64');
end;

function SetBigInt64(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.BIGINT64_ELEMENTS, 'DataView.prototype.setBigInt64');
end;

function GetBigUint64(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.BIGUINT64_ELEMENTS, 'DataView.prototype.getBigUint64');
end;

function SetBigUint64(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.BIGUINT64_ELEMENTS, 'DataView.prototype.setBigUint64');
end;

function GetFloat16(const A: TArguments): TTagged;
begin
  Result := GetNumber(A, TElementsKind.FLOAT16_ELEMENTS, 'DataView.prototype.getFloat16');
end;

function SetFloat16(const A: TArguments): TTagged;
begin
  Result := SetNumber(A, TElementsKind.FLOAT16_ELEMENTS, 'DataView.prototype.setFloat16');
end;

{ all functions, which come in pairs }
procedure InstallDataView;
var
  P: TTagged;

  { the name without what comes before the last dot }
  procedure Install(Name: PAnsiChar; Code: TBuiltin; Length: LongInt);
  begin
    SetNameInStacks(InstallFunction(P, Name + 19, Code, Length), Name);
  end;

begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sDataViewPrototype, P);
  SetNative(TNativeSlot.sDataViewFunction, InstallConstructor(Global, 'DataView', DataViewConstructor, 1, P,
    TInstanceType.JS_DATA_VIEW, SizeOf(TJSTypedArray), 0));
  InstallAccessor(P, 'buffer', DataViewBuffer);
  InstallAccessor(P, 'byteLength', DataViewByteLength);
  InstallAccessor(P, 'byteOffset', DataViewByteOffset);
  Install('DataView.prototype.getInt8', GetInt8, 1);
  Install('DataView.prototype.setInt8', SetInt8, 2);
  Install('DataView.prototype.getUint8', GetUint8, 1);
  Install('DataView.prototype.setUint8', SetUint8, 2);
  Install('DataView.prototype.getInt16', GetInt16, 1);
  Install('DataView.prototype.setInt16', SetInt16, 2);
  Install('DataView.prototype.getUint16', GetUint16, 1);
  Install('DataView.prototype.setUint16', SetUint16, 2);
  Install('DataView.prototype.getInt32', GetInt32, 1);
  Install('DataView.prototype.setInt32', SetInt32, 2);
  Install('DataView.prototype.getUint32', GetUint32, 1);
  Install('DataView.prototype.setUint32', SetUint32, 2);
  Install('DataView.prototype.getFloat32', GetFloat32, 1);
  Install('DataView.prototype.setFloat32', SetFloat32, 2);
  Install('DataView.prototype.getFloat64', GetFloat64, 1);
  Install('DataView.prototype.setFloat64', SetFloat64, 2);
  Install('DataView.prototype.getBigInt64', GetBigInt64, 1);
  Install('DataView.prototype.setBigInt64', SetBigInt64, 2);
  Install('DataView.prototype.getBigUint64', GetBigUint64, 1);
  Install('DataView.prototype.setBigUint64', SetBigUint64, 2);
  Install('DataView.prototype.getFloat16', GetFloat16, 1);
  Install('DataView.prototype.setFloat16', SetFloat16, 2);
  InstallToStringTag(P, 'DataView');
end;

{ --- Atomics --- }

type
  TOperation = (kExchange, kAdd, kSub, kAnd, kOr, kXor);

procedure ThrowInvalidAccess(Method: PAnsiChar);
begin
  ThrowTypeError(TMessageTemplate.kTypedArrayValidateErrorOperation, AsciiString(Method));
end;

{ only whole numbers can be used }
procedure CheckIntegers(V: TTagged; Method: PAnsiChar);
begin
  if HasType(V, TInstanceType.JS_TYPED_ARRAY) then
  begin
    if IsOutOfBounds(V) then
      ThrowInvalidAccess(Method);
    { those with a sign or without, but no fractions }
    if KindOf(V) < TElementsKind.UINT8_CLAMPED_ELEMENTS then
      Exit;
  end;
  ThrowTypeError(TMessageTemplate.kNotIntegerTypedArray, V);
end;

{ an index outside is an error, unlike in a[i] }
function CheckAccess(V, Index: TTagged): LongWord;
var
  Length: LongWord;
  Value: Double;
begin
  Length := TypedArrayLength(V);
  Value := TryIndex(Index);
  if (Value < 0) or (Value >= Length) then
    ThrowRangeError(TMessageTemplate.kInvalidAtomicAccessIndex);
  Result := Trunc(Value);
end;

{ the address, after functions of scripts ran }
function Address(V: TTagged; Index: LongWord; Method: PAnsiChar): PByte;
begin
  if Index >= TypedArrayLength(V) then
    ThrowInvalidAccess(Method);
  Result := TypedArrayData(V) + PtrUInt(Index) * ElementSize(KindOf(V));
end;

{ a whole number or a BIGINT }
function ToWhole(Value: TTagged; Kind: TElementsKind): TTagged;
begin
  if IsBigIntKind(Kind) then
    Result := ToBigInt(Value)
  else
    Result := NewNumber(ToInteger(Value));
end;

function LoadBits(P: PByte; Kind: TElementsKind): QWord;
begin
  Result := 0;
  Move(P^, Result, ElementSize(Kind));
end;

{ as many bits as the kind has }
function BitsOf(Value: TTagged; Kind: TElementsKind): QWord;
begin
  Result := 0;
  StoreNumber(@Result, Kind, Value);
end;

function AtomicsLoad(const A: TArguments): TTagged;
const
  kMethod = 'Atomics.load';
var
  Index: LongWord;
begin
  CheckIntegers(A[0], kMethod);
  Index := CheckAccess(A[0], A[1]);
  Result := LoadNumber(Address(A[0], Index, kMethod), KindOf(A[0]));
end;

function AtomicsStore(const A: TArguments): TTagged;
const
  kMethod = 'Atomics.store';
var
  Index: LongWord;
begin
  CheckIntegers(A[0], kMethod);
  Index := CheckAccess(A[0], A[1]);
  Result := ToWhole(A[2], KindOf(A[0]));
  StoreNumber(Address(A[0], Index, kMethod), KindOf(A[0]), Result);
end;

{ changes a number and gives back the old one }
function Change(const A: TArguments; Operation: TOperation; Method: PAnsiChar): TTagged;
var
  Index: LongWord;
  Value: TTagged;
  Kind: TElementsKind;
  P: PByte;
  Old, Bits: QWord;
begin
  CheckIntegers(A[0], Method);
  Index := CheckAccess(A[0], A[1]);
  Kind := KindOf(A[0]);
  Value := ToWhole(A[2], Kind);
  P := Address(A[0], Index, Method);
  Result := LoadNumber(P, Kind);
  Old := LoadBits(P, Kind);
  Bits := BitsOf(Value, Kind);
  { on the bits alone, as it makes no difference if they have a sign }
  case Operation of
    TOperation.kExchange: ;
    TOperation.kAdd: Bits := Old + Bits;
    TOperation.kSub: Bits := Old - Bits;
    TOperation.kAnd: Bits := Old and Bits;
    TOperation.kOr: Bits := Old or Bits;
    TOperation.kXor: Bits := Old xor Bits;
  end;
  { only as many bytes as the number has }
  Move(Bits, P^, ElementSize(Kind));
end;

function AtomicsAdd(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kAdd, 'Atomics.add');
end;

function AtomicsSub(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kSub, 'Atomics.sub');
end;

function AtomicsAnd(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kAnd, 'Atomics.and');
end;

function AtomicsOr(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kOr, 'Atomics.or');
end;

function AtomicsXor(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kXor, 'Atomics.xor');
end;

function AtomicsExchange(const A: TArguments): TTagged;
begin
  Result := Change(A, TOperation.kExchange, 'Atomics.exchange');
end;

{ writes only if there is what was expected }
function AtomicsCompareExchange(const A: TArguments): TTagged;
const
  { V8's message says this }
  kMethod = 'Atomics.store';
var
  Index: LongWord;
  Expected, Replacement: TTagged;
  Kind: TElementsKind;
  P: PByte;
begin
  CheckIntegers(A[0], kMethod);
  Index := CheckAccess(A[0], A[1]);
  Kind := KindOf(A[0]);
  Expected := ToWhole(A[2], Kind);
  Replacement := ToWhole(A[3], Kind);
  P := Address(A[0], Index, kMethod);
  Result := LoadNumber(P, Kind);
  if LoadBits(P, Kind) = BitsOf(Expected, Kind) then
    StoreNumber(P, Kind, Replacement);
end;

{ for these sizes no lock would be needed on any processor }
function AtomicsIsLockFree(const A: TArguments): TTagged;
var
  Size: Double;
begin
  Size := ToNumberValue(A[0]);
  Result := ToBoolean_((Size = 1) or (Size = 2) or (Size = 4) or (Size = 8));
end;

{ tells the processor that a loop is waiting. There is nothing to do here }
function AtomicsPause(const A: TArguments): TTagged;
var
  Value: Double;
begin
  Result := UndefinedValue;
  if A[0] = UndefinedValue then
    Exit;
  if IsNumber(A[0]) then
  begin
    Value := NumberValue(A[0]);
    if IsFinite(Value) and (DoubleToInteger(Value) = Value) then
      Exit;
  end;
  ThrowTypeError(TMessageTemplate.kArgumentIsNotUndefinedOrInteger, AsciiString('Atomics.pause'));
end;

{ --- Atomics: waiting --- }

type
  PWaiter = ^TWaiter;
  { somebody who waits with waitAsync }
  TWaiter = record
    Next: PWaiter;
    { of the memory }
    Address: PByte;
    { in turn the buffer and the promise, which the garbage collector knows from here }
    Buffer, Promise: TTagged;
    { in microseconds. -1 if there is no end }
    Deadline: Int64;
    IsWoken: Boolean;
  end;

var
  { the one that waits longest is the first }
  Waiters: PWaiter;

{ an array that holds 32 or 64 bits with a sign }
procedure CheckWaitable(V: TTagged; Method: PAnsiChar);
begin
  if HasType(V, TInstanceType.JS_TYPED_ARRAY) then
  begin
    if IsOutOfBounds(V) then
      ThrowInvalidAccess(Method);
    if KindOf(V) in [TElementsKind.INT32_ELEMENTS, TElementsKind.BIGINT64_ELEMENTS] then
      Exit;
  end;
  ThrowTypeError(TMessageTemplate.kNotInt32OrBigInt64TypedArray, V);
end;

{ out of the list, whose link is changed }
procedure RemoveWaiter(var P: PWaiter);
var
  W: PWaiter;
begin
  W := P;
  P := W.Next;
  UnregisterRoots(@W.Buffer);
  FreeMem(W);
end;

{ wakes up to Count of those that wait at this place }
function AtomicsNotify(const A: TArguments): TTagged;
var
  Index: LongWord;
  Count: Double;
  Address: PByte;
  W: PWaiter;
  Woken: LongInt;
begin
  CheckWaitable(A[0], 'Atomics.notify');
  Index := CheckAccess(A[0], A[1]);
  Count := kMaxUInt32;
  if A[2] <> UndefinedValue then
    Count := ToInteger(A[2]);
  Woken := 0;
  { for others nobody can wait }
  if IsSharedBuffer(View(A[0]).Buffer) then
  begin
    Address := TypedArrayData(A[0]) + PtrUInt(Index) * ElementSize(KindOf(A[0]));
    W := Waiters;
    while (W <> nil) and (Woken < Count) do
    begin
      { it is only marked. Its promise is settled between tasks }
      if (W.Address = Address) and not W.IsWoken then
      begin
        W.IsWoken := True;
        Inc(Woken);
      end;
      W := W.Next;
    end;
  end;
  Result := Smi(Woken);
end;

{ what waitAsync gives back }
function NewWaitResult(IsAsync: Boolean; Value: TTagged): TTagged;
begin
  Result := NewPlainObject;
  PutProperty(Result, InternalizeAscii('async'), ToBoolean_(IsAsync));
  PutProperty(Result, Str[sValue], Value);
end;

function Wait(const A: TArguments; IsAsync: Boolean): TTagged;
const
  { the same for both }
  kMethod = 'Atomics.wait';
  { milliseconds }
  kForever = 1e15;
var
  Index: LongWord;
  Value: TTagged;
  Kind: TElementsKind;
  Timeout: Double;
  Address: PByte;
  Text: PAnsiChar;
  Deadline: Int64;
  W: PWaiter;
  Last: ^PWaiter;
begin
  CheckWaitable(A[0], kMethod);
  if not IsSharedBuffer(View(A[0]).Buffer) then
    ThrowTypeError(TMessageTemplate.kNotSharedTypedArray, A[0]);
  Index := CheckAccess(A[0], A[1]);
  Kind := KindOf(A[0]);
  if IsBigIntKind(Kind) then
    Value := ToBigInt(A[2])
  else
    Value := NewNumberFromInt(ToInt32(A[2]));
  { longer than anybody waits }
  Timeout := kForever;
  if A[3] <> UndefinedValue then
    Timeout := ToNumberValue(A[3]);
  if IsNaN(Timeout) then
    Timeout := kForever
  else if Timeout < 0 then
    Timeout := 0;
  { the thread of a page must not stop }
  if not IsAsync and not AllowAtomicsWait then
    ThrowTypeError(TMessageTemplate.kAtomicsOperationNotAllowed, AsciiString(kMethod));
  Address := TypedArrayData(A[0]) + PtrUInt(Index) * ElementSize(Kind);
  Deadline := -1;
  if Timeout < kForever then
    Deadline := PlatformMicros + Trunc(Timeout * 1000);
  Text := nil;
  { the number has changed already, so there is nothing to wait for }
  if LoadBits(Address, Kind) <> BitsOf(Value, Kind) then
    Text := 'not-equal'
  { nobody can wake it, so only the time can end this }
  else if not IsAsync then
  begin
    while (Deadline < 0) or (PlatformMicros < Deadline) do
      if Deadline < 0 then
        PlatformSleep(100000)
      else
        PlatformSleep(Deadline - PlatformMicros);
    Text := 'timed-out';
  end
  else if Timeout = 0 then
    Text := 'timed-out';
  if Text <> nil then
  begin
    Result := InternalizeAscii(Text);
    if IsAsync then
      Result := NewWaitResult(False, Result);
    Exit;
  end;
  { it goes to the end of the list, as those who came first are woken first }
  W := AllocMem(SizeOf(TWaiter));
  W.Address := Address;
  W.Buffer := View(A[0]).Buffer;
  W.Deadline := Deadline;
  { the collector has to know both values }
  RegisterRoots(@W.Buffer, 2);
  Last := @Waiters;
  while Last^ <> nil do
    Last := @Last^.Next;
  Last^ := W;
  W.Promise := NewPromise;
  Result := NewWaitResult(True, W.Promise);
end;

function AtomicsWait(const A: TArguments): TTagged;
begin
  Result := Wait(A, False);
end;

function AtomicsWaitAsync(const A: TArguments): TTagged;
begin
  Result := Wait(A, True);
end;

{ is called by whoever runs the tasks }
function RunWaiters: Boolean;
var
  P: ^PWaiter;
  Promise: TTagged;
  Text: PAnsiChar;
  Now_: Int64;
begin
  Result := False;
  if Waiters = nil then
    Exit;
  Now_ := PlatformMicros;
  P := @Waiters;
  while P^ <> nil do
  begin
    Text := nil;
    if P^.IsWoken then
      Text := 'ok'
    else if (P^.Deadline >= 0) and (P^.Deadline <= Now_) then
      Text := 'timed-out';
    if Text = nil then
    begin
      P := @P^.Next;
      Continue;
    end;
    { it is taken out before a script can run }
    Promise := P^.Promise;
    RemoveWaiter(P^);
    ResolvePromise(Promise, InternalizeAscii(Text));
    Result := True;
  end;
end;

{ for tests }
function CountWaiters(Address: PByte; OfWoken: Boolean): LongInt;
var
  W: PWaiter;
begin
  Result := 0;
  W := Waiters;
  while W <> nil do
  begin
    Inc(Result, Ord((W.Address = Address) and (W.IsWoken = OfWoken)));
    W := W.Next;
  end;
end;

{ Atomics is no class but an object with functions }
procedure InstallAtomics;
var
  V: TTagged;
begin
  V := NewPlainObject;
  InstallValue(Global, 'Atomics', V);
  InstallFunction(V, 'load', AtomicsLoad, 2);
  InstallFunction(V, 'store', AtomicsStore, 3);
  InstallFunction(V, 'add', AtomicsAdd, 3);
  InstallFunction(V, 'sub', AtomicsSub, 3);
  InstallFunction(V, 'and', AtomicsAnd, 3);
  InstallFunction(V, 'or', AtomicsOr, 3);
  InstallFunction(V, 'xor', AtomicsXor, 3);
  InstallFunction(V, 'exchange', AtomicsExchange, 3);
  InstallFunction(V, 'compareExchange', AtomicsCompareExchange, 4);
  InstallFunction(V, 'isLockFree', AtomicsIsLockFree, 1);
  InstallFunction(V, 'wait', AtomicsWait, 4);
  InstallFunction(V, 'waitAsync', AtomicsWaitAsync, 4);
  InstallFunction(V, 'notify', AtomicsNotify, 3);
  InstallFunction(V, 'pause', AtomicsPause, 0);
  InstallToStringTag(V, 'Atomics');
end;

end.
