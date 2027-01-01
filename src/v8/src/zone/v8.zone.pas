{ v8.zone - memory that is given back all at once, for what lives as long as one script is read. After Chromium 150's
  v8/src/zone/zone.*, zone-list.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here:
  - Objects are of classes that come from TZoneObject. They go into the zone that ActiveZone names, and nobody frees
    them. So they may have no strings, dynamic arrays or interfaces in them, as nothing would end those. TZoneList is
    there instead.
  - There is one kind of list for ZoneVector, ZoneList and ScopedPtrList. }
unit v8.zone;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

{ memory in large pieces. To allocate means only to move a pointer on }
type
  TZone = class
  private
    { the free part of the newest piece }
    FPosition, FLimit: PByte;
    { a list of all pieces, for the end }
    FSegments: Pointer;
    FAllocated: SizeInt;
    procedure Expand(Size: SizeInt);
  public
    destructor Destroy; override;
    { of 8 bytes' alignment. What is in it is not known }
    function Allocate(Size: SizeInt): Pointer;
    property Allocated: SizeInt read FAllocated;
  end;

  { the base class of all nodes of the syntax tree }
  TZoneObject = class
  public
    { Create takes its memory from the zone }
    class function NewInstance: TObject; override;
    { does nothing: the zone does it }
    procedure FreeInstance; override;
  end;

  { can grow. Each copy of it is a list of its own from then on, but both begin with the same elements. All of it 0 is
    an empty one }
  TZoneList<T> = record
  public type
    P = ^T;
  private
    FItems: P;
    FCount, FCapacity: LongInt;
    function GetItem(Index: LongInt): T; inline;
    procedure SetItem(Index: LongInt; const Value: T); inline;
    procedure Grow(Wanted: LongInt);
  public
    procedure Add(const Value: T); inline;
    procedure InsertAt(Index: LongInt; const Value: T);
    procedure AddAll(const Other: TZoneList<T>);
    { shortens it }
    procedure Rewind(Count: LongInt); inline;
    procedure Clear; inline;
    function Last: T; inline;
    function RemoveLast: T; inline;
    function At(Index: LongInt): P; inline;
    property Items[Index: LongInt]: T read GetItem write SetItem; default;
    property Count: LongInt read FCount;
  end;

{ each thread may read a script of its own }
threadvar
  ActiveZone: TZone;

implementation

const
  kMinimumSegmentSize = 8 * 1024;
  kMaximumSegmentSize = 256 * 1024;

{ stands at the beginning of each piece }
type
  PSegment = ^TSegment;
  { the piece made before it }
  TSegment = record
    Next: PSegment;
    Size: SizeInt;
  end;

{ gives all of it back, but calls no destructors }
destructor TZone.Destroy;
var
  Segment, Next: PSegment;
begin
  Segment := FSegments;
  while Segment <> nil do
  begin
    Next := Segment.Next;
    FreeMem(Segment);
    Segment := Next;
  end;
  inherited;
end;

{ what is left of the last piece is lost }
procedure TZone.Expand(Size: SizeInt);
var
  Segment: PSegment;
  Wanted: SizeInt;
begin
  { each is twice as large as the one before it }
  Wanted := kMinimumSegmentSize;
  if FSegments <> nil then
    Wanted := PSegment(FSegments).Size * 2;
  if Wanted > kMaximumSegmentSize then
    Wanted := kMaximumSegmentSize;
  { one that is larger than any piece gets its own }
  if Wanted < Size + SizeOf(TSegment) then
    Wanted := Size + SizeOf(TSegment);
  GetMem(Segment, Wanted);
  Segment.Next := FSegments;
  Segment.Size := Wanted;
  FSegments := Segment;
  FPosition := PByte(Segment) + SizeOf(TSegment);
  FLimit := PByte(Segment) + Wanted;
end;

function TZone.Allocate(Size: SizeInt): Pointer;
begin
  { a multiple of 8, so the next one is aligned as well }
  Size := (Size + 7) and not SizeInt(7);
  { not enough room, or no piece yet }
  if Size > FLimit - FPosition then
    Expand(Size);
  Result := FPosition;
  Inc(FPosition, Size);
  Inc(FAllocated, Size);
end;

class function TZoneObject.NewInstance: TObject;
begin
  { InitInstance also sets all fields to 0 }
  Result := InitInstance(ActiveZone.Allocate(InstanceSize));
end;

procedure TZoneObject.FreeInstance;
begin
end;

{ --- TZoneList --- }

{ the old memory stays in the zone, as nothing can be given back alone }
procedure TZoneList<T>.Grow(Wanted: LongInt);
var
  Items: P;
  I: LongInt;
begin
  { for the first element it is only 1, since many lists have no more }
  FCapacity := FCapacity * 2 + 1;
  if FCapacity < Wanted then
    FCapacity := Wanted;
  Items := ActiveZone.Allocate(FCapacity * SizeOf(T));
  for I := 0 to FCount - 1 do
    Items[I] := FItems[I];
  FItems := Items;
end;

function TZoneList<T>.GetItem(Index: LongInt): T;
begin
  Assert((Index >= 0) and (Index < FCount));
  Result := FItems[Index];
end;

procedure TZoneList<T>.SetItem(Index: LongInt; const Value: T);
begin
  Assert((Index >= 0) and (Index < FCount));
  FItems[Index] := Value;
end;

{ also right if Value is an element of this list }
procedure TZoneList<T>.Add(const Value: T);
begin
  if FCount = FCapacity then
    Grow(FCount + 1);
  FItems[FCount] := Value;
  Inc(FCount);
end;

{ moves all behind it by one }
procedure TZoneList<T>.InsertAt(Index: LongInt; const Value: T);
var
  I: LongInt;
begin
  Add(Value);
  for I := FCount - 1 downto Index + 1 do
    FItems[I] := FItems[I - 1];
  FItems[Index] := Value;
end;

procedure TZoneList<T>.AddAll(const Other: TZoneList<T>);
var
  I: LongInt;
begin
  if FCount + Other.FCount > FCapacity then
    Grow(FCount + Other.FCount);
  for I := 0 to Other.FCount - 1 do
    Add(Other.FItems[I]);
end;

{ the memory stays, for what is added next }
procedure TZoneList<T>.Rewind(Count: LongInt);
begin
  Assert(Count <= FCount);
  FCount := Count;
end;

{ other than Rewind this lets go of the memory, so that copies are not changed }
procedure TZoneList<T>.Clear;
begin
  FItems := nil;
  FCount := 0;
  FCapacity := 0;
end;

function TZoneList<T>.Last: T;
begin
  Assert(FCount > 0);
  Result := FItems[FCount - 1];
end;

function TZoneList<T>.RemoveLast: T;
begin
  Result := Last;
  Dec(FCount);
end;

function TZoneList<T>.At(Index: LongInt): P;
begin
  Assert((Index >= 0) and (Index < FCount));
  Result := @FItems[Index];
end;

end.
