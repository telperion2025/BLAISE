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
  v8.compiler, v8.contexts, v8.dictionary, v8.execution, v8.frames, v8.globals, v8.isolate, v8.iterator, v8.js_objects,
  v8.map, v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

{ --- objects and arrays --- }

function BuildArray(Description: TTagged): TTagged; forward;

function BuildValue(V: TTagged): TTagged; forward;

{ Result is an object that nobody changes: it is copied }
function BuildObject(Description: TTagged; HasNullPrototype: Boolean): TTagged;
var
  D: PFixedArray;
  I, Count: LongInt;
begin
  D := FixedArray(Description);
  Count := (D.Length - 1) div 2;
  if HasNullPrototype then
    Result := NewJSObjectFromMap(Native(TNativeSlot.sObjectNullPrototypeMap))
  else
    Result := NewJSObjectFromMap(ObjectLiteralMap(Count));
  for I := 0 to Count - 1 do
    if D.Items[1 + 2 * I] <> UndefinedValue then
      SetOwnProperty(Result, ToPropertyKey(D.Items[1 + 2 * I]), BuildValue(D.Items[2 + 2 * I]), kNoAttributes);
end;

function BuildArray(Description: TTagged): TTagged;
var
  Elements: TTagged;
  I: LongInt;
begin
  Elements := PStruct(At(Description)).Fields[1];
  Elements := CopyFixedArray(Elements, FixedArray(Elements).Length, FixedArray(Elements).Length);
  for I := 0 to FixedArray(Elements).Length - 1 do
    FixedArray(Elements).Items[I] := BuildValue(FixedArray(Elements).Items[I]);
  Result := NewArrayWithElements(Elements, FixedArray(Elements).Length);
end;

function BuildValue(V: TTagged): TTagged;
begin
  if HasType(V, TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION) then
    Result := BuildObject(V, SmiValue(FixedArray(V).Items[0]) and kLiteralHasNullPrototype <> 0)
  else if HasType(V, TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION) then
    Result := BuildArray(V)
  else if V = UninitializedValue then
    Result := UndefinedValue
  else
    Result := V;
end;

function DeepCopy(V: TTagged): TTagged; forward;

function CopyStore(Store: TTagged; IsDictionary: Boolean): TTagged;
var
  P: PFixedArray;
  I: LongInt;
begin
  if (Store = EmptyFixedArray) or (Store = EmptyNumberDictionary) then
    Exit(Store);
  P := FixedArray(Store);
  Result := NewFixedArrayOf(P.Length, UndefinedValue, TypeOf(Store));
  Move(P.Items[0], FixedArray(Result).Items[0], P.Length * kTaggedSize);
  P := FixedArray(Result);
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
  for I := 0 to P.Length - 1 do
    if IsReceiver(P.Items[I]) then
      P.Items[I] := DeepCopy(P.Items[I]);
end;

function DeepCopy(V: TTagged): TTagged;
var
  Map: PMap;
  Source, Target: PTagged;
  I: LongInt;
begin
  Map := MapOf(V);
  Result := NewJSObjectFromMap(JSObject(V).Map);
  Source := At(V);
  Target := At(Result);
  for I := kJSObjectHeaderSize div kTaggedSize to Map.InstanceSize div kTaggedSize - 1 do
  begin
    Target[I] := Source[I];
    if IsReceiver(Target[I]) then
      Target[I] := DeepCopy(Target[I]);
  end;
  JSObject(Result).Properties := CopyStore(JSObject(V).Properties, TMapFlag.kIsDictionaryMap in Map.Flags);
  JSObject(Result).Elements := CopyStore(JSObject(V).Elements,
    TypeOf(JSObject(V).Elements) = TInstanceType.NUMBER_DICTIONARY);
end;

function CreateObjectLiteral(Description: TTagged; Slot: PTagged; Flags: LongInt): TTagged;
begin
  if (Slot^ = 0) or (FixedArray(Slot^).Items[1] <> CurrentNativeContext) then
  begin
    Result := BuildObject(Description, Flags and kLiteralHasNullPrototype <> 0);
    Slot^ := NewArrayOf([Result, CurrentNativeContext]);
  end;
  Result := DeepCopy(FixedArray(Slot^).Items[0]);
end;

function CreateArrayLiteral(Description: TTagged; Slot: PTagged): TTagged;
begin
  if (Slot^ = 0) or (FixedArray(Slot^).Items[1] <> CurrentNativeContext) then
  begin
    Result := BuildArray(Description);
    Slot^ := NewArrayOf([Result, CurrentNativeContext]);
  end;
  Result := DeepCopy(FixedArray(Slot^).Items[0]);
end;

{ nothing but values in fields that can all be enumerated }
function IsSimpleObject(V: TTagged): Boolean;
var
  Map: PMap;
  D: PFixedArray;
  I: LongInt;
begin
  Map := MapOf(V);
  Result := (Map.InstanceType = TInstanceType.JS_OBJECT) and (Map.Flags * [TMapFlag.kIsDictionaryMap,
    TMapFlag.kHasNamedInterceptor, TMapFlag.kIsAccessCheckNeeded] = []) and
    (JSObject(V).Elements = EmptyFixedArray);
  if not Result then
    Exit;
  D := FixedArray(Map.Descriptors);
  for I := 0 to Map.OwnDescriptorCount - 1 do
    if (DescriptorDetails(D, I) and (kAccessorBit or kDontEnum shl kAttributesShift) <> 0) or
      (DescriptorValue(D, I) <> 0) or ((TypeOf(DescriptorKey(D, I)) = TInstanceType.SYMBOL) and
      (PSymbol(At(DescriptorKey(D, I))).Flags and kSymbolIsPrivate <> 0)) then
      Exit(False);
end;

procedure CopyDataProperties(Target, Source: TTagged; Excluded: PTagged; ExcludedCount: LongInt; UsesSet: Boolean);
var
  Keys, Key, Value: TTagged;
  I, J: LongInt;
  K: TPropertyKey;
  D: TPropertyDescriptor;
  Map: PMap;
  List: PFixedArray;
  IsExcluded: Boolean;
begin
  if IsNullOrUndefined(Source) then
    Exit;
  Source := ToObject(Source);
  if (ExcludedCount = 0) and not UsesSet and IsSimpleObject(Source) then
  begin
    Map := MapOf(Source);
    List := FixedArray(Map.Descriptors);
    for I := 0 to Map.OwnDescriptorCount - 1 do
      CreateDataProperty(Target, KeyOfName(DescriptorKey(List, I)), FieldSlot(Source, Map, DescriptorDetails(List, I)
        shr kDetailsShift)^, TShouldThrow.kThrowOnError);
    Exit;
  end;
  Keys := OwnPropertyKeys(Source, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    IsExcluded := False;
    for J := 0 to ExcludedCount - 1 do
      IsExcluded := IsExcluded or SameValue(KeyToValue(ToPropertyKey(Excluded[J])), Key);
    if IsExcluded then
      Continue;
    K := ToPropertyKey(Key);
    if not GetOwnPropertyDescriptor(Source, K, D) or (D.IsEnumerable <> 1) then
      Continue;
    Value := GetProperty(Source, K, Source);
    if UsesSet then
      PutProperty(Target, K, Value)
    else
      CreateDataProperty(Target, K, Value, TShouldThrow.kThrowOnError);
  end;
end;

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

function GetTemplateObject(Description: TTagged): TTagged;
var
  P: PStruct;
  I: LongInt;
  Raw, Cooked: TTagged;
  List: PFixedArray;
begin
  { one for each page that it runs in }
  P := At(Description);
  if P.Fields[2] = 0 then
    P.Fields[2] := EmptyFixedArray;
  List := FixedArray(P.Fields[2]);
  I := 0;
  while I < List.Length do
  begin
    if List.Items[I] = CurrentNativeContext then
      Exit(List.Items[I + 1]);
    Inc(I, 2);
  end;
  Raw := CopyFixedArray(P.Fields[0], FixedArray(P.Fields[0]).Length, FixedArray(P.Fields[0]).Length);
  Raw := NewArrayWithElements(Raw, FixedArray(Raw).Length);
  Cooked := CopyFixedArray(P.Fields[1], FixedArray(P.Fields[1]).Length, FixedArray(P.Fields[1]).Length);
  Result := NewArrayWithElements(Cooked, FixedArray(Cooked).Length);
  SetIntegrityLevel(Raw, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
  AddProperty(Result, KeyOfName(InternalizeAscii('raw')), Raw, kDontEnum);
  SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
  P.Fields[2] := CopyFixedArray(P.Fields[2], List.Length, List.Length + 2);
  FixedArray(P.Fields[2]).Items[List.Length] := CurrentNativeContext;
  FixedArray(P.Fields[2]).Items[List.Length + 1] := Result;
end;

procedure StoreInArrayLiteral(V, Index, Value: TTagged);
var
  E: PFixedArray;
begin
  E := FixedArray(JSObject(V).Elements);
  if IsSmi(Index) and (E.Map = Maps[TInstanceType.FIXED_ARRAY]) then
  begin
    if (SmiValue(Index) < E.Length) and (LongInt(Index) < LongInt(PJSArray(At(V)).Length)) then
    begin
      E.Items[SmiValue(Index)] := Value;
      Exit;
    end;
    if Index = PJSArray(At(V)).Length then
    begin
      ArrayPush(V, Value);
      Exit;
    end;
  end;
  CreateDataProperty(V, ToPropertyKey(Index), Value, TShouldThrow.kThrowOnError);
end;

function SpreadLast(Args: PTagged; Count: LongInt): TTagged;
var
  List, V, Method: TTagged;
  I, Extra: LongInt;
begin
  V := Args[Count - 1];
  if IsNullOrUndefined(V) then
    ThrowSpreadArgError(TMessageTemplate.kNotIterableNoSymbolLoad, V);
  if IsArrayIterationIntact(V) then
    List := IterableToList(V)
  else
  begin
    Method := GetV(V, KeyOfName(Sym[yIterator]));
    if not IsCallable(Method) then
      ThrowSpreadArgError(TMessageTemplate.kSpreadIteratorSymbolNonCallable, V);
    List := IterableToList(V, Method);
  end;
  if Count = 1 then
    Exit(List);
  Extra := FixedArray(List).Length;
  Result := NewFixedArray(Count - 1 + Extra);
  for I := 0 to Count - 2 do
    FixedArray(Result).Items[I] := Args[I];
  if Extra > 0 then
    Move(FixedArray(List).Items[0], FixedArray(Result).Items[Count - 1], Extra * kTaggedSize);
end;

{ --- functions and classes --- }

procedure SetPrototypeProperties(Function_, Description, Context: TTagged; Cells: PFixedArray; FirstCell: LongInt);
var
  I: LongInt;
  Prototype, Value: TTagged;
  D: PFixedArray;
begin
  Prototype := GetV(Function_, KeyOfName(Str[sPrototype]));
  if IsNullOrUndefined(Prototype) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyStoreWithProperty, Prototype,
      FixedArray(Description).Items[0]);
  D := FixedArray(Description);
  I := 0;
  while I < D.Length do
  begin
    Value := D.Items[I + 1];
    if HasType(Value, TInstanceType.SHARED_FUNCTION_INFO) then
    begin
      Value := NewFunction(Value, Context, Cells.Items[FirstCell]);
      Inc(FirstCell);
    end;
    if IsReceiver(Prototype) then
      SetProperty(Prototype, ToPropertyKey(D.Items[I]), Value, Prototype,
        TShouldThrow(Ord(IsCallerStrict)))
    else
      SetProperty(PrototypeForLookup(Prototype), ToPropertyKey(D.Items[I]), Value, Prototype,
        TShouldThrow(Ord(IsCallerStrict)));
    Inc(I, 2);
  end;
end;

procedure SetFunctionName(Function_, Name: TTagged; Prefix: PAnsiChar);
var
  B: TStringBuilder;
begin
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
  else if Prefix <> nil then
  begin
    B.Init;
    B.AddAscii(Prefix);
    B.AddChar(32);
    B.AddString(Name);
    Name := B.Finish;
  end;
  SetOwnProperty(Function_, KeyOfName(Str[sName]), Name, kReadOnly or kDontEnum);
end;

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
    Items := @FixedArray(List).Items[I];
    Inc(I, kMemberSize);
    Kind := SmiValue(Items[1]);
    Name := Items[0];
    if Kind and kMemberIsComputed <> 0 then
      Name := Args[SmiValue(Name)];
    Key := ToPropertyKey(Name);
    Value := Args[SmiValue(Items[2])];
    Prefix := nil;
    if Kind and kMemberIsGetter <> 0 then
      Prefix := 'get'
    else if Kind and kMemberIsSetter <> 0 then
      Prefix := 'set';
    { the parser gave the others theirs }
    if (Prefix <> nil) or (StringLength(FunctionName(Value)) = 0) then
      SetFunctionName(Value, KeyToValue(Key), Prefix);
    if Prefix = nil then
      SetOwnProperty(V, Key, Value, kDontEnum)
    else if Kind and kMemberIsGetter <> 0 then
      DefineAccessor(V, Key, Value, 0, kDontEnum)
    else
      DefineAccessor(V, Key, 0, Value, kDontEnum);
  end;
end;

function DefineClass(Args: PTagged): TTagged;
var
  Boilerplate: PStruct;
  Constructor_, Super, Prototype, PrototypeParent, ConstructorParent: TTagged;
begin
  Boilerplate := At(Args[0]);
  Constructor_ := Args[1];
  Super := Args[2];
  ConstructorParent := 0;
  if Super = TheHoleValue then
    PrototypeParent := Native(TNativeSlot.sObjectPrototype)
  else if Super = NullValue then
    PrototypeParent := NullValue
  else if IsConstructor(Super) then
  begin
    PrototypeParent := GetProperty(Super, Str[sPrototype]);
    if not IsReceiver(PrototypeParent) and (PrototypeParent <> NullValue) then
      ThrowTypeError(TMessageTemplate.kPrototypeParentNotAnObject, PrototypeParent);
    ConstructorParent := Super;
  end
  else
    ThrowTypeError(TMessageTemplate.kExtendsValueNotConstructor, Super);
  Prototype := NewObjectWithPrototype(PrototypeParent);
  if ConstructorParent <> 0 then
    JSObject(Constructor_).Map := MapWithPrototype(JSObject(Constructor_).Map, ConstructorParent);
  AddProperty(Constructor_, KeyOfName(Sym[yClassPositions]), NewArrayOf([Boilerplate.Fields[2],
    Boilerplate.Fields[3]]), kDontEnum);
  SetFunctionPrototype(Constructor_, Prototype);
  AddProperty(Prototype, KeyOfName(Str[sConstructor]), Constructor_, kDontEnum);
  DefineMembers(Constructor_, Boilerplate.Fields[0], Args);
  DefineMembers(Prototype, Boilerplate.Fields[1], Args);
  Result := Prototype;
end;

procedure ThrowNotSuperConstructor(V, Function_: TTagged);
var
  Super: TTagged;
begin
  if IsJSFunction(V) then
    Super := FunctionName(V)
  else
    Super := NoSideEffectsToString(V);
  if StringLength(Super) = 0 then
    Super := Str[sNull];
  if StringLength(FunctionName(Function_)) = 0 then
    ThrowTypeError(TMessageTemplate.kNotSuperConstructorAnonymousClass, Super);
  ThrowTypeError(TMessageTemplate.kNotSuperConstructor, Super, FunctionName(Function_));
end;

function FindNonDefaultConstructor(Function_, NewTarget: TTagged; out Output: TTagged): Boolean;
var
  Kind: TFunctionKind;
  F: PSharedFunctionInfo;
begin
  Result := False;
  repeat
    Function_ := GetPrototypeOf(Function_);
    Output := Function_;
    if not IsJSFunction(Function_) then
      Exit;
    F := Shared(JSFunction(Function_).Shared);
    { one with fields does something }
    if TSharedFlag.kRequiresInstanceMembersInitializer in F.Flags then
      Exit;
    if [TSharedFlag.kClassScopeHasPrivateBrand] * F.Flags <> [] then
      Exit;
    Kind := TFunctionKind(F.Kind);
    if Kind = TFunctionKind.kDefaultBaseConstructor then
    begin
      Output := NewObjectFromConstructor(Function_, NewTarget);
      Exit(True);
    end;
  until Kind <> TFunctionKind.kDefaultDerivedConstructor;
end;

function LoadFromSuper(Receiver, HomeObject: TTagged; const Key: TTagged): TTagged;
var
  Holder: TTagged;
  K: TPropertyKey;
begin
  Holder := GetPrototypeOf(HomeObject);
  K := ToPropertyKey(Key);
  if not IsReceiver(Holder) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoadWithProperty, Holder, KeyToValue(K));
  Result := GetProperty(Holder, K, Receiver);
end;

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
