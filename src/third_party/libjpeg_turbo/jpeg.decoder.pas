{ jpeg.decoder - reads JPEG pictures. After jdapimin.c, jdapistd.c, jdmarker.c, jdinput.c, jdmaster.c, jdhuff.c,
  jdphuff.c, jstdhuff.c, jdcoefct.c, jddctmgr.c, jidctint.c, jidctred.c, jdmainct.c, jdsample.c, jdcolor.c and jutils.c
  of libjpeg-turbo, which is in Chromium 150's third_party/libjpeg_turbo; and JPEGImageReader in
  third_party/blink/renderer/platform/image-decoders/jpeg/jpeg_image_decoder.cc. Copyright 1991-2020 Thomas G. Lane,
  Guido Vollbeding; 2009-2026 D. R. Commander and others. Pascal version copyright (c) 2026 telperion2025. The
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
  kJfif: array[0..4] of Byte = (74, 70, 73, 70, 0);
  kAdobe: array[0..4] of Byte = (65, 100, 111, 98, 101);
  kExif: array[0..4] of Byte = (69, 120, 105, 102, 0);
  kIccProfile: array[0..11] of Byte = (73, 67, 67, 95, 80, 82, 79, 70, 73, 76, 69, 0);
  kLargestSide = 65500;
  { more are an attack }
  kMostScans = 100;

function HasSignature(const Data: TBytes; const Signature: array of Byte): Boolean;
begin
  Result := (Length(Data) >= Length(Signature)) and CompareMem(@Data[0], @Signature[0], Length(Signature));
end;

function DivideUp(A, B: Int64): LongInt; inline;
begin
  Result := (A + B - 1) div B;
end;

{ TJpegDecoder: reading what comes before the pixels }

constructor TJpegDecoder.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
  FScale := 8;
end;

procedure TJpegDecoder.Fail;
begin
  if FState = kRunning then
    FState := kFailed;
end;

procedure TJpegDecoder.WarnBroken;
begin
  Inc(FBrokenCount);
end;

function TJpegDecoder.TakeByte: LongInt;
begin
  if FAt >= Length(FData) then
  begin
    if FState = kRunning then
      FState := kEnded;
    Exit(0);
  end;
  Result := FData[FAt];
  Inc(FAt);
end;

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
  Size := TakeWord - 2;
  if (FState = kRunning) and (FAt + Size > Length(FData)) then
    FState := kEnded;
  if (FState <> kRunning) or (Size <= 0) then
    Exit(nil);
  Result := Copy(FData, FAt, Size);
  FAt := FAt + Size;
end;

procedure TJpegDecoder.NextMarker;
var
  C: LongInt;
begin
  repeat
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
    if (C <> 0) or (FState <> kRunning) then
      Break;
    Inc(FSkipped, 2);
  until False;
  if FState <> kRunning then
    Exit;
  if FSkipped <> 0 then
    WarnBroken;
  FSkipped := 0;
  FMarker := C;
end;

procedure TJpegDecoder.ReadFrame;
var
  Size, I, C: LongInt;
begin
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
  if (FHeight = 0) or (FWidth = 0) or (FCount = 0) or (Size - 8 <> FCount * 3) or (FCount > kJpegMaxComponents) then
  begin
    Fail;
    Exit;
  end;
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

procedure TJpegDecoder.ReadScanHeader;
var
  Size, I, J, C, Id: LongInt;
begin
  if not FHasFrame then
  begin
    Fail;
    Exit;
  end;
  Size := TakeWord;
  FInScanCount := TakeByte;
  if FState <> kRunning then
    Exit;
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
    for C := 0 to I - 1 do
      if FInScan[C] = J then
      begin
        Fail;
        Exit;
      end;
  end;
  FFirst := TakeByte;
  FLast := TakeByte;
  C := TakeByte;
  FHigh := C shr 4;
  FLow := C and 15;
  FNextRestart := 0;
  Inc(FScan);
end;

procedure TJpegDecoder.ReadHuffmanTables;
var
  Part: TBytes;
  At, I, Index, Count: LongInt;
  Table: ^THuffman;
begin
  Part := TakePart;
  At := 0;
  while (FState = kRunning) and (Length(Part) - At > 16) do
  begin
    Index := Part[At];
    Count := 0;
    for I := 1 to 16 do
      Count := Count + Part[At + I];
    if (Count > 256) or (Count > Length(Part) - At - 17) or (Index and $EF > 3) then
    begin
      Fail;
      Exit;
    end;
    if Index and $10 <> 0 then
      Table := @FAc[Index and 3]
    else
      Table := @FDc[Index];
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

procedure TJpegDecoder.ReadQuantTables;
var
  Part: TBytes;
  At, I, Index, Size: LongInt;
begin
  Part := TakePart;
  At := 0;
  while (FState = kRunning) and (At < Length(Part)) do
  begin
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
    for I := 0 to 63 do
      if Size = 1 then
        FQuantTables[Index].Values[kZigzag[I]] := Part[At + I]
      else
        FQuantTables[Index].Values[kZigzag[I]] := Part[At + I * 2] shl 8 or Part[At + I * 2 + 1];
    At := At + 64 * Size;
  end;
end;

procedure TJpegDecoder.ReadApplication(Marker: LongInt);
var
  Part: TBytes;
begin
  Part := TakePart;
  if FState <> kRunning then
    Exit;
  case Marker of
    $E0:
      if (Length(Part) >= 14) and HasSignature(Part, kJfif) then
        FHasJfif := True;
    $E1:
      if (FExif = nil) and (Length(Part) > 6) and HasSignature(Part, kExif) then
        FExif := Copy(Part, 6, Length(Part));
    $E2:
      if (Length(Part) > 14) and HasSignature(Part, kIccProfile) then
        Insert(Part, FProfileParts, Length(FProfileParts));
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
    if FMarker = 0 then
    begin
      if FHasStart then
        NextMarker
      else if TakeWord = $FFD8 then
        FMarker := $D8
      else
        Fail;
      if FState <> kRunning then
        Exit(kNothing);
    end;
    case FMarker of
      $D8:
        if FHasStart then
          Fail
        else
          FHasStart := True;
      $C0..$C3, $C9..$CB:
        begin
          FIsProgressive := FMarker in [$C2, $CA];
          FIsUnsupported := FMarker in [$C3, $C9..$CB];
          ReadFrame;
        end;
      $C5..$C8, $CD..$CF: Fail;
      $DA:
        begin
          ReadScanHeader;
          FMarker := 0;
          if FState <> kRunning then
            Exit(kNothing);
          Exit(kScanBegins);
        end;
      $D9:
        begin
          FMarker := 0;
          Exit(kPictureEnds);
        end;
      $C4: ReadHuffmanTables;
      $DB: ReadQuantTables;
      $DD:
        if TakeWord <> 4 then
          Fail
        else
          FRestartInterval := TakeWord;
      $E0..$EF: ReadApplication(FMarker);
      { what there is about arithmetic coding, comments, and how high it is }
      $CC, $FE, $DC: TakePart;
      $D0..$D7, $01: ;
    else
      Fail;
    end;
    FMarker := 0;
    if FState <> kRunning then
      Exit(kNothing);
  until False;
end;

procedure TJpegDecoder.GuessColorSpace;
begin
  FColorSpace := kJpegUnknown;
  case FCount of
    1: FColorSpace := kJpegGray;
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
        else if (FComponents[0].Id = Ord('R')) and (FComponents[1].Id = Ord('G')) and
          (FComponents[2].Id = Ord('B')) then
          FColorSpace := kJpegRGB;
      end;
    4:
      if FHasAdobe and (FAdobeTransform <> 0) then
        FColorSpace := kJpegYCCK
      else
        FColorSpace := kJpegCMYK;
  end;
end;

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
    Component := @FComponents[I];
    Component.BlocksAcross := DivideUp(Int64(FWidth) * Component.H, FMaxH * 8);
    Component.BlocksDown := DivideUp(Int64(FHeight) * Component.V, FMaxV * 8);
    for J := 0 to 63 do
      Component.Bits[J] := -1;
  end;
  FRowCount := DivideUp(FHeight, FMaxV * 8);
  FHasSeveralScans := (FInScanCount < FCount) or FIsProgressive;
end;

function TJpegDecoder.ReadInfo: Boolean;
begin
  Result := False;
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
    Parts[Index - 1] := Copy(FProfileParts[I], 14, Length(FProfileParts[I]));
    if I = Count - 1 then
      Break;
  end;
  if Length(Parts) > Length(FProfileParts) then
    Exit;
  for I := 0 to High(Parts) do
    Result := Concat(Result, Parts[I]);
end;

function TJpegDecoder.CanScale: Boolean;
begin
  Result := (FWidth mod (FMaxH * 8) = 0) and (FHeight mod (FMaxV * 8) = 0);
end;

procedure TJpegDecoder.SetScale(Value: LongInt);
begin
  FScale := Value;
  FOutputWidth := DivideUp(Int64(FWidth) * Value, 8);
  FOutputHeight := DivideUp(Int64(FHeight) * Value, 8);
end;

{ TJpegDecoder: Huffman's codes }

procedure TJpegDecoder.DeriveTable(var Table: THuffman; IsDc: Boolean);
var
  Size, I, J, Place, Code, Look: LongInt;
begin
  Place := 0;
  Code := 0;
  for I := 0 to 255 do
    Table.Lookup[I] := (kLookahead + 1) shl 8;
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
        if IsDc and (Table.Values[Place] > 15) then
        begin
          Fail;
          Exit;
        end;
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
    Code := Code shl 1;
  end;
  Table.Offset[17] := 0;
  Table.LastCode[17] := $FFFFF;
end;

{ those that this scan needs }
procedure TJpegDecoder.DeriveTables;

  procedure Derive(var Table: THuffman; IsDc: Boolean; Index: LongInt);
  begin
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
    if Table.IsThere then
      DeriveTable(Table, IsDc)
    else
      Fail;
  end;

var
  I: LongInt;
  Component: PComponent;
begin
  for I := 0 to FInScanCount - 1 do
  begin
    Component := @FComponents[FInScan[I]];
    if not FIsProgressive or (FFirst = 0) and (FHigh = 0) then
      if Component.DcTable > 3 then
        Fail
      else
        Derive(FDc[Component.DcTable], True, Component.DcTable);
    if not FIsProgressive or (FFirst > 0) then
      if Component.AcTable > 3 then
        Fail
      else
        Derive(FAc[Component.AcTable], False, Component.AcTable);
  end;
end;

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
    FUnitsAcross := DivideUp(FWidth, FMaxH * 8);
    FBlocksInUnit := 0;
    for I := 0 to FInScanCount - 1 do
    begin
      Component := @FComponents[FInScan[I]];
      Component.UnitH := Component.H;
      Component.UnitV := Component.V;
      if FBlocksInUnit + Component.H * Component.V > kJpegMaxBlocksInUnit then
      begin
        Fail;
        Exit;
      end;
      for J := 1 to Component.H * Component.V do
      begin
        FBlockOwner[FBlocksInUnit] := I;
        Inc(FBlocksInUnit);
      end;
    end;
  end;
  for I := 0 to FInScanCount - 1 do
  begin
    Component := @FComponents[FInScan[I]];
    Component.LastRowHeight := Component.BlocksDown mod Component.V;
    if Component.LastRowHeight = 0 then
      Component.LastRowHeight := Component.V;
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
  Inc(FSkipped, FBitCount div 8);
  FBitCount := 0;
  if FMarker = 0 then
    NextMarker;
  if FState <> kRunning then
    Exit;
  if FMarker = $D0 + FNextRestart then
    FMarker := 0
  else
  begin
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
      NextMarker;
      if FState <> kRunning then
        Exit;
    until False;
  end;
  FNextRestart := (FNextRestart + 1) and 7;
  for I := 0 to FInScanCount - 1 do
    FComponents[FInScan[I]].LastDc := 0;
  FEndOfBandRun := 0;
  FUntilRestart := FRestartInterval;
  if FMarker = 0 then
    FIsShort := False;
end;

procedure TJpegDecoder.FillBits(Needed: LongInt);
var
  C: LongInt;
begin
  while (FMarker = 0) and (FBitCount < kFullBits) do
  begin
    C := TakeByte;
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

function TJpegDecoder.TakeSymbol(const Table: THuffman): LongInt;
var
  Size, Code: LongInt;
begin
  if FBitCount < kLookahead then
    FillBits(0);
  Size := 1;
  if FBitCount >= kLookahead then
  begin
    Code := Table.Lookup[Byte(FBitBuffer shr (FBitCount - kLookahead))];
    Size := Code shr 8;
    if Size <= kLookahead then
    begin
      Dec(FBitCount, Size);
      Exit(Code and $FF);
    end;
  end;
  Code := TakeBits(Size);
  while Code > Table.LastCode[Size] do
  begin
    Code := Code shl 1 or TakeBits(1);
    Inc(Size);
  end;
  if Size > 16 then
  begin
    WarnBroken;
    Exit(0);
  end;
  Result := Table.Values[Byte(Code + Table.Offset[Size])];
end;

{ TJpegDecoder: blocks }

procedure TJpegDecoder.ReadUnitSequential(const Blocks: array of PBlock);
var
  I, K, S: LongInt;
  Component: PComponent;
  Ac: ^THuffman;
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
    Component.LastDc := Component.LastDc + S;
    Blocks[I][0] := SmallInt(Component.LastDc);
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
      else if S = $F0 then
        K := K + 15
      else
        Break;
      Inc(K);
    end;
    if FState <> kRunning then
      Exit;
  end;
end;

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
    if Abs(Int64(S) + Component.LastDc) > High(LongInt) then
    begin
      Fail;
      Exit;
    end;
    Component.LastDc := Component.LastDc + S;
    Blocks[I][0] := SmallInt(Component.LastDc shl FLow);
  end;
end;

procedure TJpegDecoder.ReadUnitAcFirst(Block: PBlock);
var
  K, S, Run: LongInt;
  Table: ^THuffman;
begin
  if FIsShort then
    Exit;
  if FEndOfBandRun > 0 then
  begin
    Dec(FEndOfBandRun);
    Exit;
  end;
  Table := @FAc[FComponents[FInScan[0]].AcTable];
  K := FFirst;
  while K <= FLast do
  begin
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

procedure TJpegDecoder.ReadUnitAcRefine(Block: PBlock);
var
  Added: array[0..63] of Byte;
  AddedCount: LongInt;

  { another bit for a number that is not zero }
  procedure Refine(var Value: SmallInt);
  begin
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
      S := TakeSymbol(Table^);
      Run := S shr 4;
      S := S and 15;
      if S <> 0 then
      begin
        if S <> 1 then
          WarnBroken;
        S := 1 shl FLow;
        if TakeBits(1) = 0 then
          S := -S;
      end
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
      if S <> 0 then
      begin
        Block[kZigzag[K]] := S;
        Added[AddedCount] := kZigzag[K];
        Inc(AddedCount);
      end;
      Inc(K);
    end;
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

procedure TJpegDecoder.ReadUnit(const Blocks: array of PBlock);
begin
  if (FRestartInterval > 0) and (FUntilRestart = 0) then
  begin
    ReadRestart;
    if FState <> kRunning then
      Exit;
  end;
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
  UnitRows := 1;
  if FInScanCount = 1 then
  begin
    Component := @FComponents[FInScan[0]];
    UnitRows := Component.V;
    if FInputRow = FRowCount - 1 then
      UnitRows := Component.LastRowHeight;
  end;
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
      if not FIsShort then
        FLastGoodRow := FInputRow;
      ReadUnit(Blocks);
      if FState <> kRunning then
        Exit;
      if not IsDirect then
        Continue;
      Next := 0;
      for I := 0 to FInScanCount - 1 do
      begin
        Component := @FComponents[FInScan[I]];
        for Y := 0 to Component.UnitV - 1 do
          for X := 0 to Component.UnitH - 1 do
          begin
            BlockX := Column * Component.UnitH + X;
            BlockY := FInputRow * Component.V + UnitRow + Y;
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
  if FHasEnded then
    Exit(kPictureEnds);
  if FState <> kRunning then
    Exit(kNothing);
  if FIsInScan then
    Exit(ReadRow(False));
  Result := ReadMarkers;
  if Result = kPictureEnds then
    FHasEnded := True
  else if Result = kScanBegins then
    StartScan;
  if FState <> kRunning then
    Result := kNothing;
end;

{ from blocks to samples }

function Fix(const X: Double): LongInt; inline;
begin
  Result := Round(X * 8192);
end;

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
        if (Src[InStep] or Src[InStep * 2] or Src[InStep * 3] or Src[InStep * 4] or Src[InStep * 5] or
          Src[InStep * 6] or Src[InStep * 7]) = 0 then
        begin
          T0 := ScaleDown(Src[0] shl 13, Shift);
          for T1 := 0 to 7 do
            Dst[T1 * OutStep] := T0;
          Exit;
        end;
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
  Dst := @Component.Samples[(Int64(Row) * Component.SampleStride + Column) * Component.Size];
  if Component.Size = 1 then
  begin
    Dst^ := EnsureRange(ScaleDown(SmallInt(Block[0] * Component.Quant[0]), 3) + 128, 0, 255);
    Exit;
  end;
  { are all lines the same? }
  IsFlat := True;
  for I := 0 to 63 do
  begin
    Values[I] := SmallInt(Block[I] * Component.Quant[I]);
    IsFlat := IsFlat and ((I < 8) or (Block[I] = 0));
  end;
  { half and a quarter of the size are made of all 8 numbers }
  Columns := Component.Size;
  if Columns in [2, 4] then
    Columns := 8;
  for I := 0 to Columns - 1 do
    Transform(Component.Size, @Values[I], 8, @Half[I], 8, kShift1);
  for I := 0 to 63 do
    if IsFlat then
      Half[I] := SmallInt(Half[I])
    else
      Half[I] := EnsureRange(Half[I], Low(SmallInt), High(SmallInt));
  for J := 0 to Component.Size - 1 do
  begin
    Transform(Component.Size, @Half[J * 8], 1, @Line, 1, kShift2);
    for I := 0 to Component.Size - 1 do
      Dst[I] := EnsureRange(Line[I] + 128, 0, 255);
    Dst := Dst + Component.SampleStride;
  end;
end;

{ TJpegDecoder: a picture of the samples }

procedure TJpegDecoder.SetUpOutput;
var
  I: LongInt;
  Component: PComponent;
  IsFancy: Boolean;
begin
  IsFancy := FScale > 1;
  for I := 0 to FCount - 1 do
  begin
    Component := @FComponents[I];
    { colours that there are fewer of need not be made smaller as much }
    Component.Size := FScale;
    while (Component.Size < 8) and (FMaxH * FScale mod (Component.H * Component.Size * 2) = 0) and
      (FMaxV * FScale mod (Component.V * Component.Size * 2) = 0) do
      Component.Size := Component.Size * 2;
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
    if (FMaxH * FScale mod (Component.H * Component.Size) <> 0) or
      (FMaxV * FScale mod (Component.V * Component.Size) <> 0) then
    begin
      Fail;
      Exit;
    end;
    Component.ExpandH := FMaxH * FScale div (Component.H * Component.Size);
    Component.ExpandV := FMaxV * FScale div (Component.V * Component.Size);
    Component.Upsampling := kUpRepeat;
    if (Component.ExpandH = 1) and (Component.ExpandV = 1) then
      Component.Upsampling := kUpNone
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
  Dst[0] := Src[0];
  for I := 0 to Count - 2 do
  begin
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
      Row := Y div Component.ExpandV;
      Src := @Component.Samples[Int64(Row) * Component.SampleStride];
      Nearest := Row + 1;
      if Y mod Component.ExpandV = 0 then
        Nearest := Row - 1;
      Nearest := EnsureRange(Nearest, 0, Component.SamplesDown - 1);
      Other := @Component.Samples[Int64(Nearest) * Component.SampleStride];
      From[I] := @Lines[I][0];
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
      if FColorSpace in [kJpegYCbCr, kJpegYCCK] then
      begin
        K := R;
        Cb := G - 128;
        Cr := B - 128;
        R := ClampToByte(K + SarLongint(Cr * kCrToR + 32768, 16));
        G := ClampToByte(K + SarLongint(-Cb * kCbToG - Cr * kCrToG + 32768, 16));
        B := ClampToByte(K + SarLongint(Cb * kCbToB + 32768, 16));
        if FColorSpace = kJpegYCCK then
        begin
          R := 255 - R;
          G := 255 - G;
          B := 255 - B;
        end;
      end;
      if FCount = 4 then
      begin
        { 255 is no ink: files of Adobe have it so, and others are taken for such }
        K := From[3][X];
        R := R * K div 255;
        G := G * K div 255;
        B := B * K div 255;
      end;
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
  if not FIsProgressive then
    Exit;
  for I := 0 to FCount - 1 do
  begin
    Component := @FComponents[I];
    if not Component.HasQuant or (Component.Bits[0] < 0) then
      Exit(False);
    for J := 0 to 9 do
      if Component.Quant[kNeeded[J]] = 0 then
        Exit(False);
    Component.PassBits[0] := Component.Bits[0];
    for J := 1 to 9 do
    begin
      Component.PassBitsBefore[J] := -1;
      if FScan > 1 then
        Component.PassBitsBefore[J] := Component.BitsBefore[J];
      Component.PassBits[J] := Component.Bits[J];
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
    for I := 0 to 24 do
      Sum := Sum + Int64(Weights[I]) * Means[I];
    Sum := Sum * Component.Quant[0];
    Quant := Component.Quant[kZigzag[Index]];
    Result := (Quant shl 7 + Abs(Sum)) div (Quant shl 8);
    if (Index > 0) and (Bits[Index] > 0) and (Result >= 1 shl Bits[Index]) then
      Result := 1 shl Bits[Index] - 1;
    if Sum < 0 then
      Result := -Result;
  end;

begin
  if Row > FLastGoodRow then
    Bits := @Component.PassBitsBefore
  else
    Bits := @Component.PassBits;
  OnlyMeans := True;
  for I := 1 to 9 do
    OnlyMeans := OnlyMeans and (Bits[I] = -1);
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
    for Column := 0 to Last do
    begin
      for I := 0 to 4 do
        for J := 0 to 4 do
        begin
          X := EnsureRange(Column + J - 2, 0, Last);
          Means[I * 5 + J] := Component.Blocks[Sources[I] * Component.BlockStride + X][0];
        end;
      Block := Component.Blocks[BlockRow * Component.BlockStride + Column];
      if OnlyMeans then
      begin
        for I := 1 to 9 do
          if Block[kZigzag[I]] = 0 then
            Block[kZigzag[I]] := SmallInt(Guess(I, kWeights[I], 0));
        Block[0] := SmallInt(Guess(0, kWeights[0], kOwnWeight - kWeights[0][12]));
      end
      else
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
  IsSmooth := CanSmooth;
  for Row := 0 to FRowCount - 1 do
  begin
    { later scans may have come this far already, or not }
    repeat
      if IsSmooth then
      begin
        Ahead := 0;
        if FFirst = 0 then
          Ahead := 2;
        if FHasEnded or (FScan > ScanWanted) or (FScan = ScanWanted) and (FInputRow > Row + Ahead) then
          Break;
      end
      else if (FScan > ScanWanted) or (FScan = ScanWanted) and (FInputRow > Row) then
        Break;
      if ReadMore = kNothing then
      begin
        if FState <> kFailed then
          DrawRows(Row, Pixels, Stride);
        Exit(False);
      end;
    until False;
    for I := 0 to FCount - 1 do
      if IsSmooth then
        SmoothRow(FComponents[I], Row)
      else
        for Y := Row * FComponents[I].V to Min((Row + 1) * FComponents[I].V, FComponents[I].BlocksDown) - 1 do
          for X := 0 to FComponents[I].BlocksAcross - 1 do
            DrawBlock(FComponents[I], FComponents[I].Blocks[Y * FComponents[I].BlockStride + X], X, Y);
  end;
  DrawRows(FRowCount, Pixels, Stride);
  while (FScan <= ScanWanted) and not FHasEnded do
    if ReadMore = kNothing then
      Exit(False);
  Result := True;
end;

{ all scans are read as far as possible, and then drawn }
procedure TJpegDecoder.ReadScans(Pixels: PLongWord; Stride: SizeInt);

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
  Event := kRowRead;
  { warnings of the header do not count }
  FBrokenCount := 0;
  while (FBrokenCount = 0) and not (Event in [kNothing, kPictureEnds]) do
  begin
    Event := ReadMore;
    if (FirstShown = 0) and (Event in [kNothing, kScanBegins, kPictureEnds]) and HasAll then
      FirstShown := FScan;
  end;
  if (FState = kFailed) or (FirstShown = 0) or (FScan >= kMostScans) then
    Exit;
  Scan := FScan;
  if (Scan > FirstShown) and (Event <> kPictureEnds) then
    Dec(Scan);
  while OutputPass(Scan, Pixels, Stride) and not (FHasEnded and (FScan = Scan)) do
    Scan := FScan;
end;

procedure TJpegDecoder.ReadPixels(Pixels: PLongWord; Stride: SizeInt);
begin
  if FIsUnsupported then
    Exit;
  SetUpOutput;
  if FState = kRunning then
    StartScan;
  if FState <> kRunning then
    Exit;
  if FHasSeveralScans then
    ReadScans(Pixels, Stride)
  else
  begin
    while ReadRow(True) = kRowRead do;
    if FState <> kFailed then
      DrawRows(FInputRow, Pixels, Stride);
  end;
end;

end.
