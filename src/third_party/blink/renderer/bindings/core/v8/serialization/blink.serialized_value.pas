{ blink.serialized_value - a value of a page as bytes, for a page in another process. After Chromium 150's
  v8/src/objects/value-serializer.* and third_party/blink/renderer/bindings/core/v8/serialization. Copyright 2016 The
  Chromium Authors and the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here: the bytes are others than those of V8, as nobody else ever reads them. What is written has
  been through StructuredClone already. So there are no getters in it that could change something meanwhile, and
  nothing that cannot be copied.

  The bytes may come from a process that somebody else has taken hold of. So nothing in them is believed: whatever does
  not fit makes the whole value fail. }
unit blink.serialized_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.script_wrappable;

type
  TWrappables = array of TScriptWrappable;

  { Something of the browser as bytes. Name says what it is. False if Obj is nothing that this function knows }
  TPackFunction = function(Obj: TScriptWrappable; out Name, Bytes: RawByteString): Boolean;
  { the way back. nil if the bytes are no good }
  TUnpackFunction = function(const Bytes: RawByteString): TScriptWrappable;

{ Value is a copy that StructuredClone has made. Extra: what is not copied but has moved, such as ports. Only its number
  is written. False if there is something in it that has no bytes }
function SerializeValue(Value: TTagged; const Extra: TWrappables; out Bytes: RawByteString): Boolean;
{ Makes the value in the page whose realm is running. Extra has what goes where SerializeValue has written numbers. It
  may throw. False if the bytes are no good }
function DeserializeValue(const Bytes: RawByteString; const Extra: TWrappables; out Value: TTagged): Boolean;
{ for units whose objects can be sent }
procedure AddPacker(Pack: TPackFunction; const Name: RawByteString; Unpack: TUnpackFunction);

implementation

uses
  Math, v8.isolate, v8.contexts, v8.roots, v8.bigint, v8.execution, v8.elements_kind, v8.js_objects, v8.js_array_buffer,
  v8.messages, v8.object_, v8.ordered_hash_table, v8.string_, blink.v8_binding;

type
  { what comes next in the bytes }
  TTag = (kUndefined, kNull, kTrue, kFalse, kNumber, kText, kBigInt, kAgain, kExtra, kObject, kArray, kDate, kRegExp,
    kWrapper, kMap, kSet, kBuffer, kView, kError, kDOMException, kOther, kEnd);

  TWriter = record
    Bytes: RawByteString;
    Length_: SizeInt;
    { from each object to its number, in a Map }
    Seen: TTagged;
    Count: LongInt;
    Extra: TWrappables;
    { something has no bytes }
    HasFailed: Boolean;
    procedure Put(const Data; Size: SizeInt);
    procedure PutTag(Tag: TTag);
    procedure PutInt(Value: Int64);
    procedure PutText(const S: UnicodeString);
    procedure PutBytes(const S: RawByteString);
    procedure PutProperties(V: TTagged);
    procedure PutValue(V: TTagged);
  end;

  TReader = record
    Bytes: RawByteString;
    At_: SizeInt;
    { all objects in the order of their numbers, in an Array }
    Seen: TTagged;
    Count: LongInt;
    Extra: TWrappables;
    IsBad: Boolean;
    procedure Get(out Data; Size: SizeInt);
    function GetTag: TTag;
    function GetInt: Int64;
    { how many of something there are, each of which takes at least one byte }
    function GetCount: SizeInt;
    function GetText: UnicodeString;
    function GetBytes: RawByteString;
    procedure Note(V: TTagged);
    procedure GetProperties(Obj: TTagged);
    function GetValue: TTagged;
  end;

var
  Packers: array of record
    Pack: TPackFunction;
    Name: RawByteString;
    Unpack: TUnpackFunction;
  end;

procedure AddPacker(Pack: TPackFunction; const Name: RawByteString; Unpack: TUnpackFunction);
begin
  SetLength(Packers, Length(Packers) + 1);
  Packers[High(Packers)].Pack := Pack;
  Packers[High(Packers)].Name := Name;
  Packers[High(Packers)].Unpack := Unpack;
end;

const
  { for each kind of view the constructor that makes it, by number. The first one is a DataView }
  kViews: array[0..12] of TNativeSlot = (TNativeSlot.sDataViewFunction, TNativeSlot.sUint8Array,
    TNativeSlot.sInt8Array, TNativeSlot.sUint16Array, TNativeSlot.sInt16Array, TNativeSlot.sUint32Array,
    TNativeSlot.sInt32Array, TNativeSlot.sBigUint64Array, TNativeSlot.sBigInt64Array, TNativeSlot.sUint8ClampedArray,
    TNativeSlot.sFloat32Array, TNativeSlot.sFloat64Array, TNativeSlot.sFloat16Array);
  kKinds: array[1..12] of TElementsKind = (TElementsKind.UINT8_ELEMENTS, TElementsKind.INT8_ELEMENTS,
    TElementsKind.UINT16_ELEMENTS, TElementsKind.INT16_ELEMENTS, TElementsKind.UINT32_ELEMENTS,
    TElementsKind.INT32_ELEMENTS, TElementsKind.BIGUINT64_ELEMENTS, TElementsKind.BIGINT64_ELEMENTS,
    TElementsKind.UINT8_CLAMPED_ELEMENTS, TElementsKind.FLOAT32_ELEMENTS, TElementsKind.FLOAT64_ELEMENTS,
    TElementsKind.FLOAT16_ELEMENTS);

{ --- writing --- }

procedure TWriter.Put(const Data; Size: SizeInt);
begin
  if Length_ + Size > Length(Bytes) then
    SetLength(Bytes, (Length_ + Size) * 2 + 64);
  if Size > 0 then
    Move(Data, Bytes[Length_ + 1], Size);
  Inc(Length_, Size);
end;

procedure TWriter.PutTag(Tag: TTag);
var
  B: Byte;
begin
  B := Ord(Tag);
  Put(B, 1);
end;

procedure TWriter.PutInt(Value: Int64);
begin
  Put(Value, SizeOf(Value));
end;

procedure TWriter.PutText(const S: UnicodeString);
begin
  PutInt(Length(S));
  Put(Pointer(S)^, Length(S) * 2);
end;

procedure TWriter.PutBytes(const S: RawByteString);
begin
  PutInt(Length(S));
  Put(Pointer(S)^, Length(S));
end;

{ The properties of a plain object, each with its name, and then kEnd. }
procedure TWriter.PutProperties(V: TTagged);
var
  Keys, Key: TTagged;
  I: LongInt;
begin
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    PutTag(TTag.kText);
    PutText(ToUnicodeString(ToString(Key)));
    PutValue(GetProperty(V, ToPropertyKey(Key), V));
  end;
  PutTag(TTag.kEnd);
end;

procedure TWriter.PutValue(V: TTagged);
var
  P: PTagged;
  Table, Key, Item: TTagged;
  Obj: TScriptWrappable;
  D: Double;
  I: LongInt;
  Name, Data: RawByteString;
  T: PJSTypedArray;
begin
  CheckStack;
  if V = UndefinedValue then PutTag(TTag.kUndefined)
  else if V = NullValue then PutTag(TTag.kNull)
  else if V = TrueValue then PutTag(TTag.kTrue)
  else if V = FalseValue then PutTag(TTag.kFalse)
  else if IsNumber(V) then
  begin
    PutTag(TTag.kNumber);
    D := NumberValue(V);
    Put(D, SizeOf(D));
  end
  else if IsString(V) then
  begin
    PutTag(TTag.kText);
    PutText(ToUnicodeString(V));
  end
  else if IsBigInt(V) then
  begin
    PutTag(TTag.kBigInt);
    PutText(ToUnicodeString(BigIntToString(V)));
  end
  else if not IsReceiver(V) then HasFailed := True;
  if not IsReceiver(V) then
    Exit;
  Obj := Unwrap(V);
  for I := 0 to High(Extra) do
    if (Obj <> nil) and (Extra[I] = Obj) then
    begin
      PutTag(TTag.kExtra);
      PutInt(I);
      Exit;
    end;
  { An object that was there already is only its number. }
  P := FindEntry(PJSCollection(At(Seen)).Table, V);
  if P <> nil then
  begin
    PutTag(TTag.kAgain);
    PutInt(Round(NumberValue(P^)));
    Exit;
  end;
  PutEntry(Seen, V, NewNumber(Count));
  Inc(Count);
  if Obj is TDOMException then
  begin
    PutTag(TTag.kDOMException);
    PutText(TDOMException(Obj).Name);
    PutText(TDOMException(Obj).Message);
    PutInt(TDOMException(Obj).Code);
    Exit;
  end;
  if Obj <> nil then
  begin
    for I := 0 to High(Packers) do
      if Packers[I].Pack(Obj, Name, Data) then
      begin
        PutTag(TTag.kOther);
        PutBytes(Name);
        PutBytes(Data);
        Exit;
      end;
    HasFailed := True;
    Exit;
  end;
  if IsErrorObject(V) then
  begin
    PutTag(TTag.kError);
    PutValue(GetProperty(V, InternalizeAscii('name')));
    PutValue(GetProperty(V, InternalizeAscii('message')));
    PutValue(GetProperty(V, InternalizeAscii('stack')));
    Key := InternalizeAscii('cause');
    if HasOwnProperty(V, KeyOfName(Key)) then PutValue(GetProperty(V, Key))
    else PutTag(TTag.kEnd);
    Exit;
  end;
  case TypeOf(V) of
    TInstanceType.JS_PRIMITIVE_WRAPPER:
      begin
        PutTag(TTag.kWrapper);
        PutValue(PJSPrimitiveWrapper(At(V)).Value);
      end;
    TInstanceType.JS_DATE:
      begin
        PutTag(TTag.kDate);
        PutValue(PJSPrimitiveWrapper(At(V)).Value);
      end;
    TInstanceType.JS_REG_EXP:
      begin
        PutTag(TTag.kRegExp);
        PutValue(PJSRegExp(At(V)).Source);
        PutValue(GetProperty(V, InternalizeAscii('flags')));
      end;
    TInstanceType.JS_ARRAY_BUFFER:
      begin
        PutTag(TTag.kBuffer);
        if IsResizable(V) then PutInt(Round(NumberValue(PJSArrayBuffer(At(V)).MaxByteLength))) else PutInt(-1);
        PutInt(BufferLength(V));
        Put(BufferData(V)^, BufferLength(V));
      end;
    TInstanceType.JS_TYPED_ARRAY, TInstanceType.JS_DATA_VIEW:
      begin
        PutTag(TTag.kView);
        I := 0;
        if TypeOf(V) = TInstanceType.JS_TYPED_ARRAY then
        begin
          I := High(kKinds);
          while (I > 1) and (kKinds[I] <> KindOf(V)) do Dec(I);
        end;
        PutInt(I);
        T := PJSTypedArray(At(V));
        PutValue(T.ByteOffset);
        T := PJSTypedArray(At(V));
        if T.Length = UndefinedValue then PutValue(UndefinedValue)
        else if I = 0 then PutValue(T.ByteLength)
        else PutValue(T.Length);
        PutValue(PJSTypedArray(At(V)).Buffer);
      end;
    TInstanceType.JS_MAP, TInstanceType.JS_SET:
      begin
        if TypeOf(V) = TInstanceType.JS_MAP then PutTag(TTag.kMap) else PutTag(TTag.kSet);
        Table := PJSCollection(At(V)).Table;
        I := 0;
        while NextEntry(Table, I, Key, Item) do
        begin
          PutValue(Key);
          if TypeOf(V) = TInstanceType.JS_MAP then PutValue(Item);
        end;
        PutTag(TTag.kEnd);
        PutProperties(V);
      end;
    TInstanceType.JS_OBJECT:
      begin
        PutTag(TTag.kObject);
        PutProperties(V);
      end;
    TInstanceType.JS_ARRAY:
      begin
        PutTag(TTag.kArray);
        PutInt(ArrayLength(V));
        PutProperties(V);
      end;
  else
    HasFailed := True;
  end;
end;

function SerializeValue(Value: TTagged; const Extra: TWrappables; out Bytes: RawByteString): Boolean;
var
  W: TWriter;
begin
  W := Default(TWriter);
  W.Extra := Extra;
  W.Seen := Construct(NativeOf(CurrentNativeContext, TNativeSlot.sMapFunction), []);
  W.PutValue(Value);
  Result := not W.HasFailed;
  SetLength(W.Bytes, W.Length_);
  Bytes := W.Bytes;
end;

{ --- reading --- }

procedure TReader.Get(out Data; Size: SizeInt);
begin
  if IsBad or (Size < 0) or (Size > Length(Bytes) - At_) then
  begin
    IsBad := True;
    FillChar(Data, Size, 0);
    Exit;
  end;
  if Size > 0 then
    Move(Bytes[At_ + 1], Data, Size);
  Inc(At_, Size);
end;

function TReader.GetTag: TTag;
var
  B: Byte;
begin
  Get(B, 1);
  if B > Ord(High(TTag)) then
    IsBad := True;
  if IsBad then
    Exit(TTag.kEnd);
  Result := TTag(B);
end;

function TReader.GetInt: Int64;
begin
  Get(Result, SizeOf(Result));
end;

function TReader.GetCount: SizeInt;
var
  Value: Int64;
begin
  Value := GetInt;
  if (Value < 0) or (Value > Length(Bytes) - At_) then
  begin
    IsBad := True;
    Exit(0);
  end;
  Result := Value;
end;

function TReader.GetText: UnicodeString;
var
  N: SizeInt;
begin
  Result := '';
  N := GetCount;
  if N * 2 > Length(Bytes) - At_ then
    IsBad := True;
  if IsBad then
    Exit;
  SetLength(Result, N);
  Get(Pointer(Result)^, N * 2);
end;

function TReader.GetBytes: RawByteString;
var
  N: SizeInt;
begin
  Result := '';
  N := GetCount;
  if IsBad then
    Exit;
  SetLength(Result, N);
  Get(Pointer(Result)^, N);
end;

{ The numbers are those of PutValue: each object gets its own before anything within it is read. }
procedure TReader.Note(V: TTagged);
begin
  ArrayPush(Seen, V);
  Inc(Count);
end;

procedure TReader.GetProperties(Obj: TTagged);
var
  Key: TPropertyKey;
  Tag: TTag;
begin
  repeat
    Tag := GetTag;
    if Tag = TTag.kEnd then
      Exit;
    if Tag <> TTag.kText then
      IsBad := True;
    Key := ToPropertyKey(NewText(GetText));
    if IsBad then
      Exit;
    CreateDataProperty(Obj, Key, GetValue, TShouldThrow.kDontThrow);
  until IsBad;
end;

{ An object of the language, made with its own constructor, whatever scripts have put in its place. }
function New_(Slot: TNativeSlot; const Args: array of TTagged): TTagged;
begin
  Result := Construct(NativeOf(CurrentNativeContext, Slot), Args);
end;

function TReader.GetValue: TTagged;
var
  Tag: TTag;
  D: Double;
  N, Most: Int64;
  Name, Message, Stack, Options, A, B, C: TTagged;
  S: UnicodeString;
  Kind: TErrorKind;
  Obj: TScriptWrappable;
  I, Own: LongInt;
  Data: RawByteString;
begin
  CheckStack;
  Result := UndefinedValue;
  Tag := GetTag;
  case Tag of
    TTag.kUndefined: Exit;
    TTag.kNull: Exit(NullValue);
    TTag.kTrue: Exit(TrueValue);
    TTag.kFalse: Exit(FalseValue);
    TTag.kNumber:
      begin
        Get(D, SizeOf(D));
        { there are many ways to write something that is no number, and only one is meant }
        if D <> D then Exit(NanValue);
        Exit(NewNumber(D));
      end;
    TTag.kText: Exit(NewText(GetText));
    TTag.kBigInt:
      begin
        Result := StringToBigInt(NewText(GetText));
        if not IsBigInt(Result) then IsBad := True;
        Exit;
      end;
    TTag.kAgain, TTag.kExtra:
      begin
        N := GetInt;
        if Tag = TTag.kExtra then
        begin
          if (N < 0) or (N > High(Extra)) then IsBad := True else Result := WrapObject(Extra[N]);
        end
        else if (N < 0) or (N >= Count) then IsBad := True
        else Result := GetElement(Seen, N);
        Exit;
      end;
    TTag.kObject:
      begin
        Result := NewObject;
        Note(Result);
        GetProperties(Result);
      end;
    TTag.kArray:
      begin
        N := GetInt;
        if (N < 0) or (N > High(LongWord)) then IsBad := True;
        if IsBad then Exit;
        Result := NewArray([]);
        Note(Result);
        SetArrayLength(Result, N);
        GetProperties(Result);
      end;
    TTag.kDate, TTag.kWrapper:
      begin
        { what is in it is no object, so no number comes in between }
        A := GetValue;
        if IsBad or IsReceiver(A) or (A = UndefinedValue) or (A = NullValue) or
          (Tag = TTag.kDate) and not IsNumber(A) then
        begin
          IsBad := True;
          Exit;
        end;
        if Tag = TTag.kDate then Result := New_(TNativeSlot.sDateFunction, [A]) else Result := ToObject(A);
        Note(Result);
      end;
    TTag.kRegExp:
      begin
        A := GetValue;
        B := GetValue;
        if IsBad or not IsString(A) or not IsString(B) then
        begin
          IsBad := True;
          Exit;
        end;
        Result := New_(TNativeSlot.sRegExpFunction, [A, B]);
        Note(Result);
      end;
    TTag.kBuffer:
      begin
        Most := GetInt;
        N := GetCount;
        if (Most < -1) or (Most > 0) and (Most < N) or (Most > Int64(1) shl 32) then IsBad := True;
        if IsBad then Exit;
        if Most >= 0 then
        begin
          Options := NewObject;
          SetField(Options, 'maxByteLength', NewNumber(Most));
          Result := New_(TNativeSlot.sArrayBufferFunction, [NewNumber(N), Options]);
        end
        else Result := New_(TNativeSlot.sArrayBufferFunction, [NewNumber(N)]);
        if N > 0 then Get(BufferData(Result)^, N);
        Note(Result);
      end;
    TTag.kView:
      begin
        N := GetInt;
        if (N < 0) or (N > High(kViews)) then IsBad := True;
        { its own number comes before that of the buffer, which is read first all the same }
        Own := Count;
        Note(UndefinedValue);
        A := GetValue;
        B := GetValue;
        C := GetValue;
        if IsBad or not IsNumber(A) or not (IsNumber(B) or (B = UndefinedValue)) or not IsReceiver(C) or
          (TypeOf(C) <> TInstanceType.JS_ARRAY_BUFFER) then
        begin
          IsBad := True;
          Exit;
        end;
        { a place that is not in the buffer makes the constructor throw }
        if B = UndefinedValue then Result := New_(kViews[N], [C, A]) else Result := New_(kViews[N], [C, A, B]);
        PutProperty(Seen, ToPropertyKey(NewNumber(Own)), Result);
      end;
    TTag.kMap, TTag.kSet:
      begin
        if Tag = TTag.kMap then Result := New_(TNativeSlot.sMapFunction, [])
        else Result := New_(TNativeSlot.sSetFunction, []);
        Note(Result);
        while not IsBad and (Bytes[Min(At_ + 1, Length(Bytes))] <> AnsiChar(Ord(TTag.kEnd))) do
        begin
          A := GetValue;
          B := A;
          if Tag = TTag.kMap then B := GetValue;
          if not IsBad then PutEntry(Result, A, B);
        end;
        GetTag;
        GetProperties(Result);
      end;
    TTag.kError:
      begin
        Own := Count;
        Note(UndefinedValue);
        Name := GetValue;
        Message := GetValue;
        Stack := GetValue;
        if IsBad or not IsString(Name) then
        begin
          IsBad := True;
          Exit;
        end;
        Kind := TErrorKind.kError;
        S := ToUnicodeString(Name);
        if S = 'EvalError' then Kind := TErrorKind.kEvalError
        else if S = 'RangeError' then Kind := TErrorKind.kRangeError
        else if S = 'ReferenceError' then Kind := TErrorKind.kReferenceError
        else if S = 'SyntaxError' then Kind := TErrorKind.kSyntaxError
        else if S = 'TypeError' then Kind := TErrorKind.kTypeError
        else if S = 'URIError' then Kind := TErrorKind.kURIError;
        if not IsString(Message) then Message := UndefinedValue;
        Result := ConstructError(ErrorFunction(Kind), UndefinedValue, Message, UndefinedValue);
        if IsString(Stack) then PutProperty(Result, InternalizeAscii('stack'), Stack);
        PutProperty(Seen, ToPropertyKey(NewNumber(Own)), Result);
        { kEnd: it has no cause, which is not the same as one that is undefined }
        if IsBad or (At_ >= Length(Bytes)) then
        begin
          IsBad := True;
          Exit;
        end;
        if Bytes[At_ + 1] = AnsiChar(Ord(TTag.kEnd)) then GetTag
        else DefineProperty(Result, InternalizeAscii('cause'), GetValue);
      end;
    TTag.kDOMException:
      begin
        Obj := TDOMException.Create(TDOMExceptionCode.kDataCloneError, '');
        TDOMException(Obj).Name := GetText;
        TDOMException(Obj).Message := GetText;
        TDOMException(Obj).Code := Word(GetInt);
        Result := WrapObject(Obj);
        Note(Result);
      end;
    TTag.kOther:
      begin
        Data := GetBytes;
        Obj := nil;
        for I := 0 to High(Packers) do
          if Packers[I].Name = Data then
          begin
            Obj := Packers[I].Unpack(GetBytes);
            Break;
          end;
        if Obj = nil then IsBad := True else Result := WrapObject(Obj);
        Note(Result);
      end;
  else
    IsBad := True;
  end;
end;

function DeserializeValue(const Bytes: RawByteString; const Extra: TWrappables; out Value: TTagged): Boolean;
var
  R: TReader;
begin
  Value := UndefinedValue;
  R := Default(TReader);
  R.Bytes := Bytes;
  R.Extra := Extra;
  R.Seen := NewArray([]);
  Value := R.GetValue;
  Result := not R.IsBad and (R.At_ = Length(Bytes));
end;

end.
