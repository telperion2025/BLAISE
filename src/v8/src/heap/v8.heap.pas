{ v8.heap - the memory of objects, and the garbage collector. After Chromium 150's v8/src/heap/heap.*, mark-compact.*,
  sweeper.*, conservative-stack-visitor.* and paged-spaces.*. Copyright 2012 the V8 project authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  Memory comes in blocks of 64 KB, each with cells of one size; what is too large for that has blocks of its own. When
  enough has been handed out, all objects that can be reached are marked, and the others become free cells, block by
  block when new ones are asked for.
  What is different here: V8 has a part for young objects, and moves objects together. Here none ever moves. All words
  of the stack that could be the address of an object keep it, as do those of ranges that somebody has registered. }
unit v8.heap;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

type
  { gives back what a FOREIGN has outside of the heap }
  TForeignFinalizer = procedure(Address: Pointer; Size: PtrUInt);
  { is called when all is marked that is still used. It may ask IsMarked, and forget objects that are not }
  TWeakCallback = procedure;
  { the browser has objects of its own, some of which stand for one here and keep it, as it does them }
  TEmbedderHooks = record
    { MarkValue is to be called for all that they keep without being asked }
    MarkRoots: procedure;
    { there is a use for the object with this number }
    MarkObject: procedure(Embedded: TTagged);
    { goes on with what follows from that. False if there was nothing to do }
    MarkMore: function: Boolean;
  end;

const
  kForeignFinalizerCount = 8;

var
  { bytes that objects and FOREIGNs have now, and when the next collection is }
  HeapUsed, HeapLimit: PtrUInt;
  { the part of HeapUsed that is not in the heap: what a TForeign has }
  ExternalUsed: PtrUInt;
  { at most }
  HeapMaximum: PtrUInt = 1024 * 1024 * 1024;
  { At least so much is made between two collections. More on a large computer, as there it does no harm and each one
    has to look at all that is still used. }
  HeapStep: PtrUInt = 16 * 1024 * 1024;
  { what was used after the last collection }
  HeapUsedBefore: PtrUInt = 0;
  { what the system has given for it. More than is used, as blocks have gaps }
  HeapMapped: PtrUInt = 0;
  CollectionCount: LongInt;
  { for tests: a collection every so many allocations, or 0 }
  StressInterval: LongInt;
  EmbedderHooks: TEmbedderHooks;
  { of the FOREIGNs with that Kind }
  ForeignFinalizers: array[0..kForeignFinalizerCount - 1] of TForeignFinalizer;

{ Size bytes with this map, all else 0 }
function AllocateRaw(Map: TTagged; Size: PtrUInt): TTagged;
{ memory outside of the heap that goes when an object goes }
procedure AdjustExternalMemory(Change: PtrInt);
procedure CollectGarbage;

{ Count values that somebody keeps outside of the heap. They stay registered until they are taken out }
procedure RegisterRoots(First: PTagged; Count: LongInt);
procedure UnregisterRoots(First: PTagged);
{ the values of scripts that run: from First up to where Top says }
procedure SetValueStack(First: PTagged; Top: PPointer);
procedure AddWeakCallback(Callback: TWeakCallback);
{ only for TWeakCallback }
function IsMarked(V: TTagged): Boolean; inline;
{ what it keeps too }
procedure MarkAll(V: TTagged);
{ only for TEmbedderHooks }
procedure MarkValue(V: TTagged);

implementation

uses
  SysUtils, blaise.platform;

const
  kBlockBits = 16;
  kBlockSize = 1 shl kBlockBits;
  kBlockMask = kBlockSize - 1;
  kChunkSize = 1024 * 1024;
  { the first cell begins at a multiple of 8 }
  kHeaderSize = 64 + kBlockSize div 64;
  kMaximumSmallSize = 16128;
  kClassCount = 41;

  kClassSizes: array[0..kClassCount - 1] of Word = (16, 24, 32, 40, 48, 56, 64, 72, 80, 88, 96, 104, 112, 120, 128,
    160, 192, 224, 256, 320, 384, 448, 512, 640, 768, 896, 1024, 1280, 1536, 1792, 2048, 2560, 3072, 3584, 4096, 5120,
    6144, 8064, 9200, 12880, 16128);

type
  PBlock = ^TBlock;
  { at the beginning of a block, or of several }
  TBlock = record
    { of the same class, or of large ones }
    Next: PBlock;
    { of a large one: all of it }
    CellSize: PtrUInt;
    { 0 if it is large }
    CellCount: LongInt;
    SizeClass: LongInt;
    { cells behind it have never been used }
    Untouched: LongInt;
    IsSwept: Boolean;
    Padding: array[0..64 - 8 - 8 - 16 - 1] of Byte;
    { one bit for every 8 bytes }
    Marks: array[0..kBlockSize div 64 - 1] of Byte;
  end;

  { a cell that is free: the first word is where others have their map }
  PFreeCell = ^TFreeCell;
  TFreeCell = record
    Zero: LongWord;
    Next: LongWord;
  end;

  TSizeClass = record
    Free: PFreeCell;
    { Current is the one from which cells are taken that were never used }
    Blocks, Current, NextToSweep: PBlock;
  end;

  TRootRange = record
    First: PTagged;
    Count: LongInt;
  end;

  TForeignList = array of LongWord;

var
  Classes: array[0..kClassCount - 1] of TSizeClass;
  { from a size in units of 8 bytes }
  SmallClass: array[0..128] of Byte;
  LargeBlocks: PBlock;
  { for each block that there can be: the number of the first one that it belongs to, or 0 }
  FirstBlock: array[0..65535] of Word;
  FreeBlocks: PBlock;
  { for each block of a chunk: the number of the first block of that chunk. And how many blocks of the chunk that begins
    here are free, which only ReturnChunks uses }
  ChunkOf: array[0..65535] of Word;
  FreeOfChunk: array[0..65535] of Byte;
  RootRanges: array of TRootRange;
  WeakCallbacks: array of TWeakCallback;
  StackFirst: PTagged;
  StackTopAt: PPointer;
  { objects whose values are still to be looked at }
  Pending: PLongWord;
  PendingCount, PendingCapacity: PtrInt;
  EphemeronTables, WeakCells: array of TTagged;
  EphemeronTableCount, WeakCellCount: LongInt;
  { see MarkEphemerons }
  FollowsKeys: Boolean;
  KeyHeads: array of LongInt;
  KeyLinks: array of record
    Key, Value: TTagged;
    Next: LongInt;
  end;
  Foreigns: TForeignList;
  ForeignCount: LongInt;
  IsCollecting: Boolean;
  AllocationCount: LongInt;

{ 134 is what a program ends with in Linux when it stops itself, as V8 does then. }
procedure OutOfMemory;
begin
  WriteLn(StdErr, 'JavaScript heap out of memory');
  Halt(134);
end;

{ --- blocks --- }

{ Memory for the heap, beginning at a multiple of 64 KB. Because of that, the block of any object is found by simply
  leaving out the lower 16 bits of its address. }
function MapBlocks(Size: PtrUInt): PByte;
begin
  { it is said there that it begins at such a multiple }
  Result := PlatformMapLow(Size);
  if Result = nil then
  begin
    CollectGarbage;
    Result := PlatformMapLow(Size);
    if Result = nil then
      OutOfMemory;
  end;
  Inc(HeapMapped, Size);
end;

{ All of the heap lies within 4 GB, so 16 bits are enough for the number of a block. }
function BlockNumber(P: Pointer): LongWord; inline;
begin
  {$ifdef V8_CAGE_BASE}
  Result := LongWord(PByte(P) - CageBase) shr kBlockBits;
  {$else}
  Result := LongWord(PtrUInt(P)) shr kBlockBits;
  {$endif}
end;

function BlockAt(Number: LongWord): PBlock; inline;
begin
  {$ifdef V8_CAGE_BASE}
  Result := PBlock(CageBase + PtrUInt(Number) shl kBlockBits);
  {$else}
  Result := PBlock(PtrUInt(Number) shl kBlockBits);
  {$endif}
end;

function BlockOf(P: Pointer): PBlock; inline;
begin
  Result := PBlock(PtrUInt(P) and not PtrUInt(kBlockMask));
end;

{ Asks the system for a megabyte at a time, and cuts it into 16 blocks. }
function NewBlock: PBlock;
var
  Chunk: PByte;
  I: LongInt;
begin
  if FreeBlocks = nil then
  begin
    Chunk := MapBlocks(kChunkSize);
    for I := kChunkSize div kBlockSize - 1 downto 0 do
    begin
      Result := PBlock(Chunk + I * kBlockSize);
      ChunkOf[BlockNumber(Result)] := BlockNumber(Chunk);
      Result.Next := FreeBlocks;
      FreeBlocks := Result;
    end;
  end;
  Result := FreeBlocks;
  FreeBlocks := Result.Next;
end;

{ Gives megabytes that are quite free back to the system. A page with large scripts leaves many of them behind, and on a
  small computer the rest of the browser needs them. Some are kept: half of what scripts may ask for until the next
  collection. Otherwise a script that makes much and drops it at once would have the same memory mapped again and
  again. }
procedure ReturnChunks;
const
  kBlocksOfChunk = kChunkSize div kBlockSize;
var
  Block: PBlock;
  Link: ^PBlock;
  Kept, Number: LongInt;
begin
  Kept := LongInt((HeapUsed div 2 + HeapStep) div (2 * kChunkSize));
  FillChar(FreeOfChunk, SizeOf(FreeOfChunk), 0);
  Block := FreeBlocks;
  while Block <> nil do
  begin
    Number := ChunkOf[BlockNumber(Block)];
    Inc(FreeOfChunk[Number]);
    { so many stay as they are: the count goes on from here and never is that of a whole chunk again }
    if (FreeOfChunk[Number] = kBlocksOfChunk) and (Kept > 0) then
    begin
      Dec(Kept);
      FreeOfChunk[Number] := kBlocksOfChunk + 1;
    end;
    Block := Block.Next;
  end;
  { First all of them leave the list, as the list goes through their own memory. }
  Link := @FreeBlocks;
  while Link^ <> nil do
    if FreeOfChunk[ChunkOf[BlockNumber(Link^)]] = kBlocksOfChunk then
      Link^ := Link^.Next
    else
      Link := @Link^.Next;
  for Number := 0 to High(FreeOfChunk) do
    if FreeOfChunk[Number] = kBlocksOfChunk then
    begin
      Dec(HeapMapped, kChunkSize);
      PlatformUnmap(BlockAt(Number), kChunkSize);
    end;
end;

{ The cells of a block are all of the same size and lie one behind the other. }
function CellAt(Block: PBlock; Index: LongInt): PFreeCell; inline;
begin
  Result := PFreeCell(PByte(Block) + kHeaderSize + PtrUInt(Index) * Block.CellSize);
end;

{ --- marks --- }

{ One bit for each address that an object could begin at. True if it was marked before. }
function TestAndMark(P: Pointer): Boolean; inline;
var
  Block: PBlock;
  Bit: LongWord;
begin
  Block := BlockOf(P);
  Bit := (LongWord(PtrUInt(P)) and kBlockMask) shr 3;
  Result := Block.Marks[Bit shr 3] and (1 shl (Bit and 7)) <> 0;
  Block.Marks[Bit shr 3] := Block.Marks[Bit shr 3] or (1 shl (Bit and 7));
end;

function HasMark(P: Pointer): Boolean; inline;
var
  Bit: LongWord;
begin
  Bit := (LongWord(PtrUInt(P)) and kBlockMask) shr 3;
  Result := BlockOf(P).Marks[Bit shr 3] and (1 shl (Bit and 7)) <> 0;
end;

{ A small number is not in the heap, and always there. }
function IsMarked(V: TTagged): Boolean;
begin
  Result := IsSmi(V) or HasMark(At(V));
end;

{ --- sweeping --- }

{ Cells are linked by the lower half of their address, as fields of objects are. }
function AddressOf(Cell: PFreeCell): LongWord; inline;
begin
  {$ifdef V8_CAGE_BASE}
  if Cell = nil then
    Exit(0);
  Result := LongWord(PByte(Cell) - CageBase);
  {$else}
  Result := LongWord(PtrUInt(Cell));
  {$endif}
end;

{  }
function Sweep(Block: PBlock; var List: TSizeClass): Boolean;
var
  Cell: PFreeCell;
  I: LongInt;
begin
  Result := False;
  Block.IsSwept := True;
  Cell := CellAt(Block, 0);
  for I := 0 to Block.Untouched - 1 do
  begin
    { This is also true of a cell that was free before. It gets into the list again, since the lists were emptied when
      the marks were set. }
    if not HasMark(Cell) then
    begin
      Cell.Zero := 0;
      Cell.Next := AddressOf(List.Free);
      List.Free := Cell;
      Result := True;
    end;
    Inc(PByte(Cell), Block.CellSize);
  end;
end;

{ Blocks are swept only when somebody needs a cell of their size, which spreads the work. Before the next collection all
  of them must have been. }
procedure SweepAll;
var
  I: LongInt;
begin
  for I := 0 to kClassCount - 1 do
    while Classes[I].NextToSweep <> nil do
    begin
      if not Classes[I].NextToSweep.IsSwept then
        Sweep(Classes[I].NextToSweep, Classes[I]);
      Classes[I].NextToSweep := Classes[I].NextToSweep.Next;
    end;
end;

{ --- allocation --- }

{ In this order: a block that was not swept yet, the untouched end of the current one, and then a new block. }
procedure Refill(Index: LongInt);
var
  List: ^TSizeClass;
  Block: PBlock;
begin
  List := @Classes[Index];
  while List.NextToSweep <> nil do
  begin
    Block := List.NextToSweep;
    List.NextToSweep := Block.Next;
    if not Block.IsSwept and Sweep(Block, List^) then
      Exit;
  end;
  if (List.Current <> nil) and (List.Current.Untouched < List.Current.CellCount) then
    Exit;
  Block := NewBlock;
  FillChar(Block^, SizeOf(TBlock), 0);
  Block.CellSize := kClassSizes[Index];
  Block.CellCount := (kBlockSize - kHeaderSize) div kClassSizes[Index];
  Block.SizeClass := Index;
  Block.IsSwept := True;
  Block.Next := List.Blocks;
  List.Blocks := Block;
  List.Current := Block;
  FirstBlock[BlockNumber(Block)] := BlockNumber(Block);
end;

{ What does not fit well into a block gets blocks of its own, and goes back to the system as soon as nobody uses it. }
function AllocateLarge(Size: PtrUInt): Pointer;
var
  Block: PBlock;
  All: PtrUInt;
  I: LongWord;
begin
  All := (Size + kHeaderSize + kBlockMask) and not PtrUInt(kBlockMask);
  if HeapUsed - ExternalUsed + All > HeapMaximum then
  begin
    CollectGarbage;
    if HeapUsed - ExternalUsed + All > HeapMaximum then
      OutOfMemory;
  end;
  Block := PBlock(MapBlocks(All));
  Block.CellSize := All;
  Block.CellCount := 0;
  Block.IsSwept := True;
  Block.Next := LargeBlocks;
  LargeBlocks := Block;
  { An address in the middle of it has to lead to its beginning as well. }
  for I := 0 to All shr kBlockBits - 1 do
    FirstBlock[BlockNumber(Block) + I] := BlockNumber(Block);
  Inc(HeapUsed, All);
  Result := PByte(Block) + kHeaderSize;
end;

{  }
function ClassOf(Size: PtrUInt): LongInt; inline;
begin
  if Size <= 1024 then
    Result := SmallClass[(Size + 7) shr 3]
  else
  begin
    { The first class that is larger than 1024 bytes. }
    Result := 27;
    while kClassSizes[Result] < Size do
      Inc(Result);
  end;
end;

{ Most objects are small, and for those a call would take longer than the work. Size is rounded up to 8 bytes, as cells
  are. }
procedure ClearCell(Cell: Pointer; Size: PtrUInt); inline;
var
  P: PInt64;
begin
  if Size > 64 then
  begin
    FillChar(Cell^, Size, 0);
    Exit;
  end;
  P := Cell;
  repeat
    P^ := 0;
    Inc(P);
  until PtrUInt(P) >= PtrUInt(Cell) + Size;
end;

{ Size is rounded up to one of 41, so that a cell that became free can be used by many others. Everything is zero at
  first, which is the Smi 0 in each field. }
function AllocateRaw(Map: TTagged; Size: PtrUInt): TTagged;
var
  Index: LongInt;
  List: ^TSizeClass;
  Cell: Pointer;
begin
  Inc(AllocationCount);
  { StressInterval is for tests: a collection after every few objects finds places that do not tell the collector what
    they use. }
  if (HeapUsed >= HeapLimit) or ((StressInterval <> 0) and (AllocationCount mod StressInterval = 0)) then
    CollectGarbage;
  if Size > kMaximumSmallSize then
    Cell := AllocateLarge(Size)
  else
  begin
    Index := ClassOf(Size);
    List := @Classes[Index];
    repeat
      if List.Free <> nil then
      begin
        Cell := List.Free;
        {$ifdef V8_CAGE_BASE}
        if List.Free.Next = 0 then
          List.Free := nil
        else
          List.Free := PFreeCell(CageBase + List.Free.Next);
        {$else}
        List.Free := PFreeCell(PtrUInt(List.Free.Next));
        {$endif}
        ClearCell(Cell, Size);
        Break;
      end;
      if (List.Current <> nil) and (List.Current.Untouched < List.Current.CellCount) then
      begin
        Cell := CellAt(List.Current, List.Current.Untouched);
        Inc(List.Current.Untouched);
        ClearCell(Cell, List.Current.CellSize);
        Break;
      end;
      Refill(Index);
    until False;
    Inc(HeapUsed, kClassSizes[Index]);
  end;
  PTagged(Cell)^ := Map;
  Result := TaggedOf(Cell);
  { Foreigns hold something that is not in this heap, and has to be freed when they go. }
  if (Size = SizeOf(TForeign)) and (Map <> 0) and (PMap(At(Map)).InstanceType = TInstanceType.FOREIGN) then
  begin
    if ForeignCount = Length(Foreigns) then
      SetLength(Foreigns, ForeignCount * 2 + 16);
    Foreigns[ForeignCount] := Result;
    Inc(ForeignCount);
  end;
end;

{ A buffer of 100 MB is a small object with much behind it, and is counted in full. }
procedure AdjustExternalMemory(Change: PtrInt);
begin
  Inc(HeapUsed, Change);
  Inc(ExternalUsed, Change);
end;

{ --- marking --- }

{ Objects still to be looked at are kept in a list and not on the stack, which a long chain of objects would overflow. }
procedure Push(V: TTagged); inline;
begin
  if PendingCount = PendingCapacity then
  begin
    PendingCapacity := PendingCapacity * 2 + 4096;
    ReallocMem(Pending, PendingCapacity * SizeOf(LongWord));
  end;
  Pending[PendingCount] := V;
  Inc(PendingCount);
end;

{ Objects have the lowest bit set, small numbers do not. Each object is put into the list once only. }
procedure Mark(V: TTagged); inline;
begin
  if (V and 1 <> 0) and not TestAndMark(At(V)) then
    Push(V);
end;

procedure MarkRange(First: PTagged; Count: PtrInt);
var
  Last: PTagged;
begin
  Last := First + Count;
  while First < Last do
  begin
    Mark(First^);
    Inc(First);
  end;
end;

function KeyBucket(V: TTagged; Mask: LongInt): LongInt; inline;
begin
  Result := (V shr 3 xor V shr 19) and Mask;
end;

{ Goes through the chain of all keys with this hash. }
procedure MarkDependents(V: TTagged);
var
  I: LongInt;
begin
  I := KeyHeads[KeyBucket(V, High(KeyHeads))];
  while I <> 0 do
  begin
    if KeyLinks[I - 1].Key = V then
      Mark(KeyLinks[I - 1].Value);
    I := KeyLinks[I - 1].Next;
  end;
end;

procedure MarkValue(V: TTagged);
begin
  Mark(V);
end;

{ Takes one object after the other from the list, and marks all that it refers to, until nothing is left. The map of an
  object says where its fields are.
  Most objects are not in the cache of the processor, and to wait for one from the memory takes as long as a hundred
  instructions. So what comes from the list first goes onto a short belt, Coming, and the processor is told that it will
  be needed. Looked at is the one that was put on the belt eight rounds ago, which has arrived by then. }
procedure MarkPending;
const
  kAhead = 8;
var
  Coming: array[0..kAhead - 1] of TTagged;
  { how many are on the belt, and where the next one goes, which is where the oldest one is }
  OnBelt, Next: LongInt;
  V, Newest: TTagged;
  P: PByte;
  Map: PMap;
begin
  { Blink's objects and those of V8 refer to each other. Blink goes on with its own list here, which can bring new ones
    for this one. }
  FillChar(Coming, SizeOf(Coming), 0);
  OnBelt := 0;
  Next := 0;
  while (PendingCount > 0) or (OnBelt > 0) or (Assigned(EmbedderHooks.MarkMore) and EmbedderHooks.MarkMore()) do
  begin
    { 0 is no object. With nothing left in the list the belt only runs empty }
    Newest := 0;
    if PendingCount > 0 then
    begin
      Dec(PendingCount);
      Newest := TTagged(Pending[PendingCount]);
      Prefetch(At(Newest)^);
      Inc(OnBelt);
    end;
    V := Coming[Next];
    Coming[Next] := Newest;
    Next := (Next + 1) and (kAhead - 1);
    if V = 0 then
      Continue;
    Dec(OnBelt);
    P := At(V);
    if FollowsKeys then
      MarkDependents(V);
    Mark(PTagged(P)^);
    Map := At(PTagged(P)^);
    case Map.Visitor of
      TVisitorKind.kFixed:
        MarkRange(PTagged(P + Map.TaggedStart), (Map.TaggedEnd - Map.TaggedStart) shr 2);
      TVisitorKind.kApiObject:
        begin
          MarkRange(PTagged(P + Map.TaggedStart), (Map.TaggedEnd - Map.TaggedStart) shr 2);
          if (PJSApiObject(P).Embedded <> 0) and Assigned(EmbedderHooks.MarkObject) then
            EmbedderHooks.MarkObject(PJSApiObject(P).Embedded);
        end;
      TVisitorKind.kArray:
        MarkRange(PTagged(P + kFixedArrayHeaderSize), PFixedArray(P).Length);
      { What a WeakRef points to is not marked. It is looked at again when all else is done. }
      TVisitorKind.kWeakCell:
        begin
          MarkRange(PTagged(P + Map.TaggedStart), (Map.TaggedEnd - Map.TaggedStart) shr 2);
          if WeakCellCount = Length(WeakCells) then
            SetLength(WeakCells, WeakCellCount * 2 + 16);
          WeakCells[WeakCellCount] := V;
          Inc(WeakCellCount);
        end;
      { Those of WeakMap, which need more thought: see MarkEphemerons. }
      TVisitorKind.kEphemeronTable:
        begin
          if EphemeronTableCount = Length(EphemeronTables) then
            SetLength(EphemeronTables, EphemeronTableCount * 2 + 16);
          EphemeronTables[EphemeronTableCount] := V;
          Inc(EphemeronTableCount);
        end;
    end;
  end;
end;

procedure MarkAll(V: TTagged);
begin
  Mark(V);
  MarkPending;
end;

{ The stack of Pascal holds numbers and addresses of all kinds, and nobody can tell which is which. So whatever looks
  like the address of an object is taken for one. At worst something lives longer than it had to. }
procedure MarkConservatively(Address: LongWord);
var
  Number: LongWord;
  Block: PBlock;
  Offset, Index: PtrInt;
  P: PByte;
begin
  Number := FirstBlock[Address shr kBlockBits];
  if Number = 0 then
    Exit;
  Block := BlockAt(Number);
  Offset := PtrInt(PtrUInt(Address) - PtrUInt(Number) shl kBlockBits) - kHeaderSize;
  if Offset < 0 then
    Exit;
  if Block.CellCount = 0 then
    P := PByte(Block) + kHeaderSize
  else
  begin
    Index := Offset div PtrInt(Block.CellSize);
    if Index >= Block.Untouched then
      Exit;
    P := PByte(CellAt(Block, Index));
  end;
  { A free cell has 0 where objects have their map. }
  if PLongWord(P)^ <> 0 then
    Mark(TaggedOf(P));
end;

{ Four bytes at a time, as the lower half of an address is all there is to find. }
procedure MarkStack(From: Pointer);
var
  P, Last: PLongWord;
begin
  P := PLongWord(PtrUInt(From) and not PtrUInt(3));
  Last := PLongWord(StackTop);
  while P < Last do
  begin
    MarkConservatively(P^);
    Inc(P);
  end;
end;

{  }
procedure MarkEphemerons;
const
  kMaxRounds = 8;
var
  I, J, Count, Table_, Bucket, Mask, Round: LongInt;
  Table: PFixedArray;
  HasNew: Boolean;

  { from Table_ on }
  procedure AddKeys;
  begin
    while Table_ < EphemeronTableCount do
    begin
      Table := FixedArray(EphemeronTables[Table_]);
      J := 3;
      while J < Table.Length do
      begin
        if Table.Items[J] and 1 <> 0 then
          if IsMarked(Table.Items[J]) then
            Mark(Table.Items[J + 1])
          else
          begin
            if Count = Length(KeyLinks) then
              SetLength(KeyLinks, Count * 2 + 1024);
            Bucket := KeyBucket(Table.Items[J], Mask);
            KeyLinks[Count].Key := Table.Items[J];
            KeyLinks[Count].Value := Table.Items[J + 1];
            KeyLinks[Count].Next := KeyHeads[Bucket];
            KeyHeads[Bucket] := Count + 1;
            Inc(Count);
          end;
        Inc(J, 2);
      end;
      Inc(Table_);
    end;
  end;

begin
  { The usual way is simple: go through all tables again and again until nothing new is found. }
  Round := 0;
  repeat
    Inc(Round);
    if Round > kMaxRounds then
    begin
      SetLength(KeyHeads, 1 shl 16);
      FillChar(KeyHeads[0], Length(KeyHeads) * SizeOf(LongInt), 0);
      Mask := High(KeyHeads);
      Table_ := 0;
      Count := 0;
      FollowsKeys := True;
      repeat
        AddKeys;
        MarkPending;
      until Table_ = EphemeronTableCount;
      FollowsKeys := False;
      KeyHeads := nil;
      KeyLinks := nil;
      Exit;
    end;
    HasNew := False;
    I := 0;
    while I < EphemeronTableCount do
    begin
      Table := FixedArray(EphemeronTables[I]);
      { three small numbers come first, then keys and values }
      J := 3;
      while J < Table.Length do
      begin
        if IsMarked(Table.Items[J]) and not IsMarked(Table.Items[J + 1]) then
        begin
          HasNew := True;
          Mark(Table.Items[J + 1]);
          MarkPending;
        end;
        Inc(J, 2);
      end;
      Inc(I);
    end;
  until not HasNew;
end;

{ Takes out entries whose key nobody uses any more. }
procedure ClearEphemerons;
var
  I, J: LongInt;
  Table: PFixedArray;
begin
  for I := 0 to EphemeronTableCount - 1 do
  begin
    Table := FixedArray(EphemeronTables[I]);
    J := 3;
    while J < Table.Length do
    begin
      if not IsMarked(Table.Items[J]) then
      begin
        { a small number other than 0 is a place that was used }
        Table.Items[J] := Smi(1);
        Table.Items[J + 1] := 0;
        { One entry less, and one place more that has been used. }
        Table.Items[0] := Smi(SmiValue(Table.Items[0]) - 1);
        Table.Items[1] := Smi(SmiValue(Table.Items[1]) + 1);
      end;
      Inc(J, 2);
    end;
  end;
end;

{ From now on deref() of a WeakRef gives undefined. }
procedure ClearWeakCells;
var
  I: LongInt;
  Cell: PWeakCell;
begin
  for I := 0 to WeakCellCount - 1 do
  begin
    Cell := At(WeakCells[I]);
    if not IsMarked(Cell.Target) then
      Cell.Target := 0;
    if not IsMarked(Cell.UnregisterToken) then
      Cell.UnregisterToken := 0;
  end;
end;

{ Frees what is behind those that nobody uses, and closes the gaps in the list. }
procedure FinalizeForeigns;
var
  I, Kept: LongInt;
  Foreign: PForeign;
begin
  Kept := 0;
  for I := 0 to ForeignCount - 1 do
    if IsMarked(TTagged(Foreigns[I])) then
    begin
      Foreigns[Kept] := Foreigns[I];
      Inc(Kept);
    end
    else
    begin
      Foreign := At(TTagged(Foreigns[I]));
      if (Foreign.Address <> nil) and Assigned(ForeignFinalizers[Foreign.Kind]) then
        ForeignFinalizers[Foreign.Kind](Foreign.Address, Foreign.Size);
    end;
  ForeignCount := Kept;
end;

{ The marks stay after a collection, as sweeping comes later. They are taken away only here, before the next one. }
procedure ClearMarks;
var
  I: LongInt;
  Block: PBlock;
begin
  for I := 0 to kClassCount - 1 do
  begin
    Block := Classes[I].Blocks;
    while Block <> nil do
    begin
      FillChar(Block.Marks, SizeOf(Block.Marks), 0);
      Block := Block.Next;
    end;
  end;
  Block := LargeBlocks;
  while Block <> nil do
  begin
    FillChar(Block.Marks, SizeOf(Block.Marks), 0);
    Block := Block.Next;
  end;
end;

{  }
procedure PrepareSweeping;
var
  Block, Next: PBlock;
  Link: ^PBlock;
  I, J: LongInt;
  Count: LongInt;
  K: LongWord;
begin
  { Link is the place that points to the block, be it the head of the list or the one before, so that taking one out is
    the same for both. }
  Link := @LargeBlocks;
  while Link^ <> nil do
  begin
    Block := Link^;
    if HasMark(PByte(Block) + kHeaderSize) then
    begin
      Inc(HeapUsed, Block.CellSize);
      Link := @Block.Next;
      Continue;
    end;
    Next := Block.Next;
    for K := 0 to Block.CellSize shr kBlockBits - 1 do
      FirstBlock[BlockNumber(Block) + K] := 0;
    Dec(HeapMapped, Block.CellSize);
    PlatformUnmap(Block, Block.CellSize);
    Link^ := Next;
  end;
  for I := 0 to kClassCount - 1 do
  begin
    Classes[I].Free := nil;
    Classes[I].Current := nil;
    Link := @Classes[I].Blocks;
    while Link^ <> nil do
    begin
      Block := Link^;
      Count := 0;
      for J := 0 to SizeOf(Block.Marks) div 4 - 1 do
        if PLongWord(@Block.Marks)[J] <> 0 then
          Inc(Count, PopCnt(PLongWord(@Block.Marks)[J]));
      { A block that is quite empty can be used for any other size. }
      if Count = 0 then
      begin
        Link^ := Block.Next;
        FirstBlock[BlockNumber(Block)] := 0;
        Block.Next := FreeBlocks;
        FreeBlocks := Block;
        Continue;
      end;
      Inc(HeapUsed, PtrUInt(Count) * Block.CellSize);
      Block.IsSwept := False;
      { one with room at its end can go on being filled. New objects have no marks, so that it must be swept before }
      if (Classes[I].Current = nil) and (Block.Untouched < Block.CellCount) then
      begin
        Classes[I].Current := Block;
        Sweep(Block, Classes[I]);
      end;
      Link := @Block.Next;
    end;
    Classes[I].NextToSweep := Classes[I].Blocks;
  end;
  ReturnChunks;
end;

{ Marks all that can be reached, and frees the rest. Nothing is ever moved. It happens in one go, while the script
  stands still. }
procedure CollectGarbage;
var
  Registers: jmp_buf;
  I: LongInt;
begin
  { Something that runs while collecting may ask for memory itself. }
  if IsCollecting then
    Exit;
  IsCollecting := True;
  Inc(CollectionCount);
  { cells that are free must say so, or something could take them for objects }
  SweepAll;
  ClearMarks;
  PendingCount := 0;
  EphemeronTableCount := 0;
  WeakCellCount := 0;
  for I := 0 to High(RootRanges) do
    MarkRange(RootRanges[I].First, RootRanges[I].Count);
  { The values of the interpreter's own stack, which are all known to be values. }
  if StackFirst <> nil then
    MarkRange(StackFirst, PTagged(StackTopAt^) - StackFirst);
  if Assigned(EmbedderHooks.MarkRoots) then
    EmbedderHooks.MarkRoots();
  { what registers have is on the stack then }
  setjmp(Registers);
  MarkStack(@Registers);
  MarkPending;
  MarkEphemerons;
  { Tables that hold something only as long as others use it, such as that of all strings that are names, take out what
    goes. }
  for I := 0 to High(WeakCallbacks) do
    WeakCallbacks[I]();
  ClearEphemerons;
  ClearWeakCells;
  FinalizeForeigns;
  HeapUsed := 0;
  PrepareSweeping;
  if HeapUsed > HeapMaximum then
    OutOfMemory;
  ExternalUsed := 0;
  for I := 0 to ForeignCount - 1 do
    Inc(ExternalUsed, PForeign(At(TTagged(Foreigns[I]))).Size);
  Inc(HeapUsed, ExternalUsed);
  { The more there is, the longer a collection takes, so the next one may come later. }
  HeapUsedBefore := HeapUsed;
  HeapLimit := HeapUsed + HeapUsed div 2 + HeapStep;
  if HeapLimit > HeapMaximum + ExternalUsed then
    HeapLimit := HeapMaximum + ExternalUsed;
  IsCollecting := False;
end;

{ --- roots --- }

{ Variables of Pascal that hold values of JavaScript for good. }
procedure RegisterRoots(First: PTagged; Count: LongInt);
begin
  SetLength(RootRanges, Length(RootRanges) + 1);
  RootRanges[High(RootRanges)].First := First;
  RootRanges[High(RootRanges)].Count := Count;
end;

{ The last one takes the place of the one that goes. }
procedure UnregisterRoots(First: PTagged);
var
  I: LongInt;
begin
  for I := High(RootRanges) downto 0 do
    if RootRanges[I].First = First then
    begin
      RootRanges[I] := RootRanges[High(RootRanges)];
      SetLength(RootRanges, High(RootRanges));
      Exit;
    end;
end;

procedure SetValueStack(First: PTagged; Top: PPointer);
begin
  StackFirst := First;
  StackTopAt := Top;
end;

procedure AddWeakCallback(Callback: TWeakCallback);
begin
  SetLength(WeakCallbacks, Length(WeakCallbacks) + 1);
  WeakCallbacks[High(WeakCallbacks)] := Callback;
end;

{ For each size up to 1 KB the class, so that nobody has to look for it. }
procedure SetUp;
var
  I, J: LongInt;
begin
  {$ifdef V8_CAGE_BASE}
  CageBase := PlatformLowBase;
  {$endif}
  J := 0;
  for I := 0 to High(SmallClass) do
  begin
    if I * 8 > kClassSizes[J] then
      Inc(J);
    SmallClass[I] := J;
  end;
  HeapLimit := HeapStep;
end;

initialization
  SetUp;
end.
