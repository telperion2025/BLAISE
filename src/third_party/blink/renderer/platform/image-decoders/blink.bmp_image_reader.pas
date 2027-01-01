{ blink.bmp_image_reader - reads BMP pictures, also those that are in icons. After Chromium 150's
  third_party/blink/renderer/platform/image-decoders/bmp/bmp_image_reader.*. Copyright (c) 2008, 2009, Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - All of a file is there from the beginning.
  - Colours are left as they are; Space and Profile say what they stand for. }
unit blink.bmp_image_reader;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$scopedenums on}

interface

uses SysUtils, skia.pixmap, skia.color_space, skia.icc;

type
  { rows with runs of the same colour, or one colour after the other }
  TBmpCompression = (kRGB, kRLE8, kRLE4, kBitFields, kAlphaBitFields, kRLE24);

  TBmpImageReader = class
  private
    FData: TBytes;
    { where it reads now, where the header began, and where the pixels are }
    FOffset, FHeaderOffset, FPixelOffset: Int64;
    { in an icon the header of the file is missing, and there is a second picture below }
    FIsInIco: Boolean;
    FHeaderSize, FColorsUsed: LongWord;
    FWidth, FHeight, FBitCount: LongInt;
    FCompression: TBmpCompression;
    { of OS/2, whose headers are shorter }
    FIsOS21x, FIsOS22x: Boolean;
    { most are written from the bottom to the top }
    FIsTopDown: Boolean;
    { red, green, blue and alpha: the bits of each, how far they are shifted, and how many there are }
    FMasks: array[0..3] of LongWord;
    FShifts, FMaskBits: array[0..3] of LongInt;
    { the palette }
    FColors: array of LongWord;
    FHasSpace, FHasProfile: Boolean;
    FBitmap: TSkBitmap;
    { where the next pixel goes }
    FX, FY: LongInt;
    { while there are only pixels that cannot be seen they are taken for those that can }
    FSeenAlpha, FSeenNoAlpha: Boolean;
    { now the second picture is read }
    FIsInAndMask: Boolean;
    { from FOffset on }
    function Byte_(Offset: LongInt): Byte; inline;
    function Word_(Offset: LongInt): LongInt; inline;
    function Long(Offset: LongInt): LongWord; inline;
    function Has(Count: Int64): Boolean; inline;
    function HasMasksInHeader: Boolean;
    function HasAlphaMaskInHeader: Boolean;
    procedure ReadCalibratedSpace;
    function IsHeaderValid: Boolean;
    function ReadMasks: Boolean;
    function ReadColors: Boolean;
    function Component(Pixel: LongWord; Index: LongInt): LongWord;
    { the pixel goes to FX and FY, and FX goes on }
    procedure Put(Color: LongWord); inline;
    procedure PutIndex(Index: LongInt);
    function IsPastEnd(Rows: LongInt): Boolean; inline;
    procedure NextRow;
    function ReadRow(Count: LongInt; IsInRun: Boolean): Boolean;
    function ReadRows: Boolean;
    function ReadRuns: Boolean;
  public
    { which colours there are. They count only if the other says so }
    Space: TSkColorSpace;
    Profile: TSkIccProfile;
    { HeaderOffset is behind the header of the file, and PixelOffset where that says that the pixels are, or 0 }
    constructor Create(const Data: TBytes; HeaderOffset, PixelOffset: Int64; IsInIco: Boolean);
    { False if there is an error in it }
    function ReadHeader: Boolean;
    { ReadHeader has to come first. False if some of the picture is not there, or broken: then only what comes before
      that is drawn }
    function ReadPixels(const Bitmap: TSkBitmap): Boolean;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    property HasSpace: Boolean read FHasSpace;
    property HasProfile: Boolean read FHasProfile;
  end;

implementation

uses Math, skia.skcms;

constructor TBmpImageReader.Create(const Data: TBytes; HeaderOffset, PixelOffset: Int64; IsInIco: Boolean);
begin
  inherited Create;
  FData := Data;
  FHeaderOffset := HeaderOffset;
  FOffset := HeaderOffset;
  FPixelOffset := PixelOffset;
  FIsInIco := IsInIco;
end;

function TBmpImageReader.Byte_(Offset: LongInt): Byte;
begin
  Result := FData[FOffset + Offset];
end;

function TBmpImageReader.Word_(Offset: LongInt): LongInt;
begin
  Result := FData[FOffset + Offset] or FData[FOffset + Offset + 1] shl 8;
end;

function TBmpImageReader.Long(Offset: LongInt): LongWord;
begin
  Result := LongWord(Word_(Offset)) or LongWord(Word_(Offset + 2)) shl 16;
end;

{ are there so many bytes left? }
function TBmpImageReader.Has(Count: Int64): Boolean;
begin
  Result := Length(FData) - FOffset >= Count;
end;

{ the length of the header says which version it is }
function TBmpImageReader.HasAlphaMaskInHeader: Boolean;
begin
  Result := (FHeaderSize = 56) and not FIsOS22x or (FHeaderSize = 108) or (FHeaderSize = 124);
end;

function TBmpImageReader.HasMasksInHeader: Boolean;
begin
  Result := (FHeaderSize = 52) and not FIsOS22x or HasAlphaMaskInHeader;
end;

{ its primaries and its gamma are in the header }
procedure TBmpImageReader.ReadCalibratedSpace;
var
  Transfer: TSkTransferFunction;

  { fixed-point numbers with 30 bits behind the point }
  function Part(Offset: LongInt): Single;
  begin
    Result := Long(Offset) * Single(1 / (1 shl 30));
  end;

begin
  { a primary without Y is a mistake }
  if (Part(64) = 0) or (Part(76) = 0) or (Part(88) = 0) then
    Exit;
  Transfer := kSkTransferLinear;
  { the gamma has 16 bits behind the point }
  Transfer.G := LongInt(Long(96)) * Single(1 / 65536);
  FHasSpace := TSkColorSpace.MakeForImage(Transfer, PrimariesToXYZD50(Part(60), Part(64), Part(72), Part(76), Part(84),
    Part(88), 0.31271, 0.32902), Space);
end;

function TBmpImageReader.ReadHeader: Boolean;
const
  kCalibrated = 0;
  kEmbedded = $4D424544;
var
  Kind: LongWord;
  Start, Size: Int64;
begin
  { all errors end it with False }
  Result := False;
  if not Has(4) then
    Exit;
  FHeaderSize := Long(0);
  { the pixels would be within the header }
  if (FPixelOffset <> 0) and (FPixelOffset < FHeaderOffset + FHeaderSize) then
    Exit;
  { the oldest kind has only sizes of 16 bits }
  if FHeaderSize = 12 then
    FIsOS21x := True
  { the version of OS/2 2.x, which may be cut off at many places }
  else if (FHeaderSize <> 40) and not HasMasksInHeader then
  begin
    if (FHeaderSize < 16) or (FHeaderSize > 64) or (FHeaderSize and 3 <> 0) and (FHeaderSize <> 42) and
      (FHeaderSize <> 46) then
      Exit;
    FIsOS22x := True;
  end;
  if not Has(FHeaderSize) then
    Exit;

  FCompression := TBmpCompression.kRGB;
  if FIsOS21x then
  { X and Y, planes, and bits for a pixel }
  begin
    FWidth := Word_(4);
    FHeight := Word_(6);
    FBitCount := Word_(10);
  end
  else
  begin
    FWidth := LongInt(Long(4));
    FHeight := LongInt(Long(8));
    { there is a mask below it }
    if FIsInIco then
      FHeight := FHeight div 2;
    { a height below 0 means that the first row comes first }
    if FHeight < 0 then
    begin
      { it has no positive number }
      if FHeight = Low(LongInt) then
        Exit;
      FIsTopDown := True;
      FHeight := -FHeight;
    end;
    FBitCount := Word_(14);
    if FHeaderSize >= 20 then
    begin
      Kind := Long(16);
      { one bit for a pixel, as in a fax: not known }
      if (Kind = 3) and (FBitCount = 1) then
        Exit;
      { how the pixels are packed }
      case Kind of
        0: FCompression := TBmpCompression.kRGB;
        1: FCompression := TBmpCompression.kRLE8;
        2: FCompression := TBmpCompression.kRLE4;
        3: FCompression := TBmpCompression.kBitFields;
        4:
          { only OS/2 has this one }
          if FBitCount = 24 then
          begin
            FCompression := TBmpCompression.kRLE24;
            FIsOS22x := True;
          end
          else
            Exit;
        6: FCompression := TBmpCompression.kAlphaBitFields;
      else
        Exit;
      end;
    end;
    { 0 for all that are possible }
    if FHeaderSize >= 36 then
      FColorsUsed := Long(32);
    { the later versions have the masks in the header }
    if HasMasksInHeader then
    begin
      FMasks[0] := Long(40);
      FMasks[1] := Long(44);
      FMasks[2] := Long(48);
    end;
    if HasAlphaMaskInHeader then
      FMasks[3] := Long(52);
    { and they say which colors are meant }
    if FHeaderSize >= 108 then
    begin
      Kind := Long(56);
      if Kind = kCalibrated then
        ReadCalibratedSpace
      { a color profile lies somewhere in the file }
      else if (Kind = kEmbedded) and (FHeaderSize >= 120) then
      begin
        { counted from the header }
        Start := FHeaderOffset + Long(112);
        Size := Long(116);
        if Start + Size > Length(FData) then
          Exit;
        FHasProfile := Profile.Read(Copy(FData, Start, Size));
        if not FHasProfile then
          Exit;
      end;
    end;
  end;
  if not IsHeaderValid then
    Exit;
  { one for each value that a pixel can have }
  if (FBitCount < 16) and ((FColorsUsed = 0) or (FColorsUsed > 1 shl FBitCount)) then
    FColorsUsed := 1 shl FBitCount;
  { these always have as many bits, whatever the header says }
  if FCompression = TBmpCompression.kRLE8 then
    FBitCount := 8
  else if FCompression = TBmpCompression.kRLE4 then
    FBitCount := 4;
  { the palette or the masks come next }
  Inc(FOffset, FHeaderSize);
  Result := True;
end;

function TBmpImageReader.IsHeaderValid: Boolean;
begin
  Result := False;
  { OS/2 does not know rows from the top, or icons }
  if (FWidth <= 0) or (FHeight = 0) or (FIsInIco or FIsTopDown) and (FIsOS21x or FIsOS22x) then
    Exit;
  { which numbers of bits there are }
  if not (FBitCount in [1, 4, 8, 24]) and (FIsOS21x or FIsOS22x or not (FBitCount in [0, 2, 16, 32])) then
    Exit;
  { and which go together with which packing }
  case FCompression of
    TBmpCompression.kRGB: Result := FBitCount <> 0;
    TBmpCompression.kRLE8: Result := (FBitCount <> 0) and (FBitCount <= 8);
    TBmpCompression.kRLE4: Result := (FBitCount <> 0) and (FBitCount <= 4);
    TBmpCompression.kBitFields, TBmpCompression.kAlphaBitFields:
      Result := not FIsOS21x and not FIsOS22x and (FBitCount in [16, 32]);
    TBmpCompression.kRLE24: Result := True;
  end;
  { larger ones could not be drawn anyway }
  Result := Result and (FWidth < 1 shl 16) and (FHeight < 1 shl 16);
end;

{ which bits of a pixel are its red, its green, its blue and its alpha }
function TBmpImageReader.ReadMasks: Boolean;
var
  I, J, Bits: LongInt;
  Rest: LongWord;
  HasAlpha: Boolean;
begin
  Result := False;
  { the usual ones: 5 bits each, or 8 }
  if not (FCompression in [TBmpCompression.kBitFields, TBmpCompression.kAlphaBitFields]) then
  begin
    Bits := 8;
    if FBitCount = 16 then
      Bits := 5;
    for I := 0 to 2 do
      FMasks[I] := (LongWord(1) shl Bits - 1) shl (Bits * (2 - I));
  end
  { three or four masks behind the header }
  else if not HasMasksInHeader then
  begin
    HasAlpha := FCompression = TBmpCompression.kAlphaBitFields;
    Bits := 12 + 4 * Ord(HasAlpha);
    if (FPixelOffset <> 0) and (FPixelOffset < FOffset + Bits) or not Has(Bits) then
      Exit;
    FMasks[0] := Long(0);
    FMasks[1] := Long(4);
    FMasks[2] := Long(8);
    if HasAlpha then
      FMasks[3] := Long(12);
    Inc(FOffset, Bits);
  end;
  { most programs do not say that there is alpha, and then what is there cannot be relied on. But in icons it is meant }
  if not HasAlphaMaskInHeader and (FCompression <> TBmpCompression.kAlphaBitFields) then
  begin
    FMasks[3] := 0;
    if FIsInIco and (FCompression <> TBmpCompression.kBitFields) and (FBitCount = 32) then
      FMasks[3] := $FF000000;
  end;
  for I := 0 to 3 do
  begin
    { only the bits that a pixel has }
    if FBitCount < 32 then
      FMasks[I] := FMasks[I] and (LongWord(1) shl FBitCount - 1);
    FShifts[I] := 0;
    FMaskBits[I] := 0;
    Rest := FMasks[I];
    if Rest = 0 then
      Continue;
    { two masks may not share a bit }
    for J := 0 to I - 1 do
      if Rest and FMasks[J] <> 0 then
        Exit;
    { where the mask begins }
    while Rest and 1 = 0 do
    begin
      Rest := Rest shr 1;
      Inc(FShifts[I]);
    end;
    { and how many bits it has }
    while Rest and 1 <> 0 do
    begin
      Rest := Rest shr 1;
      Inc(FMaskBits[I]);
    end;
    { there is a gap in it }
    if Rest <> 0 then
      Exit;
    { of more than 8 bits only the highest 8 are used }
    if FMaskBits[I] >= 8 then
    begin
      Inc(FShifts[I], FMaskBits[I] - 8);
      FMaskBits[I] := 0;
    end;
  end;
  { the header knows better where the pixels are }
  if FPixelOffset <> 0 then
    FOffset := FPixelOffset;
  Result := True;
end;

function TBmpImageReader.ReadColors: Boolean;
var
  Size, Count, I: LongInt;
begin
  { OS/2 has three bytes for a color, and others four }
  Size := 4 - Ord(FIsOS21x);
  Count := FColorsUsed;
  { the palette may be shorter than the header says }
  if (FPixelOffset <> 0) and (FPixelOffset < FOffset + Count * Size) then
    Count := (FPixelOffset - FOffset) div Size;
  if not Has(Count * Size) then
    Exit(False);
  SetLength(FColors, Count);
  for I := 0 to Count - 1 do
    { blue comes first }
    FColors[I] := $FF000000 or LongWord(Byte_(I * Size + 2)) shl 16 or LongWord(Byte_(I * Size + 1)) shl 8 or
      Byte_(I * Size);
  Inc(FOffset, Count * Size);
  if FPixelOffset <> 0 then
    FOffset := FPixelOffset;
  Result := True;
end;

function TBmpImageReader.Component(Pixel: LongWord; Index: LongInt): LongWord;
var
  Largest: LongWord;
begin
  Result := Byte((Pixel and FMasks[Index]) shr FShifts[Index]);
  { 8 bits need nothing more }
  if FMaskBits[Index] = 0 then
    Exit;
  Largest := LongWord(1) shl FMaskBits[Index] - 1;
  { stretched to 0 to 255, and rounded }
  Result := (2 * Result * 255 + Largest) div (2 * Largest);
end;

procedure TBmpImageReader.Put(Color: LongWord);
begin
  FBitmap.Pixmap.Addr32(FX, FY)^ := Color;
  Inc(FX);
end;

{ a color that the palette does not have is black }
procedure TBmpImageReader.PutIndex(Index: LongInt);
begin
  if Index < Length(FColors) then
    Put(FColors[Index])
  else
    Put($FF000000);
end;

{ would going on by so many rows leave the picture? }
function TBmpImageReader.IsPastEnd(Rows: LongInt): Boolean;
begin
  if FIsTopDown then
    Result := FY + Rows >= FHeight
  else
    Result := FY - Rows < 0;
end;

procedure TBmpImageReader.NextRow;
begin
  FX := 0;
  if FIsTopDown then
    Inc(FY)
  else
    Dec(FY);
end;

function TBmpImageReader.ReadPixels(const Bitmap: TSkBitmap): Boolean;
begin
  FBitmap := Bitmap;
  { with 16 bits and more a pixel has its color itself }
  if FBitCount >= 16 then
    Result := ReadMasks
  else
    Result := ReadColors;
  if not Result then
    Exit;
  { the first row in the file is the first or the last one }
  FX := 0;
  FY := 0;
  if not FIsTopDown then
    FY := FHeight - 1;
  if FCompression in [TBmpCompression.kRLE8, TBmpCompression.kRLE4, TBmpCompression.kRLE24] then
    Result := ReadRuns
  else
    Result := ReadRows;
  { below it in an icon is a mask that says what cannot be seen }
  if Result and FIsInIco and ((FBitCount < 16) or (FMasks[3] = 0) or not FSeenAlpha) then
  begin
    { once more from the beginning, with one bit for each pixel }
    FX := 0;
    FY := 0;
    if not FIsTopDown then
      FY := FHeight - 1;
    FBitCount := 1;
    FIsInAndMask := True;
    Result := ReadRows;
  end;
end;

function TBmpImageReader.ReadRows: Boolean;
begin
  { a row for each line of the picture }
  while not IsPastEnd(0) do
  begin
    if not ReadRow(FWidth, False) then
      Exit(False);
    NextRow;
  end;
  Result := True;
end;

{ Count pixels, each as it is }
function TBmpImageReader.ReadRow(Count: LongInt; IsInRun: Boolean): Boolean;
var
  EndX, Used, Padded, I, Bit, Index, Bytes: LongInt;
  Pixel, Alpha, A: LongWord;

  { the colors are kept multiplied by alpha }
  function Multiplied(Value: LongWord): LongWord;
  begin
    if Alpha = 255 then
      Exit(Value);
    { 257 times makes 255 to 65535, so a shift can divide }
    Result := (Value * A + 257 * 128) shr 16;
  end;

begin
  Result := False;
  EndX := FX + Count;
  { it would go over the end }
  if EndX > FWidth then
    Exit;
  Used := (Count * FBitCount + 7) div 8;
  { they end at a multiple of 4 bytes, or of 2 }
  if IsInRun then
    Padded := (Used + 1) and not 1
  else
    Padded := (Used + 3) and not 3;
  if not Has(Padded) then
    Exit;
  { several pixels in a byte, from the highest bit on }
  if FBitCount < 16 then
    for I := 0 to Used - 1 do
    begin
      Bit := 8 - FBitCount;
      while (Bit >= 0) and (FX < EndX) do
      begin
        Index := Byte_(I) shr Bit and (1 shl FBitCount - 1);
        { in the mask, 1 means that nothing is seen there }
        if not FIsInAndMask then
          PutIndex(Index)
        else if Index <> 0 then
          Put(0)
        { the pixel stays as it was }
        else
          Inc(FX);
        Dec(Bit, FBitCount);
      end;
    end
  else
  begin
    Bytes := FBitCount div 8;
    I := 0;
    while FX < EndX do
    begin
      { two, three or four bytes }
      case Bytes of
        2: Pixel := Word_(I);
        3: Pixel := Word_(I) or Byte_(I + 2) shl 16;
      else
        Pixel := Long(I);
      end;
      Inc(I, Bytes);
      Alpha := 255;
      if FMasks[3] <> 0 then
        Alpha := Component(Pixel, 3);
      { many programs write 0 for alpha and mean nothing by it }
      if not FSeenAlpha and (Alpha = 0) then
      begin
        FSeenNoAlpha := True;
        Alpha := 255;
      end
      else
      begin
        FSeenAlpha := True;
        if FSeenNoAlpha then
        begin
          { there is alpha, then: all until now could not be seen }
          FBitmap.Pixmap.Erase(0);
          FSeenNoAlpha := False;
        end;
      end;
      A := Alpha * 257;
      Put(Alpha shl 24 or Multiplied(Component(Pixel, 0)) shl 16 or Multiplied(Component(Pixel, 1)) shl 8 or
        Multiplied(Component(Pixel, 2)));
    end;
  end;
  Inc(FOffset, Padded);
  Result := True;
end;

{ a packed picture: pairs of a count and a color, or 0 and an instruction }
function TBmpImageReader.ReadRuns: Boolean;
var
  Count, Code, EndX, Right, Down: LongInt;
  Color: LongWord;
  IsSecond: Boolean;
begin
  Result := False;
  { the end without a mark is a mistake }
  while Has(2) do
  begin
    Count := Byte_(0);
    Code := Byte_(1);
    { there may only be the end behind the last row }
    if ((Count > 0) or (Code <> 1)) and IsPastEnd(0) then
      Exit;
    { so many pixels of the same color }
    if Count > 0 then
    begin
      { the rest of a run that is too long is ignored }
      EndX := Min(FX + Count, FWidth);
      if FCompression = TBmpCompression.kRLE24 then
      begin
        if not Has(4) then
          Exit;
        Color := $FF000000 or LongWord(Byte_(3)) shl 16 or LongWord(Byte_(2)) shl 8 or LongWord(Code);
        while FX < EndX do
          Put(Color);
        Inc(FOffset, 4);
        Continue;
      end;
      IsSecond := False;
      while FX < EndX do
      begin
        { two of them that take turns }
        if FCompression = TBmpCompression.kRLE8 then
          PutIndex(Code)
        else if IsSecond then
          PutIndex(Code and 15)
        else
          PutIndex(Code shr 4);
        IsSecond := not IsSecond;
      end;
      Inc(FOffset, 2);
      Continue;
    end;
    case Code of
      { the end of the row }
      0:
        begin
          NextRow;
          Inc(FOffset, 2);
        end;
      { the end of all }
      1: Exit(True);
      { some are left out }
      2:
        begin
          if not Has(4) then
            Exit;
          Right := Byte_(2);
          Down := Byte_(3);
          { outside of the picture }
          if (FX + Right > FWidth) or IsPastEnd(Down) then
            Exit;
          Inc(FX, Right);
          if FIsTopDown then
            Inc(FY, Down)
          else
            Dec(FY, Down);
          Inc(FOffset, 4);
        end;
    { so many pixels as they are }
    else
      Inc(FOffset, 2);
      if not ReadRow(Code, True) then
        Exit;
    end;
  end;
end;

end.
