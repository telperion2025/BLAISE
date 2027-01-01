{ webp.lossless - reads the pictures in WebP files that are kept without loss, and the alpha of the others. After
  src/dec/vp8l_dec.c, src/dsp/lossless.c, src/utils/huffman_utils.c, src/utils/color_cache_utils.* and the second half
  of src/utils/bit_reader_utils.* of libwebp, which is in Chromium 150's third_party/libwebp. Copyright 2012 Google
  Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/libwebp.txt.

  What is different here:
  - All of a file is there from the beginning.
  - The tables of codes are never larger than their longest code needs, and four codes are not read at once.
  - Alpha that is only a palette goes the same way as everything else. }
unit webp.lossless;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}

interface

uses SysUtils;

type
  { some finished rows, as numbers $AARRGGBB }
  TWebpRowsProc = procedure(Row, Count: LongInt; Pixels: PLongWord) of object;

  TWebpLossless = class
  private type
    TWords = array of LongWord;
    TBits = record
      Value: QWord;
      Data: PByte;
      Size, Position: SizeInt;
      { how many bits of Value were read }
      Used: LongInt;
      IsAtEnd: Boolean;
      procedure Open(AData: PByte; ASize: SizeInt);
      procedure Shift;
      procedure Fill; inline;
      function Peek: LongWord; inline;
      function IsOver: Boolean; inline;
      function Read(Count: LongInt): LongInt;
    end;
    TCode = record
      Bits: Byte;
      Value: Word;
    end;
    PCode = ^TCode;
    TCodeKind = (kGreen, kRed, kBlue, kAlpha, kDistance);
    { the five tables that a part of the picture is read with }
    TGroup = record
      Start: array[TCodeKind] of LongInt;
      Mask: array[TCodeKind] of LongWord;
      { red, blue and alpha, or alpha alone, if they are always the same; and whether green is too }
      Same: LongWord;
      IsSameButGreen, IsSame: Boolean;
    end;
    PGroup = ^TGroup;
    { how one stream of pixels is kept }
    TStream = record
      { the colours that came last, by their hash }
      Cache: TWords;
      CacheBits: LongInt;
      { which group, for each square of 1 shl PartBits pixels }
      Parts: TWords;
      PartBits, PartsAcross: LongInt;
      Groups: array of TGroup;
      Codes: array of TCode;
      CodeCount: LongInt;
    end;
    TTransformKind = (kPredictor, kCrossColor, kSubtractGreen, kPalette);
    TTransform = record
      Kind: TTransformKind;
      Bits, Width, Height: LongInt;
      Data: TWords;
    end;
    PTransform = ^TTransform;
  private
    FBits: TBits;
    FWidth, FHeight: LongInt;
    FTransforms: array[0..3] of TTransform;
    FTransformCount: LongInt;
    FMain: TStream;
    { the pixels as they were read. Several can be in one, if there is a palette }
    FPixels: TWords;
    FStride, FPixelsRead, FRowsDone: LongInt;
    { 16 rows and the one before }
    FFinished: TWords;
    { these are given the rows, or they are written to FTarget }
    FOnRows: TWebpRowsProc;
    FTarget: PLongWord;
    FTargetStride: LongInt;
    FPremultiply: Boolean;
    function BuildTable(const Lengths: array of LongInt; Count: LongInt; var Stream: TStream; out Size: LongInt;
      out Mask: LongWord): Boolean;
    function ReadLengths(const LengthsOfLengths: array of LongInt; Count: LongInt;
      var Lengths: array of LongInt): Boolean;
    function ReadTable(Count: LongInt; var Lengths: array of LongInt; var Stream: TStream; out Size: LongInt;
      out Mask: LongWord): Boolean;
    function ReadGroups(var Stream: TStream; Width, Height: LongInt; CanHaveParts: Boolean): Boolean;
    function ReadTransform(var Width: LongInt; Height: LongInt): Boolean;
    function ReadStream(var Stream: TStream; Width, Height: LongInt; IsMain: Boolean): Boolean;
    function ReadSmall(Width, Height: LongInt; out Pixels: TWords): Boolean;
    function ReadSymbol(const Stream: TStream; Group: PGroup; Kind: TCodeKind): LongInt; inline;
    function ReadAmount(Symbol: LongInt): LongInt;
    function ReadStreamPixels(var Stream: TStream; Pixels: PLongWord; Width, Height, LastRow: LongInt; IsMain: Boolean;
      var Done: LongInt): Boolean;
    procedure FinishRows(LastRow: LongInt);
    procedure WriteRows(Row, Count: LongInt; Pixels: PLongWord);
  public
    constructor Create(Data: PByte; Size: SizeInt);
    { what is before the pixels }
    function ReadHeader: Boolean;
    { numbers $AARRGGBB. What comes before an error is written }
    function ReadPixels(Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;
    { alpha has no size of its own, and comes little by little }
    function ReadAlphaHeader(Width, Height: LongInt; OnRows: TWebpRowsProc): Boolean;
    { the rows before LastRow that weren't read yet }
    function ReadRows(LastRow: LongInt): Boolean;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
  end;

{ only the size, from the first five bytes }
function ReadWebpLosslessInfo(Data: PByte; Size: SizeInt; out Width, Height: LongInt; out HasAlpha: Boolean): Boolean;
{ the colours of Pixel times Alpha }
function PremultiplyWebp(Pixel, Alpha: LongWord): LongWord;

implementation

{ the numbers of the format: how its header looks and how many codes there are }
const
  kMagic = $2F;
  kHeaderSize = 5;
  kSideBits = 14;
  kLiterals = 256;
  { behind the 256 values of a colour stand 24 lengths of copies, and then the colours kept in the cache }
  kLengths = 24;
  kDistances = 40;
  kLongestCode = 15;
  { so many bits are looked up at once }
  kTableBits = 8;
  kRowsAtOnce = 16;
  kMostCacheBits = 11;
  kBlack = LongWord($FF000000);
  { the largest table there can be }
  kLargestTable = 2704;

procedure TWebpLossless.TBits.Open(AData: PByte; ASize: SizeInt);
begin
  Data := AData;
  Size := ASize;
  Value := 0;
  Position := 0;
  { the first 8 bytes, with the first bit lowest }
  while (Position < Size) and (Position < 8) do
  begin
    Value := Value or QWord(Data[Position]) shl (8 * Position);
    Inc(Position);
  end;
  Used := 0;
  IsAtEnd := False;
end;

{ more bits were used than there are }
function TWebpLossless.TBits.IsOver: Boolean;
begin
  Result := IsAtEnd or (Used > 64) and (Position = Size);
end;

{ a byte for each 8 bits that were used }
procedure TWebpLossless.TBits.Shift;
begin
  while (Used >= 8) and (Position < Size) do
  begin
    Value := Value shr 8 or QWord(Data[Position]) shl 56;
    Inc(Position);
    Dec(Used, 8);
  end;
  { beyond the end all is 0 }
  if IsOver then
  begin
    IsAtEnd := True;
    Used := 0;
  end;
end;

{ the same with 4 bytes at once: enough for the next code }
procedure TWebpLossless.TBits.Fill;
begin
  if Used >= 32 then
    if Position + 8 < Size then
    begin
      Value := Value shr 32 or QWord(LEtoN(unaligned(PLongWord(Data + Position)^))) shl 32;
      Inc(Position, 4);
      Dec(Used, 32);
    end
    else
      Shift;
end;

{ the next bits, without taking them }
function TWebpLossless.TBits.Peek: LongWord;
begin
  Result := LongWord(Value shr (Used and 63));
end;

{ a number of up to 24 bits, the lowest bit first }
function TWebpLossless.TBits.Read(Count: LongInt): LongInt;
begin
  if IsAtEnd then
  begin
    Used := 0;
    Exit(0);
  end;
  Result := Peek and (LongWord(1) shl Count - 1);
  Inc(Used, Count);
  Shift;
end;

function ReadWebpLosslessInfo(Data: PByte; Size: SizeInt; out Width, Height: LongInt; out HasAlpha: Boolean): Boolean;
var
  Bits: LongWord;
begin
  { a byte that is always the same, and three bits that must be 0 }
  Result := (Size >= kHeaderSize) and (Data[0] = kMagic) and (Data[4] shr 5 = 0);
  if not Result then
    Exit;
  Bits := LEtoN(unaligned(PLongWord(Data + 1)^));
  { two sizes of 14 bits, each less 1, and whether there is alpha }
  Width := Bits and $3FFF + 1;
  Height := (Bits shr kSideBits) and $3FFF + 1;
  HasAlpha := (Bits shr (2 * kSideBits)) and 1 <> 0;
end;

function PremultiplyWebp(Pixel, Alpha: LongWord): LongWord;
var
  Factor: LongWord;
begin
  { 1 of 255, in parts of 1 shl 23 }
  Factor := Alpha * 32897;
  { each colour by itself }
  Result := Alpha shl 24 or (((Pixel shr 16) and $FF) * Factor) shr 23 shl 16 or
    (((Pixel shr 8) and $FF) * Factor) shr 23 shl 8 or ((Pixel and $FF) * Factor) shr 23;
end;

{ how many squares are needed for so many pixels }
function PartsOf(Size, Bits: LongInt): LongInt; inline;
begin
  Result := (Size + 1 shl Bits - 1) shr Bits;
end;

constructor TWebpLossless.Create(Data: PByte; Size: SizeInt);
begin
  FBits.Open(Data, Size);
end;

{ makes a table from how long each code is. Mask gives the bits to look a code up with. False if the lengths can't be }
function TWebpLossless.BuildTable(const Lengths: array of LongInt; Count: LongInt; var Stream: TStream;
  out Size: LongInt; out Mask: LongWord): Boolean;
var
  { how many codes of each length, and where in Sorted those of this length begin }
  Counts, Offsets: array[0..kLongestCode] of LongInt;
  Sorted: array of Word;
  Root, Table: PCode;
  RootBits, Length_, I, J, Next, Step, TableSize, Nodes, Open: LongInt;
  Key, Low_: LongWord;
  Code: TCode;

  { a short code stands in the table once for each value of the bits after it }
  procedure Put(At: PCode);
  var
    Position: LongInt;
  begin
    Position := TableSize;
    repeat
      Dec(Position, Step);
      At[Position] := Code;
    until Position <= 0;
  end;

  { the next code, where the first bit is the lowest one }
  procedure Advance;
  var
    Bit: LongWord;
  begin
    { like counting, but from the highest bit of the code down }
    Bit := LongWord(1) shl (Length_ - 1);
    while Key and Bit <> 0 do
      Bit := Bit shr 1;
    if Bit <> 0 then
      Key := Key and (Bit - 1) + Bit;
  end;

  { how many bits the second table needs }
  function SecondBits: LongInt;
  var
    Left: LongInt;
  begin
    Result := Length_;
    { until all codes that begin alike have room }
    Left := 1 shl (Result - RootBits);
    while Result < kLongestCode do
    begin
      Dec(Left, Counts[Result]);
      if Left <= 0 then
        Break;
      Inc(Result);
      Left := Left shl 1;
    end;
    Dec(Result, RootBits);
  end;

begin
  Result := False;
  Size := 0;
  Mask := 1;
  FillChar(Counts, SizeOf(Counts), 0);
  { how many codes there are of each length }
  for I := 0 to Count - 1 do
    Inc(Counts[Lengths[I]]);
  { there must be at least one }
  if Counts[0] = Count then
    Exit;
  Offsets[1] := 0;
  RootBits := 1;
  for I := 1 to kLongestCode do
  begin
    { more than there can be of this length }
    if (I < kLongestCode) and (Counts[I] > 1 shl I) then
      Exit;
    { the longest code tells how large the first table must be }
    if Counts[I] > 0 then
      RootBits := I;
    if I < kLongestCode then
      Offsets[I + 1] := Offsets[I] + Counts[I];
  end;
  if RootBits > kTableBits then
    RootBits := kTableBits;
  { the codes, sorted by their length }
  SetLength(Sorted, Count);
  for I := 0 to Count - 1 do
    if Lengths[I] > 0 then
    begin
      Sorted[Offsets[Lengths[I]]] := I;
      Inc(Offsets[Lengths[I]]);
    end;
  { room for the largest table there may be }
  if Stream.CodeCount + kLargestTable > Length(Stream.Codes) then
    SetLength(Stream.Codes, Length(Stream.Codes) * 2 + kLargestTable * 2);
  Root := @Stream.Codes[Stream.CodeCount];
  { one code alone needs no bits }
  if Offsets[kLongestCode] = 1 then
  begin
    Root[0].Bits := 0;
    Root[0].Value := Sorted[0];
    Root[1] := Root[0];
    Size := 2;
    Exit(True);
  end;
  { the first table }
  Mask := LongWord(1) shl RootBits - 1;
  Table := Root;
  TableSize := 1 shl RootBits;
  Size := TableSize;
  Low_ := $FFFFFFFF;
  Key := 0;
  { the tree of the codes: how many nodes it has, and how many are still open }
  Nodes := 1;
  Open := 1;
  Next := 0;
  Step := 2;
  for I := 1 to kLongestCode do
  begin
    Length_ := I;
    if I = RootBits + 1 then
      Step := 2;
    Open := Open shl 1;
    Inc(Nodes, Open);
    { too many codes for the bits there are }
    Dec(Open, Counts[I]);
    if Open < 0 then
      Exit;
    for J := Counts[I] downto 1 do
    begin
      { how many are left, for SecondBits }
      Counts[I] := J;
      Code.Value := Sorted[Next];
      Inc(Next);
      { short codes stand in the first table }
      if I <= RootBits then
      begin
        Code.Bits := I;
        Put(@Table[Key]);
      end
      else
      begin
        { longer ones in a second, to which the first leads }
        if Key and Mask <> Low_ then
        begin
          Inc(Table, TableSize);
          TableSize := 1 shl SecondBits;
          Inc(Size, TableSize);
          Low_ := Key and Mask;
          Root[Low_].Bits := SecondBits + RootBits;
          Root[Low_].Value := (Table - Root) - Low_;
        end;
        Code.Bits := I - RootBits;
        Put(@Table[Key shr RootBits]);
      end;
      { each length has half as many places as the one before }
      Advance;
    end;
    Step := Step shl 1;
  end;
  { every sequence of bits must mean something }
  Result := Nodes = 2 * Offsets[kLongestCode] - 1;
end;

{ how long the codes are is itself written with codes }
function TWebpLossless.ReadLengths(const LengthsOfLengths: array of LongInt; Count: LongInt;
  var Lengths: array of LongInt): Boolean;
const
  kFirstLength = 8;
  kRepeat = 16;
  kExtraBits: array[16..18] of LongInt = (2, 3, 7);
  kOffsets: array[16..18] of LongInt = (3, 3, 11);
var
  Stream: TStream;
  Size, Left, Symbol, Previous, Value, Times, I: LongInt;
  Mask: LongWord;
  Code: PCode;
begin
  Result := False;
  Stream := Default(TStream);
  { the table for the codes of the lengths }
  if not BuildTable(LengthsOfLengths, Length(LengthsOfLengths), Stream, Size, Mask) then
    Exit;
  Left := Count;
  { perhaps not all codes have a length in the file }
  if FBits.Read(1) <> 0 then
  begin
    Left := 2 + 2 * FBits.Read(3);
    Left := 2 + FBits.Read(Left);
    if Left > Count then
      Exit;
  end;
  Symbol := 0;
  Previous := kFirstLength;
  while not FBits.IsAtEnd and (Symbol < Count) and (Left > 0) do
  begin
    Dec(Left);
    FBits.Fill;
    Code := @Stream.Codes[FBits.Peek and Mask];
    Inc(FBits.Used, Code.Bits);
    if FBits.IsOver then
      Break;
    { a length as it is }
    if Code.Value < kRepeat then
    begin
      Lengths[Symbol] := Code.Value;
      Inc(Symbol);
      if Code.Value <> 0 then
        Previous := Code.Value;
    end
    else
    begin
      { the last one several times, or many zeros }
      Times := FBits.Read(kExtraBits[Code.Value]) + kOffsets[Code.Value];
      if Symbol + Times > Count then
        Exit;
      Value := 0;
      if Code.Value = kRepeat then
        Value := Previous;
      for I := Symbol to Symbol + Times - 1 do
        Lengths[I] := Value;
      Inc(Symbol, Times);
    end;
  end;
  FBits.IsAtEnd := FBits.IsOver;
  Result := not FBits.IsAtEnd;
end;

{ Lengths is room to work in }
function TWebpLossless.ReadTable(Count: LongInt; var Lengths: array of LongInt; var Stream: TStream;
  out Size: LongInt; out Mask: LongWord): Boolean;
const
  kCodes = 19;
  kOrder: array[0..kCodes - 1] of Byte = (17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15);
var
  LengthsOfLengths: array[0..kCodes - 1] of LongInt;
  I, Symbols, Bits: LongInt;
begin
  FillChar(Lengths, SizeOf(Lengths[0]) * Length(Lengths), 0);
  if FBits.Read(1) <> 0 then
  begin
    { one or two codes, which are named }
    Symbols := FBits.Read(1) + 1;
    Bits := 1;
    if FBits.Read(1) <> 0 then
      Bits := 8;
    Lengths[FBits.Read(Bits)] := 1;
    if Symbols = 2 then
      Lengths[FBits.Read(8)] := 1;
    Result := True;
  end
  else
  begin
    { the lengths of the codes for the lengths, in the order of how often they are used }
    FillChar(LengthsOfLengths, SizeOf(LengthsOfLengths), 0);
    for I := 0 to FBits.Read(4) + 3 do
      LengthsOfLengths[kOrder[I]] := FBits.Read(3);
    Result := ReadLengths(LengthsOfLengths, Count, Lengths);
  end;
  Result := Result and not FBits.IsAtEnd and BuildTable(Lengths, Count, Stream, Size, Mask);
end;

{ the groups of five tables, and which part of the picture has which }
function TWebpLossless.ReadGroups(var Stream: TStream; Width, Height: LongInt; CanHaveParts: Boolean): Boolean;
const
  kCounts: array[TCodeKind] of LongInt = (kLiterals + kLengths, kLiterals, kLiterals, kLiterals, kDistances);
  { a group has no fewer bits than this }
  kFewestBits = 20;
var
  { what group in the file is what group here; those that aren't used are only read past }
  Numbers: array of LongInt;
  Lengths: array of LongInt;
  I, Count, InFile, Number, Size: LongInt;
  Mask: LongWord;
  Kind: TCodeKind;
  Group: PGroup;
  Codes: array[TCodeKind] of PCode;
begin
  Result := False;
  { one group for all, if nothing else is said }
  InFile := 1;
  Count := 1;
  { a small picture says which group each square has }
  if CanHaveParts and (FBits.Read(1) <> 0) then
  begin
    Stream.PartBits := 2 + FBits.Read(3);
    Stream.PartsAcross := PartsOf(Width, Stream.PartBits);
    if not ReadSmall(Stream.PartsAcross, PartsOf(Height, Stream.PartBits), Stream.Parts) then
      Exit;
    { the number stands in red and green }
    for I := 0 to High(Stream.Parts) do
    begin
      Stream.Parts[I] := (Stream.Parts[I] shr 8) and $FFFF;
      if Stream.Parts[I] >= LongWord(InFile) then
        InFile := Stream.Parts[I] + 1;
    end;
    { the groups that are really used get numbers without gaps }
    SetLength(Numbers, InFile);
    for I := 0 to InFile - 1 do
      Numbers[I] := -1;
    Count := 0;
    for I := 0 to High(Stream.Parts) do
    begin
      if Numbers[Stream.Parts[I]] < 0 then
      begin
        Numbers[Stream.Parts[I]] := Count;
        Inc(Count);
      end;
      Stream.Parts[I] := Numbers[Stream.Parts[I]];
    end;
    { one group needs no squares }
    if Count = 1 then
    begin
      Stream.Parts := nil;
      Stream.PartBits := 0;
    end;
  end
  else
  begin
    SetLength(Numbers, 1);
    Numbers[0] := 0;
  end;
  { there cannot be so many groups in what is left: it is an attack }
  if FBits.IsAtEnd or (Int64(FBits.Size - FBits.Position) * 8 + 64 < Int64(InFile) * kFewestBits) then
    Exit;
  SetLength(Stream.Groups, Count);
  SetLength(Lengths, kCounts[kGreen] + Length(Stream.Cache));
  for I := 0 to InFile - 1 do
  begin
    Number := Numbers[I];
    { five tables for each }
    for Kind := Low(TCodeKind) to High(TCodeKind) do
    begin
      Size := kCounts[Kind];
      { the cache adds codes to green }
      if Kind = kGreen then
        Inc(Size, Length(Stream.Cache));
      if not ReadTable(Size, Lengths, Stream, Size, Mask) then
        Exit;
      { a group that no square uses }
      if Number < 0 then
        Continue;
      Stream.Groups[Number].Start[Kind] := Stream.CodeCount;
      Stream.Groups[Number].Mask[Kind] := Mask;
      Inc(Stream.CodeCount, Size);
    end;
  end;
  { some groups can be read more quickly: all their pixels are alike but for green }
  for I := 0 to Count - 1 do
  begin
    Group := @Stream.Groups[I];
    for Kind := Low(TCodeKind) to High(TCodeKind) do
      Codes[Kind] := @Stream.Codes[Group.Start[Kind]];
    Group.IsSameButGreen := (Codes[kRed].Bits = 0) and (Codes[kBlue].Bits = 0) and (Codes[kAlpha].Bits = 0);
    if Group.IsSameButGreen then
    begin
      { the colours that are always the same are put together once }
      Group.Same := LongWord(Codes[kAlpha].Value) shl 24 or LongWord(Codes[kRed].Value) shl 16 or Codes[kBlue].Value;
      Group.IsSame := (Codes[kGreen].Bits = 0) and (Codes[kGreen].Value < kLiterals);
      if Group.IsSame then
        Group.Same := Group.Same or LongWord(Codes[kGreen].Value) shl 8;
    end;
  end;
  Result := True;
end;

{ one of the four ways in which the pixels were changed to make them smaller }
function TWebpLossless.ReadTransform(var Width: LongInt; Height: LongInt): Boolean;
var
  Transform: PTransform;
  Colors, I: LongInt;
  Kind: TTransformKind;
  Read_: TWords;
begin
  Kind := TTransformKind(FBits.Read(2));
  { each at most once }
  for I := 0 to FTransformCount - 1 do
    if FTransforms[I].Kind = Kind then
      Exit(False);
  Transform := @FTransforms[FTransformCount];
  Inc(FTransformCount);
  Transform.Kind := Kind;
  Transform.Width := Width;
  Transform.Height := Height;
  Result := True;
  case Kind of
    { a small picture says how each square was changed }
    kPredictor, kCrossColor:
      begin
        Transform.Bits := 2 + FBits.Read(3);
        Result := ReadSmall(PartsOf(Width, Transform.Bits), PartsOf(Height, Transform.Bits), Read_);
        Transform.Data := Read_;
      end;
    { the colours of a palette }
    kPalette:
      begin
        Colors := FBits.Read(8) + 1;
        { with few colours there are several pixels in one }
        if Colors > 16 then
          Transform.Bits := 0
        else if Colors > 4 then
          Transform.Bits := 1
        else if Colors > 2 then
          Transform.Bits := 2
        else
          Transform.Bits := 3;
        Width := PartsOf(Width, Transform.Bits);
        Result := ReadSmall(Colors, 1, Read_);
        if not Result then
          Exit;
        { each is the difference from the one before. The rest are 0 }
        SetLength(Read_, 1 shl (8 shr Transform.Bits));
        for I := 1 to Colors - 1 do
          Read_[I] := (Read_[I] and $FF00FF00 + Read_[I - 1] and $FF00FF00) and $FF00FF00 or
            (Read_[I] and $00FF00FF + Read_[I - 1] and $00FF00FF) and $00FF00FF;
        for I := Colors to High(Read_) do
          Read_[I] := 0;
        Transform.Data := Read_;
      end;
  end;
end;

{ all that comes before the pixels }
function TWebpLossless.ReadStream(var Stream: TStream; Width, Height: LongInt; IsMain: Boolean): Boolean;
begin
  { first the changes, then the cache, and then the tables }
  Result := False;
  Stream := Default(TStream);
  if IsMain then
    while FBits.Read(1) <> 0 do
      if not ReadTransform(Width, Height) then
        Exit;
  { the cache of colours, with 2 to 2048 places }
  if FBits.Read(1) <> 0 then
  begin
    Stream.CacheBits := FBits.Read(4);
    if (Stream.CacheBits < 1) or (Stream.CacheBits > kMostCacheBits) then
      Exit;
    SetLength(Stream.Cache, 1 shl Stream.CacheBits);
  end;
  if IsMain then
    FStride := Width;
  Result := ReadGroups(Stream, Width, Height, IsMain);
end;

{ a picture that says how the main one is kept }
function TWebpLossless.ReadSmall(Width, Height: LongInt; out Pixels: TWords): Boolean;
var
  Stream: TStream;
  Done: LongInt;
begin
  Pixels := nil;
  { it is a stream like the main one, but without changes and without parts }
  if not ReadStream(Stream, Width, Height, False) then
    Exit(False);
  SetLength(Pixels, Width * Height);
  Done := 0;
  Result := ReadStreamPixels(Stream, @Pixels[0], Width, Height, Height, False, Done) and not FBits.IsAtEnd;
end;

function TWebpLossless.ReadSymbol(const Stream: TStream; Group: PGroup; Kind: TCodeKind): LongInt;
var
  Bits: LongWord;
  Code: PCode;
begin
  { the code is looked up with the next 8 bits }
  Bits := FBits.Peek;
  Code := @Stream.Codes[Group.Start[Kind]];
  Inc(Code, Bits and Group.Mask[Kind]);
  { it is longer: the rest is in a second table }
  if Code.Bits > kTableBits then
  begin
    Inc(FBits.Used, kTableBits);
    Inc(Code, Code.Value + (Bits shr kTableBits) and (LongWord(1) shl (Code.Bits - kTableBits) - 1));
  end;
  Inc(FBits.Used, Code.Bits);
  Result := Code.Value;
end;

{ how long or how far, of which the symbol gives only the size }
function TWebpLossless.ReadAmount(Symbol: LongInt): LongInt;
var
  Bits: LongInt;
begin
  if Symbol < 4 then
    Exit(Symbol + 1);
  { the larger the number, the more of its lowest bits stand behind the symbol }
  Bits := (Symbol - 2) shr 1;
  Result := (2 + Symbol and 1) shl Bits + FBits.Read(Bits) + 1;
end;

{ the pixels to the left and above have numbers of their own, the nearest first }
function DistanceOf(Width, Code: LongInt): LongInt;
const
  kNear: array[1..120] of Byte = (
    $18, $07, $17, $19, $28, $06, $27, $29, $16, $1A, $26, $2A, $38, $05, $37, $39, $15, $1B, $36, $3A,
    $25, $2B, $48, $04, $47, $49, $14, $1C, $35, $3B, $46, $4A, $24, $2C, $58, $45, $4B, $34, $3C, $03,
    $57, $59, $13, $1D, $56, $5A, $23, $2D, $44, $4C, $55, $5B, $33, $3D, $68, $02, $67, $69, $12, $1E,
    $66, $6A, $22, $2E, $54, $5C, $43, $4D, $65, $6B, $32, $3E, $78, $01, $77, $79, $53, $5D, $11, $1F,
    $64, $6C, $42, $4E, $76, $7A, $21, $2F, $75, $7B, $31, $3F, $63, $6D, $52, $5E, $00, $74, $7C, $41,
    $4F, $10, $20, $62, $6E, $30, $73, $7D, $51, $5F, $40, $72, $7E, $61, $6F, $50, $71, $7F, $60, $70);
begin
  { far away: simply so many pixels back }
  if Code > High(kNear) then
    Exit(Code - High(kNear));
  { near: so many rows up, and so many pixels to one side }
  Result := (kNear[Code] shr 4) * Width + 8 - kNear[Code] and $F;
  if Result < 1 then
    Result := 1;
end;

{ goes on from pixel number Done until LastRow is reached. Of the main picture the rows are finished meanwhile }
function TWebpLossless.ReadStreamPixels(var Stream: TStream; Pixels: PLongWord; Width, Height, LastRow: LongInt;
  IsMain: Boolean; var Done: LongInt): Boolean;
const
  kHash = LongWord($1E35A7BD);
var
  Position, Last, Cached, Column, Row, Code, Red, Blue, Alpha, Count, Distance, I, Mask: LongInt;
  Group: PGroup;

  { puts the pixels that have come since the last time into the cache }
  procedure Remember;
  begin
    while Cached < Position do
    begin
      Stream.Cache[LongWord(Pixels[Cached] * kHash) shr (32 - Stream.CacheBits)] := Pixels[Cached];
      Inc(Cached);
    end;
  end;

  { the tables for the square in which the pixel is }
  procedure FindGroup; inline;
  begin
    if Stream.PartBits = 0 then
      Group := @Stream.Groups[0]
    else
      Group := @Stream.Groups[Stream.Parts[(Row shr Stream.PartBits) * Stream.PartsAcross +
        Column shr Stream.PartBits]];
  end;

begin
  { goes on where the last call stopped }
  Position := Done;
  Cached := Done;
  Row := Position div Width;
  Column := Position mod Width;
  Last := Width * LastRow;
  { how many pixels of a row share one group }
  Mask := -1;
  if Stream.PartBits > 0 then
    Mask := 1 shl Stream.PartBits - 1;
  if Position < Last then
    FindGroup;
  while Position < Last do
  begin
    { another square begins }
    if Column and Mask = 0 then
      FindGroup;
    { one pixel, if it is not a copy }
    Count := 1;
    { no bits are needed for this one }
    if Group.IsSame then
      Pixels[Position] := Group.Same
    else
    begin
      FBits.Fill;
      { green comes first, and tells what follows }
      Code := ReadSymbol(Stream, Group, kGreen);
      if FBits.IsOver then
        Break;
      { a colour, of which red, blue and alpha follow }
      if Code < kLiterals then
      begin
        if Group.IsSameButGreen then
          Pixels[Position] := Group.Same or LongWord(Code) shl 8
        else
        begin
          Red := ReadSymbol(Stream, Group, kRed);
          FBits.Fill;
          Blue := ReadSymbol(Stream, Group, kBlue);
          Alpha := ReadSymbol(Stream, Group, kAlpha);
          if FBits.IsOver then
            Break;
          Pixels[Position] := LongWord(Alpha) shl 24 or LongWord(Red shl 16 or Code shl 8 or Blue);
        end;
      end
      { a copy of pixels that were there before: how many, and how far back }
      else if Code < kLiterals + kLengths then
      begin
        Count := ReadAmount(Code - kLiterals);
        Distance := ReadSymbol(Stream, Group, kDistance);
        FBits.Fill;
        Distance := DistanceOf(Width, ReadAmount(Distance));
        if FBits.IsOver then
          Break;
        { it would begin before the picture, or go on beyond its end }
        if (Position < Distance) or (Width * Height - Position < Count) then
          Exit(False);
        { one by one, since both may overlap }
        for I := Position to Position + Count - 1 do
          Pixels[I] := Pixels[I - Distance];
      end
      { a colour from the cache, which gets the newest pixels first }
      else if Code < kLiterals + kLengths + Length(Stream.Cache) then
      begin
        Remember;
        Pixels[Position] := Stream.Cache[Code - kLiterals - kLengths];
      end
      else
        Exit(False);
    end;
    Inc(Position, Count);
    Inc(Column, Count);
    { the end of the row, or of several if the copy was long }
    if Column >= Width then
    begin
      repeat
        Dec(Column, Width);
        Inc(Row);
        { every 16 rows the changes are undone }
        if IsMain and (Row <= LastRow) and (Row mod kRowsAtOnce = 0) then
          FinishRows(Row);
      until Column < Width;
      if Stream.Cache <> nil then
        Remember;
    end;
    { after a copy it may be another square }
    if (Column and Mask <> 0) and (Count > 1) and (Position < Last) then
      FindGroup;
  end;
  FBits.IsAtEnd := FBits.IsOver;
  Result := not FBits.IsAtEnd;
  if not Result then
    Exit;
  { the rows that are left }
  if IsMain then
  begin
    if Row > LastRow then
      Row := LastRow;
    FinishRows(Row);
  end;
  if Stream.Cache <> nil then
    Remember;
  Done := Position;
end;

{ rounded down, all four colours at once }
function Average(A, B: LongWord): LongWord; inline;
begin
  Result := ((A xor B) and $FEFEFEFE) shr 1 + A and B;
end;

{ each colour by itself, without carrying into the next }
function AddPixels(A, B: LongWord): LongWord; inline;
begin
  Result := LongWord(A and $FF00FF00 + B and $FF00FF00) and $FF00FF00 or
    (A and $00FF00FF + B and $00FF00FF) and $00FF00FF;
end;

{ to the nearest value of a byte }
function Clip(Value: LongInt): LongWord; inline;
begin
  if Value < 0 then
    Result := 0
  else if Value > 255 then
    Result := 255
  else
    Result := Value;
end;

{ whichever of A and B is nearer to A + B - C }
function Nearest(A, B, C: LongWord): LongWord;
var
  Shift, Difference: LongInt;
begin
  Difference := 0;
  Shift := 0;
  repeat
    Inc(Difference, Abs(LongInt((B shr Shift) and $FF) - LongInt((C shr Shift) and $FF)) -
      Abs(LongInt((A shr Shift) and $FF) - LongInt((C shr Shift) and $FF)));
    Inc(Shift, 8);
  until Shift = 32;
  if Difference <= 0 then
    Result := A
  else
    Result := B;
end;

{ A + B - C for each colour }
function AddSubtract(A, B, C: LongWord): LongWord;
var
  Shift: LongInt;
begin
  Result := 0;
  Shift := 0;
  repeat
    Result := Result or Clip(LongInt((A shr Shift) and $FF) + LongInt((B shr Shift) and $FF) -
      LongInt((C shr Shift) and $FF)) shl Shift;
    Inc(Shift, 8);
  until Shift = 32;
end;

{ A and half of what it is more than B }
function AddHalf(A, B: LongWord): LongWord;
var
  Shift, Value: LongInt;
begin
  Result := 0;
  Shift := 0;
  repeat
    Value := (A shr Shift) and $FF;
    Result := Result or Clip(Value + (Value - LongInt((B shr Shift) and $FF)) div 2) shl Shift;
    Inc(Shift, 8);
  until Shift = 32;
end;

{ Above is the row before that of To_ }
procedure AddPredicted(Mode: LongInt; From, Above, To_: PLongWord; Count: LongInt);
var
  I: LongInt;
  Left, Guess: LongWord;
begin
  Left := To_[-1];
  { from left to right, as each pixel may depend on the one before }
  for I := 0 to Count - 1 do
  begin
    case Mode of
      { the thirteen ways to guess, and black for any other }
      1: Guess := Left;
      2: Guess := Above[I];
      3: Guess := Above[I + 1];
      4: Guess := Above[I - 1];
      5: Guess := Average(Average(Left, Above[I + 1]), Above[I]);
      6: Guess := Average(Left, Above[I - 1]);
      7: Guess := Average(Left, Above[I]);
      8: Guess := Average(Above[I - 1], Above[I]);
      9: Guess := Average(Above[I], Above[I + 1]);
      10: Guess := Average(Average(Left, Above[I - 1]), Average(Above[I], Above[I + 1]));
      11: Guess := Nearest(Above[I], Left, Above[I - 1]);
      12: Guess := AddSubtract(Left, Above[I], Above[I - 1]);
      13: Guess := AddHalf(Average(Left, Above[I]), Above[I - 1]);
    else
      Guess := kBlack;
    end;
    { what was read is the difference from the guess }
    Left := AddPixels(From[I], Guess);
    To_[I] := Left;
  end;
end;

{ the pixels were kept as their differences from a guess }
procedure UndoPredictor(const Transform: TWebpLossless.TTransform; FirstRow, LastRow: LongInt; From, To_: PLongWord);
var
  Row, X, Next, Width: LongInt;
  Modes: PLongWord;
begin
  Width := Transform.Width;
  for Row := FirstRow to LastRow - 1 do
  begin
    { above the first row there is nothing: black for the first pixel, then the one on the left }
    if Row = 0 then
    begin
      To_[0] := AddPixels(From[0], kBlack);
      AddPredicted(1, From + 1, nil, To_ + 1, Width - 1);
    end
    else
    begin
      Modes := @Transform.Data[(Row shr Transform.Bits) * PartsOf(Width, Transform.Bits)];
      { the first of each other row takes the pixel above }
      To_[0] := AddPixels(From[0], To_[-Width]);
      X := 1;
      { one square after the other, as each has its own way to guess }
      while X < Width do
      begin
        Next := (X shr Transform.Bits + 1) shl Transform.Bits;
        if Next > Width then
          Next := Width;
        AddPredicted((Modes[X shr Transform.Bits] shr 8) and $F, From + X, To_ + X - Width, To_ + X, Next - X);
        X := Next;
      end;
    end;
    Inc(From, Width);
    Inc(To_, Width);
  end;
end;

{ red and blue were kept without what green says about them }
procedure UndoCrossColor(const Transform: TWebpLossless.TTransform; FirstRow, LastRow: LongInt; From, To_: PLongWord);
var
  Row, X, Red, Blue: LongInt;
  Green, GreenToRed, GreenToBlue, RedToBlue: ShortInt;
  Factors, Pixel: LongWord;
  Tiles: PLongWord;
begin
  for Row := FirstRow to LastRow - 1 do
  begin
    Tiles := @Transform.Data[(Row shr Transform.Bits) * PartsOf(Transform.Width, Transform.Bits)];
    for X := 0 to Transform.Width - 1 do
    begin
      { the factors of the square }
      if X and (1 shl Transform.Bits - 1) = 0 then
      begin
        Factors := Tiles[X shr Transform.Bits];
        GreenToRed := ShortInt(Factors and $FF);
        GreenToBlue := ShortInt((Factors shr 8) and $FF);
        RedToBlue := ShortInt((Factors shr 16) and $FF);
      end;
      Pixel := From[X];
      Green := ShortInt((Pixel shr 8) and $FF);
      { the factors have 5 bits after the point }
      Red := LongInt((Pixel shr 16) and $FF) + SarLongint(LongInt(GreenToRed) * Green, 5);
      Red := Red and $FF;
      { blue depends on red too, as it is by now }
      Blue := LongInt(Pixel and $FF) + SarLongint(LongInt(GreenToBlue) * Green, 5) +
        SarLongint(LongInt(RedToBlue) * ShortInt(Red), 5);
      To_[X] := Pixel and $FF00FF00 or LongWord(Red) shl 16 or LongWord(Blue and $FF);
    end;
    Inc(From, Transform.Width);
    Inc(To_, Transform.Width);
  end;
end;

{ the pixels were kept as places in a palette }
procedure UndoPalette(const Transform: TWebpLossless.TTransform; Rows: LongInt; From, To_: PLongWord);
var
  Row, X, Bits: LongInt;
  Packed_, Mask: LongWord;
begin
  Bits := 8 shr Transform.Bits;
  Mask := LongWord(1) shl Bits - 1;
  Packed_ := 0;
  for Row := 1 to Rows do
  begin
    for X := 0 to Transform.Width - 1 do
    begin
      { one number holds 1, 2, 4 or 8 pixels }
      if X and (1 shl Transform.Bits - 1) = 0 then
      begin
        Packed_ := (From^ shr 8) and $FF;
        Inc(From);
      end;
      To_[X] := Transform.Data[Packed_ and Mask];
      Packed_ := Packed_ shr Bits;
    end;
    Inc(To_, Transform.Width);
  end;
end;

{ undoes the transforms and passes the rows on }
procedure TWebpLossless.FinishRows(LastRow: LongInt);
var
  First, Rows, I, N: LongInt;
  From, To_, Shifted: PLongWord;
  Transform: PTransform;
begin
  { at most 16 rows at a time }
  while FRowsDone < LastRow do
  begin
    First := FRowsDone;
    Rows := LastRow - First;
    if Rows > kRowsAtOnce then
      Rows := kRowsAtOnce;
    From := @FPixels[First * FStride];
    { before it there is one row }
    To_ := @FFinished[FWidth];
    { the last change is undone first }
    for I := FTransformCount - 1 downto 0 do
    begin
      Transform := @FTransforms[I];
      case Transform.Kind of
        kPredictor:
          begin
            UndoPredictor(Transform^, First, First + Rows, From, To_);
            { the last row is kept, since the next ones are guessed from it }
            if First + Rows < Transform.Height then
              Move(To_[(Rows - 1) * Transform.Width], To_[-Transform.Width], Transform.Width * SizeOf(To_^));
          end;
        kCrossColor: UndoCrossColor(Transform^, First, First + Rows, From, To_);
        { red and blue were kept as their differences from green }
        kSubtractGreen:
          for N := 0 to Rows * Transform.Width - 1 do
            To_[N] := From[N] and $FF00FF00 or
              (From[N] and $00FF00FF + ((From[N] shr 8) and $FF) * $00010001) and $00FF00FF;
        kPalette:
          if (From = To_) and (Transform.Bits > 0) then
          begin
            { it grows, so it is moved to the end first }
            N := Rows * PartsOf(Transform.Width, Transform.Bits);
            Shifted := To_ + Rows * Transform.Width - N;
            Move(To_^, Shifted^, N * SizeOf(To_^));
            UndoPalette(Transform^, Rows, Shifted, To_);
          end
          else
            UndoPalette(Transform^, Rows, From, To_);
      end;
      { the next change goes on with this result }
      From := To_;
    end;
    Inc(FRowsDone, Rows);
    FOnRows(First, Rows, From);
  end;
end;

{ the rows of a picture go straight to where they were asked for }
procedure TWebpLossless.WriteRows(Row, Count: LongInt; Pixels: PLongWord);
var
  X, Y: LongInt;
  Line: PLongWord;
begin
  for Y := Row to Row + Count - 1 do
  begin
    Line := FTarget + Y * FTargetStride;
    Move(Pixels^, Line^, FWidth * SizeOf(Line^));
    { what is not opaque is multiplied by its alpha }
    if FPremultiply then
      for X := 0 to FWidth - 1 do
        if Line[X] shr 24 <> 255 then
          Line[X] := PremultiplyWebp(Line[X], Line[X] shr 24);
    Inc(Pixels, FWidth);
  end;
end;

function TWebpLossless.ReadPixels(Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;
begin
  FTarget := Pixels;
  FTargetStride := Stride;
  FPremultiply := Premultiply;
  Result := ReadRows(FHeight);
end;

function TWebpLossless.ReadHeader: Boolean;
var
  Width_, Height_: LongInt;
  HasAlpha: Boolean;
begin
  Result := ReadWebpLosslessInfo(FBits.Data, FBits.Size, Width_, Height_, HasAlpha);
  if not Result then
    Exit;
  { the same header once more, to get past it }
  FBits.Read(8);
  FBits.Read(2 * kSideBits - 8);
  FBits.Read(12);
  Result := not FBits.IsAtEnd and ReadAlphaHeader(Width_, Height_, WriteRows);
end;

{ alpha has only the stream, and no header }
function TWebpLossless.ReadAlphaHeader(Width, Height: LongInt; OnRows: TWebpRowsProc): Boolean;
begin
  FOnRows := OnRows;
  FWidth := Width;
  FHeight := Height;
  Result := ReadStream(FMain, Width, Height, True);
  if not Result then
    Exit;
  { room for the pixels as they were read, and for 16 finished rows }
  SetLength(FPixels, FStride * Height);
  SetLength(FFinished, Width * (kRowsAtOnce + 1));
end;

function TWebpLossless.ReadRows(LastRow: LongInt): Boolean;
begin
  { they may be finished already }
  Result := (FRowsDone >= LastRow) or
    ReadStreamPixels(FMain, @FPixels[0], FStride, FHeight, LastRow, True, FPixelsRead);
end;

end.
