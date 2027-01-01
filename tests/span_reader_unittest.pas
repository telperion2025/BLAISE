{ span_reader_unittest - tests of base.containers.span_reader. Ported from
  base/containers/span_reader_unittest.cc, Chromium 150.0.7871.323. Copyright
  2024 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is not here: ReadFixed and the tests of whole numbers in the order of
  the processor, which the unit has not, and those that C++ makes while it
  compiles, which are the same as the others. }
unit span_reader_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.containers.span, base.containers.span_reader, blaise.testing;

type
  TIntSpan = TSpan<LongInt>;
  TIntReader = TSpanReader<LongInt>;

const
  kArray: array[0..4] of LongInt = (1, 2, 3, 4, 5);
  kBytes: array[0..8] of Byte = (1, 2, 3, 4, 5, 6, 7, 8, 9);

{ a reader of the five numbers }
function Reader: TIntReader;
begin
  Result.Create(TIntSpan.Create(@kArray, Length(kArray)));
end;

{ of the first Count, with one skipped }
function ByteReader(Count: SizeInt): TByteSpanReader;
begin
  Result.Create(ByteSpan(@kBytes, Count));
  EXPECT_TRUE(Result.Skip(1));
end;

{ the very same memory, and no copy of it }
procedure ExpectSpan(Start, Count: SizeInt; const Got: TIntSpan);
begin
  EXPECT_TRUE(Got.Data = @kArray[Start], 'where it begins');
  EXPECT_EQ(Count, Got.Len);
end;

{ at first all is still there }
procedure Construct;
var R: TIntReader;
begin
  R := Reader;
  EXPECT_EQ(5, R.Remaining);
  ExpectSpan(0, 5, R.RemainingSpan);
end;

{ skipping more than there is does nothing at all }
procedure Skip;
var R: TIntReader;
begin
  R := Reader;
  EXPECT_EQ(0, R.NumRead);
  EXPECT_FALSE(R.Skip(6));
  EXPECT_EQ(0, R.NumRead);
  EXPECT_TRUE(R.Skip(2));
  EXPECT_EQ(2, R.NumRead);
  ExpectSpan(2, 3, R.RemainingSpan);
end;

{ Read and ReadInto of the original }
procedure Read;
var R: TIntReader; S: TIntSpan;
begin
  R := Reader;
  EXPECT_EQ(0, R.NumRead);
  EXPECT_TRUE(R.Read(2, S));
  ExpectSpan(0, 2, S);
  EXPECT_EQ(3, R.Remaining);
  EXPECT_EQ(2, R.NumRead);

  { more than is left, so nothing changes }
  EXPECT_FALSE(R.Read(5, S));
  ExpectSpan(0, 2, S);
  EXPECT_EQ(3, R.Remaining);
  EXPECT_EQ(2, R.NumRead);

  EXPECT_TRUE(R.Read(1, S));
  ExpectSpan(2, 1, S);
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ(3, R.NumRead);

  EXPECT_TRUE(R.Read(2, S));
  ExpectSpan(3, 2, S);
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ(5, R.NumRead);
end;

{ the same into memory of one's own }
procedure ReadCopy;
var R: TIntReader; A: array[0..4] of LongInt;
begin
  FillChar(A, SizeOf(A), 0);
  R := Reader;
  EXPECT_TRUE(R.ReadCopy(TIntSpan.Create(@A, 2)));
  EXPECT_EQ(1, A[0]);
  EXPECT_EQ(2, A[1]);
  EXPECT_EQ(0, A[2]);
  EXPECT_EQ(3, R.Remaining);

  EXPECT_FALSE(R.ReadCopy(TIntSpan.Create(@A, 5)));
  EXPECT_EQ(1, A[0]);
  EXPECT_EQ(3, R.Remaining);

  EXPECT_TRUE(R.ReadCopy(TIntSpan.Create(@A, 1)));
  EXPECT_EQ(3, A[0]);
  EXPECT_EQ(2, R.Remaining);

  EXPECT_TRUE(R.ReadCopy(TIntSpan.Create(@A, 2)));
  EXPECT_EQ(4, A[0]);
  EXPECT_EQ(5, A[1]);
  EXPECT_EQ(0, R.Remaining);
end;

{ the highest byte first, as on the net }
procedure ReadBigEndian_Unsigned;
var R: TByteSpanReader; V8: Byte; V16: Word; V32: LongWord; V64: QWord;
begin
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadU8(V8));
  EXPECT_EQ(3, R.Remaining);
  EXPECT_EQ(2, V8);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadU16BigEndian(V16));
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ($0203, V16);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadU32BigEndian(V32));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($02030405, V32);
  R := ByteReader(9);
  EXPECT_TRUE(R.ReadU64BigEndian(V64));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($0203040506070809, V64);
end;

{ the same for numbers with a sign }
procedure ReadBigEndian_Signed;
var R: TByteSpanReader; V8: ShortInt; V16: SmallInt; V32: LongInt; V64: Int64;
begin
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadI8(V8));
  EXPECT_EQ(3, R.Remaining);
  EXPECT_EQ(2, V8);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadI16BigEndian(V16));
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ($0203, V16);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadI32BigEndian(V32));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($02030405, V32);
  R := ByteReader(9);
  EXPECT_TRUE(R.ReadI64BigEndian(V64));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($0203040506070809, V64);
end;

{ the lowest byte first }
procedure ReadLittleEndian_Unsigned;
var R: TByteSpanReader; V16: Word; V32: LongWord; V64: QWord;
begin
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadU16LittleEndian(V16));
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ($0302, V16);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadU32LittleEndian(V32));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($05040302, V32);
  R := ByteReader(9);
  EXPECT_TRUE(R.ReadU64LittleEndian(V64));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($0908070605040302, V64);
end;

{ the same for numbers with a sign }
procedure ReadLittleEndian_Signed;
var R: TByteSpanReader; V16: SmallInt; V32: LongInt; V64: Int64;
begin
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadI16LittleEndian(V16));
  EXPECT_EQ(2, R.Remaining);
  EXPECT_EQ($0302, V16);
  R := ByteReader(5);
  EXPECT_TRUE(R.ReadI32LittleEndian(V32));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($05040302, V32);
  R := ByteReader(9);
  EXPECT_TRUE(R.ReadI64LittleEndian(V64));
  EXPECT_EQ(0, R.Remaining);
  EXPECT_EQ($0908070605040302, V64);
end;

{ one character after the other, until there are no more }
procedure ReadChar;
var R: TByteSpanReader; C: AnsiChar;
begin
  R.Create(ByteSpan(@kBytes, 5));
  EXPECT_EQ(0, R.NumRead);
  EXPECT_TRUE(R.ReadChar(C));
  EXPECT_EQ(1, Ord(C));
  EXPECT_TRUE(R.Skip(3));
  EXPECT_TRUE(R.ReadChar(C));
  EXPECT_EQ(5, Ord(C));
  EXPECT_FALSE(R.ReadChar(C));
  EXPECT_EQ(5, Ord(C));
end;

{ 1.0 as the processor writes it }
procedure ReadFloatAndDouble;
const
  kFloat: array[0..3] of Byte = ($00, $00, $80, $3F);
  kDouble: array[0..7] of Byte = ($00, $00, $00, $00, $00, $00, $F0, $3F);
var R: TByteSpanReader; F: Single; D: Double;
begin
  R.Create(ByteSpan(@kFloat, 4));
  EXPECT_TRUE(R.ReadFloatNativeEndian(F));
  EXPECT_TRUE(F = 1.0);
  R.Create(ByteSpan(@kDouble, 8));
  EXPECT_TRUE(R.ReadDoubleNativeEndian(D));
  EXPECT_TRUE(D = 1.0);
end;

{ not the original's: the highest bit, and too few bytes }
procedure SignAndShortage;
const kHigh: array[0..7] of Byte = ($FF, $FE, $80, $FF, $FF, $FF, $FF, $FF);
var R: TByteSpanReader; I8: ShortInt; I16: SmallInt; I32: LongInt; I64: Int64; U64: QWord;
begin
  R.Create(ByteSpan(@kHigh, 8));
  EXPECT_TRUE(R.ReadI8(I8));
  EXPECT_EQ(-1, I8);
  R.Create(ByteSpan(@kHigh, 8));
  EXPECT_TRUE(R.ReadI16BigEndian(I16));
  EXPECT_EQ(-2, I16);
  R.Create(ByteSpan(@kHigh, 8));
  EXPECT_TRUE(R.ReadI32LittleEndian(I32));
  EXPECT_EQ(-$7F0101, I32);
  R.Create(ByteSpan(@kHigh, 8));
  EXPECT_TRUE(R.ReadI64LittleEndian(I64));
  EXPECT_EQ(-$7F0101, I64);
  R.Create(ByteSpan(@kHigh, 8));
  EXPECT_TRUE(R.ReadU64LittleEndian(U64));
  EXPECT_TRUE(U64 = QWord($FFFFFFFFFF80FEFF));

  { one byte is missing, so nothing is read and nothing is lost }
  R.Create(ByteSpan(@kHigh, 7));
  EXPECT_FALSE(R.ReadI64BigEndian(I64));
  EXPECT_EQ(-$7F0101, I64);
  EXPECT_EQ(7, R.Remaining);
end;

procedure RegisterTests;
const S = 'SpanReaderTest';
begin
  TEST(S, 'Construct', Construct);
  TEST(S, 'Skip', Skip);
  TEST(S, 'Read', Read);
  TEST(S, 'ReadCopy', ReadCopy);
  TEST(S, 'ReadBigEndian_Unsigned', ReadBigEndian_Unsigned);
  TEST(S, 'ReadBigEndian_Signed', ReadBigEndian_Signed);
  TEST(S, 'ReadLittleEndian_Unsigned', ReadLittleEndian_Unsigned);
  TEST(S, 'ReadLittleEndian_Signed', ReadLittleEndian_Signed);
  TEST(S, 'ReadChar', ReadChar);
  TEST(S, 'ReadFloatAndDouble', ReadFloatAndDouble);
  TEST(S, 'SignAndShortage', SignAndShortage);
end;

end.
