{ blink.bmp_image_reader - reads BMP pictures, also those that are in icons. After Chromium 150's
  third_party/blink/renderer/platform/image-decoders/bmp/bmp_image_reader.*. Copyright (c) 2008, 2009, Google Inc.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - All of a file is there from the beginning.
  - Colours are left as they are; Space and Profile say what they stand for. }
unit blink.bmp_image_reader;

{$mode delphi}{$H+}{$Q-}{$R-}{$scopedenums on}

interface

uses SysUtils, skia.pixmap, skia.color_space, skia.icc;

type
  { rows with runs of the same colour, or one colour after the other }
  TBmpCompression = (kRGB, kRLE8, kRLE4, kBitFields, kAlphaBitFields, kRLE24);

  TBmpImageReader = class
  private
    FData: TBytes;
    FOffset, FHeaderOffset, FPixelOffset: Int64;
    FIsInIco: Boolean;
    FHeaderSize, FColorsUsed: LongWord;
    FWidth, FHeight, FBitCount: LongInt;
    FCompression: TBmpCompression;
    { of OS/2, whose headers are shorter }
    FIsOS21x, FIsOS22x: Boolean;
    FIsTopDown: Boolean;
    FMasks: array[0..3] of LongWord;
    FShifts, FMaskBits: array[0..3] of LongInt;
    FColors: array of LongWord;
    FHasSpace, FHasProfile: Boolean;
    FBitmap: TSkBitmap;
    { where the next pixel goes }
    FX, FY: LongInt;
    { while there are only pixels that cannot be seen they are taken for those that can }
    FSeenAlpha, FSeenNoAlpha: Boolean;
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

function TBmpImageReader.Has(Count: Int64): Boolean;
begin
  Result := Length(FData) - FOffset >= Count;
end;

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

  function Part(Offset: LongInt): Single;
  begin
    Result := Long(Offset) * Single(1 / (1 shl 30));
  end;

begin
  if (Part(64) = 0) or (Part(76) = 0) or (Part(88) = 0) then
    Exit;
  Transfer := kSkTransferLinear;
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
  Result := False;
  if not Has(4) then
    Exit;
  FHeaderSize := Long(0);
  if (FPixelOffset <> 0) and (FPixelOffset < FHeaderOffset + FHeaderSize) then
    Exit;
  if FHeaderSize = 12 then
    FIsOS21x := True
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
    if FHeight < 0 then
    begin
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
      case Kind of
        0: FCompression := TBmpCompression.kRGB;
        1: FCompression := TBmpCompression.kRLE8;
        2: FCompression := TBmpCompression.kRLE4;
        3: FCompression := TBmpCompression.kBitFields;
        4:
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
    if FHeaderSize >= 36 then
      FColorsUsed := Long(32);
    if HasMasksInHeader then
    begin
      FMasks[0] := Long(40);
      FMasks[1] := Long(44);
      FMasks[2] := Long(48);
    end;
    if HasAlphaMaskInHeader then
      FMasks[3] := Long(52);
    if FHeaderSize >= 108 then
    begin
      Kind := Long(56);
      if Kind = kCalibrated then
        ReadCalibratedSpace
      else if (Kind = kEmbedded) and (FHeaderSize >= 120) then
      begin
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
  if (FBitCount < 16) and ((FColorsUsed = 0) or (FColorsUsed > 1 shl FBitCount)) then
    FColorsUsed := 1 shl FBitCount;
  if FCompression = TBmpCompression.kRLE8 then
    FBitCount := 8
  else if FCompression = TBmpCompression.kRLE4 then
    FBitCount := 4;
  Inc(FOffset, FHeaderSize);
  Result := True;
end;

function TBmpImageReader.IsHeaderValid: Boolean;
begin
  Result := False;
  if (FWidth <= 0) or (FHeight = 0) or (FIsInIco or FIsTopDown) and (FIsOS21x or FIsOS22x) then
    Exit;
  if not (FBitCount in [1, 4, 8, 24]) and (FIsOS21x or FIsOS22x or not (FBitCount in [0, 2, 16, 32])) then
    Exit;
  case FCompression of
    TBmpCompression.kRGB: Result := FBitCount <> 0;
    TBmpCompression.kRLE8: Result := (FBitCount <> 0) and (FBitCount <= 8);
    TBmpCompression.kRLE4: Result := (FBitCount <> 0) and (FBitCount <= 4);
    TBmpCompression.kBitFields, TBmpCompression.kAlphaBitFields:
      Result := not FIsOS21x and not FIsOS22x and (FBitCount in [16, 32]);
    TBmpCompression.kRLE24: Result := True;
  end;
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
  if not (FCompression in [TBmpCompression.kBitFields, TBmpCompression.kAlphaBitFields]) then
  begin
    Bits := 8;
    if FBitCount = 16 then
      Bits := 5;
    for I := 0 to 2 do
      FMasks[I] := (LongWord(1) shl Bits - 1) shl (Bits * (2 - I));
  end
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
    if FBitCount < 32 then
      FMasks[I] := FMasks[I] and (LongWord(1) shl FBitCount - 1);
    FShifts[I] := 0;
    FMaskBits[I] := 0;
    Rest := FMasks[I];
    if Rest = 0 then
      Continue;
    for J := 0 to I - 1 do
      if Rest and FMasks[J] <> 0 then
        Exit;
    while Rest and 1 = 0 do
    begin
      Rest := Rest shr 1;
      Inc(FShifts[I]);
    end;
    while Rest and 1 <> 0 do
    begin
      Rest := Rest shr 1;
      Inc(FMaskBits[I]);
    end;
    { there is a gap in it }
    if Rest <> 0 then
      Exit;
    if FMaskBits[I] >= 8 then
    begin
      Inc(FShifts[I], FMaskBits[I] - 8);
      FMaskBits[I] := 0;
    end;
  end;
  if FPixelOffset <> 0 then
    FOffset := FPixelOffset;
  Result := True;
end;

function TBmpImageReader.ReadColors: Boolean;
var
  Size, Count, I: LongInt;
begin
  Size := 4 - Ord(FIsOS21x);
  Count := FColorsUsed;
  if (FPixelOffset <> 0) and (FPixelOffset < FOffset + Count * Size) then
    Count := (FPixelOffset - FOffset) div Size;
  if not Has(Count * Size) then
    Exit(False);
  SetLength(FColors, Count);
  for I := 0 to Count - 1 do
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
  if FMaskBits[Index] = 0 then
    Exit;
  Largest := LongWord(1) shl FMaskBits[Index] - 1;
  Result := (2 * Result * 255 + Largest) div (2 * Largest);
end;

procedure TBmpImageReader.Put(Color: LongWord);
begin
  FBitmap.Pixmap.Addr32(FX, FY)^ := Color;
  Inc(FX);
end;

procedure TBmpImageReader.PutIndex(Index: LongInt);
begin
  if Index < Length(FColors) then
    Put(FColors[Index])
  else
    Put($FF000000);
end;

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
  if FBitCount >= 16 then
    Result := ReadMasks
  else
    Result := ReadColors;
  if not Result then
    Exit;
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

  function Multiplied(Value: LongWord): LongWord;
  begin
    if Alpha = 255 then
      Exit(Value);
    Result := (Value * A + 257 * 128) shr 16;
  end;

begin
  Result := False;
  EndX := FX + Count;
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
  if FBitCount < 16 then
    for I := 0 to Used - 1 do
    begin
      Bit := 8 - FBitCount;
      while (Bit >= 0) and (FX < EndX) do
      begin
        Index := Byte_(I) shr Bit and (1 shl FBitCount - 1);
        if not FIsInAndMask then
          PutIndex(Index)
        else if Index <> 0 then
          Put(0)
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

function TBmpImageReader.ReadRuns: Boolean;
var
  Count, Code, EndX, Right, Down: LongInt;
  Color: LongWord;
  IsSecond: Boolean;
begin
  Result := False;
  while Has(2) do
  begin
    Count := Byte_(0);
    Code := Byte_(1);
    if ((Count > 0) or (Code <> 1)) and IsPastEnd(0) then
      Exit;
    if Count > 0 then
    begin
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
          if (FX + Right > FWidth) or IsPastEnd(Down) then
            Exit;
          Inc(FX, Right);
          if FIsTopDown then
            Inc(FY, Down)
          else
            Dec(FY, Down);
          Inc(FOffset, 4);
        end;
    else
      Inc(FOffset, 2);
      if not ReadRow(Code, True) then
        Exit;
    end;
  end;
end;

end.
