{ blink.vector - an array that grows. Takes the place of WTF::Vector, HeapVector
  and Deque, platform/wtf/vector.h and deque.h of Blink, Chromium
  150.0.7871.323. Written for this port. Copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:

  - It is a value, as there: a copy shares the array until one of the two is
    changed.
  - Positions are SizeInt, and kNotFound is -1.
  - At gives a pointer to an item, good until the next change of the size.
  - Find compares what the items are made of. Items that are records with
    strings in them cannot be looked for.
  - TraceVector takes the place of Visitor.Trace. }
unit blink.vector;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}
{ code for other kinds of T }
{$warn 6018 off}

interface

uses blink.heap;

const
  kNotFound = -1;

type
  TVector<T> = record
  public type
    PT = ^T;
    TItems = array of T;
    TEnumerator = record
    private
      FItems: TItems;
      FIndex, FLast: SizeInt;
      function GetCurrent: T; inline;
    public
      function MoveNext: Boolean; inline;
      property Current: T read GetCurrent;
    end;
  private
    FItems: TItems;
    FCount: SizeInt;
    procedure Own(Capacity: SizeInt);
    procedure MakeOwn; inline;
    function GetItem(Index: SizeInt): T; inline;
    procedure SetItem(Index: SizeInt; const Value: T); inline;
    function GetBack: T; inline;
    procedure SetBack(const Value: T); inline;
    function GetFront: T; inline;
    procedure SetFront(const Value: T); inline;
  public
    class operator Initialize(var V: TVector<T>);
    class function From(const Values: array of T): TVector<T>; static;
    function Size: SizeInt; inline;
    function IsEmpty: Boolean; inline;
    function At(Index: SizeInt): PT; inline;
    { only to look at it: the array may be that of other vectors too }
    function Peek(Index: SizeInt): PT; inline;
    { the first item, or nil }
    function Data: PT;
    procedure PushBack(const Value: T);
    procedure PushFront(const Value: T);
    procedure PopBack; inline;
    function TakeBack: T;
    function TakeFront: T;
    procedure AppendVector(const Other: TVector<T>);
    procedure Insert(Index: SizeInt; const Value: T);
    procedure EraseAt(Index: SizeInt; Count: SizeInt = 1);
    { new items are zero }
    procedure Resize(NewSize: SizeInt);
    procedure Shrink(NewSize: SizeInt); inline;
    procedure Grow(NewSize: SizeInt); inline;
    procedure Fill(const Value: T; NewSize: SizeInt);
    procedure Reserve(Capacity: SizeInt);
    procedure Clear;
    procedure Swap(var Other: TVector<T>);
    procedure Reverse;
    function Find(const Value: T): SizeInt;
    function ReverseFind(const Value: T): SizeInt;
    function Contains(const Value: T): Boolean; inline;
    function GetEnumerator: TEnumerator; inline;
    class operator Equal(const A, B: TVector<T>): Boolean;
    class operator NotEqual(const A, B: TVector<T>): Boolean;
    property Items[Index: SizeInt]: T read GetItem write SetItem; default;
    property Back: T read GetBack write SetBack;
    property Front: T read GetFront write SetFront;
  end;

{ the same value? See above }
function SameValue<T>(const A, B: T): Boolean; inline;
{ of a vector of collected objects }
procedure TraceVector<T: TGarbageCollected>(Visitor: TVisitor; const V: TVector<T>);

implementation

{ Texts are compared by what they say, everything else by its bytes. }
function SameValue<T>(const A, B: T): Boolean;
type PText = ^UnicodeString; PBytes = ^RawByteString;
begin
  if GetTypeKind(T) = tkUString then Result := PText(@A)^ = PText(@B)^
  else if GetTypeKind(T) = tkAString then Result := PBytes(@A)^ = PBytes(@B)^
  else if SizeOf(T) = SizeOf(Pointer) then Result := PPointer(@A)^ = PPointer(@B)^
  else Result := CompareByte(A, B, SizeOf(T)) = 0;
end;

{ For a list of objects on the heap: tells the collector about each. }
procedure TraceVector<T>(Visitor: TVisitor; const V: TVector<T>);
var I: SizeInt;
begin
  for I := 0 to V.Size - 1 do Visitor.Trace(V[I]);
end;

function TVector<T>.TEnumerator.GetCurrent: T;
begin
  Result := FItems[FIndex];
end;

function TVector<T>.TEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex <= FLast;
end;

{ A vector is a value. Copying it only shares the array, and whoever writes first makes a copy for itself. }
class operator TVector<T>.Initialize(var V: TVector<T>);
begin
  V.FCount := 0;
end;

class function TVector<T>.From(const Values: array of T): TVector<T>;
var I: SizeInt;
begin
  Result.FItems := nil;
  SetLength(Result.FItems, Length(Values));
  for I := 0 to High(Values) do Result.FItems[I] := Values[I];
  Result.FCount := Length(Values);
end;

{ this one's own array, with that much room }
procedure TVector<T>.Own(Capacity: SizeInt);
begin
  SetLength(FItems, Capacity);
end;

{ Two words before the first item stands how many share the array. }
procedure TVector<T>.MakeOwn;
begin
  { SetLength copies an array that others have too }
  if (Pointer(FItems) <> nil) and (PSizeInt(Pointer(FItems))[-2] <> 1) then Own(Length(FItems));
end;

function TVector<T>.GetItem(Index: SizeInt): T;
begin
  Assert(SizeUInt(Index) < SizeUInt(FCount), 'TVector');
  Result := FItems[Index];
end;

procedure TVector<T>.SetItem(Index: SizeInt; const Value: T);
begin
  At(Index)^ := Value;
end;

function TVector<T>.GetBack: T;
begin
  Result := GetItem(FCount - 1);
end;

procedure TVector<T>.SetBack(const Value: T);
begin
  At(FCount - 1)^ := Value;
end;

function TVector<T>.GetFront: T;
begin
  Result := GetItem(0);
end;

procedure TVector<T>.SetFront(const Value: T);
begin
  At(0)^ := Value;
end;

function TVector<T>.Size: SizeInt;
begin
  Result := FCount;
end;

function TVector<T>.IsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

{ A pointer for reading only: the array may be shared. }
function TVector<T>.Peek(Index: SizeInt): PT;
begin
  Assert(SizeUInt(Index) < SizeUInt(FCount), 'TVector');
  Result := @FItems[Index];
end;

{ A pointer for writing. }
function TVector<T>.At(Index: SizeInt): PT;
begin
  Assert(SizeUInt(Index) < SizeUInt(FCount), 'TVector');
  MakeOwn;
  Result := @FItems[Index];
end;

function TVector<T>.Data: PT;
begin
  if FCount = 0 then Exit(nil);
  MakeOwn;
  Result := @FItems[0];
end;

procedure TVector<T>.PushBack(const Value: T);
var Kept: T;
begin
  if FCount = Length(FItems) then
  begin
    { Value may be an item of this very array, which is about to move. }
    Kept := Value;
    Own(FCount + FCount div 2 + 4);
    FItems[FCount] := Kept;
  end
  else
  begin
    MakeOwn;
    FItems[FCount] := Value;
  end;
  Inc(FCount);
end;

procedure TVector<T>.PushFront(const Value: T);
begin
  Insert(0, Value);
end;

procedure TVector<T>.PopBack;
begin
  Shrink(FCount - 1);
end;

function TVector<T>.TakeBack: T;
begin
  Result := GetBack;
  Shrink(FCount - 1);
end;

function TVector<T>.TakeFront: T;
begin
  Result := GetItem(0);
  EraseAt(0);
end;

procedure TVector<T>.AppendVector(const Other: TVector<T>);
var I, N: SizeInt;
begin
  N := Other.FCount;
  Reserve(FCount + N);
  for I := 0 to N - 1 do PushBack(Other.FItems[I]);
end;

procedure TVector<T>.Insert(Index: SizeInt; const Value: T);
var I: SizeInt; Kept: T;
begin
  Kept := Value;
  PushBack(Kept);
  for I := FCount - 1 downto Index + 1 do FItems[I] := FItems[I - 1];
  FItems[Index] := Kept;
end;

procedure TVector<T>.EraseAt(Index, Count: SizeInt);
var I: SizeInt;
begin
  Assert((Index >= 0) and (Index + Count <= FCount), 'TVector.EraseAt');
  MakeOwn;
  for I := Index to FCount - Count - 1 do FItems[I] := FItems[I + Count];
  Shrink(FCount - Count);
end;

procedure TVector<T>.Resize(NewSize: SizeInt);
var I: SizeInt;
begin
  if NewSize > Length(FItems) then Own(NewSize) else MakeOwn;
  { Texts and other things that are counted are let go of. }
  for I := NewSize to FCount - 1 do FItems[I] := Default(T);
  FCount := NewSize;
end;

procedure TVector<T>.Shrink(NewSize: SizeInt);
begin
  Assert((NewSize >= 0) and (NewSize <= FCount), 'TVector.Shrink');
  Resize(NewSize);
end;

{ Like Resize, but with room to spare for the next time. }
procedure TVector<T>.Grow(NewSize: SizeInt);
begin
  if NewSize > Length(FItems) then Own(NewSize + NewSize div 2);
  Resize(NewSize);
end;

procedure TVector<T>.Fill(const Value: T; NewSize: SizeInt);
var I: SizeInt; Kept: T;
begin
  Kept := Value;
  Resize(NewSize);
  for I := 0 to NewSize - 1 do FItems[I] := Kept;
end;

procedure TVector<T>.Reserve(Capacity: SizeInt);
begin
  if Capacity > Length(FItems) then Own(Capacity);
end;

procedure TVector<T>.Clear;
begin
  FItems := nil;
  FCount := 0;
end;

procedure TVector<T>.Swap(var Other: TVector<T>);
var Items_: TItems; Count: SizeInt;
begin
  Items_ := FItems;
  Count := FCount;
  FItems := Other.FItems;
  FCount := Other.FCount;
  Other.FItems := Items_;
  Other.FCount := Count;
end;

procedure TVector<T>.Reverse;
var I: SizeInt; Kept: T;
begin
  MakeOwn;
  for I := 0 to FCount div 2 - 1 do
  begin
    Kept := FItems[I];
    FItems[I] := FItems[FCount - 1 - I];
    FItems[FCount - 1 - I] := Kept;
  end;
end;

{ kNotFound if it is not there. }
function TVector<T>.Find(const Value: T): SizeInt;
begin
  for Result := 0 to FCount - 1 do
    if SameValue<T>(FItems[Result], Value) then Exit;
  Result := kNotFound;
end;

function TVector<T>.ReverseFind(const Value: T): SizeInt;
begin
  for Result := FCount - 1 downto 0 do
    if SameValue<T>(FItems[Result], Value) then Exit;
  Result := kNotFound;
end;

function TVector<T>.Contains(const Value: T): Boolean;
begin
  Result := Find(Value) <> kNotFound;
end;

function TVector<T>.GetEnumerator: TEnumerator;
begin
  Result.FItems := FItems;
  Result.FIndex := -1;
  Result.FLast := FCount - 1;
end;

class operator TVector<T>.Equal(const A, B: TVector<T>): Boolean;
var I: SizeInt;
begin
  if A.FCount <> B.FCount then Exit(False);
  if Pointer(A.FItems) = Pointer(B.FItems) then Exit(True);
  for I := 0 to A.FCount - 1 do
    if not SameValue<T>(A.FItems[I], B.FItems[I]) then Exit(False);
  Result := True;
end;

class operator TVector<T>.NotEqual(const A, B: TVector<T>): Boolean;
begin
  Result := not (A = B);
end;

end.
