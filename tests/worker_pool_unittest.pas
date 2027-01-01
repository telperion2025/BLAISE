{ worker_pool_unittest - is each piece of work done exactly once, and are texts, arrays and the heap safe while several
  cores use them? Written for this port. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit worker_pool_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, base.threading.worker_pool;

const
  kPieces = 1000;

type
  TCounts = array[0..kPieces - 1] of LongInt;
  PCounts = ^TCounts;

procedure CountPiece(Data: Pointer; Index: LongInt);
begin
  InterlockedIncrement(PCounts(Data)^[Index]);
end;

procedure WorkerPoolTest_EachOnce;
var
  Counts: TCounts;
  Round, I, Wrong: LongInt;
begin
  Counts := Default(TCounts);
  { also fewer pieces than there are cores, and none }
  for Round := 0 to 199 do ForAll(CountPiece, @Counts, Round);
  Wrong := 0;
  for I := 0 to kPieces - 1 do
    { piece I is there in all rounds with more than I pieces }
    if Counts[I] <> 199 - I then
      if (I < 199) or (Counts[I] <> 0) then Inc(Wrong);
  EXPECT_EQ(0, Wrong);
  EXPECT_FALSE(IsMultiThread, 'the others sleep');
  EXPECT_FALSE(IsInPiece);
end;

type
  TShared = record
    { all pieces hold on to this one text }
    Text: RawByteString;
    Results: array[0..kPieces - 1] of RawByteString;
    Arrays: array[0..kPieces - 1] of array of LongInt;
  end;
  PShared = ^TShared;

{ much memory taken and given back, of many sizes, and references to one text from all cores }
procedure MakeTexts(Data: Pointer; Index: LongInt);
var
  S: PShared;
  Same: RawByteString;
  List: array of RawByteString;
  I: LongInt;
begin
  S := Data;
  SetLength(List, 50);
  for I := 0 to High(List) do
  begin
    Same := S.Text;
    List[I] := Same + RawByteString(StringOfChar(AnsiChar(65 + Index mod 26), I * 7 mod 300));
    if I > 3 then List[I - 3] := '';
  end;
  S.Results[Index] := List[10] + List[High(List)];
  SetLength(S.Arrays[Index], Index);
  if Index > 0 then S.Arrays[Index][Index - 1] := Index;
end;

procedure WorkerPoolTest_TextsAndMemory;
var
  S: PShared;
  Round, I, Wrong: LongInt;
  Expected: RawByteString;
begin
  New(S);
  S.Text := 'shared by all ';
  UniqueString(S.Text);
  Wrong := 0;
  for Round := 1 to 5 do
  begin
    ForAll(MakeTexts, S, kPieces);
    for I := 0 to kPieces - 1 do
    begin
      { List[10] is empty again by then }
      Expected := S.Text + RawByteString(StringOfChar(AnsiChar(65 + I mod 26), 49 * 7 mod 300));
      if S.Results[I] <> Expected then Inc(Wrong);
      if (Length(S.Arrays[I]) <> I) or (I > 0) and (S.Arrays[I][I - 1] <> I) then Inc(Wrong);
    end;
  end;
  EXPECT_EQ(0, Wrong);
  { this one still has one owner, or it would be copied }
  EXPECT_EQ(1, StringRefCount(S.Text));
  Dispose(S);
end;

var
  Lock: TRTLCriticalSection;
  Sum: Int64;

{ without the lock some of the additions would be lost }
procedure AddWithLock(Data: Pointer; Index: LongInt);
var
  I: LongInt;
begin
  for I := 1 to 200 do
  begin
    EnterCriticalSection(Lock);
    { one thread may take it twice }
    EnterCriticalSection(Lock);
    Sum := Sum + 1;
    LeaveCriticalSection(Lock);
    LeaveCriticalSection(Lock);
  end;
end;

{ Where a processor may change the order of what it reads and writes, as on ARM, a lock that does not see to that loses
  an addition only now and then. So there are many. }
procedure WorkerPoolTest_Lock;
const
  kRounds = 10;
var
  Round: LongInt;
begin
  InitCriticalSection(Lock);
  Sum := 0;
  for Round := 1 to kRounds do ForAll(AddWithLock, nil, kPieces);
  EXPECT_EQ(Int64(200 * kPieces) * kRounds, Sum);
  DoneCriticalSection(Lock);
end;

{ a mistake in a calculation does not end the program there either }
procedure DivideByZero(Data: Pointer; Index: LongInt);
var
  Zero: Double;
begin
  Zero := Index * 0.0;
  PDouble(Data)[Index] := 1 / Zero;
end;

procedure WorkerPoolTest_Infinity;
var
  Results: array[0..99] of Double;
  I, Wrong: LongInt;
begin
  ForAll(DivideByZero, @Results, Length(Results));
  Wrong := 0;
  for I := 0 to High(Results) do
    if not (Results[I] > 1e300) then Inc(Wrong);
  EXPECT_EQ(0, Wrong);
end;

procedure RegisterTests;
begin
  TEST('WorkerPoolTest', 'EachOnce', WorkerPoolTest_EachOnce);
  TEST('WorkerPoolTest', 'TextsAndMemory', WorkerPoolTest_TextsAndMemory);
  TEST('WorkerPoolTest', 'Lock', WorkerPoolTest_Lock);
  TEST('WorkerPoolTest', 'Infinity', WorkerPoolTest_Infinity);
end;

end.
