{ small_blocks_unittest - tests for base.allocator.small_blocks: a million random calls of all functions with the
  contents checked, threads that free each other's blocks, threads that end and are taken over, the limits of the
  sizes, and blocks that were there before UseSmallBlocks. Written for this port. Copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE. }
unit small_blocks_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, base.allocator.small_blocks, base.threading.worker_pool;

const
  { how many random calls the test of chance makes }
  kRounds = 1000000;
  { how many blocks the threads hold at the same time }
  kBlocks = 256;

type
  { a block that is held, with its size and what was written into it }
  THeld = record
    P: Pointer;
    Size: PtrUInt;
    Fill: Byte;
  end;

{ the manager that was there before UseSmallBlocks, caught in the initialization, which runs before the begin of
  the program. With it blocks are made that our manager did not give out. }
var
  OldMgr: TMemoryManager;

{ a simple generator of chance, so that the tests are the same every time }
var
  RandomState: QWord = 88172645463325252;

{$push}{$Q-}{$R-}
function NextRandom: QWord;
begin
  RandomState := RandomState xor (RandomState shl 13);
  RandomState := RandomState xor (RandomState shr 7);
  RandomState := RandomState xor (RandomState shl 17);
  Result := RandomState;
end;
{$pop}

{ writes a byte that says which block it is into every byte of a block, so that a mistake is seen }
procedure FillBlock(P: Pointer; Size: PtrUInt; Fill: Byte);
var
  I: PtrUInt;
begin
  for I := 0 to Size - 1 do
    PByte(P)[I] := Fill;
end;

{ is every byte of a block what was written into it? }
function CheckBlock(P: Pointer; Size: PtrUInt; Fill: Byte): Boolean;
var
  I: PtrUInt;
begin
  Result := True;
  for I := 0 to Size - 1 do
    if PByte(P)[I] <> Fill then Exit(False);
end;

{ a million random calls of GetMem, FreeMem, AllocMem, ReallocMem, MemSize and FreeMemSize, with the contents
  checked after every call }
procedure SmallBlocksTest_RandomCalls;
var
  Held: array[0..63] of THeld;
  I, Slot: LongInt;
  Size, OldSize, CheckSize: PtrUInt;
  P, NewP: Pointer;
  Fill: Byte;
  R: QWord;
begin
  for I := 0 to High(Held) do Held[I] := Default(THeld);
  for I := 1 to kRounds do
  begin
    R := NextRandom;
    Slot := R mod 64;
    R := R shr 8;
    if Held[Slot].P = nil then
    begin
      { ask for a block }
      Size := (R mod 600) + 1;
      R := R shr 16;
      case (R mod 4) of
        0: P := GetMem(Size);
        1: P := AllocMem(Size);
        2: P := TryGetMem(Size);
        else P := GetMem(Size);
      end;
      if P = nil then Continue;
      { AllocMem must give zeros }
      if (R mod 4) = 1 then
        if not CheckBlock(P, Size, 0) then
        begin
          ADD_FAILURE('AllocMem gave no zeros');
          Break;
        end;
      Fill := (R shr 8) and $FF;
      if Fill = 0 then Fill := 1;
      FillBlock(P, Size, Fill);
      Held[Slot].P := P;
      Held[Slot].Size := Size;
      Held[Slot].Fill := Fill;
    end
    else
    begin
      { give back or change a block }
      P := Held[Slot].P;
      Size := Held[Slot].Size;
      Fill := Held[Slot].Fill;
      if not CheckBlock(P, Size, Fill) then
      begin
        ADD_FAILURE('the contents of a block changed');
        Break;
      end;
      case (R mod 5) of
        0, 1:
          begin
            { give it back, with or without the size }
            if (R mod 2) = 0 then FreeMem(P)
            else FreeMem(P, Size);
            Held[Slot].P := nil;
          end;
        2:
          begin
            { make it larger or smaller }
            OldSize := Size;
            Size := (R shr 8) mod 600 + 1;
            NewP := P;
            ReallocMem(NewP, Size);
            if NewP = nil then
            begin
              ADD_FAILURE('ReallocMem gave nil');
              Break;
            end;
            { the first bytes, as many as fit into both, must be unchanged }
            if OldSize < Size then CheckSize := OldSize else CheckSize := Size;
            if not CheckBlock(NewP, CheckSize, Fill) then
            begin
              ADD_FAILURE('ReallocMem lost the contents');
              Break;
            end;
            Fill := (R shr 16) and $FF;
            if Fill = 0 then Fill := 1;
            FillBlock(NewP, Size, Fill);
            Held[Slot].P := NewP;
            Held[Slot].Size := Size;
            Held[Slot].Fill := Fill;
          end;
        3:
          begin
            { ask for its size }
            if MemSize(P) < Size then
            begin
              ADD_FAILURE('MemSize says less than was asked for');
              Break;
            end;
          end;
        else
          begin
            { write into it again }
            Fill := (R shr 8) and $FF;
            if Fill = 0 then Fill := 1;
            FillBlock(P, Size, Fill);
            Held[Slot].Fill := Fill;
          end;
      end;
    end;
  end;
  { give back what is still held }
  for I := 0 to High(Held) do
    if Held[I].P <> nil then
    begin
      if not CheckBlock(Held[I].P, Held[I].Size, Held[I].Fill) then
        ADD_FAILURE('the contents of a block changed at the end');
      FreeMem(Held[I].P);
      Held[I].P := nil;
    end;
  { every block must have been given back }
  for I := 0 to High(Held) do
    EXPECT_TRUE(Held[I].P = nil, 'all blocks given back');
end;

{ the limits: 0, 1, 16, 17, 512 and 513 bytes }
procedure SmallBlocksTest_Limits;
var
  Sizes: array[0..5] of PtrUInt = (0, 1, 16, 17, 512, 513);
  I: LongInt;
  P: Pointer;
  Size: PtrUInt;
begin
  for I := 0 to High(Sizes) do
  begin
    Size := Sizes[I];
    P := GetMem(Size);
    EXPECT_TRUE(P <> nil, 'GetMem(' + IntToStr(Size) + ')');
    if P <> nil then
    begin
      { every block must be aligned to 16 bytes }
      EXPECT_EQ(0, PtrUInt(P) mod 16, 'aligned to 16');
      { write into all of it, also at 0 bytes, which must not crash }
      if Size > 0 then FillBlock(P, Size, Byte(I + 1));
      if Size > 0 then
        EXPECT_TRUE(CheckBlock(P, Size, Byte(I + 1)), 'contents at ' + IntToStr(Size));
      { MemSize must say at least what was asked for }
      EXPECT_TRUE(MemSize(P) >= Size, 'MemSize at ' + IntToStr(Size));
      FreeMem(P);
    end;
    { the same with AllocMem, which must give zeros }
    P := AllocMem(Size);
    EXPECT_TRUE(P <> nil, 'AllocMem(' + IntToStr(Size) + ')');
    if P <> nil then
    begin
      if Size > 0 then
        EXPECT_TRUE(CheckBlock(P, Size, 0), 'zeros at ' + IntToStr(Size));
      FreeMem(P);
    end;
    { and with a size when giving back }
    P := GetMem(Size);
    if P <> nil then FreeMem(P, Size);
  end;
end;

{ ---- four threads that free each other's blocks ---- }

type
  { what the pieces hold: blocks that were made by one thread and are given back by another }
  TShared = record
    { the blocks, and who made them }
    Blocks: array[0..kBlocks - 1] of THeld;
    { how many mistakes were found }
    Wrong: LongInt;
  end;
  PShared = ^TShared;

procedure MakeBlocks(Data: Pointer; Index: LongInt);
var
  S: PShared;
  I: LongInt;
  Size: PtrUInt;
  P: Pointer;
begin
  S := Data;
  for I := 0 to kBlocks - 1 do
    if (I mod 4) = Index then
    begin
      Size := (I * 37 + Index * 11) mod 512 + 1;
      P := GetMem(Size);
      if P = nil then
      begin
        InterlockedIncrement(S^.Wrong);
        Continue;
      end;
      FillBlock(P, Size, Byte(I + 1));
      S^.Blocks[I].P := P;
      S^.Blocks[I].Size := Size;
      S^.Blocks[I].Fill := Byte(I + 1);
    end;
end;

{ every piece gives back the blocks that the next piece made }
procedure FreeOthers(Data: Pointer; Index: LongInt);
var
  S: PShared;
  I, Owner: LongInt;
  P: Pointer;
begin
  S := Data;
  Owner := (Index + 1) mod 4;
  for I := 0 to kBlocks - 1 do
    if (I mod 4) = Owner then
    begin
      P := S^.Blocks[I].P;
      if P = nil then Continue;
      if not CheckBlock(P, S^.Blocks[I].Size, S^.Blocks[I].Fill) then
      begin
        InterlockedIncrement(S^.Wrong);
        Continue;
      end;
      { give it back, sometimes with the size }
      if (I and 1) = 0 then FreeMem(P)
      else FreeMem(P, S^.Blocks[I].Size);
      S^.Blocks[I].P := nil;
    end;
end;

procedure SmallBlocksTest_FourThreads;
var
  S: PShared;
  Round, I: LongInt;
begin
  New(S);
  S^ := Default(TShared);
  for Round := 1 to 50 do
  begin
    ForAll(MakeBlocks, S, 4);
    ForAll(FreeOthers, S, 4);
    for I := 0 to kBlocks - 1 do
      if S^.Blocks[I].P <> nil then
        if not CheckBlock(S^.Blocks[I].P, S^.Blocks[I].Size, S^.Blocks[I].Fill) then
          InterlockedIncrement(S^.Wrong);
    for I := 0 to kBlocks - 1 do
      if S^.Blocks[I].P <> nil then
      begin
        FreeMem(S^.Blocks[I].P);
        S^.Blocks[I].P := nil;
      end;
  end;
  EXPECT_EQ(0, S^.Wrong);
  Dispose(S);
end;

{ ---- a thread that ends while its blocks are still in use ---- }

type
  TThreadEnd = record
    Blocks: array[0..63] of THeld;
    { blocks made by the thread that takes the record over }
    Second: array[0..63] of THeld;
    Wrong: LongInt;
  end;
  PThreadEnd = ^TThreadEnd;

{ runs on a worker thread: makes blocks and ends, without giving them back }
function MakeAndEnd(Data: Pointer): PtrInt;
var
  T: PThreadEnd;
  I: LongInt;
  Size: PtrUInt;
  P: Pointer;
begin
  T := Data;
  for I := 0 to High(T^.Blocks) do
  begin
    Size := (I * 53) mod 512 + 1;
    P := GetMem(Size);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    FillBlock(P, Size, Byte(I + 1));
    T^.Blocks[I].P := P;
    T^.Blocks[I].Size := Size;
    T^.Blocks[I].Fill := Byte(I + 1);
  end;
  Result := 0;
end;

{ runs on the second worker thread: takes the record over and makes the same blocks }
function TakeoverAndMake(Data: Pointer): PtrInt;
var
  T: PThreadEnd;
  I: LongInt;
  Size: PtrUInt;
  P: Pointer;
begin
  T := Data;
  for I := 0 to High(T^.Second) do
  begin
    Size := (I * 53) mod 512 + 1;
    P := GetMem(Size);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    FillBlock(P, Size, Byte(I + 1));
    T^.Second[I].P := P;
    T^.Second[I].Size := Size;
    T^.Second[I].Fill := Byte(I + 1);
  end;
  Result := 0;
end;

{ BeginThread sets IsMultiThread for good. Nothing else here runs beside the main thread, except while ForAll works,
  which sets it itself. At the end of the program SysUtils would ask for events that blaise.threads does not have. }
procedure NoMoreThreads;
begin
  IsMultiThread := False;
end;

procedure SmallBlocksTest_ThreadEnds;
var
  T: PThreadEnd;
  Handle: TThreadHandle;
  ID: TThreadID;
  I: LongInt;
begin
  New(T);
  T^ := Default(TThreadEnd);
  { a thread makes blocks and ends without giving them back }
  Handle := BeginThread(nil, 4 * 1024 * 1024, MakeAndEnd, T, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the first thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  { the main thread gives the blocks back; they go onto the list of the record }
  for I := 0 to High(T^.Blocks) do
    if T^.Blocks[I].P <> nil then
    begin
      if not CheckBlock(T^.Blocks[I].P, T^.Blocks[I].Size, T^.Blocks[I].Fill) then
        InterlockedIncrement(T^.Wrong);
      FreeMem(T^.Blocks[I].P);
      T^.Blocks[I].P := nil;
    end;
  { a second thread takes the record over and makes the same blocks }
  Handle := BeginThread(nil, 4 * 1024 * 1024, TakeoverAndMake, T, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the second thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  { their contents must be right }
  for I := 0 to High(T^.Second) do
    if T^.Second[I].P <> nil then
    begin
      if not CheckBlock(T^.Second[I].P, T^.Second[I].Size, T^.Second[I].Fill) then
        InterlockedIncrement(T^.Wrong);
      FreeMem(T^.Second[I].P);
    end;
  EXPECT_EQ(0, T^.Wrong);
  Dispose(T);
end;

{ ---- full pieces of a thread that has ended are taken over ---- }

type
  { what the takeover test holds: blocks of the ended thread and of the thread that takes over }
  TTakeover = record
    { blocks made by the thread that ends }
    First: array[0..499] of THeld;
    { blocks made by the thread that takes over }
    Second: array[0..499] of THeld;
    { the addresses that were given back and must come out again }
    FreedAddresses: array[0..499] of Pointer;
    FreedCount: LongInt;
    Wrong: LongInt;
  end;
  PTakeover = ^TTakeover;

{ the first thread: makes 500 blocks of 200 bytes, gives back the first half, and ends. The given-back blocks stay
  in the free list of its record. }
function FillAndEnd(Data: Pointer): PtrInt;
var
  T: PTakeover;
  I: LongInt;
  P: Pointer;
begin
  T := Data;
  { 500 blocks of 200 bytes: a piece of 64 KB holds 327 of them, so two pieces are filled }
  for I := 0 to High(T^.First) do
  begin
    P := GetMem(200);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    FillBlock(P, 200, Byte(I + 1));
    T^.First[I].P := P;
    T^.First[I].Size := 200;
    T^.First[I].Fill := Byte(I + 1);
  end;
  { give back the first half; they go on the own free list and stay in the record }
  for I := 0 to 249 do
    if T^.First[I].P <> nil then
    begin
      T^.FreedAddresses[T^.FreedCount] := T^.First[I].P;
      Inc(T^.FreedCount);
      FreeMem(T^.First[I].P);
      T^.First[I].P := nil;
    end;
  Result := 0;
end;

{ the second thread: takes the record over and makes the same blocks. It must get the addresses that were given
  back, from the free list and from the list of blocks given back by others. }
function TakeoverAndAllocate(Data: Pointer): PtrInt;
var
  T: PTakeover;
  I: LongInt;
  P: Pointer;
begin
  T := Data;
  for I := 0 to High(T^.Second) do
  begin
    P := GetMem(200);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    FillBlock(P, 200, Byte(I + 101));
    T^.Second[I].P := P;
    T^.Second[I].Size := 200;
    T^.Second[I].Fill := Byte(I + 101);
  end;
  Result := 0;
end;

{ is the block inside its piece, and does it not reach behind the piece? }
function InsidePiece(P: Pointer; Size: PtrUInt): Boolean;
var
  PieceBase: PtrUInt;
begin
  PieceBase := PtrUInt(P) and not PtrUInt($FFFF);
  Result := (PtrUInt(P) >= PieceBase + 32) and (PtrUInt(P) + Size <= PieceBase + 65536);
end;

procedure SmallBlocksTest_TakeoverOfFullPieces;
var
  T: PTakeover;
  Handle: TThreadHandle;
  ID: TThreadID;
  I, J: LongInt;
  Found: Boolean;
begin
  New(T);
  T^ := Default(TTakeover);
  { the first thread fills its pieces, gives back half, and ends }
  Handle := BeginThread(nil, 4 * 1024 * 1024, FillAndEnd, T, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the first thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  { the main thread gives back the other half; they go onto the list of the record, for the main thread has a
    record of its own and is not the owner }
  for I := 250 to 499 do
    if T^.First[I].P <> nil then
    begin
      T^.FreedAddresses[T^.FreedCount] := T^.First[I].P;
      Inc(T^.FreedCount);
      FreeMem(T^.First[I].P);
      T^.First[I].P := nil;
    end;
  { the second thread takes the record over and makes the same blocks }
  Handle := BeginThread(nil, 4 * 1024 * 1024, TakeoverAndAllocate, T, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the second thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  { it must have got the addresses that were given back }
  for I := 0 to T^.FreedCount - 1 do
  begin
    Found := False;
    for J := 0 to High(T^.Second) do
      if T^.Second[J].P = T^.FreedAddresses[I] then
      begin
        Found := True;
        Break;
      end;
    if not Found then InterlockedIncrement(T^.Wrong);
  end;
  { no block may lie outside of its piece }
  for I := 0 to High(T^.Second) do
    if T^.Second[I].P <> nil then
      if not InsidePiece(T^.Second[I].P, 208) then
        InterlockedIncrement(T^.Wrong);
  { no two blocks in use may overlap: within Second }
  for I := 0 to High(T^.Second) do
    if T^.Second[I].P <> nil then
      for J := I + 1 to High(T^.Second) do
        if T^.Second[J].P <> nil then
          if (PtrUInt(T^.Second[I].P) < PtrUInt(T^.Second[J].P) + 208) and
             (PtrUInt(T^.Second[J].P) < PtrUInt(T^.Second[I].P) + 208) then
            InterlockedIncrement(T^.Wrong);
  { the contents must stay }
  for I := 0 to High(T^.Second) do
    if T^.Second[I].P <> nil then
      if not CheckBlock(T^.Second[I].P, 200, Byte(I + 101)) then
        InterlockedIncrement(T^.Wrong);
  { give everything back }
  for I := 0 to High(T^.Second) do
    if T^.Second[I].P <> nil then FreeMem(T^.Second[I].P);
  EXPECT_EQ(0, T^.Wrong);
  Dispose(T);
end;

{ ---- a thread allocates and another frees: the number of pieces must not grow ---- }

type
  TExchange = record
    Blocks: array[0..4999] of THeld;
    Wrong: LongInt;
  end;
  PExchange = ^TExchange;

{ the main thread makes 5000 blocks }
procedure Make5000(Data: Pointer; Index: LongInt);
var
  E: PExchange;
  I: LongInt;
  Size: PtrUInt;
  P: Pointer;
begin
  E := Data;
  for I := 0 to High(E^.Blocks) do
  begin
    Size := (I * 31 + 7) mod 512 + 1;
    P := GetMem(Size);
    if P = nil then
    begin
      InterlockedIncrement(E^.Wrong);
      Continue;
    end;
    FillBlock(P, Size, Byte(I mod 251 + 1));
    E^.Blocks[I].P := P;
    E^.Blocks[I].Size := Size;
    E^.Blocks[I].Fill := Byte(I mod 251 + 1);
  end;
end;

{ the workers give the blocks back }
procedure Free5000(Data: Pointer; Index: LongInt);
var
  E: PExchange;
  I: LongInt;
  P: Pointer;
begin
  E := Data;
  for I := Index to High(E^.Blocks) do
    if (I mod 4) = Index then
    begin
      P := E^.Blocks[I].P;
      if P = nil then Continue;
      if not CheckBlock(P, E^.Blocks[I].Size, E^.Blocks[I].Fill) then
      begin
        InterlockedIncrement(E^.Wrong);
        Continue;
      end;
      FreeMem(P);
      E^.Blocks[I].P := nil;
    end;
end;

procedure SmallBlocksTest_PieceCountStable;
var
  E: PExchange;
  Round: LongInt;
  PiecesAfterFirst, PiecesNow: LongInt;
begin
  New(E);
  E^ := Default(TExchange);
  PiecesAfterFirst := -1;
  for Round := 1 to 200 do
  begin
    ForAll(Make5000, E, 1);
    ForAll(Free5000, E, 4);
    PiecesNow := SmallBlockPieces;
    if Round = 1 then
      PiecesAfterFirst := PiecesNow
    else
      { after the first rounds the number may not grow: the blocks that are given back must be used again }
      if PiecesNow > PiecesAfterFirst + 4 then
      begin
        ADD_FAILURE('the number of pieces grows: ' + IntToStr(PiecesAfterFirst) + ' -> ' + IntToStr(PiecesNow));
        Break;
      end;
  end;
  EXPECT_EQ(0, E^.Wrong);
  EXPECT_TRUE(PiecesAfterFirst >= 0, 'pieces were counted');
  Dispose(E);
end;

{ ---- 200 threads one after the other: the number of pieces stays small ---- }

type
  TManyThreads = record
    Wrong: LongInt;
  end;
  PManyThreads = ^TManyThreads;

function AllocateAndEnd(Data: Pointer): PtrInt;
var
  T: PManyThreads;
  I: LongInt;
  P: Pointer;
  Blocks: array[0..99] of Pointer;
begin
  T := Data;
  for I := 0 to High(Blocks) do
  begin
    P := GetMem((I * 17) mod 512 + 1);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    Blocks[I] := P;
  end;
  { give all of them back, so that the record goes away with full free lists and the next thread
    can take it over and use the blocks again }
  for I := 0 to High(Blocks) do
    FreeMem(Blocks[I]);
  Result := 0;
end;

procedure SmallBlocksTest_ManyThreads;
var
  T: PManyThreads;
  I: LongInt;
  Handle: TThreadHandle;
  ID: TThreadID;
  PiecesBefore, PiecesAfter: LongInt;
begin
  New(T);
  T^ := Default(TManyThreads);
  PiecesBefore := SmallBlockPieces;
  for I := 1 to 200 do
  begin
    Handle := BeginThread(nil, 4 * 1024 * 1024, AllocateAndEnd, T, 0, ID);
    if Handle = TThreadHandle(0) then
    begin
      ADD_FAILURE('thread ' + IntToStr(I) + ' did not start');
      Break;
    end;
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  PiecesAfter := SmallBlockPieces;
  EXPECT_EQ(0, T^.Wrong);
  { the records of the ended threads are taken over with their free lists full, so the number of
    pieces may not grow with the number of threads }
  { The first of them may have had to make a record of its own, if none was left by an earlier thread, and that gets a
    piece for each of the 32 sizes. All others must do with it. }
  EXPECT_TRUE(PiecesAfter <= PiecesBefore + 32,
    'pieces: ' + IntToStr(PiecesBefore) + ' -> ' + IntToStr(PiecesAfter));
  Dispose(T);
end;

{ ---- every function with blocks that were there before UseSmallBlocks ---- }

procedure SmallBlocksTest_OldManagerBlocks;
var
  I: LongInt;
  P, NewP: Pointer;
  Size: PtrUInt;
  Blocks: array[0..15] of Pointer;
  Sizes: array[0..15] of PtrUInt;
begin
  { make blocks with the old manager, which our manager did not give out }
  for I := 0 to High(Blocks) do
  begin
    Size := (I * 37) mod 512 + 1;
    Blocks[I] := OldMgr.GetMem(Size);
    Sizes[I] := Size;
    EXPECT_TRUE(Blocks[I] <> nil, 'old manager gave a block');
    if Blocks[I] <> nil then
      FillBlock(Blocks[I], Size, Byte(I + 1));
  end;
  { MemSize must ask the old manager }
  for I := 0 to High(Blocks) do
    if Blocks[I] <> nil then
      EXPECT_TRUE(MemSize(Blocks[I]) >= Sizes[I], 'MemSize of an old block');
  { FreeMem must give the block back to the old manager }
  for I := 0 to High(Blocks) do
    if Blocks[I] <> nil then
    begin
      if not CheckBlock(Blocks[I], Sizes[I], Byte(I + 1)) then
        ADD_FAILURE('contents of an old block changed');
      FreeMem(Blocks[I]);
      Blocks[I] := nil;
    end;
  { the same with FreeMemSize }
  for I := 0 to High(Blocks) do
  begin
    Size := (I * 41) mod 512 + 1;
    Blocks[I] := OldMgr.GetMem(Size);
    Sizes[I] := Size;
  end;
  for I := 0 to High(Blocks) do
    if Blocks[I] <> nil then
    begin
      FreeMem(Blocks[I], Sizes[I]);
      Blocks[I] := nil;
    end;
  { ReallocMem must move the block from the old manager to ours or the other way round }
  P := OldMgr.GetMem(100);
  EXPECT_TRUE(P <> nil, 'old block for ReallocMem');
  if P <> nil then
  begin
    FillBlock(P, 100, 77);
    NewP := P;
    ReallocMem(NewP, 300);
    EXPECT_TRUE(NewP <> nil, 'ReallocMem to a small block');
    if NewP <> nil then
    begin
      EXPECT_TRUE(CheckBlock(NewP, 100, 77), 'contents kept by ReallocMem');
      ReallocMem(NewP, 1000);
      EXPECT_TRUE(NewP <> nil, 'ReallocMem to a large block');
      if NewP <> nil then
      begin
        EXPECT_TRUE(CheckBlock(NewP, 100, 77), 'contents kept by ReallocMem to large');
        FreeMem(NewP);
      end;
    end;
  end;
  { AllocMem and TryGetMem with blocks of the old manager are not applicable: they make new blocks.
    But TryGetMem for a large size must ask the old manager and may not end the program. }
  P := TryGetMem(1000);
  EXPECT_TRUE(P <> nil, 'TryGetMem of a large block');
  if P <> nil then FreeMem(P);
end;

{ ---- CurrHeapUsed must be right ---- }

{ the difference of CurrHeapUsed from what it was before, as a signed number }
function UsedDelta(Before: PtrUInt): Int64;
begin
  Result := Int64(GetFPCHeapStatus.CurrHeapUsed) - Int64(Before);
end;

{ gives back all blocks that are not nil; runs on a thread of its own }
function FreeAllBlocksThread(Data: Pointer): PtrInt;
var
  P: ^Pointer;
  I: LongInt;
begin
  P := Data;
  for I := 0 to 9 do
    if P[I] <> nil then
    begin
      FreeMem(P[I]);
      P[I] := nil;
    end;
  Result := 0;
end;

procedure SmallBlocksTest_HeapStatusUsed;
var
  Before: PtrUInt;
  P: array[0..9] of Pointer;
  Sizes: array[0..9] of PtrUInt;
  I: LongInt;
  Sum: PtrUInt;
  NewP: Pointer;
  Handle: TThreadHandle;
  ID: TThreadID;
begin
  for I := 0 to High(P) do P[I] := nil;
  { blocks of several sizes: CurrHeapUsed must grow by exactly the sum of the block sizes }
  Before := GetFPCHeapStatus.CurrHeapUsed;
  Sum := 0;
  for I := 0 to High(P) do
  begin
    Sizes[I] := (I * 53 + 17) mod 512 + 1;
    P[I] := GetMem(Sizes[I]);
    EXPECT_TRUE(P[I] <> nil, 'block made');
    { the block size is the class size, not the asked size }
    Sum := Sum + ((Sizes[I] - 1) div 16 + 1) * 16;
  end;
  EXPECT_EQ(Int64(Sum), UsedDelta(Before), 'CurrHeapUsed grows by the block sizes');
  { giving them back must bring it back }
  for I := 0 to High(P) do
    if P[I] <> nil then FreeMem(P[I]);
  EXPECT_EQ(Int64(0), UsedDelta(Before), 'CurrHeapUsed back where it was');

  { the same when another thread gives the blocks back }
  Before := GetFPCHeapStatus.CurrHeapUsed;
  Sum := 0;
  for I := 0 to High(P) do
  begin
    Sizes[I] := (I * 31 + 7) mod 512 + 1;
    P[I] := GetMem(Sizes[I]);
    Sum := Sum + ((Sizes[I] - 1) div 16 + 1) * 16;
  end;
  EXPECT_EQ(Int64(Sum), UsedDelta(Before), 'grows before the other thread frees');
  { a thread of its own frees the blocks; it has no record yet and uses the global counter }
  Handle := BeginThread(nil, 4 * 1024 * 1024, FreeAllBlocksThread, @P, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the freeing thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  EXPECT_EQ(Int64(0), UsedDelta(Before), 'back after another thread freed');

  { ReallocMem from small to small }
  Before := GetFPCHeapStatus.CurrHeapUsed;
  P[0] := GetMem(100);
  { 100 bytes are in class 7 (112 bytes) }
  EXPECT_EQ(Int64(112), UsedDelta(Before), 'small block counted by class size');
  NewP := P[0];
  ReallocMem(NewP, 200);
  { 200 bytes are in class 13 (208 bytes); a new block is made and the old given back }
  EXPECT_EQ(Int64(208), UsedDelta(Before), 'small to larger class: new class size');
  ReallocMem(NewP, 50);
  { 50 fits into the same block of 208 bytes; the same pointer is returned and Used does not
    change, for the block is still as large as it was }
  EXPECT_EQ(Int64(208), UsedDelta(Before), 'smaller within the block: no change');
  FreeMem(NewP);
  EXPECT_EQ(Int64(0), UsedDelta(Before), 'back after freeing the realloc''d block');

  { ReallocMem from small to large and back. The large block is the old manager's; what it counts
    for there is not known here, so only the way back is checked exactly. }
  Before := GetFPCHeapStatus.CurrHeapUsed;
  P[0] := GetMem(100);
  EXPECT_EQ(Int64(112), UsedDelta(Before), 'small before going large');
  NewP := P[0];
  ReallocMem(NewP, 1000);
  { the small block is given back; the large one counts in the old manager, so CurrHeapUsed must
    have gone up by more than the small block was }
  EXPECT_TRUE(UsedDelta(Before) > 112, 'small to large: old manager counts the large block');
  ReallocMem(NewP, 100);
  EXPECT_EQ(Int64(112), UsedDelta(Before), 'large to small: small block counted again');
  FreeMem(NewP);
  EXPECT_EQ(Int64(0), UsedDelta(Before), 'back at the end');
end;

{ after a thread has ended, its record keeps its Used, and the sum is still right }
type
  TUsedThread = record
    { the addresses of the blocks that are still in use when the thread ends }
    Kept: array[0..9] of Pointer;
    KeptSizes: array[0..9] of PtrUInt;
    Sum: PtrUInt;
    Wrong: LongInt;
  end;
  PUsedThread = ^TUsedThread;

function MakeBlocksAndEnd(Data: Pointer): PtrInt;
var
  T: PUsedThread;
  I: LongInt;
  P: Pointer;
  Size: PtrUInt;
begin
  T := Data;
  T^.Sum := 0;
  for I := 0 to 19 do
  begin
    Size := (I * 41 + 13) mod 512 + 1;
    P := GetMem(Size);
    if P = nil then
    begin
      InterlockedIncrement(T^.Wrong);
      Continue;
    end;
    if (I and 1) = 0 then
    begin
      { give half back at once }
      FreeMem(P);
    end
    else
    begin
      { keep the other half; the main thread gives them back after the thread has ended }
      T^.Kept[I div 2] := P;
      T^.KeptSizes[I div 2] := ((Size - 1) div 16 + 1) * 16;
      T^.Sum := T^.Sum + ((Size - 1) div 16 + 1) * 16;
    end;
  end;
  Result := 0;
end;

function DoNothing(Parameter: Pointer): PtrInt;
begin
  Result := 0;
end;

procedure SmallBlocksTest_UsedAfterThreadEnds;
var
  T: PUsedThread;
  Handle: TThreadHandle;
  ID: TThreadID;
  I: LongInt;
  Before, AfterEnd: PtrUInt;
begin
  { What the system keeps from the first thread of a program for all later ones must not count. So one comes and goes
    first. }
  Handle := BeginThread(nil, 4 * 1024 * 1024, DoNothing, nil, 0, ID);
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  New(T);
  T^ := Default(TUsedThread);
  { Before is taken in the main thread before the thread is started, so that the stack of the
    thread, which the old manager counts and gives back, does not spoil the difference. }
  Before := GetFPCHeapStatus.CurrHeapUsed;
  Handle := BeginThread(nil, 4 * 1024 * 1024, MakeBlocksAndEnd, T, 0, ID);
  EXPECT_TRUE(Handle <> TThreadHandle(0), 'the thread started');
  if Handle <> TThreadHandle(0) then
  begin
    WaitForThreadTerminate(Handle, 0);
    CloseThread(Handle);
  end;
  NoMoreThreads;
  { the thread gave back half of its blocks and kept half. Its record went onto the list of those
    without a thread with its Used unchanged. The sum must show the kept half. }
  AfterEnd := GetFPCHeapStatus.CurrHeapUsed;
  EXPECT_EQ(Int64(T^.Sum), Int64(AfterEnd) - Int64(Before), 'the kept blocks are still counted');
  { the main thread gives the kept blocks back; its own record is debited, and the sum is right
    again, for the record of the ended thread still holds what it held }
  for I := 0 to High(T^.Kept) do
    if T^.Kept[I] <> nil then
      FreeMem(T^.Kept[I]);
  EXPECT_EQ(Int64(0), Int64(GetFPCHeapStatus.CurrHeapUsed) - Int64(Before),
    'back where it was after the main thread freed');
  EXPECT_EQ(0, T^.Wrong);
  Dispose(T);
end;

procedure RegisterTests;
begin
  TEST('SmallBlocksTest', 'RandomCalls', SmallBlocksTest_RandomCalls);
  TEST('SmallBlocksTest', 'Limits', SmallBlocksTest_Limits);
  TEST('SmallBlocksTest', 'FourThreads', SmallBlocksTest_FourThreads);
  TEST('SmallBlocksTest', 'ThreadEnds', SmallBlocksTest_ThreadEnds);
  TEST('SmallBlocksTest', 'TakeoverOfFullPieces', SmallBlocksTest_TakeoverOfFullPieces);
  TEST('SmallBlocksTest', 'PieceCountStable', SmallBlocksTest_PieceCountStable);
  TEST('SmallBlocksTest', 'ManyThreads', SmallBlocksTest_ManyThreads);
  TEST('SmallBlocksTest', 'OldManagerBlocks', SmallBlocksTest_OldManagerBlocks);
  TEST('SmallBlocksTest', 'HeapStatusUsed', SmallBlocksTest_HeapStatusUsed);
  TEST('SmallBlocksTest', 'UsedAfterThreadEnds', SmallBlocksTest_UsedAfterThreadEnds);
end;

initialization
  { the manager that was there before UseSmallBlocks is called in the begin of the program }
  GetMemoryManager(OldMgr);

end.
