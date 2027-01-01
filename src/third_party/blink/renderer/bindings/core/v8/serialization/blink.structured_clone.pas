{ blink.structured_clone - copies a value of one page for another one. After Chromium 150's
  third_party/blink/renderer/bindings/core/v8/serialization, v8/src/objects/value-serializer.* and the HTML standard.
  Copyright 2010 Google Inc., 2016 The Chromium Authors and the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: the copy is made at once, without bytes between the two, as all pages are in one program. }
unit blink.structured_clone;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.script_wrappable, blink.v8_binding;

type
  TWrappableArray = array of TScriptWrappable;

{ What is in Transfer moves: an array of a script, or undefined. It throws, so it is to be called in RunInRealm of the
  page that Value is of. Moved: the objects of the browser that came over, in the order of Transfer }
function StructuredClone(Value: TTagged; Target: TRealm; Transfer: TTagged; out Moved: TWrappableArray): TTagged;
  overload;
function StructuredClone(Value: TTagged; Target: TRealm): TTagged; overload;

type
  { a copy of an object of the browser for the other page; nil if it is not one that this function knows. It may throw }
  TCloneFunction = function(Obj: TScriptWrappable; Target: TRealm): TScriptWrappable;
  TCanMoveFunction = function(Obj: TScriptWrappable): Boolean;

procedure AddCloner(F: TCloneFunction);
{ F moves those that Can says it can, and makes them useless where they were. nil if they are so already }
procedure AddMover(Can: TCanMoveFunction; F: TCloneFunction);
{ for these functions: copies V, which is a part of the object }
function CloneWithin(V: TTagged): TTagged;

implementation

uses
  SysUtils, v8.isolate, v8.contexts, v8.roots, v8.execution, v8.elements_kind, v8.js_objects, v8.js_array_buffer,
    v8.messages,
  v8.object_, v8.ordered_hash_table, v8.string_;

type
  { What is needed on the way through one value. }
  TCloner = record
    Target: TRealm;
    { A Map of a script from each object that was seen to its copy. An object that is there twice is copied once, and
      one that contains itself does not go on forever. }
    Seen: TTagged;
  end;

type
  PCloner = ^TCloner;

var
  { What kinds of objects of the browser can be copied and moved. Each unit adds its own. }
  Cloners, Movers: array of TCloneFunction;
  CanMove: array of TCanMoveFunction;
  { while a value is copied }
  Current: PCloner;

{ Called once by each unit that has such objects, before any page runs. }
procedure AddCloner(F: TCloneFunction);
begin
  SetLength(Cloners, Length(Cloners) + 1);
  Cloners[High(Cloners)] := F;
end;

procedure AddMover(Can: TCanMoveFunction; F: TCloneFunction);
begin
  SetLength(Movers, Length(Movers) + 1);
  Movers[High(Movers)] := F;
  SetLength(CanMove, Length(Movers));
  CanMove[High(CanMove)] := Can;
end;

{ The number of the function that can move Obj. }
function MoverOf(Obj: TScriptWrappable): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(CanMove) do
    if CanMove[I](Obj) then
      Exit(I);
  Result := -1;
end;

{ What every value gets that cannot be copied. }
procedure Refuse(const Why: UnicodeString);
begin
  Throw(NewDOMException(TDOMExceptionCode.kDataCloneError, Why));
end;

{ Runs P in the page that gets the copy, so that plain objects have the prototypes of that page. What P throws goes on.
  }
procedure InTarget(const C: TCloner; P: TNestedProcedure);
var
  IsDone: Boolean;
begin
  IsDone := RunInRealm(C.Target, P);
  if not IsDone then
    Rethrow;
end;

{ Makes an object with one of the constructors that belong to the language itself, as the other page has it. A script
  cannot have replaced it. }
function ConstructIn(const C: TCloner; Slot: TNativeSlot; const Args: array of TTagged): TTagged;
var
  F: TTagged;
begin
  F := NativeOf(C.Target.Context, Slot);
  Result := Construct(F, Args);
end;

function Clone(const C: TCloner; V: TTagged): TTagged; forward;

{ An object of the browser may have values of a script in it. }
function CloneWithin(V: TTagged): TTagged;
begin
  Result := Clone(Current^, V);
end;

{ Copies what a script would find with Object.keys. Reading a value may call a getter, which may change the object. }
procedure CopyProperties(const C: TCloner; V, Copy: TTagged);
var
  Keys, Key: TTagged;
  I: LongInt;
  D: TPropertyDescriptor;
begin
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    { a getter may have taken it away }
    if (I > 0) and not GetOwnPropertyDescriptor(V, ToPropertyKey(Key), D) then
      Continue;
    CreateDataProperty(Copy, ToPropertyKey(Key), Clone(C, GetProperty(V, ToPropertyKey(Key), V)),
      TShouldThrow.kDontThrow);
  end;
end;

{ Copies the bytes. One that is shared between threads cannot be copied, and one that has moved away has nothing in it.
  }
function CloneBuffer(const C: TCloner; V: TTagged): TTagged;
var
  B: PJSArrayBuffer;
  Args: array[0..1] of TTagged;
begin
  B := PJSArrayBuffer(At(V));
  if IsSharedBuffer(V) then
    Refuse('#<SharedArrayBuffer> could not be cloned.');
  if IsDetached(V) then
    Refuse('An ArrayBuffer is detached and could not be cloned.');
  Args[0] := B.ByteLength;
  { Its size may still change afterwards, up to the same limit. }
  if IsResizable(V) then
  begin
    Args[1] := NewObject;
    SetField(Args[1], 'maxByteLength', B.MaxByteLength);
    Result := ConstructIn(C, TNativeSlot.sArrayBufferFunction, Args);
  end
  else
    Result := ConstructIn(C, TNativeSlot.sArrayBufferFunction, [Args[0]]);
  if BufferLength(V) > 0 then
    Move(BufferData(V)^, BufferData(Result)^, BufferLength(V));
end;

{ A view of a buffer. The buffer is copied, too, as a whole and only once if there are more views of it. }
function CloneView(const C: TCloner; V: TTagged): TTagged;
var
  T: PJSTypedArray;
  Buffer: TTagged;
  Slot: TNativeSlot;
begin
  { The address of the object is asked for again behind each call that may run a script, as the garbage collector may
    have moved it. }
  T := PJSTypedArray(At(V));
  if IsOutOfBounds(V) then
    Refuse('An ArrayBufferView is out of bounds and could not be cloned.');
  Buffer := Clone(C, T.Buffer);
  T := PJSTypedArray(At(V));
  { The constructor that makes the same kind of view. }
  if TypeOf(V) = TInstanceType.JS_DATA_VIEW then
    Slot := TNativeSlot.sDataViewFunction
  else
    case KindOf(V) of
      TElementsKind.UINT8_ELEMENTS: Slot := TNativeSlot.sUint8Array;
      TElementsKind.INT8_ELEMENTS: Slot := TNativeSlot.sInt8Array;
      TElementsKind.UINT16_ELEMENTS: Slot := TNativeSlot.sUint16Array;
      TElementsKind.INT16_ELEMENTS: Slot := TNativeSlot.sInt16Array;
      TElementsKind.UINT32_ELEMENTS: Slot := TNativeSlot.sUint32Array;
      TElementsKind.INT32_ELEMENTS: Slot := TNativeSlot.sInt32Array;
      TElementsKind.BIGUINT64_ELEMENTS: Slot := TNativeSlot.sBigUint64Array;
      TElementsKind.BIGINT64_ELEMENTS: Slot := TNativeSlot.sBigInt64Array;
      TElementsKind.UINT8_CLAMPED_ELEMENTS: Slot := TNativeSlot.sUint8ClampedArray;
      TElementsKind.FLOAT32_ELEMENTS: Slot := TNativeSlot.sFloat32Array;
      TElementsKind.FLOAT64_ELEMENTS: Slot := TNativeSlot.sFloat64Array;
    else
      Slot := TNativeSlot.sFloat16Array;
    end;
  { A view without a length goes to the end of its buffer, whatever its size. }
  if T.Length = UndefinedValue then
    Exit(ConstructIn(C, Slot, [Buffer, T.ByteOffset]));
  if TypeOf(V) = TInstanceType.JS_DATA_VIEW then
    Result := ConstructIn(C, Slot, [Buffer, T.ByteOffset, T.ByteLength])
  else
    Result := ConstructIn(C, Slot, [Buffer, T.ByteOffset, T.Length]);
end;

{ An error keeps its kind, its message, its cause and where it happened, but nothing else that a script has put into it.
  }
function CloneError(const C: TCloner; V: TTagged): TTagged;
var
  Name, Message, Stack, Made: TTagged;
  Kind: TErrorKind;
  D: TPropertyDescriptor;
  S: UnicodeString;
  Has: Boolean;

  procedure Make;
  begin
    Made := ConstructError(ErrorFunction(Kind), UndefinedValue, Message, UndefinedValue);
  end;

begin
  Kind := TErrorKind.kError;
  Name := GetProperty(V, InternalizeAscii('name'));
  if Name <> UndefinedValue then
  begin
    { The kind is what name says. Other names than these are an Error. }
    S := ToUnicodeString(ToString(Name));
    if S = 'EvalError' then
      Kind := TErrorKind.kEvalError
    else if S = 'RangeError' then
      Kind := TErrorKind.kRangeError
    else if S = 'ReferenceError' then
      Kind := TErrorKind.kReferenceError
    else if S = 'SyntaxError' then
      Kind := TErrorKind.kSyntaxError
    else if S = 'TypeError' then
      Kind := TErrorKind.kTypeError
    else if S = 'URIError' then
      Kind := TErrorKind.kURIError;
  end;
  Message := UndefinedValue;
  { The message only counts if it is a value of the error itself, and no getter. }
  if GetOwnPropertyDescriptor(V, KeyOfName(InternalizeAscii('message')), D) and D.IsData then
    Message := ToString(D.Value);
  Stack := GetProperty(V, InternalizeAscii('stack'));
  InTarget(C, Make);
  Result := Made;
  if IsString(Stack) then
    PutProperty(Result, InternalizeAscii('stack'), Stack);
  { Before its cause, as that may be the error itself. }
  PutEntry(C.Seen, V, Result);
  Has := GetOwnPropertyDescriptor(V, KeyOfName(InternalizeAscii('cause')), D);
  if Has then
    DefineProperty(Result, InternalizeAscii('cause'), Clone(C, GetProperty(V, InternalizeAscii('cause'))));
end;

{ Copies any value. What is not an object is the same everywhere, so it needs no copy. }
function Clone(const C: TCloner; V: TTagged): TTagged;
var
  P: PTagged;
  Copy, Table, Key, Item, Pairs: TTagged;
  I: LongInt;
  Obj: TScriptWrappable;
  Length_: LongWord;

  { Before anything within it is copied. }
  procedure Remember;
  begin
    PutEntry(C.Seen, V, Copy);
  end;

  procedure MakePlain;
  begin
    if IsArray(V) then
      Copy := NewArray([])
    else
      Copy := NewObject;
  end;

  { An object around a number or a text, as new Number(1) gives. }
  procedure MakeWrapper;
  begin
    Copy := ToObject(PJSPrimitiveWrapper(At(V)).Value);
  end;

begin
  { Values may lie in each other very deeply. That is an error of the script and must not end the program. }
  CheckStack;
  if not IsReceiver(V) then
  begin
    { A symbol belongs to the page that made it. }
    if (V and 1 <> 0) and (TypeOf(V) = TInstanceType.SYMBOL) then
      Refuse(ToUnicodeString(DescribeValue(V)) + ' could not be cloned.');
    Exit(V);
  end;
  { It was there already. }
  P := FindEntry(PJSCollection(At(C.Seen)).Table, V);
  if P <> nil then
    Exit(P^);
  Copy := UndefinedValue;
  { An object of the browser: whoever knows its kind makes the copy. }
  Obj := Unwrap(V);
  if Obj <> nil then
  begin
    if Obj is TDOMException then
    begin
      Result := C.Target.Wrap(TDOMException.CopyOf(TDOMException(Obj)));
      Copy := Result;
      Remember;
      Exit;
    end;
    Obj := nil;
    Current := @C;
    for I := 0 to High(Cloners) do
      if Obj = nil then
        Obj := Cloners[I](Unwrap(V), C.Target);
    if Obj = nil then
      Refuse(ToUnicodeString(DescribeValue(V)) + ' could not be cloned.');
    Copy := C.Target.Wrap(Obj);
    Remember;
    Exit(Copy);
  end;
  { Functions belong to their page, with all that they can see. A proxy could be anything. }
  if IsCallable(V) or (TypeOf(V) in [TInstanceType.JS_PROXY]) then
    Refuse(ToUnicodeString(DescribeValue(V)) + ' could not be cloned.');
  if IsErrorObject(V) then
    Exit(CloneError(C, V));
  { What is left are objects of the language. }
  case TypeOf(V) of
    TInstanceType.JS_PRIMITIVE_WRAPPER:
      begin
        if (PJSPrimitiveWrapper(At(V)).Value and 1 <> 0) and
          (TypeOf(PJSPrimitiveWrapper(At(V)).Value) = TInstanceType.SYMBOL) then
          Refuse('Object(Symbol) could not be cloned.');
        InTarget(C, MakeWrapper);
        Remember;
      end;
    { A date is a number. }
    TInstanceType.JS_DATE:
      begin
        Copy := ConstructIn(C, TNativeSlot.sDateFunction, [PJSPrimitiveWrapper(At(V)).Value]);
        Remember;
      end;
    { A regular expression is made again from its text. Where it had last looked is not copied. }
    TInstanceType.JS_REG_EXP:
      begin
        Copy := ConstructIn(C, TNativeSlot.sRegExpFunction, [PJSRegExp(At(V)).Source,
          GetProperty(V, InternalizeAscii('flags'))]);
        Remember;
      end;
    TInstanceType.JS_ARRAY_BUFFER, TInstanceType.JS_SHARED_ARRAY_BUFFER:
      begin
        Copy := CloneBuffer(C, V);
        Remember;
      end;
    TInstanceType.JS_TYPED_ARRAY, TInstanceType.JS_DATA_VIEW:
      begin
        Copy := CloneView(C, V);
        Remember;
      end;
    TInstanceType.JS_MAP, TInstanceType.JS_SET:
      begin
        if TypeOf(V) = TInstanceType.JS_MAP then
          Copy := ConstructIn(C, TNativeSlot.sMapFunction, [])
        else
          Copy := ConstructIn(C, TNativeSlot.sSetFunction, []);
        Remember;
        { as it is now: getters may change it }
        Pairs := NewArray([]);
        Table := PJSCollection(At(V)).Table;
        { Now the copies go in. The keys of a set are its values. }
        I := 0;
        while NextEntry(Table, I, Key, Item) do
        begin
          ArrayPush(Pairs, Key);
          ArrayPush(Pairs, Item);
        end;
        I := 0;
        Length_ := ArrayLength(Pairs);
        while I < Length_ do
        begin
          Key := Clone(C, GetElement(Pairs, I));
          if TypeOf(V) = TInstanceType.JS_MAP then
            PutEntry(Copy, Key, Clone(C, GetElement(Pairs, I + 1)))
          else
            PutEntry(Copy, Key, Key);
          Inc(I, 2);
        end;
        CopyProperties(C, V, Copy);
      end;
    { Plain objects and lists. Those of a class lose it: only the properties are copied. }
    TInstanceType.JS_OBJECT, TInstanceType.JS_ARRAY, TInstanceType.JS_ARGUMENTS_OBJECT:
      begin
        InTarget(C, MakePlain);
        Remember;
        { The length first, as there may be gaps at the end. }
        if IsArray(V) then
          SetArrayLength(Copy, ArrayLength(V));
        CopyProperties(C, V, Copy);
      end;
  else
    Refuse(ToUnicodeString(DescribeValue(V)) + ' could not be cloned.');
  end;
  Result := Copy;
end;

{ Copies Value for the page Target. First everything in Transfer is checked, then the ports and the like move, then the
  value is copied, and in the end the buffers in Transfer lose their contents. }
function StructuredClone(Value: TTagged; Target: TRealm; Transfer: TTagged; out Moved: TWrappableArray): TTagged;
var
  C: TCloner;
  I: LongInt;
  V: TTagged;
  Obj, Copy: TScriptWrappable;
  IsPossible: Boolean;
begin
  Moved := nil;
  C.Target := Target;
  C.Seen := Construct(NativeOf(CurrentNativeContext, TNativeSlot.sMapFunction), []);
  if Transfer <> UndefinedValue then
  begin
    for I := 0 to LongInt(ArrayLength(Transfer)) - 1 do
    begin
      V := GetElement(Transfer, I);
      Obj := Unwrap(V);
      IsPossible := False;
      { Only buffers and what a function can move. }
      if Obj <> nil then
        IsPossible := MoverOf(Obj) >= 0
      else if IsReceiver(V) then
        IsPossible := TypeOf(V) = TInstanceType.JS_ARRAY_BUFFER;
      if not IsPossible then
        Refuse('Value at index ' + UnicodeString(IntToStr(I)) + ' does not have a transferable type.');
      if FindEntry(PJSCollection(At(C.Seen)).Table, V) <> nil then
        Refuse('Object at index ' + UnicodeString(IntToStr(I)) + ' is a duplicate of an earlier one.');
      if (Obj = nil) and IsDetached(V) then
        Refuse('An ArrayBuffer is detached and could not be cloned.');
      { it is not copied where it is found, but moves in the end }
      PutEntry(C.Seen, V, UndefinedValue);
    end;
    { All are good. Now they move, and where the value has them, their copies come in. }
    for I := 0 to LongInt(ArrayLength(Transfer)) - 1 do
    begin
      V := GetElement(Transfer, I);
      Obj := Unwrap(V);
      if Obj <> nil then
      begin
        Copy := Movers[MoverOf(Obj)](Obj, Target);
        if Copy = nil then
          Refuse('A port is neutered and could not be cloned.');
        SetLength(Moved, Length(Moved) + 1);
        Moved[High(Moved)] := Copy;
        PutEntry(C.Seen, V, Target.Wrap(Copy));
      end
      else
      begin
        { with its contents once all is copied }
        PutEntry(C.Seen, V, CloneBuffer(C, V));
      end;
    end;
  end;
  Result := Clone(C, Value);
  if Transfer = UndefinedValue then
    Exit;
  { The buffers. They are useless from here on for the page that has sent them. }
  for I := 0 to LongInt(ArrayLength(Transfer)) - 1 do
  begin
    V := GetElement(Transfer, I);
    if (Unwrap(V) <> nil) or IsDetached(V) then
      Continue;
    { a getter may have changed what is in it }
    if BufferLength(V) = BufferLength(FindEntry(PJSCollection(At(C.Seen)).Table, V)^) then
      if BufferLength(V) > 0 then
        Move(BufferData(V)^, BufferData(FindEntry(PJSCollection(At(C.Seen)).Table, V)^)^, BufferLength(V));
    DetachBuffer(V);
  end;
end;

{ Without anything that moves. }
function StructuredClone(Value: TTagged; Target: TRealm): TTagged;
var
  Moved: TWrappableArray;
begin
  Result := StructuredClone(Value, Target, UndefinedValue, Moved);
end;

end.
