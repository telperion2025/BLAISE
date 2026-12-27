{ heap_unittest - tests of v8.heap and v8.isolate. After Chromium 150's v8/test/unittests/heap/heap-unittest.cc,
  conservative-stack-visitor-unittest.cc and v8/test/unittests/objects/weakmaps-unittest.cc, whose tests are mostly
  about generations and pages that move. These are ones of our own for what there is here. }
unit heap_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, v8.objects, v8.heap, v8.roots, v8.isolate, v8.message_template, v8.string_;

var
  Root: array[0..1] of TTagged;
  FinalizedCount: LongInt;
  FinalizedSize: PtrUInt;

procedure SetUp;
begin
  InitializeStacks;
  if UndefinedValue = 0 then
    InitializeRoots;
  RegisterRoots(@Root, 2);
end;

procedure TearDown;
begin
  StressInterval := 0;
  Root[0] := 0;
  Root[1] := 0;
  UnregisterRoots(@Root);
end;

{ overwrites what is left on the stack from others }
procedure ClearStack;
var
  Waste: array[0..4095] of LongWord;
  I: LongInt;
begin
  for I := 0 to High(Waste) do
    Waste[I] := I * 2;
  if Waste[17] = 1 then
    WriteLn;
end;

procedure MakeSizes;
var
  I: LongInt;
  V: TTagged;
begin
  Root[0] := NewFixedArray(400);
  for I := 0 to 399 do
  begin
    V := NewByteArray(I * I);
    FillChar(PByteArray(At(V)).Bytes[0], I * I, I and 255);
    FixedArray(Root[0]).Items[I] := V;
  end;
end;

procedure AllSizes;
var
  I, J, Bad: LongInt;
  P: PByteArray;
begin
  SetUp;
  MakeSizes;
  Bad := 0;
  for J := 0 to 2 do
  begin
    CollectGarbage;
    { something new in all the free cells }
    for I := 0 to 399 do
      FillChar(PByteArray(At(NewByteArray(I * 40))).Bytes[0], I * 40, 255);
    for I := 0 to 399 do
    begin
      P := At(FixedArray(Root[0]).Items[I]);
      if (P.Length <> I * I) or (P.Map <> Maps[TInstanceType.BYTE_ARRAY]) or
        ((I > 0) and ((P.Bytes[0] <> I and 255) or (P.Bytes[I * I - 1] <> I and 255) or
        (P.Bytes[I * I div 2] <> I and 255))) then
        Inc(Bad);
    end;
  end;
  EXPECT_EQ(Bad, 0);
  TearDown;
end;

procedure MakeList(Count: LongInt);
var
  I: LongInt;
begin
  Root[0] := UndefinedValue;
  for I := 1 to Count do
    Root[0] := NewArrayOf([Smi(I), Root[0], NewHeapNumber(I + 0.5)]);
end;

{ is the list as it was made? Its last entry is the target of the weak cell then. On its own, so that nothing of it
  is left on the stack of the one who asks }
function IsListGood(Count: LongInt): Boolean;
var
  I: LongInt;
  V: TTagged;
begin
  V := Root[0];
  Result := True;
  for I := Count downto 1 do
  begin
    Result := Result and (FixedArray(V).Items[0] = Smi(I)) and (NumberValue(FixedArray(V).Items[2]) = I + 0.5);
    PWeakCell(At(Root[1])).Target := V;
    V := FixedArray(V).Items[1];
  end;
  Result := Result and (V = UndefinedValue);
end;

{ A list so long that nothing may follow it by calling itself: is it kept while it is used, and is it gone after
  that? Any number on the stack that looks like an address counts as one, and where memory lies is different in each
  run. So now and then such a number keeps a part of the list. That part is not used again, so the next list lies
  elsewhere, and it is enough if one list goes. Every entry holds those before it, so a list is gone if its last
  entry is }
procedure LongList;
const
  kMaxRounds = 5;
var
  Round: LongInt;
  Before: PtrUInt;
  IsGone: Boolean;
begin
  SetUp;
  IsGone := False;
  Round := 0;
  while not IsGone and (Round < kMaxRounds) do
  begin
    Inc(Round);
    Root[1] := NewStruct(TInstanceType.WEAK_CELL);
    CollectGarbage;
    { with what is left of the lists before }
    Before := HeapUsed;
    MakeList(200000);
    CollectGarbage;
    EXPECT_TRUE(HeapUsed >= Before + 200000 * (24 + 16), 'all is there');
    EXPECT_TRUE(IsListGood(200000), 'the list is as before');
    Root[0] := 0;
    ClearStack;
    CollectGarbage;
    IsGone := (PWeakCell(At(Root[1])).Target = 0) and (HeapUsed < Before + 200000 * 4);
  end;
  EXPECT_TRUE(IsGone, 'all is gone');
  TearDown;
end;

procedure OnlyOnTheStack;
var
  V: array[0..9] of TTagged;
  I: LongInt;
  IsGood: Boolean;
begin
  SetUp;
  for I := 0 to 9 do
    V[I] := NewArrayOf([NewHeapNumber(I)]);
  CollectGarbage;
  for I := 0 to 20000 do
    NewHeapNumber(-1);
  IsGood := True;
  for I := 0 to 9 do
    IsGood := IsGood and (NumberValue(FixedArray(V[I]).Items[0]) = I);
  EXPECT_TRUE(IsGood, 'they are kept');
  TearDown;
end;

procedure MakeWeak;
var
  Cell: PWeakCell;
begin
  Root[0] := NewStruct(TInstanceType.WEAK_CELL);
  Root[1] := NewStruct(TInstanceType.WEAK_CELL);
  Cell := At(Root[0]);
  Cell.Target := NewHeapNumber(1);
  Cell.Holdings := NewHeapNumber(2);
  Cell := At(Root[1]);
  Cell.Target := PWeakCell(At(Root[0])).Holdings;
end;

procedure WeakCells;
begin
  SetUp;
  MakeWeak;
  ClearStack;
  CollectGarbage;
  EXPECT_EQ(PWeakCell(At(Root[0])).Target, 0);
  EXPECT_TRUE(NumberValue(PWeakCell(At(Root[0])).Holdings) = 2, 'this one is held');
  EXPECT_EQ(PWeakCell(At(Root[1])).Target, PWeakCell(At(Root[0])).Holdings);
  TearDown;
end;

procedure MakeEphemerons;
var
  Table: PFixedArray;
  I: LongInt;
begin
  { each value is the key of the one before, so that the order does not help. Only the last key is held }
  Root[0] := NewFixedArrayOf(3 + 40, 0, TInstanceType.EPHEMERON_TABLE);
  Table := FixedArray(Root[0]);
  Table.Items[0] := Smi(20);
  for I := 0 to 19 do
    Table.Items[3 + I * 2] := NewHeapNumber(I);
  for I := 1 to 9 do
    Table.Items[4 + I * 2] := Table.Items[3 + (I - 1) * 2];
  for I := 10 to 19 do
    Table.Items[4 + I * 2] := NewHeapNumber(100 + I);
  Root[1] := Table.Items[3 + 9 * 2];
end;

procedure Ephemerons;
var
  Table: PFixedArray;
  I, Kept: LongInt;
begin
  SetUp;
  MakeEphemerons;
  ClearStack;
  CollectGarbage;
  Table := FixedArray(Root[0]);
  Kept := 0;
  for I := 0 to 9 do
    if IsHeapNumber(Table.Items[3 + I * 2]) and (NumberValue(Table.Items[3 + I * 2]) = I) then
      Inc(Kept);
  EXPECT_EQ(Kept, 10);
  { one or two may still be somewhere on the stack }
  EXPECT_TRUE(SmiValue(Table.Items[0]) <= 12, 'the others are gone');
  EXPECT_EQ(SmiValue(Table.Items[0]) + SmiValue(Table.Items[1]), 20);
  TearDown;
end;

procedure Finalize(Address: Pointer; Size: PtrUInt);
begin
  Inc(FinalizedCount);
  Inc(FinalizedSize, Size);
  FreeMem(Address);
end;

procedure MakeForeigns;
var
  I: LongInt;
begin
  for I := 1 to 100 do
    NewForeign(7, GetMem(I), I);
  Root[0] := NewForeign(7, GetMem(1000), 1000);
end;

procedure Foreigns;
begin
  SetUp;
  ForeignFinalizers[7] := Finalize;
  FinalizedCount := 0;
  FinalizedSize := 0;
  MakeForeigns;
  ClearStack;
  CollectGarbage;
  EXPECT_TRUE((FinalizedCount >= 98) and (FinalizedCount <= 100), 'those that nobody has');
  EXPECT_TRUE(FinalizedSize <= 5050, 'and not the other one');
  Root[0] := 0;
  ClearStack;
  CollectGarbage;
  EXPECT_TRUE(FinalizedSize >= 1000, 'now this one too');
  TearDown;
end;

procedure Stress;
var
  I: LongInt;
  IsGood: Boolean;
  V: TTagged;
begin
  SetUp;
  StressInterval := 7;
  MakeList(500);
  V := Root[0];
  IsGood := True;
  for I := 500 downto 1 do
  begin
    IsGood := IsGood and (FixedArray(V).Items[0] = Smi(I)) and (NumberValue(FixedArray(V).Items[2]) = I + 0.5);
    V := FixedArray(V).Items[1];
  end;
  EXPECT_TRUE(IsGood, 'the list is as it was made');
  TearDown;
end;

procedure Exceptions;
var
  Steps: LongInt;

  procedure Deep(Depth: LongInt);
  begin
    if Depth = 0 then
      Throw(Smi(42));
    Deep(Depth - 1);
    Inc(Steps);
  end;

  procedure Inner;
  begin
    Deep(100);
  end;

  procedure Outer;
  begin
    if TryRun(Inner) then
      Inc(Steps, 1000);
    Inc(Steps, 10);
    if CaughtException = Smi(42) then
      Rethrow;
    Inc(Steps, 10000);
  end;

  procedure Nothing;
  begin
    Inc(Steps);
  end;

begin
  SetUp;
  Steps := 0;
  EXPECT_FALSE(TryRun(Outer), 'it is thrown twice');
  EXPECT_EQ(Steps, 10);
  EXPECT_EQ(CaughtException, Smi(42));
  EXPECT_FALSE(IsInTry, 'nobody is there any more');
  EXPECT_TRUE(TryRun(Nothing), 'nothing is thrown');
  EXPECT_EQ(Steps, 11);
  TearDown;
end;

procedure RegisterTests;
begin
  TEST('HeapTest', 'AllSizes', AllSizes);
  TEST('HeapTest', 'LongList', LongList);
  TEST('HeapTest', 'OnlyOnTheStack', OnlyOnTheStack);
  TEST('HeapTest', 'WeakCells', WeakCells);
  TEST('HeapTest', 'Ephemerons', Ephemerons);
  TEST('HeapTest', 'Foreigns', Foreigns);
  TEST('HeapTest', 'Stress', Stress);
  TEST('IsolateTest', 'Exceptions', Exceptions);
end;

end.
