{ bits_unittest - tests of base.bits. Ported from base/bits_unittest.cc,
  Chromium 150.0.7871.323. Copyright 2009 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  LeftMostBit is not here, as base.bits has no LeftmostBit: a constant does. }
unit bits_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses base.bits, blaise.testing;

const
  SizeMax = High(SizeUInt);

procedure TestLog2Floor;
var I: LongInt; Value: LongWord;
begin
  { there is no logarithm of 0 }
  EXPECT_EQ(-1, Log2Floor(0));
  EXPECT_EQ(0, Log2Floor(1));
  EXPECT_EQ(1, Log2Floor(2));
  EXPECT_EQ(1, Log2Floor(3));
  EXPECT_EQ(2, Log2Floor(4));
  for I := 3 to 30 do
  begin
    { just at, above and below each power of two }
    Value := LongWord(1) shl I;
    EXPECT_EQ(I, Log2Floor(Value));
    EXPECT_EQ(I, Log2Floor(Value + 1));
    EXPECT_EQ(I, Log2Floor(Value + 2));
    EXPECT_EQ(I - 1, Log2Floor(Value - 1));
    EXPECT_EQ(I - 1, Log2Floor(Value - 2));
  end;
  { all bits are set }
  EXPECT_EQ(31, Log2Floor($FFFFFFFF));
end;

procedure TestLog2Ceiling;
var I: LongInt; Value: LongWord;
begin
  EXPECT_EQ(-1, Log2Ceiling(0));
  EXPECT_EQ(0, Log2Ceiling(1));
  EXPECT_EQ(1, Log2Ceiling(2));
  EXPECT_EQ(2, Log2Ceiling(3));
  EXPECT_EQ(2, Log2Ceiling(4));
  for I := 3 to 30 do
  begin
    Value := LongWord(1) shl I;
    { the same numbers, but rounded up }
    EXPECT_EQ(I, Log2Ceiling(Value));
    EXPECT_EQ(I + 1, Log2Ceiling(Value + 1));
    EXPECT_EQ(I + 1, Log2Ceiling(Value + 2));
    EXPECT_EQ(I, Log2Ceiling(Value - 1));
    EXPECT_EQ(I, Log2Ceiling(Value - 2));
  end;
  EXPECT_EQ(32, Log2Ceiling($FFFFFFFF));
end;

{ a number and a pointer must give the same }
procedure Up(Wanted, Size, Alignment: SizeUInt);
begin
  EXPECT_TRUE(Wanted = AlignUp(Size, Alignment), 'number');
  EXPECT_TRUE(PByte(Wanted) = AlignUp(PByte(Size), Alignment), 'pointer');
end;

{ a number and a pointer must give the same }
procedure Down(Wanted, Size, Alignment: SizeUInt);
begin
  EXPECT_TRUE(Wanted = AlignDown(Size, Alignment), 'number');
  EXPECT_TRUE(PByte(Wanted) = AlignDown(PByte(Size), Alignment), 'pointer');
end;

{ with AlignUpPointer }
procedure TestAlignUp;
begin
  Up(0, 0, 4);
  Up(4, 1, 4);
  Up(4096, 1, 4096);
  Up(4096, 4096, 4096);
  Up(4096, 4095, 4096);
  Up(8192, 4097, 4096);
  { near the end of what there is }
  Up(SizeMax - 31, SizeMax - 62, 32);
  Up(SizeMax div 2 + 1, 1, SizeMax div 2 + 1);
end;

{ with AlignDownPointer }
procedure TestAlignDown;
begin
  Down(0, 0, 4);
  Down(0, 1, 4);
  Down(0, 1, 4096);
  Down(4096, 4096, 4096);
  Down(0, 4095, 4096);
  Down(4096, 4097, 4096);
  { near the end of what there is }
  Down(SizeMax - 63, SizeMax - 62, 32);
  Down(SizeMax - 31, SizeMax, 32);
  Down(0, 1, SizeMax div 2 + 1);
end;

procedure RegisterTests;
begin
  TEST('BitsTest', 'Log2Floor', TestLog2Floor);
  TEST('BitsTest', 'Log2Ceiling', TestLog2Ceiling);
  TEST('BitsTest', 'AlignUp', TestAlignUp);
  TEST('BitsTest', 'AlignDown', TestAlignDown);
end;

end.
