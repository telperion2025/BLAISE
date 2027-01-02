{ blink.heap - objects that are freed once nothing leads to them any more. Takes
  the place of platform/heap/ of Blink, Chromium 150.0.7871.323, which is a
  front for V8's collector, Oilpan. Written for this port.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  As there: a class that is collected descends from TGarbageCollected and names
  in Trace all the objects it refers to. What is reached from a TPersistent
  stays. Rings of objects are no trouble.

  What is different here:

  - Objects do not move, and are marked and swept in one go.
  - Variables on the stack hold nothing. So it is only collected between two
    tasks, by CollectGarbageIfNeeded, or where one knows that nothing is held:
    never within a call of a method of such an object.
  - Member<T> is a plain field. A field that must not hold its object is
    given to TraceWeak, and becomes nil when the object goes.
  - In Destroy other collected objects may be gone already, so it must not
    use them. Strings and arrays go by themselves.
  - Scripts have a heap of their own, and objects here may hold values of it:
    see blink.unified_heap, which marks both in one go. }
unit blink.heap;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

type
  TVisitor = class;

  TGarbageCollected = class
  private
    FMarked: Boolean;
  public
    class function NewInstance: TObject; override;
    procedure FreeInstance; override;
    procedure Trace(Visitor: TVisitor); virtual;
  end;

  TGarbageCollectedClass = class of TGarbageCollected;

  TVisitor = class
  private
    FWaiting: array of TGarbageCollected;
    FCount: SizeInt;
    { those that Trace was called with last, see there }
    FComing: array[0..15] of TGarbageCollected;
    FNextComing: LongInt;
    { how many were marked }
    FMarks: SizeInt;
    FWeak: array of ^TGarbageCollected;
    FWeakCount: SizeInt;
    FOnlyValues, FNoValues: Boolean;
    procedure Mark(Obj: TGarbageCollected);
    procedure MarkComing;
  public
    { Obj may be nil }
    procedure Trace(Obj: TGarbageCollected);
    { Field is a field of a class that descends from TGarbageCollected }
    procedure TraceWeak(var Field);
    { of a script: a TTagged of v8.objects, or 0 }
    procedure TraceValue(Value: LongWord); inline;
  end;

  { holds its object from outside of the heap }
  TPersistent<T: TGarbageCollected> = record
  private type
    PSelf = ^TPersistent<T>;
  private
    FObject: TGarbageCollected;
    FPrevious, FNext: Pointer;
    { Free Pascal runs no Initialize for a variable of a unit or program that is an array of these: such a one is all
      zeros, and becomes a root when first something is put in it }
    FLinked: Boolean;
    function Get: T; inline;
    { not inline: its @Self would then not be the place of the variable }
    procedure Put(Value: T);
  public
    class operator Initialize(var P: TPersistent<T>);
    class operator Finalize(var P: TPersistent<T>);
    class operator AddRef(var P: TPersistent<T>);
    class operator Copy(constref Source: TPersistent<T>; var Dest: TPersistent<T>);
    property Obj: T read Get write Put;
  end;

{ frees all that is not reached }
procedure CollectAllGarbage;
{ the same, if so much has been made since the last time that it is worth it }
{ is half of what the next collection waits for there already? }
function IsHalfOfLimit: Boolean;
procedure CollectGarbageIfNeeded;
{ A script may have the page laid out a thousand times without ending. Then only old layouts are thrown away: objects of
  the classes that AddLayoutClasses was told of, and only if nothing else leads to them,
  not even a variable. It must not be called while something is being laid out or painted, as an array in a variable
  does not count. }
procedure CollectLayoutIfNeeded;
{ the same, whether it is worth it or not }
procedure CollectLayout;

var
  { how much the computer has, in bytes. 0 if it is not known }
  MemoryOfMachine: Int64 = 0;
  { how often all unused objects have been thrown away }
  CountOfCollections: LongInt = 0;

{ How many bytes a store may take whose things can be made or fetched again, such as drawn tiles and answers of the
  network: 64 MB, but no more than a thirty-second part of what the computer has, and at least 16 MB. That is 31 MB for
  each of them on a Raspberry Pi 3. }
function RoomForStore: Int64;
function ShareOfMemory(Least, Most: Int64; Part: LongInt): Int64;
procedure AddLayoutClasses(const Classes: array of TGarbageCollectedClass);
function NumberOfHeapObjects: SizeInt;
type
  TClassCount = record
    Name: ShortString;
    Count: LongInt;
    { without what its texts and arrays have }
    Bytes: SizeInt;
  end;
{ which classes take the most memory, for somebody who looks for what is too much }
function CensusOfHeap(Most: LongInt): TArray<TClassCount>;

{ --- for a collector of both heaps --- }

var
  { does the work of CollectAllGarbage. nil if there are no scripts }
  CollectBothHeaps: procedure;
  MarkScriptValue: procedure(Value: LongWord);

{ between these two all is marked that Obj and the like lead to; then the rest goes. MarkMore is False if there is
  nothing left to look at }
procedure BeginMarking;
procedure MarkObject(Obj: TGarbageCollected);
function MarkMore: Boolean;
procedure FinishMarking;
{ calls MarkScriptValue for all values that any object holds, whether it is still used or not }
procedure MarkAllScriptValues;

{ only for TPersistent }
procedure LinkRoot(Persistent: Pointer);
procedure UnlinkRoot(Persistent: Pointer);

implementation

uses Contnrs, Math, SysUtils;

type
  { the beginning of every TPersistent }
  PRoot = ^TRoot;
  TRoot = record
    Obj: TGarbageCollected;
    Previous, Next: PRoot;
  end;

const
  kSmallestLimit = 4 * 1024 * 1024;
  { the same for all memory that Pascal has given out }
  kSmallestGrowth = 32 * 1024 * 1024;

var
  { All objects there are, in no order that matters. HeapRoom is for how many there is room. }
  Heap: ^TGarbageCollected;
  HeapObjects, HeapRoom: SizeInt;
  Roots: PRoot;
  Allocated, Limit: SizeInt;
  { of all memory that Pascal has given out }
  LimitOfAll: PtrUInt;
  { how much more that is than what was there when it was set }
  GrowthOfAll: PtrUInt = kSmallestGrowth;
  { the same for the next time that CollectLayoutIfNeeded has something to do }
  LimitOfLayout: PtrUInt;
  { those whose objects CollectLayoutIfNeeded may throw away. What is known of each class is in the table }
  LayoutClasses: array of TGarbageCollectedClass;
  KnownClasses: array[0..1023] of record
    C: TClass;
    IsOfLayout: Boolean;
  end;

{ Roots are where marking begins. They form a list in both directions, so that one can leave it at once wherever it
  stands. }
procedure LinkRoot(Persistent: Pointer);
var Root: PRoot absolute Persistent;
begin
  Root^.Previous := nil;
  Root^.Next := Roots;
  if Roots <> nil then Roots^.Previous := Root;
  Roots := Root;
end;

procedure UnlinkRoot(Persistent: Pointer);
var Root: PRoot absolute Persistent;
begin
  if Root^.Previous <> nil then Root^.Previous^.Next := Root^.Next else Roots := Root^.Next;
  if Root^.Next <> nil then Root^.Next^.Previous := Root^.Previous;
end;

{ --- TGarbageCollected --- }

{ Called by Create before the constructor. Every object is in one long table, by which the sweeper finds them again. In a
  list, where each object has the address of the next one, the processor could not fetch several of them at the same
  time. }
class function TGarbageCollected.NewInstance: TObject;
begin
  Result := inherited NewInstance;
  if HeapObjects = HeapRoom then
  begin
    HeapRoom := HeapRoom + HeapRoom div 2 + 4096;
    ReallocMem(Heap, HeapRoom * SizeOf(Pointer));
  end;
  Heap[HeapObjects] := TGarbageCollected(Result);
  Inc(HeapObjects);
  Inc(Allocated, InstanceSize);
end;

procedure TGarbageCollected.FreeInstance;
begin
  { only a constructor that failed gets here with the object still in the table }
  if (HeapObjects > 0) and (Heap[HeapObjects - 1] = Self) then Dec(HeapObjects);
  inherited FreeInstance;
end;

{ Each class overrides this and names all fields that hold other objects. To forget one is the worst mistake that can be
  made here: the object goes while it is still used. }
procedure TGarbageCollected.Trace(Visitor: TVisitor);
begin
end;

{ --- TVisitor --- }

{ Marks the object, and puts it on a list instead of going into it at once. Otherwise a long chain, such as thousands of
  siblings, would use up the stack. }
procedure TVisitor.Mark(Obj: TGarbageCollected);
begin
  if Obj.FMarked then Exit;
  Obj.FMarked := True;
  Inc(FMarks);
  if FCount = Length(FWaiting) then SetLength(FWaiting, FCount * 2 + 256);
  FWaiting[FCount] := Obj;
  Inc(FCount);
end;

{ Most objects are not in the cache of the processor when they are marked, and to wait for one from the memory takes as
  long as a hundred instructions. So the processor is only told that this one will be needed, and the one is marked that
  it was told of sixteen calls ago. }
procedure TVisitor.Trace(Obj: TGarbageCollected);
var Arrived: TGarbageCollected;
begin
  if (Obj = nil) or FOnlyValues then Exit;
  Prefetch(Pointer(Obj)^);
  Arrived := FComing[FNextComing];
  FComing[FNextComing] := Obj;
  FNextComing := (FNextComing + 1) and High(FComing);
  if Arrived <> nil then Mark(Arrived);
end;

{ Marks those that are still on their way. }
procedure TVisitor.MarkComing;
var I: LongInt; Obj: TGarbageCollected;
begin
  for I := 0 to High(FComing) do
  begin
    Obj := FComing[I];
    FComing[I] := nil;
    if Obj <> nil then Mark(Obj);
  end;
end;

{ Only remembers where the field is. Whether its object is still there is known at the end. }
procedure TVisitor.TraceWeak(var Field);
begin
  if (TGarbageCollected(Field) = nil) or FOnlyValues then Exit;
  if FWeakCount = Length(FWeak) then SetLength(FWeak, FWeakCount * 2 + 64);
  FWeak[FWeakCount] := @Field;
  Inc(FWeakCount);
end;

{ Values of scripts are in the heap of the engine, which has to mark them itself. }
procedure TVisitor.TraceValue(Value: LongWord);
begin
  if (Value <> 0) and not FNoValues then MarkScriptValue(Value);
end;

{ This part of the computer's memory, but neither less nor more than those two. The least if nobody knows how much memory
  there is: too little costs only time, and too much can end the program. }
function ShareOfMemory(Least, Most: Int64; Part: LongInt): Int64;
begin
  if MemoryOfMachine <= 0 then Exit(Least);
  Result := Max(Least, Min(Most, MemoryOfMachine div Part));
end;

function RoomForStore: Int64;
begin
  Result := ShareOfMemory(16 * 1024 * 1024, 64 * 1024 * 1024, 32);
end;

{ --- TPersistent --- }

{ A root is linked and unlinked by itself, as the compiler calls these for every variable and field of such a type. }
class operator TPersistent<T>.Initialize(var P: TPersistent<T>);
begin
  P.FObject := nil;
  LinkRoot(@P);
  P.FLinked := True;
end;

class operator TPersistent<T>.Finalize(var P: TPersistent<T>);
begin
  if P.FLinked then UnlinkRoot(@P);
  P.FLinked := False;
end;

class operator TPersistent<T>.AddRef(var P: TPersistent<T>);
begin
  LinkRoot(@P);
  P.FLinked := True;
end;

class operator TPersistent<T>.Copy(constref Source: TPersistent<T>; var Dest: TPersistent<T>);
begin
  Dest.Obj := T(Source.FObject);
end;

function TPersistent<T>.Get: T;
begin
  Result := T(FObject);
end;

procedure TPersistent<T>.Put(Value: T);
begin
  if not FLinked then
  begin
    LinkRoot(@Self);
    FLinked := True;
  end;
  FObject := Value;
end;

{ --- the collector --- }

var
  Marker: TVisitor;

{ First what the roots hold; MarkMore then follows from there. }
procedure BeginMarking;
var Root: PRoot;
begin
  Marker := TVisitor.Create;
  Root := Roots;
  while Root <> nil do
  begin
    Marker.Trace(Root^.Obj);
    Root := Root^.Next;
  end;
end;

procedure MarkObject(Obj: TGarbageCollected);
begin
  if Marker <> nil then Marker.Trace(Obj);
end;

{ Takes objects off the list and lets them name what they hold, until the list is empty. }
function MarkMore: Boolean;
begin
  if Marker = nil then Exit(False);
  Marker.MarkComing;
  Result := Marker.FCount > 0;
  while Marker.FCount > 0 do
  begin
    Dec(Marker.FCount);
    Marker.FWaiting[Marker.FCount].Trace(Marker);
    if Marker.FCount = 0 then Marker.MarkComing;
  end;
end;

procedure MarkAllScriptValues;
var Visitor: TVisitor; I: SizeInt;
begin
  Visitor := TVisitor.Create;
  Visitor.FOnlyValues := True;
  for I := 0 to HeapObjects - 1 do Heap[I].Trace(Visitor);
  Visitor.Free;
end;

{ Everything that is not marked goes. The table has only the living ones before the first Destroy is called. }
procedure FinishMarking;
const
  { so many objects ahead the processor is told which one is next }
  kAhead = 8;
var
  I, Count, Living, CountOfDead: SizeInt; Obj: TGarbageCollected; Dead: array of TGarbageCollected; Bytes: SizeInt;
  Growth: Int64;
begin
  for I := 0 to Marker.FWeakCount - 1 do
    if not Marker.FWeak[I]^.FMarked then Marker.FWeak[I]^ := nil;
  { first take them all out, as Destroy may make new ones }
  Dead := nil;
  SetLength(Dead, HeapObjects - Marker.FMarks);
  FreeAndNil(Marker);
  Bytes := 0;
  Living := 0;
  CountOfDead := 0;
  Count := HeapObjects;
  for I := 0 to Count - 1 do
  begin
    if I + kAhead < Count then Prefetch(Pointer(Heap[I + kAhead])^);
    Obj := Heap[I];
    if Obj.FMarked then
    begin
      Obj.FMarked := False;
      Heap[Living] := Obj;
      Inc(Living);
      Inc(Bytes, Obj.InstanceSize);
    end
    else
    begin
      Dead[CountOfDead] := Obj;
      Inc(CountOfDead);
    end;
  end;
  HeapObjects := Living;
  for I := 0 to CountOfDead - 1 do
  begin
    if I + kAhead < CountOfDead then Prefetch(Pointer(Dead[I + kAhead])^);
    Dead[I].Destroy;
  end;
  Dead := nil;
  { a page that went may have had far more }
  if HeapRoom > HeapObjects * 4 + 4096 then
  begin
    HeapRoom := HeapObjects * 2 + 4096;
    ReallocMem(Heap, HeapRoom * SizeOf(Pointer));
  end;
  Allocated := 0;
  { The next time is when as much has been added again as is there now. So the work stays in proportion to what is made,
    however large the page is. A computer with much memory can let more lie for longer: with 16 GB the collector then
    runs so rarely that Speedometer is 4 % faster, and while nothing happens it still cleans up at half of that. }
  Limit := Max(Bytes, ShareOfMemory(kSmallestLimit, 32 * kSmallestLimit, 128));
  Bytes := GetFPCHeapStatus.CurrHeapUsed;
  Growth := Max(Bytes div 2, ShareOfMemory(kSmallestGrowth, 16 * kSmallestGrowth, 32));
  { On a small computer half as much again may be more than there is. Then the work is done more often instead. }
  if MemoryOfMachine > 0 then
    Growth := Min(Growth, Max(MemoryOfMachine div 2 - Int64(Bytes), kSmallestGrowth));
  LimitOfAll := Bytes + PtrUInt(Growth);
  GrowthOfAll := Growth;
  LimitOfLayout := LimitOfAll;
end;

procedure CollectAllGarbage;
begin
  if Assigned(CollectBothHeaps) then
  begin
    CollectBothHeaps();
    Exit;
  end;
  BeginMarking;
  while MarkMore do ;
  FinishMarking;
end;

function IsHalfOfLimit: Boolean;
begin
  Result := (Allocated > Limit div 2) or (GetFPCHeapStatus.CurrHeapUsed > LimitOfAll - GrowthOfAll div 2);
end;

procedure CollectGarbageIfNeeded;
begin
  { An object may be small and yet have much memory of its own, such as the pixels of a picture or the text of a file.
    So all that is in use counts as well. }
  if (Allocated > Limit) or (GetFPCHeapStatus.CurrHeapUsed > LimitOfAll) then CollectAllGarbage;
end;

function CensusOfHeap(Most: LongInt): TArray<TClassCount>;
var
  Obj: TGarbageCollected;
  Index: TFPHashList;
  All: TArray<TClassCount>;
  One: TClassCount;
  I, J, Count: LongInt;
  Known: PtrUInt;
  K: SizeInt;
begin
  All := nil;
  Count := 0;
  Index := TFPHashList.Create;
  for K := 0 to HeapObjects - 1 do
  begin
    Obj := Heap[K];
    Known := PtrUInt(Index.Find(Obj.ClassName));
    if Known = 0 then
    begin
      Inc(Count);
      SetLength(All, Count);
      All[Count - 1].Name := Obj.ClassName;
      All[Count - 1].Count := 0;
      All[Count - 1].Bytes := 0;
      Known := Count;
      Index.Add(Obj.ClassName, Pointer(Known));
    end;
    Inc(All[Known - 1].Count);
    Inc(All[Known - 1].Bytes, Obj.InstanceSize);
  end;
  Index.Free;
  { the largest ones come to the front }
  for I := 0 to Min(Most, Count) - 1 do
    for J := I + 1 to Count - 1 do
      if All[J].Bytes > All[I].Bytes then
      begin
        One := All[I];
        All[I] := All[J];
        All[J] := One;
      end;
  SetLength(All, Min(Most, Count));
  Result := All;
end;

{ --- while a script runs --- }

procedure AddLayoutClasses(const Classes: array of TGarbageCollectedClass);
var
  C: TGarbageCollectedClass;
begin
  for C in Classes do Insert(C, LayoutClasses, Length(LayoutClasses));
end;

{ Is it of one of the classes that AddLayoutClasses was told of? A heap may have a million objects but only some
  hundred classes, so the answer for each class is kept. }
function IsOfLayout(Obj: TGarbageCollected): Boolean;
var
  C: TClass;
  Place: PtrUInt;
  I: LongInt;
begin
  C := Obj.ClassType;
  Place := PtrUInt(C) div 16 mod Length(KnownClasses);
  if KnownClasses[Place].C <> C then
  begin
    KnownClasses[Place].C := C;
    KnownClasses[Place].IsOfLayout := False;
    for I := 0 to High(LayoutClasses) do
      if C.InheritsFrom(LayoutClasses[I]) then KnownClasses[Place].IsOfLayout := True;
  end;
  Result := KnownClasses[Place].IsOfLayout;
end;

{ Marks what variables of Pascal point at, from this address to the beginning of the stack. Nobody can tell which words
  are addresses. So all of them are put into a table, and then each object looks whether it is in there. }
procedure MarkFromStack(From: Pointer);
var
  Seen: array of Pointer;
  P: PPointer;
  Count, Mask, I: PtrUInt;
  J: SizeInt;

  function PlaceOf(Address: Pointer): PtrUInt;
  begin
    Result := (PtrUInt(Address) shr 4) * 2654435761 and Mask;
    while (Seen[Result] <> nil) and (Seen[Result] <> Address) do Result := (Result + 1) and Mask;
  end;

begin
  P := PPointer(PtrUInt(From) and not PtrUInt(SizeOf(Pointer) - 1));
  Count := (PtrUInt(StackTop) - PtrUInt(P)) div SizeOf(Pointer);
  Mask := 1023;
  while Mask < Count * 2 do Mask := Mask * 2 + 1;
  Seen := nil;
  SetLength(Seen, Mask + 1);
  for I := 1 to Count do
  begin
    if P^ <> nil then Seen[PlaceOf(P^)] := P^;
    Inc(P);
  end;
  for J := 0 to HeapObjects - 1 do
    if Seen[PlaceOf(Heap[J])] <> nil then Marker.Trace(Heap[J]);
end;

{ Everything else than objects of the layout counts as used, and what they lead to as well. So this leaves much that
  CollectAllGarbage would throw away. That one must come as soon as it would have come without this, or whole pages that
  nobody sees any more stay for good. }
procedure CollectLayout;
var
  OldAllocated, OldLimit: SizeInt;
  OldLimitOfAll: PtrUInt;
  Registers: jmp_buf;
  I: SizeInt;
begin
  if (Marker <> nil) or (LayoutClasses = nil) then Exit;
  OldAllocated := Allocated;
  OldLimit := Limit;
  OldLimitOfAll := LimitOfAll;
  BeginMarking;
  Marker.FNoValues := True;
  for I := 0 to HeapObjects - 1 do
    if not IsOfLayout(Heap[I]) then Marker.Trace(Heap[I]);
  MarkMore;
  { what the registers have is on the stack then }
  setjmp(Registers);
  MarkFromStack(@Registers);
  MarkMore;
  FinishMarking;
  Allocated := OldAllocated;
  Limit := OldLimit;
  LimitOfAll := OldLimitOfAll;
end;

procedure CollectLayoutIfNeeded;
begin
  if GetFPCHeapStatus.CurrHeapUsed > LimitOfLayout then CollectLayout;
end;

function NumberOfHeapObjects: SizeInt;
begin
  Result := HeapObjects;
end;

initialization
  Limit := kSmallestLimit;
  LimitOfAll := kSmallestGrowth;
  LimitOfLayout := kSmallestGrowth;
end.
