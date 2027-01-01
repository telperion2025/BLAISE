{ webp.lossy - reads the pictures in WebP files that are kept as a frame of a VP8 video, with their alpha. After
  src/dec/vp8_dec.c, tree_dec.c, quant_dec.c, frame_dec.c, io_dec.c and alpha_dec.c, src/dsp/dec.c, dec_sse2.c,
  upsampling.c, yuv.h, filters.c and alpha_processing.c, and the first half of src/utils/bit_reader_utils.* of libwebp,
  which is in Chromium 150's third_party/libwebp. Copyright 2010 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/libwebp.txt.

  What is different here:
  - All of a file is there from the beginning.
  - Only colours as Chromium asks for them: no other formats, no scaling, no cropping and no dithering. }
unit webp.lossy;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}

interface

uses SysUtils, webp.lossless;

type
  TWebpLossy = class
  private const
    { how far apart the rows are where a block is made }
    kStride = 32;
    kSegments = 4;
  private type
    TBits = record
      Value: QWord;
      { one less than it is }
      Range: LongWord;
      Count: LongInt;
      Data, DataEnd: PByte;
      IsOver: Boolean;
      procedure Open(AData: PByte; Size: SizeInt);
      procedure Load;
      function Bit(Chance: LongInt): LongInt; inline;
      function Signed(Value_: LongInt): LongInt; inline;
      function Flag: Boolean;
      function Number(Bits: LongInt): LongInt;
      function SignedNumber(Bits: LongInt): LongInt;
      { 0 if a flag says that there is none }
      function Optional(Bits: LongInt): LongInt;
    end;
    PBits = ^TBits;
    TChances = array[0..10] of Byte;
    TBandChances = array[0..2] of TChances;
    TTypeChances = array[0..7] of TBandChances;
    { for the first coefficient of a block, and for the others }
    TFactors = array[0..1] of LongInt;
    TQuant = record
      Y1, Y2, UV: TFactors;
    end;
    { what of a macroblock the next ones need: which blocks at its lower and right sides were not empty }
    TEdge = record
      Filled, FilledDC: Byte;
    end;
    TFilter = record
      { Limit is 0 if there is nothing to do }
      Limit, InnerLimit, Threshold: LongInt;
      IsInner: Boolean;
    end;
    PFilter = ^TFilter;
    TMacroblock = record
      Coefficients: array[0..383] of SmallInt;
      IsInSmall: Boolean;
      Modes: array[0..15] of Byte;
      ColorMode: Byte;
      { two bits for each block: 0 nothing, 1 only the first number, 2 the first three, 3 more }
      FilledY, FilledUV: LongWord;
      IsEmpty: Boolean;
      Segment: Byte;
    end;
    PMacroblock = ^TMacroblock;
    TTopSamples = record
      Y: array[0..15] of Byte;
      U, V: array[0..7] of Byte;
    end;
  private
    { the frame, which has a header and up to 8 parts }
    FData, FDataEnd: PByte;
    FHeader: TBits;
    FParts: array[0..7] of TBits;
    FPartCount: LongInt;
    FWidth, FHeight, FBlocksAcross, FBlocksDown: LongInt;
    FHasSegments, FHasSegmentMap, FSegmentsAreAbsolute: Boolean;
    FSegmentQuant, FSegmentFilter: array[0..kSegments - 1] of LongInt;
    FSegmentChances: array[0..2] of Byte;
    FFilterIsSimple, FHasFilterDeltas: Boolean;
    FFilterLevel, FSharpness: LongInt;
    FFrameDeltas, FModeDeltas: array[0..3] of LongInt;
    { 0 none, 1 simple, 2 the other one }
    FFilterKind: LongInt;
    FQuant: array[0..kSegments - 1] of TQuant;
    FFilters: array[0..kSegments - 1, Boolean] of TFilter;
    FChances: array[0..3] of TTypeChances;
    FCanSkip: Boolean;
    FSkipChance: LongInt;
    { the ways in which the small blocks above and on the left were guessed }
    FTopModes: array of Byte;
    FLeftModes: array[0..3] of Byte;
    FTopEdges: array of TEdge;
    FLeftEdge: TEdge;
    FBlocks: array of TMacroblock;
    FBlockFilters: array of TFilter;
    FTopSamples: array of TTopSamples;
    FWork: array[0..kStride * 27 - 1] of Byte;
    { the rows that aren't written yet: those that the next filter may still change, and those of these macroblocks }
    FCacheY, FCacheU, FCacheV: array of Byte;
    FStrideY, FStrideUV: LongInt;
    { the last line of the rows before }
    FLastY, FLastU, FLastV: array of Byte;
    FAlphaData: PByte;
    FAlphaSize: SizeInt;
    FAlpha: array of Byte;
    FAlphaFilter: LongInt;
    FAlphaReader: TWebpLossless;
    FAlphaIsCompressed: Boolean;
    FAlphaRows: LongInt;
    FPixels: PLongWord;
    FPixelStride: LongInt;
    FPremultiply: Boolean;
    function ReadSegments: Boolean;
    function ReadFilter: Boolean;
    function ReadParts(Data: PByte): Boolean;
    procedure ReadQuant;
    procedure ReadChances;
    procedure SetFilters;
    procedure ReadModes(var Block: TMacroblock; Top: PByte);
    function ReadCoefficients(var Bits: TBits; Kind, Context: LongInt; const Quant: TFactors; First: LongInt;
      To_: PSmallInt): LongInt;
    function ReadResiduals(var Bits: TBits; var Block: TMacroblock; var Top: TEdge): Boolean;
    function ReadBlock(var Bits: TBits; Column: LongInt): Boolean;
    procedure MakeRow(Row: LongInt);
    procedure FilterRow(Row: LongInt);
    function WriteRows(Row: LongInt): Boolean;
    procedure WriteColors(First, Count: LongInt; Y, U, V: PByte);
    function OpenAlpha: Boolean;
    procedure TakeAlpha(Row, Count: LongInt; Pixels: PLongWord);
    procedure Unfilter(Row: LongInt; From: PByte);
    function ReadAlpha(LastRow: LongInt): Boolean;
    procedure WriteAlpha(First, Count: LongInt);
  public
    { Alpha is the contents of its chunk, or nil }
    constructor Create(Data: PByte; Size: SizeInt; Alpha: PByte; AlphaSize: SizeInt);
    destructor Destroy; override;
    function ReadHeader: Boolean;
    { numbers $AARRGGBB. What comes before an error is written }
    function ReadPixels(Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
  end;

{ only the size, from the first ten bytes }
function ReadWebpLossyInfo(Data: PByte; Size, ChunkSize: SizeInt; out Width, Height: LongInt): Boolean;

implementation

{$I webp.tables.inc}

{ the numbers of the format VP8 }
const
  { how a block is guessed from what is above and on the left }
  kDC = 0;
  kTrueMotion = 1;
  kVertical = 2;
  kHorizontal = 3;
  { small blocks only }
  kRightDown = 4;
  kVerticalRight = 5;
  kLeftDown = 6;
  kVerticalLeft = 7;
  kHorizontalDown = 8;
  kHorizontalUp = 9;

  kFrameHeaderSize = 10;
  { how many rows a filter may still change }
  kExtraRows: array[0..2] of LongInt = (0, 2, 8);

{ gets more bytes: seven at once, or what is left }
procedure TWebpLossy.TBits.Load;
begin
  if DataEnd - Data >= 8 then
  begin
    Value := Value shl 56 or BEtoN(unaligned(PQWord(Data)^)) shr 8;
    Inc(Data, 7);
    Inc(Count, 56);
  end
  else if Data < DataEnd then
  begin
    Value := Value shl 8 or Data^;
    Inc(Data);
    Inc(Count, 8);
  end
  else if not IsOver then
  begin
    { one byte more than there is may be asked for }
    Value := Value shl 8;
    Inc(Count, 8);
    IsOver := True;
  end
  else
    Count := 0;
end;

{ at the beginning there is nothing in it but the first bytes }
procedure TWebpLossy.TBits.Open(AData: PByte; Size: SizeInt);
begin
  Data := AData;
  DataEnd := AData + Size;
  Range := 254;
  Value := 0;
  Count := -8;
  IsOver := False;
  Load;
end;

{ one bit, which is 0 with a chance of so many of 256. The range is split at that point }
function TWebpLossy.TBits.Bit(Chance: LongInt): LongInt;
var
  Split, Range_: LongWord;
  Shift: LongInt;
begin
  Range_ := Range;
  if Count < 0 then
    Load;
  Split := (Range_ * LongWord(Chance)) shr 8;
  { above the split it is 1, and the range is what lies above }
  if LongWord(Value shr Count) > Split then
  begin
    Dec(Range_, Split);
    Dec(Value, QWord(Split + 1) shl Count);
    Result := 1;
  end
  else
  begin
    Range_ := Split + 1;
    Result := 0;
  end;
  { the range is made large again, by as many bits as it has become smaller }
  Shift := 7 xor LongInt(BsrDWord(Range_));
  Range := Range_ shl Shift - 1;
  Dec(Count, Shift);
end;

{ the number or its negative, each with the same chance }
function TWebpLossy.TBits.Signed(Value_: LongInt): LongInt;
var
  Split: LongWord;
begin
  if Count < 0 then
    Load;
  Split := Range shr 1;
  if LongWord(Value shr Count) > Split then
  begin
    Dec(Range);
    Dec(Value, QWord(Split + 1) shl Count);
    Result := -Value_;
  end
  else
    Result := Value_;
  Dec(Count);
  Range := Range or 1;
end;

{ a bit without any preference }
function TWebpLossy.TBits.Flag: Boolean;
begin
  Result := Bit($80) <> 0;
end;

{ the highest bit first }
function TWebpLossy.TBits.Number(Bits: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Bits do
    Result := Result shl 1 or Bit($80);
end;

function TWebpLossy.TBits.SignedNumber(Bits: LongInt): LongInt;
begin
  Result := Number(Bits);
  if Flag then
    Result := -Result;
end;

function TWebpLossy.TBits.Optional(Bits: LongInt): LongInt;
begin
  Result := 0;
  if Flag then
    Result := SignedNumber(Bits);
end;

function ReadWebpLossyInfo(Data: PByte; Size, ChunkSize: SizeInt; out Width, Height: LongInt): Boolean;
var
  Bits: LongInt;
begin
  Result := False;
  { the three bytes that each whole picture begins with }
  if (Size < kFrameHeaderSize) or (Data[3] <> $9D) or (Data[4] <> $01) or (Data[5] <> $2A) then
    Exit;
  { the kind of the frame, and how long its first part is }
  Bits := Data[0] or Data[1] shl 8 or Data[2] shl 16;
  { two sizes of 14 bits; the bits above ask for scaling, which nobody does }
  Width := (Data[7] shl 8 or Data[6]) and $3FFF;
  Height := (Data[9] shl 8 or Data[8]) and $3FFF;
  { a whole picture, of a kind that is known, to be shown, and the first part fits in }
  Result := (Bits and 1 = 0) and ((Bits shr 1) and 7 <= 3) and ((Bits shr 4) and 1 = 1) and (Bits shr 5 < ChunkSize) and
    (Width > 0) and (Height > 0);
end;

function Clamp(Value, Least, Most: LongInt): LongInt; inline;
begin
  if Value < Least then
    Result := Least
  else if Value > Most then
    Result := Most
  else
    Result := Value;
end;

{ Alpha is a piece of the file of its own }
constructor TWebpLossy.Create(Data: PByte; Size: SizeInt; Alpha: PByte; AlphaSize: SizeInt);
begin
  FData := Data;
  FDataEnd := Data + Size;
  FAlphaData := Alpha;
  FAlphaSize := AlphaSize;
end;

destructor TWebpLossy.Destroy;
begin
  FAlphaReader.Free;
  inherited;
end;

{ the picture may be divided into four kinds of blocks, each with its own strength }
function TWebpLossy.ReadSegments: Boolean;
var
  I: LongInt;
begin
  FSegmentsAreAbsolute := True;
  FillChar(FSegmentChances, SizeOf(FSegmentChances), 255);
  FHasSegments := FHeader.Flag;
  if FHasSegments then
  begin
    FHasSegmentMap := FHeader.Flag;
    { the strengths are given, in full or as differences }
    if FHeader.Flag then
    begin
      FSegmentsAreAbsolute := FHeader.Flag;
      for I := 0 to High(FSegmentQuant) do
        FSegmentQuant[I] := FHeader.Optional(7);
      for I := 0 to High(FSegmentFilter) do
        FSegmentFilter[I] := FHeader.Optional(6);
    end;
    { how probable it is that a block belongs to each kind }
    if FHasSegmentMap then
      for I := 0 to High(FSegmentChances) do
        if FHeader.Flag then
          FSegmentChances[I] := FHeader.Number(8);
  end;
  Result := not FHeader.IsOver;
end;

{ how the edges between the blocks are made smoother }
function TWebpLossy.ReadFilter: Boolean;
var
  I: LongInt;
begin
  FFilterIsSimple := FHeader.Flag;
  FFilterLevel := FHeader.Number(6);
  FSharpness := FHeader.Number(3);
  FHasFilterDeltas := FHeader.Flag;
  { by the kind of frame, and by how a block was guessed }
  if FHasFilterDeltas and FHeader.Flag then
  begin
    for I := 0 to High(FFrameDeltas) do
      FFrameDeltas[I] := FHeader.Optional(6);
    for I := 0 to High(FModeDeltas) do
      FModeDeltas[I] := FHeader.Optional(6);
  end;
  { a level of 0 is no filter }
  if FFilterLevel = 0 then
    FFilterKind := 0
  else if FFilterIsSimple then
    FFilterKind := 1
  else
    FFilterKind := 2;
  Result := not FHeader.IsOver;
end;

{ the rows of macroblocks are in one or more parts, by turns }
function TWebpLossy.ReadParts(Data: PByte): Boolean;
var
  Sizes: PByte;
  I: LongInt;
  Size: SizeInt;
begin
  { one, two, four or eight parts }
  FPartCount := 1 shl FHeader.Number(2);
  Sizes := Data;
  if FDataEnd - Data < 3 * (FPartCount - 1) then
    Exit(False);
  Inc(Data, 3 * (FPartCount - 1));
  for I := 0 to FPartCount - 1 do
  begin
    Size := FDataEnd - Data;
    { the last part has no length, and a wrong one is cut }
    if (I < FPartCount - 1) and (Sizes[0] or Sizes[1] shl 8 or Sizes[2] shl 16 < Size) then
      Size := Sizes[0] or Sizes[1] shl 8 or Sizes[2] shl 16;
    FParts[I].Open(Data, Size);
    Inc(Data, Size);
    Inc(Sizes, 3);
  end;
  { something must be in the last one }
  Result := FParts[FPartCount - 1].DataEnd > Data - Size;
end;

{ by how much each number is multiplied, for each of the four kinds of blocks }
procedure TWebpLossy.ReadQuant;
var
  Base, Y1DC, Y2DC, Y2AC, UVDC, UVAC, I, Q: LongInt;
begin
  { the main number, and five differences from it }
  Base := FHeader.Number(7);
  Y1DC := FHeader.Optional(4);
  Y2DC := FHeader.Optional(4);
  Y2AC := FHeader.Optional(4);
  UVDC := FHeader.Optional(4);
  UVAC := FHeader.Optional(4);
  for I := 0 to kSegments - 1 do
  begin
    Q := Base;
    { the kind of block has its own }
    if FHasSegments then
      if FSegmentsAreAbsolute then
        Q := FSegmentQuant[I]
      else
        Inc(Q, FSegmentQuant[I]);
    { brightness: the first number and the others }
    FQuant[I].Y1[0] := kFirstSteps[Clamp(Q + Y1DC, 0, 127)];
    FQuant[I].Y1[1] := kSteps[Clamp(Q, 0, 127)];
    { the first numbers of all blocks together, which get twice as much }
    FQuant[I].Y2[0] := kFirstSteps[Clamp(Q + Y2DC, 0, 127)] * 2;
    { 155 of 100 }
    FQuant[I].Y2[1] := (kSteps[Clamp(Q + Y2AC, 0, 127)] * 101581) shr 16;
    if FQuant[I].Y2[1] < 8 then
      FQuant[I].Y2[1] := 8;
    { the two colours }
    FQuant[I].UV[0] := kFirstSteps[Clamp(Q + UVDC, 0, 117)];
    FQuant[I].UV[1] := kSteps[Clamp(Q + UVAC, 0, 127)];
  end;
end;

{ the chances for the numbers of the blocks. Each may be changed for this picture }
procedure TWebpLossy.ReadChances;
var
  Kind, Band, Context, I: LongInt;
begin
  for Kind := 0 to 3 do
    for Band := 0 to 7 do
      for Context := 0 to 2 do
        for I := 0 to 10 do
          if FHeader.Bit(kUpdateChances[Kind, Band, Context, I]) <> 0 then
            FChances[Kind, Band, Context, I] := FHeader.Number(8)
          else
            FChances[Kind, Band, Context, I] := kFirstChances[Kind, Band, Context, I];
  { whether blocks without numbers are marked }
  FCanSkip := FHeader.Flag;
  if FCanSkip then
    FSkipChance := FHeader.Number(8);
end;

function TWebpLossy.ReadHeader: Boolean;
var
  Bits, Size: LongInt;
  Data: PByte;
begin
  { the size stands at the front }
  Result := ReadWebpLossyInfo(FData, FDataEnd - FData, FDataEnd - FData, FWidth, FHeight);
  if not Result then
    Exit;
  Bits := FData[0] or FData[1] shl 8 or FData[2] shl 16;
  Size := Bits shr 5;
  Data := FData + kFrameHeaderSize;
  { the first part must be there in full }
  if Size > FDataEnd - Data then
    Exit(False);
  { macroblocks have 16 by 16 pixels }
  FBlocksAcross := (FWidth + 15) shr 4;
  FBlocksDown := (FHeight + 15) shr 4;
  FHeader.Open(Data, Size);
  { the kind of colours, and whether they must be clamped }
  FHeader.Number(2);
  Result := ReadSegments and ReadFilter and ReadParts(Data + Size);
  if not Result then
    Exit;
  ReadQuant;
  { whether the next frame goes on with these }
  FHeader.Flag;
  ReadChances;
end;

{ the filters for all four kinds, each for blocks guessed as a whole and in small ones }
procedure TWebpLossy.SetFilters;
var
  Segment, Level, Base, Inner: LongInt;
  IsInSmall: Boolean;
  Filter: PFilter;
begin
  for Segment := 0 to kSegments - 1 do
  begin
    Base := FFilterLevel;
    if FHasSegments then
      if FSegmentsAreAbsolute then
        Base := FSegmentFilter[Segment]
      else
        Inc(Base, FSegmentFilter[Segment]);
    for IsInSmall := False to True do
    begin
      Filter := @FFilters[Segment, IsInSmall];
      Level := Base;
      if FHasFilterDeltas then
      begin
        { whole pictures use only the first of each }
        Inc(Level, FFrameDeltas[0]);
        if IsInSmall then
          Inc(Level, FModeDeltas[0]);
      end;
      Level := Clamp(Level, 0, 63);
      Filter.Limit := 0;
      { 0 means no filter }
      if Level > 0 then
      begin
        Inner := Level;
        { a sharper picture is filtered less within the blocks }
        if FSharpness > 0 then
        begin
          if FSharpness > 4 then
            Inner := Inner shr 2
          else
            Inner := Inner shr 1;
          if Inner > 9 - FSharpness then
            Inner := 9 - FSharpness;
        end;
        if Inner < 1 then
          Inner := 1;
        Filter.InnerLimit := Inner;
        { the largest step that is still smoothed }
        Filter.Limit := 2 * Level + Inner;
        { from this difference on the picture has a real edge }
        Filter.Threshold := Ord(Level >= 15) + Ord(Level >= 40);
      end;
      Filter.IsInner := IsInSmall;
    end;
  end;
end;

{ how a macroblock was guessed, which is known before its numbers }
procedure TWebpLossy.ReadModes(var Block: TMacroblock; Top: PByte);
var
  X, Y, Mode: LongInt;
  Chances: PByte;
begin
  Block.Segment := 0;
  { which of the four kinds it is }
  if FHasSegmentMap then
    if FHeader.Bit(FSegmentChances[0]) = 0 then
      Block.Segment := FHeader.Bit(FSegmentChances[1])
    else
      Block.Segment := FHeader.Bit(FSegmentChances[2]) + 2;
  { no numbers follow for it }
  Block.IsEmpty := FCanSkip and (FHeader.Bit(FSkipChance) <> 0);
  Block.IsInSmall := FHeader.Bit(145) = 0;
  { one guess for all of it. Its neighbours see it as sixteen small ones }
  if not Block.IsInSmall then
  begin
    if FHeader.Bit(156) <> 0 then
      if FHeader.Bit(128) <> 0 then
        Mode := kTrueMotion
      else
        Mode := kHorizontal
    else if FHeader.Bit(163) <> 0 then
      Mode := kVertical
    else
      Mode := kDC;
    Block.Modes[0] := Mode;
    FillChar(Top^, 4, Mode);
    FillChar(FLeftModes, 4, Mode);
  end
  else
    { sixteen small ones, each with chances that depend on its two neighbours }
    for Y := 0 to 3 do
    begin
      Mode := FLeftModes[Y];
      for X := 0 to 3 do
      begin
        { the ten ways stand in a tree }
        Chances := @kModeChances[Top[X], Mode];
        if FHeader.Bit(Chances[0]) = 0 then
          Mode := kDC
        else if FHeader.Bit(Chances[1]) = 0 then
          Mode := kTrueMotion
        else if FHeader.Bit(Chances[2]) = 0 then
          Mode := kVertical
        else if FHeader.Bit(Chances[3]) = 0 then
        begin
          if FHeader.Bit(Chances[4]) = 0 then
            Mode := kHorizontal
          else if FHeader.Bit(Chances[5]) = 0 then
            Mode := kRightDown
          else
            Mode := kVerticalRight;
        end
        else if FHeader.Bit(Chances[6]) = 0 then
          Mode := kLeftDown
        else if FHeader.Bit(Chances[7]) = 0 then
          Mode := kVerticalLeft
        else if FHeader.Bit(Chances[8]) = 0 then
          Mode := kHorizontalDown
        else
          Mode := kHorizontalUp;
        { the next ones below and on the right need to know }
        Top[X] := Mode;
        Block.Modes[Y * 4 + X] := Mode;
      end;
      FLeftModes[Y] := Mode;
    end;
  { the two colours are guessed together }
  if FHeader.Bit(142) = 0 then
    Block.ColorMode := kDC
  else if FHeader.Bit(114) = 0 then
    Block.ColorMode := kVertical
  else if FHeader.Bit(183) <> 0 then
    Block.ColorMode := kTrueMotion
  else
    Block.ColorMode := kHorizontal;
end;

{ gives the number after the last one that isn't 0 }
function TWebpLossy.ReadCoefficients(var Bits: TBits; Kind, Context: LongInt; const Quant: TFactors; First: LongInt;
  To_: PSmallInt): LongInt;
const
  kBands: array[0..16] of Byte = (0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7, 0);
  kZigzag: array[0..15] of Byte = (0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15);
  { the bits of large numbers, up to a 0 }
  kLarge: array[0..3, 0..11] of Byte = (
    (173, 148, 140, 0, 0, 0, 0, 0, 0, 0, 0, 0),
    (176, 155, 140, 135, 0, 0, 0, 0, 0, 0, 0, 0),
    (180, 157, 141, 134, 130, 0, 0, 0, 0, 0, 0, 0),
    (254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129, 0));
var
  Chances: ^TChances;
  N, Value, Size, I: LongInt;
begin
  N := First;
  { the chances depend on the kind of block, on where in it the number is, and on what came before }
  Chances := @FChances[Kind, kBands[N], Context];
  while N < 16 do
  begin
    { nothing but zeros follows }
    if Bits.Bit(Chances[0]) = 0 then
      Exit(N);
    { zeros, as many as there are }
    while Bits.Bit(Chances[1]) = 0 do
    begin
      Inc(N);
      if N = 16 then
        Exit(16);
      Chances := @FChances[Kind, kBands[N], 0];
    end;
    { 1 is so frequent that it has a branch of its own }
    if Bits.Bit(Chances[2]) = 0 then
    begin
      Value := 1;
      Chances := @FChances[Kind, kBands[N + 1], 1];
    end
    else
    begin
      { 2 to 4 }
      if Bits.Bit(Chances[3]) = 0 then
      begin
        if Bits.Bit(Chances[4]) = 0 then
          Value := 2
        else
          Value := 3 + Bits.Bit(Chances[5]);
      end
      { 5 to 10 }
      else if Bits.Bit(Chances[6]) = 0 then
      begin
        if Bits.Bit(Chances[7]) = 0 then
          Value := 5 + Bits.Bit(159)
        else
        begin
          Value := 7 + 2 * Bits.Bit(165);
          Inc(Value, Bits.Bit(145));
        end;
      end
      { larger ones: a size, and then the bits }
      else
      begin
        Size := Bits.Bit(Chances[8]);
        Size := 2 * Size + Bits.Bit(Chances[9 + Size]);
        Value := 0;
        I := 0;
        while kLarge[Size, I] <> 0 do
        begin
          Value := Value shl 1 + Bits.Bit(kLarge[Size, I]);
          Inc(I);
        end;
        Inc(Value, 3 + 8 shl Size);
      end;
      Chances := @FChances[Kind, kBands[N + 1], 2];
    end;
    { the sign, and then multiplied. The place is in the order of a zigzag }
    To_[kZigzag[N]] := SmallInt(Bits.Signed(Value) * Quant[Ord(N > 0)] and $FFFF);
    Inc(N);
  end;
  Result := 16;
end;

{ the first numbers of the 16 blocks are kept as a block of their own }
procedure UndoFirsts(From, To_: PSmallInt);
var
  Middle: array[0..15] of LongInt;
  I, A0, A1, A2, A3: LongInt;
begin
  { first the columns, and then the rows }
  for I := 0 to 3 do
  begin
    A0 := From[I] + From[12 + I];
    A1 := From[4 + I] + From[8 + I];
    A2 := From[4 + I] - From[8 + I];
    A3 := From[I] - From[12 + I];
    Middle[I] := A0 + A1;
    Middle[8 + I] := A0 - A1;
    Middle[4 + I] := A3 + A2;
    Middle[12 + I] := A3 - A2;
  end;
  for I := 0 to 3 do
  begin
    A0 := Middle[I * 4] + 3 + Middle[3 + I * 4];
    A1 := Middle[1 + I * 4] + Middle[2 + I * 4];
    A2 := Middle[1 + I * 4] - Middle[2 + I * 4];
    A3 := Middle[I * 4] + 3 - Middle[3 + I * 4];
    { the results are the first numbers of the 16 blocks }
    To_[0] := SmallInt(SarLongint(A0 + A1, 3) and $FFFF);
    To_[16] := SmallInt(SarLongint(A3 + A2, 3) and $FFFF);
    To_[32] := SmallInt(SarLongint(A0 - A1, 3) and $FFFF);
    To_[48] := SmallInt(SarLongint(A3 - A2, 3) and $FFFF);
    { four blocks further on }
    Inc(To_, 64);
  end;
end;

{ False if all of them are 0 }
function TWebpLossy.ReadResiduals(var Bits: TBits; var Block: TMacroblock; var Top: TEdge): Boolean;
var
  Firsts: array[0..15] of SmallInt;
  To_: PSmallInt;
  Kind, First, X, Y, Plane, Left, Count: LongInt;
  TopFilled, LeftFilled, Codes, NewTop, NewLeft: LongWord;

  { which of the shorter forms is enough for the block }
  function CodeOf: LongWord;
  begin
    if Count > 3 then
      Result := 3
    else if Count > 1 then
      Result := 2
    else
      Result := Ord(To_[0] <> 0);
  end;

begin
  { all numbers are 0 until one is read }
  FillChar(Block.Coefficients, SizeOf(Block.Coefficients), 0);
  To_ := @Block.Coefficients[0];
  First := 0;
  Kind := 3;
  { the first numbers of the blocks are in a block of their own }
  if not Block.IsInSmall then
  begin
    First := 1;
    Kind := 0;
    FillChar(Firsts, SizeOf(Firsts), 0);
    { how it is read depends on the neighbours above and on the left }
    Count := ReadCoefficients(Bits, 1, Top.FilledDC + FLeftEdge.FilledDC, FQuant[Block.Segment].Y2, 0, @Firsts[0]);
    Top.FilledDC := Ord(Count > 0);
    FLeftEdge.FilledDC := Top.FilledDC;
    { with only one number all are the same }
    if Count > 1 then
      UndoFirsts(@Firsts[0], To_)
    else
      for X := 0 to 15 do
        To_[X * 16] := SarLongint(Firsts[0] + 3, 3);
  end;
  { which of the blocks around had numbers: a bit for each }
  TopFilled := Top.Filled and $F;
  LeftFilled := FLeftEdge.Filled and $F;
  Block.FilledY := 0;
  { brightness: 16 blocks }
  for Y := 0 to 3 do
  begin
    Left := LeftFilled and 1;
    Codes := 0;
    for X := 0 to 3 do
    begin
      Count := ReadCoefficients(Bits, Kind, Left + LongInt(TopFilled and 1), FQuant[Block.Segment].Y1, First, To_);
      Left := Ord(Count > First);
      TopFilled := TopFilled shr 1 or LongWord(Left) shl 7;
      Codes := Codes shl 2 or CodeOf;
      Inc(To_, 16);
    end;
    TopFilled := TopFilled shr 4;
    LeftFilled := LeftFilled shr 1 or LongWord(Left) shl 7;
    Block.FilledY := Block.FilledY shl 8 or Codes;
  end;
  NewTop := TopFilled;
  NewLeft := LeftFilled shr 4;
  Block.FilledUV := 0;
  { the two colours: 4 blocks each }
  for Plane := 0 to 1 do
  begin
    Codes := 0;
    TopFilled := Top.Filled shr (4 + 2 * Plane);
    LeftFilled := FLeftEdge.Filled shr (4 + 2 * Plane);
    for Y := 0 to 1 do
    begin
      Left := LeftFilled and 1;
      for X := 0 to 1 do
      begin
        Count := ReadCoefficients(Bits, 2, Left + LongInt(TopFilled and 1), FQuant[Block.Segment].UV, 0, To_);
        Left := Ord(Count > 0);
        TopFilled := TopFilled shr 1 or LongWord(Left) shl 3;
        Codes := Codes shl 2 or CodeOf;
        Inc(To_, 16);
      end;
      TopFilled := TopFilled shr 2;
      LeftFilled := LeftFilled shr 1 or LongWord(Left) shl 5;
    end;
    Block.FilledUV := Block.FilledUV or Codes shl (8 * Plane);
    NewTop := NewTop or TopFilled shl 4 shl (2 * Plane);
    NewLeft := NewLeft or (LeftFilled and $F0) shl (2 * Plane);
  end;
  { what the next macroblocks need to know }
  Top.Filled := NewTop and $FF;
  FLeftEdge.Filled := NewLeft and $FF;
  Result := Block.FilledY or Block.FilledUV <> 0;
end;

function TWebpLossy.ReadBlock(var Bits: TBits; Column: LongInt): Boolean;
var
  Block: PMacroblock;
  IsFilled: Boolean;
begin
  Block := @FBlocks[Column];
  { a block with numbers, or one that has none }
  if not Block.IsEmpty then
    IsFilled := ReadResiduals(Bits, Block^, FTopEdges[Column])
  else
  begin
    IsFilled := False;
    { its neighbours see it as empty }
    FLeftEdge.Filled := 0;
    FTopEdges[Column].Filled := 0;
    if not Block.IsInSmall then
    begin
      FLeftEdge.FilledDC := 0;
      FTopEdges[Column].FilledDC := 0;
    end;
    Block.FilledY := 0;
    Block.FilledUV := 0;
  end;
  { the filter of this macroblock. With numbers in it its inner edges are smoothed too }
  if FFilterKind > 0 then
  begin
    FBlockFilters[Column] := FFilters[Block.Segment, Block.IsInSmall];
    if IsFilled then
      FBlockFilters[Column].IsInner := True;
  end;
  { the part was long enough }
  Result := not Bits.IsOver;
end;

{ To_[X] + Value, in eighths }
procedure Add(To_: PByte; Value: LongInt); inline;
begin
  To_^ := Clamp(To_^ + SarLongint(Value, 3), 0, 255);
end;

{ multiplied by 1.306563, the square root of 2 times a cosine }
function Times1(Value: LongInt): LongInt; inline;
begin
  Result := SarLongint(Value * 20091, 16) + Value;
end;

{ and by 0.541196, that times a sine }
function Times2(Value: LongInt): LongInt; inline;
begin
  Result := SarLongint(Value * 35468, 16);
end;

{ the sums have 16 bits, as in the version for SSE2 }
procedure Transform(From: PSmallInt; To_: PByte);
const
  kStride = 32;
var
  Middle: array[0..15] of SmallInt;
  I, A, B, C, D: LongInt;
begin
  { first the columns, and then the rows }
  for I := 0 to 3 do
  begin
    A := From[I] + From[8 + I];
    B := From[I] - From[8 + I];
    C := Times2(From[4 + I]) - Times1(From[12 + I]);
    D := Times1(From[4 + I]) + Times2(From[12 + I]);
    Middle[I * 4] := SmallInt((A + D) and $FFFF);
    Middle[I * 4 + 1] := SmallInt((B + C) and $FFFF);
    Middle[I * 4 + 2] := SmallInt((B - C) and $FFFF);
    Middle[I * 4 + 3] := SmallInt((A - D) and $FFFF);
  end;
  { half of the last bit is added, so that it rounds }
  for I := 0 to 3 do
  begin
    A := Middle[I] + 4 + Middle[8 + I];
    B := Middle[I] + 4 - Middle[8 + I];
    C := Times2(Middle[4 + I]) - Times1(Middle[12 + I]);
    D := Times1(Middle[4 + I]) + Times2(Middle[12 + I]);
    Add(To_, SmallInt((A + D) and $FFFF));
    Add(To_ + 1, SmallInt((B + C) and $FFFF));
    Add(To_ + 2, SmallInt((B - C) and $FFFF));
    Add(To_ + 3, SmallInt((A - D) and $FFFF));
    Inc(To_, kStride);
  end;
end;

{ if there are only the first three numbers }
procedure TransformThree(From: PSmallInt; To_: PByte);
var
  First, C1, D1, C4, D4: LongInt;

  procedure Row(Value: LongInt);
  begin
    Add(To_, Value + D1);
    Add(To_ + 1, Value + C1);
    Add(To_ + 2, Value - C1);
    Add(To_ + 3, Value - D1);
    Inc(To_, 32);
  end;

begin
  First := From[0] + 4;
  C4 := Times2(From[4]);
  D4 := Times1(From[4]);
  C1 := Times2(From[1]);
  D1 := Times1(From[1]);
  Row(First + D4);
  Row(First + C4);
  Row(First - C4);
  Row(First - D4);
end;

{ only the first number: all pixels change by the same }
procedure TransformOne(From: PSmallInt; To_: PByte);
var
  X, Y: LongInt;
begin
  for Y := 0 to 3 do
    for X := 0 to 3 do
      Add(To_ + Y * 32 + X, From[0] + 4);
end;

{ the form that was found when the numbers were read }
procedure TransformBlock(Code: LongWord; From: PSmallInt; To_: PByte); inline;
begin
  case Code and 3 of
    3: Transform(From, To_);
    2: TransformThree(From, To_);
    1: TransformOne(From, To_);
  end;
end;

{ four blocks of one colour }
procedure TransformColor(Codes: LongWord; From: PSmallInt; To_: PByte);
var
  I: LongInt;
begin
  { there are no numbers }
  if Codes and $FF = 0 then
    Exit;
  for I := 0 to 3 do
    { one of the blocks has more than its first number }
    if Codes and $AA <> 0 then
      Transform(From + I * 16, To_ + (I shr 1) * 4 * 32 + (I and 1) * 4)
    else if From[I * 16] <> 0 then
      TransformOne(From + I * 16, To_ + (I shr 1) * 4 * 32 + (I and 1) * 4);
end;

{ guesses a square of Size from what is around it }
procedure Guess(Mode, Size: LongInt; To_: PByte; HasTop, HasLeft: Boolean);
const
  kStride = 32;
var
  X, Y, Sum, Count: LongInt;
  Top: PByte;
begin
  { the row above it }
  Top := To_ - kStride;
  case Mode of
    kDC:
      begin
        { the mean value of what is above and on the left }
        Sum := 0;
        Count := 0;
        for X := 0 to Size - 1 do
        begin
          if HasTop then
            Inc(Sum, Top[X]);
          if HasLeft then
            Inc(Sum, To_[X * kStride - 1]);
        end;
        Count := Size * (Ord(HasTop) + Ord(HasLeft));
        { without any neighbours: the middle }
        if Count = 0 then
          Sum := $80
        else
          Sum := (Sum + Count shr 1) div Count;
        for Y := 0 to Size - 1 do
          FillChar(To_[Y * kStride], Size, Sum);
      end;
    kTrueMotion:
      { how much a pixel differs from the one above goes on from the left side }
      for Y := 0 to Size - 1 do
      begin
        Sum := LongInt(To_[-1]) - Top[-1];
        for X := 0 to Size - 1 do
          To_[X] := Clamp(Top[X] + Sum, 0, 255);
        Inc(To_, kStride);
      end;
    { each column goes on downwards }
    kVertical:
      for Y := 0 to Size - 1 do
        Move(Top^, To_[Y * kStride], Size);
    { or each row to the right }
    kHorizontal:
      for Y := 0 to Size - 1 do
        FillChar(To_[Y * kStride], Size, To_[Y * kStride - 1]);
  end;
end;

{ guesses 4 by 4 }
procedure GuessSmall(Mode: LongInt; To_: PByte);
const
  kStride = 32;
var
  { along the edge, from below on the left, over the corner, to the right }
  Edge: array[-4..8] of LongInt;
  I, X, Y: LongInt;

  { the mean value of two that follow each other, and of three }
  function Two(N: LongInt): LongInt; inline;
  begin
    Result := (Edge[N] + Edge[N + 1] + 1) shr 1;
  end;

  { with N in the middle }
  function Three(N: LongInt): LongInt; inline;
  begin
    Result := (Edge[N - 1] + 2 * Edge[N] + Edge[N + 1] + 2) shr 2;
  end;

begin
  { these two are as for large blocks }
  if Mode = kDC then
  begin
    Guess(kDC, 4, To_, True, True);
    Exit;
  end;
  if Mode = kTrueMotion then
  begin
    Guess(kTrueMotion, 4, To_, True, True);
    Exit;
  end;
  { the pixels around: four on the left, the corner, and eight above }
  for I := 1 to 4 do
    Edge[-I] := To_[(I - 1) * kStride - 1];
  Edge[0] := To_[-kStride - 1];
  for I := 1 to 8 do
    Edge[I] := To_[-kStride + I - 1];
  case Mode of
    { upright, but smoothed }
    kVertical:
      for X := 0 to 3 do
        for Y := 0 to 3 do
          To_[Y * kStride + X] := Three(X + 1);
    { level, and smoothed too }
    kHorizontal:
      begin
        for Y := 0 to 2 do
          FillChar(To_[Y * kStride], 4, Three(-Y - 1));
        FillChar(To_[3 * kStride], 4, (Edge[-3] + 3 * Edge[-4] + 2) shr 2);
      end;
    { the others follow lines in six directions }
    kRightDown:
      for Y := 0 to 3 do
        for X := 0 to 3 do
          To_[Y * kStride + X] := Three(X - Y);
    kLeftDown:
      for Y := 0 to 3 do
        for X := 0 to 3 do
          if X + Y = 6 then
            To_[Y * kStride + X] := (Edge[7] + 3 * Edge[8] + 2) shr 2
          else
            To_[Y * kStride + X] := Three(X + Y + 2);
    kVerticalRight:
      begin
        for X := 0 to 3 do
        begin
          To_[X] := Two(X);
          To_[kStride + X] := Three(X);
        end;
        for X := 1 to 3 do
        begin
          To_[2 * kStride + X] := To_[X - 1];
          To_[3 * kStride + X] := To_[kStride + X - 1];
        end;
        To_[2 * kStride] := Three(-1);
        To_[3 * kStride] := Three(-2);
      end;
    kVerticalLeft:
      begin
        for X := 0 to 3 do
        begin
          To_[X] := Two(X + 1);
          To_[kStride + X] := Three(X + 2);
        end;
        for X := 0 to 2 do
        begin
          To_[2 * kStride + X] := To_[X + 1];
          To_[3 * kStride + X] := To_[kStride + X + 1];
        end;
        To_[2 * kStride + 3] := Three(6);
        To_[3 * kStride + 3] := Three(7);
      end;
    kHorizontalDown:
      for Y := 0 to 3 do
        for X := 0 to 3 do
        begin
          I := X - 2 * Y;
          if I > 1 then
            To_[Y * kStride + X] := Three(I - 1)
          else if I and 1 = 0 then
            To_[Y * kStride + X] := Two(I div 2 - 1)
          else
            To_[Y * kStride + X] := Three(SarLongint(I - 1, 1));
        end;
    kHorizontalUp:
      for Y := 0 to 3 do
        for X := 0 to 3 do
        begin
          I := X + 2 * Y;
          if I > 5 then
            To_[Y * kStride + X] := Edge[-4]
          else if I = 5 then
            To_[Y * kStride + X] := (Edge[-3] + 3 * Edge[-4] + 2) shr 2
          else if I and 1 = 0 then
            To_[Y * kStride + X] := Two(-I shr 1 - 2)
          else
            To_[Y * kStride + X] := Three(-(I shr 1) - 2);
        end;
  end;
end;

{ makes the macroblocks of a row, and keeps them as they are before they are filtered }
procedure TWebpLossy.MakeRow(Row: LongInt);
var
  Y, U, V, Top: PByte;
  I, J, Column: LongInt;
  Block: PMacroblock;
  Codes: LongWord;
begin
  { where in the working space each colour stands }
  Y := @FWork[kStride + 8];
  U := Y + 17 * kStride;
  V := U + 16;
  { what is taken for the left side of the first one, and for the row above }
  for I := 0 to 15 do
    Y[I * kStride - 1] := 129;
  for I := 0 to 7 do
  begin
    U[I * kStride - 1] := 129;
    V[I * kStride - 1] := 129;
  end;
  if Row > 0 then
  begin
    Y[-1 - kStride] := 129;
    U[-1 - kStride] := 129;
    V[-1 - kStride] := 129;
  end
  { above the first row all is a little darker }
  else
  begin
    FillChar(Y[-1 - kStride], 21, 127);
    FillChar(U[-1 - kStride], 9, 127);
    FillChar(V[-1 - kStride], 9, 127);
  end;
  for Column := 0 to FBlocksAcross - 1 do
  begin
    Block := @FBlocks[Column];
    { the right side of the one before becomes the left side of this one }
    if Column > 0 then
    begin
      for I := -1 to 15 do
        Move(Y[I * kStride + 12], Y[I * kStride - 4], 4);
      for I := -1 to 7 do
      begin
        Move(U[I * kStride + 4], U[I * kStride - 4], 4);
        Move(V[I * kStride + 4], V[I * kStride - 4], 4);
      end;
    end;
    { the last line of the row above, as it was before it was filtered }
    if Row > 0 then
    begin
      Move(FTopSamples[Column].Y, Y[-kStride], 16);
      Move(FTopSamples[Column].U, U[-kStride], 8);
      Move(FTopSamples[Column].V, V[-kStride], 8);
    end;
    { brightness: sixteen small blocks, or one large one }
    Codes := Block.FilledY;
    if Block.IsInSmall then
    begin
      { the blocks at the right side all use what is above the next macroblock }
      Top := Y - kStride + 16;
      if Row > 0 then
        if Column >= FBlocksAcross - 1 then
          FillChar(Top^, 4, FTopSamples[Column].Y[15])
        else
          Move(FTopSamples[Column + 1].Y, Top^, 4);
      for I := 1 to 3 do
        Move(Top^, Top[I * 4 * kStride], 4);
      for I := 0 to 15 do
      begin
        { where the small block is }
        J := (I shr 2) * 4 * kStride + (I and 3) * 4;
        GuessSmall(Block.Modes[I], Y + J);
        TransformBlock(Codes shr (30 - 2 * I), @Block.Coefficients[I * 16], Y + J);
      end;
    end
    else
    begin
      Guess(Block.Modes[0], 16, Y, Row > 0, Column > 0);
      if Codes <> 0 then
        for I := 0 to 15 do
          TransformBlock(Codes shr (30 - 2 * I), @Block.Coefficients[I * 16],
            Y + (I shr 2) * 4 * kStride + (I and 3) * 4);
    end;
    { the colours }
    Guess(Block.ColorMode, 8, U, Row > 0, Column > 0);
    Guess(Block.ColorMode, 8, V, Row > 0, Column > 0);
    TransformColor(Block.FilledUV, @Block.Coefficients[16 * 16], U);
    TransformColor(Block.FilledUV shr 8, @Block.Coefficients[20 * 16], V);
    { the last line is kept for the row below }
    if Row < FBlocksDown - 1 then
    begin
      Move(Y[15 * kStride], FTopSamples[Column].Y, 16);
      Move(U[7 * kStride], FTopSamples[Column].U, 8);
      Move(V[7 * kStride], FTopSamples[Column].V, 8);
    end;
    { below the rows that still wait for their filter }
    J := kExtraRows[FFilterKind];
    for I := 0 to 15 do
      Move(Y[I * kStride], FCacheY[(J + I) * FStrideY + Column * 16], 16);
    for I := 0 to 7 do
    begin
      Move(U[I * kStride], FCacheU[(J div 2 + I) * FStrideUV + Column * 8], 8);
      Move(V[I * kStride], FCacheV[(J div 2 + I) * FStrideUV + Column * 8], 8);
    end;
  end;
end;

{ makes the step between At[-Step] and At[0] smaller. Two of them change }
procedure FilterTwo(At: PByte; Step: LongInt); inline;
var
  P0, Q0, A: LongInt;
begin
  { the two pixels at the step, and one more on each side }
  P0 := At[-Step];
  Q0 := At[0];
  A := 3 * (Q0 - P0) + Clamp(LongInt(At[-2 * Step]) - At[Step], -128, 127);
  At[-Step] := Clamp(P0 + Clamp(SarLongint(A + 3, 3), -16, 15), 0, 255);
  At[0] := Clamp(Q0 - Clamp(SarLongint(A + 4, 3), -16, 15), 0, 255);
end;

{ the same with four pixels, of which the outer two move by half as much }
procedure FilterFour(At: PByte; Step: LongInt); inline;
var
  P1, P0, Q0, Q1, A, A1, A3: LongInt;
begin
  P1 := At[-2 * Step];
  P0 := At[-Step];
  Q0 := At[0];
  Q1 := At[Step];
  A := 3 * (Q0 - P0);
  A1 := Clamp(SarLongint(A + 4, 3), -16, 15);
  A3 := SarLongint(A1 + 1, 1);
  At[-2 * Step] := Clamp(P1 + A3, 0, 255);
  At[-Step] := Clamp(P0 + Clamp(SarLongint(A + 3, 3), -16, 15), 0, 255);
  At[0] := Clamp(Q0 - A1, 0, 255);
  At[Step] := Clamp(Q1 - A3, 0, 255);
end;

{ and with six, which move less the farther away they are }
procedure FilterSix(At: PByte; Step: LongInt); inline;
var
  P0, Q0, A, A1, A2, A3: LongInt;
begin
  P0 := At[-Step];
  Q0 := At[0];
  A := Clamp(3 * (Q0 - P0) + Clamp(LongInt(At[-2 * Step]) - At[Step], -128, 127), -128, 127);
  A1 := SarLongint(27 * A + 63, 7);
  A2 := SarLongint(18 * A + 63, 7);
  A3 := SarLongint(9 * A + 63, 7);
  At[-3 * Step] := Clamp(At[-3 * Step] + A3, 0, 255);
  At[-2 * Step] := Clamp(At[-2 * Step] + A2, 0, 255);
  At[-Step] := Clamp(P0 + A1, 0, 255);
  At[0] := Clamp(Q0 - A1, 0, 255);
  At[Step] := Clamp(At[Step] - A2, 0, 255);
  At[2 * Step] := Clamp(At[2 * Step] - A3, 0, 255);
end;

{ is the step small enough to come from the compression }
function IsSmallStep(At: PByte; Step, Limit: LongInt): Boolean; inline;
begin
  Result := 4 * Abs(LongInt(At[-Step]) - At[0]) + Abs(LongInt(At[-2 * Step]) - At[Step]) <= Limit;
end;

{ Across goes over the edge, Along follows it }
procedure FilterSimple(At: PByte; Across, Along, Limit: LongInt);
var
  I: LongInt;
begin
  { 16 pixels along the edge }
  for I := 1 to 16 do
  begin
    if IsSmallStep(At, Across, 2 * Limit + 1) then
      FilterTwo(At, Across);
    Inc(At, Along);
  end;
end;

{ the better filter, which looks at four pixels on each side }
procedure FilterEdge(At: PByte; Across, Along, Count, Limit: LongInt; const Filter: TWebpLossy.TFilter;
  IsBetweenBlocks: Boolean);
var
  I, Inner: LongInt;

  { are two neighbours nearly the same? }
  function Close(N: LongInt): Boolean; inline;
  begin
    Result := Abs(LongInt(At[N * Across]) - At[(N + 1) * Across]) <= Inner;
  end;

begin
  Inner := Filter.InnerLimit;
  for I := 1 to Count do
  begin
    { all steps must be small, or it is an edge of the picture itself }
    if IsSmallStep(At, Across, 2 * Limit + 1) and Close(-4) and Close(-3) and Close(-2) and Close(0) and Close(1) and
      Close(2) then
      { at a real edge only two pixels change }
      if (Abs(LongInt(At[-2 * Across]) - At[-Across]) > Filter.Threshold) or
        (Abs(LongInt(At[Across]) - At[0]) > Filter.Threshold) then
        FilterTwo(At, Across)
      else if IsBetweenBlocks then
        FilterFour(At, Across)
      else
        FilterSix(At, Across);
    Inc(At, Along);
  end;
end;

procedure TWebpLossy.FilterRow(Row: LongInt);
var
  Column, I: LongInt;
  Filter: PFilter;
  Y, U, V: PByte;

  { all three planes. Offset is 0 for the edge of the macroblock, otherwise the number of the block }
  procedure Edges(IsDown: Boolean; First, Last, Limit: LongInt);
  var
    N: LongInt;
  begin
    { the edges of brightness }
    for N := First to Last do
      if FFilterKind = 1 then
      begin
        if IsDown then
          FilterSimple(Y + 4 * N * FStrideY, FStrideY, 1, Limit)
        else
          FilterSimple(Y + 4 * N, 1, FStrideY, Limit);
      end
      else if IsDown then
        FilterEdge(Y + 4 * N * FStrideY, FStrideY, 1, 16, Limit, Filter^, N > 0)
      else
        FilterEdge(Y + 4 * N, 1, FStrideY, 16, Limit, Filter^, N > 0);
    { the simple filter leaves the colours alone }
    if FFilterKind = 1 then
      Exit;
    { the colours have only one edge inside }
    N := Ord(First > 0);
    if IsDown then
    begin
      FilterEdge(U + 4 * N * FStrideUV, FStrideUV, 1, 8, Limit, Filter^, N > 0);
      FilterEdge(V + 4 * N * FStrideUV, FStrideUV, 1, 8, Limit, Filter^, N > 0);
    end
    else
    begin
      FilterEdge(U + 4 * N, 1, FStrideUV, 8, Limit, Filter^, N > 0);
      FilterEdge(V + 4 * N, 1, FStrideUV, 8, Limit, Filter^, N > 0);
    end;
  end;

begin
  I := kExtraRows[FFilterKind];
  { each macroblock: first the left edge, then the inner ones, then the upper, and the inner ones again }
  for Column := 0 to FBlocksAcross - 1 do
  begin
    Filter := @FBlockFilters[Column];
    if Filter.Limit = 0 then
      Continue;
    Y := @FCacheY[I * FStrideY + Column * 16];
    U := @FCacheU[I div 2 * FStrideUV + Column * 8];
    V := @FCacheV[I div 2 * FStrideUV + Column * 8];
    { the edge of the picture has no neighbour }
    if Column > 0 then
      Edges(False, 0, 0, Filter.Limit + 4);
    if Filter.IsInner then
      Edges(False, 1, 3, Filter.Limit);
    if Row > 0 then
      Edges(True, 0, 0, Filter.Limit + 4);
    if Filter.IsInner then
      Edges(True, 1, 3, Filter.Limit);
  end;
end;

{ from brightness and two colours to a pixel. The numbers have 14 bits after the point, of which 8 go at once }
function ColorOf(Y, U, V: LongInt): LongWord; inline;

  function Clip(Value: LongInt): LongWord; inline;
  begin
    Result := Clamp(SarLongint(Value, 6), 0, 255);
  end;

begin
  Y := (Y * 19077) shr 8;
  Result := $FF000000 or Clip(Y + (V * 26149) shr 8 - 14234) shl 16 or
    Clip(Y - (U * 6419) shr 8 - (V * 13320) shr 8 + 8708) shl 8 or Clip(Y + (U * 33050) shr 8 - 17685);
end;

{ colours have half as many rows and columns. A pixel takes 9 parts of 16 from the nearest, 3 from the next two, and 1
  from the last. Near is the row of colours that is nearer to this line, Far the other }
procedure WriteLine(Y, NearU, NearV, FarU, FarV: PByte; Width: LongInt; To_: PLongWord);
var
  I, X: LongInt;
  NU, NV, FU, FV, NextNU, NextNV, NextFU, NextFV, SumU, SumV, A, B: LongInt;
begin
  { the first pixel has colours on one side only }
  NU := NearU[0];
  NV := NearV[0];
  FU := FarU[0];
  FV := FarV[0];
  To_[0] := ColorOf(Y[0], (3 * NU + FU + 2) shr 2, (3 * NV + FV + 2) shr 2);
  { two pixels at a time, which lie between two columns of colours }
  for I := 1 to (Width - 1) shr 1 do
  begin
    NextNU := NearU[I];
    NextNV := NearV[I];
    NextFU := FarU[I];
    NextFV := FarV[I];
    { all four are summed once, and then each pixel adds its nearer ones }
    SumU := NU + NextNU + FU + NextFU + 8;
    SumV := NV + NextNV + FV + NextFV + 8;
    X := 2 * I - 1;
    A := (SumU + 2 * (NextNU + FU)) shr 3;
    B := (SumV + 2 * (NextNV + FV)) shr 3;
    To_[X] := ColorOf(Y[X], (A + NU) shr 1, (B + NV) shr 1);
    A := (SumU + 2 * (NU + NextFU)) shr 3;
    B := (SumV + 2 * (NV + NextFV)) shr 3;
    To_[X + 1] := ColorOf(Y[X + 1], (A + NextNU) shr 1, (B + NextNV) shr 1);
    { the next pair begins where this one ends }
    NU := NextNU;
    NV := NextNV;
    FU := NextFU;
    FV := NextFV;
  end;
  { the last pixel, if their number is even }
  if Width and 1 = 0 then
    To_[Width - 1] := ColorOf(Y[Width - 1], (3 * NU + FU + 2) shr 2, (3 * NV + FV + 2) shr 2);
end;

{ the last line waits for the colours of the next rows }
procedure TWebpLossy.WriteColors(First, Count: LongInt; Y, U, V: PByte);
var
  Line, Last: LongInt;
  To_: PLongWord;
begin
  Last := First + Count;
  To_ := FPixels + First * FPixelStride;
  { the first line has no colours above it }
  if First = 0 then
    WriteLine(Y, U, V, U, V, FWidth, To_)
  else
  begin
    { the line that has waited, and the first of these }
    WriteLine(@FLastY[0], @FLastU[0], @FLastV[0], U, V, FWidth, To_ - FPixelStride);
    WriteLine(Y, U, V, @FLastU[0], @FLastV[0], FWidth, To_);
  end;
  Line := First;
  { two lines lie between two rows of colours }
  while Line + 2 < Last do
  begin
    Inc(Y, FStrideY);
    Inc(To_, FPixelStride);
    WriteLine(Y, U, V, U + FStrideUV, V + FStrideUV, FWidth, To_);
    Inc(Y, FStrideY);
    Inc(To_, FPixelStride);
    WriteLine(Y, U + FStrideUV, V + FStrideUV, U, V, FWidth, To_);
    Inc(U, FStrideUV);
    Inc(V, FStrideUV);
    Inc(Line, 2);
  end;
  Inc(Y, FStrideY);
  { the last line is kept, or it is the end of the picture }
  if Last < FHeight then
  begin
    Move(Y^, FLastY[0], FWidth);
    Move(U^, FLastU[0], (FWidth + 1) div 2);
    Move(V^, FLastV[0], (FWidth + 1) div 2);
  end
  else if Last and 1 = 0 then
    WriteLine(Y, U, V, U, V, FWidth, To_ + FPixelStride);
end;

{ Row is the number of a row in the picture }
procedure TWebpLossy.Unfilter(Row: LongInt; From: PByte);
var
  To_, Above: PByte;
  Left, X, Kind: LongInt;
begin
  { alpha was kept as differences from its neighbours }
  To_ := @FAlpha[Row * FWidth];
  Above := To_ - FWidth;
  Kind := FAlphaFilter;
  { nothing is above the first one }
  if (Row = 0) and (Kind > 0) then
    Kind := 1;
  Left := 0;
  if Row > 0 then
    Left := Above[0];
  { nothing, the one on the left, the one above, or both }
  case Kind of
    0: Move(From^, To_^, FWidth);
    1:
      for X := 0 to FWidth - 1 do
      begin
        Left := (Left + From[X]) and $FF;
        To_[X] := Left;
      end;
    2:
      for X := 0 to FWidth - 1 do
        To_[X] := (Above[X] + From[X]) and $FF;
    3:
      begin
        To_[0] := (Left + From[0]) and $FF;
        for X := 1 to FWidth - 1 do
          To_[X] := (From[X] + Clamp(LongInt(To_[X - 1]) + Above[X] - Above[X - 1], 0, 255)) and $FF;
      end;
  end;
end;

{ alpha that was packed stands in green }
procedure TWebpLossy.TakeAlpha(Row, Count: LongInt; Pixels: PLongWord);
var
  Line: array of Byte;
  X, I: LongInt;
begin
  SetLength(Line, FWidth);
  for I := Row to Row + Count - 1 do
  begin
    for X := 0 to FWidth - 1 do
      Line[X] := (Pixels[X] shr 8) and $FF;
    Unfilter(I, @Line[0]);
    Inc(Pixels, FWidth);
  end;
end;

function TWebpLossy.OpenAlpha: Boolean;
var
  Header: LongInt;
begin
  { a byte that says how it is kept, and then the data }
  if FAlphaSize <= 1 then
    Exit(False);
  Header := FAlphaData[0];
  FAlphaFilter := (Header shr 2) and 3;
  { how it was prepared would only matter if it were smoothed }
  if (Header and 3 > 1) or ((Header shr 4) and 3 > 1) or (Header shr 6 <> 0) then
    Exit(False);
  FAlphaIsCompressed := Header and 3 = 1;
  SetLength(FAlpha, FWidth * FHeight);
  if FAlphaIsCompressed then
  begin
    { it is packed like a picture without loss }
    FAlphaReader := TWebpLossless.Create(FAlphaData + 1, FAlphaSize - 1);
    Result := FAlphaReader.ReadAlphaHeader(FWidth, FHeight, TakeAlpha);
  end
  else
    { or it stands there as it is: one byte for each pixel }
    Result := FAlphaSize - 1 >= FWidth * FHeight;
end;

function TWebpLossy.ReadAlpha(LastRow: LongInt): Boolean;
begin
  { only when it is needed for the first time }
  if (FAlpha = nil) and not OpenAlpha then
    Exit(False);
  if FAlphaIsCompressed then
    { as many rows as are needed by now }
    Exit(FAlphaReader.ReadRows(LastRow));
  while FAlphaRows < LastRow do
  begin
    Unfilter(FAlphaRows, FAlphaData + 1 + FAlphaRows * FWidth);
    Inc(FAlphaRows);
  end;
  Result := True;
end;

procedure TWebpLossy.WriteAlpha(First, Count: LongInt);
var
  Last, X, Y: LongInt;
  Line: PLongWord;
  Alpha: PByte;
begin
  { the same lines as the colours }
  Last := First + Count;
  if First > 0 then
    Dec(First);
  if Last < FHeight then
    Dec(Last);
  for Y := First to Last - 1 do
  begin
    Line := FPixels + Y * FPixelStride;
    Alpha := @FAlpha[Y * FWidth];
    for X := 0 to FWidth - 1 do
      { what is opaque stays as it is }
      if Alpha[X] <> 255 then
        if FPremultiply then
          Line[X] := PremultiplyWebp(Line[X], Alpha[X])
        else
          Line[X] := Line[X] and $FFFFFF or LongWord(Alpha[X]) shl 24;
  end;
end;

{ all of a row of macroblocks but what the next one may still change, and what was left of the one before }
function TWebpLossy.WriteRows(Row: LongInt): Boolean;
var
  First, Last, Extra, Skip: LongInt;
begin
  { how many rows the next filter may change }
  Extra := kExtraRows[FFilterKind];
  First := Row * 16;
  Last := First + 16;
  Skip := Extra;
  if Row > 0 then
  begin
    Dec(First, Extra);
    Skip := 0;
  end;
  { so many less are written now }
  if Row < FBlocksDown - 1 then
    Dec(Last, Extra);
  if Last > FHeight then
    Last := FHeight;
  Result := True;
  if First < Last then
  begin
    { the alpha for these rows }
    if (FAlphaData <> nil) and not ReadAlpha(Last) then
      Exit(False);
    WriteColors(First, Last - First, @FCacheY[Skip * FStrideY], @FCacheU[Skip div 2 * FStrideUV],
      @FCacheV[Skip div 2 * FStrideUV]);
    if FAlphaData <> nil then
      WriteAlpha(First, Last - First);
  end;
  { the rows that wait move to the front }
  if Extra > 0 then
  begin
    Move(FCacheY[16 * FStrideY], FCacheY[0], Extra * FStrideY);
    Move(FCacheU[8 * FStrideUV], FCacheU[0], Extra div 2 * FStrideUV);
    Move(FCacheV[8 * FStrideUV], FCacheV[0], Extra div 2 * FStrideUV);
  end;
end;

function TWebpLossy.ReadPixels(Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;
var
  Row, Column, Extra: LongInt;
  Bits: PBits;
begin
  FPixels := Pixels;
  FPixelStride := Stride;
  FPremultiply := Premultiply;
  { what the header says about filters is put together }
  SetFilters;
  { kDC is 0 }
  SetLength(FTopModes, 4 * FBlocksAcross);
  SetLength(FTopEdges, FBlocksAcross);
  SetLength(FBlocks, FBlocksAcross);
  SetLength(FBlockFilters, FBlocksAcross);
  SetLength(FTopSamples, FBlocksAcross);
  { a row of macroblocks, for each colour }
  FStrideY := 16 * FBlocksAcross;
  FStrideUV := 8 * FBlocksAcross;
  Extra := kExtraRows[FFilterKind];
  SetLength(FCacheY, FStrideY * (16 + Extra));
  SetLength(FCacheU, FStrideUV * (8 + Extra div 2));
  SetLength(FCacheV, FStrideUV * (8 + Extra div 2));
  SetLength(FLastY, FWidth);
  SetLength(FLastU, (FWidth + 1) div 2);
  SetLength(FLastV, (FWidth + 1) div 2);
  Result := False;
  { one row of macroblocks after the other: how they were guessed, their numbers, the pixels, the filter }
  for Row := 0 to FBlocksDown - 1 do
  begin
    { there is nothing on the left of the first one }
    FLeftEdge := Default(TEdge);
    FillChar(FLeftModes, SizeOf(FLeftModes), kDC);
    for Column := 0 to FBlocksAcross - 1 do
      ReadModes(FBlocks[Column], @FTopModes[4 * Column]);
    if FHeader.IsOver then
      Exit;
    { the rows take the parts in turn }
    Bits := @FParts[Row and (FPartCount - 1)];
    for Column := 0 to FBlocksAcross - 1 do
      if not ReadBlock(Bits^, Column) then
        Exit;
    MakeRow(Row);
    if FFilterKind > 0 then
      FilterRow(Row);
    if not WriteRows(Row) then
      Exit;
  end;
  Result := True;
end;

end.
