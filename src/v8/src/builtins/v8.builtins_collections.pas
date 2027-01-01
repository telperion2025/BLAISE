{ v8.builtins_collections - Map, Set, WeakMap, WeakSet, WeakRef and FinalizationRegistry. After Chromium 150's
  v8/src/builtins/builtins-collections-gen.cc, collections.tq, map-groupby.tq, set-*.tq, weak-ref.tq,
  finalization-registry.tq and builtins-weak-refs.cc. Copyright 2016 the V8 project authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the methods of Set that take another set have one way for all, where V8 has quick ones for
  sets and maps that nobody changed. }
unit v8.builtins_collections;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallMap;
procedure InstallSet;
procedure InstallWeakCollections;
procedure InstallFinalizationRegistry;
procedure InstallWeakRef;

{ calls what registries were given for objects that are gone. It may throw. False if there was nothing to do }
function CleanUpRegistries: Boolean;

implementation

uses
  v8.builtins, v8.builtins_array, v8.builtins_object, v8.contexts, v8.dictionary, v8.execution, v8.heap, v8.install,
  v8.isolate, v8.iterator, v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.objects,
  v8.ordered_hash_table, v8.promise, v8.roots, v8.string_;

function Collection(V: TTagged): PJSCollection; inline;
begin
  Result := At(V);
end;

{ the methods only work on the right kind of object }
procedure CheckThis(const A: TArguments; InstanceType: TInstanceType; Method: PAnsiChar);
begin
  if not HasType(A.Receiver, InstanceType) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
end;

{ --- constructors --- }

type
  TAddEntry = procedure(V, Key, Value: TTagged);

{ Name is what adds to it, and Native_ that function as it was. If it still is, Add does it }
function MakeCollection(const A: TArguments; Name: PAnsiChar; Adder: TRootString; Native_: TNativeSlot;
  IsWeak, HasValues: Boolean; Add: TAddEntry): TTagged;
var
  V, F: TTagged;

  { one value of what the new collection is filled with }
  procedure Take(Value: TTagged);
  var
    Key, Entry: TTagged;
  begin
    { a set has only keys }
    if not HasValues then
    begin
      { nobody changed add, so it need not be called }
      if F = 0 then
        Add(V, Value, UndefinedValue)
      else
        Call(F, V, Value);
      Exit;
    end;
    { for a map it has to be a pair }
    if not IsReceiver(Value) then
      ThrowTypeError(TMessageTemplate.kIteratorValueNotAnObject, Value);
    { the pair is any object with 0 and 1 }
    Key := GetElement(Value, 0);
    Entry := GetElement(Value, 1);
    { nobody changed set }
    if F = 0 then
      Add(V, Key, Entry)
    else
      Call(F, V, Key, Entry);
  end;

begin
  { without new they throw }
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString(Name));
  { a class of the script may extend it }
  V := NewObjectFromConstructor(A.Callee, A.NewTarget);
  { weak ones do not hold their keys }
  if IsWeak then
    Collection(V).Table := NewWeakTable
  else
    Collection(V).Table := NewOrderedTable;
  Result := V;
  { new Map() stays empty }
  if IsNullOrUndefined(A[0]) then
    Exit;
  { it is looked for even if nobody has changed it, as a getter could be there }
  F := GetProperty(V, Str[Adder]);
  if not IsCallable(F) then
    ThrowTypeError(TMessageTemplate.kPropertyNotFunction, F, Str[Adder], V);
  if F = Native(Native_) then
    F := 0;
  { nothing to call: it can be put in directly }
  ForEachIn(A[0], Take);
end;

{ numbers and texts are never gone, so they are no use as keys here }
procedure CheckWeakKey(V: TTagged);
begin
  if not CanBeHeldWeakly(V) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakMapKey, V);
end;

{ the same for WeakSet, with another message }
procedure CheckWeakValue(V: TTagged);
begin
  if not CanBeHeldWeakly(V) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakSetValue, V);
end;

{ how each type adds something, for the constructor }
procedure AddToMap(V, Key, Value: TTagged);
begin
  PutEntry(V, Key, Value);
end;

{ a WeakMap checks its key first }
procedure AddToWeakMap(V, Key, Value: TTagged);
begin
  CheckWeakKey(Key);
  PutWeakEntry(V, Key, Value);
end;

{ a WeakSet keeps them as keys too }
procedure AddToWeakSet(V, Key, Value: TTagged);
begin
  CheckWeakValue(Key);
  PutWeakEntry(V, Key, Value);
end;

{ --- iterators --- }

function NewCollectionIterator(V: TTagged; Kind: LongInt; Map: TNativeSlot): TTagged;
var
  I: PJSCollectionIterator;
begin
  Result := NewJSObjectFromMap(Native(Map));
  { it keeps the table and a place in it. The table knows if entries were moved }
  I := At(Result);
  I.Table := Collection(V).Table;
  I.Index := 0;
  I.Kind := Smi(Kind);
end;

{ next() for both kinds }
function IteratorNext(const A: TArguments): TTagged;
var
  I: PJSCollectionIterator;
  Table, Key, Value: TTagged;
  Index: LongInt;
begin
  I := At(A.Receiver);
  { it has come to the end before }
  if I.Table = UndefinedValue then
    Exit(NewIteratorResult(UndefinedValue, True));
  Table := I.Table;
  Index := SmiValue(I.Index);
  if not NextEntry(Table, Index, Key, Value) then
  begin
    { and stays there, even if something is added later }
    I.Table := UndefinedValue;
    Exit(NewIteratorResult(UndefinedValue, True));
  end;
  I.Table := Table;
  I.Index := Smi(Index);
  case SmiValue(I.Kind) of
    kIterateKeys: Result := Key;
    kIterateValues: Result := Value;
  else
    { a set gives each value twice, so that it looks like a map }
    if TypeOf(A.Receiver) = TInstanceType.JS_SET_ITERATOR then
      Value := Key;
    Result := NewArray([Key, Value]);
  end;
  Result := NewIteratorResult(Result, False);
end;

{ the one of a Map }
function MapIteratorNext(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP_ITERATOR, 'Map Iterator.prototype.next');
  Result := IteratorNext(A);
end;

{ the one of a Set }
function SetIteratorNext(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET_ITERATOR, 'Set Iterator.prototype.next');
  Result := IteratorNext(A);
end;

{ one prototype and one map for each kind of iterator }
procedure InstallIterators(Name: PAnsiChar; Next: TBuiltin; InstanceType: TInstanceType; PrototypeSlot,
  MapSlot: TNativeSlot);
var
  P: TTagged;
begin
  P := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
  SetNative(PrototypeSlot, P);
  InstallFunction(P, 'next', Next, 0);
  InstallToStringTag(P, Name);
  SetNative(MapSlot, NewMap(InstanceType, SizeOf(TJSCollectionIterator), 0, P));
end;

{ forEach. The function may add and remove while it runs }
procedure VisitEntries(const A: TArguments; IsSet: Boolean);
var
  Table, Key, Value: TTagged;
  Index: LongInt;
begin
  CheckCallable(A[0]);
  { the table is remembered, and knows where its entries went if it had to grow }
  Table := Collection(A.Receiver).Table;
  Index := 0;
  while NextEntry(Table, Index, Key, Value) do
  begin
    if IsSet then
      Value := Key;
    { the function gets value, key and the collection }
    Call(A[0], A[1], Value, Key, A.Receiver);
  end;
end;

{ --- Map --- }

function MapConstructor_(const A: TArguments): TTagged;
begin
  Result := MakeCollection(A, 'Map', sSet, TNativeSlot.sMapSet, False, True, AddToMap);
end;

{ map.get(key) }
function MapGet(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.get');
  P := FindEntry(Collection(A.Receiver).Table, A[0]);
  if P = nil then
    Result := UndefinedValue
  else
    Result := P^;
end;

{ map.set(key, value): the map again, so that calls can be chained }
function MapSet(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.set');
  PutEntry(A.Receiver, A[0], A[1]);
  Result := A.Receiver;
end;

{ map.has(key) }
function MapHas(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.has');
  Result := ToBoolean_(FindEntry(Collection(A.Receiver).Table, A[0]) <> nil);
end;

{ map.delete(key): true if it was there }
function MapDelete(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.delete');
  Result := ToBoolean_(RemoveEntry(A.Receiver, A[0]));
end;

{ map.clear() }
function MapClear(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.clear');
  ClearEntries(A.Receiver);
  Result := UndefinedValue;
end;

{ map.entries() }
function MapEntries(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.entries');
  Result := NewCollectionIterator(A.Receiver, kIterateEntries, TNativeSlot.sMapIteratorMap);
end;

{ map.keys() }
function MapKeys(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.keys');
  Result := NewCollectionIterator(A.Receiver, kIterateKeys, TNativeSlot.sMapIteratorMap);
end;

{ map.values() }
function MapValues(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.values');
  Result := NewCollectionIterator(A.Receiver, kIterateValues, TNativeSlot.sMapIteratorMap);
end;

{ map.forEach(function, thisArg) }
function MapForEach(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.forEach');
  VisitEntries(A, False);
  Result := UndefinedValue;
end;

{ map.size }
function MapSize(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'get Map.prototype.size');
  Result := Smi(EntryCount(Collection(A.Receiver).Table));
end;

{ map.getOrInsert(key, value): what is there, or else the new value }
function MapGetOrInsert(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.getOrInsert');
  P := FindEntry(Collection(A.Receiver).Table, A[0]);
  if P <> nil then
    Exit(P^);
  PutEntry(A.Receiver, A[0], A[1]);
  Result := A[1];
end;

{ map.getOrInsertComputed(key, function): the value is only computed if it is needed }
function MapGetOrInsertComputed(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_MAP, 'Map.prototype.getOrInsertComputed');
  if not IsCallable(A[1]) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, AsciiString('Map.prototype.getOrInsertComputed'));
  { no call if it is there }
  P := FindEntry(Collection(A.Receiver).Table, A[0]);
  if P <> nil then
    Exit(P^);
  { the function may put something there itself, but its answer wins }
  Result := Call(A[1], UndefinedValue, NormalizeKey(A[0]));
  PutEntry(A.Receiver, A[0], Result);
end;

function MapGroupBy(const A: TArguments): TTagged;
var
  List: TTagged;
  I: LongInt;
begin
  { keys and lists of values in turn }
  List := GroupBy(A[0], A[1], True);
  Result := NewJSObjectFromMap(InitialMap(Native(TNativeSlot.sMapFunction)));
  { a new table for a new map }
  Collection(Result).Table := NewOrderedTable;
  I := 0;
  while I < FixedArray(List).Length do
  begin
    PutEntry(Result, FixedArray(List).Items[I], FixedArray(List).Items[I + 1]);
    Inc(I, 2);
  end;
end;

{ puts Map and its prototype into the page }
procedure InstallMap;
var
  F, P, Entries: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sMapPrototype, P);
  F := InstallConstructor(Global, 'Map', MapConstructor_, 0, P, TInstanceType.JS_MAP, SizeOf(TJSCollection));
  SetNative(TNativeSlot.sMapFunction, F);
  InstallFunction(F, 'groupBy', MapGroupBy, 2);
  InstallSpecies(F);
  { these two are remembered, to see later if a script changed them }
  SetNative(TNativeSlot.sMapGet, InstallFunction(P, 'get', MapGet, 1));
  SetNative(TNativeSlot.sMapSet, InstallFunction(P, 'set', MapSet, 2));
  InstallFunction(P, 'has', MapHas, 1);
  InstallFunction(P, 'delete', MapDelete, 1);
  InstallFunction(P, 'clear', MapClear, 0);
  { entries is also Symbol.iterator below }
  Entries := InstallFunction(P, 'entries', MapEntries, 0);
  InstallFunction(P, 'forEach', MapForEach, 1);
  InstallFunction(P, 'keys', MapKeys, 0);
  InstallAccessor(P, 'size', MapSize);
  InstallFunction(P, 'values', MapValues, 0);
  InstallFunction(P, 'getOrInsert', MapGetOrInsert, 2);
  InstallFunction(P, 'getOrInsertComputed', MapGetOrInsertComputed, 2);
  InstallToStringTag(P, 'Map');
  { this is what for of uses. It has to be the very same function }
  AddProperty(P, KeyOfName(Sym[yIterator]), Entries, kDontEnum);
  InstallIterators('Map Iterator', MapIteratorNext, TInstanceType.JS_MAP_ITERATOR, TNativeSlot.sMapIteratorPrototype,
    TNativeSlot.sMapIteratorMap);
end;

{ --- Set --- }

function SetConstructor(const A: TArguments): TTagged;
begin
  { both kinds keep the values as keys in the same table }
  Result := MakeCollection(A, 'Set', sAdd, TNativeSlot.sSetAdd, False, False, AddToMap);
end;

{ set.has(value) }
function SetHas(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.has');
  Result := ToBoolean_(FindEntry(Collection(A.Receiver).Table, A[0]) <> nil);
end;

{ set.add(value): the set again }
function SetAdd(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.add');
  PutEntry(A.Receiver, A[0], UndefinedValue);
  Result := A.Receiver;
end;

{ set.delete(value) }
function SetDelete(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.delete');
  Result := ToBoolean_(RemoveEntry(A.Receiver, A[0]));
end;

{ set.clear() }
function SetClear(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.clear');
  ClearEntries(A.Receiver);
  Result := UndefinedValue;
end;

{ set.entries() }
function SetEntries(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.entries');
  Result := NewCollectionIterator(A.Receiver, kIterateEntries, TNativeSlot.sSetIteratorMap);
end;

{ set.values(), which is keys and Symbol.iterator as well }
function SetValues(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.values');
  Result := NewCollectionIterator(A.Receiver, kIterateKeys, TNativeSlot.sSetIteratorMap);
end;

{ set.forEach(function, thisArg) }
function SetForEach(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.forEach');
  VisitEntries(A, True);
  Result := UndefinedValue;
end;

{ set.size }
function SetSize(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_SET, 'get Set.prototype.size');
  Result := Smi(EntryCount(Collection(A.Receiver).Table));
end;

{ --- two sets --- }

type
  { whatever has a size, and methods has and keys }
  TSetRecord = record
    Value, Has, Keys: TTagged;
    Size: Double;
  end;
  { False stops it }
  TKeyVisitor = function(Key: TTagged): Boolean is nested;

function GetSetRecord(V: TTagged; Method: PAnsiChar): TSetRecord;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kArgumentIsNonObject, AsciiString(Method));
  Result.Value := V;
  { the order of these is laid down by the standard, as getters can see it }
  Result.Size := ToNumberValue(GetProperty(V, Str[sSize]));
  { undefined becomes NaN, and that is how an array is noticed }
  if IsNaN(Result.Size) then
    ThrowTypeError(TMessageTemplate.kSizeIsNaN);
  Result.Size := DoubleToInteger(Result.Size);
  if Result.Size < 0 then
    ThrowRangeError(TMessageTemplate.kInvalidSizeValue, NewNumber(Result.Size));
  { has and keys must be functions }
  Result.Has := GetProperty(V, Str[sHas]);
  if not IsCallable(Result.Has) then
    CheckCallable(Str[sHas]);
  Result.Keys := GetProperty(V, Str[sKeys]);
  if not IsCallable(Result.Keys) then
    CheckCallable(Str[sKeys]);
end;

{ asks the other one for its keys }
function GetKeysIterator(const R: TSetRecord): TIteratorRecord;
begin
  Result.Iterator := Call(R.Keys, R.Value);
  if not IsReceiver(Result.Iterator) then
    ThrowTypeError(TMessageTemplate.kKeysMethodInvalid);
  Result.Next := GetProperty(Result.Iterator, Str[sNext]);
  if not IsCallable(Result.Next) then
    CheckCallable(Str[sNext]);
end;

{ calls Visit for each of them until it says False }
procedure VisitKeysOf(const R: TIteratorRecord; Visit: TKeyVisitor);
var
  Key: TTagged;
begin
  { -0 is the same as 0 here }
  while IteratorStep(R, Key) do
    if not Visit(NormalizeKey(Key)) then
    begin
      IteratorClose(R.Iterator);
      Exit;
    end;
end;

{ those of ours that the other one has, or has not }
procedure VisitThoseWith(Table: TTagged; const R: TSetRecord; Wanted: Boolean; Visit: TKeyVisitor);
var
  Key, Value: TTagged;
  Index: LongInt;
begin
  Index := 0;
  while NextEntry(Table, Index, Key, Value) do
    if (ToBoolean(Call(R.Has, R.Value, Key)) = Wanted) and not Visit(Key) then
      Exit;
end;

{ always a Set, even if the receiver was of another class }
function NewSetWith(Table: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(InitialMap(Native(TNativeSlot.sSetFunction)));
  Collection(Result).Table := Table;
end;

{ set.difference(other): ours without theirs }
function SetDifference(const A: TArguments): TTagged;
var
  R: TSetRecord;
  Answer: TTagged;

  function Remove(Key: TTagged): Boolean;
  begin
    RemoveEntry(Answer, Key);
    Result := True;
  end;

{ the smaller one is gone through, as that is less work }
begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.difference');
  R := GetSetRecord(A[0], 'Set.prototype.difference');
  { begins with a copy of ours }
  Answer := NewSetWith(CopyTable(Collection(A.Receiver).Table));
  if EntryCount(Collection(A.Receiver).Table) <= R.Size then
    VisitThoseWith(Collection(Answer).Table, R, True, Remove)
  else
    VisitKeysOf(GetKeysIterator(R), Remove);
  Result := Answer;
end;

{ set.intersection(other): those that are in both }
function SetIntersection(const A: TArguments): TTagged;
var
  R: TSetRecord;
  Answer: TTagged;

  function Add(Key: TTagged): Boolean;
  begin
    PutEntry(Answer, Key, UndefinedValue);
    Result := True;
  end;

  { used when we go through the other one }
  function AddIfOurs(Key: TTagged): Boolean;
  begin
    if FindEntry(Collection(A.Receiver).Table, Key) <> nil then
      PutEntry(Answer, Key, UndefinedValue);
    Result := True;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.intersection');
  R := GetSetRecord(A[0], 'Set.prototype.intersection');
  { begins empty }
  Answer := NewSetWith(NewOrderedTable);
  if EntryCount(Collection(A.Receiver).Table) <= R.Size then
    VisitThoseWith(Collection(A.Receiver).Table, R, True, Add)
  else
    VisitKeysOf(GetKeysIterator(R), AddIfOurs);
  Result := Answer;
end;

{ set.isDisjointFrom(other): true if they have nothing in common }
function SetIsDisjointFrom(const A: TArguments): TTagged;
var
  R: TSetRecord;
  IsDisjoint: Boolean;

  { one is enough to know it, so it stops }
  function Found(Key: TTagged): Boolean;
  begin
    IsDisjoint := False;
    Result := False;
  end;

  { the same from the other side }
  function StopIfOurs(Key: TTagged): Boolean;
  begin
    IsDisjoint := FindEntry(Collection(A.Receiver).Table, Key) = nil;
    Result := IsDisjoint;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.isDisjointFrom');
  R := GetSetRecord(A[0], 'Set.prototype.isDisjointFrom');
  IsDisjoint := True;
  if EntryCount(Collection(A.Receiver).Table) <= R.Size then
    VisitThoseWith(Collection(A.Receiver).Table, R, True, Found)
  else
    VisitKeysOf(GetKeysIterator(R), StopIfOurs);
  Result := ToBoolean_(IsDisjoint);
end;

{ set.isSubsetOf(other): true if the other one has all of ours }
function SetIsSubsetOf(const A: TArguments): TTagged;
var
  R: TSetRecord;
  IsSubset: Boolean;

  { one that is missing is enough }
  function Missing(Key: TTagged): Boolean;
  begin
    IsSubset := False;
    { one is enough to know }
    Result := False;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.isSubsetOf');
  R := GetSetRecord(A[0], 'Set.prototype.isSubsetOf');
  { the larger one cannot be part of the smaller one }
  IsSubset := EntryCount(Collection(A.Receiver).Table) <= R.Size;
  if IsSubset then
    VisitThoseWith(Collection(A.Receiver).Table, R, False, Missing);
  Result := ToBoolean_(IsSubset);
end;

{ set.isSupersetOf(other): true if we have all of theirs }
function SetIsSupersetOf(const A: TArguments): TTagged;
var
  R: TSetRecord;
  IsSuperset: Boolean;

  function StopIfMissing(Key: TTagged): Boolean;
  begin
    IsSuperset := FindEntry(Collection(A.Receiver).Table, Key) <> nil;
    Result := IsSuperset;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.isSupersetOf');
  R := GetSetRecord(A[0], 'Set.prototype.isSupersetOf');
  { a smaller one cannot have them all }
  IsSuperset := EntryCount(Collection(A.Receiver).Table) >= R.Size;
  if IsSuperset then
    VisitKeysOf(GetKeysIterator(R), StopIfMissing);
  Result := ToBoolean_(IsSuperset);
end;

{ set.symmetricDifference(other): those that are in only one of them }
function SetSymmetricDifference(const A: TArguments): TTagged;
var
  R: TIteratorRecord;
  Answer: TTagged;

  { asks the receiver and not the answer, as the same key can come twice }
  function Toggle(Key: TTagged): Boolean;
  begin
    if FindEntry(Collection(A.Receiver).Table, Key) <> nil then
      RemoveEntry(Answer, Key)
    else
      PutEntry(Answer, Key, UndefinedValue);
    Result := True;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.symmetricDifference');
  R := GetKeysIterator(GetSetRecord(A[0], 'Set.prototype.symmetricDifference'));
  Answer := NewSetWith(CopyTable(Collection(A.Receiver).Table));
  VisitKeysOf(R, Toggle);
  Result := Answer;
end;

{ set.union(other): those of both }
function SetUnion(const A: TArguments): TTagged;
var
  R: TIteratorRecord;
  Answer: TTagged;

  function Add(Key: TTagged): Boolean;
  begin
    PutEntry(Answer, Key, UndefinedValue);
    Result := True;
  end;

begin
  CheckThis(A, TInstanceType.JS_SET, 'Set.prototype.union');
  R := GetKeysIterator(GetSetRecord(A[0], 'Set.prototype.union'));
  { ours come first, in their order }
  Answer := NewSetWith(CopyTable(Collection(A.Receiver).Table));
  VisitKeysOf(R, Add);
  Result := Answer;
end;

{ puts Set and its prototype into the page }
procedure InstallSet;
var
  F, P, Values: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sSetPrototype, P);
  F := InstallConstructor(Global, 'Set', SetConstructor, 0, P, TInstanceType.JS_SET, SizeOf(TJSCollection));
  SetNative(TNativeSlot.sSetFunction, F);
  InstallSpecies(F);
  { the methods }
  InstallFunction(P, 'has', SetHas, 1);
  SetNative(TNativeSlot.sSetAdd, InstallFunction(P, 'add', SetAdd, 1));
  InstallFunction(P, 'delete', SetDelete, 1);
  InstallFunction(P, 'difference', SetDifference, 1);
  InstallFunction(P, 'clear', SetClear, 0);
  InstallFunction(P, 'entries', SetEntries, 0);
  InstallFunction(P, 'forEach', SetForEach, 1);
  InstallFunction(P, 'intersection', SetIntersection, 1);
  InstallFunction(P, 'isSubsetOf', SetIsSubsetOf, 1);
  InstallFunction(P, 'isSupersetOf', SetIsSupersetOf, 1);
  InstallFunction(P, 'isDisjointFrom', SetIsDisjointFrom, 1);
  InstallAccessor(P, 'size', SetSize);
  InstallFunction(P, 'symmetricDifference', SetSymmetricDifference, 1);
  InstallFunction(P, 'union', SetUnion, 1);
  { one function under three names }
  Values := InstallFunction(P, 'values', SetValues, 0);
  { keys, values and the iterator are one function }
  InstallValue(P, 'keys', Values);
  InstallToStringTag(P, 'Set');
  AddProperty(P, KeyOfName(Sym[yIterator]), Values, kDontEnum);
  InstallIterators('Set Iterator', SetIteratorNext, TInstanceType.JS_SET_ITERATOR, TNativeSlot.sSetIteratorPrototype,
    TNativeSlot.sSetIteratorMap);
end;

{ --- WeakMap and WeakSet --- }

{ new WeakMap(pairs) }
function WeakMapConstructor(const A: TArguments): TTagged;
begin
  Result := MakeCollection(A, 'WeakMap', sSet, TNativeSlot.sWeakMapSet, True, True, AddToWeakMap);
end;

{ new WeakSet(values) }
function WeakSetConstructor(const A: TArguments): TTagged;
begin
  Result := MakeCollection(A, 'WeakSet', sAdd, TNativeSlot.sWeakSetAdd, True, False, AddToWeakSet);
end;

{ where the value is, or nil }
function WeakValue(V, Key: TTagged): PTagged;
begin
  Result := nil;
  if CanBeHeldWeakly(Key) then
    Result := FindWeakEntry(Collection(V).Table, Key);
end;

{ False for what cannot be a key }
function RemoveWeak(V, Key: TTagged): TTagged;
begin
  Result := ToBoolean_(CanBeHeldWeakly(Key) and RemoveWeakEntry(V, Key));
end;

{ weakMap.delete(key) }
function WeakMapDelete(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.delete');
  Result := RemoveWeak(A.Receiver, A[0]);
end;

{ weakMap.get(key) }
function WeakMapGet(const A: TArguments): TTagged;
var
  { what cannot be a key is simply not there. Only set complains }
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.get');
  P := WeakValue(A.Receiver, A[0]);
  if P = nil then
    Result := UndefinedValue
  else
    Result := P^;
end;

{ weakMap.set(key, value) }
function WeakMapSet(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.set');
  AddToWeakMap(A.Receiver, A[0], A[1]);
  Result := A.Receiver;
end;

{ weakMap.has(key) }
function WeakMapHas(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.has');
  Result := ToBoolean_(WeakValue(A.Receiver, A[0]) <> nil);
end;

{ weakMap.getOrInsert(key, value) }
function WeakMapGetOrInsert(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.getOrInsert');
  { as it may have to be added }
  CheckWeakKey(A[0]);
  P := WeakValue(A.Receiver, A[0]);
  if P <> nil then
    Exit(P^);
  PutWeakEntry(A.Receiver, A[0], A[1]);
  Result := A[1];
end;

{ weakMap.getOrInsertComputed(key, function) }
function WeakMapGetOrInsertComputed(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_MAP, 'WeakMap.prototype.getOrInsertComputed');
  { what is wrong with the function is told before what is wrong with the key }
  if not IsCallable(A[1]) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, AsciiString('WeakMap.prototype.getOrInsertComputed'));
  CheckWeakKey(A[0]);
  P := WeakValue(A.Receiver, A[0]);
  if P <> nil then
    Exit(P^);
  { the function gets the key }
  Result := Call(A[1], UndefinedValue, A[0]);
  PutWeakEntry(A.Receiver, A[0], Result);
end;

{ weakSet.delete(value) }
function WeakSetDelete(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_SET, 'WeakSet.prototype.delete');
  Result := RemoveWeak(A.Receiver, A[0]);
end;

{ weakSet.has(value) }
function WeakSetHas(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_SET, 'WeakSet.prototype.has');
  Result := ToBoolean_(WeakValue(A.Receiver, A[0]) <> nil);
end;

{ weakSet.add(value) }
function WeakSetAdd(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_SET, 'WeakSet.prototype.add');
  AddToWeakSet(A.Receiver, A[0], TrueValue);
  Result := A.Receiver;
end;

{ they have no size and cannot be gone through, as nobody may see what the collector did }
procedure InstallWeakCollections;
var
  F, P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sWeakMapPrototype, P);
  F := InstallConstructor(Global, 'WeakMap', WeakMapConstructor, 0, P, TInstanceType.JS_WEAK_MAP,
    SizeOf(TJSCollection));
  SetNative(TNativeSlot.sWeakMapFunction, F);
  { WeakMap }
  InstallFunction(P, 'delete', WeakMapDelete, 1);
  InstallFunction(P, 'get', WeakMapGet, 1);
  SetNative(TNativeSlot.sWeakMapSet, InstallFunction(P, 'set', WeakMapSet, 2));
  InstallFunction(P, 'has', WeakMapHas, 1);
  InstallFunction(P, 'getOrInsert', WeakMapGetOrInsert, 2);
  InstallFunction(P, 'getOrInsertComputed', WeakMapGetOrInsertComputed, 2);
  InstallToStringTag(P, 'WeakMap');

  { WeakSet }
  P := NewPlainObject;
  SetNative(TNativeSlot.sWeakSetPrototype, P);
  F := InstallConstructor(Global, 'WeakSet', WeakSetConstructor, 0, P, TInstanceType.JS_WEAK_SET,
    SizeOf(TJSCollection));
  SetNative(TNativeSlot.sWeakSetFunction, F);
  InstallFunction(P, 'delete', WeakSetDelete, 1);
  InstallFunction(P, 'has', WeakSetHas, 1);
  SetNative(TNativeSlot.sWeakSetAdd, InstallFunction(P, 'add', WeakSetAdd, 1));
  InstallToStringTag(P, 'WeakSet');
end;

{ --- WeakRef and FinalizationRegistry --- }

function NewWeakCell(Target, Holdings, Registry, Token: TTagged): TTagged;
var
  C: PWeakCell;
begin
  Result := NewStruct(TInstanceType.WEAK_CELL);
  C := At(Result);
  C.Target := Target;
  C.Holdings := Holdings;
  C.Registry := Registry;
  C.UnregisterToken := Token;
  C.Next := UndefinedValue;
  { the collector takes the target out when nobody else has it }
  C.Previous := UndefinedValue;
end;

{ its table is a WEAK_CELL }
function WeakRefConstructor(const A: TArguments): TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString('WeakRef'));
  if not CanBeHeldWeakly(A[0]) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakRefsWeakRefConstructorTarget);
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  { within one task the object does not vanish, or the script could see it come and go }
  KeepDuringJob(A[0]);
  Collection(Result).Table := NewWeakCell(A[0], UndefinedValue, UndefinedValue, UndefinedValue);
end;

function WeakRefDeref(const A: TArguments): TTagged;
begin
  CheckThis(A, TInstanceType.JS_WEAK_REF, 'WeakRef.prototype.deref');
  Result := PWeakCell(At(Collection(A.Receiver).Table)).Target;
  if Result = 0 then
    Exit(UndefinedValue);
  { the same for whoever has got it }
  KeepDuringJob(Result);
end;

{ puts WeakRef into the page }
procedure InstallWeakRef;
var
  P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sWeakRefFunction, InstallConstructor(Global, 'WeakRef', WeakRefConstructor, 1, P,
    TInstanceType.JS_WEAK_REF, SizeOf(TJSCollection)));
  InstallFunction(P, 'deref', WeakRefDeref, 0);
  InstallToStringTag(P, 'WeakRef');
end;

{ the record behind the object }
function Registry(V: TTagged): PJSFinalizationRegistry; inline;
begin
  Result := At(V);
end;

var
  { a list of WEAK_CELL, whose targets are the registries that there are }
  Registries: TTagged;

{ new FinalizationRegistry(function): it is called later for each object that is gone }
function RegistryConstructor(const A: TArguments): TTagged;
var
  R: PJSFinalizationRegistry;
  Cell: TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString('FinalizationRegistry'));
  if not IsCallable(A[0]) then
    ThrowTypeError(TMessageTemplate.kWeakRefsCleanupMustBeCallable);
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  R := Registry(Result);
  { the function runs in the page that made it }
  R.NativeContext := CurrentNativeContext;
  R.Cleanup := A[0];
  { those that wait, and those whose object is gone }
  R.ActiveCells := UndefinedValue;
  R.ClearedCells := UndefinedValue;
  R.IsScheduled := FalseValue;
  { the list of all registries does not keep them alive }
  Cell := NewWeakCell(Result, UndefinedValue, UndefinedValue, UndefinedValue);
  { so that all of them can be found when something was collected }
  if Registries <> 0 then
    PWeakCell(At(Cell)).Next := Registries;
  Registries := Cell;
end;

function RegistryRegister(const A: TArguments): TTagged;
var
  Cell: TTagged;
begin
  CheckThis(A, TInstanceType.JS_FINALIZATION_REGISTRY, 'FinalizationRegistry.prototype.register');
  if not CanBeHeldWeakly(A[0]) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakRefsRegisterTarget);
  { the target could never vanish if the registry held it itself }
  if A[0] = A[1] then
    ThrowTypeError(TMessageTemplate.kWeakRefsRegisterTargetAndHoldingsMustNotBeSame);
  if (A[2] <> UndefinedValue) and not CanBeHeldWeakly(A[2]) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakRefsUnregisterToken, A[2]);
  Cell := NewWeakCell(A[0], A[1], A.Receiver, A[2]);
  { at the front of its list }
  PWeakCell(At(Cell)).Next := Registry(A.Receiver).ActiveCells;
  { the new one is the first }
  Registry(A.Receiver).ActiveCells := Cell;
  Result := UndefinedValue;
end;

{ registry.unregister(token): true if there was something to forget }
function RegistryUnregister(const A: TArguments): TTagged;
var
  P: PTagged;
begin
  CheckThis(A, TInstanceType.JS_FINALIZATION_REGISTRY, 'FinalizationRegistry.prototype.unregister');
  if not CanBeHeldWeakly(A[0]) then
    ThrowTypeError(TMessageTemplate.kInvalidWeakRefsUnregisterToken, A[0]);
  Result := FalseValue;
  { all with this token are taken out }
  P := @Registry(A.Receiver).ActiveCells;
  while P^ <> UndefinedValue do
    if PWeakCell(At(P^)).UnregisterToken = A[0] then
    begin
      Result := TrueValue;
      P^ := PWeakCell(At(P^)).Next;
    end
    else
      P := @PWeakCell(At(P^)).Next;
end;

{ tells the function about all objects that are gone }
procedure CleanUp(V: TTagged; var HasAny: Boolean);
var
  P: PTagged;
  Cell: PWeakCell;
begin
  { the function can change the list, so each time it is searched from the beginning }
  repeat
    P := @Registry(V).ActiveCells;
    while (P^ <> UndefinedValue) and (PWeakCell(At(P^)).Target <> 0) do
      P := @PWeakCell(At(P^)).Next;
    if P^ = UndefinedValue then
      Exit;
    Cell := At(P^);
    { it is out of the list before the call, so it is told only once }
    P^ := Cell.Next;
    HasAny := True;
    Call(Registry(V).Cleanup, UndefinedValue, Cell.Holdings);
  until False;
end;

{ called when nothing else is running. True if any function was called }
function CleanUpRegistries: Boolean;
var
  Cell, Target: TTagged;
begin
  Result := False;
  { goes through all registries that are still there }
  Cell := Registries;
  while (Cell <> 0) and (Cell <> UndefinedValue) do
  begin
    Target := PWeakCell(At(Cell)).Target;
    { 0: the registry itself is gone }
    if Target <> 0 then
      CleanUp(Target, Result);
    Cell := PWeakCell(At(Cell)).Next;
  end;
end;

{ puts FinalizationRegistry into the page }
procedure InstallFinalizationRegistry;
var
  P: TTagged;
begin
  P := NewPlainObject;
  SetNative(TNativeSlot.sFinalizationRegistryFunction, InstallConstructor(Global, 'FinalizationRegistry',
    RegistryConstructor, 1, P, TInstanceType.JS_FINALIZATION_REGISTRY, SizeOf(TJSFinalizationRegistry)));
  InstallFunction(P, 'register', RegistryRegister, 2);
  InstallFunction(P, 'unregister', RegistryUnregister, 1);
  InstallToStringTag(P, 'FinalizationRegistry');
end;

initialization
  { the collector has to know them }
  RegisterRoots(@Registries, 1);
end.
