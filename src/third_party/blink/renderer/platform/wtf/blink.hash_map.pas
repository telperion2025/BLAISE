{ blink.hash_map - a map and a set that are looked up by hashing. Takes the place
  of WTF::HashMap, HashSet, LinkedHashSet and their Heap kinds, platform/wtf/
  hash_map.h, hash_set.h and linked_hash_set.h of Blink, Chromium
  150.0.7871.323. Written for this port. Copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:

  - Going through one gives the entries in the order in which they went in. The
    order of the original is chance.
  - A copy shares the entries until one of the two is changed.
  - Find gives a pointer to the entry or nil, good until the next change.
  - A key is compared by what it is made of; a UnicodeString by its text. Other
    keys with strings in them do not work, but TAtomicString does. }
unit blink.hash_map;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.heap, blink.vector;

type
  { the places of the entries: what all maps have in common }
  THashIndex = record
  private
    FPlaces: array of LongInt;
    { a power of two, or 0 }
    FSize: SizeInt;
  end;

  THashMap<K, V> = record
  public type
    TEntry = record
      Key: K;
      Value: V;
      Hash: LongWord;
      Erased: Boolean;
    end;
    PEntry = ^TEntry;
    TAddResult = record
      StoredValue: PEntry;
      IsNewEntry: Boolean;
    end;
    TEnumerator = record
    private
      FEntries: TVector<TEntry>;
      FIndex: SizeInt;
      function GetCurrent: PEntry; inline;
    public
      function MoveNext: Boolean;
      property Current: PEntry read GetCurrent;
    end;
  private
    FEntries: TVector<TEntry>;
    FIndex: THashIndex;
    FCount: SizeInt;
    function PlaceOf(const Key: K; Hash: LongWord): SizeInt;
    procedure Rehash;
  public
    class operator Initialize(var M: THashMap<K, V>);
    function Size: SizeInt; inline;
    function IsEmpty: Boolean; inline;
    function Find(const Key: K): PEntry;
    function Contains(const Key: K): Boolean; inline;
    { the value, or a zero one }
    function At(const Key: K): V;
    { keeps what is there already }
    function Insert(const Key: K; const Value: V): TAddResult;
    { replaces what is there }
    procedure Set_(const Key: K; const Value: V);
    function Erase(const Key: K): Boolean;
    function Take(const Key: K): V;
    procedure Clear;
    function GetEnumerator: TEnumerator;
  end;

  THashSet<T> = record
  public type
    TMap = THashMap<T, Byte>;
    TEnumerator = record
    private
      FInner: TMap.TEnumerator;
      function GetCurrent: T; inline;
    public
      function MoveNext: Boolean; inline;
      property Current: T read GetCurrent;
    end;
  private
    FMap: TMap;
  public
    function Size: SizeInt; inline;
    function IsEmpty: Boolean; inline;
    function Contains(const Value: T): Boolean; inline;
    { True if it was not there }
    function Insert(const Value: T): Boolean; inline;
    function Erase(const Value: T): Boolean; inline;
    procedure Clear; inline;
    function GetEnumerator: TEnumerator;
  end;

function HashOfValue<T>(const Value: T): LongWord;
function HashOfBytes(Data: Pointer; Count: SizeInt): LongWord;

implementation

{$push}{$R-}{$Q-}
{ Eight bytes at a time. Overflow is wanted here. }
function HashOfBytes(Data: Pointer; Count: SizeInt): LongWord;
var P: PByte; I: SizeInt; X: QWord;
begin
  P := Data;
  X := QWord(Count) * QWord($9E3779B97F4A7C15);
  while Count >= 8 do
  begin
    X := (X xor Unaligned(PQWord(P)^)) * QWord($9E3779B97F4A7C15);
    X := X xor (X shr 29);
    Inc(P, 8);
    Dec(Count, 8);
  end;
  for I := 0 to Count - 1 do X := (X xor P[I]) * QWord($100000001B3);
  X := X xor (X shr 32);
  Result := LongWord(X * QWord($9E3779B97F4A7C15) shr 32);
end;
{$pop}

function HashOfValue<T>(const Value: T): LongWord;
type PText = ^UnicodeString; PBytes = ^RawByteString;
{$push}{$R-}{$Q-}
begin
  { Objects, pointers and atomic strings, which are most of the keys: one multiplication mixes all bits into the upper
    half. }
  if (SizeOf(T) = 8) and not (GetTypeKind(T) in [tkUString, tkAString]) then
    Result := LongWord(PQWord(@Value)^ * QWord($9E3779B97F4A7C15) shr 32)
  else if GetTypeKind(T) = tkUString then
    Result := HashOfBytes(Pointer(PText(@Value)^), Length(PText(@Value)^) * 2)
  else if GetTypeKind(T) = tkAString then
    Result := HashOfBytes(Pointer(PBytes(@Value)^), Length(PBytes(@Value)^))
  else Result := HashOfBytes(@Value, SizeOf(T));
end;
{$pop}

{ --- THashMap --- }

function THashMap<K, V>.TEnumerator.GetCurrent: PEntry;
begin
  Result := FEntries.At(FIndex);
end;

{ In the order in which they were added. }
function THashMap<K, V>.TEnumerator.MoveNext: Boolean;
begin
  repeat
    Inc(FIndex);
    if FIndex >= FEntries.Size then Exit(False);
  until not FEntries[FIndex].Erased;
  Result := True;
end;

class operator THashMap<K, V>.Initialize(var M: THashMap<K, V>);
begin
  M.FCount := 0;
  M.FIndex.FSize := 0;
end;

function THashMap<K, V>.Size: SizeInt;
begin
  Result := FCount;
end;

function THashMap<K, V>.IsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

{ the place in the index where it is or should go }
function THashMap<K, V>.PlaceOf(const Key: K; Hash: LongWord): SizeInt;
var E: PEntry; I: LongInt;
begin
  Result := Hash and (FIndex.FSize - 1);
  while True do
  begin
    I := FIndex.FPlaces[Result];
    if I < 0 then Exit;
    E := FEntries.At(I);
    if (E^.Hash = Hash) and not E^.Erased and SameValue<K>(E^.Key, Key) then Exit;
    Result := (Result + 1) and (FIndex.FSize - 1);
  end;
end;

{ Throws out what was erased, and makes the index anew with twice the room or more. }
procedure THashMap<K, V>.Rehash;
var Old: TVector<TEntry>; I, P: SizeInt;
begin
  if FCount < FEntries.Size then
  begin
    Old := FEntries;
    FEntries.Clear;
    FEntries.Reserve(FCount + 1);
    for I := 0 to Old.Size - 1 do
      if not Old[I].Erased then FEntries.PushBack(Old[I]);
  end;
  FIndex.FSize := 8;
  while FIndex.FSize < FCount * 3 do FIndex.FSize := FIndex.FSize * 2;
  FIndex.FPlaces := nil;
  SetLength(FIndex.FPlaces, FIndex.FSize);
  { All places are -1, that is free. }
  FillChar(FIndex.FPlaces[0], FIndex.FSize * SizeOf(LongInt), $FF);
  for I := 0 to FEntries.Size - 1 do
  begin
    P := FEntries[I].Hash and (FIndex.FSize - 1);
    while FIndex.FPlaces[P] >= 0 do P := (P + 1) and (FIndex.FSize - 1);
    FIndex.FPlaces[P] := I;
  end;
end;

function THashMap<K, V>.Find(const Key: K): PEntry;
var I: LongInt;
begin
  if FCount = 0 then Exit(nil);
  I := FIndex.FPlaces[PlaceOf(Key, HashOfValue<K>(Key))];
  if I < 0 then Result := nil else Result := FEntries.At(I);
end;

function THashMap<K, V>.Contains(const Key: K): Boolean;
begin
  Result := Find(Key) <> nil;
end;

{ The value, or an empty one if the key is not there. }
function THashMap<K, V>.At(const Key: K): V;
var E: PEntry;
begin
  E := Find(Key);
  if E = nil then Result := Default(V) else Result := E^.Value;
end;

{ Adds it only if the key is new. The result tells whether it was, and where the value lies now. }
function THashMap<K, V>.Insert(const Key: K; const Value: V): TAddResult;
var E: TEntry; P: SizeInt; Hash: LongWord;
begin
  Hash := HashOfValue<K>(Key);
  if (FEntries.Size + 1) * 3 > FIndex.FSize * 2 then Rehash;
  P := PlaceOf(Key, Hash);
  Result.IsNewEntry := FIndex.FPlaces[P] < 0;
  if Result.IsNewEntry then
  begin
    E.Key := Key;
    E.Value := Value;
    E.Hash := Hash;
    E.Erased := False;
    { SetLength makes a copy of the places if another map has them too }
    SetLength(FIndex.FPlaces, FIndex.FSize);
    FIndex.FPlaces[P] := FEntries.Size;
    FEntries.PushBack(E);
    Inc(FCount);
  end;
  Result.StoredValue := FEntries.At(FIndex.FPlaces[P]);
end;

{ Adds it or replaces what was there. }
procedure THashMap<K, V>.Set_(const Key: K; const Value: V);
var R: TAddResult;
begin
  R := Insert(Key, Value);
  if not R.IsNewEntry then R.StoredValue^.Value := Value;
end;

{ The entry stays as a hole until the next Rehash, for the places of the others must not move. }
function THashMap<K, V>.Erase(const Key: K): Boolean;
var E: PEntry;
begin
  E := Find(Key);
  Result := E <> nil;
  if not Result then Exit;
  E^.Erased := True;
  E^.Key := Default(K);
  E^.Value := Default(V);
  Dec(FCount);
end;

{ Returns the value and erases it. }
function THashMap<K, V>.Take(const Key: K): V;
begin
  Result := At(Key);
  Erase(Key);
end;

procedure THashMap<K, V>.Clear;
begin
  FEntries.Clear;
  FIndex.FPlaces := nil;
  FIndex.FSize := 0;
  FCount := 0;
end;

function THashMap<K, V>.GetEnumerator: TEnumerator;
begin
  Result.FEntries := FEntries;
  Result.FIndex := -1;
end;

{ --- THashSet --- }

function THashSet<T>.TEnumerator.GetCurrent: T;
begin
  Result := FInner.Current^.Key;
end;

function THashSet<T>.TEnumerator.MoveNext: Boolean;
begin
  Result := FInner.MoveNext;
end;

function THashSet<T>.Size: SizeInt;
begin
  Result := FMap.Size;
end;

function THashSet<T>.IsEmpty: Boolean;
begin
  Result := FMap.IsEmpty;
end;

function THashSet<T>.Contains(const Value: T): Boolean;
begin
  Result := FMap.Contains(Value);
end;

function THashSet<T>.Insert(const Value: T): Boolean;
begin
  Result := FMap.Insert(Value, 0).IsNewEntry;
end;

function THashSet<T>.Erase(const Value: T): Boolean;
begin
  Result := FMap.Erase(Value);
end;

procedure THashSet<T>.Clear;
begin
  FMap.Clear;
end;

function THashSet<T>.GetEnumerator: TEnumerator;
begin
  Result.FInner := FMap.GetEnumerator;
end;

end.
