{ woff2.woff2_dec - makes a plain font file out of one that is packed as WOFF2.
  After third_party/woff2/src/woff2_dec.cc, variable_length.cc and
  table_tags.cc as they are in Chromium 150. Copyright (c) 2013-2017 by the
  WOFF2 Authors. Pascal version copyright (c) 2026 Andrew Christison. MIT licence,
  see licences/woff2.txt.

  What is different here:
  - A reader that is at its end gives zeros and remembers that it failed. It is
    asked for that at the end of each step, and not at each number. }
unit woff2.woff2_dec;

{$mode delphi}{$H+}{$pointermath on}
{ sums of tables wrap around }
{$Q-}{$R-}

interface

uses SysUtils;

const
  { wOF2, as a number }
  kWoff2Signature = $774F4632;

{ False if it is damaged }
function ConvertWOFF2ToTTF(const Data: TBytes; out Font: TBytes): Boolean;

implementation

uses brotli.decode;

{ the names of tables that need only a number in the file }
const
  kKnownTags: array[0..62] of array[0..3] of AnsiChar = ('cmap', 'head', 'hhea', 'hmtx', 'maxp', 'name', 'OS/2',
    'post', 'cvt ', 'fpgm', 'glyf', 'loca', 'prep', 'CFF ', 'VORG', 'EBDT', 'EBLC', 'gasp', 'hdmx', 'kern', 'LTSH',
    'PCLT', 'VDMX', 'vhea', 'vmtx', 'BASE', 'GDEF', 'GPOS', 'GSUB', 'EBSC', 'JSTF', 'MATH', 'CBDT', 'CBLC', 'COLR',
    'CPAL', 'SVG ', 'sbix', 'acnt', 'avar', 'bdat', 'bloc', 'bsln', 'cvar', 'fdsc', 'feat', 'fmtx', 'fvar', 'gvar',
    'hsty', 'just', 'lcar', 'mort', 'morx', 'opbd', 'prop', 'trak', 'Zapf', 'Silf', 'Glat', 'Gloc', 'Feat', 'Sill');

  { the tables that are treated in a special way }
  kGlyf = $676C7966;
  kLoca = $6C6F6361;
  kHead = $68656164;
  kHhea = $68686561;
  kHmtx = $686D7478;
  kCollection = $74746366;

  { more than this is an attempt to fill the memory }
  kMaxPlausibleCompressionRatio = 100;
  kMaxSize = 128 * 1024 * 1024;

  { the flags of a point in the finished font }
  kGlyfOnCurve = 1;
  kGlyfXShort = 2;
  kGlyfYShort = 4;
  kGlyfRepeat = 8;
  kGlyfThisXIsSame = 16;
  kGlyfThisYIsSame = 32;
  kOverlapSimple = 64;

  { and those of a component }
  kArgumentsAreWords = 1;
  kHasScale = 1 shl 3;
  kMoreComponents = 1 shl 5;
  kHasXAndYScale = 1 shl 6;
  kHasTwoByTwo = 1 shl 7;
  kHasInstructions = 1 shl 8;

{ reads numbers with the highest byte first }
type
  TReader = record
    Data: PByte;
    Length, Offset: SizeInt;
    Failed: Boolean;
    class function Create(AData: PByte; ALength: SizeInt): TReader; static;
    { the next Count bytes, or nil if there are not so many }
    function Take(Count: SizeInt): PByte;
    function U8: Byte;
    function U16: Word;
    function U32: LongWord;
    { a number up to 65535 in one to three bytes; and one with 7 bits in each byte }
    function Short255: LongWord;
    function Base128: LongWord;
  end;

  { the finished font grows here }
  TWriter = record
    Bytes: TBytes;
    Size: SizeInt;
    procedure Room(Count: SizeInt);
    procedure Put(const Source; Count: SizeInt);
    procedure PutU16(Value: LongWord);
    procedure PutU32(Value: LongWord);
    procedure SetU16(At: SizeInt; Value: LongWord);
    procedure SetU32(At: SizeInt; Value: LongWord);
    { with zeros up to a multiple of 4 }
    procedure Pad;
    { of four bytes at a time, as numbers }
    function Sum(From, Count: SizeInt): LongWord;
  end;

  { where a table is in the packed file, and where in the finished one }
  TTable = record
    Tag, SourceOffset, SourceLength, Offset, Length, Checksum: LongWord;
    IsTransformed, IsDone: Boolean;
  end;

  { one of a collection, or the only one }
  TOneFont = record
    Flavor: LongWord;
    Tables: TArray<LongInt>;
    { where its table of tables is }
    Directory: SizeInt;
    { they are in the order of the tags }
    procedure Add(const All: TArray<TTable>; Index: LongInt);
  end;

  TPoint = record
    X, Y: LongInt;
    IsOnCurve: Boolean;
  end;

  { all that is known while the font is being made }
  TConverter = record
    Source: TReader;
    Unpacked: TBytes;
    Target: TWriter;
    Tables: TArray<TTable>;
    { in the order in which they are written }
    Fonts: TArray<TOneFont>;
    { of the font that is being written }
    GlyphCount, LongLoca, HMetricCount: LongInt;
    XMins: TArray<SmallInt>;
    Points: TArray<TPoint>;
    function ReadHeader: Boolean;
    function ReadCollection: Boolean;
    procedure WriteHeaders;
    function WriteGlyphs(var Glyf, Loca: TTable): Boolean;
    function WriteMetrics(var Table: TTable): Boolean;
    function ReadPoints(var Flags, Triplets: TReader; Count: LongInt): Boolean;
    procedure WritePoints(Count: LongInt; HasOverlap: Boolean);
    function WriteFont(const One: TOneFont): Boolean;
    function Run: Boolean;
  end;

{ TReader }

class function TReader.Create(AData: PByte; ALength: SizeInt): TReader;
begin
  Result.Data := AData;
  Result.Length := ALength;
  Result.Offset := 0;
  Result.Failed := False;
end;

function TReader.Take(Count: SizeInt): PByte;
begin
  { beyond the end: from now on it has failed }
  if (Count < 0) or (Count > Length - Offset) then
  begin
    Failed := True;
    Offset := Length;
    Exit(nil);
  end;
  Result := Data + Offset;
  Inc(Offset, Count);
end;

function TReader.U8: Byte;
var P: PByte;
begin
  P := Take(1);
  if P = nil then Result := 0 else Result := P^;
end;

function TReader.U16: Word;
var P: PByte;
begin
  P := Take(2);
  if P = nil then Result := 0 else Result := P[0] shl 8 or P[1];
end;

function TReader.U32: LongWord;
begin
  Result := LongWord(U16) shl 16;
  Result := Result or U16;
end;

function TReader.Short255: LongWord;
var Code: Byte;
begin
  Code := U8;
  case Code of
    { three of the numbers of a byte mean that more follows }
    253: Result := U16;
    254: Result := U8 + 2 * 253;
    255: Result := U8 + 253;
    else Result := Code;
  end;
end;

function TReader.Base128: LongWord;
var I: LongInt; Code: Byte;
begin
  Result := 0;
  { 7 bits in each byte, and the highest one says that more follow }
  for I := 0 to 4 do
  begin
    Code := U8;
    { it may not begin with nothing, and must fit into 32 bits }
    if (I = 0) and (Code = $80) or (Result and $FE000000 <> 0) then Break;
    Result := Result shl 7 or Code and $7F;
    if Code and $80 = 0 then Exit;
  end;
  Failed := True;
end;

{ TWriter }

procedure TWriter.Room(Count: SizeInt);
begin
  { half as much again, so that it grows seldom }
  if Size + Count > Length(Bytes) then SetLength(Bytes, (Size + Count) * 3 div 2 + 1024);
end;

procedure TWriter.Put(const Source; Count: SizeInt);
begin
  if Count = 0 then Exit;
  Room(Count);
  Move(Source, Bytes[Size], Count);
  Inc(Size, Count);
end;

{ room first, and then the number }
procedure TWriter.PutU16(Value: LongWord);
begin
  Room(2);
  Inc(Size, 2);
  SetU16(Size - 2, Value);
end;

procedure TWriter.PutU32(Value: LongWord);
begin
  Room(4);
  Inc(Size, 4);
  SetU32(Size - 4, Value);
end;

procedure TWriter.SetU16(At: SizeInt; Value: LongWord);
begin
  Bytes[At] := Byte(Value shr 8);
  Bytes[At + 1] := Byte(Value);
end;

procedure TWriter.SetU32(At: SizeInt; Value: LongWord);
begin
  SetU16(At, Value shr 16);
  SetU16(At + 2, Value and $FFFF);
end;

procedure TWriter.Pad;
const kZeros: LongWord = 0;
begin
  { the zeros up to the next multiple of 4 }
  Put(kZeros, (4 - Size and 3) and 3);
end;

function TWriter.Sum(From, Count: SizeInt): LongWord;
var I: SizeInt;
begin
  Result := 0;
  { each byte goes to its place in a number of four }
  for I := 0 to Count - 1 do Inc(Result, LongWord(Bytes[From + I]) shl ((3 - I and 3) * 8));
end;

{ TOneFont }

procedure TOneFont.Add(const All: TArray<TTable>; Index: LongInt);
var Place: LongInt;
begin
  { its place, from the end on }
  Place := Length(Tables);
  while (Place > 0) and (All[Tables[Place - 1]].Tag > All[Index].Tag) do Dec(Place);
  Insert(Index, Tables, Place);
end;

{ TConverter }

function Round4(Value: QWord): QWord; inline;
begin
  Result := (Value + 3) and not QWord(3);
end;

function TConverter.ReadHeader: Boolean;
var
  Flavor, CompressedLength, MetaOffset, MetaLength, PrivateOffset, PrivateLength, Size: LongWord;
  Unpacked_: SizeUInt;
  Total: QWord;
  I, Count: LongInt;
  Flags, Version: Byte;
  Table: TTable;
  Packed_: PByte;
begin
  Result := False;
  { the header: what it is, how long, and how many tables }
  if Source.U32 <> kWoff2Signature then Exit;
  Flavor := Source.U32;
  if Source.U32 <> LongWord(Source.Length) then Exit;
  Count := Source.U16;
  if Count = 0 then Exit;
  { reserved, and the size that is only a hint }
  Source.Take(6);
  { the length of the packed data, and where the two texts behind it are }
  CompressedLength := Source.U32;
  Source.Take(4);
  MetaOffset := Source.U32;
  MetaLength := Source.U32;
  Source.U32;
  PrivateOffset := Source.U32;
  PrivateLength := Source.U32;
  if Source.Failed then Exit;
  SetLength(Tables, Count);
  { the packed tables stand one behind the other }
  Total := 0;
  for I := 0 to Count - 1 do
  begin
    Table := Default(TTable);
    Flags := Source.U8;
    { a well known table has a number, any other its name }
    if Flags and $3F = $3F then Table.Tag := Source.U32
    else Table.Tag := BEtoN(PLongWord(@kKnownTags[Flags and $3F])^);
    Version := Flags shr 6;
    { for these two, 0 is the one that changes them }
    if (Table.Tag = kGlyf) or (Table.Tag = kLoca) then Table.IsTransformed := Version = 0
    else Table.IsTransformed := Version <> 0;
    { the length of the finished table, and that of the packed one if it is
      another }
    Table.Length := Source.Base128;
    Table.SourceLength := Table.Length;
    if Table.IsTransformed then
    begin
      Table.SourceLength := Source.Base128;
      { loca is made from glyf, so there is nothing of it here }
      if (Table.Tag = kLoca) and (Table.SourceLength <> 0) then Exit;
    end;
    Table.SourceOffset := LongWord(Total);
    Inc(Total, Table.SourceLength);
    if Source.Failed or (Total > kMaxSize) then Exit;
    Tables[I] := Table;
  end;
  { which table belongs to which font }
  if Flavor = kCollection then
  begin
    if not ReadCollection then Exit;
  end
  { or all belong to the only one }
  else
  begin
    SetLength(Fonts, 1);
    Fonts[0].Flavor := Flavor;
    for I := 0 to Count - 1 do Fonts[0].Add(Tables, I);
  end;
  { all parts must be there, and nothing between them }
  Packed_ := Source.Take(CompressedLength);
  if Packed_ = nil then Exit;
  Total := Round4(Source.Offset);
  if Total > QWord(Source.Length) then Exit;
  { the text about the font }
  if MetaOffset <> 0 then
  begin
    if (Total <> MetaOffset) or (QWord(MetaOffset) + MetaLength > QWord(Source.Length)) then Exit;
    Total := Round4(QWord(MetaOffset) + MetaLength);
  end;
  { and the data only its maker knows }
  if PrivateOffset <> 0 then
  begin
    if (Total <> PrivateOffset) or (QWord(PrivateOffset) + PrivateLength > QWord(Source.Length)) then Exit;
    Total := Round4(QWord(PrivateOffset) + PrivateLength);
  end;
  if Total <> Round4(Source.Length) then Exit;
  { how large the tables are together }
  Size := Tables[Count - 1].SourceOffset + Tables[Count - 1].SourceLength;
  if (Size = 0) or (Size / Source.Length > kMaxPlausibleCompressionRatio) then Exit;
  SetLength(Unpacked, Size);
  Unpacked_ := Size;
  { one packed stream holds them all }
  Result := (BrotliDecoderDecompress(CompressedLength, Packed_, Unpacked_, @Unpacked[0]) =
    BROTLI_DECODER_RESULT_SUCCESS) and (Unpacked_ = Size);
end;

function TConverter.ReadCollection: Boolean;
var Version, Count, Index: LongWord; I, J, Glyf, Loca: LongInt;
begin
  Result := False;
  Version := Source.U32;
  { the two versions a collection can have }
  if (Version <> $10000) and (Version <> $20000) then Exit;
  Count := Source.Short255;
  if Source.Failed or (Count = 0) then Exit;
  SetLength(Fonts, Count);
  { each font has a list of the tables it uses }
  for I := 0 to High(Fonts) do
  begin
    Count := Source.Short255;
    Fonts[I].Flavor := Source.U32;
    if Source.Failed or (Count = 0) then Exit;
    Glyf := 0;
    Loca := 0;
    for J := 1 to Count do
    begin
      { the number of a table in the common list }
      Index := Source.Short255;
      if Source.Failed or (Index >= LongWord(Length(Tables))) then Exit;
      Fonts[I].Add(Tables, Index);
      if Tables[Index].Tag = kGlyf then Glyf := Index;
      if Tables[Index].Tag = kLoca then Loca := Index;
    end;
    { glyf and loca belong together, and must stand side by side }
    if ((Glyf > 0) or (Loca > 0)) and (Loca - Glyf <> 1) then Exit;
  end;
  Result := True;
end;

procedure TConverter.WriteHeaders;
var I, J, Count, Log: LongInt; Starts: SizeInt;
begin
  Starts := 0;
  { a collection has a list of places before its fonts }
  if Length(Fonts) > 1 then
  begin
    Target.PutU32(kCollection);
    Target.PutU32($10000);
    Target.PutU32(Length(Fonts));
    Starts := Target.Size;
    for I := 0 to High(Fonts) do Target.PutU32(0);
  end;
  for I := 0 to High(Fonts) do
  begin
    if Starts > 0 then Target.SetU32(Starts + I * 4, Target.Size);
    Count := Length(Fonts[I].Tables);
    { numbers for a binary search }
    Log := 0;
    while 2 shl Log <= Count do Inc(Log);
    Target.PutU32(Fonts[I].Flavor);
    Target.PutU16(Count);
    Target.PutU16(16 shl Log);
    Target.PutU16(Log);
    Target.PutU16(Count * 16 - 16 shl Log);
    { the entries are filled in when the tables are written }
    Fonts[I].Directory := Target.Size;
    for J := 0 to Count - 1 do
    begin
      Target.PutU32(Tables[Fonts[I].Tables[J]].Tag);
      Target.PutU32(0);
      Target.PutU32(0);
      Target.PutU32(0);
    end;
  end;
end;

function TConverter.ReadPoints(var Flags, Triplets: TReader; Count: LongInt): Boolean;
var
  Signs, Data: PByte;
  I, X, Y, DX, DY, Flag, Size, Rest: LongInt;

  { the lowest bit is the sign: 1 is plus }
  function Signed(Bit, Value: LongInt): LongInt; inline;
  begin
    if Bit and 1 <> 0 then Result := Value else Result := -Value;
  end;

begin
  Result := False;
  { one byte for each point, that says how its distance is packed }
  Signs := Flags.Take(Count);
  if Signs = nil then Exit;
  if Length(Points) < Count then SetLength(Points, Count);
  X := 0;
  Y := 0;
  for I := 0 to Count - 1 do
  begin
    { the kind of the packing: 1 to 4 bytes follow }
    Flag := Signs[I] and $7F;
    if Flag < 84 then Size := 1
    else if Flag < 120 then Size := 2
    else if Flag < 124 then Size := 3
    else Size := 4;
    Data := Triplets.Take(Size);
    if Data = nil then Exit;
    { straight up or down }
    if Flag < 10 then
    begin
      DX := 0;
      DY := Signed(Flag, (Flag and 14) shl 7 + Data[0]);
    end
    { level }
    else if Flag < 20 then
    begin
      DX := Signed(Flag, ((Flag - 10) and 14) shl 7 + Data[0]);
      DY := 0;
    end
    { both are small, with 4 bits in the byte }
    else if Flag < 84 then
    begin
      Rest := Flag - 20;
      DX := Signed(Flag, 1 + Rest and $30 + Data[0] shr 4);
      DY := Signed(Flag shr 1, 1 + (Rest and $0C) shl 2 + Data[0] and $0F);
    end
    { both have a byte, and a bit or two more }
    else if Flag < 120 then
    begin
      Rest := Flag - 84;
      DX := Signed(Flag, 1 + (Rest div 12) shl 8 + Data[0]);
      DY := Signed(Flag shr 1, 1 + ((Rest mod 12) shr 2) shl 8 + Data[1]);
    end
    { 12 bits for each }
    else if Flag < 124 then
    begin
      DX := Signed(Flag, Data[0] shl 4 + Data[1] shr 4);
      DY := Signed(Flag shr 1, (Data[1] and $0F) shl 8 + Data[2]);
    end
    { 16 bits for each }
    else
    begin
      DX := Signed(Flag, Data[0] shl 8 + Data[1]);
      DY := Signed(Flag shr 1, Data[2] shl 8 + Data[3]);
    end;
    { there are at most 65536 points: it cannot overflow }
    Inc(X, DX);
    Inc(Y, DY);
    Points[I].X := X;
    Points[I].Y := Y;
    Points[I].IsOnCurve := Signs[I] and $80 = 0;
  end;
  Result := True;
end;

{ the flags of all, then all X and then all Y, each as what it differs from the one before }
procedure TConverter.WritePoints(Count: LongInt; HasOverlap: Boolean);
var
  I, Flag, LastFlag, Repeats, DX, DY, LastX, LastY: LongInt;
  B: Byte;

  { nothing, one byte or two }
  procedure PutPart(Delta: LongInt);
  begin
    if Delta = 0 then Exit;
    if Abs(Delta) < 256 then
    begin
      B := Abs(Delta);
      Target.Put(B, 1);
    end
    else Target.PutU16(Word(Delta));
  end;

begin
  LastFlag := -1;
  Repeats := 0;
  LastX := 0;
  LastY := 0;
  { all flags first }
  for I := 0 to Count - 1 do
  begin
    Flag := 0;
    if Points[I].IsOnCurve then Flag := kGlyfOnCurve;
    { the font draws contours over each other: the first point says so }
    if HasOverlap and (I = 0) then Flag := Flag or kOverlapSimple;
    DX := Points[I].X - LastX;
    DY := Points[I].Y - LastY;
    { the same as before; or short, with the sign in the flag }
    if DX = 0 then Flag := Flag or kGlyfThisXIsSame
    else if Abs(DX) < 256 then
    begin
      Flag := Flag or kGlyfXShort;
      if DX > 0 then Flag := Flag or kGlyfThisXIsSame;
    end;
    { and for Y in the same way }
    if DY = 0 then Flag := Flag or kGlyfThisYIsSame
    else if Abs(DY) < 256 then
    begin
      Flag := Flag or kGlyfYShort;
      if DY > 0 then Flag := Flag or kGlyfThisYIsSame;
    end;
    { a flag that repeats is written once, with a count behind it }
    if (Flag = LastFlag) and (Repeats <> 255) then
    begin
      if Repeats = 0 then
      begin
        Target.Bytes[Target.Size - 1] := Flag or kGlyfRepeat;
        B := 0;
        Target.Put(B, 1);
      end;
      { one more of the same }
      Inc(Repeats);
      Target.Bytes[Target.Size - 1] := Repeats;
    end
    { another flag }
    else
    begin
      Repeats := 0;
      B := Flag;
      Target.Put(B, 1);
    end;
    LastX := Points[I].X;
    LastY := Points[I].Y;
    LastFlag := Flag;
  end;
  { then the distances, X and Y each by themselves }
  LastX := 0;
  for I := 0 to Count - 1 do
  begin
    PutPart(Points[I].X - LastX);
    LastX := Points[I].X;
  end;
  LastY := 0;
  for I := 0 to Count - 1 do
  begin
    PutPart(Points[I].Y - LastY);
    LastY := Points[I].Y;
  end;
end;

function TConverter.WriteGlyphs(var Glyf, Loca: TTable): Boolean;
type
  { the packed table has seven streams, each with one kind of data }
  TPart = (kContours, kPointCounts, kFlags, kGlyphs, kComposites, kBoxes, kInstructions);
var
  All: TReader;
  Parts: array[TPart] of TReader;
  Sizes: array[TPart] of LongWord;
  Part: TPart;
  Options, Flags: Word;
  Overlaps, BoxBits, Data: PByte;
  Places: TArray<LongWord>;
  Start, Before, CompositeStart: SizeInt;
  I, J, Contours, Total, Size: LongInt;
  InstructionSize: LongWord;
  HasBox, HasCode: Boolean;
  Ends: TArray<LongInt>;
  Low_, High_: TPoint;

  { the instructions, with their length before them }
  procedure CopyInstructions;
  begin
    Target.PutU16(InstructionSize);
    Data := Parts[kInstructions].Take(InstructionSize);
    if Data <> nil then Target.Put(Data^, InstructionSize);
  end;

  { the box around a glyph }
  function PutBox: Boolean;
  begin
    Data := Parts[kBoxes].Take(8);
    Result := Data <> nil;
    if Result then Target.Put(Data^, 8);
  end;

begin
  Result := False;
  { the header of the packed table }
  Start := Target.Size;
  All := TReader.Create(@Unpacked[Glyf.SourceOffset], Glyf.SourceLength);
  All.U16;
  Options := All.U16;
  GlyphCount := All.U16;
  LongLoca := All.U16;
  { the length of loca must fit the number of glyphs }
  if LongLoca <> 0 then Size := 4 else Size := 2;
  if All.Failed or (Loca.Length <> LongWord(Size * (GlyphCount + 1))) then Exit;
  { first the lengths of all streams, and then the streams }
  for Part := Low(Part) to High(Part) do Sizes[Part] := All.U32;
  for Part := Low(Part) to High(Part) do Parts[Part] := TReader.Create(All.Take(Sizes[Part]), Sizes[Part]);
  { bits for the glyphs that draw contours over each other }
  Overlaps := nil;
  if Options and 1 <> 0 then Overlaps := All.Take((GlyphCount + 7) shr 3);
  { bits for those whose box is in the file }
  BoxBits := nil;
  if not All.Failed then BoxBits := Parts[kBoxes].Take(((GlyphCount + 31) shr 5) shl 2);
  if BoxBits = nil then Exit;
  SetLength(Places, GlyphCount + 1);
  XMins := nil;
  SetLength(XMins, GlyphCount);
  Ends := nil;
  for I := 0 to GlyphCount - 1 do
  begin
    Before := Target.Size;
    { loca will say where it begins }
    Places[I] := Before - Start;
    HasBox := BoxBits[I shr 3] and ($80 shr (I and 7)) <> 0;
    { how many contours it has }
    Contours := Parts[kContours].U16;
    if Contours = $FFFF then
    begin
      { it is made of others }
      Target.PutU16(Contours);
      if not HasBox or not PutBox then Exit;
      HasCode := False;
      CompositeStart := Parts[kComposites].Offset;
      { the components are copied as they are, but their lengths must be found
        out }
      repeat
        Flags := Parts[kComposites].U16;
        HasCode := HasCode or (Flags and kHasInstructions <> 0);
        Size := 4;
        if Flags and kArgumentsAreWords <> 0 then Size := 6;
        if Flags and kHasScale <> 0 then Inc(Size, 2)
        else if Flags and kHasXAndYScale <> 0 then Inc(Size, 4)
        else if Flags and kHasTwoByTwo <> 0 then Inc(Size, 8);
        Parts[kComposites].Take(Size);
      until Flags and kMoreComponents = 0;
      if Parts[kComposites].Failed then Exit;
      { all of them at once }
      Target.Put(Parts[kComposites].Data[CompositeStart], Parts[kComposites].Offset - CompositeStart);
      if HasCode then
      begin
        InstructionSize := Parts[kGlyphs].Short255;
        CopyInstructions;
      end;
    end
    { a glyph with contours of its own }
    else if Contours > 0 then
    begin
      if Length(Ends) < Contours then SetLength(Ends, Contours);
      { the number of points in each contour }
      Total := 0;
      for J := 0 to Contours - 1 do
      begin
        Inc(Total, Parts[kPointCounts].Short255);
        if Total > 65536 then Exit;
        Ends[J] := Total - 1;
      end;
      { the points themselves }
      if not ReadPoints(Parts[kFlags], Parts[kGlyphs], Total) then Exit;
      InstructionSize := Parts[kGlyphs].Short255;
      Target.PutU16(Contours);
      if HasBox then
      begin
        if not PutBox then Exit;
      end
      { the box is found from the points }
      else
      begin
        Low_ := Default(TPoint);
        if Total > 0 then Low_ := Points[0];
        High_ := Low_;
        for J := 1 to Total - 1 do
        begin
          if Points[J].X < Low_.X then Low_.X := Points[J].X;
          if Points[J].Y < Low_.Y then Low_.Y := Points[J].Y;
          if Points[J].X > High_.X then High_.X := Points[J].X;
          if Points[J].Y > High_.Y then High_.Y := Points[J].Y;
        end;
        Target.PutU16(Word(Low_.X));
        Target.PutU16(Word(Low_.Y));
        Target.PutU16(Word(High_.X));
        Target.PutU16(Word(High_.Y));
      end;
      { the last point of each contour }
      for J := 0 to Contours - 1 do Target.PutU16(Word(Ends[J]));
      CopyInstructions;
      WritePoints(Total, (Overlaps <> nil) and (Overlaps[I shr 3] and ($80 shr (I and 7)) <> 0));
    end
    { an empty glyph has no box }
    else if HasBox then Exit;
    { a stream that ended too early }
    for Part := Low(Part) to High(Part) do
      if Parts[Part].Failed then Exit;
    { the smallest X is needed for the table hmtx }
    if Contours > 0 then XMins[I] := SmallInt(Target.Bytes[Before + 2] shl 8 or Target.Bytes[Before + 3]);
    Target.Pad;
    if Target.Size > kMaxSize then Exit;
  end;
  { now glyf is complete }
  Glyf.Offset := Start;
  Glyf.Length := Target.Size - Start;
  Glyf.Checksum := Target.Sum(Start, Glyf.Length);
  Places[GlyphCount] := Glyf.Length;
  Loca.Offset := Target.Size;
  { and loca can be written: a place for each glyph, and the end }
  for I := 0 to GlyphCount do
    if LongLoca <> 0 then Target.PutU32(Places[I]) else Target.PutU16((Places[I] shr 1) and $FFFF);
  Loca.Length := Target.Size - SizeInt(Loca.Offset);
  Loca.Checksum := Target.Sum(Loca.Offset, Loca.Length);
  Loca.IsDone := True;
  Result := True;
end;

{ the left sides may be left out, as the outlines have them too }
function TConverter.WriteMetrics(var Table: TTable): Boolean;
var Reader: TReader; Flags: Byte; I: LongInt; Widths: TArray<Word>; Sides: TArray<Word>;
begin
  Result := False;
  Reader := TReader.Create(@Unpacked[Table.SourceOffset], Table.SourceLength);
  { which of the left sides are missing }
  Flags := Reader.U8;
  if (Flags and $FC <> 0) or (Flags and 3 = 0) then Exit;
  { the numbers of glyphs must fit those in the other tables }
  if (HMetricCount > GlyphCount) or (HMetricCount < 1) or (Length(XMins) <> GlyphCount) then Exit;
  SetLength(Widths, HMetricCount);
  SetLength(Sides, GlyphCount);
  { all widths first }
  for I := 0 to HMetricCount - 1 do Widths[I] := Reader.U16;
  { the left sides for the glyphs with a width, and those for the others. What
    is missing is the smallest X }
  for I := 0 to HMetricCount - 1 do
    if Flags and 1 = 0 then Sides[I] := Reader.U16 else Sides[I] := Word(XMins[I]);
  for I := HMetricCount to GlyphCount - 1 do
    if Flags and 2 = 0 then Sides[I] := Reader.U16 else Sides[I] := Word(XMins[I]);
  if Reader.Failed then Exit;
  Table.Offset := Target.Size;
  { pairs of width and left side, and then only left sides }
  for I := 0 to GlyphCount - 1 do
  begin
    if I < HMetricCount then Target.PutU16(Widths[I]);
    Target.PutU16(Sides[I]);
  end;
  Table.Checksum := Target.Sum(Table.Offset, Target.Size - SizeInt(Table.Offset));
  Result := True;
end;

function TConverter.WriteFont(const One: TOneFont): Boolean;
var I, Glyf, Loca, Head: LongInt; Sum: LongWord; Table: ^TTable; Entry: SizeInt; Reader: TReader;
begin
  Result := False;
  { the tables that depend on each other }
  Glyf := -1;
  Loca := -1;
  Head := -1;
  for I in One.Tables do
    case Tables[I].Tag of
      kGlyf: Glyf := I;
      kLoca: Loca := I;
      kHead: Head := I;
    end;
  { there must be both of them or none, and both packed in the same way }
  if (Glyf < 0) <> (Loca < 0) then Exit;
  if (Glyf >= 0) and (Tables[Glyf].IsTransformed <> Tables[Loca].IsTransformed) then Exit;
  Sum := 0;
  for I := 0 to High(One.Tables) do
  begin
    Table := @Tables[One.Tables[I]];
    { the number of widths, for hmtx }
    if Table.Tag = kHhea then
    begin
      Reader := TReader.Create(@Unpacked[Table.SourceOffset], Table.SourceLength);
      Reader.Take(34);
      HMetricCount := Reader.U16;
      if Reader.Failed then Exit;
    end;
    { others of the collection may have it, too }
    if not Table.IsDone then
    begin
      { a table that is copied }
      if not Table.IsTransformed then
      begin
        { the checksum of the whole font is put in at the end }
        if Table.Tag = kHead then
        begin
          if Table.SourceLength < 12 then Exit;
          FillChar(Unpacked[Table.SourceOffset + 8], 4, 0);
        end;
        Table.Offset := Target.Size;
        if Table.SourceLength > 0 then Target.Put(Unpacked[Table.SourceOffset], Table.SourceLength);
        Table.Checksum := Target.Sum(Table.Offset, Table.SourceLength);
      end
      { one that has to be made }
      else if Table.Tag = kGlyf then
      begin
        if not WriteGlyphs(Table^, Tables[Loca]) then Exit;
      end
      else if Table.Tag = kHmtx then
      begin
        if not WriteMetrics(Table^) then Exit;
      end
      { loca was written with glyf; no other is changed }
      else Exit;
      Table.IsDone := True;
      Target.Pad;
    end;
    { a table that is longer than what was written }
    if QWord(Table.Offset) + Table.Length > QWord(Target.Size) then Exit;
    { its entry in the table of tables }
    Entry := One.Directory + I * 16;
    Target.SetU32(Entry + 4, Table.Checksum);
    Target.SetU32(Entry + 8, Table.Offset);
    Target.SetU32(Entry + 12, Table.Length);
    Inc(Sum, Table.Checksum);
  end;
  { the sum of all, with the table of tables }
  Inc(Sum, Target.Sum(One.Directory - 12, Length(One.Tables) * 16 + 12));
  { the sum of a whole font must be this number, so the head gets what is
    missing }
  if Head >= 0 then Target.SetU32(Tables[Head].Offset + 8, $B1B0AFBA - Sum);
  Result := True;
end;

function TConverter.Run: Boolean;
var I: LongInt;
begin
  Result := False;
  if not ReadHeader then Exit;
  { room for all headers, before the tables }
  WriteHeaders;
  { one font after the other }
  for I := 0 to High(Fonts) do
    if not WriteFont(Fonts[I]) then Exit;
  { what was too much is cut off }
  SetLength(Target.Bytes, Target.Size);
  Result := True;
end;

function ConvertWOFF2ToTTF(const Data: TBytes; out Font: TBytes): Boolean;
var Converter: TConverter;
begin
  Font := nil;
  if Data = nil then Exit(False);
  Converter := Default(TConverter);
  Converter.Source := TReader.Create(@Data[0], Length(Data));
  Result := Converter.Run;
  if Result then Font := Converter.Target.Bytes;
end;

end.
