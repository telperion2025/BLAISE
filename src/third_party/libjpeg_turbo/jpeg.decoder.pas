{ jpeg.decoder - reads JPEG pictures. After jdapimin.c, jdapistd.c, jdmarker.c, jdinput.c, jdmaster.c, jdhuff.c,
  jdphuff.c, jstdhuff.c, jdcoefct.c, jddctmgr.c, jidctint.c, jidctred.c, jdmainct.c, jdsample.c, jdcolor.c and jutils.c
  of libjpeg-turbo, which is in Chromium 150's third_party/libjpeg_turbo; and JPEGImageReader in
  third_party/blink/renderer/platform/image-decoders/jpeg/jpeg_image_decoder.cc. Copyright 1991-2020 Thomas G. Lane,
  Guido Vollbeding; 2009-2026 D. R. Commander and others. Pascal version copyright (c) 2026 Andrew Christison. The
  IJG licence and a BSD one, see licences/libjpeg-turbo.txt.

  What is different here:
  - All of a file is there from the beginning. Where it ends too early the original waits for more; what it would show
    meanwhile is what is drawn.
  - The samples of the whole picture are kept until it is drawn.
  - No arithmetic coding, as in Chromium; nothing lossless, and no more than 8 bits. }
unit jpeg.decoder;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

uses SysUtils;

const
  { the most that the header, a scan and a unit of blocks may name }
  kJpegMaxComponents = 10;
  kJpegMaxInScan = 4;
  kJpegMaxBlocksInUnit = 10;

type
  TJpegColorSpace = (kJpegUnknown, kJpegGray, kJpegRGB, kJpegYCbCr, kJpegCMYK, kJpegYCCK);

  TJpegDecoder = class
  private type
    { kEnded: there are no more bytes. kFailed: it is broken in a way that nothing can be made of }
    TState = (kRunning, kEnded, kFailed);
    TEvent = (kNothing, kScanBegins, kRowRead, kScanRead, kPictureEnds);
    TBlock = array[0..63] of SmallInt;
    PBlock = ^TBlock;
    THuffman = record
      IsThere: Boolean;
      { how many codes there are of each length, and what they stand for }
      Counts: array[0..16] of Byte;
      Values: array[Byte] of Byte;
      { by length: the last code, or -1, and what makes a place in Values of a code }
      LastCode: array[0..17] of LongInt;
      Offset: array[0..17] of LongInt;
      { by the next 8 bits: how long the code is, and in the lower half what it stands for }
      Lookup: array[Byte] of Word;
    end;
    TUpsampling = (kUpNone, kUpRepeat, kUpAcross, kUpDown, kUpBoth);
    TComponent = record
      Id, H, V, QuantTable, DcTable, AcTable: LongInt;
      BlocksAcross, BlocksDown: LongInt;
      HasQuant: Boolean;
      Quant: array[0..63] of Word;
      { all blocks, if there are several scans }
      Blocks: array of TBlock;
      BlockStride: LongInt;
      { how precise each number is by now: -1 is not at all, 0 is entirely; and how it was before this scan }
      Bits, BitsBefore: array[0..63] of LongInt;
      { these are what counts while one pass goes through the picture }
      PassBits, PassBitsBefore: array[0..9] of LongInt;
      { in this scan }
      UnitH, UnitV, LastRowHeight: LongInt;
      LastDc: LongInt;
      { how many samples a block becomes in each direction }
      Size: LongInt;
      Samples: TBytes;
      SampleStride, SamplesAcross, SamplesDown: LongInt;
      Upsampling: TUpsampling;
      ExpandH, ExpandV: LongInt;
    end;
    PComponent = ^TComponent;
  private
    FData: TBytes;
    FAt: SizeInt;
    { where in the file it is, and how far it has come }
    FState: TState;
    { one that was read, but that nothing was done about. 0 if there is none }
    FMarker: LongInt;
    FSkipped: Int64;
    FNextRestart: LongInt;
    { warnings that say that data are broken }
    FBrokenCount: LongInt;
    FHasStart, FHasFrame, FHasJfif, FHasAdobe: Boolean;
    FIsProgressive, FIsUnsupported: Boolean;
    FPrecision, FAdobeTransform: LongInt;
    FWidth, FHeight: LongInt;
    FColorSpace: TJpegColorSpace;
    FComponents: array[0..kJpegMaxComponents - 1] of TComponent;
    FCount: LongInt;
    FMaxH, FMaxV, FRowCount: LongInt;
    FQuantTables: array[0..3] of record
      IsThere: Boolean;
      Values: array[0..63] of Word;
    end;
    FDc, FAc: array[0..3] of THuffman;
    FExif: TBytes;
    FProfileParts: array of TBytes;
    FHasSeveralScans, FIsInScan, FHasEnded: Boolean;
    { this scan }
    FScan: LongInt;
    FInScan: array[0..kJpegMaxInScan - 1] of LongInt;
    FInScanCount: LongInt;
    FFirst, FLast, FHigh, FLow: LongInt;
    FUnitsAcross, FBlocksInUnit: LongInt;
    FBlockOwner: array[0..kJpegMaxBlocksInUnit - 1] of LongInt;
    FInputRow, FLastGoodRow: LongInt;
    FRestartInterval, FUntilRestart: LongInt;
    FBitBuffer: QWord;
    FBitCount: LongInt;
    { the bits were used up before the scan ended }
    FIsShort: Boolean;
    FEndOfBandRun: LongInt;
    { this output }
    FScale, FOutputWidth, FOutputHeight: LongInt;
    procedure Fail;
    procedure WarnBroken;
    function TakeByte: LongInt;
    function TakeWord: LongInt;
    function TakePart: TBytes;
    procedure NextMarker;
    procedure ReadFrame;
    procedure ReadScanHeader;
    procedure ReadHuffmanTables;
    procedure ReadQuantTables;
    procedure ReadApplication(Marker: LongInt);
    function ReadMarkers: TEvent;
    procedure SetUpFrame;
    procedure GuessColorSpace;
    procedure DeriveTable(var Table: THuffman; IsDc: Boolean);
    procedure DeriveTables;
    procedure StartScan;
    procedure ReadRestart;
    procedure FillBits(Needed: LongInt);
    function TakeBits(Count: LongInt): LongInt; inline;
    function TakeSigned(Count: LongInt): LongInt; inline;
    function TakeSymbol(const Table: THuffman): LongInt;
    procedure ReadUnitSequential(const Blocks: array of PBlock);
    procedure ReadUnitDcFirst(const Blocks: array of PBlock);
    procedure ReadUnitAcFirst(Block: PBlock);
    procedure ReadUnitDcRefine(const Blocks: array of PBlock);
    procedure ReadUnitAcRefine(Block: PBlock);
    procedure ReadUnit(const Blocks: array of PBlock);
    function ReadRow(IsDirect: Boolean): TEvent;
    function ReadMore: TEvent;
    procedure DrawBlock(const Component: TComponent; const Block: TBlock; Column, Row: LongInt);
    procedure SetUpOutput;
    function CanSmooth: Boolean;
    procedure SmoothRow(var Component: TComponent; Row: LongInt);
    function OutputPass(ScanWanted: LongInt; Pixels: PLongWord; Stride: SizeInt): Boolean;
    procedure DrawRows(RowsRead: LongInt; Pixels: PLongWord; Stride: SizeInt);
    procedure ReadScans(Pixels: PLongWord; Stride: SizeInt);
    procedure SetScale(Value: LongInt);
  public
    constructor Create(const Data: TBytes);
    { what comes before the first scan. False if it is no picture that can be read }
    function ReadInfo: Boolean;
    { of OutputWidth by OutputHeight. Pixels are all 0, and Stride pixels from one line to the next. Once only }
    procedure ReadPixels(Pixels: PLongWord; Stride: SizeInt);
    { the parts of the profile put together. nil if there is none, or some of it is missing }
    function Profile: TBytes;
    { may it be drawn in other sizes at once? }
    function CanScale: Boolean;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    property ColorSpace: TJpegColorSpace read FColorSpace;
    { begins with the TIFF header }
    property Exif: TBytes read FExif;
    { 1 to 8: how many eighths of its size it gets }
    property Scale: LongInt read FScale write SetScale;
    property OutputWidth: LongInt read FOutputWidth;
    property OutputHeight: LongInt read FOutputHeight;
  end;

implementation

uses Math;

const
  { where the numbers of a block belong. The last 16 are for broken files }
  kZigzag: array[0..79] of Byte = (
    0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21,
    28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54,
    47, 55, 62, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63, 63);

  { what tables are if a file has none: for brightness, and for colour }
  kStandardDcCounts: array[0..1, 0..16] of Byte = (
    (0, 0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0),
    (0, 0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0));
  kStandardAcCounts: array[0..1, 0..16] of Byte = (
    (0, 0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125),
    (0, 0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119));
  kStandardAcValues: array[0..1, 0..161] of Byte = (
    (1, 2, 3, 0, 4, 17, 5, 18, 33, 49, 65, 6, 19, 81, 97, 7, 34, 113, 20, 50, 129, 145, 161, 8, 35, 66, 177, 193, 21,
    82, 209, 240, 36, 51, 98, 114, 130, 9, 10, 22, 23, 24, 25, 26, 37, 38, 39, 40, 41, 42, 52, 53, 54, 55, 56, 57,
    58, 67, 68, 69, 70, 71, 72, 73, 74, 83, 84, 85, 86, 87, 88, 89, 90, 99, 100, 101, 102, 103, 104, 105, 106, 115,
    116, 117, 118, 119, 120, 121, 122, 131, 132, 133, 134, 135, 136, 137, 138, 146, 147, 148, 149, 150, 151, 152,
    153, 154, 162, 163, 164, 165, 166, 167, 168, 169, 170, 178, 179, 180, 181, 182, 183, 184, 185, 186, 194, 195,
    196, 197, 198, 199, 200, 201, 202, 210, 211, 212, 213, 214, 215, 216, 217, 218, 225, 226, 227, 228, 229, 230,
    231, 232, 233, 234, 241, 242, 243, 244, 245, 246, 247, 248, 249, 250),
    (0, 1, 2, 3, 17, 4, 5, 33, 49, 6, 18, 65, 81, 7, 97, 113, 19, 34, 50, 129, 8, 20, 66, 145, 161, 177, 193, 9, 35,
    51, 82, 240, 21, 98, 114, 209, 10, 22, 36, 52, 225, 37, 241, 23, 24, 25, 26, 38, 39, 40, 41, 42, 53, 54, 55, 56,
    57, 58, 67, 68, 69, 70, 71, 72, 73, 74, 83, 84, 85, 86, 87, 88, 89, 90, 99, 100, 101, 102, 103, 104, 105, 106,
    115, 116, 117, 118, 119, 120, 121, 122, 130, 131, 132, 133, 134, 135, 136, 137, 138, 146, 147, 148, 149, 150,
    151, 152, 153, 154, 162, 163, 164, 165, 166, 167, 168, 169, 170, 178, 179, 180, 181, 182, 183, 184, 185, 186,
    194, 195, 196, 197, 198, 199, 200, 201, 202, 210, 211, 212, 213, 214, 215, 216, 217, 218, 226, 227, 228, 229,
    230, 231, 232, 233, 234, 242, 243, 244, 245, 246, 247, 248, 249, 250));

  { of the lengths of codes }
  kLookahead = 8;
  { so many bits are read ahead }
  kFullBits = 57;
  { how the parts begin that programs have added: JFIF, Adobe, Exif and ICC_PROFILE }
  kJfif: array[0..4] of Byte = (74, 70, 73, 70, 0);
  kAdobe: array[0..4] of Byte = (65, 100, 111, 98, 101);
  kExif: array[0..4] of Byte = (69, 120, 105, 102, 0);
  kIccProfile: array[0..11] of Byte = (73, 67, 67, 95, 80, 82, 79, 70, 73, 76, 69, 0);
  kLargestSide = 65500;
  { more are an attack }
  kMostScans = 100;

{ does the part begin with these bytes? }
function HasSignature(const Data: TBytes; const Signature: array of Byte): Boolean;
begin
  Result := (Length(Data) >= Length(Signature)) and CompareMem(@Data[0], @Signature[0], Length(Signature));
end;

{ A / B, rounded up }
function DivideUp(A, B: Int64): LongInt; inline;
begin
  Result := (A + B - 1) div B;
end;

{ TJpegDecoder: reading what comes before the pixels }

constructor TJpegDecoder.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
  { eight eighths: the picture in its own size }
  FScale := 8;
end;

{ the first reason is kept: a file that has ended does not become broken }
procedure TJpegDecoder.Fail;
begin
  if FState = kRunning then
    FState := kFailed;
end;

{ the picture can still be drawn, but perhaps with errors }
procedure TJpegDecoder.WarnBroken;
begin
  Inc(FBrokenCount);
end;

function TJpegDecoder.TakeByte: LongInt;
begin
  { beyond the end all bytes are 0 }
  if FAt >= Length(FData) then
  begin
    if FState = kRunning then
      FState := kEnded;
    Exit(0);
  end;
  Result := FData[FAt];
  Inc(FAt);
end;

{ two bytes, the high one first }
function TJpegDecoder.TakeWord: LongInt;
begin
  Result := TakeByte shl 8;
  Result := Result or TakeByte;
end;

{ what follows a marker, without its length }
function TJpegDecoder.TakePart: TBytes;
var
  Size: LongInt;
begin
  { the length counts itself }
  Size := TakeWord - 2;
  if (FState = kRunning) and (FAt + Size > Length(FData)) then
    FState := kEnded;
  if (FState <> kRunning) or (Size <= 0) then
    Exit(nil);
  Result := Copy(FData, FAt, Size);
  FAt := FAt + Size;
end;

{ the next two bytes that are FF and a kind }
procedure TJpegDecoder.NextMarker;
var
  C: LongInt;
begin
  repeat
    { what lies between the parts does not belong there, and is counted }
    C := TakeByte;
    while (C <> $FF) and (FState = kRunning) do
    begin
      Inc(FSkipped);
      C := TakeByte;
    end;
    { fillers }
    repeat
      C := TakeByte;
    until (C <> $FF) or (FState <> kRunning);
    { FF followed by 0 is no marker }
    if (C <> 0) or (FState <> kRunning) then
      Break;
    Inc(FSkipped, 2);
  until False;
  if FState <> kRunning then
    Exit;
  { bytes were lost }
  if FSkipped <> 0 then
    WarnBroken;
  FSkipped := 0;
  FMarker := C;
end;

{ the header of the picture: its size, and what it is made of }
procedure TJpegDecoder.ReadFrame;
var
  Size, I, C: LongInt;
begin
  { there can be only one }
  if FHasFrame then
  begin
    Fail;
    Exit;
  end;
  Size := TakeWord;
  FPrecision := TakeByte;
  FHeight := TakeWord;
  FWidth := TakeWord;
  FCount := TakeByte;
  if FState <> kRunning then
    Exit;
  { no side may be 0, and the length must fit the number of components }
  if (FHeight = 0) or (FWidth = 0) or (FCount = 0) or (Size - 8 <> FCount * 3) or (FCount > kJpegMaxComponents) then
  begin
    Fail;
    Exit;
  end;
  { each component: its number, how many samples it has across and down, and its table }
  for I := 0 to FCount - 1 do
  begin
    FComponents[I].Id := TakeByte;
    C := TakeByte;
    FComponents[I].H := C shr 4;
    FComponents[I].V := C and 15;
    FComponents[I].QuantTable := TakeByte;
  end;
  FHasFrame := True;
end;

{ the header of a scan: which components it has, and with which tables }
procedure TJpegDecoder.ReadScanHeader;
var
  Size, I, J, C, Id: LongInt;
begin
  { it makes no sense without a picture }
  if not FHasFrame then
  begin
    Fail;
    Exit;
  end;
  Size := TakeWord;
  FInScanCount := TakeByte;
  if FState <> kRunning then
    Exit;
  { the length must fit here, too }
  if (Size <> FInScanCount * 2 + 6) or (FInScanCount < 1) or (FInScanCount > kJpegMaxInScan) then
  begin
    Fail;
    Exit;
  end;
  for I := 0 to FInScanCount - 1 do
  begin
    Id := TakeByte;
    C := TakeByte;
    if FState <> kRunning then
      Exit;
    { they come in order, so that several with the same number can be told apart }
    J := 0;
    while (J < Min(FCount, kJpegMaxInScan)) and ((FComponents[J].Id <> Id) or (J < I)) do
      Inc(J);
    if J >= Min(FCount, kJpegMaxInScan) then
    begin
      Fail;
      Exit;
    end;
    FInScan[I] := J;
    FComponents[J].DcTable := C shr 4;
    FComponents[J].AcTable := C and 15;
    { no component twice }
    for C := 0 to I - 1 do
      if FInScan[C] = J then
      begin
        Fail;
        Exit;
      end;
  end;
  { which numbers of the blocks are in this scan, and how many of their bits }
  FFirst := TakeByte;
  FLast := TakeByte;
  C := TakeByte;
  FHigh := C shr 4;
  FLow := C and 15;
  FNextRestart := 0;
  Inc(FScan);
end;

{ the codes with which the numbers are written }
procedure TJpegDecoder.ReadHuffmanTables;
var
  Part: TBytes;
  At, I, Index, Count: LongInt;
  Table: ^THuffman;
begin
  Part := TakePart;
  At := 0;
  { there may be several tables in one part }
  while (FState = kRunning) and (Length(Part) - At > 16) do
  begin
    { which table it is, and how many codes it has in all }
    Index := Part[At];
    Count := 0;
    for I := 1 to 16 do
      Count := Count + Part[At + I];
    if (Count > 256) or (Count > Length(Part) - At - 17) or (Index and $EF > 3) then
    begin
      Fail;
      Exit;
    end;
    { a table for all but the first number of a block, or for that one }
    if Index and $10 <> 0 then
      Table := @FAc[Index and 3]
    else
      Table := @FDc[Index];
    { how many codes of each length, and then what they stand for }
    Table.IsThere := True;
    for I := 1 to 16 do
      Table.Counts[I] := Part[At + I];
    FillChar(Table.Values, SizeOf(Table.Values), 0);
    At := At + 17;
    if Count > 0 then
      Move(Part[At], Table.Values, Count);
    At := At + Count;
  end;
  if At <> Length(Part) then
    Fail;
end;

{ the numbers by which the frequencies are multiplied }
procedure TJpegDecoder.ReadQuantTables;
var
  Part: TBytes;
  At, I, Index, Size: LongInt;
begin
  Part := TakePart;
  At := 0;
  while (FState = kRunning) and (At < Length(Part)) do
  begin
    { the number of the table, and whether it has one byte or two for each number }
    Index := Part[At] and 15;
    Size := 1;
    if Part[At] shr 4 <> 0 then
      Size := 2;
    Inc(At);
    if (Index > 3) or (At + 64 * Size > Length(Part)) then
    begin
      Fail;
      Exit;
    end;
    FQuantTables[Index].IsThere := True;
    { they stand in the order of a zigzag }
    for I := 0 to 63 do
      if Size = 1 then
        FQuantTables[Index].Values[kZigzag[I]] := Part[At + I]
      else
        FQuantTables[Index].Values[kZigzag[I]] := Part[At + I * 2] shl 8 or Part[At + I * 2 + 1];
    At := At + 64 * Size;
  end;
end;

{ what programs have added. Only four kinds are of use here }
procedure TJpegDecoder.ReadApplication(Marker: LongInt);
var
  Part: TBytes;
begin
  Part := TakePart;
  if FState <> kRunning then
    Exit;
  case Marker of
    { JFIF: the colours are brightness and two differences }
    $E0:
      if (Length(Part) >= 14) and HasSignature(Part, kJfif) then
        FHasJfif := True;
    { what the camera wrote, such as how it was held }
    $E1:
      if (FExif = nil) and (Length(Part) > 6) and HasSignature(Part, kExif) then
        FExif := Copy(Part, 6, Length(Part));
    { a part of the colour profile }
    $E2:
      if (Length(Part) > 14) and HasSignature(Part, kIccProfile) then
        Insert(Part, FProfileParts, Length(FProfileParts));
    { Adobe's part says how the colours are written }
    $EE:
      if (Length(Part) >= 12) and HasSignature(Part, kAdobe) then
      begin
        FHasAdobe := True;
        FAdobeTransform := Part[11];
      end;
  end;
end;

{ up to the next scan, or to the end of the picture. kNothing if something is wrong }
function TJpegDecoder.ReadMarkers: TEvent;
begin
  repeat
    { a marker may have been read already }
    if FMarker = 0 then
    begin
      if FHasStart then
        NextMarker
      { the first two bytes of each JPEG file }
      else if TakeWord = $FFD8 then
        FMarker := $D8
      else
        Fail;
      if FState <> kRunning then
        Exit(kNothing);
    end;
    case FMarker of
      { the begin of the picture, once }
      $D8:
        if FHasStart then
          Fail
        else
          FHasStart := True;
      { the kinds of pictures: plain or progressive; the others are only recognised }
      $C0..$C3, $C9..$CB:
        begin
          FIsProgressive := FMarker in [$C2, $CA];
          FIsUnsupported := FMarker in [$C3, $C9..$CB];
          ReadFrame;
        end;
      { kinds that nobody uses }
      $C5..$C8, $CD..$CF: Fail;
      { a scan begins }
      $DA:
        begin
          ReadScanHeader;
          FMarker := 0;
          if FState <> kRunning then
            Exit(kNothing);
          Exit(kScanBegins);
        end;
      { the end of the picture }
      $D9:
        begin
          FMarker := 0;
          Exit(kPictureEnds);
        end;
      { tables, for all scans that follow }
      $C4: ReadHuffmanTables;
      $DB: ReadQuantTables;
      { how many units there are between two restarts }
      $DD:
        if TakeWord <> 4 then
          Fail
        else
          FRestartInterval := TakeWord;
      $E0..$EF: ReadApplication(FMarker);
      { what there is about arithmetic coding, comments, and how high it is }
      $CC, $FE, $DC: TakePart;
      { restarts that are not in their place, and one that means nothing }
      $D0..$D7, $01: ;
    else
      Fail;
    end;
    FMarker := 0;
    if FState <> kRunning then
      Exit(kNothing);
  until False;
end;

{ what the colours are is not always said, so the same guesses are made as in the original }
procedure TJpegDecoder.GuessColorSpace;
begin
  FColorSpace := kJpegUnknown;
  case FCount of
    1: FColorSpace := kJpegGray;
    { three colours: mostly brightness and two differences }
    3:
      begin
        FColorSpace := kJpegYCbCr;
        if FHasJfif then
          Exit;
        if FHasAdobe then
        begin
          if FAdobeTransform = 0 then
            FColorSpace := kJpegRGB;
        end
        { the numbers of the components can be the letters R, G and B }
        else if (FComponents[0].Id = Ord('R')) and (FComponents[1].Id = Ord('G')) and
          (FComponents[2].Id = Ord('B')) then
          FColorSpace := kJpegRGB;
      end;
    { four colours: for printing }
    4:
      if FHasAdobe and (FAdobeTransform <> 0) then
        FColorSpace := kJpegYCCK
      else
        FColorSpace := kJpegCMYK;
  end;
end;

{ the numbers of blocks, once the size is known }
procedure TJpegDecoder.SetUpFrame;
var
  I, J: LongInt;
  Component: PComponent;
begin
  if (FHeight > kLargestSide) or (FWidth > kLargestSide) or (FPrecision <> 8) then
  begin
    Fail;
    Exit;
  end;
  FMaxH := 1;
  FMaxV := 1;
  { the largest number of samples is that of the whole size }
  for I := 0 to FCount - 1 do
  begin
    Component := @FComponents[I];
    if not (Component.H in [1..4]) or not (Component.V in [1..4]) then
    begin
      Fail;
      Exit;
    end;
    FMaxH := Max(FMaxH, Component.H);
    FMaxV := Max(FMaxV, Component.V);
  end;
  for I := 0 to FCount - 1 do
  begin
    { blocks have 8 by 8 samples, and those at the edge count in full }
    Component := @FComponents[I];
    Component.BlocksAcross := DivideUp(Int64(FWidth) * Component.H, FMaxH * 8);
    Component.BlocksDown := DivideUp(Int64(FHeight) * Component.V, FMaxV * 8);
    for J := 0 to 63 do
      Component.Bits[J] := -1;
  end;
  { how many rows of units there are }
  FRowCount := DivideUp(FHeight, FMaxV * 8);
  { several scans must be put together before the picture can be drawn }
  FHasSeveralScans := (FInScanCount < FCount) or FIsProgressive;
end;

function TJpegDecoder.ReadInfo: Boolean;
begin
  Result := False;
  { up to the first scan everything can be known but the pixels }
  if ReadMarkers <> kScanBegins then
    Exit;
  SetUpFrame;
  if FState <> kRunning then
    Exit;
  GuessColorSpace;
  if FColorSpace = kJpegUnknown then
    Exit;
  FOutputWidth := FWidth;
  FOutputHeight := FHeight;
  Result := True;
end;

function TJpegDecoder.Profile: TBytes;
var
  Parts: array of TBytes;
  I, Index, Count: LongInt;
begin
  Result := nil;
  Parts := nil;
  for I := 0 to High(FProfileParts) do
  begin
    { which part it is, from 1 on, and how many there are }
    Index := FProfileParts[I][12];
    Count := FProfileParts[I][13];
    if Parts = nil then
      SetLength(Parts, Count);
    if (Count <> Length(Parts)) or (Index < 1) or (Index > Count) or (Parts[Index - 1] <> nil) then
      Exit;
    { without the name and the two numbers }
    Parts[Index - 1] := Copy(FProfileParts[I], 14, Length(FProfileParts[I]));
    if I = Count - 1 then
      Break;
  end;
  { a part is missing }
  if Length(Parts) > Length(FProfileParts) then
    Exit;
  for I := 0 to High(Parts) do
    Result := Concat(Result, Parts[I]);
end;

function TJpegDecoder.CanScale: Boolean;
begin
  { only if the last blocks are full }
  Result := (FWidth mod (FMaxH * 8) = 0) and (FHeight mod (FMaxV * 8) = 0);
end;

procedure TJpegDecoder.SetScale(Value: LongInt);
begin
  { the size it gets is rounded up }
  FScale := Value;
  FOutputWidth := DivideUp(Int64(FWidth) * Value, 8);
  FOutputHeight := DivideUp(Int64(FHeight) * Value, 8);
end;

{ TJpegDecoder: Huffman's codes }

{ makes tables for quick lookup from the numbers of codes }
procedure TJpegDecoder.DeriveTable(var Table: THuffman; IsDc: Boolean);
var
  Size, I, J, Place, Code, Look: LongInt;
begin
  Place := 0;
  Code := 0;
  { a code that is longer than 8 bits }
  for I := 0 to 255 do
    Table.Lookup[I] := (kLookahead + 1) shl 8;
  { codes of the same length follow each other, and each length goes on where the last ended }
  for Size := 1 to 16 do
  begin
    Table.LastCode[Size] := -1;
    if Place + Table.Counts[Size] > 256 then
    begin
      Fail;
      Exit;
    end;
    if Table.Counts[Size] > 0 then
    begin
      Table.Offset[Size] := Place - Code;
      for I := 1 to Table.Counts[Size] do
      begin
        { the first number of a block has at most 15 bits }
        if IsDc and (Table.Values[Place] > 15) then
        begin
          Fail;
          Exit;
        end;
        { a short code is found by all numbers of 8 bits that begin with it }
        if (Size <= kLookahead) and (Code < 1 shl Size) then
        begin
          Look := Code shl (kLookahead - Size);
          for J := Look to Look + 1 shl (kLookahead - Size) - 1 do
            Table.Lookup[J] := Size shl 8 or Table.Values[Place];
        end;
        Inc(Place);
        Inc(Code);
      end;
      Table.LastCode[Size] := Code - 1;
      { all ones is not allowed as a code }
      if Code >= 1 shl Size then
      begin
        Fail;
        Exit;
      end;
    end;
    { one bit more }
    Code := Code shl 1;
  end;
  { so that the search ends there at the latest }
  Table.Offset[17] := 0;
  Table.LastCode[17] := $FFFFF;
end;

{ those that this scan needs }
procedure TJpegDecoder.DeriveTables;

  procedure Derive(var Table: THuffman; IsDc: Boolean; Index: LongInt);
  begin
    { some files leave the usual tables out }
    if not Table.IsThere and (Index < 2) then
    begin
      Table.IsThere := True;
      if IsDc then
      begin
        Move(kStandardDcCounts[Index], Table.Counts, SizeOf(Table.Counts));
        for Index := 0 to 11 do
          Table.Values[Index] := Index;
      end
      else
      begin
        Move(kStandardAcCounts[Index], Table.Counts, SizeOf(Table.Counts));
        Move(kStandardAcValues[Index], Table.Values, SizeOf(kStandardAcValues[Index]));
      end;
    end;
    { the table is there, now or from the beginning }
    if Table.IsThere then
      DeriveTable(Table, IsDc)
    else
      Fail;
  end;

var
  I: LongInt;
  Component: PComponent;
begin
  { which ones depends on the kind of the scan }
  for I := 0 to FInScanCount - 1 do
  begin
    Component := @FComponents[FInScan[I]];
    { the first numbers of the blocks }
    if not FIsProgressive or (FFirst = 0) and (FHigh = 0) then
      if Component.DcTable > 3 then
        Fail
      else
        Derive(FDc[Component.DcTable], True, Component.DcTable);
    { and the others }
    if not FIsProgressive or (FFirst > 0) then
      if Component.AcTable > 3 then
        Fail
      else
        Derive(FAc[Component.AcTable], False, Component.AcTable);
  end;
end;

{ all is made ready for the pixels of a scan }
procedure TJpegDecoder.StartScan;
var
  I, J: LongInt;
  Component: PComponent;
begin
  if FInScanCount = 1 then
  begin
    { its blocks come one after the other, and those beyond the edge are left out }
    Component := @FComponents[FInScan[0]];
    FUnitsAcross := Component.BlocksAcross;
    Component.UnitH := 1;
    Component.UnitV := 1;
    FBlocksInUnit := 1;
    FBlockOwner[0] := 0;
  end
  else
  begin
    { the components take turns, unit by unit }
    FUnitsAcross := DivideUp(FWidth, FMaxH * 8);
    FBlocksInUnit := 0;
    for I := 0 to FInScanCount - 1 do
    begin
      Component := @FComponents[FInScan[I]];
      Component.UnitH := Component.H;
      Component.UnitV := Component.V;
      { so many blocks in one unit are not allowed }
      if FBlocksInUnit + Component.H * Component.V > kJpegMaxBlocksInUnit then
      begin
        Fail;
        Exit;
      end;
      { which component each block of a unit belongs to }
      for J := 1 to Component.H * Component.V do
      begin
        FBlockOwner[FBlocksInUnit] := I;
        Inc(FBlocksInUnit);
      end;
    end;
  end;
  { the last row may have fewer blocks }
  for I := 0 to FInScanCount - 1 do
  begin
    Component := @FComponents[FInScan[I]];
    Component.LastRowHeight := Component.BlocksDown mod Component.V;
    if Component.LastRowHeight = 0 then
      Component.LastRowHeight := Component.V;
    { the first number of a block is written as the difference from the last one }
    Component.LastDc := 0;
    if Component.HasQuant then
      Continue;
    { tables may be replaced later on }
    if (Component.QuantTable > 3) or not FQuantTables[Component.QuantTable].IsThere then
    begin
      Fail;
      Exit;
    end;
    Component.HasQuant := True;
    Move(FQuantTables[Component.QuantTable].Values, Component.Quant, SizeOf(Component.Quant));
  end;
  { what the scan says about itself must fit together }
  if FIsProgressive then
  begin
    if (FFirst = 0) and (FLast <> 0) or (FFirst > FLast) or (FLast > 63) or (FFirst > 0) and (FInScanCount <> 1) or
      (FHigh <> 0) and (FLow <> FHigh - 1) or (FLow > 13) then
    begin
      Fail;
      Exit;
    end;
    for I := 0 to FInScanCount - 1 do
    begin
      Component := @FComponents[FInScan[I]];
      { how precise the numbers are before this scan, and after it }
      for J := Min(FFirst, 1) to Max(FLast, 9) do
        if FScan > 1 then
          Component.BitsBefore[J] := Component.Bits[J]
        else
          Component.BitsBefore[J] := 0;
      for J := FFirst to FLast do
        Component.Bits[J] := FLow;
    end;
  end;
  DeriveTables;
  { nothing was read yet of its bits }
  FBitCount := 0;
  FBitBuffer := 0;
  FIsShort := False;
  FEndOfBandRun := 0;
  FUntilRestart := FRestartInterval;
  FInputRow := 0;
  FIsInScan := True;
end;

{ begins again after a marker, if there is one about where it should be }
procedure TJpegDecoder.ReadRestart;
var
  I, Distance: LongInt;
begin
  { the bits that are left belong to nothing }
  Inc(FSkipped, FBitCount div 8);
  FBitCount := 0;
  if FMarker = 0 then
    NextMarker;
  if FState <> kRunning then
    Exit;
  { it is the one that was expected }
  if FMarker = $D0 + FNextRestart then
    FMarker := 0
  else
  begin
    { it is another one: was one lost, or is this one wrong? }
    WarnBroken;
    repeat
      Distance := (FMarker - $D0 - FNextRestart) and 7;
      if (FMarker >= $C0) and ((FMarker < $D0) or (FMarker > $D7) or (Distance in [1, 2])) then
        { this one comes later; until then there is nothing }
        Break;
      if (FMarker >= $C0) and not (Distance in [6, 7]) then
      begin
        { much too far away: it is taken for the right one }
        FMarker := 0;
        Break;
      end;
      { this one is passed over, and the search goes on }
      NextMarker;
      if FState <> kRunning then
        Exit;
    until False;
  end;
  { they are counted from 0 to 7 }
  FNextRestart := (FNextRestart + 1) and 7;
  { nothing depends on what came before }
  for I := 0 to FInScanCount - 1 do
    FComponents[FInScan[I]].LastDc := 0;
  FEndOfBandRun := 0;
  FUntilRestart := FRestartInterval;
  if FMarker = 0 then
    FIsShort := False;
end;

{ gets bytes until the store is full, or a marker comes }
procedure TJpegDecoder.FillBits(Needed: LongInt);
var
  C: LongInt;
begin
  while (FMarker = 0) and (FBitCount < kFullBits) do
  begin
    C := TakeByte;
    { FF in the data is followed by 0. Anything else is a marker }
    if C = $FF then
    begin
      repeat
        C := TakeByte;
      until (C <> $FF) or (FState <> kRunning);
      if C = 0 then
        C := $FF
      else
      begin
        FMarker := C;
        Break;
      end;
    end;
    if FState <> kRunning then
    begin
      { what is read from here on does not count }
      FBitBuffer := 0;
      FBitCount := kFullBits;
      Exit;
    end;
    FBitBuffer := FBitBuffer shl 8 or LongWord(C);
    Inc(FBitCount, 8);
  end;
  { the data ended before the scan did: zeros take their place }
  if (FMarker <> 0) and (Needed > FBitCount) then
  begin
    if not FIsShort then
      WarnBroken;
    FIsShort := True;
    FBitBuffer := FBitBuffer shl (kFullBits - FBitCount);
    FBitCount := kFullBits;
  end;
end;

function TJpegDecoder.TakeBits(Count: LongInt): LongInt;
begin
  { the store is filled first, if there is too little in it }
  if FBitCount < Count then
    FillBits(Count);
  Dec(FBitCount, Count);
  Result := LongInt(FBitBuffer shr FBitCount) and (1 shl Count - 1);
end;

{ half of the numbers that fit in Count bits are below zero }
function TJpegDecoder.TakeSigned(Count: LongInt): LongInt;
begin
  Result := TakeBits(Count);
  if Result < 1 shl (Count - 1) then
    Result := Result - 1 shl Count + 1;
end;

{ one code }
function TJpegDecoder.TakeSymbol(const Table: THuffman): LongInt;
var
  Size, Code: LongInt;
begin
  { it is enough if 8 bits are there }
  if FBitCount < kLookahead then
    FillBits(0);
  Size := 1;
  if FBitCount >= kLookahead then
  begin
    { most codes are short and are found at once }
    Code := Table.Lookup[Byte(FBitBuffer shr (FBitCount - kLookahead))];
    Size := Code shr 8;
    if Size <= kLookahead then
    begin
      Dec(FBitCount, Size);
      Exit(Code and $FF);
    end;
  end;
  { longer ones are read bit by bit }
  Code := TakeBits(Size);
  while Code > Table.LastCode[Size] do
  begin
    Code := Code shl 1 or TakeBits(1);
    Inc(Size);
  end;
  { no code is so long }
  if Size > 16 then
  begin
    WarnBroken;
    Exit(0);
  end;
  Result := Table.Values[Byte(Code + Table.Offset[Size])];
end;

{ TJpegDecoder: blocks }

{ all numbers of the blocks at once }
procedure TJpegDecoder.ReadUnitSequential(const Blocks: array of PBlock);
var
  I, K, S: LongInt;
  Component: PComponent;
  Ac: ^THuffman;
begin
  { nothing more will come: the blocks stay as they are }
  if FIsShort then
    Exit;
  for I := 0 to FBlocksInUnit - 1 do
  begin
    Component := @FComponents[FInScan[FBlockOwner[I]]];
    { the first number: how many bits the difference has, and then the difference }
    S := TakeSymbol(FDc[Component.DcTable]);
    if S <> 0 then
      S := TakeSigned(S);
    if FState <> kRunning then
      Exit;
    Component.LastDc := Component.LastDc + S;
    Blocks[I][0] := SmallInt(Component.LastDc);
    { the others: how many zeros go before, and how many bits the number has }
    Ac := @FAc[Component.AcTable];
    K := 1;
    while K < 64 do
    begin
      S := TakeSymbol(Ac^);
      if S and 15 <> 0 then
      begin
        K := K + S shr 4;
        S := TakeSigned(S and 15);
        if FState <> kRunning then
          Exit;
        Blocks[I][kZigzag[K]] := S;
      end
      { sixteen zeros }
      else if S = $F0 then
        K := K + 15
      { the rest of the block is 0 }
      else
        Break;
      Inc(K);
    end;
    if FState <> kRunning then
      Exit;
  end;
end;

{ a progressive picture: the upper bits of the first numbers }
procedure TJpegDecoder.ReadUnitDcFirst(const Blocks: array of PBlock);
var
  I, S: LongInt;
  Component: PComponent;
begin
  if FIsShort then
    Exit;
  for I := 0 to FBlocksInUnit - 1 do
  begin
    Component := @FComponents[FInScan[FBlockOwner[I]]];
    S := TakeSymbol(FDc[Component.DcTable]);
    if S <> 0 then
      S := TakeSigned(S);
    if FState <> kRunning then
      Exit;
    { the sum may not overflow }
    if Abs(Int64(S) + Component.LastDc) > High(LongInt) then
    begin
      Fail;
      Exit;
    end;
    Component.LastDc := Component.LastDc + S;
    { the lower bits come in later scans }
    Blocks[I][0] := SmallInt(Component.LastDc shl FLow);
  end;
end;

{ the upper bits of some of the other numbers. There is only one component }
procedure TJpegDecoder.ReadUnitAcFirst(Block: PBlock);
var
  K, S, Run: LongInt;
  Table: ^THuffman;
begin
  if FIsShort then
    Exit;
  { this block has nothing }
  if FEndOfBandRun > 0 then
  begin
    Dec(FEndOfBandRun);
    Exit;
  end;
  Table := @FAc[FComponents[FInScan[0]].AcTable];
  K := FFirst;
  while K <= FLast do
  begin
    { the zeros before the number, and its bits }
    S := TakeSymbol(Table^);
    Run := S shr 4;
    S := S and 15;
    if S <> 0 then
    begin
      K := K + Run;
      S := TakeSigned(S);
      if FState <> kRunning then
        Exit;
      Block[kZigzag[K]] := SmallInt(S shl FLow);
    end
    { sixteen zeros }
    else if Run = 15 then
      K := K + 15
    else
    begin
      { this block ends here, and so do some more }
      FEndOfBandRun := 1 shl Run - 1;
      if Run > 0 then
        FEndOfBandRun := FEndOfBandRun + TakeBits(Run);
      Exit;
    end;
    if FState <> kRunning then
      Exit;
    Inc(K);
  end;
end;

{ one bit more of each first number }
procedure TJpegDecoder.ReadUnitDcRefine(const Blocks: array of PBlock);
var
  I, Bit: LongInt;
begin
  for I := 0 to FBlocksInUnit - 1 do
  begin
    Bit := TakeBits(1);
    if FState <> kRunning then
      Exit;
    if Bit <> 0 then
      Blocks[I][0] := SmallInt(Blocks[I][0] or 1 shl FLow);
  end;
end;

{ one bit more of the other numbers, and those that were 0 until now }
procedure TJpegDecoder.ReadUnitAcRefine(Block: PBlock);
var
  Added: array[0..63] of Byte;
  AddedCount: LongInt;

  { another bit for a number that is not zero }
  procedure Refine(var Value: SmallInt);
  begin
    { it is 0, or the number has it already }
    if (TakeBits(1) = 0) or (FState <> kRunning) or (Value and (1 shl FLow) <> 0) then
      Exit;
    if Value >= 0 then
      Value := SmallInt(Value + 1 shl FLow)
    else
      Value := SmallInt(Value - 1 shl FLow);
  end;

  { if the data end within it all that is new is taken back }
  procedure TakeBack;
  begin
    { the numbers that have just come in become 0 again }
    while AddedCount > 0 do
    begin
      Dec(AddedCount);
      Block[Added[AddedCount]] := 0;
    end;
  end;

var
  K, S, Run: LongInt;
  Table: ^THuffman;
begin
  if FIsShort then
    Exit;
  Table := @FAc[FComponents[FInScan[0]].AcTable];
  AddedCount := 0;
  K := FFirst;
  if FEndOfBandRun = 0 then
    while K <= FLast do
    begin
      { the zeros before a new number }
      S := TakeSymbol(Table^);
      Run := S shr 4;
      S := S and 15;
      if S <> 0 then
      begin
        { a new number can only be 1 or -1 in this bit }
        if S <> 1 then
          WarnBroken;
        S := 1 shl FLow;
        if TakeBits(1) = 0 then
          S := -S;
      end
      { the block has no more new numbers, and neither have some that follow }
      else if Run <> 15 then
      begin
        FEndOfBandRun := 1 shl Run;
        if Run > 0 then
          FEndOfBandRun := FEndOfBandRun + TakeBits(Run);
        Break;
      end;
      { over the next Run zeros, and refines what lies between them }
      repeat
        if FState <> kRunning then
        begin
          TakeBack;
          Exit;
        end;
        if Block[kZigzag[K]] <> 0 then
          Refine(Block[kZigzag[K]])
        else
        begin
          Dec(Run);
          if Run < 0 then
            Break;
        end;
        Inc(K);
      until K > FLast;
      { the new number goes to its place }
      if S <> 0 then
      begin
        Block[kZigzag[K]] := S;
        Added[AddedCount] := kZigzag[K];
        Inc(AddedCount);
      end;
      Inc(K);
    end;
  { without new numbers the old ones still get their bits }
  if FEndOfBandRun > 0 then
  begin
    while K <= FLast do
    begin
      if Block[kZigzag[K]] <> 0 then
        Refine(Block[kZigzag[K]]);
      Inc(K);
    end;
    Dec(FEndOfBandRun);
  end;
  if FState <> kRunning then
    TakeBack;
end;

{ reads one unit, in the way the scan says }
procedure TJpegDecoder.ReadUnit(const Blocks: array of PBlock);
begin
  { it is time for a restart }
  if (FRestartInterval > 0) and (FUntilRestart = 0) then
  begin
    ReadRestart;
    if FState <> kRunning then
      Exit;
  end;
  { one of the five kinds }
  if not FIsProgressive then
    ReadUnitSequential(Blocks)
  else if (FFirst = 0) and (FHigh = 0) then
    ReadUnitDcFirst(Blocks)
  else if FFirst = 0 then
    ReadUnitDcRefine(Blocks)
  else if FHigh = 0 then
    ReadUnitAcFirst(Blocks[0])
  else
    ReadUnitAcRefine(Blocks[0]);
  { one unit less until the next }
  if FRestartInterval > 0 then
    Dec(FUntilRestart);
end;

{ as many blocks as belong to FMaxV * 8 lines. They are kept, or made samples of at once if IsDirect }
function TJpegDecoder.ReadRow(IsDirect: Boolean): TEvent;
var
  Direct: array[0..kJpegMaxBlocksInUnit - 1] of TBlock;
  Blocks: array[0..kJpegMaxBlocksInUnit - 1] of PBlock;
  Component: PComponent;
  UnitRow, UnitRows, Column, I, X, Y, Next, BlockX, BlockY: LongInt;
begin
  Result := kNothing;
  { with one component a row has several rows of blocks }
  UnitRows := 1;
  if FInScanCount = 1 then
  begin
    Component := @FComponents[FInScan[0]];
    UnitRows := Component.V;
    if FInputRow = FRowCount - 1 then
      UnitRows := Component.LastRowHeight;
  end;
  { the blocks are either kept here only for a moment, or stay with the component }
  for I := 0 to High(Blocks) do
    Blocks[I] := @Direct[I];
  for UnitRow := 0 to UnitRows - 1 do
    for Column := 0 to FUnitsAcross - 1 do
    begin
      if IsDirect then
        FillChar(Direct, FBlocksInUnit * SizeOf(TBlock), 0)
      else
      begin
        Next := 0;
        { where the blocks of this unit are }
        for I := 0 to FInScanCount - 1 do
        begin
          Component := @FComponents[FInScan[I]];
          for Y := 0 to Component.UnitV - 1 do
            for X := 0 to Component.UnitH - 1 do
            begin
              Blocks[Next] := @Component.Blocks[(FInputRow * Component.V + UnitRow + Y) * Component.BlockStride +
                Column * Component.UnitH + X];
              Inc(Next);
            end;
        end;
      end;
      { so far the data are good }
      if not FIsShort then
        FLastGoodRow := FInputRow;
      ReadUnit(Blocks);
      if FState <> kRunning then
        Exit;
      if not IsDirect then
        Continue;
      { they are drawn at once }
      Next := 0;
      for I := 0 to FInScanCount - 1 do
      begin
        Component := @FComponents[FInScan[I]];
        for Y := 0 to Component.UnitV - 1 do
          for X := 0 to Component.UnitH - 1 do
          begin
            BlockX := Column * Component.UnitH + X;
            BlockY := FInputRow * Component.V + UnitRow + Y;
            { blocks beyond the edge are not drawn }
            if (BlockX < Component.BlocksAcross) and (BlockY < Component.BlocksDown) then
              DrawBlock(Component^, Direct[Next], BlockX, BlockY);
            Inc(Next);
          end;
      end;
    end;
  Inc(FInputRow);
  Result := kRowRead;
  if FInputRow = FRowCount then
  begin
    FIsInScan := False;
    Result := kScanRead;
  end;
end;

{ a row, or the markers between two scans. kNothing if there is no more, or something is wrong }
function TJpegDecoder.ReadMore: TEvent;
begin
  { nothing comes after the end }
  if FHasEnded then
    Exit(kPictureEnds);
  if FState <> kRunning then
    Exit(kNothing);
  { in the middle of a scan }
  if FIsInScan then
    Exit(ReadRow(False));
  { between two scans }
  Result := ReadMarkers;
  if Result = kPictureEnds then
    FHasEnded := True
  else if Result = kScanBegins then
    StartScan;
  if FState <> kRunning then
    Result := kNothing;
end;

{ from blocks to samples }

{ a number with 13 bits after the point }
function Fix(const X: Double): LongInt; inline;
begin
  Result := Round(X * 8192);
end;

{ rounded to the nearest }
function ScaleDown(X: LongInt; Shift: LongInt): LongInt; inline;
begin
  Result := SarLongint(X + LongInt(1) shl (Shift - 1), Shift);
end;

{ the inverse of a discrete cosine transform in one direction, to Size numbers from as many. The numbers are InStep
  and OutStep from each other. Those that become 4 or 2 of 8 have one and two bits more to be shifted.
  Some sums are cut to 16 bits, as the original has it where it works on several numbers at once: that shows only in
  broken files }
procedure Transform(Size: LongInt; Src: PLongInt; InStep: LongInt; Dst: PLongInt; OutStep, Shift: LongInt);
var
  T0, T1, T2, T3, T10, T11, T12, T13, Z1, Z2, Z3, Z4, Z5: LongInt;
begin
  case Size of
    8:
      begin
        { only the first number is there: all are the same }
        if (Src[InStep] or Src[InStep * 2] or Src[InStep * 3] or Src[InStep * 4] or Src[InStep * 5] or
          Src[InStep * 6] or Src[InStep * 7]) = 0 then
        begin
          T0 := ScaleDown(Src[0] shl 13, Shift);
          for T1 := 0 to 7 do
            Dst[T1 * OutStep] := T0;
          Exit;
        end;
        { the even numbers }
        Z2 := Src[InStep * 2];
        Z3 := Src[InStep * 6];
        Z1 := (Z2 + Z3) * Fix(0.541196100);
        T2 := Z1 - Z3 * Fix(1.847759065);
        T3 := Z1 + Z2 * Fix(0.765366865);
        T0 := SmallInt(Src[0] + Src[InStep * 4]) shl 13;
        T1 := SmallInt(Src[0] - Src[InStep * 4]) shl 13;
        T10 := T0 + T3;
        T13 := T0 - T3;
        T11 := T1 + T2;
        T12 := T1 - T2;
        { the odd numbers }
        T0 := Src[InStep * 7];
        T1 := Src[InStep * 5];
        T2 := Src[InStep * 3];
        T3 := Src[InStep];
        Z1 := T0 + T3;
        Z2 := T1 + T2;
        Z3 := SmallInt(T0 + T2);
        Z4 := SmallInt(T1 + T3);
        Z5 := (Z3 + Z4) * Fix(1.175875602);
        T0 := T0 * Fix(0.298631336);
        T1 := T1 * Fix(2.053119869);
        T2 := T2 * Fix(3.072711026);
        T3 := T3 * Fix(1.501321110);
        Z1 := -Z1 * Fix(0.899976223);
        Z2 := -Z2 * Fix(2.562915447);
        Z3 := Z5 - Z3 * Fix(1.961570560);
        Z4 := Z5 - Z4 * Fix(0.390180644);
        { their sums and differences are the results }
        T0 := T0 + Z1 + Z3;
        T1 := T1 + Z2 + Z4;
        T2 := T2 + Z2 + Z3;
        T3 := T3 + Z1 + Z4;
        Dst[0] := ScaleDown(T10 + T3, Shift);
        Dst[OutStep * 7] := ScaleDown(T10 - T3, Shift);
        Dst[OutStep] := ScaleDown(T11 + T2, Shift);
        Dst[OutStep * 6] := ScaleDown(T11 - T2, Shift);
        Dst[OutStep * 2] := ScaleDown(T12 + T1, Shift);
        Dst[OutStep * 5] := ScaleDown(T12 - T1, Shift);
        Dst[OutStep * 3] := ScaleDown(T13 + T0, Shift);
        Dst[OutStep * 4] := ScaleDown(T13 - T0, Shift);
      end;
    { the other sizes have shorter forms, each with its own numbers }
    7:
      begin
        T13 := Src[0] shl 13;
        Z1 := Src[InStep * 2];
        Z2 := Src[InStep * 4];
        Z3 := Src[InStep * 6];
        T10 := (Z2 - Z3) * Fix(0.881747734);
        T12 := (Z1 - Z2) * Fix(0.314692123);
        T11 := T10 + T12 + T13 - Z2 * Fix(1.841218003);
        T0 := Z1 + Z3;
        Z2 := Z2 - T0;
        T0 := T0 * Fix(1.274162392) + T13;
        T10 := T10 + T0 - Z3 * Fix(0.077722536);
        T12 := T12 + T0 - Z1 * Fix(2.470602249);
        T13 := T13 + Z2 * Fix(1.414213562);
        Z1 := Src[InStep];
        Z2 := Src[InStep * 3];
        Z3 := Src[InStep * 5];
        T1 := (Z1 + Z2) * Fix(0.935414347);
        T2 := (Z1 - Z2) * Fix(0.170262339);
        T0 := T1 - T2;
        T1 := T1 + T2;
        T2 := -(Z2 + Z3) * Fix(1.378756276);
        T1 := T1 + T2;
        Z2 := (Z1 + Z3) * Fix(0.613604268);
        T0 := T0 + Z2;
        T2 := T2 + Z2 + Z3 * Fix(1.870828693);
        Dst[0] := ScaleDown(T10 + T0, Shift);
        Dst[OutStep * 6] := ScaleDown(T10 - T0, Shift);
        Dst[OutStep] := ScaleDown(T11 + T1, Shift);
        Dst[OutStep * 5] := ScaleDown(T11 - T1, Shift);
        Dst[OutStep * 2] := ScaleDown(T12 + T2, Shift);
        Dst[OutStep * 4] := ScaleDown(T12 - T2, Shift);
        Dst[OutStep * 3] := ScaleDown(T13, Shift);
      end;
    6:
      begin
        T0 := Src[0] shl 13;
        T10 := Src[InStep * 4] * Fix(0.707106781);
        T1 := T0 + T10;
        T11 := T0 - T10 - T10;
        T0 := Src[InStep * 2] * Fix(1.224744871);
        T10 := T1 + T0;
        T12 := T1 - T0;
        Z1 := Src[InStep];
        Z2 := Src[InStep * 3];
        Z3 := Src[InStep * 5];
        T1 := (Z1 + Z3) * Fix(0.366025404);
        T0 := T1 + (Z1 + Z2) shl 13;
        T2 := T1 + (Z3 - Z2) shl 13;
        T1 := (Z1 - Z2 - Z3) shl 13;
        Dst[0] := ScaleDown(T10 + T0, Shift);
        Dst[OutStep * 5] := ScaleDown(T10 - T0, Shift);
        Dst[OutStep] := ScaleDown(T11 + T1, Shift);
        Dst[OutStep * 4] := ScaleDown(T11 - T1, Shift);
        Dst[OutStep * 2] := ScaleDown(T12 + T2, Shift);
        Dst[OutStep * 3] := ScaleDown(T12 - T2, Shift);
      end;
    5:
      begin
        T12 := Src[0] shl 13;
        T0 := Src[InStep * 2];
        T1 := Src[InStep * 4];
        Z1 := (T0 + T1) * Fix(0.790569415);
        Z2 := (T0 - T1) * Fix(0.353553391);
        Z3 := T12 + Z2;
        T10 := Z3 + Z1;
        T11 := Z3 - Z1;
        T12 := T12 - Z2 shl 2;
        Z2 := Src[InStep];
        Z3 := Src[InStep * 3];
        Z1 := (Z2 + Z3) * Fix(0.831253876);
        T0 := Z1 + Z2 * Fix(0.513743148);
        T1 := Z1 - Z3 * Fix(2.176250899);
        Dst[0] := ScaleDown(T10 + T0, Shift);
        Dst[OutStep * 4] := ScaleDown(T10 - T0, Shift);
        Dst[OutStep] := ScaleDown(T11 + T1, Shift);
        Dst[OutStep * 3] := ScaleDown(T11 - T1, Shift);
        Dst[OutStep * 2] := ScaleDown(T12, Shift);
      end;
    { half of the size, from all 8 numbers but one }
    4:
      begin
        T0 := Src[0] shl 14;
        T2 := Src[InStep * 2] * Fix(1.847759065) - Src[InStep * 6] * Fix(0.765366865);
        T10 := T0 + T2;
        T12 := T0 - T2;
        Z1 := Src[InStep * 7];
        Z2 := Src[InStep * 5];
        Z3 := Src[InStep * 3];
        Z4 := Src[InStep];
        T0 := -Z1 * Fix(0.211164243) + Z2 * Fix(1.451774981) - Z3 * Fix(2.172734803) + Z4 * Fix(1.061594337);
        T2 := -Z1 * Fix(0.509795579) - Z2 * Fix(0.601344887) + Z3 * Fix(0.899976223) + Z4 * Fix(2.562915447);
        Dst[0] := ScaleDown(T10 + T2, Shift + 1);
        Dst[OutStep * 3] := ScaleDown(T10 - T2, Shift + 1);
        Dst[OutStep] := ScaleDown(T12 + T0, Shift + 1);
        Dst[OutStep * 2] := ScaleDown(T12 - T0, Shift + 1);
      end;
    3:
      begin
        T0 := Src[0] shl 13;
        T12 := Src[InStep * 2] * Fix(0.707106781);
        T10 := T0 + T12;
        T2 := T0 - T12 - T12;
        T0 := Src[InStep] * Fix(1.224744871);
        Dst[0] := ScaleDown(T10 + T0, Shift);
        Dst[OutStep * 2] := ScaleDown(T10 - T0, Shift);
        Dst[OutStep] := ScaleDown(T2, Shift);
      end;
    { a quarter of it }
    2:
      begin
        T10 := Src[0] shl 15;
        T0 := -Src[InStep * 7] * Fix(0.720959822) + Src[InStep * 5] * Fix(0.850430095) -
          Src[InStep * 3] * Fix(1.272758580) + Src[InStep] * Fix(3.624509785);
        Dst[0] := ScaleDown(T10 + T0, Shift + 2);
        Dst[OutStep] := ScaleDown(T10 - T0, Shift + 2);
      end;
  end;
end;

{ Column and Row are its place among the blocks of the component }
procedure TJpegDecoder.DrawBlock(const Component: TComponent; const Block: TBlock; Column, Row: LongInt);
const
  { there are two bits more between the two passes, and the transform makes numbers 8 times larger }
  kShift1 = 11;
  kShift2 = 18;
var
  Values, Half: array[0..63] of LongInt;
  Line: array[0..7] of LongInt;
  Dst: PByte;
  I, J, Columns: LongInt;
  IsFlat: Boolean;
begin
  { where the block is among the samples }
  Dst := @Component.Samples[(Int64(Row) * Component.SampleStride + Column) * Component.Size];
  { only the mean value of the block counts }
  if Component.Size = 1 then
  begin
    Dst^ := EnsureRange(ScaleDown(SmallInt(Block[0] * Component.Quant[0]), 3) + 128, 0, 255);
    Exit;
  end;
  { are all lines the same? }
  IsFlat := True;
  { the numbers are multiplied by the table }
  for I := 0 to 63 do
  begin
    Values[I] := SmallInt(Block[I] * Component.Quant[I]);
    IsFlat := IsFlat and ((I < 8) or (Block[I] = 0));
  end;
  { half and a quarter of the size are made of all 8 numbers }
  Columns := Component.Size;
  if Columns in [2, 4] then
    Columns := 8;
  { first the columns, and then the lines }
  for I := 0 to Columns - 1 do
    Transform(Component.Size, @Values[I], 8, @Half[I], 8, kShift1);
  { rounded to what the original can hold between the two }
  for I := 0 to 63 do
    if IsFlat then
      Half[I] := SmallInt(Half[I])
    else
      Half[I] := EnsureRange(Half[I], Low(SmallInt), High(SmallInt));
  for J := 0 to Component.Size - 1 do
  begin
    Transform(Component.Size, @Half[J * 8], 1, @Line, 1, kShift2);
    { 0 is in the middle, so 128 is added }
    for I := 0 to Component.Size - 1 do
      Dst[I] := EnsureRange(Line[I] + 128, 0, 255);
    Dst := Dst + Component.SampleStride;
  end;
end;

{ TJpegDecoder: a picture of the samples }

{ how large everything becomes, and how it is stretched to the whole size }
procedure TJpegDecoder.SetUpOutput;
var
  I: LongInt;
  Component: PComponent;
  IsFancy: Boolean;
begin
  { colours are mixed only if the picture is not too small }
  IsFancy := FScale > 1;
  for I := 0 to FCount - 1 do
  begin
    Component := @FComponents[I];
    { colours that there are fewer of need not be made smaller as much }
    Component.Size := FScale;
    while (Component.Size < 8) and (FMaxH * FScale mod (Component.H * Component.Size * 2) = 0) and
      (FMaxV * FScale mod (Component.V * Component.Size * 2) = 0) do
      Component.Size := Component.Size * 2;
    { the samples that lie in the picture, and those that there is room for }
    Component.SamplesAcross := DivideUp(Int64(FWidth) * Component.H * Component.Size, FMaxH * 8);
    Component.SamplesDown := DivideUp(Int64(FHeight) * Component.V * Component.Size, FMaxV * 8);
    Component.SampleStride := Component.BlocksAcross * Component.Size;
    Component.Samples := nil;
    SetLength(Component.Samples, Int64(Component.SampleStride) * Component.BlocksDown * Component.Size);
    if FHasSeveralScans then
    begin
      { a unit may reach over the edge }
      Component.BlockStride := DivideUp(Component.BlocksAcross, Component.H) * Component.H;
      SetLength(Component.Blocks, Int64(Component.BlockStride) * DivideUp(Component.BlocksDown, Component.V) *
        Component.V);
    end;
    { they must be whole times smaller }
    if (FMaxH * FScale mod (Component.H * Component.Size) <> 0) or
      (FMaxV * FScale mod (Component.V * Component.Size) <> 0) then
    begin
      Fail;
      Exit;
    end;
    { how much each sample is stretched }
    Component.ExpandH := FMaxH * FScale div (Component.H * Component.Size);
    Component.ExpandV := FMaxV * FScale div (Component.V * Component.Size);
    { the simplest way is to repeat it }
    Component.Upsampling := kUpRepeat;
    if (Component.ExpandH = 1) and (Component.ExpandV = 1) then
      Component.Upsampling := kUpNone
    { the better ways: mixed with the neighbours }
    else if IsFancy and (Component.ExpandH = 1) and (Component.ExpandV = 2) then
      Component.Upsampling := kUpDown
    else if IsFancy and (Component.ExpandH = 2) and (Component.SamplesAcross > 2) then
      if Component.ExpandV = 1 then
        Component.Upsampling := kUpAcross
      else if Component.ExpandV = 2 then
        Component.Upsampling := kUpBoth;
  end;
end;

{ Count samples of a line become twice as many. Each is mixed with the neighbour it is nearer to }
procedure MixAcross(Src, Dst: PByte; Count: LongInt);
var
  I: LongInt;
begin
  { the first and the last have a neighbour on one side only }
  Dst[0] := Src[0];
  for I := 0 to Count - 2 do
  begin
    { three quarters of the nearer one }
    Dst[I * 2 + 1] := (Src[I] * 3 + Src[I + 1] + 2) shr 2;
    Dst[I * 2 + 2] := (Src[I + 1] * 3 + Src[I] + 1) shr 2;
  end;
  Dst[Count * 2 - 1] := Src[Count - 1];
end;

{ the same with a line above or below, Other }
procedure MixBoth(Src, Other, Dst: PByte; Count: LongInt);
var
  I, This, Next: LongInt;
begin
  { first the two lines, and then the neighbours }
  This := Src[0] * 3 + Other[0];
  Dst[0] := (This * 4 + 8) shr 4;
  for I := 0 to Count - 2 do
  begin
    Next := Src[I + 1] * 3 + Other[I + 1];
    Dst[I * 2 + 1] := (This * 3 + Next + 7) shr 4;
    Dst[I * 2 + 2] := (Next * 3 + This + 8) shr 4;
    This := Next;
  end;
  Dst[Count * 2 - 1] := (This * 4 + 7) shr 4;
end;

{ what lies outside of a byte goes to its nearest end }
function ClampToByte(X: LongInt): LongInt; inline;
begin
  if LongWord(X) <= 255 then
    Result := X
  else if X < 0 then
    Result := 0
  else
    Result := 255;
end;

{ all lines that can be made of the first RowsRead rows of blocks }
procedure TJpegDecoder.DrawRows(RowsRead: LongInt; Pixels: PLongWord; Stride: SizeInt);
{ how much the two differences count for each colour }
const
  { of 65536 }
  kCrToR = 91881;
  kCbToB = 116130;
  kCrToG = 46802;
  kCbToG = 22554;
var
  Lines: array[0..3] of TBytes;
  From: array[0..3] of PByte;
  Component: PComponent;
  Src, Other: PByte;
  Y, I, X, Rows, Row, Nearest, R, G, B, K, Cb, Cr: LongInt;
begin
  Rows := FOutputHeight;
  { the picture is not complete }
  if RowsRead < FRowCount then
  begin
    Rows := RowsRead * FMaxV * FScale;
    { the last lines are mixed with those that come after them }
    for I := 0 to FCount - 1 do
      if FComponents[I].Upsampling in [kUpDown, kUpBoth] then
      begin
        Rows := Rows - FMaxV;
        Break;
      end;
  end;
  { a line of samples for each component, in the full size }
  for I := 0 to FCount - 1 do
  begin
    Lines[I] := nil;
    SetLength(Lines[I], FOutputWidth + 8);
  end;
  for Y := 0 to Rows - 1 do
  begin
    for I := 0 to FCount - 1 do
    begin
      Component := @FComponents[I];
      { the line of samples that belongs to it, and the nearest other one }
      Row := Y div Component.ExpandV;
      Src := @Component.Samples[Int64(Row) * Component.SampleStride];
      Nearest := Row + 1;
      if Y mod Component.ExpandV = 0 then
        Nearest := Row - 1;
      Nearest := EnsureRange(Nearest, 0, Component.SamplesDown - 1);
      Other := @Component.Samples[Int64(Nearest) * Component.SampleStride];
      From[I] := @Lines[I][0];
      { how the line is stretched }
      case Component.Upsampling of
        kUpNone: From[I] := Src;
        kUpRepeat:
          for X := 0 to FOutputWidth - 1 do
            Lines[I][X] := Src[X div Component.ExpandH];
        kUpAcross: MixAcross(Src, From[I], Component.SamplesAcross);
        kUpDown:
          for X := 0 to FOutputWidth - 1 do
            Lines[I][X] := (Src[X] * 3 + Other[X] + 1 + Y mod 2) shr 2;
        kUpBoth: MixBoth(Src, Other, From[I], Component.SamplesAcross);
      end;
    end;
    { the samples become colours }
    for X := 0 to FOutputWidth - 1 do
    begin
      R := From[0][X];
      G := R;
      B := R;
      if FCount > 1 then
      begin
        G := From[1][X];
        B := From[2][X];
      end;
      { from brightness and two differences to red, green and blue }
      if FColorSpace in [kJpegYCbCr, kJpegYCCK] then
      begin
        K := R;
        Cb := G - 128;
        Cr := B - 128;
        R := ClampToByte(K + SarLongint(Cr * kCrToR + 32768, 16));
        G := ClampToByte(K + SarLongint(-Cb * kCbToG - Cr * kCrToG + 32768, 16));
        B := ClampToByte(K + SarLongint(Cb * kCbToB + 32768, 16));
        { these are the inks, so what is not covered is the colour }
        if FColorSpace = kJpegYCCK then
        begin
          R := 255 - R;
          G := 255 - G;
          B := 255 - B;
        end;
      end;
      { the black ink }
      if FCount = 4 then
      begin
        { 255 is no ink: files of Adobe have it so, and others are taken for such }
        K := From[3][X];
        R := R * K div 255;
        G := G * K div 255;
        B := B * K div 255;
      end;
      { without any transparency }
      Pixels[Y * Stride + X] := $FF000000 or LongWord(R shl 16 or G shl 8 or B);
    end;
  end;
end;

{ is it worth to guess what later scans will bring? }
function TJpegDecoder.CanSmooth: Boolean;
const
  kNeeded: array[0..9] of Byte = (0, 1, 8, 16, 9, 2, 3, 10, 17, 24);
var
  I, J: LongInt;
  Component: PComponent;
begin
  Result := False;
  { only a progressive picture can have parts missing }
  if not FIsProgressive then
    Exit;
  for I := 0 to FCount - 1 do
  begin
    Component := @FComponents[I];
    { the mean values must be there, or nothing can be guessed }
    if not Component.HasQuant or (Component.Bits[0] < 0) then
      Exit(False);
    { and the tables must have no zeros }
    for J := 0 to 9 do
      if Component.Quant[kNeeded[J]] = 0 then
        Exit(False);
    { how precise the numbers are is kept, since it changes while the scans go on }
    Component.PassBits[0] := Component.Bits[0];
    for J := 1 to 9 do
    begin
      Component.PassBitsBefore[J] := -1;
      if FScan > 1 then
        Component.PassBitsBefore[J] := Component.BitsBefore[J];
      Component.PassBits[J] := Component.Bits[J];
      { there is something to be guessed }
      if Component.Bits[J] <> 0 then
        Result := True;
    end;
  end;
end;

{ draws the blocks of a row. What is not known of them is guessed from the blocks around }
procedure TJpegDecoder.SmoothRow(var Component: TComponent; Row: LongInt);
type
  TWeights = array[0..24] of ShortInt;
const
  { for each number of a block that is guessed, what the 25 blocks around count for: if their mean values are all that
    is known }
  kWeights: array[0..9] of TWeights = (
    (-2, -6, -8, -6, -2, -6, 6, 42, 6, -6, -8, 42, 127, 42, -8, -6, 6, 42, 6, -6, -2, -6, -8, -6, -2),
    (-1, -1, 0, 1, 1, -3, 13, 0, -13, 3, -3, 38, 0, -38, 3, -3, 13, 0, -13, 3, -1, -1, 0, 1, 1),
    (-1, -3, -3, -3, -1, -1, 13, 38, 13, -1, 0, 0, 0, 0, 0, 1, -13, -38, -13, 1, 1, 3, 3, 3, 1),
    (0, 0, 1, 0, 0, 0, 2, 7, 2, 0, 0, -5, -14, -5, 0, 0, 2, 7, 2, 0, 0, 0, 1, 0, 0),
    (-1, 0, 0, 0, 1, 0, 9, 0, -9, 0, 0, 0, 0, 0, 0, 0, -9, 0, 9, 0, 1, 0, 0, 0, -1),
    (0, 0, 0, 0, 0, 0, 2, -5, 2, 0, 1, 7, -14, 7, 1, 0, 2, -5, 2, 0, 0, 0, 0, 0, 0),
    (0, 0, 0, 0, 0, 0, 1, 0, -1, 0, 0, 2, 0, -2, 0, 0, 1, 0, -1, 0, 0, 0, 0, 0, 0),
    (0, 0, 0, 0, 0, 0, 1, -3, 1, 0, 0, 0, 0, 0, 0, 0, -1, 3, -1, 0, 0, 0, 0, 0, 0),
    (0, 0, 0, 0, 0, 0, 1, 0, -1, 0, 0, -3, 0, 3, 0, 0, 1, 0, -1, 0, 0, 0, 0, 0, 0),
    (0, 0, 0, 0, 0, 0, 1, 2, 1, 0, 0, 0, 0, 0, 0, 0, -1, -2, -1, 0, 0, 0, 0, 0, 0));
  { the mean value of the block itself counts for more than fits }
  kOwnWeight = 152;
  { and if more is known }
  kOtherWeights: array[1..5] of TWeights = (
    (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -7, 50, 0, -50, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
    (0, 0, -7, 0, 0, 0, 0, 50, 0, 0, 0, 0, 0, 0, 0, 0, 0, -50, 0, 0, 0, 0, 7, 0, 0),
    (0, 0, -1, 0, 0, 0, 0, 13, 0, 0, 0, 0, -24, 0, 0, 0, 0, 13, 0, 0, 0, 0, -1, 0, 0),
    (0, -1, 0, 1, 0, -1, 10, 0, -10, 1, 0, 0, 0, 0, 0, 1, -10, 0, 10, -1, 0, 1, 0, -1, 0),
    (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, 13, -24, 13, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0));
var
  Means: array[0..24] of LongInt;
  Block: TBlock;
  Bits: ^LongInt;
  OnlyMeans: Boolean;
  Column, Last, I, J, X, Y, BlockRow, Rows, Place, Bound: LongInt;
  Sources: array[0..4] of LongInt;

  { Index is that of kZigzag }
  function Guess(Index: LongInt; const Weights: TWeights; Extra: LongInt): LongInt;
  var
    Sum, Quant: Int64;
    I: LongInt;
  begin
    Sum := Int64(Extra) * Means[12];
    { the mean values of the blocks around, each with its weight }
    for I := 0 to 24 do
      Sum := Sum + Int64(Weights[I]) * Means[I];
    Sum := Sum * Component.Quant[0];
    Quant := Component.Quant[kZigzag[Index]];
    { divided by the number of the table, and rounded }
    Result := (Quant shl 7 + Abs(Sum)) div (Quant shl 8);
    { a guess may not be larger than what the known bits allow }
    if (Index > 0) and (Bits[Index] > 0) and (Result >= 1 shl Bits[Index]) then
      Result := 1 shl Bits[Index] - 1;
    if Sum < 0 then
      Result := -Result;
  end;

begin
  { this row was not reached by the last scan }
  if Row > FLastGoodRow then
    Bits := @Component.PassBitsBefore
  else
    Bits := @Component.PassBits;
  { nothing but the mean values is known }
  OnlyMeans := True;
  for I := 1 to 9 do
    OnlyMeans := OnlyMeans and (Bits[I] = -1);
  { the last row may have fewer rows of blocks }
  Rows := Component.V;
  if Row = FRowCount - 1 then
  begin
    Rows := Component.BlocksDown mod Component.V;
    if Rows = 0 then
      Rows := Component.V;
  end;
  Last := Component.BlocksAcross - 1;
  for Y := 0 to Rows - 1 do
  begin
    { the five rows that count; at the edges the nearest one stands for those that are not there }
    BlockRow := Row * Component.V + Y;
    Place := Row * Rows + Y;
    Bound := Rows * FRowCount;
    Sources[2] := BlockRow;
    Sources[1] := BlockRow;
    if Place > 0 then
      Sources[1] := BlockRow - 1;
    Sources[0] := Sources[1];
    if Place > 1 then
      Sources[0] := BlockRow - 2;
    Sources[3] := BlockRow;
    if Place < Bound - 1 then
      Sources[3] := BlockRow + 1;
    Sources[4] := Sources[3];
    if Place < Bound - 2 then
      Sources[4] := BlockRow + 2;
    { each block of the row }
    for Column := 0 to Last do
    begin
      { the mean values of the 25 blocks }
      for I := 0 to 4 do
        for J := 0 to 4 do
        begin
          X := EnsureRange(Column + J - 2, 0, Last);
          Means[I * 5 + J] := Component.Blocks[Sources[I] * Component.BlockStride + X][0];
        end;
      { a copy: the block itself must stay as it was read }
      Block := Component.Blocks[BlockRow * Component.BlockStride + Column];
      { nine numbers are guessed, and the mean value is made smoother }
      if OnlyMeans then
      begin
        for I := 1 to 9 do
          if Block[kZigzag[I]] = 0 then
            Block[kZigzag[I]] := SmallInt(Guess(I, kWeights[I], 0));
        Block[0] := SmallInt(Guess(0, kWeights[0], kOwnWeight - kWeights[0][12]));
      end
      else
        { or only the first five, if they are not known yet }
        for I := 1 to 5 do
          if (Bits[I] <> 0) and (Block[kZigzag[I]] = 0) then
            Block[kZigzag[I]] := SmallInt(Guess(I, kOtherWeights[I], 0));
      DrawBlock(Component, Block, Column, BlockRow);
    end;
  end;
end;

{ draws all of what is known after scan ScanWanted. False if there is less than that }
function TJpegDecoder.OutputPass(ScanWanted: LongInt; Pixels: PLongWord; Stride: SizeInt): Boolean;
var
  IsSmooth: Boolean;
  Row, I, X, Y, Ahead: LongInt;
begin
  { row by row, as far as the scan has come }
  IsSmooth := CanSmooth;
  for Row := 0 to FRowCount - 1 do
  begin
    { later scans may have come this far already, or not }
    repeat
      if IsSmooth then
      begin
        Ahead := 0;
        { the smoothing looks two rows ahead }
        if FFirst = 0 then
          Ahead := 2;
        if FHasEnded or (FScan > ScanWanted) or (FScan = ScanWanted) and (FInputRow > Row + Ahead) then
          Break;
      end
      else if (FScan > ScanWanted) or (FScan = ScanWanted) and (FInputRow > Row) then
        Break;
      { the file ends here: what was drawn is what there is }
      if ReadMore = kNothing then
      begin
        if FState <> kFailed then
          DrawRows(Row, Pixels, Stride);
        Exit(False);
      end;
    until False;
    { the blocks of this row, smoothed or as they are }
    for I := 0 to FCount - 1 do
      if IsSmooth then
        SmoothRow(FComponents[I], Row)
      else
        for Y := Row * FComponents[I].V to Min((Row + 1) * FComponents[I].V, FComponents[I].BlocksDown) - 1 do
          for X := 0 to FComponents[I].BlocksAcross - 1 do
            DrawBlock(FComponents[I], FComponents[I].Blocks[Y * FComponents[I].BlockStride + X], X, Y);
  end;
  { the samples become a picture, and then the scan is read to its end }
  DrawRows(FRowCount, Pixels, Stride);
  while (FScan <= ScanWanted) and not FHasEnded do
    if ReadMore = kNothing then
      Exit(False);
  Result := True;
end;

{ all scans are read as far as possible, and then drawn }
procedure TJpegDecoder.ReadScans(Pixels: PLongWord; Stride: SizeInt);

  { are there mean values for all components? }
  function HasAll: Boolean;
  var
    I: LongInt;
  begin
    Result := True;
    if FIsProgressive then
      for I := 0 to FCount - 1 do
        Result := Result and (FComponents[I].Bits[0] >= 0);
  end;

var
  Event: TEvent;
  FirstShown, Scan: LongInt;
begin
  FirstShown := 0;
  if HasAll then
    FirstShown := FScan;
  { reads on until something is broken, or the picture ends }
  Event := kRowRead;
  { warnings of the header do not count }
  FBrokenCount := 0;
  while (FBrokenCount = 0) and not (Event in [kNothing, kPictureEnds]) do
  begin
    Event := ReadMore;
    { the first scan after which something can be shown }
    if (FirstShown = 0) and (Event in [kNothing, kScanBegins, kPictureEnds]) and HasAll then
      FirstShown := FScan;
  end;
  { there is nothing to show, or so many scans that it must be an attack }
  if (FState = kFailed) or (FirstShown = 0) or (FScan >= kMostScans) then
    Exit;
  { the last scan that is complete }
  Scan := FScan;
  if (Scan > FirstShown) and (Event <> kPictureEnds) then
    Dec(Scan);
  { draws again after each scan that comes to an end }
  while OutputPass(Scan, Pixels, Stride) and not (FHasEnded and (FScan = Scan)) do
    Scan := FScan;
end;

procedure TJpegDecoder.ReadPixels(Pixels: PLongWord; Stride: SizeInt);
begin
  { a kind that is known, but not read }
  if FIsUnsupported then
    Exit;
  SetUpOutput;
  if FState = kRunning then
    StartScan;
  if FState <> kRunning then
    Exit;
  { several scans are put together first }
  if FHasSeveralScans then
    ReadScans(Pixels, Stride)
  else
  begin
    { a single one is drawn as it is read }
    while ReadRow(True) = kRowRead do;
    if FState <> kFailed then
      DrawRows(FInputRow, Pixels, Stride);
  end;
end;

end.
