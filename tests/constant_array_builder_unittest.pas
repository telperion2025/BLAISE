{ constant_array_builder_unittest - after Chromium 150's
  v8/test/unittests/interpreter/constant-array-builder-unittest.cc. Copyright 2015 the V8 project authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  Not here: AllocateEntriesWithFixedReservations, as constants are never given out before they are known, but for those
  of jump tables, which JumpTables looks at instead. }
unit constant_array_builder_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.bytecode_array_writer, v8.bytecodes, v8.zone;

const
  k8BitCapacity = 256;
  k16BitCapacity = 65536 - 256;

var
  Zone: TZone;
  Builder: TConstantArrayBuilder;

procedure SetUp;
begin
  Zone := TZone.Create;
  ActiveZone := Zone;
  Builder := TConstantArrayBuilder.Create;
end;

procedure TearDown;
begin
  ActiveZone := nil;
  Zone.Free;
end;

procedure ExpectReservations(Count: LongInt; Scale: TOperandScale);
var
  I: LongInt;
  IsSame: Boolean;
begin
  IsSame := True;
  for I := 1 to Count do
    IsSame := (Builder.CreateReservedEntry(TOperandScale.kSingle) = Scale) and IsSame;
  EXPECT_TRUE(IsSame, 'scale of reservations');
end;

procedure Commit(Value: LongInt);
begin
  Builder.CommitReservedEntry(Builder.CreateReservedEntry(TOperandScale.kSingle), Value);
end;

{ is it that number at each place from First on? }
procedure ExpectSmis(First, Last, FirstValue: LongInt);
var
  List: TZoneList<TConstant>;
  I: LongInt;
begin
  Builder.CopyTo(List);
  for I := First to Last do
    if (List[I].Kind <> TConstantKind.kSmi) or (List[I].Value <> FirstValue + I - First) then
    begin
      EXPECT_EQ(FirstValue + I - First, List[I].Value);
      Exit;
    end;
  EXPECT_TRUE(True, '');
end;

procedure AllocateAllEntries;
const
  kCount = 256 + k16BitCapacity;
var
  List: TZoneList<TConstant>;
  I, Different: LongInt;
begin
  SetUp;
  for I := 0 to kCount - 1 do
    Builder.InsertNumber(I + 0.5);
  EXPECT_EQ(kCount, Builder.Count);
  Builder.CopyTo(List);
  EXPECT_EQ(kCount, List.Count);
  Different := 0;
  for I := 0 to kCount - 1 do
    if List[I].Number <> I + 0.5 then
      Inc(Different);
  EXPECT_EQ(0, Different);
  { each is there only once }
  EXPECT_EQ(1000, Builder.InsertNumber(1000.5));
  EXPECT_EQ(kCount, Builder.Count);
  TearDown;
end;

procedure ToLargeFixedArrayWithReservations;
const
  kCount = 37373;
var
  I: LongInt;
begin
  SetUp;
  for I := 0 to kCount - 1 do
    Commit(I);
  EXPECT_EQ(kCount, Builder.Count);
  ExpectSmis(0, kCount - 1, 0);
  TearDown;
end;

procedure AllocateEntriesWithIdx8Reservations;
var
  Reserved, Duplicates, I, Wrong: LongInt;
begin
  Reserved := 1;
  while Reserved < k8BitCapacity do
  begin
    SetUp;
    ExpectReservations(Reserved, TOperandScale.kSingle);
    Wrong := 0;
    for I := 0 to 2 * k8BitCapacity - 1 do
    begin
      Commit(I);
      if I + Reserved < k8BitCapacity then
        Inc(Wrong, Ord(Builder.Count <> I + 1))
      else
        Inc(Wrong, Ord(Builder.Count <> I + Reserved + 1));
    end;
    EXPECT_EQ(0, Wrong);
    { numbers that are there already: the size stays the same }
    Duplicates := Reserved;
    if k8BitCapacity - Reserved < Duplicates then
      Duplicates := k8BitCapacity - Reserved;
    for I := 0 to Duplicates - 1 do
      Builder.CommitReservedEntry(TOperandScale.kSingle, I);
    EXPECT_EQ(2 * k8BitCapacity + Reserved, Builder.Count);
    { and new ones }
    ExpectReservations(Duplicates, TOperandScale.kSingle);
    for I := 0 to Duplicates - 1 do
      EXPECT_EQ(k8BitCapacity - Reserved + I,
        Builder.CommitReservedEntry(TOperandScale.kSingle, 2 * k8BitCapacity + I));
    for I := 1 to Reserved - Duplicates do
      Builder.DiscardReservedEntry(TOperandScale.kSingle);
    EXPECT_EQ(2 * k8BitCapacity + Reserved, Builder.Count);
    ExpectSmis(0, k8BitCapacity - Reserved - 1, 0);
    ExpectSmis(k8BitCapacity, 2 * k8BitCapacity + Reserved - 1, k8BitCapacity - Reserved);
    TearDown;
    Reserved := Reserved * 3;
  end;
end;

procedure AllocateEntriesWithWideReservations;
var
  Reserved, I: LongInt;
begin
  Reserved := 1;
  while Reserved < k8BitCapacity do
  begin
    SetUp;
    for I := 0 to k8BitCapacity - 1 do
      Commit(I);
    ExpectReservations(Reserved, TOperandScale.kDouble);
    EXPECT_EQ(k8BitCapacity, Builder.Count);
    for I := 1 to Reserved do
      Builder.DiscardReservedEntry(TOperandScale.kDouble);
    EXPECT_EQ(k8BitCapacity, Builder.Count);
    for I := 0 to Reserved - 1 do
      Commit(I);
    EXPECT_EQ(k8BitCapacity, Builder.Count);
    for I := k8BitCapacity to k8BitCapacity + Reserved - 1 do
      Commit(I);
    EXPECT_EQ(k8BitCapacity + Reserved, Builder.Count);
    ExpectSmis(0, k8BitCapacity + Reserved - 1, 0);
    TearDown;
    Reserved := Reserved * 3;
  end;
end;

procedure GapFilledWhenLowReservationCommitted;
var
  I: LongInt;
begin
  SetUp;
  ExpectReservations(k8BitCapacity, TOperandScale.kSingle);
  EXPECT_EQ(0, Builder.Count);
  for I := 0 to k8BitCapacity - 1 do
    Commit(I);
  EXPECT_EQ(2 * k8BitCapacity, Builder.Count);
  for I := 0 to k8BitCapacity - 1 do
    Builder.CommitReservedEntry(TOperandScale.kSingle, I);
  EXPECT_EQ(2 * k8BitCapacity, Builder.Count);
  ExpectSmis(0, k8BitCapacity - 1, 0);
  ExpectSmis(k8BitCapacity, 2 * k8BitCapacity - 1, 0);
  TearDown;
end;

procedure GapNotFilledWhenLowReservationDiscarded;
var
  List: TZoneList<TConstant>;
  I, Wrong: LongInt;
begin
  SetUp;
  ExpectReservations(k8BitCapacity, TOperandScale.kSingle);
  for I := 0 to k8BitCapacity - 1 do
    Builder.InsertNumber(I + 0.5);
  EXPECT_EQ(2 * k8BitCapacity, Builder.Count);
  for I := 0 to k8BitCapacity - 1 do
  begin
    Builder.DiscardReservedEntry(TOperandScale.kSingle);
    Builder.InsertNumber(I + 0.5);
  end;
  EXPECT_EQ(2 * k8BitCapacity, Builder.Count);
  Builder.CopyTo(List);
  Wrong := 0;
  for I := 0 to k8BitCapacity - 1 do
    Inc(Wrong, Ord((List[I].Kind <> TConstantKind.kHole) or (List[k8BitCapacity + I].Number <> I + 0.5)));
  EXPECT_EQ(0, Wrong);
  TearDown;
end;

procedure HolesWithUnusedReservations;
const
  kHoles = 128;
var
  List: TZoneList<TConstant>;
  I, Wrong: LongInt;
begin
  SetUp;
  ExpectReservations(kHoles, TOperandScale.kSingle);
  Wrong := 0;
  for I := 0 to k8BitCapacity - kHoles - 1 do
    Inc(Wrong, Ord(Builder.InsertNumber(I + 0.5) <> I));
  EXPECT_EQ(k8BitCapacity, Builder.InsertNumber(k8BitCapacity + 0.5));
  for I := 1 to kHoles do
    Builder.DiscardReservedEntry(TOperandScale.kSingle);
  Builder.CopyTo(List);
  EXPECT_EQ(k8BitCapacity + 1, List.Count);
  for I := 0 to k8BitCapacity do
    Inc(Wrong, Ord((List[I].Kind = TConstantKind.kHole) <> ((I >= k8BitCapacity - kHoles) and (I < k8BitCapacity))));
  EXPECT_EQ(0, Wrong);
  TearDown;
end;

procedure ReservationsAtAllScales;
var
  List: TZoneList<TConstant>;
  I, Wrong: LongInt;
begin
  SetUp;
  ExpectReservations(256, TOperandScale.kSingle);
  ExpectReservations(65536 - 256, TOperandScale.kDouble);
  ExpectReservations(65536, TOperandScale.kQuadruple);
  EXPECT_EQ(0, Builder.CommitReservedEntry(TOperandScale.kSingle, 1));
  EXPECT_EQ(256, Builder.CommitReservedEntry(TOperandScale.kDouble, 2));
  EXPECT_EQ(65536, Builder.CommitReservedEntry(TOperandScale.kQuadruple, 3));
  for I := 1 to 255 do
    Builder.DiscardReservedEntry(TOperandScale.kSingle);
  for I := 257 to 65535 do
    Builder.DiscardReservedEntry(TOperandScale.kDouble);
  for I := 65537 to 131071 do
    Builder.DiscardReservedEntry(TOperandScale.kQuadruple);
  Builder.CopyTo(List);
  EXPECT_EQ(65537, List.Count);
  Wrong := 0;
  for I := 0 to List.Count - 1 do
    Inc(Wrong, Ord((List[I].Kind <> TConstantKind.kHole) <> ((I = 0) or (I = 256) or (I = 65536))));
  EXPECT_EQ(0, Wrong);
  EXPECT_EQ(1, List[0].Value);
  EXPECT_EQ(2, List[256].Value);
  EXPECT_EQ(3, List[65536].Value);
  TearDown;
end;

{ written for BLAISE }
procedure JumpTables;
var
  List: TZoneList<TConstant>;
  I, First: LongInt;
begin
  SetUp;
  EXPECT_EQ(0, Builder.InsertSmi(7));
  First := Builder.InsertJumpTable(300);
  { all of them are in one part, which cannot be the first }
  EXPECT_EQ(256, First);
  for I := 0 to 299 do
    Builder.SetJumpTableSmi(First + I, 7 + I);
  { these numbers can be used again, and the one that was there before is used first }
  EXPECT_EQ(0, Builder.InsertSmi(7));
  EXPECT_EQ(257, Builder.InsertSmi(8));
  Builder.CopyTo(List);
  EXPECT_EQ(556, List.Count);
  EXPECT_EQ(306, List[555].Value);
  TearDown;
end;

procedure RegisterTests;
begin
  TEST('ConstantArrayBuilderTest', 'AllocateAllEntries', AllocateAllEntries);
  TEST('ConstantArrayBuilderTest', 'ToLargeFixedArrayWithReservations', ToLargeFixedArrayWithReservations);
  TEST('ConstantArrayBuilderTest', 'AllocateEntriesWithIdx8Reservations', AllocateEntriesWithIdx8Reservations);
  TEST('ConstantArrayBuilderTest', 'AllocateEntriesWithWideReservations', AllocateEntriesWithWideReservations);
  TEST('ConstantArrayBuilderTest', 'GapFilledWhenLowReservationCommitted', GapFilledWhenLowReservationCommitted);
  TEST('ConstantArrayBuilderTest', 'GapNotFilledWhenLowReservationDiscarded',
    GapNotFilledWhenLowReservationDiscarded);
  TEST('ConstantArrayBuilderTest', 'HolesWithUnusedReservations', HolesWithUnusedReservations);
  TEST('ConstantArrayBuilderTest', 'ReservationsAtAllScales', ReservationsAtAllScales);
  TEST('ConstantArrayBuilderTest', 'JumpTables', JumpTables);
end;

end.
