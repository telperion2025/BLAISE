{ base.allocator.small_blocks - blocks of up to 512 bytes come from here, and all others from the manager that was
  there before. Written for this port. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Asking for and giving back memory takes about 4 % of the time in Free Pascal's manager, and more in what calls it.
  This unit answers both for small blocks without a lock and without a call, as long as the block belongs to the
  thread that asks.

  How it works:

  - There are 32 classes of sizes, in steps of 16 bytes, from 16 to 512. Every block is aligned to 16 bytes.
  - The blocks are cut from pieces of 64 KB that are aligned to 64 KB. A piece serves one class. The pieces come
    from larger portions of 256 KB to 4 MB that are asked of the old manager, so that it is called rarely.
  - Whose a block is, is found with a table over the upper bits of its address, not by reading in front of it.
    Blocks that were given out before UseSmallBlocks was called are not in the table and go back to the old manager.
  - What belongs to a thread lies in a record TOwner, not in threadvars. For each class it holds the free list, the
    beginning and the end of what was never given out in the current piece, and, behind 64 bytes of padding, the
    head of a list of blocks that other threads gave back. A TOwner comes from the old manager, is never freed and
    never moves. The only threadvar is a pointer to it, MyOwner, and each function reads it at most once.
  - The header of a piece holds the pointer to its TOwner, which never changes after the piece is made, its class
    and the size of its blocks. Pieces need no lists: a block that another thread gives back goes onto the list of
    the TOwner with InterlockedCompareExchangePointer, and the owner takes that whole list when its own free list is
    empty.
  - The quick way of GetMem reads MyOwner once and takes the first block of the free list. The quick way of FreeMem
    looks at the first place of the table, compares the owner of the piece with MyOwner and puts the block on the
    free list. Both are written out directly, without calls other than what the threadvar needs.
  - When a thread ends, its TOwner goes, as it is, onto a list of TOwners without a thread, under a lock, and
    MyOwner becomes nil. A thread that needs one takes it from there first. So all blocks and pieces go to the next
    thread, and blocks that are freed meanwhile go onto the owner's list as always.

  About the order of the writes between threads, for ARM:

  - No barrier is needed in the look at the table. A thread can only know the address of a block if the thread that
    got it has handed it over in an orderly way, and that was after the header of the piece and its place in the
    table were written. An address that is not ours finds no equal place at any time, so the look ends at the first
    empty place.
  - InterlockedCompareExchangePointer orders by itself on ARM: Free Pascal's rtl/aarch64 makes it with ldaxr and
    stlxr, or with casal where the processor has LSE, and tools/fpc.patch changes the plain ldxr, stxr and cas of
    the original sources to these, so that all the interlocked functions but the increments acquire and release,
    as on x86. What the one who gives back wrote into the block is there before the list points to it, and the
    owner sees it after it took the list. No further barrier is needed around it.
  - Where a piece is made, a barrier sees to it on ARM that the header is written before the place in the table is;
    it is one only for ARM, as AfterMark in base.threading.worker_pool.

  What is different from Free Pascal's own manager:
  - Blocks above 512 bytes go to the old manager, as do all blocks that were given out before UseSmallBlocks.
  - Pieces, portions and TOwners are never given back to the old manager; they stay until the program ends.
  - GetFPCHeapStatus says a CurrHeapUsed that is right: what the old manager says, minus what the portions count
    for there (asked of it by MemSize), plus the sum of Used over all records. Every record counts what its thread
    gave out and did not take back; a thread that frees a block of another thread subtracts from its own record, so
    one record may be negative and the sum is right. A thread that only frees and has no record uses a global
    counter instead, which is simpler than giving it a record. MaxHeapUsed stays what the old manager says; it
    counts whole portions, so it is too high, never too low. GetHeapStatus adjusts TotalAllocated and TotalFree
    in the same way as CurrHeapUsed.}
unit base.allocator.small_blocks;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

{ Sets a memory manager whose blocks of up to 512 bytes come from here. Called once, as the first thing of the
  program, before anything has asked for memory. }
procedure UseSmallBlocks;

{ how many pieces of 64 KB have been made; for the tests }
function SmallBlockPieces: LongInt;

implementation

const
  { the largest block that comes from here }
  kMaxSmall = 512;
  { blocks are aligned to this many bytes }
  kAlignment = 16;
  { how many classes of sizes there are }
  kClassCount = kMaxSmall div kAlignment;
  { pieces of 64 KB, aligned to 64 KB; the lower 16 bits of an address are its place within its piece }
  kPieceShift = 16;
  kPieceSize = 1 shl kPieceShift;
  kPieceMask = kPieceSize - 1;
  { Portions are asked of the old manager, and the pieces are cut from them. A new one is a quarter as large as all
    before it together, within these limits. So a small process, of which a browser has several, leaves little unused
    on a computer with little memory, and a large one still asks rarely. }
  kSmallestPortion = 256 * 1024;
  kLargestPortion = 4 * 1024 * 1024;
  { how many portions may be asked of the old manager at most. Nearly all of them have the largest size, 64 pieces, so
    this is almost 4 GB of small blocks, which no program of this kind needs. More comes from the old manager directly. }
  kMaxPortions = 1024;
  { the table over the upper bits of the address has 2^18 places; it is never full in a program of this kind }
  kTableBits = 18;
  kTableSize = 1 shl kTableBits;
  kTableMask = kTableSize - 1;
  { the header at the beginning of a piece takes 32 bytes, and the blocks begin behind it, aligned to 16 bytes }
  kHeaderSize = 32;

type
  POwner = ^TOwner;
  PPiece = ^TPiece;

  { What belongs to a thread. It comes from the old manager, is never freed and never moves, so that the pieces can
    point to it. When a thread ends, the record goes onto a list and the next thread takes it over with everything
    that is in it. }
  TOwner = record
    { for each class: the free blocks of the thread. Every block points to the next in its first bytes. Only the
      thread that owns this record touches these fields. }
    FreeLists: array[0..kClassCount - 1] of Pointer;
    { for each class: where in the current piece the next block begins that was never given out, and where the
      piece ends. Only the owner thread touches these fields. }
    PieceBegin: array[0..kClassCount - 1] of PByte;
    PieceEnd: array[0..kClassCount - 1] of PByte;
    { how many bytes this thread has given out and not taken back. Whoever gives out a small block adds its block
      size here; whoever takes one back subtracts it here, also if the block belongs to another thread. So one
      record may be negative, but the sum over all records is right. Only the owner thread writes this field. }
    Used: PtrInt;
    { 64 bytes of padding, so that the list below lies on other cache lines than the fields above, which the owner
      thread writes often. }
    PaddingBefore: array[0..63] of Byte;
    { for each class: the head of the list of blocks that other threads gave back. Changed only with
      InterlockedCompareExchangePointer. }
    GivenBack: array[0..kClassCount - 1] of Pointer;
    { 64 bytes of padding after it, so that the next field does not share a cache line with it. }
    PaddingAfter: array[0..63] of Byte;
    { the next record without a thread, in the list of them }
    NextFree: POwner;
    { the next record that was ever made, in the list of all; only ever added to, under OwnerLock }
    NextOfAll: POwner;
  end;

  { The header at the beginning of every piece. It lies at the aligned address of the piece, so that it is found by
    clearing the lower 16 bits of the address of a block. The owner never changes after the piece is made: when a
    thread ends and another takes over its TOwner, the pieces still point to the same record. }
  TPiece = record
    { the record of the thread that may take blocks from here without a lock }
    Owner: POwner;
    { the size of every block in this piece }
    BlockSize: PtrUInt;
    { which of the 32 classes this piece serves }
    SizeClass: LongInt;
    Padding: LongInt;
  end;

  { a large portion that was asked of the old manager and from which pieces are cut }
  TPortion = record
    { the aligned beginning of what may be used }
    Base: PByte;
    { how many bytes may be cut from it }
    Size: PtrUInt;
    { where the next piece begins }
    Next: PtrUInt;
  end;

threadvar
  { the record of this thread; nil if it has none yet or had one and ended. Every function reads it at most once. }
  MyOwner: POwner;

var
  { the manager that was there before UseSmallBlocks }
  OldManager: TMemoryManager;
  { whose a piece is, by the upper bits of its address. Places are only ever added, never taken away, so that
    reading needs no lock. }
  PieceTable: array[0..kTableSize - 1] of Pointer;
  { protects the adding of a place to the table }
  TableLock: TRTLCriticalSection;
  { the records of threads that have ended, waiting for a new thread }
  FreeOwners: POwner;
  { all records that were ever made, only ever added to; for the sum of Used }
  AllOwners: POwner;
  OwnerLock: TRTLCriticalSection;
  { the bytes that threads without a record have given back; for them the global counter is simpler than a record }
  GlobalUsed: Int64;
  { the portions that were asked of the old manager; a fixed array, so that making it larger needs no memory from
    the own manager, which would call itself }
  Portions: array[0..kMaxPortions - 1] of TPortion;
  PortionCount: LongInt;
  { the sizes of all portions together, which decide how large the next one is }
  PortionSpace: PtrUInt;
  { what all portions count for in the old manager }
  PortionBytes: Int64;
  PortionLock: TRTLCriticalSection;
  { how many pieces have been made; for SmallBlockPieces }
  PieceCount: LongInt;

{ ---- the table over the upper bits of the address ---- }

{ Is this piece one of ours? No barrier is needed here: a thread can only know the address of a block if the thread
  that got it has handed it over in an orderly way, and that was after the header of the piece and its place in the
  table were written. An address that is not ours finds no equal place at any time, so the look ends at the first
  empty place. The table is only read here, never changed, so no lock is needed either. }
function IsOurPiece(Base: Pointer): Boolean;
var
  Index: PtrUInt;
  Entry: Pointer;
begin
  {$push}{$Q-}{$R-}
  { the hash may run over; that is a part of it }
  Index := (PtrUInt(Base) shr kPieceShift) and kTableMask;
  {$pop}
  while True do
  begin
    Entry := PieceTable[Index];
    if Entry = nil then Exit(False);
    if Entry = Base then Exit(True);
    Index := (Index + 1) and kTableMask;
  end;
end;

{ Adds a piece to the table. On ARM a barrier sees to it that the header of the piece, which was written before,
  is seen before the place in the table is; on Intel the processor keeps the order of writes by itself. }
procedure AddToTable(Base: Pointer);
var
  Index: PtrUInt;
begin
  {$ifdef CPUAARCH64}
  WriteBarrier;
  {$endif}
  EnterCriticalSection(TableLock);
  {$push}{$Q-}{$R-}
  Index := (PtrUInt(Base) shr kPieceShift) and kTableMask;
  {$pop}
  while PieceTable[Index] <> nil do
    Index := (Index + 1) and kTableMask;
  PieceTable[Index] := Base;
  LeaveCriticalSection(TableLock);
end;

{ ---- portions and pieces ---- }

{ Cuts a new piece of 64 KB from the portions. Asks the old manager for a new portion if none has room. The lock
  protects the portions, which all threads take pieces from. The array of portions is fixed, so that no memory is
  asked here from the own manager: that would call this function again. }
function NewPieceBase: PByte;
var
  I: LongInt;
  Raw, Aligned: PByte;
  Space: PtrUInt;
begin
  EnterCriticalSection(PortionLock);
  Result := nil;
  for I := 0 to PortionCount - 1 do
    if Portions[I].Next + kPieceSize <= Portions[I].Size then
    begin
      Result := Portions[I].Base + Portions[I].Next;
      Portions[I].Next := Portions[I].Next + kPieceSize;
      LeaveCriticalSection(PortionLock);
      Exit;
    end;
  if PortionCount >= kMaxPortions then
  begin
    LeaveCriticalSection(PortionLock);
    Exit;
  end;
  { a quarter of what there is, in whole pieces }
  Space := (PortionSpace div 4) and not PtrUInt(kPieceMask);
  if Space < kSmallestPortion then
    Space := kSmallestPortion;
  if Space > kLargestPortion then
    Space := kLargestPortion;
  { no portion has room: ask the old manager for a new one, with 64 KB more, so that the beginning can be aligned.
    TryGetMem is asked when it is assigned, and GetMem only when there is no TryGetMem. }
  if Assigned(OldManager.TryGetMem) then
    Raw := OldManager.TryGetMem(Space + kPieceSize)
  else
    Raw := OldManager.GetMem(Space + kPieceSize);
  if Raw = nil then
  begin
    LeaveCriticalSection(PortionLock);
    Exit;
  end;
  Aligned := PByte((PtrUInt(Raw) + kPieceMask) and not PtrUInt(kPieceMask));
  { asked of the old manager, not guessed; added up here, so that nobody has to walk over the portions }
  InterlockedExchangeAdd64(PortionBytes, OldManager.MemSize(Raw));
  with Portions[PortionCount] do
  begin
    Base := Aligned;
    { after the alignment there are at least Space bytes }
    Size := Space;
    Next := kPieceSize;
  end;
  Inc(PortionCount);
  Inc(PortionSpace, Space);
  Result := Aligned;
  LeaveCriticalSection(PortionLock);
end;

{ ---- the records of the threads ---- }

{ Takes a record from the list of those without a thread, or makes a new one from the old manager. The lock
  protects the lists. A new record is zeroed by AllocMem of the old manager and stands in the list of all, so that
  the sum of Used can be made over it. }
function GetOwner: POwner;
begin
  EnterCriticalSection(OwnerLock);
  Result := FreeOwners;
  if Result <> nil then
    FreeOwners := Result^.NextFree
  else
  begin
    Result := OldManager.AllocMem(SizeOf(TOwner));
    if Result <> nil then
    begin
      Result^.NextFree := nil;
      { into the list of all, which is only ever added to }
      Result^.NextOfAll := AllOwners;
      { SumOfUsed walks the list without the lock, so on ARM the record must be seen as it is before the list
        leads to it }
      {$ifdef CPUAARCH64}
      WriteBarrier;
      {$endif}
      AllOwners := Result;
    end;
  end;
  LeaveCriticalSection(OwnerLock);
end;

{ ---- the functions of the memory manager ---- }

{ Puts a block onto the list of blocks that other threads gave back, in the record of its owner.
  InterlockedCompareExchangePointer orders by itself on ARM: Free Pascal's rtl/aarch64 makes it with ldaxr and
  stlxr, or with casal where the processor has LSE, and tools/fpc.patch changes the plain ldxr, stxr and cas of the
  original sources to these acquire and release forms. So what is written into the block here is seen before the
  list points to it, and the owner sees it after it took the list. }
procedure PushGivenBack(O: POwner; Kind: LongInt; Block: Pointer);
var
  OldHead: Pointer;
begin
  repeat
    OldHead := O^.GivenBack[Kind];
    PPointer(Block)^ := OldHead;
  until InterlockedCompareExchangePointer(O^.GivenBack[Kind], Block, OldHead) = OldHead;
end;

{ The slow way of GetMem and TryGetMem: everything but taking a block from the own free list. IsTry says that nil
  may be returned when there is no memory, instead of asking the old manager with GetMem, which ends the program. }
function SlowGetMem(Kind: LongInt; Size: PtrUInt; IsTry: Boolean): Pointer;
var
  O: POwner;
  Head: Pointer;
  BlockSize: PtrUInt;
  Base: PByte;
  Piece: PPiece;

  { what to do when no piece can be made }
  function LastResort: Pointer;
  begin
    if IsTry then
    begin
      if Assigned(OldManager.TryGetMem) then
        Result := OldManager.TryGetMem(Size)
      else
        Result := nil;
    end
    else
      Result := OldManager.GetMem(Size);
  end;

begin
  O := MyOwner;
  if O = nil then
  begin
    O := GetOwner;
    if O = nil then Exit(LastResort);
    MyOwner := O;
  end;
  BlockSize := PtrUInt(Kind + 1) * kAlignment;
  { the record may hold free blocks, also from a thread that had it before and ended; they come first }
  if O^.FreeLists[Kind] <> nil then
  begin
    Result := O^.FreeLists[Kind];
    O^.FreeLists[Kind] := PPointer(Result)^;
    O^.Used := O^.Used + PtrInt(BlockSize);
    Exit;
  end;
  { take the whole list of blocks that other threads gave back. Looked at first whether it is nil, and only then
    the interlocked instruction: it is the more expensive way. }
  if O^.GivenBack[Kind] <> nil then
  begin
    repeat
      Head := O^.GivenBack[Kind];
    until InterlockedCompareExchangePointer(O^.GivenBack[Kind], nil, Head) = Head;
    if Head <> nil then
    begin
      { the whole list becomes the free list, and its first block is given out }
      Result := Head;
      O^.FreeLists[Kind] := PPointer(Head)^;
      O^.Used := O^.Used + PtrInt(BlockSize);
      Exit;
    end;
  end;
  { cut a block from the current piece, if there is room }
  if (O^.PieceBegin[Kind] <> nil) and
     (PtrUInt(O^.PieceBegin[Kind]) + BlockSize <= PtrUInt(O^.PieceEnd[Kind])) then
  begin
    Result := O^.PieceBegin[Kind];
    O^.PieceBegin[Kind] := O^.PieceBegin[Kind] + BlockSize;
    O^.Used := O^.Used + PtrInt(BlockSize);
    Exit;
  end;
  { no room: make a new piece }
  Base := NewPieceBase;
  if Base = nil then Exit(LastResort);
  Piece := PPiece(Base);
  Piece^.Owner := O;
  Piece^.BlockSize := BlockSize;
  Piece^.SizeClass := Kind;
  Piece^.Padding := 0;
  AddToTable(Base);
  InterlockedIncrement(PieceCount);
  O^.PieceBegin[Kind] := Base + kHeaderSize;
  O^.PieceEnd[Kind] := Base + kPieceSize;
  Result := O^.PieceBegin[Kind];
  O^.PieceBegin[Kind] := O^.PieceBegin[Kind] + BlockSize;
  O^.Used := O^.Used + PtrInt(BlockSize);
end;

function SmallGetMem(Size: PtrUInt): Pointer;
var
  O: POwner;
  Next: PByte;
  Kind: LongInt;
begin
  if Size > kMaxSmall then Exit(OldManager.GetMem(Size));
  if Size = 0 then Size := 1;
  O := MyOwner;
  {$push}{$Q-}{$R-}
  Kind := (Size - 1) div kAlignment;
  {$pop}
  { the quick way: a free block of the own thread. No lock and no call. }
  if (O <> nil) and (O^.FreeLists[Kind] <> nil) then
  begin
    Result := O^.FreeLists[Kind];
    Next := PPointer(Result)^;
    O^.FreeLists[Kind] := Next;
    { The next block of this size is asked for soon, and its first word leads to the one after it. Free blocks lie all
      over the memory, so the processor is told now to fetch it: waiting for it then was 5 % of the time of Speedometer.
      The processor ignores this for nil. }
    Prefetch(Next^);
    O^.Used := O^.Used + PtrInt(PtrUInt(Kind + 1) * kAlignment);
    Exit;
  end;
  Result := SlowGetMem(Kind, Size, False);
end;

function SmallTryGetMem(Size: PtrUInt): Pointer;
var
  O: POwner;
  Kind: LongInt;
begin
  if Size > kMaxSmall then
  begin
    { GetMem of the old manager ends the program when there is no memory; TryGetMem may not }
    if Assigned(OldManager.TryGetMem) then
      Exit(OldManager.TryGetMem(Size))
    else
      Exit(nil);
  end;
  if Size = 0 then Size := 1;
  O := MyOwner;
  {$push}{$Q-}{$R-}
  Kind := (Size - 1) div kAlignment;
  {$pop}
  if (O <> nil) and (O^.FreeLists[Kind] <> nil) then
  begin
    Result := O^.FreeLists[Kind];
    O^.FreeLists[Kind] := PPointer(Result)^;
    O^.Used := O^.Used + PtrInt(PtrUInt(Kind + 1) * kAlignment);
    Exit;
  end;
  Result := SlowGetMem(Kind, Size, True);
end;

{ Subtracts the block size from the Used of the record of the thread that takes the block back, also if the block
  belongs to another thread. A thread that only frees and has no record uses the global counter instead; that is
  simpler than giving it a record, and the sum over all records and the counter is right either way. }
procedure SubtractUsed(O: POwner; BlockSize: PtrUInt);
begin
  if O <> nil then
    O^.Used := O^.Used - PtrInt(BlockSize)
  else
    InterlockedExchangeAdd64(GlobalUsed, -Int64(BlockSize));
end;

function SmallFreeMem(P: Pointer): PtrUInt;
var
  O: POwner;
  PieceBase: Pointer;
  Index: PtrUInt;
  Piece: PPiece;
  Kind: LongInt;
begin
  if P = nil then Exit(0);
  O := MyOwner;
  { the piece stands at the aligned address, which the lower 16 bits cleared give }
  PieceBase := Pointer(PtrUInt(P) and not PtrUInt(kPieceMask));
  {$push}{$Q-}{$R-}
  Index := (PtrUInt(PieceBase) shr kPieceShift) and kTableMask;
  {$pop}
  { the quick way: the first place of the table. No barrier is needed here, for the same reason as in IsOurPiece:
    the address was handed over in an orderly way, after the header and the place in the table were written. }
  if PieceTable[Index] = PieceBase then
  begin
    Piece := PPiece(PieceBase);
    Kind := Piece^.SizeClass;
    if (O <> nil) and (Piece^.Owner = O) then
    begin
      { the piece of the own thread: the block goes on the own free list, without a lock and without a call }
      PPointer(P)^ := O^.FreeLists[Kind];
      O^.FreeLists[Kind] := P;
      O^.Used := O^.Used - PtrInt(Piece^.BlockSize);
      Exit(Piece^.BlockSize);
    end;
    { another thread's piece, or no record of the own: onto the list of the owner. A thread that only frees needs
      no record of its own. }
    PushGivenBack(Piece^.Owner, Kind, P);
    SubtractUsed(O, Piece^.BlockSize);
    Exit(Piece^.BlockSize);
  end;
  { not at the first place: the whole look in the table }
  if not IsOurPiece(PieceBase) then Exit(OldManager.FreeMem(P));
  Piece := PPiece(PieceBase);
  Kind := Piece^.SizeClass;
  PushGivenBack(Piece^.Owner, Kind, P);
  SubtractUsed(O, Piece^.BlockSize);
  Result := Piece^.BlockSize;
end;

function SmallFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
var
  O: POwner;
  PieceBase: Pointer;
  Index: PtrUInt;
  Piece: PPiece;
  Kind: LongInt;
begin
  if P = nil then Exit(0);
  if Size > kMaxSmall then Exit(OldManager.FreeMemSize(P, Size));
  O := MyOwner;
  PieceBase := Pointer(PtrUInt(P) and not PtrUInt(kPieceMask));
  {$push}{$Q-}{$R-}
  Index := (PtrUInt(PieceBase) shr kPieceShift) and kTableMask;
  {$pop}
  if PieceTable[Index] = PieceBase then
  begin
    Piece := PPiece(PieceBase);
    Kind := Piece^.SizeClass;
    if (O <> nil) and (Piece^.Owner = O) then
    begin
      PPointer(P)^ := O^.FreeLists[Kind];
      O^.FreeLists[Kind] := P;
      O^.Used := O^.Used - PtrInt(Piece^.BlockSize);
      Exit(Piece^.BlockSize);
    end;
    PushGivenBack(Piece^.Owner, Kind, P);
    SubtractUsed(O, Piece^.BlockSize);
    Exit(Piece^.BlockSize);
  end;
  if not IsOurPiece(PieceBase) then Exit(OldManager.FreeMemSize(P, Size));
  Piece := PPiece(PieceBase);
  Kind := Piece^.SizeClass;
  PushGivenBack(Piece^.Owner, Kind, P);
  SubtractUsed(O, Piece^.BlockSize);
  Result := Piece^.BlockSize;
end;

function SmallAllocMem(Size: PtrUInt): Pointer;
begin
  if Size > kMaxSmall then Exit(OldManager.AllocMem(Size));
  Result := SmallGetMem(Size);
  if Result <> nil then
    FillChar(Result^, Size, 0);
end;

function SmallMemSize(P: Pointer): PtrUInt;
var
  PieceBase: Pointer;
begin
  if P = nil then Exit(0);
  PieceBase := Pointer(PtrUInt(P) and not PtrUInt(kPieceMask));
  if not IsOurPiece(PieceBase) then Exit(OldManager.MemSize(P));
  Result := PPiece(PieceBase)^.BlockSize;
end;

function SmallReallocMem(var P: Pointer; Size: PtrUInt): Pointer;
var
  PieceBase: Pointer;
  Piece: PPiece;
  OldSize: PtrUInt;
  NewP: Pointer;
begin
  if P = nil then
  begin
    Result := SmallGetMem(Size);
    P := Result;
    Exit;
  end;
  if Size = 0 then
  begin
    SmallFreeMem(P);
    P := nil;
    Result := nil;
    Exit;
  end;
  PieceBase := Pointer(PtrUInt(P) and not PtrUInt(kPieceMask));
  if not IsOurPiece(PieceBase) then
  begin
    { the old block is the old manager's }
    if Size > kMaxSmall then
    begin
      Result := OldManager.ReAllocMem(P, Size);
      Exit;
    end;
    OldSize := OldManager.MemSize(P);
    NewP := SmallGetMem(Size);
    if NewP = nil then Exit(nil);
    if OldSize < Size then Move(P^, NewP^, OldSize) else Move(P^, NewP^, Size);
    OldManager.FreeMem(P);
    P := NewP;
    Result := NewP;
    Exit;
  end;
  Piece := PPiece(PieceBase);
  OldSize := Piece^.BlockSize;
  if Size <= OldSize then Exit(P);
  if Size <= kMaxSmall then
  begin
    NewP := SmallGetMem(Size);
    if NewP = nil then Exit(nil);
    Move(P^, NewP^, OldSize);
    SmallFreeMem(P);
    P := NewP;
    Result := NewP;
    Exit;
  end;
  NewP := OldManager.GetMem(Size);
  if NewP = nil then Exit(nil);
  Move(P^, NewP^, OldSize);
  SmallFreeMem(P);
  P := NewP;
  Result := NewP;
end;

{ ---- the hooks for threads ---- }

{ A new thread begins with MyOwner = nil, as every threadvar is zero at the start. What the old manager wants for
  its threads, it gets. }
procedure SmallInitThread;
begin
  if Assigned(OldManager.InitThread) then
    OldManager.InitThread();
end;

{ A thread ends. Its record goes, as it is, onto the list of those without a thread, under a lock, and MyOwner
  becomes nil. The free lists, the pieces and the blocks that others gave back stay in the record, so that the next
  thread that takes it finds everything and can take over the pieces, also while their blocks are still in use:
  whoever gives such a block back puts it on the list of the record, as always. What the old manager wants for its
  threads, it gets. }
procedure SmallDoneThread;
var
  O: POwner;
begin
  O := MyOwner;
  if O <> nil then
  begin
    MyOwner := nil;
    EnterCriticalSection(OwnerLock);
    O^.NextFree := FreeOwners;
    FreeOwners := O;
    LeaveCriticalSection(OwnerLock);
  end;
  if Assigned(OldManager.DoneThread) then
    OldManager.DoneThread();
end;

procedure SmallRelocateHeap;
begin
  if Assigned(OldManager.RelocateHeap) then
    OldManager.RelocateHeap();
end;

{ The sum of Used over all records and the global counter. No lock is needed: the list of all records is only ever
  added to, and a record is never freed, so the walk is safe. The value may be a moment old: a block given out or
  taken back while the sum is made is counted or not, and that does no harm, for the number only decides when old
  layouts and garbage are collected, and a little too early or too late changes nothing that a page shows. }
function SumOfUsed: Int64;
var
  O: POwner;
begin
  Result := GlobalUsed;
  O := AllOwners;
  while O <> nil do
  begin
    Result := Result + O^.Used;
    O := O^.NextOfAll;
  end;
end;

function SmallGetFPCHeapStatus: TFPCHeapStatus;
var
  Used: Int64;
  Adjusted: Int64;
begin
  Result := OldManager.GetFPCHeapStatus();
  Used := SumOfUsed;
  { the old manager counts a whole portion as used from the moment it is made; here only what is truly given out
    counts. Never below 0. }
  Adjusted := Int64(Result.CurrHeapUsed) - PortionBytes + Used;
  if Adjusted < 0 then Adjusted := 0;
  Result.CurrHeapUsed := PtrUInt(Adjusted);
  { MaxHeapUsed stays what the old manager says. It counts whole portions, so it is too high, never too low. }
  { so that it fits CurrHeapSize }
  if Result.CurrHeapUsed <= Result.CurrHeapSize then
    Result.CurrHeapFree := Result.CurrHeapSize - Result.CurrHeapUsed
  else
    Result.CurrHeapFree := 0;
end;

function SmallGetHeapStatus: THeapStatus;
var
  Used: Int64;
  Delta: Int64;
begin
  Result := OldManager.GetHeapStatus();
  Used := SumOfUsed;
  Delta := Used - PortionBytes;
  { TotalAllocated likewise: only what is truly given out counts, never below 0. }
  if Int64(Result.TotalAllocated) + Delta > 0 then
    Result.TotalAllocated := Cardinal(Int64(Result.TotalAllocated) + Delta)
  else
    Result.TotalAllocated := 0;
  if Int64(Result.TotalFree) - Delta > 0 then
    Result.TotalFree := Cardinal(Int64(Result.TotalFree) - Delta)
  else
    Result.TotalFree := 0;
end;

function SmallBlockPieces: LongInt;
begin
  Result := PieceCount;
end;

{ ---- setting the manager ---- }

procedure UseSmallBlocks;
var
  M: TMemoryManager;
begin
  GetMemoryManager(OldManager);
  InitCriticalSection(TableLock);
  InitCriticalSection(OwnerLock);
  InitCriticalSection(PortionLock);
  M := OldManager;
  M.NeedLock := False;
  M.GetMem := @SmallGetMem;
  M.FreeMem := @SmallFreeMem;
  M.FreeMemSize := @SmallFreeMemSize;
  M.AllocMem := @SmallAllocMem;
  M.ReAllocMem := @SmallReallocMem;
  M.MemSize := @SmallMemSize;
  M.InitThread := @SmallInitThread;
  M.DoneThread := @SmallDoneThread;
  M.RelocateHeap := @SmallRelocateHeap;
  M.GetHeapStatus := @SmallGetHeapStatus;
  M.GetFPCHeapStatus := @SmallGetFPCHeapStatus;
  M.TryGetMem := @SmallTryGetMem;
  SetMemoryManager(M);
end;

end.
