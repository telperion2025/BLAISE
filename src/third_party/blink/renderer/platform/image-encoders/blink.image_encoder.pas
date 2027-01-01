{ blink.image_encoder - makes files of pictures, as PNG or JPEG. After Chromium 150's
  third_party/blink/renderer/platform/image-encoders/image_encoder.*. Copyright 2008, 2010 Google Inc., The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is different here:
  - The encoders are written new, from the specifications of PNG and of JPEG (ITU T.81), with the example tables of its
    annex K. Colours in a JPEG are not kept at half the size.
  - There is no WebP. }
unit blink.image_encoder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses skia.pixmap;

type
  TImageEncoding = (kPngEncoding, kJpegEncoding);

{ Quality from 0 to 1 counts only for JPEG, which has no alpha: behind it is black. Empty if there are no pixels }
function EncodeImage(const Pixels: TSkPixmap; Encoding: TImageEncoding; Quality: Double): RawByteString;
{ Red, green, blue and alpha of a pixel, one byte each. The picture has the colours multiplied with alpha, which files
  and scripts do not want. }
procedure Unpremultiply(Color: TSkPMColor; Dst: PByte); inline;

implementation

uses Math, zlib.zutil, zlib.deflate;

{$Q-}{$R-}

procedure Unpremultiply(Color: TSkPMColor; Dst: PByte);
var
  Alpha: LongWord;
  Scale: Single;

  { This is the arithmetic of Skia with single numbers, so that the bytes are the same. }
  function Channel(Shift: LongInt): Byte; inline;
  begin
    Result := Min(255, Trunc((((Color shr Shift) and $FF) * Single(1 / 255)) * Scale * 255 + 0.5));
  end;

begin
  Alpha := Color shr 24;
  { Nearly all pixels are opaque: nothing has to be worked out. }
  if Alpha = 255 then
  begin
    Dst[0] := Byte(Color shr 16);
    Dst[1] := Byte(Color shr 8);
    Dst[2] := Byte(Color);
  end
  else if Alpha = 0 then
  begin
    Dst[0] := 0;
    Dst[1] := 0;
    Dst[2] := 0;
  end
  else
  begin
    Scale := 1 / (Alpha * Single(1 / 255));
    Dst[0] := Channel(16);
    Dst[1] := Channel(8);
    Dst[2] := Channel(0);
  end;
  Dst[3] := Alpha;
end;

{ Numbers in a PNG have the highest byte first. }
function BigEndian(Value: LongWord): RawByteString;
begin
  Result := AnsiChar(Value shr 24) + AnsiChar(Value shr 16) + AnsiChar(Value shr 8) + AnsiChar(Value);
end;

{ --- PNG --- }

{ A PNG is made of such pieces: the length, a name, the data and a check sum over the last two. }
function Chunk(const Name, Data: RawByteString): RawByteString;
var
  Body: RawByteString;
begin
  Body := Name + Data;
  Result := BigEndian(Length(Data)) + Body + BigEndian(crc32(0, PByte(Body), Length(Body)));
end;

{ A picture without a palette: eight bits for each colour, and alpha only if there is some. }
function EncodePng(const Pixels: TSkPixmap): RawByteString;
const
  kSignature: RawByteString = #137'PNG'#13#10#26#10;
  kSubFilter = 1;
var
  Raw, Packed_: RawByteString;
  Step, X, Y, I: LongInt;
  P: PByte;
  Now_, Before: array[0..3] of Byte;
  Size: SizeInt;
begin
  Step := 4;
  if Pixels.IsOpaque then
    Step := 3;
  { Before it is packed: each line has a byte in front that says how it was changed. }
  SetLength(Raw, SizeInt(Pixels.Height) * (1 + SizeInt(Pixels.Width) * Step));
  P := PByte(Raw);
  for Y := 0 to Pixels.Height - 1 do
  begin
    { Each pixel is written as its difference to the one on its left. In drawings those are mostly zeros, which pack
      well. }
    P^ := kSubFilter;
    Inc(P);
    FillChar(Before, SizeOf(Before), 0);
    for X := 0 to Pixels.Width - 1 do
    begin
      Unpremultiply(Pixels.Addr32(X, Y)^, @Now_[0]);
      for I := 0 to Step - 1 do
        P[I] := Byte(Now_[I] - Before[I]);
      Inc(P, Step);
      Before := Now_;
    end;
  end;
  { Packed as zlib does it, rather fast than small. }
  Size := compressBound(Length(Raw));
  SetLength(Packed_, Size);
  compress2(PByte(Packed_), Size, PByte(Raw), Length(Raw), 3);
  SetLength(Packed_, Size);
  { The head: size, bits, kind of colours. }
  Result := BigEndian(Pixels.Width) + BigEndian(Pixels.Height) + #8;
  if Step = 3 then
    Result := Result + #2#0#0#0
  else
    Result := Result + #6#0#0#0;
  Result := kSignature + Chunk('IHDR', Result) + Chunk('IDAT', Packed_) + Chunk('IEND', '');
end;

{ --- JPEG --- }

const
  { The order in which the 64 numbers of a block are written: from the coarse ones to the fine ones, so that the zeros
    come together at the end. }
  kZigZag: array[0..63] of Byte = (0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41,
    34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45,
    38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63);
  { By how much each of the 64 numbers is divided at a quality of 50. The finer something is, the less the eye sees of
    it. }
  kQuantization: array[0..1, 0..63] of Byte = ((16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, 14, 13,
    16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62, 18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104,
    113, 92, 49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99), (17, 18, 24, 47, 99, 99, 99, 99,
    18, 21, 26, 66, 99, 99, 99, 99, 24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99));

type
  { The bits that stand for a value. Frequent values have short ones. }
  TCode = record
    Bits: Word;
    Length: Byte;
  end;
  TCodeTable = array[Byte] of TCode;

  { how many codes there are of each length, and what they stand for }
  THuffmanTable = record
    Counts, Values: RawByteString;
    Codes: TCodeTable;
  end;

  { Collects bits and writes them as bytes. }
  TJpegWriter = record
    Data: RawByteString;
    Size: SizeInt;
    Bits: LongWord;
    BitCount: LongInt;
    procedure PutByte(B: Byte);
    procedure Put(const S: RawByteString);
    procedure PutBits(const Code: TCode);
    procedure Flush;
  end;

var
  { of brightness and colours: for the first number, and for the others }
  Huffman: array[0..1, 0..1] of THuffmanTable;
  Cosines: array[0..7, 0..7] of Single;
  AreTablesReady: Boolean;

{ From how many codes there are of each length follows what they are: they are counted up, and doubled from one length
  to the next. }
procedure MakeTable(out T: THuffmanTable; const Counts, Values: RawByteString);
var
  Length_, I, Next: LongInt;
  Code: Word;
begin
  T.Counts := Counts;
  T.Values := Values;
  FillChar(T.Codes, SizeOf(T.Codes), 0);
  Code := 0;
  Next := 1;
  for Length_ := 1 to 16 do
  begin
    for I := 1 to Ord(Counts[Length_]) do
    begin
      T.Codes[Ord(Values[Next])].Bits := Code;
      T.Codes[Ord(Values[Next])].Length := Length_;
      Inc(Code);
      Inc(Next);
    end;
    Code := Code shl 1;
  end;
end;

{ The tables below are written with two digits for each byte. }
function BytesOfHex(const S: RawByteString): RawByteString;
var
  I: LongInt;

  function Digit(C: AnsiChar): LongInt;
  begin
    Result := Pos(C, '0123456789ABCDEF') - 1;
  end;

begin
  SetLength(Result, Length(S) div 2);
  for I := 1 to Length(Result) do
    Result[I] := AnsiChar(Digit(S[2 * I - 1]) * 16 + Digit(S[2 * I]));
end;

{ The example tables that the specification gives, which nearly all programs use. Made once. }
procedure MakeTables;
const
  kFirstValues = '000102030405060708090A0B';
var
  X, U: LongInt;
  Scale: Double;
begin
  AreTablesReady := True;
  MakeTable(Huffman[0, 0], BytesOfHex('00010501010101010100000000000000'), BytesOfHex(kFirstValues));
  MakeTable(Huffman[1, 0], BytesOfHex('00030101010101010101010000000000'), BytesOfHex(kFirstValues));
  MakeTable(Huffman[0, 1], BytesOfHex('0002010303020403050504040000017D'),
    BytesOfHex('01020300041105122131410613516107227114328191A1082342B1C11552D1F02433627282090A161718191A25262728292A' +
    '3435363738393A434445464748494A535455565758595A636465666768696A737475767778797A838485868788898A9293949596979899' +
    '9AA2A3A4A5A6A7A8A9AAB2B3B4B5B6B7B8B9BAC2C3C4C5C6C7C8C9CAD2D3D4D5D6D7D8D9DAE1E2E3E4E5E6E7E8E9EAF1F2F3F4F5F6F7F8' +
    'F9FA'));
  MakeTable(Huffman[1, 1], BytesOfHex('00020102040403040705040400010277'),
    BytesOfHex('0001020311040521310612415107617113223281081442' + '91A1B1C109233352F0156272D10A162434E125F11718191A' +
    '262728292A35363738393A434445464748494A535455565758595A636465666768696A737475767778797A82838485868788898A929394' +
    '95969798999AA2A3A4A5A6A7A8A9AAB2B3B4B5B6B7B8B9BAC2C3C4C5C6C7C8C9CAD2D3D4D5D6D7D8D9DAE2E3E4E5E6E7E8E9EAF2F3F4F5' +
    'F6F7F8F9FA'));
  { How much of each of eight waves there is at each of eight places. }
  for U := 0 to 7 do
  begin
    Scale := 0.5;
    if U = 0 then
      Scale := Sqrt(0.125);
    for X := 0 to 7 do
      Cosines[U, X] := Scale * Cos((2 * X + 1) * U * Pi / 16);
  end;
end;

{ The text grows by doubling, so that not every byte moves everything. }
procedure TJpegWriter.PutByte(B: Byte);
begin
  if Size = Length(Data) then
    SetLength(Data, Size * 2 + 4096);
  Inc(Size);
  Data[Size] := AnsiChar(B);
end;

procedure TJpegWriter.Put(const S: RawByteString);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    PutByte(Ord(S[I]));
end;

{ Adds the bits of a code behind the others, and writes all bytes that are full. }
procedure TJpegWriter.PutBits(const Code: TCode);
var
  B: Byte;
begin
  Bits := (Bits shl Code.Length) or (Code.Bits and ((1 shl Code.Length) - 1));
  Inc(BitCount, Code.Length);
  while BitCount >= 8 do
  begin
    B := Byte(Bits shr (BitCount - 8));
    PutByte(B);
    { This byte begins a mark, so within a picture a zero follows it. }
    if B = $FF then
      PutByte(0);
    Dec(BitCount, 8);
  end;
end;

{ Fills the last byte with ones. }
procedure TJpegWriter.Flush;
var
  Rest: TCode;
begin
  Rest.Length := (8 - BitCount) and 7;
  Rest.Bits := (1 shl Rest.Length) - 1;
  PutBits(Rest);
end;

{ How many bits a number needs, and which: negative ones are written with a zero in front. }
function CodeOfNumber(Value: LongInt): TCode;
var
  Size: LongInt;
begin
  Size := Abs(Value);
  Result.Length := 0;
  while Size > 0 do
  begin
    Inc(Result.Length);
    Size := Size shr 1;
  end;
  if Value < 0 then
    Value := Value + (1 shl Result.Length) - 1;
  Result.Bits := Value;
end;

{ Each block of 8 by 8 pixels goes through three steps: brightness and colours are taken apart, each of them becomes a
  sum of waves, and those are rounded, more roughly the lower the quality is. What is left is written with short codes.
  }
function EncodeJpeg(const Pixels: TSkPixmap; Quality: LongInt): RawByteString;
type
  TBlock = array[0..63] of Single;
var
  Writer: TJpegWriter;
  Steps: array[0..1, 0..63] of LongInt;
  Last: array[0..2] of LongInt;
  Blocks: array[0..2] of TBlock;
  Scale, Table, I, X, Y, Row, Column: LongInt;
  Color: TSkPMColor;
  R, G, B: Single;

  { Writes a table of codes into the file, as a reader needs it. }
  procedure PutTable(const T: THuffmanTable; Kind: Byte);
  begin
    Writer.Put(#$FF#$C4 + AnsiChar((19 + Length(T.Values)) shr 8) + AnsiChar(19 + Length(T.Values)) + AnsiChar(Kind) +
      T.Counts + T.Values);
  end;

  { Writes one block of one channel: 0 is brightness, 1 and 2 are the colours. }
  procedure PutBlock(var Block: TBlock; Channel: LongInt);
  var
    Half: TBlock;
    Numbers: array[0..63] of LongInt;
    U, V, K, Which, Zeros: LongInt;
    Sum: Single;
    Code: TCode;
  begin
    Which := Min(Channel, 1);
    { First the waves along the lines, then those along the columns, and the result is divided and rounded. }
    for V := 0 to 7 do
      for U := 0 to 7 do
      begin
        Sum := 0;
        for K := 0 to 7 do
          Sum := Sum + Block[V * 8 + K] * Cosines[U, K];
        Half[V * 8 + U] := Sum;
      end;
    for V := 0 to 7 do
      for U := 0 to 7 do
      begin
        Sum := 0;
        for K := 0 to 7 do
          Sum := Sum + Half[K * 8 + U] * Cosines[V, K];
        Numbers[V * 8 + U] := Round(Sum / Steps[Which, V * 8 + U]);
      end;
    { The first number is the mean of the block, and written as the difference to that of the block before. }
    Code := CodeOfNumber(Numbers[0] - Last[Channel]);
    Last[Channel] := Numbers[0];
    Writer.PutBits(Huffman[Which, 0].Codes[Code.Length]);
    Writer.PutBits(Code);
    { All others: how many zeros are in front of a number, and how long it is, share one code. The number follows. }
    Zeros := 0;
    for K := 1 to 63 do
    begin
      if Numbers[kZigZag[K]] = 0 then
      begin
        Inc(Zeros);
        Continue;
      end;
      { A code of its own for sixteen zeros. }
      while Zeros > 15 do
      begin
        Writer.PutBits(Huffman[Which, 1].Codes[$F0]);
        Dec(Zeros, 16);
      end;
      Code := CodeOfNumber(Numbers[kZigZag[K]]);
      Writer.PutBits(Huffman[Which, 1].Codes[Zeros * 16 + Code.Length]);
      Writer.PutBits(Code);
      Zeros := 0;
    end;
    { Only zeros to the end: one code says so. }
    if Zeros > 0 then
      Writer.PutBits(Huffman[Which, 1].Codes[0]);
  end;

begin
  if not AreTablesReady then
    MakeTables;
  { From the quality to a factor in percent, as the library that everybody uses does it. }
  Quality := EnsureRange(Quality, 1, 100);
  if Quality < 50 then
    Scale := 5000 div Quality
  else
    Scale := 200 - Quality * 2;
  Writer := Default(TJpegWriter);
  { Now the file: its beginning, the two tables by which numbers are divided, the size, the codes, and the picture. }
  Writer.Put(#$FF#$D8#$FF#$E0#0#16'JFIF'#0#1#1#0#0#1#0#1#0#0);
  for Table := 0 to 1 do
  begin
    Writer.Put(#$FF#$DB#0#67 + AnsiChar(Table));
    for I := 0 to 63 do
      Steps[Table, I] := EnsureRange((kQuantization[Table, I] * Scale + 50) div 100, 1, 255);
    for I := 0 to 63 do
      Writer.PutByte(Steps[Table, kZigZag[I]]);
  end;
  Writer.Put(#$FF#$C0#0#17#8 + AnsiChar(Pixels.Height shr 8) + AnsiChar(Pixels.Height) + AnsiChar(Pixels.Width shr 8) +
    AnsiChar(Pixels.Width) + #3#1#$11#0#2#$11#1#3#$11#1);
  for Table := 0 to 1 do
  begin
    PutTable(Huffman[Table, 0], Table);
    PutTable(Huffman[Table, 1], $10 + Table);
  end;
  Writer.Put(#$FF#$DA#0#12#3#1#0#2#$11#3#$11#0#63#0);
  FillChar(Last, SizeOf(Last), 0);
  { Block by block. Beyond the edge the last pixel goes on. }
  Row := 0;
  while Row < Pixels.Height do
  begin
    Column := 0;
    while Column < Pixels.Width do
    begin
      for Y := 0 to 7 do
        for X := 0 to 7 do
        begin
          Color := Pixels.Addr32(Min(Column + X, Pixels.Width - 1), Min(Row + Y, Pixels.Height - 1))^;
          R := (Color shr 16) and $FF;
          G := (Color shr 8) and $FF;
          B := Color and $FF;
          I := Y * 8 + X;
          { Brightness, and how much bluer and redder it is than grey. }
          Blocks[0][I] := 0.299 * R + 0.587 * G + 0.114 * B - 128;
          Blocks[1][I] := -0.168736 * R - 0.331264 * G + 0.5 * B;
          Blocks[2][I] := 0.5 * R - 0.418688 * G - 0.081312 * B;
        end;
      for I := 0 to 2 do
        PutBlock(Blocks[I], I);
      Inc(Column, 8);
    end;
    Inc(Row, 8);
  end;
  Writer.Flush;
  Writer.Put(#$FF#$D9);
  SetLength(Writer.Data, Writer.Size);
  Result := Writer.Data;
end;

{ Quality goes from 0 to 1 here, and from 1 to 100 in a JPEG. }
function EncodeImage(const Pixels: TSkPixmap; Encoding: TImageEncoding; Quality: Double): RawByteString;
begin
  Result := '';
  if (Pixels.Width <= 0) or (Pixels.Height <= 0) then
    Exit;
  if Encoding = kPngEncoding then
    Result := EncodePng(Pixels)
  else
    Result := EncodeJpeg(Pixels, Trunc(Quality * 100 + 0.5));
end;

end.
