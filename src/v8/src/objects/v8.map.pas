{ v8.map - what objects have in common: which properties there are and where, the prototype and the type. After Chromium
  150's v8/src/objects/map.*, descriptor-array.*, transitions.*, lookup-cache.* and map-updater.*. Copyright 2012 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here:
  - All properties are in fields of the object, also pairs of functions. In a map there are only those AccessorInfo that
    built-in objects have for something of their own. So all objects that are built in the same way share a map.
  - A map does not say what kind of value a field has.
  - An object that is a prototype has a map for itself, which is changed in place when a property is added. }
unit v8.map;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.dictionary;

const
  kDescriptorsHeader = 2;
  kDescriptorSize = 3;
  { an object with more than these outside of itself gets a dictionary }
  kMaximumOutOfObjectFields = 128;
  kMaximumDescriptors = 1020;
  kMaximumTransitions = 1536;

var
  { goes up when something about a prototype changes that others may remember }
  PrototypeEpoch: LongInt;

function NewMap(InstanceType: TInstanceType; InstanceSize, InObjectCount: LongInt; Prototype: TTagged;
  Flags: TMapFlags = [TMapFlag.kIsExtensible]): TTagged;
{ without transitions, and it did not grow from the other }
function CopyMap(Map: TTagged): TTagged;

function DescriptorKey(D: PFixedArray; Index: LongInt): TTagged; inline;
function DescriptorDetails(D: PFixedArray; Index: LongInt): LongInt; inline;
{ AccessorInfo, or 0 if it is in a field }
function DescriptorValue(D: PFixedArray; Index: LongInt): TTagged; inline;
{ the number of the property, or -1. Not for dictionaries }
function FindDescriptor(Map: PMap; Name: TTagged): LongInt; inline;

{ with one property more, which gets the next field, or Info if that is not 0. The result is 0 if it should have a
  dictionary instead. A map of a prototype stays itself }
function MapWithProperty(Map, Name: TTagged; IsAccessor: Boolean; Attributes: LongInt; Info: TTagged = 0): TTagged;
{ the same with other details of one that it has }
function MapWithDetails(Map: TTagged; Index: LongInt; IsAccessor: Boolean; Attributes: LongInt; Info: TTagged): TTagged;
{ None of them may be added, and all get these attributes too: kDontDelete, and kReadOnly }
function MapWithIntegrity(Map: TTagged; Attributes: LongInt): TTagged;
function MapWithPrototype(Map, Prototype: TTagged): TTagged;
{ the same for objects with a dictionary }
function NormalizedMap(Map: TTagged): TTagged;
{ of objects that a function makes }
function MapConstructor(Map: TTagged): TTagged;
{ one that belongs to this object alone. Prototypes always have one }
procedure MakePrototypeMap(V: TTagged);
{ to be called when a prototype changes otherwise }
procedure NotePrototypeChange(Map: PMap); inline;

{ where a field is }
function FieldSlot(V: TTagged; Map: PMap; Field: LongInt): PTagged; inline;
{ the object gets a map that has at least the same fields, and room for more }
procedure MigrateToMap(V, Map: TTagged);

implementation

uses
  v8.isolate, v8.roots, v8.heap;

type
  { Where a map has a property, remembered from the last time that somebody asked. }
  TLookupCacheEntry = record
    Map: PMap;
    Name: TTagged;
    Index: LongInt;
  end;

var
  LookupCache: array[0..1023] of TLookupCacheEntry;
  HasCallback: Boolean;

{ Has to happen after each collection of garbage, as another map may then lie in the same place, and when a map changes.
  }
procedure ClearLookupCache;
begin
  FillChar(LookupCache, SizeOf(LookupCache), 0);
end;

{ The map says of an object how large it is, what its properties are called and where they lie. All objects of the same
  shape share one. }
function NewMap(InstanceType: TInstanceType; InstanceSize, InObjectCount: LongInt; Prototype: TTagged;
  Flags: TMapFlags): TTagged;
var
  P: PMap;
begin
  if not HasCallback then
  begin
    HasCallback := True;
    AddWeakCallback(ClearLookupCache);
  end;
  Result := AllocateRaw(Maps[TInstanceType.MAP], SizeOf(TMap));
  P := At(Result);
  P.InstanceType := InstanceType;
  P.InstanceSize := InstanceSize + InObjectCount * kTaggedSize;
  P.TaggedStart := kTaggedSize;
  P.TaggedEnd := P.InstanceSize;
  P.InObjectOffset := InstanceSize;
  P.InObjectCount := InObjectCount;
  P.Visitor := TVisitorKind.kFixed;
  if InstanceType in [TInstanceType.JS_API_OBJECT, TInstanceType.JS_SPECIAL_API_OBJECT] then
    P.Visitor := TVisitorKind.kApiObject;
  P.Prototype := Prototype;
  P.ConstructorOrBackPointer := NullValue;
  P.Descriptors := EmptyDescriptorArray;
  P.NativeContext := CurrentNativeContext;
  P.Flags := Flags;
end;

{ A map with the same properties, which nothing leads to yet. }
function CopyMap(Map: TTagged): TTagged;
var
  P: PMap;
begin
  Result := AllocateRaw(Maps[TInstanceType.MAP], SizeOf(TMap));
  P := At(Result);
  P^ := PMap(At(Map))^;
  P.ConstructorOrBackPointer := MapConstructor(Map);
  P.Transitions := 0;
  P.PrototypeInfo := 0;
  Exclude(P.Flags, TMapFlag.kIsPrototypeMap);
end;

{ The field holds the map that this one came from. At the beginning of that chain stands the constructor. }
function MapConstructor(Map: TTagged): TTagged;
begin
  repeat
    Map := PMap(At(Map)).ConstructorOrBackPointer;
  until not HasType(Map, TInstanceType.MAP);
  Result := Map;
end;

{ --- descriptors --- }

{ A descriptor has three parts: the name, details such as whether it can be written, and a value or a pair of functions
  if it is not in the object itself. }
function DescriptorKey(D: PFixedArray; Index: LongInt): TTagged;
begin
  Result := D.Items[kDescriptorsHeader + Index * kDescriptorSize];
end;

function DescriptorDetails(D: PFixedArray; Index: LongInt): LongInt;
begin
  Result := SmiValue(D.Items[kDescriptorsHeader + Index * kDescriptorSize + 1]);
end;

function DescriptorValue(D: PFixedArray; Index: LongInt): TTagged;
begin
  Result := D.Items[kDescriptorsHeader + Index * kDescriptorSize + 2];
end;

procedure SetDescriptor(D: PFixedArray; Index: LongInt; Key: TTagged; Details: LongInt; Value: TTagged);
var
  I: LongInt;
begin
  I := kDescriptorsHeader + Index * kDescriptorSize;
  D.Items[I] := Key;
  D.Items[I + 1] := Smi(Details);
  D.Items[I + 2] := Value;
end;

{ For maps with many properties, where searching takes long. That a name is not there is remembered as well. }
function FindWithCache(Map: PMap; Name: TTagged): LongInt;
var
  D: PFixedArray;
  I, Hash: LongInt;
begin
  Hash := ((LongWord(PtrUInt(Map)) shr 4) xor (Name shr 3)) and High(LookupCache);
  if (LookupCache[Hash].Map = Map) and (LookupCache[Hash].Name = Name) then
    Exit(LookupCache[Hash].Index);
  D := FixedArray(Map.Descriptors);
  Result := -1;
  for I := 0 to Map.OwnDescriptorCount - 1 do
    if DescriptorKey(D, I) = Name then
    begin
      Result := I;
      Break;
    end;
  LookupCache[Hash].Map := Map;
  LookupCache[Hash].Name := Name;
  LookupCache[Hash].Index := Result;
end;

{ The number of a property, or -1. Names are always the same object if they have the same text, so comparing addresses
  is enough. }
function FindDescriptor(Map: PMap; Name: TTagged): LongInt;
var
  P: PTagged;
begin
  Result := Map.OwnDescriptorCount;
  if Result > 6 then
    Exit(FindWithCache(Map, Name));
  P := @FixedArray(Map.Descriptors).Items[kDescriptorsHeader + Result * kDescriptorSize];
  while Result > 0 do
  begin
    Dec(P, kDescriptorSize);
    Dec(Result);
    if P^ = Name then
      Exit;
  end;
  Result := -1;
end;

{ Item 0 counts how many are in use. Several maps share an array as long as each only adds to the end of it. }
function CopyDescriptors(D: PFixedArray; Count, Capacity: LongInt): TTagged;
begin
  Result := NewFixedArrayOf(kDescriptorsHeader + Capacity * kDescriptorSize, 0, TInstanceType.DESCRIPTOR_ARRAY);
  FixedArray(Result).Items[0] := Smi(Count);
  Move(D.Items[kDescriptorsHeader], FixedArray(Result).Items[kDescriptorsHeader],
    Count * kDescriptorSize * kTaggedSize);
end;

{ --- transitions --- }

{ A transition leads from one map to the one with a further property. Two objects that get the same properties in the
  same order so end up with the same map. }
function TransitionHash(Key: TTagged; Details: LongInt): LongWord; inline;
begin
  Result := LongWord((Key shr 3 + LongWord(Details)) * $9E3779B1);
  Result := Result xor (Result shr 15);
end;

{ from the name, or whatever it is that changes, and its details }
function FindTransition(Map: PMap; Key: TTagged; Details: LongInt): TTagged;
var
  T: PFixedArray;
  Mask, I: LongWord;
  E: LongInt;
begin
  if Map.Transitions = 0 then
    Exit(0);
  T := FixedArray(Map.Transitions);
  Mask := LongWord((T.Length - 1) div 3) - 1;
  I := TransitionHash(Key, Details) and Mask;
  while True do
  begin
    E := 1 + LongInt(I) * 3;
    if T.Items[E] = 0 then
      Exit(0);
    if (T.Items[E] = Key) and (T.Items[E + 1] = Smi(Details)) then
      Exit(T.Items[E + 2]);
    I := (I + 1) and Mask;
  end;
end;

function TransitionCount(Map: PMap): LongInt; inline;
begin
  if Map.Transitions = 0 then
    Result := 0
  else
    Result := SmiValue(FixedArray(Map.Transitions).Items[0]);
end;

{ A table with open places, which grows when three quarters are full. }
procedure AddTransition(Map, Key: TTagged; Details: LongInt; Target: TTagged);
var
  P: PMap;
  T, Old: PFixedArray;
  Capacity, I: LongInt;

  procedure Put(Key, Details, Target: TTagged);
  var
    J: LongWord;
  begin
    J := TransitionHash(Key, SmiValue(Details)) and LongWord(Capacity - 1);
    while T.Items[1 + J * 3] <> 0 do
      J := (J + 1) and LongWord(Capacity - 1);
    T.Items[1 + J * 3] := Key;
    T.Items[2 + J * 3] := Details;
    T.Items[3 + J * 3] := Target;
  end;

begin
  P := At(Map);
  if P.Transitions = 0 then
  begin
    Capacity := 2;
    P.Transitions := NewFixedArrayOf(1 + Capacity * 3, 0, TInstanceType.TRANSITION_ARRAY);
    T := FixedArray(P.Transitions);
    T.Items[0] := Smi(0);
  end
  else
  begin
    T := FixedArray(P.Transitions);
    Capacity := (T.Length - 1) div 3;
    if (SmiValue(T.Items[0]) + 1) * 4 > Capacity * 3 then
    begin
      Old := T;
      Capacity := Capacity * 2;
      P.Transitions := NewFixedArrayOf(1 + Capacity * 3, 0, TInstanceType.TRANSITION_ARRAY);
      T := FixedArray(P.Transitions);
      T.Items[0] := Old.Items[0];
      I := 1;
      while I < Old.Length do
      begin
        if Old.Items[I] <> 0 then
          Put(Old.Items[I], Old.Items[I + 1], Old.Items[I + 2]);
        Inc(I, 3);
      end;
    end;
  end;
  Put(Key, Smi(Details), Target);
  T.Items[0] := Smi(SmiValue(T.Items[0]) + 1);
end;

{ a map that grew from this one. Prototypes do not remember theirs }
function Derive(Map, Key: TTagged; Details: LongInt): TTagged;
begin
  Result := CopyMap(Map);
  if TMapFlag.kIsPrototypeMap in PMap(At(Map)).Flags then
    Include(PMap(At(Result)).Flags, TMapFlag.kIsPrototypeMap)
  else if TransitionCount(At(Map)) < kMaximumTransitions then
  begin
    PMap(At(Result)).ConstructorOrBackPointer := Map;
    AddTransition(Map, Key, Details, Result);
  end;
end;

{ Inline caches that found something in a prototype remember the epoch. When it goes on, they look again. }
procedure NotePrototypeChange(Map: PMap);
begin
  if TMapFlag.kIsPrototypeMap in Map.Flags then
    Inc(PrototypeEpoch);
end;

{ --- maps that differ in something --- }

{ Adds a property at the end. Info is 0 if the value lies in the object. }
procedure AppendDescriptor(P: PMap; Name: TTagged; IsAccessor: Boolean; Attributes: LongInt; Info: TTagged);
var
  D: PFixedArray;
  Count: LongInt;
begin
  Count := P.OwnDescriptorCount;
  D := FixedArray(P.Descriptors);
  if (SmiValue(D.Items[0]) <> Count) or
    (kDescriptorsHeader + (Count + 1) * kDescriptorSize > D.Length) then
  begin
    { either somebody else went on from here, or it is full }
    P.Descriptors := CopyDescriptors(D, Count, Count + Count div 2 + 2);
    D := FixedArray(P.Descriptors);
  end;
  SetDescriptor(D, Count, Name, MakeDetails(IsAccessor, Attributes, P.FieldCount), Info);
  D.Items[0] := Smi(Count + 1);
  D.Items[1] := 0;
  P.OwnDescriptorCount := Count + 1;
  if Info = 0 then
    Inc(P.FieldCount);
end;

{ The map for an object that gets one more property, or 0 if there would be too many. Then the object gets a dictionary.
  }
function MapWithProperty(Map, Name: TTagged; IsAccessor: Boolean; Attributes: LongInt; Info: TTagged): TTagged;
var
  P: PMap;
  Details: LongInt;
begin
  P := At(Map);
  if (P.OwnDescriptorCount >= kMaximumDescriptors) or
    (LongInt(P.FieldCount) - P.InObjectCount >= kMaximumOutOfObjectFields) then
    Exit(0);
  { A prototype has its map to itself, so the map can just be changed. }
  if TMapFlag.kIsPrototypeMap in P.Flags then
  begin
    AppendDescriptor(P, Name, IsAccessor, Attributes, Info);
    ClearLookupCache;
    Inc(PrototypeEpoch);
    Exit(Map);
  end;
  Details := MakeDetails(IsAccessor, Attributes);
  if Info = 0 then
  begin
    Result := FindTransition(P, Name, Details);
    if Result <> 0 then
      Exit;
    if TransitionCount(P) >= kMaximumTransitions then
      Exit(0);
    Result := Derive(Map, Name, Details);
  end
  else
    Result := CopyMap(Map);
  AppendDescriptor(At(Result), Name, IsAccessor, Attributes, Info);
end;

{ The map for when a property that is there becomes, say, read-only, or an accessor. }
function MapWithDetails(Map: TTagged; Index: LongInt; IsAccessor: Boolean; Attributes: LongInt;
  Info: TTagged): TTagged;
var
  P: PMap;
  D: PFixedArray;
  Details: LongInt;
  Old: TTagged;
begin
  D := FixedArray(PMap(At(Map)).Descriptors);
  Old := DescriptorValue(D, Index);
  Details := MakeDetails(IsAccessor, Attributes, Index + 1);
  if (Old = 0) and (Info = 0) and not (TMapFlag.kIsPrototypeMap in PMap(At(Map)).Flags) then
  begin
    Result := FindTransition(At(Map), DescriptorKey(D, Index), Details);
    if Result <> 0 then
      Exit;
    Result := Derive(Map, DescriptorKey(D, Index), Details);
  end
  else
    Result := CopyMap(Map);
  P := At(Result);
  P.Flags := P.Flags + PMap(At(Map)).Flags * [TMapFlag.kIsPrototypeMap];
  P.Descriptors := CopyDescriptors(D, P.OwnDescriptorCount, P.OwnDescriptorCount);
  Details := DescriptorDetails(D, Index) shr kDetailsShift;
  { What was a pair of functions becomes a value and needs a field for it. }
  if (Old <> 0) and (Info = 0) then
  begin
    Details := P.FieldCount;
    Inc(P.FieldCount);
  end;
  SetDescriptor(FixedArray(P.Descriptors), Index, DescriptorKey(D, Index), MakeDetails(IsAccessor, Attributes, Details),
    Info);
  NotePrototypeChange(P);
end;

{ For Object.preventExtensions, seal and freeze. }
function MapWithIntegrity(Map: TTagged; Attributes: LongInt): TTagged;
var
  P: PMap;
  D: PFixedArray;
  I, Details, Mine: LongInt;
  Key: TTagged;
begin
  if Attributes and kReadOnly <> 0 then
    Key := Sym[yFrozen]
  else if Attributes <> 0 then
    Key := Sym[ySealed]
  else
    Key := Sym[yNonextensible];
  Result := FindTransition(At(Map), Key, 0);
  if Result <> 0 then
    Exit;
  Result := Derive(Map, Key, 0);
  P := At(Result);
  Exclude(P.Flags, TMapFlag.kIsExtensible);
  if (Attributes <> 0) and (P.OwnDescriptorCount > 0) then
  begin
    P.Descriptors := CopyDescriptors(FixedArray(P.Descriptors), P.OwnDescriptorCount, P.OwnDescriptorCount);
    D := FixedArray(P.Descriptors);
    for I := 0 to P.OwnDescriptorCount - 1 do
    begin
      { private ones stay as they are }
      if (TypeOf(DescriptorKey(D, I)) = TInstanceType.SYMBOL) and
        (PSymbol(At(DescriptorKey(D, I))).Flags and kSymbolIsPrivate <> 0) then
        Continue;
      Details := DescriptorDetails(D, I);
      Mine := Attributes;
      { a pair of functions cannot be written }
      if (Details and kAccessorBit <> 0) and (DescriptorValue(D, I) = 0) then
        Mine := Mine and not kReadOnly;
      D.Items[kDescriptorsHeader + I * kDescriptorSize + 1] := Smi(Details or Mine shl kAttributesShift);
    end;
  end;
  NotePrototypeChange(P);
end;

{ For Object.setPrototypeOf, and for __proto__. }
function MapWithPrototype(Map, Prototype: TTagged): TTagged;
var
  P: PMap;
begin
  P := At(Map);
  if P.Prototype = Prototype then
    Exit(Map);
  if IsReceiver(Prototype) then
    MakePrototypeMap(Prototype);
  if TMapFlag.kIsPrototypeMap in P.Flags then
  begin
    P.Prototype := Prototype;
    Inc(PrototypeEpoch);
    Exit(Map);
  end;
  Result := FindTransition(P, Prototype, 0);
  if Result <> 0 then
    Exit;
  Result := Derive(Map, Prototype, 0);
  PMap(At(Result)).Prototype := Prototype;
end;

{ For an object whose properties are in a dictionary, so that the map has none. }
function NormalizedMap(Map: TTagged): TTagged;
var
  P: PMap;
begin
  Result := FindTransition(At(Map), Sym[yNormalized], 0);
  if Result <> 0 then
    Exit;
  Result := Derive(Map, Sym[yNormalized], 0);
  P := At(Result);
  P.Descriptors := EmptyDescriptorArray;
  P.OwnDescriptorCount := 0;
  P.FieldCount := 0;
  Include(P.Flags, TMapFlag.kIsDictionaryMap);
  NotePrototypeChange(P);
end;

{ Gives an object a map of its own as soon as it is the prototype of another. }
procedure MakePrototypeMap(V: TTagged);
var
  Map: TTagged;
begin
  Map := PTagged(At(V))^;
  if TMapFlag.kIsPrototypeMap in PMap(At(Map)).Flags then
    Exit;
  Map := CopyMap(Map);
  Include(PMap(At(Map)).Flags, TMapFlag.kIsPrototypeMap);
  PTagged(At(V))^ := Map;
end;

{ --- fields --- }

{ The first fields lie in the object, the others in an array beside it. }
function FieldSlot(V: TTagged; Map: PMap; Field: LongInt): PTagged;
begin
  if Field < Map.InObjectCount then
    Result := PTagged(PByte(At(V)) + Map.InObjectOffset) + Field
  else
    Result := @FixedArray(JSObject(V).Properties).Items[Field - Map.InObjectCount];
end;

{ Gives an object a new map and, if that has more fields, the room for them. }
procedure MigrateToMap(V, Map: TTagged);
var
  P: PMap;
  Needed, Have: LongInt;
begin
  P := At(Map);
  Needed := LongInt(P.FieldCount) - P.InObjectCount;
  if Needed > 0 then
  begin
    Have := FixedArray(JSObject(V).Properties).Length;
    if Needed > Have then
    begin
      Needed := Needed + 2 + Needed shr 2;
      JSObject(V).Properties := CopyFixedArray(JSObject(V).Properties, Have, Needed);
    end;
  end;
  JSObject(V).Map := Map;
end;

end.
