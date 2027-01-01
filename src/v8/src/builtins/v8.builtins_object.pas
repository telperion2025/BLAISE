{ v8.builtins_object - Object, and what all objects have. After Chromium 150's v8/src/builtins/builtins-object.cc,
  builtins-object-gen.cc, object.tq, object-fromentries.tq and object-groupby.tq. Copyright 2016 the V8 project authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_object;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallObject;
{ what toString of Object.prototype gives }
function ObjectProtoToString(V: TTagged): TTagged;
{ a FIXED_ARRAY of the keys, each followed by an array. For Object.groupBy and Map.groupBy }
function GroupBy(Items, Callback: TTagged; IsForMap: Boolean): TTagged;

implementation

uses
  v8.builtins, v8.contexts, v8.dictionary, v8.execution, v8.install, v8.isolate, v8.iterator, v8.js_objects, v8.map,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.runtime_literals, v8.string_;

function ObjectConstructor(const A: TArguments): TTagged;
begin
  { a class that extends Object }
  if A.IsConstructCall and (A.NewTarget <> A.Callee) then
    Exit(NewObjectFromConstructor(A.Callee, A.NewTarget));
  if IsNullOrUndefined(A[0]) then
    Exit(NewPlainObject);
  Result := ToObject(A[0]);
end;

{ later ones win over earlier ones }
function ObjectAssign(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  Result := ToObject(A[0]);
  { null and undefined among them are passed over }
  for I := 1 to A.Count - 1 do
    CopyDataProperties(Result, A[I], nil, 0, True);
end;

{ a property as an object with value, writable and so on }
function DescriptorOrUndefined(V: TTagged; const Key: TPropertyKey): TTagged;
var
  D: TPropertyDescriptor;
begin
  if GetOwnPropertyDescriptor(V, Key, D) then
    Result := FromPropertyDescriptor(D)
  else
    Result := UndefinedValue;
end;

{ Object.getOwnPropertyDescriptor(object, key) }
function ObjectGetOwnPropertyDescriptor(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := ToObject(A[0]);
  Result := DescriptorOrUndefined(V, ToPropertyKey(A[1]));
end;

{ Object.getOwnPropertyDescriptors(object) }
function ObjectGetOwnPropertyDescriptors(const A: TArguments): TTagged;
var
  V, Keys, D: TTagged;
  I: LongInt;
begin
  V := ToObject(A[0]);
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  Result := NewPlainObject;
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    { a proxy can name a key and then have nothing for it }
    D := DescriptorOrUndefined(V, ToPropertyKey(FixedArray(Keys).Items[I]));
    if D <> UndefinedValue then
      CreateDataProperty(Result, ToPropertyKey(FixedArray(Keys).Items[I]), D, TShouldThrow.kThrowOnError);
  end;
end;

{ a list of the keys that pass the filter }
function KeysAsArray(V: TTagged; Filter: TKeyFilters): TTagged;
var
  Keys: TTagged;
begin
  { the elements of the result are the list itself }
  Keys := OwnPropertyKeys(ToObject(V), Filter);
  Result := NewArrayWithElements(Keys, FixedArray(Keys).Length);
end;

{ Object.getOwnPropertyNames(object), with those that for in does not show }
function ObjectGetOwnPropertyNames(const A: TArguments): TTagged;
begin
  Result := KeysAsArray(A[0], [TKeyFilter.kStrings]);
end;

{ Object.getOwnPropertySymbols(object) }
function ObjectGetOwnPropertySymbols(const A: TArguments): TTagged;
begin
  Result := KeysAsArray(A[0], [TKeyFilter.kSymbols]);
end;

{ Object.keys(object) }
function ObjectKeys(const A: TArguments): TTagged;
begin
  Result := KeysAsArray(A[0], [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
end;

{ values, or pairs of a key and a value }
function ValuesOrEntries(V: TTagged; IsEntries: Boolean): TTagged;
var
  Keys, Key, Value: TTagged;
  I: LongInt;
  K: TPropertyKey;
  D: TPropertyDescriptor;
begin
  V := ToObject(V);
  { the list is made once, before any getter runs }
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings]);
  Result := NewArray([]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    K := ToPropertyKey(Key);
    { a getter may have taken it away meanwhile }
    if not GetOwnPropertyDescriptor(V, K, D) or (D.IsEnumerable <> 1) then
      Continue;
    { this can call a getter }
    Value := GetProperty(V, K, V);
    if IsEntries then
      Value := NewArray([Key, Value]);
    ArrayPush(Result, Value);
  end;
end;

{ Object.values(object) }
function ObjectValues(const A: TArguments): TTagged;
begin
  Result := ValuesOrEntries(A[0], False);
end;

{ Object.entries(object) }
function ObjectEntries(const A: TArguments): TTagged;
begin
  Result := ValuesOrEntries(A[0], True);
end;

{ Object.hasOwn(object, key), without the prototypes }
function ObjectHasOwn(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := ToObject(A[0]);
  Result := ToBoolean_(HasOwnProperty(V, ToPropertyKey(A[1])));
end;

{ Object.is(a, b): like ===, but NaN is the same as NaN, and 0 is not -0 }
function ObjectIs(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(SameValue(A[0], A[1]));
end;

{ what is no object cannot be extended anyway, so there is nothing to do }
function ObjectPreventExtensions(const A: TArguments): TTagged;
begin
  Result := A[0];
  if IsReceiver(Result) then
    PreventExtensions(Result, TShouldThrow.kThrowOnError);
end;

{ Object.seal(object): no property can come or go }
function ObjectSeal(const A: TArguments): TTagged;
begin
  Result := A[0];
  if IsReceiver(Result) then
    SetIntegrityLevel(Result, TIntegrityLevel.kSealed, TShouldThrow.kThrowOnError);
end;

{ Object.freeze(object): nothing can be changed any more }
function ObjectFreeze(const A: TArguments): TTagged;
begin
  Result := A[0];
  if IsReceiver(Result) then
    SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
end;

{ Object.isExtensible(object) }
function ObjectIsExtensible(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsReceiver(A[0]) and IsExtensible(A[0]));
end;

{ Object.isSealed(object). What is no object counts as sealed }
function ObjectIsSealed(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(not IsReceiver(A[0]) or TestIntegrityLevel(A[0], TIntegrityLevel.kSealed));
end;

{ Object.isFrozen(object). What is no object counts as frozen }
function ObjectIsFrozen(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(not IsReceiver(A[0]) or TestIntegrityLevel(A[0], TIntegrityLevel.kFrozen));
end;

{ many properties at once }
procedure DefineProperties(V, Properties: TTagged);
var
  Keys, List: TTagged;
  I, Count: LongInt;
  D: TPropertyDescriptor;
  K: TPropertyKey;
  Items: PTagged;
begin
  Properties := ToObject(Properties);
  Keys := OwnPropertyKeys(Properties, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  { all are read before the first one is defined. A descriptor takes four values }
  List := NewFixedArrayOf(FixedArray(Keys).Length * 5, 0);
  Count := 0;
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    K := ToPropertyKey(FixedArray(Keys).Items[I]);
    { only those that for in would show }
    if not GetOwnPropertyDescriptor(Properties, K, D) or (D.IsEnumerable <> 1) then
      Continue;
    { reading it can run a getter, and that can do anything }
    ToPropertyDescriptor(GetProperty(Properties, K, Properties), D);
    Items := @FixedArray(List).Items[Count];
    { five places for each: the key, the value, the getter, the setter and the flags }
    Items[0] := FixedArray(Keys).Items[I];
    Items[1] := D.Value;
    Items[2] := D.Getter;
    Items[3] := D.Setter;
    { yes, no or not said, in two bits each }
    Items[4] := Smi((D.IsWritable + 1) or (D.IsEnumerable + 1) shl 2 or (D.IsConfigurable + 1) shl 4);
    Inc(Count, 5);
  end;
  I := 0;
  while I < Count do
  begin
    Items := @FixedArray(List).Items[I];
    { the descriptors are put together again and used in the same order }
    D.Clear;
    D.Value := Items[1];
    D.Getter := Items[2];
    D.Setter := Items[3];
    { back to -1, 0 and 1 }
    D.IsWritable := SmiValue(Items[4]) and 3 - 1;
    D.IsEnumerable := SmiValue(Items[4]) shr 2 and 3 - 1;
    D.IsConfigurable := SmiValue(Items[4]) shr 4 and 3 - 1;
    DefineOwnProperty(V, ToPropertyKey(Items[0]), D, TShouldThrow.kThrowOnError);
    Inc(I, 5);
  end;
end;

{ Object.create(prototype, properties) }
function ObjectCreate(const A: TArguments): TTagged;
begin
  if not IsReceiver(A[0]) and (A[0] <> NullValue) then
    ThrowTypeError(TMessageTemplate.kProtoObjectOrNull, A[0]);
  Result := NewObjectWithPrototype(A[0]);
  { the second argument is like that of defineProperties }
  if A[1] <> UndefinedValue then
    DefineProperties(Result, A[1]);
end;

{ Object.defineProperties(object, properties) }
function ObjectDefineProperties(const A: TArguments): TTagged;
begin
  Result := A[0];
  if not IsReceiver(Result) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, InternalizeAscii('Object.defineProperties'));
  DefineProperties(Result, A[1]);
end;

{ Object.defineProperty(object, key, descriptor) }
function ObjectDefineProperty(const A: TArguments): TTagged;
var
  K: TPropertyKey;
  D: TPropertyDescriptor;
begin
  Result := A[0];
  if not IsReceiver(Result) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, InternalizeAscii('Object.defineProperty'));
  { the key comes before the descriptor, as both can run a script }
  K := ToPropertyKey(A[1]);
  ToPropertyDescriptor(A[2], D);
  DefineOwnProperty(Result, K, D, TShouldThrow.kThrowOnError);
end;

{ Object.getPrototypeOf(x) makes an object of a simple value first }
function ObjectGetPrototypeOf(const A: TArguments): TTagged;
begin
  Result := GetPrototypeOf(ToObject(A[0]));
end;

{ the prototype may be an object or null }
function ObjectSetPrototypeOf(const A: TArguments): TTagged;
begin
  Result := A[0];
  if IsNullOrUndefined(Result) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined, InternalizeAscii('Object.setPrototypeOf'));
  if not IsReceiver(A[1]) and (A[1] <> NullValue) then
    ThrowTypeError(TMessageTemplate.kProtoObjectOrNull, A[1]);
  if IsReceiver(Result) then
    SetPrototypeOf(Result, A[1], TShouldThrow.kThrowOnError);
end;

{ the other way round from entries }
function ObjectFromEntries(const A: TArguments): TTagged;
var
  V: TTagged;

  { one pair of a key and a value }
  procedure Add(Entry: TTagged);
  var
    Key, Value: TTagged;
  begin
    if not IsReceiver(Entry) then
      ThrowTypeError(TMessageTemplate.kIteratorValueNotAnObject, Entry);
    Key := GetElement(Entry, 0);
    Value := GetElement(Entry, 1);
    CreateDataProperty(V, ToPropertyKey(Key), Value, TShouldThrow.kThrowOnError);
  end;

begin
  { a message of its own, as the usual one would not fit }
  if IsNullOrUndefined(A[0]) then
    ThrowTypeError(TMessageTemplate.kNotIterable, A[0]);
  V := NewPlainObject;
  ForEachIn(A[0], Add);
  Result := V;
end;

{ puts values into groups by what the function says. The result has the keys and the arrays in turn }
function GroupBy(Items, Callback: TTagged; IsForMap: Boolean): TTagged;
var
  List: TTagged;
  Index: Double;
  Count: LongInt;

  procedure Add(Value: TTagged);
  var
    Key: TTagged;
    I: LongInt;
  begin
    Key := Call(Callback, UndefinedValue, Value, NewNumber(Index));
    { the names of an object are texts or symbols, while a map can have any key }
    if not IsForMap then
      Key := KeyToValue(ToPropertyKey(Key))
    { for a map 0 and -0 are one key, and so they are here }
    else if IsHeapNumber(Key) and IsMinusZero(NumberValue(Key)) then
      Key := Smi(0);
    Index := Index + 1;
    I := 0;
    { one after the other, as there are seldom many }
    while (I < Count) and not SameValue(FixedArray(List).Items[I], Key) do
      Inc(I, 2);
    { the first of its group }
    if I = Count then
    begin
      { the list grows by doubling }
      if Count = FixedArray(List).Length then
        List := CopyFixedArray(List, Count, Count * 2 + 8);
      FixedArray(List).Items[I] := Key;
      FixedArray(List).Items[I + 1] := NewArray([]);
      Inc(Count, 2);
    end;
    ArrayPush(FixedArray(List).Items[I + 1], Value);
  end;

begin
  { both arguments are checked before the first value is asked for }
  if IsNullOrUndefined(Items) then
    ThrowTypeError(TMessageTemplate.kNotIterable, Items);
  if not IsCallable(Callback) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, DescribeValue(Callback));
  List := EmptyFixedArray;
  Index := 0;
  Count := 0;
  ForEachIn(Items, Add);
  Result := CopyFixedArray(List, Count, Count);
end;

{ Object.groupBy(items, function) gives an object without a prototype }
function ObjectGroupBy(const A: TArguments): TTagged;
var
  List: TTagged;
  I: LongInt;
begin
  List := GroupBy(A[0], A[1], False);
  { without a prototype, so that no key can be in the way }
  Result := NewObjectWithPrototype(NullValue);
  I := 0;
  while I < FixedArray(List).Length do
  begin
    CreateDataProperty(Result, ToPropertyKey(FixedArray(List).Items[I]), FixedArray(List).Items[I + 1],
      TShouldThrow.kThrowOnError);
    Inc(I, 2);
  end;
end;

{ --- Object.prototype --- }

function ProtoHasOwnProperty(const A: TArguments): TTagged;
var
  K: TPropertyKey;
begin
  { in this order }
  K := ToPropertyKey(A[0]);
  Result := ToBoolean_(HasOwnProperty(ToObject(A.Receiver), K));
end;

{ looks along the chain }
function ProtoIsPrototypeOf(const A: TArguments): TTagged;
var
  V, P: TTagged;
begin
  { a simple value has no prototype in this sense }
  if not IsReceiver(A[0]) then
    Exit(FalseValue);
  V := ToObject(A.Receiver);
  P := GetPrototypeOf(A[0]);
  { up to the end of the chain }
  while P <> NullValue do
  begin
    if P = V then
      Exit(TrueValue);
    P := GetPrototypeOf(P);
  end;
  Result := FalseValue;
end;

{ propertyIsEnumerable(key) }
function ProtoPropertyIsEnumerable(const A: TArguments): TTagged;
var
  K: TPropertyKey;
  D: TPropertyDescriptor;
begin
  K := ToPropertyKey(A[0]);
  Result := ToBoolean_(GetOwnPropertyDescriptor(ToObject(A.Receiver), K, D) and (D.IsEnumerable = 1));
end;

{ [object Array] and so on. This is what old pages use to find out what something is }
function ObjectProtoToString(V: TTagged): TTagged;
var
  Tag, Holder: TTagged;
  Known: TRootString;
  B: TStringBuilder;
begin
  { these two are no objects, but have an answer }
  if V = UndefinedValue then
    Exit(Str[sObjectUndefined]);
  if V = NullValue then
    Exit(Str[sObjectNull]);
  { what is known by itself, unless the object has a tag }
  V := ToObject(V);
  if IsArray(V) then
    Known := sObjectArray
  else
    case TypeOf(V) of
      TInstanceType.JS_ARGUMENTS_OBJECT: Known := sObjectArguments;
      TInstanceType.JS_ERROR: Known := sObjectError;
      TInstanceType.JS_DATE: Known := sObjectDate;
      TInstanceType.JS_REG_EXP: Known := sObjectRegExp;
      { an object around a simple value }
      TInstanceType.JS_PRIMITIVE_WRAPPER:
        begin
          Holder := PJSPrimitiveWrapper(At(V)).Value;
          if IsString(Holder) then
            Known := sObjectString
          else if IsNumber(Holder) then
            Known := sObjectNumber
          else if IsBoolean(Holder) then
            Known := sObjectBoolean
          else
            Known := sObjectObject;
        end;
    else
      { all that is not special is a function or just an object }
      if IsCallable(V) then
        Known := sObjectFunction
      else
        Known := sObjectObject;
    end;
  { a class can choose its own word }
  Tag := GetProperty(V, Sym[yToStringTag]);
  if not IsString(Tag) then
    Exit(Str[Known]);
  B.Init;
  B.AddAscii('[object ');
  B.AddString(Tag);
  B.AddChar(Ord(']'));
  Result := B.Finish;
end;

{ toString() }
function ProtoToString(const A: TArguments): TTagged;
begin
  Result := ObjectProtoToString(A.Receiver);
end;

{ toLocaleString() does what toString does }
function ProtoToLocaleString(const A: TArguments): TTagged;
begin
  if IsNullOrUndefined(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined,
      InternalizeAscii('Object.prototype.toLocaleString'));
  { the same as toString, unless the object has its own }
  Result := Call(GetV(A.Receiver, KeyOfName(Str[sToString])), A.Receiver);
end;

function ProtoValueOf(const A: TArguments): TTagged;
begin
  Result := ToObject(A.Receiver);
end;

{ these are from old times, before defineProperty was there }
function ProtoDefine(const A: TArguments; IsGetter: Boolean): TTagged;
var
  V: TTagged;
  D: TPropertyDescriptor;
begin
  { __defineGetter__(key, function) and __defineSetter__(key, function) }
  V := ToObject(A.Receiver);
  if not IsCallable(A[1]) then
    if IsGetter then
      ThrowTypeError(TMessageTemplate.kObjectGetterExpectingFunction,
        InternalizeAscii('Object.prototype.__defineGetter__'))
    else
      ThrowTypeError(TMessageTemplate.kObjectSetterExpectingFunction,
        InternalizeAscii('Object.prototype.__defineSetter__'));
  D.Clear;
  if IsGetter then
    D.Getter := A[1]
  else
    D.Setter := A[1];
  { what comes from here can be seen and removed }
  D.IsEnumerable := 1;
  D.IsConfigurable := 1;
  DefineOwnProperty(V, ToPropertyKey(A[0]), D, TShouldThrow.kThrowOnError);
  Result := UndefinedValue;
end;

{ one half of the function above }
function ProtoDefineGetter(const A: TArguments): TTagged;
begin
  Result := ProtoDefine(A, True);
end;

{ and the other half }
function ProtoDefineSetter(const A: TArguments): TTagged;
begin
  Result := ProtoDefine(A, False);
end;

{ __lookupGetter__(key) and __lookupSetter__(key) }
function ProtoLookup(const A: TArguments; IsGetter: Boolean): TTagged;
var
  V: TTagged;
  K: TPropertyKey;
  D: TPropertyDescriptor;
begin
  V := ToObject(A.Receiver);
  K := ToPropertyKey(A[0]);
  Result := UndefinedValue;
  { up the chain, until there is one }
  while V <> NullValue do
  begin
    if GetOwnPropertyDescriptor(V, K, D) then
    begin
      { a plain value has neither, but hides what is further up }
      if D.IsAccessor then
        if IsGetter then
          Result := D.Getter
        else
          Result := D.Setter;
      if Result = 0 then
        Result := UndefinedValue;
      Exit;
    end;
    V := GetPrototypeOf(V);
  end;
end;

{ one half of the function above }
function ProtoLookupGetter(const A: TArguments): TTagged;
begin
  Result := ProtoLookup(A, True);
end;

{ and the other half }
function ProtoLookupSetter(const A: TArguments): TTagged;
begin
  Result := ProtoLookup(A, False);
end;

{ reading __proto__ }
function ProtoGetProto(const A: TArguments): TTagged;
begin
  Result := GetPrototypeOf(ToObject(A.Receiver));
end;

{ writing __proto__ }
function ProtoSetProto(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  if IsNullOrUndefined(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined,
      InternalizeAscii('set Object.prototype.__proto__'));
  { anything else is ignored without a word }
  if not IsReceiver(A[0]) and (A[0] <> NullValue) or not IsReceiver(A.Receiver) then
    Exit;
  SetPrototypeOf(A.Receiver, A[0], TShouldThrow.kThrowOnError);
end;

{ makes Object, whose prototype is there already }
procedure InstallObject;
var
  F, P: TTagged;
begin
  P := Native(TNativeSlot.sObjectPrototype);
  F := InstallConstructor(Global, 'Object', ObjectConstructor, 1, P);
  SetNative(TNativeSlot.sObjectFunction, F);
  { what Object itself can do }
  InstallFunction(F, 'assign', ObjectAssign, 2);
  InstallFunction(F, 'getOwnPropertyDescriptor', ObjectGetOwnPropertyDescriptor, 2);
  InstallFunction(F, 'getOwnPropertyDescriptors', ObjectGetOwnPropertyDescriptors, 1);
  InstallFunction(F, 'getOwnPropertyNames', ObjectGetOwnPropertyNames, 1);
  InstallFunction(F, 'getOwnPropertySymbols', ObjectGetOwnPropertySymbols, 1);
  InstallFunction(F, 'hasOwn', ObjectHasOwn, 2);
  InstallFunction(F, 'is', ObjectIs, 2);
  InstallFunction(F, 'preventExtensions', ObjectPreventExtensions, 1);
  InstallFunction(F, 'seal', ObjectSeal, 1);
  InstallFunction(F, 'create', ObjectCreate, 2);
  InstallFunction(F, 'defineProperties', ObjectDefineProperties, 2);
  InstallFunction(F, 'defineProperty', ObjectDefineProperty, 3);
  InstallFunction(F, 'freeze', ObjectFreeze, 1);
  InstallFunction(F, 'getPrototypeOf', ObjectGetPrototypeOf, 1);
  InstallFunction(F, 'setPrototypeOf', ObjectSetPrototypeOf, 2);
  InstallFunction(F, 'isExtensible', ObjectIsExtensible, 1);
  InstallFunction(F, 'isFrozen', ObjectIsFrozen, 1);
  InstallFunction(F, 'isSealed', ObjectIsSealed, 1);
  InstallFunction(F, 'keys', ObjectKeys, 1);
  InstallFunction(F, 'entries', ObjectEntries, 1);
  InstallFunction(F, 'fromEntries', ObjectFromEntries, 1);
  InstallFunction(F, 'values', ObjectValues, 1);
  InstallFunction(F, 'groupBy', ObjectGroupBy, 2);

  { what each object can do }
  InstallFunction(P, '__defineGetter__', ProtoDefineGetter, 2);
  InstallFunction(P, '__defineSetter__', ProtoDefineSetter, 2);
  InstallFunction(P, 'hasOwnProperty', ProtoHasOwnProperty, 1);
  InstallFunction(P, '__lookupGetter__', ProtoLookupGetter, 1);
  InstallFunction(P, '__lookupSetter__', ProtoLookupSetter, 1);
  InstallFunction(P, 'isPrototypeOf', ProtoIsPrototypeOf, 1);
  InstallFunction(P, 'propertyIsEnumerable', ProtoPropertyIsEnumerable, 1);
  SetNative(TNativeSlot.sObjectToString, InstallFunction(P, 'toString', ProtoToString, 0));
  SetNative(TNativeSlot.sObjectValueOf, InstallFunction(P, 'valueOf', ProtoValueOf, 0));
  { __proto__ is a getter and a setter like any other }
  InstallAccessor(P, '__proto__', ProtoGetProto, ProtoSetProto);
  InstallFunction(P, 'toLocaleString', ProtoToLocaleString, 0);
end;

end.
