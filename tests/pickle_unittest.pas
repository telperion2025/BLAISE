{ pickle_unittest - ported from base/pickle_unittest.cc, Chromium
  150.0.7871.323. The names are the original's. Copyright 2012 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit pickle_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.containers.span, base.pickle, blaise.testing;

{ a header with more in it than the usual one }
type
  TCustomHeader = record
    Base: TPickleHeader;
    Cookies: array[0..9] of LongInt;
  end;
  PCustomHeader = ^TCustomHeader;

{ one value of each kind, none of which looks like another by mistake }
const
  testint = 2093847192;
  testlong = 1093847192;
  testuint16 = 32123;
  testuint32 = 1593847192;
  testint64 = -$7E8CA9253104BDFC;
  testuint64 = QWord($CE8CA9253104BDF7);
  testfloat: Single = 3.1415926935;
  testdouble: Double = 2.71828182845904523;
  teststring = 'Hello world';
  testrawstring = 'Hello new world';
  testdata: array[0..8] of AnsiChar = 'AAA'#0'BBB'#0#0;
  { the length of the first one says more than there is }
  kTooBig: array[0..3] of LongWord = ($56035200, 25, 40, 50);
  { the header would end where no value can begin }
  kUnaligned: array[0..3] of LongWord = (10, 25, 40, 50);
  kWriteData: array[0..5] of Byte = ($01, $02, $03, $61, $62, $63);

{ reads all of it in the same order }
procedure VerifyResult(Pickle: TPickle);
var
  Iter: TPickleIterator;
  B: Boolean;
  I: LongInt;
  L: TCLong;
  U16: Word;
  U32: LongWord;
  I64: Int64;
  U64: QWord;
  F: Single;
  D: Double;
  S: RawByteString;
  S16: UnicodeString;
  Piece: TStringView;
  Data: TByteSpan;
begin
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadBool(B));
  EXPECT_FALSE(B);
  EXPECT_TRUE(Iter.ReadBool(B));
  EXPECT_TRUE(B);
  EXPECT_TRUE(Iter.ReadInt(I));
  EXPECT_EQ(testint, I);
  EXPECT_TRUE(Iter.ReadLong(L));
  EXPECT_EQ(testlong, L);
  EXPECT_TRUE(Iter.ReadUInt16(U16));
  EXPECT_EQ(testuint16, U16);
  EXPECT_TRUE(Iter.ReadUInt32(U32));
  EXPECT_EQ(testuint32, U32);
  EXPECT_TRUE(Iter.ReadInt64(I64));
  EXPECT_EQ(testint64, I64);
  EXPECT_TRUE(Iter.ReadUInt64(U64));
  EXPECT_TRUE(testuint64 = U64);
  EXPECT_TRUE(Iter.ReadFloat(F));
  EXPECT_TRUE(testfloat = F);
  EXPECT_TRUE(Iter.ReadDouble(D));
  EXPECT_TRUE(testdouble = D);
  EXPECT_TRUE(Iter.ReadString(S));
  EXPECT_EQ(SV(teststring), S);
  EXPECT_TRUE(Iter.ReadString(S));
  EXPECT_EQ(SV(''), S);
  EXPECT_TRUE(Iter.ReadString16(S16));
  EXPECT_EQ(u('Hello, world'), S16);
  EXPECT_TRUE(Iter.ReadStringPiece(Piece));
  EXPECT_EQ(SV(testrawstring), Piece);
  EXPECT_TRUE(Iter.ReadData(Data));
  EXPECT_TRUE(SpansEqual(Data, ByteSpan(@testdata, SizeOf(testdata))));
  { that was all }
  EXPECT_FALSE(Iter.ReadInt(I));
end;

{ one that uses the memory of somebody else, and one that has a copy }
procedure TestUnownedVsOwned;
var
  Buffer: Byte;
  Unowned, Owned: TPickle;
begin
  Buffer := 0;
  Unowned := TPickle.CreateWithUnownedBuffer(ByteSpan(@Buffer, 1));
  EXPECT_EQ(0, Unowned.GetTotalAllocatedSize);
  Owned := TPickle.CreateWithData(ByteSpan(@Buffer, 1));
  EXPECT_TRUE(Owned.GetTotalAllocatedSize >= 0);
  Unowned.Free;
  Owned.Free;
end;

{ written, read again, and copied in two ways }
procedure TestEncodeDecode;
var Pickle, Pickle2, Pickle3: TPickle;
begin
  Pickle := TPickle.Create;
  Pickle.WriteBool(False);
  Pickle.WriteBool(True);
  Pickle.WriteInt(testint);
  Pickle.WriteLong(testlong);
  Pickle.WriteUInt16(testuint16);
  Pickle.WriteUInt32(testuint32);
  Pickle.WriteInt64(testint64);
  Pickle.WriteUInt64(testuint64);
  Pickle.WriteFloat(testfloat);
  Pickle.WriteDouble(testdouble);
  Pickle.WriteString(SV(teststring));
  Pickle.WriteString(SV(''));
  Pickle.WriteString16(u('Hello, world'));
  Pickle.WriteString(SV(testrawstring));
  Pickle.WriteData(ByteSpan(@testdata, SizeOf(testdata)));
  VerifyResult(Pickle);
  Pickle2 := TPickle.CreateCopy(Pickle);
  VerifyResult(Pickle2);
  Pickle3 := TPickle.Create;
  Pickle3.Assign(Pickle);
  VerifyResult(Pickle3);
  Pickle.Free;
  Pickle2.Free;
  Pickle3.Free;
end;

{ A long is written with 64 bits, for a system may have programs of both kinds }
procedure TestLongFrom64Bit;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  L: TCLong;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt64(testint64);
  Iter := TPickleIterator.Create(Pickle);
  L := 0;
  {$ifdef WINDOWS}
  EXPECT_FALSE(Iter.ReadLong(L));
  {$else}
  { as many bits as a long has here }
  EXPECT_TRUE(Iter.ReadLong(L));
  EXPECT_EQ(testint64, L);
  {$endif}
  Pickle.Free;
end;

{ nothing can be read from it }
procedure ExpectNothingIn(Pickle: TPickle);
var
  Iter: TPickleIterator;
  Data: LongInt;
begin
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.ReadInt(Data));
end;

{ one byte is not even a header }
procedure TestSmallBuffer;
var
  Buffer: Byte;
  Pickle: TPickle;
begin
  Buffer := 0;
  Pickle := TPickle.CreateWithUnownedBuffer(ByteSpan(@Buffer, 1));
  ExpectNothingIn(Pickle);
  Pickle.Free;
end;

{ nothing is read, instead of reading what lies behind }
procedure TestBigSize;
var Pickle: TPickle;
begin
  Pickle := TPickle.CreateWithUnownedBuffer(ByteSpan(@kTooBig, SizeOf(kTooBig)));
  EXPECT_EQ(0, Pickle.Size);
  ExpectNothingIn(Pickle);
  Pickle.Free;
end;

{ a copy of something wrong must be empty too }
procedure TestCopyWithInvalidHeader;

  procedure Check(const Data: TByteSpan);
  var Pickle, CopyAssigned, CopyBuilt: TPickle;
  begin
    Pickle := TPickle.CreateWithUnownedBuffer(Data);
    EXPECT_EQ(0, Pickle.Size);
    EXPECT_TRUE(Pickle.AsBytes.Empty);
    CopyAssigned := TPickle.Create;
    CopyAssigned.Assign(Pickle);
    EXPECT_EQ(0, CopyAssigned.Size);
    EXPECT_TRUE(CopyAssigned.AsBytes.Empty);
    CopyBuilt := TPickle.CreateCopy(Pickle);
    EXPECT_EQ(0, CopyBuilt.Size);
    EXPECT_TRUE(CopyBuilt.AsBytes.Empty);
    Pickle.Free;
    CopyAssigned.Free;
    CopyBuilt.Free;
  end;

var
  Header: TPickleHeader;
  Data: Word;
begin
  { more than there is }
  Header.PayloadSize := 100;
  Check(ByteSpan(@Header, SizeOf(Header)));
  { less than a header }
  Data := 0;
  Check(ByteSpan(@Data, SizeOf(Data)));
end;

{ the length must be a multiple of 4 }
procedure TestUnalignedSize;
var Pickle: TPickle;
begin
  Pickle := TPickle.CreateWithUnownedBuffer(ByteSpan(@kUnaligned, SizeOf(kUnaligned)));
  ExpectNothingIn(Pickle);
  Pickle.Free;
end;

{ an empty text is something, and not an error }
procedure TestZeroLenStr;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  S: RawByteString;
begin
  Pickle := TPickle.Create;
  Pickle.WriteString(SV(''));
  Iter := TPickleIterator.Create(Pickle);
  S := 'something';
  EXPECT_TRUE(Iter.ReadString(S));
  EXPECT_EQ(SV(''), S);
  Pickle.Free;
end;

{ the same with 16 bits, of which only the length counts here }
procedure TestZeroLenStr16;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  S: RawByteString;
begin
  Pickle := TPickle.Create;
  Pickle.WriteString16(u(''));
  Iter := TPickleIterator.Create(Pickle);
  S := 'something';
  EXPECT_TRUE(Iter.ReadString(S));
  EXPECT_EQ(SV(''), S);
  Pickle.Free;
end;

{ a length below 0 }
procedure TestBadLenStr;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  S: RawByteString;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt(-2);
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.ReadString(S));
  Pickle.Free;
end;

procedure TestBadLenStr16;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  S: UnicodeString;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt(-1);
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.ReadString16(S));
  Pickle.Free;
end;

{ how much must be there until it can be read, as when it comes over a network }
procedure TestPeekNext;
var
  Pickle: TPickle;
  PickleSize: SizeInt;
  Data: Pointer;
begin
  Pickle := TPickle.Create(SizeOf(TCustomHeader));
  Pickle.WriteString(SV('Goooooooooooogle'));
  Data := Pickle.AsBytes.Data;
  { not all of the header }
  EXPECT_FALSE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(Data, SizeOf(TCustomHeader) - 1), PickleSize));
  { just that }
  EXPECT_TRUE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(Data, SizeOf(TCustomHeader)), PickleSize));
  EXPECT_EQ(PickleSize, Pickle.Size);
  { some of what follows }
  EXPECT_TRUE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(Data, SizeOf(TCustomHeader) + 1), PickleSize));
  EXPECT_EQ(PickleSize, Pickle.Size);
  { and all }
  EXPECT_TRUE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(Data, Pickle.Size), PickleSize));
  EXPECT_EQ(PickleSize, Pickle.Size);
  Pickle.Free;
end;

{ only where a SizeInt has no more bits than the length in the header }
procedure TestPeekNextOverflow;
var
  Header: TCustomHeader;
  PickleSize: SizeInt;
begin
  FillChar(Header, SizeOf(Header), 0);
  { more than a SizeInt with 32 bits can hold }
  Header.Base.PayloadSize := High(LongWord) - SizeOf(TCustomHeader) + 2;
  EXPECT_TRUE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(@Header, SizeOf(Header)), PickleSize));
  {$ifdef CPU32}
  EXPECT_EQ(PickleSize, High(SizeInt));
  {$else}
  EXPECT_EQ(PickleSize, Int64(High(LongWord)) + 2);
  {$endif}
  Header.Base.PayloadSize := High(LongWord) div 2 - SizeOf(TCustomHeader);
  EXPECT_TRUE(TPickle.PeekNext(SizeOf(TCustomHeader), ByteSpan(@Header, SizeOf(Header)), PickleSize));
  EXPECT_EQ(PickleSize, High(LongWord) div 2);
end;

{ after what was not there there is nothing, and nothing can still be read }
procedure ExpectAtEnd(var Iter: TPickleIterator);
var
  I: LongInt;
  Data: TByteSpan;
begin
  { the place is behind the end }
  EXPECT_EQ(0, Iter.RemainingBytes);
  EXPECT_FALSE(Iter.ReadInt(I));
  Data := ByteSpan(nil, 0);
  EXPECT_TRUE(Iter.ReadBytes(0, Data));
  EXPECT_TRUE(Data.Data <> nil);
  EXPECT_TRUE(Iter.SkipBytes(0));
end;

{ more than there is, once read and once left out }
procedure TestReadingTooMuchPreventsFutureReads;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Q: QWord;
begin
  Pickle := TPickle.Create;
  Pickle.WriteUInt32(1);
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.ReadUInt64(Q));
  ExpectAtEnd(Iter);
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.SkipBytes(8));
  EXPECT_EQ(0, Iter.RemainingBytes);
  EXPECT_FALSE(Iter.SkipBytes(4));
  ExpectAtEnd(Iter);
  Pickle.Free;
end;

{ a length below 0 is wrong, and what follows cannot be trusted }
procedure TestNegativeLengthPreventsFutureReads;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Len: SizeInt;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt(-1);
  Pickle.WriteInt(456);
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_FALSE(Iter.ReadLength(Len));
  ExpectAtEnd(Iter);
  Pickle.Free;
end;

{ too large for a long, if that has only 32 bits }
procedure TestLongOverflowPreventsFutureReads;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  L: TCLong;
  I: LongInt;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt64(High(Int64));
  Pickle.WriteInt(456);
  Iter := TPickleIterator.Create(Pickle);
  {$ifdef WINDOWS}
  EXPECT_FALSE(Iter.ReadLong(L));
  ExpectAtEnd(Iter);
  {$else}
  EXPECT_TRUE(Iter.ReadLong(L));
  EXPECT_EQ(High(TCLong), L);
  EXPECT_EQ(4, Iter.RemainingBytes);
  EXPECT_TRUE(Iter.ReadInt(I));
  EXPECT_EQ(456, I);
  {$endif}
  Pickle.Free;
end;

{ the memory grows in steps, so that it is not asked for each time }
procedure TestResize;
const
  kUnit = TPickle.kPayloadUnit;
var
  Data: RawByteString;
  Pickle: TPickle;
  CurPayload: SizeInt;
begin
  Data := StringOfChar(AnsiChar('G'), kUnit);
  { one unit without the header, all but four bytes of which are used }
  Pickle := TPickle.Create;
  CurPayload := kUnit - 4;
  Pickle.WriteData(AsByteSpan(Data).First(CurPayload - 4));
  EXPECT_EQ(kUnit, Pickle.CapacityAfterHeader);
  EXPECT_EQ(CurPayload, Pickle.PayloadSize);
  { one more unit }
  Pickle.WriteData(AsByteSpan(Data).First(kUnit - 4));
  Inc(CurPayload, kUnit);
  EXPECT_EQ(kUnit * 2, Pickle.CapacityAfterHeader);
  EXPECT_EQ(CurPayload, Pickle.PayloadSize);
  { and a little, with which it doubles }
  Pickle.WriteData(AsByteSpan(Data).First(1));
  Inc(CurPayload, 8);
  EXPECT_EQ(kUnit * 4, Pickle.CapacityAfterHeader);
  EXPECT_EQ(CurPayload, Pickle.PayloadSize);
  Pickle.Free;
end;

procedure TestHeaderPadding;
const
  kMagic = $12345678;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  I: LongInt;
begin
  Pickle := TPickle.Create(SizeOf(TCustomHeader));
  Pickle.WriteInt(kMagic);
  { what is in the header must not reach what follows }
  PCustomHeader(Pickle.Header)^.Cookies[9] := 10;
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadInt(I));
  EXPECT_EQ(kMagic, I);
  Pickle.Free;
end;

{ a copy of one that uses the memory of another }
procedure TestEqualsOperator;
var Source, CopyRefsSourceBuffer, Copy_: TPickle;
begin
  Source := TPickle.Create;
  Source.WriteInt(1);
  CopyRefsSourceBuffer := TPickle.CreateWithUnownedBuffer(Source.AsBytes);
  Copy_ := TPickle.Create;
  Copy_.Assign(CopyRefsSourceBuffer);
  EXPECT_EQ(Source.Size, Copy_.Size);
  Source.Free;
  CopyRefsSourceBuffer.Free;
  Copy_.Free;
end;

{ lengths that would only fit if a calculation went wrong }
procedure TestEvilLengths;
var
  Source, Str16Pickle, BadLen: TPickle;
  Iter: TPickleIterator;
  Str: RawByteString;
  Str16: UnicodeString;
begin
  Source := TPickle.Create;
  Str := StringOfChar(AnsiChar('A'), 100000);
  Source.WriteData(AsByteSpan(Str));
  { so many letters would be twice as much }
  Iter := TPickleIterator.Create(Source);
  EXPECT_FALSE(Iter.ReadString16(Str16));
  { with one it must still go }
  Str16Pickle := TPickle.Create;
  Str16Pickle.WriteString16(u('A'));
  Iter := TPickleIterator.Create(Str16Pickle);
  EXPECT_TRUE(Iter.ReadString16(Str16));
  EXPECT_EQ(1, Length(Str16));
  { twice this is 0 in 32 bits }
  BadLen := TPickle.Create;
  BadLen.WriteInt(Low(LongInt));
  Iter := TPickleIterator.Create(BadLen);
  EXPECT_FALSE(Iter.ReadString16(Str16));
  Source.Free;
  Str16Pickle.Free;
  BadLen.Free;
end;

{ no bytes at all, which can be read too }
procedure TestZeroLength;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Data: TByteSpan;
begin
  Pickle := TPickle.Create;
  Pickle.WriteData(ByteSpan(nil, 0));
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadData(Data));
  EXPECT_TRUE(Data.Empty);
  Pickle.Free;
end;

{ bytes without a length before them }
procedure TestReadBytes;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Data, OutData: LongInt;
  Bytes: TByteSpan;
begin
  Pickle := TPickle.Create;
  Data := $7ABCD;
  Pickle.WriteBytes(ByteSpan(@Data, 4));
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadBytes(4, Bytes));
  Move(Bytes.Data^, OutData, 4);
  EXPECT_EQ(Data, OutData);
  Pickle.Free;
end;

{ a copy of one that is full has as much room, and not less }
procedure TestDeepCopyResize;
var Pickle, Pickle2: TPickle;
begin
  Pickle := TPickle.Create;
  { filled up to the last byte }
  while Pickle.CapacityAfterHeader <> Pickle.PayloadSize do Pickle.WriteBool(True);
  Pickle2 := TPickle.CreateCopy(Pickle);
  EXPECT_EQ(Pickle.CapacityAfterHeader, Pickle2.CapacityAfterHeader);
  Pickle.Free;
  Pickle2.Free;
end;

{ opens what only the class itself may call }
type
  TTestingPickle = class(TPickle)
    function Claim(Count: SizeInt): PByte;
  end;

function TTestingPickle.Claim(Count: SizeInt): PByte;
begin
  Result := ClaimBytes(Count);
end;

{ the bytes must not show what was in the memory before }
procedure TestClaimBytesInitialization;
var
  Pickle: TTestingPickle;
  Bytes: PByte;
  I: LongInt;
begin
  Pickle := TTestingPickle.Create;
  Bytes := Pickle.Claim(64);
  for I := 0 to 63 do EXPECT_EQ(0, Bytes[I]);
  Pickle.Free;
end;

{ room is taken first, and filled later }
procedure TestClaimBytes;
var
  Data: RawByteString;
  Pickle: TTestingPickle;
  Bytes: PByte;
  Iter: TPickleIterator;
  Len: LongWord;
  OutData: TByteSpan;
  I: LongInt;
begin
  Data := 'Hello, world!';
  Pickle := TTestingPickle.Create;
  { the length goes in front, as the reader needs it }
  Pickle.WriteUInt32(Length(Data));
  Bytes := Pickle.Claim(Length(Data));
  { something behind it, to see that the room was not too small }
  Pickle.WriteInt(42);
  Move(Pointer(Data)^, Bytes^, Length(Data));

  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadUInt32(Len));
  EXPECT_EQ(Length(Data), Len);
  EXPECT_TRUE(Iter.ReadBytes(Len, OutData));
  { what was filled in after the number behind it was written }
  EXPECT_EQ(Data, AsStringView(OutData));
  EXPECT_TRUE(Iter.ReadInt(I));
  EXPECT_EQ(42, I);
  Pickle.Free;
end;

{ the end is reached only when all three are read }
procedure TestReachedEnd;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  I, Value: LongInt;
begin
  Pickle := TPickle.Create;
  for I := 1 to 3 do Pickle.WriteInt(I);
  Iter := TPickleIterator.Create(Pickle);
  for I := 1 to 3 do
  begin
    EXPECT_FALSE(Iter.ReachedEnd);
    EXPECT_TRUE(Iter.ReadInt(Value));
    EXPECT_EQ(I, Value);
  end;
  EXPECT_TRUE(Iter.ReachedEnd);
  EXPECT_FALSE(Iter.ReadInt(Value));
  EXPECT_TRUE(Iter.ReachedEnd);
  Pickle.Free;
end;

{ something else than 0 and 1 }
procedure TestNonCanonicalBool;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  B: Boolean;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt($FF);
  Iter := TPickleIterator.Create(Pickle);
  { any other number than 0 counts as true, but becomes a proper one }
  EXPECT_TRUE(Iter.ReadBool(B));
  EXPECT_TRUE(B);
  EXPECT_EQ(1, Ord(B));
  Pickle.Free;
end;

{ what is read points into the pickle, and is no copy }
procedure TestReadDataAsSpan;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Data: TByteSpan;
begin
  Pickle := TPickle.Create;
  Pickle.WriteData(ByteSpan(@kWriteData, SizeOf(kWriteData)));
  Pickle.WriteData(ByteSpan(nil, 0));
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadData(Data));
  EXPECT_TRUE(SpansEqual(Data, ByteSpan(@kWriteData, SizeOf(kWriteData))));
  EXPECT_TRUE(Iter.ReadData(Data));
  EXPECT_TRUE(Data.Empty);
  EXPECT_FALSE(Iter.ReadData(Data));
  Pickle.Free;
end;

{ the same without a length in front, so the reader must know it }
procedure TestReadBytesAsSpan;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Data: TByteSpan;
begin
  Pickle := TPickle.Create;
  Pickle.WriteBytes(ByteSpan(@kWriteData, SizeOf(kWriteData)));
  Iter := TPickleIterator.Create(Pickle);
  EXPECT_TRUE(Iter.ReadBytes(SizeOf(kWriteData), Data));
  EXPECT_TRUE(SpansEqual(Data, ByteSpan(@kWriteData, SizeOf(kWriteData))));
  EXPECT_FALSE(Iter.ReadBytes(SizeOf(kWriteData), Data));
  Pickle.Free;
end;

{ ---- PickleIteratorTest ---- }

{ from bytes alone, without an object around them }
procedure TestWithData;
var
  Pickle: TPickle;
  Iter: TPickleIterator;
  Data: LongInt;
begin
  Pickle := TPickle.Create;
  Pickle.WriteInt(7);
  Iter := TPickleIterator.WithData(Pickle.AsBytes);
  EXPECT_FALSE(Iter.ReachedEnd);
  EXPECT_TRUE(Iter.ReadInt(Data));
  EXPECT_EQ(7, Data);
  Pickle.Free;
end;

{ bytes that are no pickle have nothing to read in them }
procedure ExpectNothingInData(Data: Pointer; Len: SizeInt);
var Iter: TPickleIterator;
begin
  Iter := TPickleIterator.WithData(ByteSpan(Data, Len));
  EXPECT_TRUE(Iter.ReachedEnd);
end;

{ the header says more than there is }
procedure TestWithDataBigSize;
begin
  ExpectNothingInData(@kTooBig, SizeOf(kTooBig));
end;

{ the length is that of what is behind the header, and not of all }
procedure TestWithDataSizeMatchingPayloadSizeInHeader;
const kBuffer: LongInt = 4;
begin
  ExpectNothingInData(@kBuffer, 4);
end;

procedure TestWithDataInvalidHeader;
{ the first is only a header that promises 100 bytes, the second not even a
  whole header }
const
  kHeader: LongWord = 100;
  kData: Word = 0;
begin
  ExpectNothingInData(@kHeader, 4);
  ExpectNothingInData(@kData, 2);
end;

{ the length in the header is not a multiple of 4 }
procedure TestWithDataUnalignedSize;
begin
  ExpectNothingInData(@kUnaligned, SizeOf(kUnaligned));
end;

procedure RegisterTests;
begin
  TEST('PickleTest', 'UnownedVsOwned', @TestUnownedVsOwned);
  TEST('PickleTest', 'EncodeDecode', @TestEncodeDecode);
  TEST('PickleTest', 'LongFrom64Bit', @TestLongFrom64Bit);
  TEST('PickleTest', 'SmallBuffer', @TestSmallBuffer);
  TEST('PickleTest', 'BigSize', @TestBigSize);
  TEST('PickleTest', 'CopyWithInvalidHeader', @TestCopyWithInvalidHeader);
  TEST('PickleTest', 'UnalignedSize', @TestUnalignedSize);
  TEST('PickleTest', 'ZeroLenStr', @TestZeroLenStr);
  TEST('PickleTest', 'ZeroLenStr16', @TestZeroLenStr16);
  TEST('PickleTest', 'BadLenStr', @TestBadLenStr);
  TEST('PickleTest', 'BadLenStr16', @TestBadLenStr16);
  TEST('PickleTest', 'PeekNext', @TestPeekNext);
  TEST('PickleTest', 'PeekNextOverflow', @TestPeekNextOverflow);
  TEST('PickleTest', 'ReadingTooMuchPreventsFutureReads', @TestReadingTooMuchPreventsFutureReads);
  TEST('PickleTest', 'NegativeLengthPreventsFutureReads', @TestNegativeLengthPreventsFutureReads);
  TEST('PickleTest', 'LongOverflowPreventsFutureReads', @TestLongOverflowPreventsFutureReads);
  TEST('PickleTest', 'Resize', @TestResize);
  TEST('PickleTest', 'HeaderPadding', @TestHeaderPadding);
  TEST('PickleTest', 'EqualsOperator', @TestEqualsOperator);
  TEST('PickleTest', 'EvilLengths', @TestEvilLengths);
  TEST('PickleTest', 'ZeroLength', @TestZeroLength);
  TEST('PickleTest', 'ReadBytes', @TestReadBytes);
  TEST('PickleTest', 'DeepCopyResize', @TestDeepCopyResize);
  TEST('PickleTest', 'ClaimBytesInitialization', @TestClaimBytesInitialization);
  TEST('PickleTest', 'ClaimBytes', @TestClaimBytes);
  TEST('PickleTest', 'ReachedEnd', @TestReachedEnd);
  TEST('PickleTest', 'NonCanonicalBool', @TestNonCanonicalBool);
  TEST('PickleTest', 'ReadDataAsSpan', @TestReadDataAsSpan);
  TEST('PickleTest', 'ReadBytesAsSpan', @TestReadBytesAsSpan);
  TEST('PickleIteratorTest', 'WithData', @TestWithData);
  TEST('PickleIteratorTest', 'WithDataBigSize', @TestWithDataBigSize);
  TEST('PickleIteratorTest', 'WithDataSizeMatchingPayloadSizeInHeader', @TestWithDataSizeMatchingPayloadSizeInHeader);
  TEST('PickleIteratorTest', 'WithDataInvalidHeader', @TestWithDataInvalidHeader);
  TEST('PickleIteratorTest', 'WithDataUnalignedSize', @TestWithDataUnalignedSize);
end;

end.
