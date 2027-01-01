{ base.containers.flat_tree - a set and a map that are sorted arrays. Ported
  from base/containers/flat_tree.h, flat_set.h and flat_map.h, Chromium
  150.0.7871.323. Copyright 2017 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Small and quick to look up. Inserting and erasing move all that comes after,
  so for more than some hundreds it is better to insert many at once.

    var Ages: TFlatMap<string, LongInt>;
    Ages.Insert('Ada', 36);
    if Ages.Contains('Ada') then Inc(Ages.At('Ada')^);

  What is different here:
  - The key type must have the operator <, which is the order; for another order
    make a record that has it. The original can be given a comparison.
  - Positions are numbers from 0, not iterators. What Find does not find is at -1.
  - A copy shares the array until one of the two is changed. }
unit base.containers.flat_tree;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch functionreferences}

interface

type
  { a number that is 0 at first, also in a local variable }
  TZeroed = record
    N: SizeInt;
    { the compiler calls this for each new one. Without it, the value of a local
      variable would be what was in memory before }
    class operator Initialize(var X: TZeroed);
  end;

  { what set and map have in common: E is what is kept, and begins with its key }
  TFlatTree<K, E> = object
  public type
    PK = ^K;
    PE = ^E;
    TItems = array of E;
    TPredicate = reference to function(const Item: E): Boolean;

    TEnumerator = record
    private
      { the array as it was when the loop began: what is changed meanwhile, the
        loop does not see }
      FItems: TItems;
      FIndex, FCount: SizeInt;
      function GetCurrent: E; inline;
    public
      function MoveNext: Boolean; inline;
      property Current: E read GetCurrent;
    end;
  private
    { what is kept, sorted by key, and behind it room for more, which is empty }
    FItems: TItems;
    { how many there are; Length(FItems) is how many there is room for }
    FSize: TZeroed;
    property FCount: SizeInt read FSize.N write FSize.N;
    { the key that E begins with, whatever else is in it }
    function KeyAt(Index: SizeInt): PK; inline;
    { checks the place }
    function GetItem(Index: SizeInt): E;
    { this one's own array, with room for so many }
    procedure MakeRoom(Wanted: SizeInt);
    { moves all from Index on by one, and leaves an empty place there }
    procedure OpenGap(Index: SizeInt);
    procedure SortFrom(First: SizeInt);
    { ends the program if they are not sorted, or if a key is there twice }
    procedure CheckSorted;
  public
    { where the key is or should be. True if it is there }
    function Search(const Key: K; out Index: SizeInt): Boolean;
    { -1 if it is not there }
    function Find(const Key: K): SizeInt;
    { is it there? }
    function Contains(const Key: K): Boolean;
    { of the first that is not less than Key }
    function LowerBound(const Key: K): SizeInt;
    { of the first that is greater }
    function UpperBound(const Key: K): SizeInt;
    { of equal keys the first stays, and what there was before }
    procedure InsertRange(const Items: array of E);
    { in place of what there was }
    procedure Assign(const Items: array of E);
    { The same with items that are sorted already, none twice; this is checked }
    procedure Replace(const Items: TItems);
    { gives the array away, and is empty after }
    function Extract: TItems;
    { was it there? }
    function Erase(const Key: K): Boolean;
    { the one at this place }
    procedure EraseAt(Index: SizeInt);
    { without Last itself }
    procedure EraseRange(First, Last: SizeInt);
    { those for which it is True. The result is how many }
    function EraseIf(const Predicate: TPredicate): SizeInt;
    procedure Clear;
    function Size: SizeInt; inline;
    { is there nothing in it? }
    function Empty: Boolean; inline;
    { how many there is room for, before new memory is needed }
    function Capacity: SizeInt; inline;
    procedure Reserve(NewCapacity: SizeInt);
    { gives back the memory that is not used }
    procedure ShrinkToFit;
    { without copying what they have }
    procedure Swap(var Other: TFlatTree<K, E>);
    function GetEnumerator: TEnumerator;
    { by its place }
    property Items[Index: SizeInt]: E read GetItem;
  end;

  { The key is everything that is kept }
  TFlatSet<K> = object(TFlatTree<K, K>)
    { False if there is one already }
    function Insert(const Key: K): Boolean;
    { the same keys? }
    function SameAs(const Other: TFlatSet<K>): Boolean;
    { compares the first keys that differ }
    function LessThan(const Other: TFlatSet<K>): Boolean;
  end;

  { What a map keeps: the key first, as TFlatTree wants it }
  TMapEntry<K, V> = record
    Key: K;
    Value: V;
  end;

  TFlatMap<K, V> = object(TFlatTree<K, TMapEntry<K, V>>)
  public type
    PV = ^V;
    TEntry = TMapEntry<K, V>;
  private
    { the array may be shared; whoever gets a pointer can write }
    function Writable(Index: SizeInt): PV;
  public
    { False if the key is there already; its value stays }
    function Insert(const Key: K; const Value: V): Boolean;
    { False if the key was there already; it has the new value now }
    function InsertOrAssign(const Key: K; const Value: V): Boolean;
    { These pointers are good until something is inserted or erased. }
    { nil if it is not there }
    function FindValue(const Key: K): PV;
    { it must be there }
    function At(const Key: K): PV;
    { inserts it with an empty value if it is not there }
    function Ref(const Key: K): PV;
  end;

implementation

uses base.strings.string_view;

class operator TZeroed.Initialize(var X: TZeroed);
begin
  X.N := 0;
end;

{ ------------------------------------------------------- TFlatTree --- }

function TFlatTree<K, E>.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCount;
end;

function TFlatTree<K, E>.TEnumerator.GetCurrent: E;
begin
  Result := FItems[FIndex];
end;

function TFlatTree<K, E>.GetEnumerator: TEnumerator;
begin
  Result.FItems := FItems;
  Result.FIndex := -1;
  Result.FCount := FCount;
end;

function TFlatTree<K, E>.KeyAt(Index: SizeInt): PK;
begin
  { what is kept begins with its key, so a pointer to one is a pointer to the
    other }
  Result := PK(@FItems[Index]);
end;

function TFlatTree<K, E>.GetItem(Index: SizeInt): E;
begin
  CHECK((Index >= 0) and (Index < FCount));
  Result := FItems[Index];
end;

function TFlatTree<K, E>.Search(const Key: K; out Index: SizeInt): Boolean;
begin
  Index := LowerBound(Key);
  { it is the first that is not less than Key. If Key is not less than it
    either, they are equal }
  Result := (Index < FCount) and not (Key < KeyAt(Index)^);
end;

function TFlatTree<K, E>.Find(const Key: K): SizeInt;
begin
  if not Search(Key, Result) then Result := -1;
end;

function TFlatTree<K, E>.Contains(const Key: K): Boolean;
begin
  Result := Find(Key) >= 0;
end;

function TFlatTree<K, E>.LowerBound(const Key: K): SizeInt;
var High, Mid: SizeInt;
begin
  Result := 0;
  High := FCount;
  while Result < High do
  begin
    { what is below Result is less than Key, and what is from High on is not }
    Mid := (Result + High) div 2;
    if KeyAt(Mid)^ < Key then Result := Mid + 1 else High := Mid;
  end;
end;

function TFlatTree<K, E>.UpperBound(const Key: K): SizeInt;
begin
  { LowerBound is the place of Key, or where it would be. Only if it is there,
    the first greater one is behind it }
  if Search(Key, Result) then Inc(Result);
end;

procedure TFlatTree<K, E>.MakeRoom(Wanted: SizeInt);
begin
  if Wanted <= Length(FItems) then
    { which copies them if another has them too }
    SetLength(FItems, Length(FItems))
  else
  begin
    { twice the size at least, so that many insertions do not copy everything
      each time }
    if Wanted < 2 * Length(FItems) then Wanted := 2 * Length(FItems);
    SetLength(FItems, Wanted);
  end;
end;

procedure TFlatTree<K, E>.OpenGap(Index: SizeInt);
begin
  MakeRoom(FCount + 1);
  { the last is empty, and is moved as bytes with the rest }
  Finalize(FItems[FCount]);
  if Index < FCount then Move(FItems[Index], FItems[Index + 1], (FCount - Index) * SizeOf(E));
  { its bytes are now also one place further. They are cleared without being
    counted down, since each string and the like in them was only moved }
  FillChar(FItems[Index], SizeOf(E), 0);
  FCount := FCount + 1;
end;

{ Sorts all, when those before First are sorted already, and takes out what is
  there twice. Equal ones stay in their order }
procedure TFlatTree<K, E>.SortFrom(First: SizeInt);
var
  From, Into: TItems;
  Width, Left, Middle, Right, I, J, N: SizeInt;
  Keep: Boolean;

  procedure Merge;
  var At: SizeInt; TakeLeft: Boolean;
  { the parts from Left and from Middle on, both sorted, become one in Into }
  begin
    I := Left;
    J := Middle;
    for At := Left to Right - 1 do
    begin
      if I = Middle then TakeLeft := False
      else if J = Right then TakeLeft := True
      { of two that are equal the left one goes first, so that they stay in
        order }
      else TakeLeft := not (PK(@From[J])^ < PK(@From[I])^);
      if TakeLeft then
      begin
        Into[At] := From[I];
        Inc(I);
      end
      else
      begin
        Into[At] := From[J];
        Inc(J);
      end;
    end;
  end;

  procedure SwapArrays;
  var Other: TItems;
  begin
    { only the references change places, not what is in the arrays }
    Other := From;
    From := Into;
    Into := Other;
  end;

begin
  if First = FCount then Exit;
  From := Copy(FItems, 0, FCount);
  Into := Copy(FItems, 0, FCount);
  { first the new ones }
  Width := 1;
  { merge sort: runs of 1, then of 2, of 4 and so on, until all the new ones are
    a single run }
  while Width < FCount - First do
  begin
    Left := First;
    while Left < FCount do
    begin
      Middle := Left + Width;
      if Middle > FCount then Middle := FCount;
      Right := Middle + Width;
      if Right > FCount then Right := FCount;
      Merge;
      Left := Right;
    end;
    SwapArrays;
    Width := 2 * Width;
  end;
  if First > 0 then
  begin
    { not merged above, so either has them }
    Left := 0;
    Middle := First;
    Right := FCount;
    Merge;
    SwapArrays;
  end;
  { of equal ones, which are side by side now, only the first stays }
  N := 0;
  for I := 0 to FCount - 1 do
  begin
    Keep := (N = 0) or (PK(@From[N - 1])^ < PK(@From[I])^);
    if not Keep then Continue;
    if N <> I then From[N] := From[I];
    Inc(N);
  end;
  SetLength(From, N);
  FItems := From;
  FCount := N;
end;

procedure TFlatTree<K, E>.CheckSorted;
var I: SizeInt;
begin
  for I := 1 to FCount - 1 do CHECK(KeyAt(I - 1)^ < KeyAt(I)^);
end;

procedure TFlatTree<K, E>.InsertRange(const Items: array of E);
var I, First: SizeInt;
begin
  { nothing changes, so no array is copied either }
  if Length(Items) = 0 then Exit;
  First := FCount;
  MakeRoom(FCount + Length(Items));
  for I := 0 to High(Items) do FItems[First + I] := Items[I];
  FCount := FCount + Length(Items);
  SortFrom(First);
end;

procedure TFlatTree<K, E>.Assign(const Items: array of E);
begin
  Clear;
  InsertRange(Items);
end;

procedure TFlatTree<K, E>.Replace(const Items: TItems);
begin
  FItems := Items;
  FCount := Length(Items);
  CheckSorted;
end;

function TFlatTree<K, E>.Extract: TItems;
begin
  ShrinkToFit;
  Result := FItems;
  Clear;
end;

function TFlatTree<K, E>.Erase(const Key: K): Boolean;
var Index: SizeInt;
begin
  Result := Search(Key, Index);
  if Result then EraseAt(Index);
end;

procedure TFlatTree<K, E>.EraseAt(Index: SizeInt);
begin
  EraseRange(Index, Index + 1);
end;

procedure TFlatTree<K, E>.EraseRange(First, Last: SizeInt);
var I: SizeInt;
begin
  CHECK((First >= 0) and (First <= Last) and (Last <= FCount));
  if First = Last then Exit;
  { with an array of its own, as others may share this one }
  MakeRoom(FCount);
  { let go of the strings and the like in those that go away, and then close the
    gap with bytes that nobody counts }
  for I := First to Last - 1 do Finalize(FItems[I]);
  if Last < FCount then Move(FItems[Last], FItems[First], (FCount - Last) * SizeOf(E));
  FCount := FCount - (Last - First);
  { the places behind are now copies of bytes that were moved, so they must be
    empty before anybody assigns to them }
  FillChar(FItems[FCount], (Last - First) * SizeOf(E), 0);
end;

function TFlatTree<K, E>.EraseIf(const Predicate: TPredicate): SizeInt;
var I, N: SizeInt;
begin
  MakeRoom(FCount);
  N := 0;
  for I := 0 to FCount - 1 do
  begin
    if Predicate(FItems[I]) then Continue;
    { those that stay move down to the first free place, in their order }
    if N <> I then FItems[N] := FItems[I];
    Inc(N);
  end;
  Result := FCount - N;
  EraseRange(N, FCount);
end;

procedure TFlatTree<K, E>.Clear;
begin
  FItems := nil;
  FCount := 0;
end;

function TFlatTree<K, E>.Size: SizeInt;
begin
  Result := FCount;
end;

function TFlatTree<K, E>.Empty: Boolean;
begin
  Result := FCount = 0;
end;

function TFlatTree<K, E>.Capacity: SizeInt;
begin
  Result := Length(FItems);
end;

{ it never becomes smaller by this }
procedure TFlatTree<K, E>.Reserve(NewCapacity: SizeInt);
begin
  if NewCapacity > Length(FItems) then SetLength(FItems, NewCapacity);
end;

procedure TFlatTree<K, E>.ShrinkToFit;
begin
  SetLength(FItems, FCount);
end;

procedure TFlatTree<K, E>.Swap(var Other: TFlatTree<K, E>);
var OldItems: TItems; Count: SizeInt;
begin
  OldItems := FItems;
  Count := FCount;
  FItems := Other.FItems;
  FCount := Other.FCount;
  Other.FItems := OldItems;
  Other.FCount := Count;
end;

{ -------------------------------------------------------- TFlatSet --- }

function TFlatSet<K>.Insert(const Key: K): Boolean;
var Index: SizeInt; Item: K;
begin
  Result := not Search(Key, Index);
  if not Result then Exit;
  { Key may be one of those that move }
  Item := Key;
  OpenGap(Index);
  FItems[Index] := Item;
end;

function TFlatSet<K>.SameAs(const Other: TFlatSet<K>): Boolean;
var I: SizeInt;
begin
  if FCount <> Other.FCount then Exit(False);
  for I := 0 to FCount - 1 do
    { the key type has only <, so "equal" is that neither is less }
    if (FItems[I] < Other.FItems[I]) or (Other.FItems[I] < FItems[I]) then Exit(False);
  Result := True;
end;

function TFlatSet<K>.LessThan(const Other: TFlatSet<K>): Boolean;
var I: SizeInt;
begin
  for I := 0 to FCount - 1 do
  begin
    { the other one is a beginning of this one, or its key is less }
    if (I = Other.FCount) or (Other.FItems[I] < FItems[I]) then Exit(False);
    if FItems[I] < Other.FItems[I] then Exit(True);
  end;
  Result := FCount < Other.FCount;
end;

{ -------------------------------------------------------- TFlatMap --- }

function TFlatMap<K, V>.Writable(Index: SizeInt): PV;
begin
  MakeRoom(FCount);
  Result := @FItems[Index].Value;
end;

function TFlatMap<K, V>.Insert(const Key: K; const Value: V): Boolean;
var Index: SizeInt; Item: TEntry;
begin
  { Key is copied first here too, as OpenGap may move the one that it refers
    to }
  Result := not Search(Key, Index);
  if not Result then Exit;
  Item.Key := Key;
  Item.Value := Value;
  OpenGap(Index);
  FItems[Index] := Item;
end;

function TFlatMap<K, V>.InsertOrAssign(const Key: K; const Value: V): Boolean;
begin
  Result := Insert(Key, Value);
  if not Result then At(Key)^ := Value;
end;

function TFlatMap<K, V>.FindValue(const Key: K): PV;
var Index: SizeInt;
begin
  { a pointer lets the caller write, so the array must not be shared }
  if Search(Key, Index) then Result := Writable(Index) else Result := nil;
end;

function TFlatMap<K, V>.At(const Key: K): PV;
begin
  Result := FindValue(Key);
  CHECK(Result <> nil);
end;

function TFlatMap<K, V>.Ref(const Key: K): PV;
var Index: SizeInt; Item: K;
begin
  if not Search(Key, Index) then
  begin
    Item := Key;
    OpenGap(Index);
    FItems[Index].Key := Item;
  end;
  Result := Writable(Index);
end;

end.
