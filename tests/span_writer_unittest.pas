{ span_writer_unittest - tests of base.containers.span_writer. Ported from
  base/containers/span_writer_unittest.cc, Chromium 150.0.7871.323. Copyright
  2024 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is not here: SkipFixed and the tests of whole numbers in the order of
  the processor, which the unit has not. WriteValueMoveOnly writes strings,
  which are counted, instead of unique pointers. }
unit span_writer_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.containers.span, base.containers.span_writer, base.strings.string_number_conversions, blaise.testing;

type
  TInts = array of LongInt;
  TBytes = array of Byte;
  TIntSpan = TSpan<LongInt>;
  TIntWriter = TSpanWriter<LongInt>;

{ tells which number is wrong }
procedure ExpectInts(const Wanted: array of LongInt; const Got: TIntSpan);
var I: SizeInt;
begin
  EXPECT_EQ(Length(Wanted), Got.Len);
  for I := 0 to High(Wanted) do
    if I < Got.Len then EXPECT_EQ(Wanted[I], Got[I], 'number ' + NumberToString(I));
end;

procedure ExpectBytes(const Wanted: array of Byte; const Got: TBytes);
var I: SizeInt;
begin
  EXPECT_EQ(Length(Wanted), Length(Got));
  for I := 0 to High(Wanted) do
    if I < Length(Got) then EXPECT_EQ(Wanted[I], Got[I], 'byte ' + NumberToString(I));
end;

{ the memory of the array itself }
function SpanOf(const A: TInts): TIntSpan;
begin
  Result := TIntSpan.Create(Pointer(A), Length(A));
end;

{ at first all of it is free }
procedure Construct;
var A: TInts; R: TIntWriter;
begin
  A := [1, 2, 3, 4, 5];
  R.Create(SpanOf(A));
  EXPECT_EQ(5, R.Remaining);
  EXPECT_TRUE(R.RemainingSpan.Data = @A[0]);
  EXPECT_EQ(5, R.RemainingSpan.Len);
end;

{ several numbers at once }
procedure WriteSpan;
var A: TInts; R: TIntWriter;

  procedure ExpectAll(Remaining, Written: SizeInt; const Wanted: array of LongInt);
  begin
    EXPECT_EQ(Remaining, R.Remaining);
    EXPECT_EQ(Written, R.NumWritten);
    ExpectInts(Wanted, SpanOf(A));
  end;

begin
  A := [1, 2, 3, 4, 5];
  R.Create(SpanOf(A));
  EXPECT_EQ(0, R.NumWritten);
  EXPECT_TRUE(R.Write(SpanOf([9, 8])));
  ExpectAll(3, 2, [9, 8, 3, 4, 5]);
  { writing nothing always works }
  EXPECT_TRUE(R.Write(SpanOf(nil)));
  ExpectAll(3, 2, [9, 8, 3, 4, 5]);
  { more than there is room for, so nothing is written }
  EXPECT_FALSE(R.Write(SpanOf([7, 6, -1, -1])));
  ExpectAll(3, 2, [9, 8, 3, 4, 5]);
  EXPECT_TRUE(R.Write(SpanOf([7, 6, -1])));
  ExpectAll(0, 5, [9, 8, 7, 6, -1]);
  EXPECT_TRUE(R.Write(SpanOf(nil)));
  ExpectAll(0, 5, [9, 8, 7, 6, -1]);
end;

{ one number after the other }
procedure WriteValue;
var A: TInts; R: TIntWriter;
begin
  A := [1, 2];
  R.Create(SpanOf(A));
  EXPECT_TRUE(R.Write(10));
  EXPECT_TRUE(R.Write(20));
  EXPECT_FALSE(R.Write(30));
  ExpectInts([10, 20], SpanOf(A));
end;

procedure WriteValueMoveOnly;
var A: array[0..1] of RawByteString; R: TSpanWriter<RawByteString>;
begin
  R.Create(TSpan<RawByteString>.Create(@A, 2));
  EXPECT_TRUE(R.Write(NumberToString(23)));
  EXPECT_TRUE(R.Write(NumberToString(88)));
  EXPECT_EQ('23', A[0]);
  EXPECT_EQ('88', A[1]);
end;

{ leaves out some places, and gives them back to be filled later }
procedure Skip;
var A: TInts; R: TIntWriter; S: TIntSpan;
begin
  A := [1, 2, 3, 4, 5];
  R.Create(SpanOf(A));
  EXPECT_TRUE(R.Skip(2, S));
  ExpectInts([1, 2], S);
  EXPECT_EQ(3, R.Remaining);
  ExpectInts([3, 4, 5], R.RemainingSpan);
  EXPECT_FALSE(R.Skip(12, S));
  EXPECT_FALSE(R.Skip(12));
  ExpectInts([1, 2], S);
  EXPECT_EQ(3, R.Remaining);
  ExpectInts([3, 4, 5], R.RemainingSpan);
end;

{ fresh bytes for each check }
type
  { a writer of five bytes or nine, with one skipped }
  TByteCase = record
    Five, Nine: TBytes;
    function Short: TByteSpanWriter;
    function Long: TByteSpanWriter;
  end;

function TByteCase.Short: TByteSpanWriter;
begin
  Five := [1, 2, 3, 4, 5];
  Result.Create(AsByteSpan(TByteArray(Five)));
  EXPECT_TRUE(Result.Skip(1));
end;

function TByteCase.Long: TByteSpanWriter;
begin
  Nine := [1, 1, 1, 1, 1, 1, 1, 1, 1];
  Result.Create(AsByteSpan(TByteArray(Nine)));
  EXPECT_TRUE(Result.Skip(1));
end;

{ the lowest byte first }
procedure WriteLittleEndian_Unsigned;
var C: TByteCase; R: TByteSpanWriter;
begin
  R := C.Short;
  EXPECT_TRUE(R.WriteU8($09));
  EXPECT_EQ(3, R.Remaining);
  ExpectBytes([1, 9, 3, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteU16LittleEndian($0809));
  EXPECT_EQ(2, R.Remaining);
  ExpectBytes([1, 9, 8, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteU32LittleEndian($06070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, 9, 8, 7, 6], C.Five);
  R := C.Long;
  EXPECT_TRUE(R.WriteU64LittleEndian($0203040506070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, 9, 8, 7, 6, 5, 4, 3, 2], C.Nine);
end;

{ the same for numbers with a sign }
procedure WriteLittleEndian_Signed;
var C: TByteCase; R: TByteSpanWriter;
begin
  R := C.Short;
  EXPECT_TRUE(R.WriteI8(-$09));
  EXPECT_EQ(3, R.Remaining);
  ExpectBytes([1, $F7, 3, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteI16LittleEndian(-$0809));
  EXPECT_EQ(2, R.Remaining);
  ExpectBytes([1, $F7, $F7, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteI32LittleEndian(-$06070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, $F7, $F7, $F8, $F9], C.Five);
  R := C.Long;
  EXPECT_TRUE(R.WriteI64LittleEndian(-$0203040506070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, $F7, $F7, $F8, $F9, $FA, $FB, $FC, $FD], C.Nine);
end;

{ the highest byte first }
procedure WriteBigEndian_Unsigned;
var C: TByteCase; R: TByteSpanWriter;
begin
  R := C.Short;
  EXPECT_TRUE(R.WriteU16BigEndian($0809));
  EXPECT_EQ(2, R.Remaining);
  ExpectBytes([1, 8, 9, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteU32BigEndian($06070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, 6, 7, 8, 9], C.Five);
  { not the original's: no room }
  EXPECT_FALSE(R.WriteU8(1));
  ExpectBytes([1, 6, 7, 8, 9], C.Five);
  R := C.Long;
  EXPECT_TRUE(R.WriteU64BigEndian($0203040506070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, 2, 3, 4, 5, 6, 7, 8, 9], C.Nine);
end;

{ the same for numbers with a sign }
procedure WriteBigEndian_Signed;
var C: TByteCase; R: TByteSpanWriter;
begin
  R := C.Short;
  EXPECT_TRUE(R.WriteI16BigEndian(-$0809));
  EXPECT_EQ(2, R.Remaining);
  ExpectBytes([1, $F7, $F7, 4, 5], C.Five);
  R := C.Short;
  EXPECT_TRUE(R.WriteI32BigEndian(-$06070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, $F9, $F8, $F7, $F7], C.Five);
  R := C.Long;
  EXPECT_TRUE(R.WriteI64BigEndian(-$0203040506070809));
  EXPECT_EQ(0, R.Remaining);
  ExpectBytes([1, $FD, $FC, $FB, $FA, $F9, $F8, $F7, $F7], C.Nine);
end;

{ letters instead of numbers }
procedure Chars;
type TCharSpan = TSpan<AnsiChar>;
var A, New: RawByteString; R: TSpanWriter<AnsiChar>;
begin
  A := 'abcde';
  { a text of its own, as it will be written over }
  UniqueString(AnsiString(A));
  New := 'fg';
  R.Create(TCharSpan.Create(@A[1], 5));
  EXPECT_TRUE(R.Skip(1));
  EXPECT_TRUE(R.Write(TCharSpan.Create(@New[1], 2)));
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ('afgde', A);
end;

procedure RegisterTests;
const S = 'SpanWriterTest';
begin
  TEST(S, 'Construct', Construct);
  TEST(S, 'WriteSpan', WriteSpan);
  TEST(S, 'WriteValue', WriteValue);
  TEST(S, 'WriteValueMoveOnly', WriteValueMoveOnly);
  TEST(S, 'Skip', Skip);
  TEST(S, 'WriteLittleEndian_Unsigned', WriteLittleEndian_Unsigned);
  TEST(S, 'WriteLittleEndian_Signed', WriteLittleEndian_Signed);
  TEST(S, 'WriteBigEndian_Unsigned', WriteBigEndian_Unsigned);
  TEST(S, 'WriteBigEndian_Signed', WriteBigEndian_Signed);
  TEST(S, 'Chars', Chars);
end;

end.
