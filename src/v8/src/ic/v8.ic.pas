{ v8.ic - reading and writing properties from bytecode, which remembers where it found them last time. After Chromium
  150's v8/src/ic/*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see licences/v8.txt.
  A place for feedback is two values. The first one is the map of the objects that it knows, and the second one is what
  to do with them: a small number for a field of the object itself, or IC_HANDLER. With several maps the first one is a
  FIXED_ARRAY of such pairs, and once there are too many it is the hole.
  What is different here: V8 watches each prototype that a handler depends on. Here a number counts the changes of all
  prototypes together. }
unit v8.ic;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ Slot is nil if there is no place for feedback }
function LoadNamed(V, Name: TTagged; Slot: PTagged): TTagged;
function LoadKeyed(V, Key: TTagged; Slot: PTagged): TTagged;
procedure StoreNamed(V, Name, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
procedure StoreKeyed(V, Key, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
{ without asking prototypes: fields of classes and literals }
procedure DefineNamedOwn(V, Name, Value: TTagged; Slot: PTagged);
procedure DefineKeyedOwn(V, Key, Value: TTagged);

{ of scripts: let, const and class first, then what the global object has }
function LoadGlobal(Name: TTagged; Slot: PTagged; IsInsideTypeof: Boolean): TTagged;
procedure StoreGlobal(Name, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
{ the variables of a new script become known. Those of the global object with the same names are hidden }
procedure AddScriptContext(Context: TTagged);
{ a list of three: the context, and as small numbers which slot and what kind of variable. 0 if there is none }
function FindScriptVariable(Name: TTagged): TTagged;

{ names with # }
function LoadPrivate(V, Symbol: TTagged): TTagged;
procedure StorePrivate(V, Symbol, Value: TTagged);
procedure DefinePrivate(V, Symbol, Value: TTagged);

{ The same as LoadNamed, StoreNamed and DefineNamedOwn for places that see all kinds of objects and names and have no
  slot. What was learned about a map and a name is in a table for all of them. Name is internalized, or a symbol, and no
  number. }
function LoadAnyNamed(V, Name: TTagged): TTagged;
procedure StoreAnyNamed(V, Name, Value: TTagged; IsStrict: Boolean);
procedure DefineAnyNamed(V, Name, Value: TTagged);
{ hasOwnProperty. Name may be any value here }
function HasOwnAny(V, Name: TTagged): Boolean;

{ --- what the machine code of v8.baseline_compiler has to know --- }

const
  { the lowest bits of a handler }
  kInObject = 0;
  kOutOfObject = 1;
  kInDictionary = 2;
  kArrayLength = 3;
  kStringLength = 4;
  { nobody has it }
  kNowhere = 5;
  { a pair of functions. The rest of the number is a whole handler again, which says where that is }
  kAccessor = 6;
  { the property prototype of a function }
  kFunctionPrototype = 7;
  kKindMask = 7;
  kKindShift = 3;

  { of IC_HANDLER }
  kHandlerEpoch = 0;
  { or the new map of the object }
  kHandlerHolder = 1;
  kHandlerPlace = 2;

const
  kManyCount = 4096;

type
  TManyEntry = record
    Map, Name, Handler: TTagged;
    { so that the size is a power of 2 }
    Unused: TTagged;
  end;
  { Which is for reading, for writing, and for making a property. The last two are not the same: writing asks the
    prototypes whether they have a setter, and making does not care, but what it makes can be enumerated and
    deleted. kHas is for the question whether the object itself has such a property: 1 for yes and 2 for no. }
  TAccessMode = (kRead, kWrite, kDefine, kHas);

var
  { Some places see many kinds of objects, such as a function that is called for all of them, or o[k]. They have a table
    together, where a map and a name have one place that they may be at. }
  Many: array[TAccessMode, 0..kManyCount - 1] of TManyEntry;

implementation

uses
  v8.contexts, v8.dictionary, v8.elements_kind, v8.execution, v8.globals, v8.heap, v8.isolate, v8.js_array_buffer,
    v8.js_objects, v8.map,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.scope_info, v8.string_;

const
  kMaximumPolymorphism = 4;

{ --- places --- }

{ Every place in a script that reads or writes a property has a slot of two words. At first it remembers one map and
  what to do with objects of that map; later perhaps a list of up to four. A line of a script nearly always sees the
  same kind of object, so this answers most questions at once. }
function FindHandler(Slot: PTagged; Map: TTagged): TTagged; inline;
var
  List: PFixedArray;
  I: LongInt;
begin
  if Slot^ = Map then
    Exit(Slot[1]);
  Result := 0;
  if (Slot^ = 0) or (PTagged(At(Slot^))^ <> Maps[TInstanceType.FIXED_ARRAY]) then
    Exit;
  List := FixedArray(Slot^);
  I := 0;
  while I < List.Length do
  begin
    if List.Items[I] = Map then
      Exit(List.Items[I + 1]);
    Inc(I, 2);
  end;
end;

var
  { what is given for a slot where there is none, so that the table is used }
  NoSlot: array[0..1] of TTagged;
  HasCallback: Boolean;

{ After each collection of garbage, as another object may then lie where a map was. }
procedure ClearMany;
begin
  FillChar(Many, SizeOf(Many), 0);
end;

function PlaceInMany(Map, Name: TTagged): LongInt; inline;
begin
  { both are addresses that are multiples of 8, and names have some distance from each other }
  Result := (Map shr 3 xor Map shr 13 xor Name shr 3) and (kManyCount - 1);
end;

function FindInMany(Mode: TAccessMode; Map, Name: TTagged): TTagged; inline;
var
  E: ^TManyEntry;
begin
  E := @Many[Mode, PlaceInMany(Map, Name)];
  if (E.Map = Map) and (E.Name = Name) then
    Result := E.Handler
  else
    Result := 0;
end;

procedure RememberMany(Mode: TAccessMode; Map, Name, Handler: TTagged);
var
  E: ^TManyEntry;
begin
  if not HasCallback then
  begin
    HasCallback := True;
    AddWeakCallback(ClearMany);
  end;
  E := @Many[Mode, PlaceInMany(Map, Name)];
  E.Map := Map;
  E.Name := Name;
  E.Handler := Handler;
end;

{ Slot learns how it is with objects of this map. }
procedure Remember(Slot: PTagged; Map, Handler, Name: TTagged; Mode: TAccessMode);
var
  List: PFixedArray;
  I: LongInt;
  New: TTagged;
begin
  if Slot = nil then
    Exit;
  { The hole says that this place has seen too many kinds of objects. }
  if Slot^ = TheHoleValue then
  begin
    RememberMany(Mode, Map, Name, Handler);
    Exit;
  end;
  if (Slot^ = 0) or (Slot^ = Map) then
  begin
    Slot^ := Map;
    Slot[1] := Handler;
    Exit;
  end;
  if PTagged(At(Slot^))^ <> Maps[TInstanceType.FIXED_ARRAY] then
  begin
    New := NewArrayOf([Slot^, Slot[1], Map, Handler]);
    Slot^ := New;
    Slot[1] := 0;
    Exit;
  end;
  List := FixedArray(Slot^);
  I := 0;
  while I < List.Length do
  begin
    if List.Items[I] = Map then
    begin
      List.Items[I + 1] := Handler;
      Exit;
    end;
    Inc(I, 2);
  end;
  { Longer lists take longer to search than the table does. }
  if List.Length >= 2 * kMaximumPolymorphism then
  begin
    Slot^ := TheHoleValue;
    RememberMany(Mode, Map, Name, Handler);
    Exit;
  end;
  New := CopyFixedArray(Slot^, List.Length, List.Length + 2);
  FixedArray(New).Items[List.Length] := Map;
  FixedArray(New).Items[List.Length + 1] := Handler;
  Slot^ := New;
end;

{ Fields are either in the object itself or, if that is full, in an array beside it. }
function PlaceSlot(V: TTagged; Place: LongInt): PTagged; inline;
begin
  if Place and kKindMask = kInObject then
    Result := PTagged(At(V)) + Place shr kKindShift
  else
    Result := @FixedArray(JSObject(V).Properties).Items[Place shr kKindShift];
end;

{ Puts the place into a single small number, which is the handler then. }
function PlaceOfField(Map: PMap; Field: LongInt): LongInt; inline;
begin
  if Field < Map.InObjectCount then
    Result := (Map.InObjectOffset div kTaggedSize + Field) shl kKindShift or kInObject
  else
    Result := (Field - Map.InObjectCount) shl kKindShift or kOutOfObject;
end;

{ For a property that was found in a prototype. It holds as long as no prototype changes: whenever one does,
  PrototypeEpoch goes up, and all these handlers are out of date at once. }
function NewHandler(Holder: TTagged; Place: LongInt): TTagged;
var
  P: PStruct;
begin
  Result := NewStruct(TInstanceType.IC_HANDLER);
  P := At(Result);
  P.Fields[kHandlerEpoch] := Smi(PrototypeEpoch);
  P.Fields[kHandlerHolder] := Holder;
  P.Fields[kHandlerPlace] := Smi(Place);
end;

{ Proxies, typed arrays, strings and the objects of Blink have rules of their own for their properties. }
function IsOrdinary(Map: PMap): Boolean; inline;
var
  InstanceType: TInstanceType;
begin
  InstanceType := Map.InstanceType;
  Result := not (TMapFlag.kIsAccessCheckNeeded in Map.Flags) and ((InstanceType > LAST_SPECIAL_RECEIVER) or
    (InstanceType in [TInstanceType.JS_ARRAY,
    TInstanceType.JS_ARGUMENTS_OBJECT, TInstanceType.JS_PRIMITIVE_WRAPPER]));
end;

{ The pair of functions that H, a handler with kAccessor, stands for. It is looked up each time, as others may take its
  place without a sign. }
function PairOfHandler(H: PStruct): PAccessorPair; inline;
var
  Place: LongInt;
begin
  Place := SmiValue(H.Fields[kHandlerPlace]) shr kKindShift;
  if Place and kKindMask = kInObject then
    Result := At(PTagged(At(H.Fields[kHandlerHolder]))[Place shr kKindShift])
  else
    Result := At(FixedArray(JSObject(H.Fields[kHandlerHolder]).Properties).Items[Place shr kKindShift]);
end;

function IsNative(const P: TOwnProperty; Id: TNativeProperty): Boolean; inline;
begin
  Result := (P.Kind = TPropertyKind.kNative) and
    (SmiValue(PAccessorInfo(At(P.Value)).Id) = Ord(Id));
end;

{ --- reading --- }

{ Goes through the object and its prototypes, and remembers how it got there. }
function LoadNamedSlow(V, Name: TTagged; Slot: PTagged; Map: TTagged): TTagged;
var
  Holder: TTagged;
  P: TOwnProperty;
  M: PMap;
  Place: LongInt;
  Key: TPropertyKey;
begin
  Key := KeyOfName(Name);
  Holder := V;
  if not IsReceiver(V) then
  begin
    Holder := PrototypeForLookup(V);
    if Holder = 0 then
      ThrowLoadFromNullish(V, KeyToValue(Key));
    if IsString(V) and (Name = Str[sLength]) then
    begin
      Remember(Slot, Map, Smi(kStringLength), Name, TAccessMode.kRead);
      Exit(Smi(StringLength(V)));
    end;
  end;
  { objects with a dictionary share their maps }
  if (Map <> 0) and (IsReceiver(V) and (PMap(At(Map)).Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap] =
    [TMapFlag.kIsDictionaryMap])) then
    Slot := nil;
  if Slot = nil then
    Map := 0;
  repeat
    M := MapOf(Holder);
    if not IsOrdinary(M) then
      Exit(GetProperty(Holder, Key, V));
    if GetOwn(Holder, Key, P) then
      Break;
    Holder := M.Prototype;
    if Holder = NullValue then
    begin
      if Map <> 0 then
        Remember(Slot, Map, NewHandler(0, kNowhere), Name, TAccessMode.kRead);
      Exit(UndefinedValue);
    end;
    { Marks it as a prototype, so that a change to it counts up PrototypeEpoch. }
    if not (TMapFlag.kIsPrototypeMap in MapOf(Holder).Flags) then
      MakePrototypeMap(Holder);
  until False;
  { Found. Now in which of the places is it? }
  Result := P.Value;
  M := MapOf(Holder);
  Place := -1;
  case P.Kind of
    TPropertyKind.kData, TPropertyKind.kAccessor:
      if TMapFlag.kIsDictionaryMap in M.Flags then
        Place := (P.Entry + kEntryValue) shl kKindShift or kInDictionary
      else
        Place := PlaceOfField(M, DescriptorDetails(FixedArray(M.Descriptors), P.Entry) shr kDetailsShift);
    TPropertyKind.kNative:
      if (Name = Str[sLength]) and (M.InstanceType = TInstanceType.JS_ARRAY) and (Holder = V) then
        Place := kArrayLength
      else if (Name = Str[sPrototype]) and (M.InstanceType = TInstanceType.JS_FUNCTION) and (Holder = V) and
        IsNative(P, TNativeProperty.kFunctionPrototype) then
        Place := kFunctionPrototype;
  end;
  { Most members of the objects of a page are such: a function of their prototype. This is noted before it is called,
    as it may change anything, and then the note is out of date by itself. }
  if (P.Kind = TPropertyKind.kAccessor) and (Map <> 0) and (Holder <> V) and
    (PAccessorPair(At(P.Value)).Getter <> UndefinedValue) then
    Remember(Slot, Map, NewHandler(Holder, Place shl kKindShift or kAccessor), Name,
      TAccessMode.kRead);
  if P.Kind <> TPropertyKind.kData then
    Result := ValueOfProperty(Holder, P, Key, V);
  if (Map = 0) or (Place < 0) or (P.Kind = TPropertyKind.kAccessor) then
    Exit;
  if (Holder = V) and not (TMapFlag.kIsPrototypeMap in M.Flags) then
    Remember(Slot, Map, Smi(Place), Name, TAccessMode.kRead)
  else
    Remember(Slot, Map, NewHandler(Holder, Place), Name, TAccessMode.kRead);
end;

{  }
function LoadNamed(V, Name: TTagged; Slot: PTagged): TTagged;
var
  Map, Handler: TTagged;
  Place: LongInt;
  H: PStruct;
begin
  if (V and 1 = 0) or (Slot = nil) then
    Exit(LoadNamedSlow(V, Name, nil, 0));
  Map := PTagged(At(V))^;
  if Slot^ = Map then
    Handler := Slot[1]
  else if Slot^ = TheHoleValue then
    Handler := FindInMany(TAccessMode.kRead, Map, Name)
  else
    Handler := FindHandler(Slot, Map);
  { A small number is a place in the object itself; an object is a handler for a prototype. }
  if Handler and 1 = 0 then
  begin
    if Handler = 0 then
      Exit(LoadNamedSlow(V, Name, Slot, Map));
    Place := SmiValue(Handler);
    case Place and kKindMask of
      kInObject: Exit(PTagged(At(V))[Place shr kKindShift]);
      kOutOfObject: Exit(FixedArray(JSObject(V).Properties).Items[Place shr kKindShift]);
      kArrayLength: Exit(PJSArray(At(V)).Length);
      kFunctionPrototype: Exit(FunctionPrototype(V));
    else
      Exit(Smi(StringLength(V)));
    end;
  end;
  H := At(Handler);
  if H.Fields[kHandlerEpoch] <> Smi(PrototypeEpoch) then
    Exit(LoadNamedSlow(V, Name, Slot, Map));
  Place := SmiValue(H.Fields[kHandlerPlace]);
  case Place and kKindMask of
    kInObject: Result := PTagged(At(H.Fields[kHandlerHolder]))[Place shr kKindShift];
    kOutOfObject, kInDictionary:
      Result := FixedArray(JSObject(H.Fields[kHandlerHolder]).Properties).Items[Place shr kKindShift];
    kArrayLength: Result := PJSArray(At(V)).Length;
    kFunctionPrototype: Result := FunctionPrototype(V);
    kAccessor:
      begin
        Handler := PairOfHandler(H).Getter;
        if Handler = UndefinedValue then
          Exit(LoadNamedSlow(V, Name, Slot, Map));
        Result := Call(Handler, V);
      end;
  else
    Result := UndefinedValue;
  end;
end;

function IsPrivateName(Key: TTagged): Boolean; inline;
begin
  Result := HasType(Key, TInstanceType.SYMBOL) and (PSymbol(At(Key)).Flags and kSymbolIsPrivateName <> 0);
end;

{  }
function LoadAnyNamed(V, Name: TTagged): TTagged;
begin
  NoSlot[0] := TheHoleValue;
  Result := LoadNamed(V, Name, @NoSlot);
end;

function LoadKeyed(V, Key: TTagged; Slot: PTagged): TTagged;
var
  Elements: PFixedArray;
  Map: PMap;
  Index: LongInt;
  C: TChars;
  Known: TPropertyKey;
begin
  { The quick way for a[i], with an array, a typed array or a string. }
  if (Key and 1 = 0) and (V and 1 <> 0) and (LongInt(Key) >= 0) then
  begin
    Map := MapOf(V);
    Index := SmiValue(Key);
    if Map.InstanceType >= TInstanceType.JS_GLOBAL_OBJECT then
    begin
      Elements := FixedArray(JSObject(V).Elements);
      if (Elements.Map = Maps[TInstanceType.FIXED_ARRAY]) and (Index < Elements.Length) then
      begin
        Result := Elements.Items[Index];
        if Result <> TheHoleValue then
          Exit;
        if IsFastArray(V) then
          Exit(UndefinedValue);
      end
      else if (Map.InstanceType = TInstanceType.JS_ARRAY) and IsFastArray(V) then
        { Behind the end, where many loops look last. Nobody else has elements that could be found instead. }
        Exit(UndefinedValue)
      else if (Map.InstanceType = TInstanceType.JS_TYPED_ARRAY) and (LongWord(Index) < TypedArrayLength(V)) then
        Exit(TypedArrayGet(V, Index));
    end
    else if (Map.InstanceType < FIRST_NONSTRING) and (Index < StringLength(V)) then
    begin
      C := Chars(V);
      Exit(StringFromCharCode(CharAt(C, Index)));
    end;
  end;
  { A name that is no number, as in o["x"], or a symbol that is not private. }
  if (Key and 1 <> 0) and (V and 1 <> 0) then
    if IsInternalized(TypeOf(Key)) then
    begin
      if PName(At(Key)).Hash and (kHashIsKnown or kHashIsIndex) = kHashIsKnown then
        Exit(LoadAnyNamed(V, Key));
    end
    else if (TypeOf(Key) = TInstanceType.SYMBOL) and (PSymbol(At(Key)).Flags and kSymbolIsPrivate = 0) then
      Exit(LoadAnyNamed(V, Key));
  { A text that is no name yet, as scripts put them together from others. As soon as it is one, it goes the same way. }
  if (Key and 1 <> 0) and (V and 1 <> 0) and (TypeOf(Key) < FIRST_NONSTRING) then
  begin
    Known := ToPropertyKey(Key);
    if Known.Name <> 0 then
      Exit(LoadAnyNamed(V, Known.Name));
    { It has the form of a number, as names have in a loop with for ... in over an array. The largest small number is
      half of what an index may be. }
    if (Known.Index <= kSmiMaxValue) and IsReceiver(V) then
      Exit(LoadKeyed(V, Smi(Known.Index), nil));
    Exit(GetV(V, Known));
  end;
  if IsNullOrUndefined(V) then
    { its toString is not called then }
    if IsReceiver(Key) then
      ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoad, V)
    else
      ThrowLoadFromNullish(V, KeyToValue(ToPropertyKey(Key)));
  if IsPrivateName(Key) then
    Exit(LoadPrivate(V, Key));
  Result := GetV(V, ToPropertyKey(Key));
end;

{ --- writing --- }

{ The object gets another map, which has one property more, and the value goes into its field. }
procedure RunTransition(V: TTagged; H: PStruct; Value: TTagged); inline;
var
  Place: LongInt;
begin
  Place := SmiValue(H.Fields[kHandlerPlace]);
  MigrateToMap(V, H.Fields[kHandlerHolder]);
  PlaceSlot(V, Place)^ := Value;
end;

{ As in "this.x = 1" of a constructor: the next object takes the same way from one map to the next. }
procedure AddAndRemember(V, Name, Value: TTagged; Slot: PTagged; Mode: TAccessMode);
var
  Map, New: TTagged;
begin
  Map := JSObject(V).Map;
  AddProperty(V, KeyOfName(Name), Value, kNoAttributes);
  New := JSObject(V).Map;
  if (Slot = nil) or (PMap(At(Map)).Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap] <> []) or
    (TMapFlag.kIsDictionaryMap in PMap(At(New)).Flags) then
    Exit;
  Remember(Slot, Map, NewHandler(New, PlaceOfField(At(New), PMap(At(New)).FieldCount - 1)), Name, Mode);
end;

{  }
procedure StoreNamedSlow(V, Name, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
const
  kThrows: array[Boolean] of TShouldThrow = (TShouldThrow.kDontThrow, TShouldThrow.kThrowOnError);
var
  Holder: TTagged;
  P: TOwnProperty;
  M, N: PMap;
  Place: LongInt;
  Key: TPropertyKey;
begin
  Key := KeyOfName(Name);
  if not IsReceiver(V) then
  begin
    if IsNullOrUndefined(V) then
      ThrowTypeError(TMessageTemplate.kNonObjectPropertyStoreWithProperty, V, Name);
    SetOnPrimitive(V, Key, Value, kThrows[IsStrict]);
    Exit;
  end;
  M := MapOf(V);
  if not IsOrdinary(M) then
  begin
    SetProperty(V, Key, Value, V, kThrows[IsStrict]);
    Exit;
  end;
  if GetOwn(V, Key, P) then
  begin
    if (P.Kind <> TPropertyKind.kData) or (P.Attributes and kReadOnly <> 0) or (P.Slot = nil) then
    begin
      SetProperty(V, Key, Value, V, kThrows[IsStrict]);
      Exit;
    end;
    { The usual case: the property is there, and can be written. }
    P.Slot^ := Value;
    if (Slot <> nil) and (M.Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap] = []) then
      Remember(Slot, JSObject(V).Map, Smi(PlaceOfField(M, DescriptorDetails(FixedArray(M.Descriptors), P.Entry) shr
        kDetailsShift)), Name, TAccessMode.kWrite);
    Exit;
  end;
  { A setter or a value that cannot be written, in any of the prototypes, has a say in it. Without one the object gets a
    property of its own. }
  Holder := M.Prototype;
  while Holder <> NullValue do
  begin
    if not (TMapFlag.kIsPrototypeMap in MapOf(Holder).Flags) then
      MakePrototypeMap(Holder);
    if not IsOrdinary(MapOf(Holder)) then
      Break;
    if GetOwn(Holder, Key, P) then
    begin
      if (P.Kind = TPropertyKind.kData) and (P.Attributes and kReadOnly = 0) then
        Holder := NullValue
      else if (P.Kind = TPropertyKind.kAccessor) and (Slot <> nil) and
        (M.Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap] = []) and
        (PAccessorPair(At(P.Value)).Setter <> UndefinedValue) then
      begin
        { noted before it is called, as with getters }
        N := MapOf(Holder);
        if TMapFlag.kIsDictionaryMap in N.Flags then
          Place := (P.Entry + kEntryValue) shl kKindShift or kInDictionary
        else
          Place := PlaceOfField(N, DescriptorDetails(FixedArray(N.Descriptors), P.Entry) shr kDetailsShift);
        Remember(Slot, JSObject(V).Map, NewHandler(Holder, Place shl kKindShift or kAccessor), Name,
          TAccessMode.kWrite);
      end;
      Break;
    end;
    Holder := MapOf(Holder).Prototype;
  end;
  if (Holder <> NullValue) or not (TMapFlag.kIsExtensible in M.Flags) then
    SetProperty(V, Key, Value, V, kThrows[IsStrict])
  else
    AddAndRemember(V, Name, Value, Slot, TAccessMode.kWrite);
end;

{  }
procedure StoreNamed(V, Name, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
var
  Map, Handler: TTagged;
  H: PStruct;
begin
  if (V and 1 = 0) or (Slot = nil) then
  begin
    StoreNamedSlow(V, Name, Value, nil, IsStrict);
    Exit;
  end;
  Map := PTagged(At(V))^;
  if Slot^ = Map then
    Handler := Slot[1]
  else if Slot^ = TheHoleValue then
    Handler := FindInMany(TAccessMode.kWrite, Map, Name)
  else
    Handler := FindHandler(Slot, Map);
  if Handler <> 0 then
  begin
    { The property is there already. }
    if Handler and 1 = 0 then
    begin
      PlaceSlot(V, SmiValue(Handler))^ := Value;
      Exit;
    end;
    H := At(Handler);
    if H.Fields[kHandlerEpoch] = Smi(PrototypeEpoch) then
      if SmiValue(H.Fields[kHandlerPlace]) and kKindMask <> kAccessor then
      begin
        RunTransition(V, H, Value);
        Exit;
      end
      else if PairOfHandler(H).Setter <> UndefinedValue then
      begin
        Call(PairOfHandler(H).Setter, V, Value);
        Exit;
      end;
  end;
  StoreNamedSlow(V, Name, Value, Slot, IsStrict);
end;

{  }
procedure StoreKeyed(V, Key, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
const
  kThrows: array[Boolean] of TShouldThrow = (TShouldThrow.kDontThrow, TShouldThrow.kThrowOnError);
var
  Elements: PFixedArray;
  Map: PMap;
  Index: LongInt;
begin
  if (Key and 1 = 0) and (V and 1 <> 0) and (LongInt(Key) >= 0) then
  begin
    Map := MapOf(V);
    Index := SmiValue(Key);
    if Map.InstanceType >= TInstanceType.JS_GLOBAL_OBJECT then
    begin
      { its numbers lie elsewhere, and its elements are the empty array }
      if (Map.InstanceType = TInstanceType.JS_TYPED_ARRAY) and (LongWord(Index) < TypedArrayLength(V)) and
        not IsImmutable(V) then
      begin
        TypedArraySet(V, Index, Value);
        Exit;
      end;
      Elements := FixedArray(JSObject(V).Elements);
      if Elements.Map = Maps[TInstanceType.FIXED_ARRAY] then
      begin
        if (Index < Elements.Length) and (Elements.Items[Index] <> TheHoleValue) then
        begin
          Elements.Items[Index] := Value;
          Exit;
        end;
        { a[a.length] = x is what push() does. }
        if (Map.InstanceType = TInstanceType.JS_ARRAY) and (PJSArray(At(V)).Length = Key) and IsFastArray(V) and
          IsLengthWritable(V) and (TMapFlag.kIsExtensible in Map.Flags) then
        begin
          ArrayPush(V, Value);
          Exit;
        end;
      end;
    end;
  end;
  { a name that is no number, as in o["x"] = 1: what was learned about such a map and name holds for all places }
  if (Key and 1 <> 0) and (V and 1 <> 0) and IsInternalized(TypeOf(Key)) and
    (PName(At(Key)).Hash and (kHashIsKnown or kHashIsIndex) = kHashIsKnown) then
  begin
    StoreAnyNamed(V, Key, Value, IsStrict);
    Exit;
  end;
  if IsPrivateName(Key) and not IsNullOrUndefined(V) then
  begin
    StorePrivate(V, Key, Value);
    Exit;
  end;
  if not IsReceiver(V) then
  begin
    if IsNullOrUndefined(V) then
      ThrowTypeError(TMessageTemplate.kNonObjectPropertyStoreWithProperty, V, Key);
    SetOnPrimitive(V, ToPropertyKey(Key), Value, kThrows[IsStrict]);
    Exit;
  end;
  SetProperty(V, ToPropertyKey(Key), Value, V, kThrows[IsStrict]);
end;

{ For the names in an object literal. Unlike an assignment this never asks the prototypes. Most often the property is
  there already: a literal is copied from a model that has all of its names, and only the values that have to be
  calculated come in here one by one. }
procedure DefineNamedOwn(V, Name, Value: TTagged; Slot: PTagged);
var
  Map, Handler: TTagged;
  M: PMap;
  P: TOwnProperty;
begin
  Map := PTagged(At(V))^;
  if Slot <> nil then
  begin
    if Slot^ = TheHoleValue then
      Handler := FindInMany(TAccessMode.kDefine, Map, Name)
    else
      Handler := FindHandler(Slot, Map);
    { its place is known from the last time }
    if (Handler <> 0) and (Handler and 1 = 0) then
    begin
      PlaceSlot(V, SmiValue(Handler))^ := Value;
      Exit;
    end;
    if (Handler <> 0) and (PStruct(At(Handler)).Fields[kHandlerEpoch] = Smi(PrototypeEpoch)) then
    begin
      RunTransition(V, At(Handler), Value);
      Exit;
    end;
  end;
  M := PMap(At(Map));
  if not IsOrdinary(M) then
    CreateDataProperty(V, KeyOfName(Name), Value, TShouldThrow.kThrowOnError)
  else if GetOwn(V, KeyOfName(Name), P) then
  begin
    { a value that anybody may change: that is what a literal makes, so nothing but the value is new }
    if (P.Kind = TPropertyKind.kData) and (P.Attributes = kNoAttributes) and (P.Slot <> nil) then
    begin
      P.Slot^ := Value;
      if (Slot <> nil) and (M.Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap] = []) then
        Remember(Slot, Map, Smi(PlaceOfField(M, DescriptorDetails(FixedArray(M.Descriptors), P.Entry) shr
          kDetailsShift)), Name, TAccessMode.kDefine);
    end
    else
      CreateDataProperty(V, KeyOfName(Name), Value, TShouldThrow.kThrowOnError);
  end
  else if TMapFlag.kIsExtensible in M.Flags then
    AddAndRemember(V, Name, Value, Slot, TAccessMode.kDefine)
  else
    CreateDataProperty(V, KeyOfName(Name), Value, TShouldThrow.kThrowOnError);
end;

procedure StoreAnyNamed(V, Name, Value: TTagged; IsStrict: Boolean);
begin
  NoSlot[0] := TheHoleValue;
  StoreNamed(V, Name, Value, @NoSlot, IsStrict);
end;

procedure DefineAnyNamed(V, Name, Value: TTagged);
begin
  NoSlot[0] := TheHoleValue;
  DefineNamedOwn(V, Name, Value, @NoSlot);
end;

function HasOwnAny(V, Name: TTagged): Boolean;
const
  kYes = 1;
  kNo = 2;
  kAnswers: array[Boolean] of LongInt = (kNo, kYes);
var
  Map, Known: TTagged;
  M: PMap;
  Key: TPropertyKey;
begin
  { While an object has no dictionary, its map alone says which names it has, and maps do not change, except for those
    of prototypes. Libraries ask this for the same few kinds of objects again and again. }
  if (V and 1 <> 0) and (Name and 1 <> 0) and IsInternalized(TypeOf(Name)) and
    (PName(At(Name)).Hash and (kHashIsKnown or kHashIsIndex) = kHashIsKnown) then
  begin
    Map := PTagged(At(V))^;
    Known := FindInMany(TAccessMode.kHas, Map, Name);
    if Known <> 0 then
      Exit(Known = Smi(kYes));
    M := PMap(At(Map));
    if ((M.InstanceType = TInstanceType.JS_OBJECT) or (M.InstanceType = TInstanceType.JS_ARRAY)) and IsOrdinary(M) and
      (M.Flags * [TMapFlag.kIsDictionaryMap, TMapFlag.kIsPrototypeMap, TMapFlag.kHasNamedInterceptor] = []) then
    begin
      Result := HasOwnProperty(V, KeyOfName(Name));
      RememberMany(TAccessMode.kHas, Map, Name, Smi(kAnswers[Result]));
      Exit;
    end;
  end;
  { the key comes first, as its toString may throw }
  Key := ToPropertyKey(Name);
  Result := HasOwnProperty(ToObject(V), Key);
end;

procedure DefineKeyedOwn(V, Key, Value: TTagged);
begin
  CreateDataProperty(V, ToPropertyKey(Key), Value, TShouldThrow.kThrowOnError);
end;

{ --- variables of scripts --- }

{ let, const and class of all scripts of the page are in one table: name, context, place. }
function FindScriptVariable(Name: TTagged): TTagged;
var
  Table: TTagged;
  Entry: LongInt;
begin
  Table := Native(TNativeSlot.sScriptContexts);
  Entry := FindName(Table, Name);
  if Entry < 0 then
    Exit(0);
  Result := FixedArray(Table).Items[Entry + kEntryValue];
end;

{ Enters the new ones of a script that is about to run. }
procedure AddScriptContext(Context: TTagged);
var
  Info: PScopeInfo;
  Names: PFixedArray;
  I, Entry, Bits: LongInt;
  D: PFixedArray;
  Properties, Cell, New: TTagged;
begin
  Info := ScopeInfoOf(FixedArray(Context).Items[kContextScopeInfo]);
  Names := FixedArray(Info.LocalNames);
  Properties := JSObject(Native(TNativeSlot.sGlobalObject)).Properties;
  D := FixedArray(Properties);
  for I := 0 to Names.Length - 1 do
  begin
    Bits := SmiValue(FixedArray(Info.LocalInfos).Items[I]);
    Entry := FindName(Native(TNativeSlot.sScriptContexts), Names.Items[I]);
    New := NewArrayOf([Context, Smi(I + ContextHeaderLength(Info)), Smi(Bits and 15)]);
    if Entry >= 0 then
      FixedArray(Native(TNativeSlot.sScriptContexts)).Items[Entry + kEntryValue] := New
    else
      SetNative(TNativeSlot.sScriptContexts, AddName(Native(TNativeSlot.sScriptContexts), Names.Items[I], New, 0));
    { who knows the cell must look again }
    Entry := FindName(Properties, Names.Items[I]);
    if Entry >= 0 then
    begin
      Cell := D.Items[Entry + kEntryValue];
      New := NewStruct(TInstanceType.PROPERTY_CELL);
      PPropertyCell(At(New)).Name := PPropertyCell(At(Cell)).Name;
      PPropertyCell(At(New)).Value := PPropertyCell(At(Cell)).Value;
      PPropertyCell(At(New)).Details := PPropertyCell(At(Cell)).Details;
      PPropertyCell(At(Cell)).Value := TheHoleValue;
      D.Items[Entry + kEntryValue] := New;
    end;
  end;
end;

{ Every property of the global object has a small cell of its own that holds the value. A script that knows the cell
  need not look for the name again. }
function FindCell(Name: TTagged): TTagged;
var
  D: TTagged;
  Entry: LongInt;
begin
  D := JSObject(Native(TNativeSlot.sGlobalObject)).Properties;
  Entry := FindName(D, Name);
  if Entry < 0 then
    Exit(0);
  Result := FixedArray(D).Items[Entry + kEntryValue];
  if SmiValue(PPropertyCell(At(Result)).Details) and kAccessorBit <> 0 then
    Result := 0;
end;

{  }
function LoadGlobal(Name: TTagged; Slot: PTagged; IsInsideTypeof: Boolean): TTagged;
var
  Found: TTagged;
  Key: TPropertyKey;
begin
  if (Slot <> nil) and (Slot^ <> 0) then
    if PTagged(At(Slot^))^ = Maps[TInstanceType.PROPERTY_CELL] then
    begin
      Result := PPropertyCell(At(Slot^)).Value;
      if (Result <> TheHoleValue) and (SmiValue(PPropertyCell(At(Slot^)).Details) and kAccessorBit = 0) then
        Exit;
    end
    else
    begin
      Result := FixedArray(FixedArray(Slot^).Items[0]).Items[SmiValue(FixedArray(Slot^).Items[1])];
      if Result <> TheHoleValue then
        Exit;
    end;
  { Variables of scripts come before properties of the global object. }
  Found := FindScriptVariable(Name);
  if Found <> 0 then
  begin
    Result := FixedArray(FixedArray(Found).Items[0]).Items[SmiValue(FixedArray(Found).Items[1])];
    if Result = TheHoleValue then
      ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kAccessedUninitializedVariable, Name);
    if Slot <> nil then
      Slot^ := Found;
    Exit;
  end;
  Found := FindCell(Name);
  if Found <> 0 then
  begin
    if Slot <> nil then
      Slot^ := Found;
    Exit(PPropertyCell(At(Found)).Value);
  end;
  Key := KeyOfName(Name);
  if HasProperty(Native(TNativeSlot.sGlobalObject), Key) then
    Exit(GetProperty(Native(TNativeSlot.sGlobalObject), Key, Native(TNativeSlot.sGlobalProxy)));
  { typeof is the only way to ask for a name that may not be there. }
  if not IsInsideTypeof then
    ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
  Result := UndefinedValue;
end;

{  }
procedure StoreGlobal(Name, Value: TTagged; Slot: PTagged; IsStrict: Boolean);
const
  kThrows: array[Boolean] of TShouldThrow = (TShouldThrow.kDontThrow, TShouldThrow.kThrowOnError);
var
  Found: TTagged;
  Place: PTagged;
  Cell: PPropertyCell;
begin
  Found := 0;
  if Slot <> nil then
    Found := Slot^;
  if (Found = 0) or (PTagged(At(Found))^ <> Maps[TInstanceType.PROPERTY_CELL]) then
  begin
    if Found = 0 then
      Found := FindScriptVariable(Name);
    if Found <> 0 then
    begin
      Place := @FixedArray(FixedArray(Found).Items[0]).Items[SmiValue(FixedArray(Found).Items[1])];
      if Place^ = TheHoleValue then
        ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kAccessedUninitializedVariable, Name);
      if TVariableMode(SmiValue(FixedArray(Found).Items[2])) in [TVariableMode.kConst, TVariableMode.kUsing,
        TVariableMode.kAwaitUsing] then
        ThrowTypeError(TMessageTemplate.kConstAssign, Name);
      Place^ := Value;
      if Slot <> nil then
        Slot^ := Found;
      Exit;
    end;
    Found := FindCell(Name);
  end;
  if Found <> 0 then
  begin
    Cell := At(Found);
    if (Cell.Value <> TheHoleValue) and (SmiValue(Cell.Details) and (kAccessorBit or kReadOnly shl kAttributesShift) =
      0)
      then
    begin
      Cell.Value := Value;
      if Slot <> nil then
        Slot^ := Found;
      Exit;
    end;
  end;
  if Slot <> nil then
  begin
    { it may be a variable of a script now }
    if (Slot^ <> 0) and (FindScriptVariable(Name) <> 0) then
    begin
      Slot^ := 0;
      StoreGlobal(Name, Value, Slot, IsStrict);
      Exit;
    end;
    Slot^ := 0;
  end;
  { Otherwise writing to an unknown name makes a new property of the global object. }
  if IsStrict and not HasProperty(Native(TNativeSlot.sGlobalObject), KeyOfName(Name)) then
    ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
  SetProperty(Native(TNativeSlot.sGlobalObject), KeyOfName(Name), Value, Native(TNativeSlot.sGlobalProxy),
    kThrows[IsStrict]);
end;

{ --- names with # --- }

{ #x is a symbol that nobody else can get hold of. If the object does not have it, that is an error and not undefined. A
  brand is a mark on objects of a class that has private methods. }
function LoadPrivate(V, Symbol: TTagged): TTagged;
var
  P: TOwnProperty;
begin
  if IsNullOrUndefined(V) then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoad, V);
  if not IsReceiver(V) or not GetOwn(V, KeyOfName(Symbol), P) then
  begin
    if PSymbol(At(Symbol)).Flags and kSymbolIsPrivateBrand <> 0 then
      ThrowTypeError(TMessageTemplate.kInvalidPrivateBrandInstance, PSymbol(At(Symbol)).Description);
    ThrowTypeError(TMessageTemplate.kInvalidPrivateMemberRead, PSymbol(At(Symbol)).Description);
  end;
  Result := P.Value;
end;

procedure StorePrivate(V, Symbol, Value: TTagged);
var
  P: TOwnProperty;
begin
  if not IsReceiver(V) or not GetOwn(V, KeyOfName(Symbol), P) then
    ThrowTypeError(TMessageTemplate.kInvalidPrivateMemberWrite, PSymbol(At(Symbol)).Description);
  P.Slot^ := Value;
end;

{ Two fields of the same name can only come about when a constructor returns an object that has been through it before.
  }
procedure DefinePrivate(V, Symbol, Value: TTagged);
var
  P: TOwnProperty;
begin
  if GetOwn(V, KeyOfName(Symbol), P) then
    if PSymbol(At(Symbol)).Flags and kSymbolIsPrivateBrand <> 0 then
      ThrowTypeError(TMessageTemplate.kInvalidPrivateBrandReinitialization, PSymbol(At(Symbol)).Description)
    else
      ThrowTypeError(TMessageTemplate.kInvalidPrivateFieldReinitialization, PSymbol(At(Symbol)).Description);
  AddProperty(V, KeyOfName(Symbol), Value, kDontEnum);
end;

end.
