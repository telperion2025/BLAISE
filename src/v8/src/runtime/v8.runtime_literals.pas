{ v8.runtime_literals - objects, arrays, templates and classes as scripts write them. After Chromium 150's
  v8/src/runtime/runtime-literals.cc, runtime-classes.cc and v8/src/objects/literal-objects.cc, template-objects.cc.
  Copyright 2014 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/v8.txt. }
unit v8.runtime_literals;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { of an object }
  kLiteralHasNullPrototype = 1 shl 4;

var
  { of regular expressions }
  NewRegExpLiteral: function(Pattern: TTagged; Flags: LongInt): TTagged;

{ Slot is that of the feedback, which keeps the first one to copy it later }
function CreateObjectLiteral(Description: TTagged; Slot: PTagged; Flags: LongInt): TTagged;
function CreateArrayLiteral(Description: TTagged; Slot: PTagged): TTagged;
{ an object that begins with ...Source }
function CloneObject(Source: TTagged; Flags: LongInt): TTagged;
{ all that can be enumerated and is not one of Excluded. With UsesSet setters of Target are called }
procedure CopyDataProperties(Target, Source: TTagged; Excluded: PTagged; ExcludedCount: LongInt; UsesSet: Boolean);
function GetTemplateObject(Description: TTagged): TTagged;
procedure StoreInArrayLiteral(V, Index, Value: TTagged);
{ the last one of Count values is ... and something to iterate. A FIXED_ARRAY of all }
function SpreadLast(Args: PTagged; Count: LongInt): TTagged;

{ F.prototype.x = ..., several in a row }
procedure SetPrototypeProperties(Function_, Description, Context: TTagged; Cells: PFixedArray; FirstCell: LongInt);
{ Prefix is get, set or nil }
procedure SetFunctionName(Function_, Name: TTagged; Prefix: PAnsiChar = nil);
{ Args: the CLASS_BOILERPLATE, the constructor, what it extends or the hole, and names and functions of its members. The
  result is its prototype }
function DefineClass(Args: PTagged): TTagged;
procedure ThrowNotSuperConstructor(V, Function_: TTagged);
{ True if there are only constructors that do nothing but call the next one: then the object is made at once. Otherwise
  Output is the first one that does something }
function FindNonDefaultConstructor(Function_, NewTarget: TTagged; out Output: TTagged): Boolean;
function LoadFromSuper(Receiver, HomeObject: TTagged; const Key: TTagged): TTagged;
procedure StoreToSuper(Receiver, HomeObject, Key, Value: TTagged);

implementation

uses
  v8.compiler, v8.contexts, v8.dictionary, v8.execution, v8.frames, v8.globals, v8.ic, v8.isolate, v8.iterator,
  v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

{ --- objects and arrays --- }

{ the two need each other, since an array may be in an object and the other way round }
function BuildArray(Description: TTagged): TTagged; forward;

function BuildValue(V: TTagged): TTagged; forward;

{ Result is an object that nobody changes: it is copied }
function BuildObject(Description: TTagged; HasNullPrototype: Boolean): TTagged;
var
  D: PFixedArray;
  I, Count: LongInt;
begin
  { the first item has flags, and then names and values take turns }
  D := FixedArray(Description);
  Count := (D.Length - 1) div 2;
  if HasNullPrototype then
    Result := NewJSObjectFromMap(Native(TNativeSlot.sObjectNullPrototypeMap))
  else
    { with room for all of its properties, so that the map need not change }
    Result := NewJSObjectFromMap(ObjectLiteralMap(Count));
  for I := 0 to Count - 1 do
    { the parser leaves undefined for names that come twice }
    if D.Items[1 + 2 * I] <> UndefinedValue then
      SetOwnProperty(Result, ToPropertyKey(D.Items[1 + 2 * I]), BuildValue(D.Items[2 + 2 * I]), kNoAttributes);
end;

{ an array begins with a copy, as the description is used again }
function BuildArray(Description: TTagged): TTagged;
var
  Elements: TTagged;
  I: LongInt;
begin
  { the second field has the values. The first one is only for V8's kinds of elements }
  Elements := PStruct(At(Description)).Fields[1];
  Elements := CopyFixedArray(Elements, FixedArray(Elements).Length, FixedArray(Elements).Length);
  for I := 0 to FixedArray(Elements).Length - 1 do
    FixedArray(Elements).Items[I] := BuildValue(FixedArray(Elements).Items[I]);
  Result := NewArrayWithElements(Elements, FixedArray(Elements).Length);
end;

{ what the parser wrote for a value: a description, or the value itself }
function BuildValue(V: TTagged): TTagged;
begin
  if HasType(V, TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION) then
    Result := BuildObject(V, SmiValue(FixedArray(V).Items[0]) and kLiteralHasNullPrototype <> 0)
  else if HasType(V, TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION) then
    Result := BuildArray(V)
  { only known when the script runs: the bytecode puts it there afterwards }
  else if V = UninitializedValue then
    Result := UndefinedValue
  else
    Result := V;
end;

{ values that are objects are copied too, or two results of one literal would share them }
function DeepCopy(V: TTagged): TTagged; forward;

{ a store has either properties or elements. Both may be dictionaries }
function CopyStore(Store: TTagged; IsDictionary: Boolean): TTagged;
var
  P: PFixedArray;
  I: LongInt;
begin
  { the empty ones are shared by all }
  if (Store = EmptyFixedArray) or (Store = EmptyNumberDictionary) then
    Exit(Store);
  P := FixedArray(Store);
  Result := NewFixedArrayOf(P.Length, UndefinedValue, TypeOf(Store));
  Move(P.Items[0], FixedArray(Result).Items[0], P.Length * kTaggedSize);
  P := FixedArray(Result);
  { only the values of a dictionary can be objects, not its keys }
  if IsDictionary then
  begin
    I := kDictionaryHeader;
    while I < P.Length do
    begin
      if IsReceiver(P.Items[I + kEntryValue]) then
        P.Items[I + kEntryValue] := DeepCopy(P.Items[I + kEntryValue]);
      Inc(I, kDictionaryEntrySize);
    end;
    Exit;
  end;
  { fields are simply one behind the other }
  for I := 0 to P.Length - 1 do
    if IsReceiver(P.Items[I]) then
      P.Items[I] := DeepCopy(P.Items[I]);
end;

{ the copy has the same map, so nothing needs to be looked up }
function DeepCopy(V: TTagged): TTagged;
var
  Map: PMap;
  Source, Target: PTagged;
  I: LongInt;
begin
  Map := MapOf(V);
  Result := NewJSObjectFromMap(JSObject(V).Map);
  { the fields within the object itself }
  Source := At(V);
  Target := At(Result);
  for I := kJSObjectHeaderSize div kTaggedSize to Map.InstanceSize div kTaggedSize - 1 do
  begin
    Target[I] := Source[I];
    if IsReceiver(Target[I]) then
      Target[I] := DeepCopy(Target[I]);
  end;
  { and those that did not fit }
  JSObject(Result).Properties := CopyStore(JSObject(V).Properties, TMapFlag.kIsDictionaryMap in Map.Flags);
  JSObject(Result).Elements := CopyStore(JSObject(V).Elements,
    TypeOf(JSObject(V).Elements) = TInstanceType.NUMBER_DICTIONARY);
end;

{ the feedback has the literal that is copied, together with the page for which it was made }
function CreateObjectLiteral(Description: TTagged; Slot: PTagged; Flags: LongInt): TTagged;
begin
  { the first time here, or the function runs in another page now: that has other prototypes }
  if (Slot^ = 0) or (FixedArray(Slot^).Items[1] <> CurrentNativeContext) then
  begin
    Result := BuildObject(Description, Flags and kLiteralHasNullPrototype <> 0);
    Slot^ := NewArrayOf([Result, CurrentNativeContext]);
  end;
  Result := DeepCopy(FixedArray(Slot^).Items[0]);
end;

{ the same for an array, whose description has no flags }
function CreateArrayLiteral(Description: TTagged; Slot: PTagged): TTagged;
begin
  if (Slot^ = 0) or (FixedArray(Slot^).Items[1] <> CurrentNativeContext) then
  begin
    Result := BuildArray(Description);
    Slot^ := NewArrayOf([Result, CurrentNativeContext]);
  end;
  Result := DeepCopy(FixedArray(Slot^).Items[0]);
end;

{ Nothing but values in fields that can all be enumerated. HasSymbols: not all of their names are texts }
function IsSimpleObject(V: TTagged; out HasSymbols: Boolean): Boolean;
var
  Map: PMap;
  D: PFixedArray;
  I: LongInt;
begin
  HasSymbols := False;
  Map := MapOf(V);
  { no dictionary, nothing of the browser that would have to be asked, and no elements }
  Result := (Map.InstanceType = TInstanceType.JS_OBJECT) and (Map.Flags * [TMapFlag.kIsDictionaryMap,
    TMapFlag.kHasNamedInterceptor, TMapFlag.kIsAccessCheckNeeded] = []) and
    (JSObject(V).Elements = EmptyFixedArray);
  if not Result then
    Exit;
  D := FixedArray(Map.Descriptors);
  for I := 0 to Map.OwnDescriptorCount - 1 do
  begin
    { a getter would run a script, which might change the object }
    if (DescriptorDetails(D, I) and (kAccessorBit or kDontEnum shl kAttributesShift) <> 0) or
      (DescriptorValue(D, I) <> 0) then
      Exit(False);
    if TypeOf(DescriptorKey(D, I)) = TInstanceType.SYMBOL then
    begin
      { private names are never copied }
      if PSymbol(At(DescriptorKey(D, I))).Flags and kSymbolIsPrivate <> 0 then
        Exit(False);
      HasSymbols := True;
    end;
  end;
end;

procedure CopyDataProperties(Target, Source: TTagged; Excluded: PTagged; ExcludedCount: LongInt; UsesSet: Boolean);
var
  Keys, Key, Value: TTagged;
  I, J, Done: LongInt;
  K: TPropertyKey;
  D: TPropertyDescriptor;
  Map: PMap;
  List: PFixedArray;
  IsExcluded, HasSymbols: Boolean;
begin
  { the standard allows both, and nothing is copied }
  if IsNullOrUndefined(Source) then
    Exit;
  { a string has characters and a number has nothing, but both are objects now }
  Source := ToObject(Source);
  { the short way: read all fields in order }
  Done := 0;
  if (ExcludedCount = 0) and IsSimpleObject(Source, HasSymbols) and not (UsesSet and HasSymbols) then
  begin
    Map := MapOf(Source);
    List := FixedArray(Map.Descriptors);
    while (Done < Map.OwnDescriptorCount) and (MapOf(Source) = Map) do
    begin
      Value := FieldSlot(Source, Map, DescriptorDetails(List, Done) shr kDetailsShift)^;
      if UsesSet then
        StoreAnyNamed(Target, DescriptorKey(List, Done), Value, True)
      else
        DefineAnyNamed(Target, DescriptorKey(List, Done), Value);
      Inc(Done);
    end;
    if Done = Map.OwnDescriptorCount then
      Exit;
    { A setter of Target has changed Source. The rest of the names that there were goes the long way. }
    Keys := NewFixedArray(Map.OwnDescriptorCount);
    for I := 0 to Map.OwnDescriptorCount - 1 do
      FixedArray(Keys).Items[I] := DescriptorKey(List, I);
  end
  else
    Keys := OwnPropertyKeys(Source, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  { the long way does what the standard says. All of it can call scripts }
  for I := Done to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    IsExcluded := False;
    for J := 0 to ExcludedCount - 1 do
      { only a few, as they stand in the pattern }
      IsExcluded := IsExcluded or SameValue(KeyToValue(ToPropertyKey(Excluded[J])), Key);
    if IsExcluded then
      Continue;
    K := ToPropertyKey(Key);
    { it may be gone since the keys were listed, if a getter deleted it }
    if not GetOwnPropertyDescriptor(Source, K, D) or (D.IsEnumerable <> 1) then
      Continue;
    Value := GetProperty(Source, K, Source);
    if UsesSet then
      PutProperty(Target, K, Value)
    else
      CreateDataProperty(Target, K, Value, TShouldThrow.kThrowOnError);
  end;
end;

{ as for all ...source, but the object can be made with the right number of fields }
function CloneObject(Source: TTagged; Flags: LongInt): TTagged;
begin
  if Flags and kLiteralHasNullPrototype <> 0 then
    Result := NewJSObjectFromMap(Native(TNativeSlot.sObjectNullPrototypeMap))
  else if IsReceiver(Source) and (TypeOf(Source) = TInstanceType.JS_OBJECT) and
    not (TMapFlag.kIsDictionaryMap in MapOf(Source).Flags) then
    Result := NewJSObjectFromMap(ObjectLiteralMap(MapOf(Source).FieldCount))
  else
    Result := NewPlainObject;
  CopyDataProperties(Result, Source, nil, 0, False);
end;

{ the object that a function before a template gets. Each place in a script always gives the same one }
function GetTemplateObject(Description: TTagged): TTagged;
var
  P: PStruct;
  I: LongInt;
  Raw, Cooked: TTagged;
  List: PFixedArray;
begin
  { one for each page that it runs in }
  P := At(Description);
  { the third field has a list of pages and their objects }
  if P.Fields[2] = 0 then
    P.Fields[2] := EmptyFixedArray;
  List := FixedArray(P.Fields[2]);
  I := 0;
  { pages and objects take turns in it }
  while I < List.Length do
  begin
    if List.Items[I] = CurrentNativeContext then
      Exit(List.Items[I + 1]);
    Inc(I, 2);
  end;
  { not there yet: the strings as they were written, with their escape sequences }
  Raw := CopyFixedArray(P.Fields[0], FixedArray(P.Fields[0]).Length, FixedArray(P.Fields[0]).Length);
  Raw := NewArrayWithElements(Raw, FixedArray(Raw).Length);
  { and what they mean }
  Cooked := CopyFixedArray(P.Fields[1], FixedArray(P.Fields[1]).Length, FixedArray(P.Fields[1]).Length);
  Result := NewArrayWithElements(Cooked, FixedArray(Cooked).Length);
  { no script may change it, as it is shared }
  SetIntegrityLevel(Raw, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
  AddProperty(Result, KeyOfName(InternalizeAscii('raw')), Raw, kDontEnum);
  SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
  { the new pair goes to the end of the list }
  P.Fields[2] := CopyFixedArray(P.Fields[2], List.Length, List.Length + 2);
  FixedArray(P.Fields[2]).Items[List.Length] := CurrentNativeContext;
  FixedArray(P.Fields[2]).Items[List.Length + 1] := Result;
end;

{ used after ..., when nobody knows the index beforehand }
procedure StoreInArrayLiteral(V, Index, Value: TTagged);
var
  E: PFixedArray;
begin
  E := FixedArray(JSObject(V).Elements);
  { nearly always it is the next element, and these are simple }
  if IsSmi(Index) and (E.Map = Maps[TInstanceType.FIXED_ARRAY]) then
  begin
    { there was room for it already }
    if (SmiValue(Index) < E.Length) and (LongInt(Index) < LongInt(PJSArray(At(V)).Length)) then
    begin
      E.Items[SmiValue(Index)] := Value;
      Exit;
    end;
    { one behind the last }
    if Index = PJSArray(At(V)).Length then
    begin
      ArrayPush(V, Value);
      Exit;
    end;
  end;
  { whatever else it is, the slow way knows it }
  CreateDataProperty(V, ToPropertyKey(Index), Value, TShouldThrow.kThrowOnError);
end;

{ for f(a, b, ...c): the arguments before c stay, and those of c are added }
function SpreadLast(Args: PTagged; Count: LongInt): TTagged;
var
  List, V, Method: TTagged;
  I, Extra: LongInt;
begin
  V := Args[Count - 1];
  { the message names ... and not the call }
  if IsNullOrUndefined(V) then
    ThrowSpreadArgError(TMessageTemplate.kNotIterableNoSymbolLoad, V);
  { nobody changed how arrays are iterated, so no script has to run }
  if IsArrayIterationIntact(V) then
    List := IterableToList(V)
  else
  begin
    { otherwise the iterator is asked, once }
    Method := GetV(V, KeyOfName(Sym[yIterator]));
    if not IsCallable(Method) then
      ThrowSpreadArgError(TMessageTemplate.kSpreadIteratorSymbolNonCallable, V);
    List := IterableToList(V, Method);
  end;
  { nothing before it, so the list can be used as it is }
  if Count = 1 then
    Exit(List);
  Extra := FixedArray(List).Length;
  Result := NewFixedArray(Count - 1 + Extra);
  for I := 0 to Count - 2 do
    FixedArray(Result).Items[I] := Args[I];
  { all at once, behind the others }
  if Extra > 0 then
    Move(FixedArray(List).Items[0], FixedArray(Result).Items[Count - 1], Extra * kTaggedSize);
end;

{ --- functions and classes --- }

{ a script that gives a class of the old kind its methods one by one is made faster by this }
procedure SetPrototypeProperties(Function_, Description, Context: TTagged; Cells: PFixedArray; FirstCell: LongInt);
var
  I: LongInt;
  Prototype, Value: TTagged;
  D: PFixedArray;
begin
  { only read once, unlike in the script }
  Prototype := GetV(Function_, KeyOfName(Str[sPrototype]));
  if IsNullOrUndefined(Prototype) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyStoreWithProperty, Prototype,
      FixedArray(Description).Items[0]);
  D := FixedArray(Description);
  I := 0;
  { names and values take turns }
  while I < D.Length do
  begin
    Value := D.Items[I + 1];
    { a function gets its closure here, and the next cell for its feedback }
    if HasType(Value, TInstanceType.SHARED_FUNCTION_INFO) then
    begin
      Value := NewFunction(Value, Context, Cells.Items[FirstCell]);
      Inc(FirstCell);
    end;
    if IsReceiver(Prototype) then
      SetProperty(Prototype, ToPropertyKey(D.Items[I]), Value, Prototype,
        TShouldThrow(Ord(IsCallerStrict)))
    { a prototype that is a string or number: found in its prototype, but the receiver is the value itself }
    else
      SetProperty(PrototypeForLookup(Prototype), ToPropertyKey(D.Items[I]), Value, Prototype,
        TShouldThrow(Ord(IsCallerStrict)));
    Inc(I, 2);
  end;
end;

{ names that are calculated are only known now }
procedure SetFunctionName(Function_, Name: TTagged; Prefix: PAnsiChar);
var
  B: TStringBuilder;
begin
  { a symbol gives [description], and one without a description gives nothing }
  if TypeOf(Name) = TInstanceType.SYMBOL then
  begin
    B.Init;
    if Prefix <> nil then
    begin
      B.AddAscii(Prefix);
      B.AddChar(32);
    end;
    if PSymbol(At(Name)).Description <> UndefinedValue then
    begin
      { a name with # stands as it is }
      if PSymbol(At(Name)).Flags and kSymbolIsPrivateName <> 0 then
        B.AddString(PSymbol(At(Name)).Description)
      else
      begin
        B.AddChar(Ord('['));
        B.AddString(PSymbol(At(Name)).Description);
        B.AddChar(Ord(']'));
      end;
    end;
    Name := B.Finish;
  end
  { a string only needs get or set in front of it }
  else if Prefix <> nil then
  begin
    B.Init;
    B.AddAscii(Prefix);
    B.AddChar(32);
    B.AddString(Name);
    Name := B.Finish;
  end;
  { the property name of functions can be changed only by defineProperty }
  SetOwnProperty(Function_, KeyOfName(Str[sName]), Name, kReadOnly or kDontEnum);
end;

{ methods, getters and setters. V has them: the class itself for static ones, or else its prototype }
procedure DefineMembers(V, List: TTagged; Args: PTagged);
var
  I, Kind: LongInt;
  Items: PTagged;
  Name, Value: TTagged;
  Key: TPropertyKey;
  Prefix: PAnsiChar;
begin
  I := 0;
  while I < FixedArray(List).Length do
  begin
    { a name, its kind, and the number of the argument with its function }
    Items := @FixedArray(List).Items[I];
    Inc(I, kMemberSize);
    Kind := SmiValue(Items[1]);
    Name := Items[0];
    { the name is an argument too, as it was calculated }
    if Kind and kMemberIsComputed <> 0 then
      Name := Args[SmiValue(Name)];
    Key := ToPropertyKey(Name);
    { the function was made by the bytecode before }
    Value := Args[SmiValue(Items[2])];
    Prefix := nil;
    if Kind and kMemberIsGetter <> 0 then
      Prefix := 'get'
    else if Kind and kMemberIsSetter <> 0 then
      Prefix := 'set';
    { the parser gave the others theirs }
    if (Prefix <> nil) or (StringLength(FunctionName(Value)) = 0) then
      SetFunctionName(Value, KeyToValue(Key), Prefix);
    { methods of classes are not enumerated, unlike those of literals }
    if Prefix = nil then
      SetOwnProperty(V, Key, Value, kDontEnum)
    else if Kind and kMemberIsGetter <> 0 then
      DefineAccessor(V, Key, Value, 0, kDontEnum)
    else
      DefineAccessor(V, Key, 0, Value, kDontEnum);
  end;
end;

{ the constructor is there already. This makes the prototype, and connects both }
function DefineClass(Args: PTagged): TTagged;
var
  Boilerplate: PStruct;
  Constructor_, Super, Prototype, PrototypeParent, ConstructorParent: TTagged;
begin
  Boilerplate := At(Args[0]);
  Constructor_ := Args[1];
  Super := Args[2];
  ConstructorParent := 0;
  { no extends at all }
  if Super = TheHoleValue then
    PrototypeParent := Native(TNativeSlot.sObjectPrototype)
  { extends null: objects without any prototype }
  else if Super = NullValue then
    PrototypeParent := NullValue
  else if IsConstructor(Super) then
  begin
    { the script's value is asked only once, since it may be a getter }
    PrototypeParent := GetProperty(Super, Str[sPrototype]);
    { the prototype may be null, but no string or number }
    if not IsReceiver(PrototypeParent) and (PrototypeParent <> NullValue) then
      ThrowTypeError(TMessageTemplate.kPrototypeParentNotAnObject, PrototypeParent);
    { so that static methods are inherited }
    ConstructorParent := Super;
  end
  else
    ThrowTypeError(TMessageTemplate.kExtendsValueNotConstructor, Super);
  Prototype := NewObjectWithPrototype(PrototypeParent);
  { a new map, since its prototype is part of it }
  if ConstructorParent <> 0 then
    JSObject(Constructor_).Map := MapWithPrototype(JSObject(Constructor_).Map, ConstructorParent);
  { where the class stands in the text, for toString }
  AddProperty(Constructor_, KeyOfName(Sym[yClassPositions]), NewArrayOf([Boilerplate.Fields[2],
    Boilerplate.Fields[3]]), kDontEnum);
  { the property prototype of a class cannot be written }
  SetFunctionPrototype(Constructor_, Prototype);
  AddProperty(Prototype, KeyOfName(Str[sConstructor]), Constructor_, kDontEnum);
  { static ones first, as V8 does }
  DefineMembers(Constructor_, Boilerplate.Fields[0], Args);
  DefineMembers(Prototype, Boilerplate.Fields[1], Args);
  Result := Prototype;
end;

{ super(...) in a class whose parent is no constructor }
procedure ThrowNotSuperConstructor(V, Function_: TTagged);
var
  Super: TTagged;
begin
  if IsJSFunction(V) then
    Super := FunctionName(V)
  else
    Super := NoSideEffectsToString(V);
  { the prototype has no name at all }
  if StringLength(Super) = 0 then
    Super := Str[sNull];
  { the message is another one if the class has no name }
  if StringLength(FunctionName(Function_)) = 0 then
    ThrowTypeError(TMessageTemplate.kNotSuperConstructorAnonymousClass, Super);
  ThrowTypeError(TMessageTemplate.kNotSuperConstructor, Super, FunctionName(Function_));
end;

{ many classes have no constructor of their own, and super() would go through all of them }
function FindNonDefaultConstructor(Function_, NewTarget: TTagged; out Output: TTagged): Boolean;
var
  Kind: TFunctionKind;
  F: PSharedFunctionInfo;
begin
  Result := False;
  repeat
    { what a class extends is the prototype of its constructor }
    Function_ := GetPrototypeOf(Function_);
    Output := Function_;
    { a proxy or a bound function has to be called }
    if not IsJSFunction(Function_) then
      Exit;
    F := Shared(JSFunction(Function_).Shared);
    { one with fields does something }
    if TSharedFlag.kRequiresInstanceMembersInitializer in F.Flags then
      Exit;
    { one with private methods marks its objects }
    if [TSharedFlag.kClassScopeHasPrivateBrand] * F.Flags <> [] then
      Exit;
    Kind := TFunctionKind(F.Kind);
    { the end of the chain: nothing would run, so the object is made here }
    if Kind = TFunctionKind.kDefaultBaseConstructor then
    begin
      Output := NewObjectFromConstructor(Function_, NewTarget);
      Exit(True);
    end;
  { one that only calls the next: go on }
  until Kind <> TFunctionKind.kDefaultDerivedConstructor;
end;

{ super.x: looked for in the prototype of the object with the method, but getters see this }
function LoadFromSuper(Receiver, HomeObject: TTagged; const Key: TTagged): TTagged;
var
  Holder: TTagged;
  K: TPropertyKey;
begin
  { not that of this: the method may have been copied to another object }
  Holder := GetPrototypeOf(HomeObject);
  K := ToPropertyKey(Key);
  if not IsReceiver(Holder) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoadWithProperty, Holder, KeyToValue(K));
  Result := GetProperty(Holder, K, Receiver);
end;

{ super.x = y: a setter further up is called, or else this gets the property }
procedure StoreToSuper(Receiver, HomeObject, Key, Value: TTagged);
var
  Holder: TTagged;
  K: TPropertyKey;
begin
  Holder := GetPrototypeOf(HomeObject);
  K := ToPropertyKey(Key);
  if not IsReceiver(Holder) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyStoreWithProperty, Holder, KeyToValue(K));
  SetProperty(Holder, K, Value, Receiver, TShouldThrow(Ord(IsCallerStrict)));
end;

end.
