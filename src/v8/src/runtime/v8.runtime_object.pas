{ v8.runtime_object - operators and properties, for what the interpreter does not do at once. After Chromium 150's
  v8/src/runtime/runtime-object.cc, runtime-operators.cc, runtime-forin.cc and parts of
  v8/src/codegen/code-stub-assembler.cc. Copyright 2014 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }
unit v8.runtime_object;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.bytecodes;

const
  { of DefineKeyed }
  kSetFunctionName = 1;

{ --- operators --- }

function Increment(V: TTagged; By: LongInt): TTagged;
function Negate(V: TTagged): TTagged;
function BitwiseNot(V: TTagged): TTagged;
function HasTypeOf(V: TTagged; Flag: TTypeOfFlag): Boolean;
{ Key in V, also for names with # }
function TestIn(Key, V: TTagged): Boolean;
function ToName(V: TTagged): TTagged;

{ --- properties --- }

{ also for names with #, which must not be there yet }
procedure DefineKeyed(V, Key, Value: TTagged; Flags: LongInt);
procedure DefineKeyedInLiteral(V, Key, Value: TTagged; Flags: LongInt);
function DeleteKeyed(V, Key: TTagged; IsStrict: Boolean): TTagged;

{ --- loops --- }

{ the map if that says all there is about V, or else a list of keys }
function ForInEnumerate(V: TTagged): TTagged;
function ForInKeys(MapOrKeys: TTagged): TTagged;
{ the hole at the end }
function ForOfNext(Iterator, Next: TTagged): TTagged;
function GetIterator(V: TTagged; Slot: PTagged): TTagged;

implementation

uses
  v8.bigint, v8.contexts, v8.dictionary, v8.execution, v8.ic, v8.isolate, v8.iterator, v8.js_objects, v8.map,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.runtime_literals;

{ --- operators --- }

function Increment(V: TTagged; By: LongInt): TTagged;
begin
  V := ToNumeric(V);
  if IsBigInt(V) then
    Result := BigIntAdd(V, BigIntFromInt64(By))
  else
    Result := NewNumber(NumberValue(V) + By);
end;

function Negate(V: TTagged): TTagged;
begin
  V := ToNumeric(V);
  if IsBigInt(V) then
    Result := BigIntNegate(V)
  else
    Result := NewNumber(-NumberValue(V));
end;

function BitwiseNot(V: TTagged): TTagged;
begin
  V := ToNumeric(V);
  if IsBigInt(V) then
    Result := BigIntNot(V)
  else
    Result := NewNumberFromInt(not ToInt32(V));
end;

function HasTypeOf(V: TTagged; Flag: TTypeOfFlag): Boolean;
begin
  case Flag of
    TTypeOfFlag.kNumber: Result := IsNumber(V);
    TTypeOfFlag.kString: Result := IsString(V);
    TTypeOfFlag.kSymbol: Result := HasType(V, TInstanceType.SYMBOL);
    TTypeOfFlag.kBoolean: Result := IsBoolean(V);
    TTypeOfFlag.kBigInt: Result := HasType(V, TInstanceType.BIGINT);
    TTypeOfFlag.kUndefined: Result := (V <> NullValue) and IsNullish(V);
    TTypeOfFlag.kFunction: Result := IsCallable(V) and not IsNullish(V);
    TTypeOfFlag.kObject: Result := (V = NullValue) or IsReceiver(V) and not IsCallable(V) and not IsNullish(V);
  else
    Result := False;
  end;
end;

function TestIn(Key, V: TTagged): Boolean;
var
  P: TOwnProperty;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kInvalidInOperatorUse, Key, V);
  if HasType(Key, TInstanceType.SYMBOL) and (PSymbol(At(Key)).Flags and kSymbolIsPrivate <> 0) then
    Exit(GetOwn(V, KeyOfName(Key), P));
  Result := HasProperty(V, ToPropertyKey(Key));
end;

function ToName(V: TTagged): TTagged;
begin
  if IsName(V) then
    Exit(V);
  V := ToPrimitive(V, TPrimitiveHint.kString);
  if IsName(V) then
    Result := V
  else
    Result := ToString(V);
end;

{ --- properties --- }

procedure DefineKeyed(V, Key, Value: TTagged; Flags: LongInt);
begin
  if Flags and kSetFunctionName <> 0 then
    SetFunctionName(Value, KeyToValue(ToPropertyKey(Key)));
  if HasType(Key, TInstanceType.SYMBOL) and (PSymbol(At(Key)).Flags and kSymbolIsPrivate <> 0) then
    DefinePrivate(V, Key, Value)
  else
    DefineKeyedOwn(V, Key, Value);
end;

procedure DefineKeyedInLiteral(V, Key, Value: TTagged; Flags: LongInt);
var
  K: TPropertyKey;
begin
  K := ToPropertyKey(Key);
  if Flags and kSetFunctionName <> 0 then
    SetFunctionName(Value, KeyToValue(K));
  SetOwnProperty(V, K, Value, kNoAttributes);
end;

function DeleteKeyed(V, Key: TTagged; IsStrict: Boolean): TTagged;
begin
  if IsNullOrUndefined(V) then
    V := ToObject(V);
  V := ToObject(V);
  Result := ToBoolean_(DeleteProperty(V, ToPropertyKey(Key), TShouldThrow(Ord(IsStrict))));
end;

{ --- loops --- }

function ForInEnumerate(V: TTagged): TTagged;
var
  Map: PMap;
begin
  Map := MapOf(V);
  if (Map.InstanceType > LAST_SPECIAL_RECEIVER) and not (TMapFlag.kIsDictionaryMap in Map.Flags) and
    (JSObject(V).Elements = EmptyFixedArray) and ArePrototypesNotEnumerable(V) then
    Result := JSObject(V).Map
  else
    Result := EnumerableKeys(V);
end;

function ForInKeys(MapOrKeys: TTagged): TTagged;
var
  Map: PMap;
  D: PFixedArray;
  I, Count: LongInt;
begin
  if TypeOf(MapOrKeys) <> TInstanceType.MAP then
    Exit(MapOrKeys);
  Map := At(MapOrKeys);
  D := FixedArray(Map.Descriptors);
  if Map.OwnDescriptorCount = 0 then
    Exit(EmptyFixedArray);
  Result := NewFixedArray(Map.OwnDescriptorCount);
  Count := 0;
  for I := 0 to Map.OwnDescriptorCount - 1 do
    if (DetailsAttributes(DescriptorDetails(D, I)) and kDontEnum = 0) and
      (TypeOf(DescriptorKey(D, I)) <> TInstanceType.SYMBOL) then
    begin
      FixedArray(Result).Items[Count] := DescriptorKey(D, I);
      Inc(Count);
    end;
  if Count < Map.OwnDescriptorCount then
    Result := CopyFixedArray(Result, Count, Count);
end;

function ForOfNext(Iterator, Next: TTagged): TTagged;
var
  R: TIteratorRecord;
begin
  R.Iterator := Iterator;
  R.Next := Next;
  if not IteratorStep(R, Result) then
    Result := TheHoleValue;
end;

function GetIterator(V: TTagged; Slot: PTagged): TTagged;
var
  Method: TTagged;
begin
  if IsNullOrUndefined(V) then
    ThrowNotIterable(V);
  Method := LoadNamed(V, Sym[yIterator], Slot);
  if (Method = Native(TNativeSlot.sArrayProtoValues)) and IsReceiver(V) then
    Exit(NewArrayIterator(V, kIterateValues));
  if not IsCallable(Method) then
    ThrowNotIterable(V);
  Result := Call(Method, V);
  if not IsReceiver(Result) then
    ThrowTypeError(TMessageTemplate.kSymbolIteratorInvalid);
end;

end.
