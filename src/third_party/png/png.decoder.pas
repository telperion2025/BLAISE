{ png.decoder - reads PNG pictures. After the crate png 0.18 that is in Chromium 150's
  third_party/rust/chromium_crates_io/vendor/png-v0_18 (decoder/stream.rs, decoder/mod.rs, decoder/transform.rs,
  filter/mod.rs, adam7.rs), and what Skia does with its rows (src/codec/SkPngRustCodec.cpp, SkPngCodecBase.cpp,
  SkSwizzler.cpp). Copyright 2015 nwin, and 2015-2024 The Chromium Authors and Google LLC. Pascal version copyright (c)
  2026 Andrew Christison. Under the MIT licence, see licences/png.txt, and BSD, see licences/skia.txt.

  What is different here:
  - All of a file is there from the beginning.
  - The pictures of one that moves are read one after the other, as they are in the file. Whoever reads them puts them
    together (blink.image_decoder).
  - Colours are left as they are; ColorSpace and Profile say what they stand for.
    cICP is not read. }
unit png.decoder;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

uses SysUtils, skia.color_space;

type
  TPngColorType = (kPngGray, kPngRgb, kPngIndexed, kPngGrayAlpha, kPngRgba);

  { what becomes of a picture when the next one of a moving PNG comes }
  TPngDisposal = (kPngKeep, kPngClear, kPngRestore);

  TPngDecoder = class
  private
    FData: TBytes;
    { of the next chunk }
    FOffset: SizeInt;
    FWidth, FHeight, FBitDepth: LongInt;
    FColorType: TPngColorType;
    FIsInterlaced: Boolean;
    FPalette, FTransparent, FExif, FProfile: TBytes;
    FHasHeader, FHasPalette, FHasTransparent, FHasExif, FHasImageData: Boolean;
    FIsAnimated, FHasFrameControl: Boolean;
    FNextSequence: LongWord;
    FHasGamma, FHasPrimaries, FIsSRGB: Boolean;
    FGamma: Single;
    { white, red, green and blue, each x and y }
    FPrimaries: array[0..7] of Single;
    FIsPremultiplied: Boolean;
    FFrameLeft, FFrameTop, FFrameWidth, FFrameHeight: LongInt;
    { of the picture that is read: how long it is shown, in milliseconds, what becomes of it afterwards, and whether it
      is put over what is there instead of taking its place }
    FDuration: LongInt;
    FDisposal: TPngDisposal;
    FIsOver: Boolean;
    FPlays: LongInt;
    FTable: array[Byte] of LongWord;
    function Long(Offset: SizeInt): LongWord;
    function ReadHeader(Offset: SizeInt): Boolean;
    function ReadTransparent(const Bytes: TBytes): Boolean;
    function ReadAnimation(Offset: SizeInt): Boolean;
    function ReadFrameControl(Offset: SizeInt): Boolean;
    function ReadChunk(const Kind: AnsiString; Offset: SizeInt; Size: LongWord): Boolean;
    function ReadUntil(const Kind: AnsiString): Boolean;
    function JoinData(const Kind: AnsiString; out Joined: TBytes): Boolean;
    procedure SkipData;
    function Packed_(R, G, B, A: LongWord): LongWord; inline;
    procedure ReadProfile(Offset: SizeInt; Size: LongWord);
    procedure MakeTable;
    procedure ExpandRow(Row: PByte; Count: LongInt; Dst: PLongWord; Step: LongInt);
    function BitsPerPixel: LongInt;
  public
    constructor Create(const Data: TBytes);
    { all that comes before the pixels. False if it cannot be shown }
    function ReadInfo: Boolean;
    { False if it is sRGB, or nothing is known }
    function ColorSpace(out Space: TSkColorSpace): Boolean;
    { Pixels are all 0, and Stride pixels from one line to the next. They get blue, green, red and alpha, multiplied by
      alpha if so asked. False if some of the picture is not there, or broken: then only what comes before that is
      drawn }
    function ReadPixels(Pixels: PLongWord; Stride: SizeInt; IsPremultiplied: Boolean): Boolean;
    { of a moving one: the first of its pictures, which need not be the one that is shown where nothing can move. False
      if there is none }
    function FirstPicture: Boolean;
    { goes to the next one, whether the last one was read or not. False if there is none }
    function NextPicture: Boolean;
    property IsAnimated: Boolean read FIsAnimated;
    { of the picture that is read }
    property FrameLeft: LongInt read FFrameLeft;
    property FrameTop: LongInt read FFrameTop;
    property FrameWidth: LongInt read FFrameWidth;
    property FrameHeight: LongInt read FFrameHeight;
    property Duration: LongInt read FDuration;
    property Disposal: TPngDisposal read FDisposal;
    property IsOver: Boolean read FIsOver;
    { how often all of it is shown. 0: for ever }
    property Plays: LongInt read FPlays;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    { how the picture was held: a TIFF header and what comes after it }
    property Exif: TBytes read FExif;
    { a colour profile, or nil. It counts more than ColorSpace }
    property Profile: TBytes read FProfile;
    property ColorType: TPngColorType read FColorType;
  end;

implementation

uses skia.skcms, zlib.zutil, zlib.inflate;

{ no side may be longer, and how many numbers a pixel has }
const
  kLargestSide = 1000000;
  kChannels: array[TPngColorType] of LongInt = (1, 3, 1, 2, 4);

constructor TPngDecoder.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
end;

{ a number of 4 bytes, the highest first }
function TPngDecoder.Long(Offset: SizeInt): LongWord;
begin
  Result := LongWord(FData[Offset]) shl 24 or LongWord(FData[Offset + 1]) shl 16 or
    LongWord(FData[Offset + 2]) shl 8 or FData[Offset + 3];
end;

{ how many bits a pixel has }
function TPngDecoder.BitsPerPixel: LongInt;
begin
  Result := FBitDepth * kChannels[FColorType];
end;

{ Raw gets what was packed in Data, and Result is how much that is }
function Unpack(const Data: TBytes; var Raw: TBytes): SizeInt;
var
  Stream: z_stream;
begin
  Result := 0;
  if (Data = nil) or (Raw = nil) then
    Exit;
  FillChar(Stream, SizeOf(Stream), 0);
  { zlib does the work }
  if inflateInit(@Stream) <> Z_OK then
    Exit;
  Stream.next_in := @Data[0];
  Stream.avail_in := Length(Data);
  Stream.next_out := @Raw[0];
  Stream.avail_out := Length(Raw);
  { errors are seen by there being too little }
  inflate(@Stream, Z_SYNC_FLUSH);
  Result := Length(Raw) - Stream.avail_out;
  inflateEnd(@Stream);
end;

{ ---- what comes before the pixels -------------------------------------------------- }

{ the header: size, bits, kind of colours, and three ways that things are done }
function TPngDecoder.ReadHeader(Offset: SizeInt): Boolean;
var
  W, H: LongWord;
begin
  Result := False;
  W := Long(Offset);
  H := Long(Offset + 4);
  FBitDepth := FData[Offset + 8];
  if (W = 0) or (H = 0) or (W > kLargestSide) or (H > kLargestSide) or not (FBitDepth in [1, 2, 4, 8, 16]) then
    Exit;
  FWidth := W;
  FHeight := H;
  { the kind of colours. The other numbers mean nothing }
  case FData[Offset + 9] of
    0: FColorType := kPngGray;
    2: FColorType := kPngRgb;
    3: FColorType := kPngIndexed;
    4: FColorType := kPngGrayAlpha;
    6: FColorType := kPngRgba;
  else
    Exit;
  end;
  { fewer than 8 bits only for one number a pixel, and no palette with 16 }
  if (FBitDepth < 8) and not (FColorType in [kPngGray, kPngIndexed]) or
    (FBitDepth = 16) and (FColorType = kPngIndexed) then
    Exit;
  { ways of packing, of filtering and of interlacing }
  if (FData[Offset + 10] <> 0) or (FData[Offset + 11] <> 0) or (FData[Offset + 12] > 1) then
    Exit;
  FIsInterlaced := FData[Offset + 12] = 1;
  { the first picture is as large as all of it, if nothing else is said }
  FFrameWidth := FWidth;
  FFrameHeight := FHeight;
  FHasHeader := True;
  Result := True;
end;

{ which colour is transparent, or how transparent each colour of the palette is }
function TPngDecoder.ReadTransparent(const Bytes: TBytes): Boolean;
begin
  Result := False;
  if FHasTransparent then
    Exit;
  { one number, three, or one for each colour. With alpha of its own it may have none }
  case FColorType of
    kPngGray: if Length(Bytes) < 2 then Exit;
    kPngRgb: if Length(Bytes) < 6 then Exit;
    kPngIndexed: if not FHasPalette or FHasImageData then Exit;
  else
    Exit;
  end;
  FTransparent := Bytes;
  FHasTransparent := True;
  Result := True;
end;

function TPngDecoder.ReadAnimation(Offset: SizeInt): Boolean;
var
  Frames: LongWord;
begin
  { how many pictures it has, and how often it is repeated }
  Result := not FHasImageData and not FIsAnimated;
  Frames := Long(Offset);
  if Result and (Frames > 0) and (Frames <= $7FFFFFFF) and (Long(Offset + 4) <= $7FFFFFFF) then
  begin
    FIsAnimated := True;
    FPlays := Long(Offset + 4);
  end;
end;

function TPngDecoder.ReadFrameControl(Offset: SizeInt): Boolean;
var
  W, H, X, Y: LongWord;
begin
  Result := False;
  { the pieces of an animation are counted }
  if Long(Offset) <> FNextSequence then
    Exit;
  Inc(FNextSequence);
  W := Long(Offset + 4);
  H := Long(Offset + 8);
  X := Long(Offset + 12);
  Y := Long(Offset + 16);
  { what becomes of it afterwards, and is it drawn over what is there? }
  if (FData[Offset + 24] > 2) or (FData[Offset + 25] > 1) then
    Exit;
  { it must lie within the whole picture }
  if (W = 0) or (H = 0) or (Int64(X) + W > FWidth) or (Int64(Y) + H > FHeight) then
    Exit;
  { the first one must be as large as all of it, if it is also the ordinary picture }
  if not FHasImageData and ((X <> 0) or (Y <> 0) or (W <> FWidth) or (H <> FHeight)) then
    Exit;
  FFrameLeft := X;
  FFrameTop := Y;
  FFrameWidth := W;
  FFrameHeight := H;
  { a part of a second, both numbers of it with 16 bits. 0 below stands for 100 }
  W := FData[Offset + 20] shl 8 or FData[Offset + 21];
  H := FData[Offset + 22] shl 8 or FData[Offset + 23];
  if H = 0 then
    H := 100;
  FDuration := Int64(W) * 1000 div H;
  FDisposal := TPngDisposal(FData[Offset + 24]);
  FIsOver := FData[Offset + 25] = 1;
  FHasFrameControl := True;
  Result := True;
end;

{ a name, a byte that says how it is packed, and the profile }
procedure TPngDecoder.ReadProfile(Offset: SizeInt; Size: LongWord);
var
  At, Count: SizeInt;
  Raw: TBytes;
begin
  { the name ends with a zero }
  At := Offset;
  while (At < Offset + Size) and (FData[At] <> 0) do
    Inc(At);
  if (At = Offset) or (At - Offset > 79) or (At + 2 >= Offset + Size) or (FData[At + 1] <> 0) then
    Exit;
  { first only the header of the profile }
  Raw := nil;
  SetLength(Raw, 128);
  { it begins with how long it is }
  if Unpack(Copy(FData, At + 2, Offset + Size - At - 2), Raw) < 128 then
    Exit;
  { the length is reasonable }
  Count := SizeInt(Raw[0]) shl 24 or Raw[1] shl 16 or Raw[2] shl 8 or Raw[3];
  if (Count < 128) or (Count > 64 * 1024 * 1024) then
    Exit;
  SetLength(Raw, Count);
  if Unpack(Copy(FData, At + 2, Offset + Size - At - 2), Raw) = Count then
    FProfile := Raw;
end;

{ False if there is an error in it }
function TPngDecoder.ReadChunk(const Kind: AnsiString; Offset: SizeInt; Size: LongWord): Boolean;
var
  I: LongInt;
begin
  { what cannot be of use is passed over }
  Result := True;
  { the header, once }
  if Kind = 'IHDR' then
    Result := not FHasHeader and (Size = 13) and ReadHeader(Offset)
  { the palette, with up to 256 colours }
  else if Kind = 'PLTE' then
  begin
    Result := not FHasPalette and (Size >= 3) and (Size <= 768);
    FPalette := Copy(FData, Offset, Size);
    FHasPalette := True;
  end
  { the end }
  else if Kind = 'IEND' then
    Result := Size = 0
  { transparency, and the two pieces for animations }
  else if Kind = 'tRNS' then
    Result := (Size >= 1) and (Size <= 256) and ReadTransparent(Copy(FData, Offset, Size))
  else if Kind = 'acTL' then
    Result := (Size = 8) and ReadAnimation(Offset)
  else if Kind = 'fcTL' then
    Result := (Size = 26) and ReadFrameControl(Offset)
  { what the colours stand for. After the pixels this comes too late }
  else if (Kind = 'gAMA') and (Size = 4) and not FHasImageData and not FHasGamma then
  begin
    { multiplied, as dividing by 100000 would not give quite the same }
    FGamma := Single(Long(Offset)) * Single(0.00001);
    FHasGamma := True;
  end
  { the four colours that all others are mixed of }
  else if (Kind = 'cHRM') and (Size = 32) and not FHasImageData and not FHasPrimaries then
  begin
    for I := 0 to High(FPrimaries) do
      FPrimaries[I] := Single(Long(Offset + I * 4)) * Single(0.00001);
    FHasPrimaries := True;
  end
  { the usual colours, whatever else is said }
  else if (Kind = 'sRGB') and (Size = 1) and not FHasImageData then
    FIsSRGB := FIsSRGB or (FData[Offset] <= 3)
  else if (Kind = 'iCCP') and not FHasImageData and (FProfile = nil) then
    ReadProfile(Offset, Size)
  { how the camera was held }
  else if (Kind = 'eXIf') and not FHasExif then
  begin
    FExif := Copy(FData, Offset, Size);
    FHasExif := True;
  end;
end;

{ Kinds that begin with a capital letter have to be understood }
function IsCritical(const Kind: AnsiString): Boolean;
begin
  { the fifth bit tells small letters from capitals }
  Result := Ord(Kind[1]) and $20 = 0;
end;

{ reads chunks, and stops before one of Kind. False if there is none, or an error before it }
function TPngDecoder.ReadUntil(const Kind: AnsiString): Boolean;
var
  Size: LongWord;
  Name: AnsiString;
  IsIntact: Boolean;
begin
  Result := False;
  while FOffset + 8 <= Length(FData) do
  begin
    { each has a length, a name, its data, and a sum to check it }
    Size := Long(FOffset);
    SetString(Name, PAnsiChar(@FData[FOffset + 4]), 4);
    { the header must come first }
    if not FHasHeader and (Name <> 'IHDR') then
      Exit;
    if Name = Kind then
      Exit(True);
    { it breaks off }
    if FOffset + 12 + Int64(Size) > Length(FData) then
      Exit;
    { the pixels are left for later }
    if (Name <> 'IDAT') and (Name <> 'fdAT') then
    begin
      { an unknown piece that would be needed }
      if IsCritical(Name) and (Name <> 'IHDR') and (Name <> 'PLTE') and (Name <> 'IEND') then
        Exit;
      { a wrong sum matters only for pieces that are needed }
      IsIntact := crc32(0, @FData[FOffset + 4], Size + 4) = Long(FOffset + 8 + Size);
      if not (IsIntact and ReadChunk(Name, FOffset + 8, Size)) and
        (IsCritical(Name) or IsIntact and (Name = 'fcTL')) then
        Exit;
    end;
    FOffset := FOffset + 12 + Size;
    if Name = 'IEND' then
      Exit;
  end;
end;

function TPngDecoder.ReadInfo: Boolean;
const
  kSignature: array[0..7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);
begin
  { the eight bytes at the front of each PNG file }
  Result := (Length(FData) >= 8) and CompareMem(@FData[0], @kSignature[0], 8);
  FOffset := 8;
  Result := Result and ReadUntil('IDAT');
end;

function TPngDecoder.ColorSpace(out Space: TSkColorSpace): Boolean;
var
  I: LongInt;
  Transfer: TSkTransferFunction;
  Gamut: TSkMatrix3x3;
begin
  { without other knowledge it is sRGB }
  Space := TSkColorSpace.SRGB;
  Result := False;
  if FIsSRGB or not FHasGamma or (FGamma <= 0) then
    Exit;
  Gamut := kSkGamutSRGB;
  { the colours it is mixed of. Numbers above 1 make no sense }
  if FHasPrimaries then
  begin
    for I := 0 to High(FPrimaries) do
      if FPrimaries[I] > 1 then
        Exit;
    if FPrimaries[1] = 0 then
      Exit;
    Gamut := PrimariesToXYZD50(FPrimaries[2], FPrimaries[3], FPrimaries[4], FPrimaries[5], FPrimaries[6],
      FPrimaries[7], FPrimaries[0], FPrimaries[1]);
  end
  { nearly the usual gamma, and nothing else: it is sRGB }
  else if Abs(FGamma * Single(2.2) - 1) < Single(0.05) then
    Exit;
  Transfer := kSkTransferLinear;
  Transfer.G := 1 / FGamma;
  Result := TSkColorSpace.MakeForImage(Transfer, Gamut, Space) and not Space.IsNearly(TSkColorSpace.SRGB);
end;

{ ---- the pixels -------------------------------------------------------------------- }

{ what is in the chunks of Kind that follow one another. False if there is an error in one: then only what comes before
  it }
function TPngDecoder.JoinData(const Kind: AnsiString; out Joined: TBytes): Boolean;
var
  Size, Before: LongWord;
  Count, Total: SizeInt;
  Name: AnsiString;
begin
  Result := False;
  FHasImageData := True;
  Joined := nil;
  Total := 0;
  { there cannot be more than what is left }
  SetLength(Joined, Length(FData) - FOffset);
  Before := 0;
  { in an animation a number stands before the data }
  if Kind = 'fdAT' then
    Before := 4;
  while FOffset + 8 <= Length(FData) do
  begin
    Size := Long(FOffset);
    SetString(Name, PAnsiChar(@FData[FOffset + 4]), 4);
    { the last of them was read }
    if Name <> Kind then
    begin
      Result := True;
      Break;
    end;
    if Size < Before then
      Break;
    { the last piece may break off }
    Count := Length(FData) - FOffset - 8;
    if Count > Size then
      Count := Size;
    if Count > Before then
    begin
      Move(FData[FOffset + 8 + Before], Joined[Total], Count - Before);
      Inc(Total, Count - Before);
    end;
    { what was read stays, even if the sum is wrong }
    if (FOffset + 12 + Int64(Size) > Length(FData)) or
      (crc32(0, @FData[FOffset + 4], Size + 4) <> Long(FOffset + 8 + Size)) then
      Break;
    { the numbers must go up without a gap }
    if Before > 0 then
    begin
      if Long(FOffset + 8) <> FNextSequence then
        Break;
      Inc(FNextSequence);
    end;
    FOffset := FOffset + 12 + Size;
  end;
  SetLength(Joined, Total);
end;

{ C * A / 255, rounded }
{ passes over the pixels that come next }
procedure TPngDecoder.SkipData;
var
  Name: AnsiString;
begin
  FHasImageData := True;
  while FOffset + 8 <= Length(FData) do
  begin
    SetString(Name, PAnsiChar(@FData[FOffset + 4]), 4);
    if (Name <> 'IDAT') and (Name <> 'fdAT') then
      Exit;
    { these are counted together with those that say where a picture is }
    if Name = 'fdAT' then
      Inc(FNextSequence);
    FOffset := FOffset + 12 + Long(FOffset);
  end;
end;

function TPngDecoder.FirstPicture: Boolean;
begin
  Result := FIsAnimated and (FHasFrameControl or NextPicture);
end;

function TPngDecoder.NextPicture: Boolean;
begin
  SkipData;
  FHasFrameControl := False;
  Result := ReadUntil('fdAT') and FHasFrameControl;
end;

function Premultiplied(C, A: LongWord): LongWord; inline;
begin
  C := C * A + 128;
  Result := (C + C shr 8) shr 8;
end;

{ the colour as the caller wants it }
function TPngDecoder.Packed_(R, G, B, A: LongWord): LongWord; inline;
begin
  if FIsPremultiplied and (A <> 255) then
  begin
    R := Premultiplied(R, A);
    G := Premultiplied(G, A);
    B := Premultiplied(B, A);
  end;
  Result := A shl 24 or R shl 16 or G shl 8 or B;
end;

{ all colours that a pixel with few bits can have }
procedure TPngDecoder.MakeTable;
var
  I, Count, Scale: LongInt;
  A: LongWord;
begin
  Count := 1 shl FBitDepth;
  { greys, from black to white }
  if FColorType = kPngGray then
  begin
    Scale := 255 div (Count - 1);
    for I := 0 to Count - 1 do
      FTable[I] := Packed_(I * Scale, I * Scale, I * Scale, 255);
    { the first byte counts only with 16 bits }
    if FHasTransparent and (FTransparent[1] < Count) then
      FTable[FTransparent[1]] := 0;
    Exit;
  end;
  for I := 0 to 255 do
    { the palette, with its transparency }
    if I < Length(FPalette) div 3 then
    begin
      A := 255;
      if I < Length(FTransparent) then
        A := FTransparent[I];
      FTable[I] := Packed_(FPalette[I * 3], FPalette[I * 3 + 1], FPalette[I * 3 + 2], A);
    end
    else
      { more than there are }
      FTable[I] := FTable[I - 1];
end;

{ the pixels of Row go to every Step-th one from Dst }
procedure TPngDecoder.ExpandRow(Row: PByte; Count: LongInt; Dst: PLongWord; Step: LongInt);
var
  I, Shift, Mask, Size: LongInt;
begin
  { from one sample to the next; of two bytes only the first is used }
  Size := FBitDepth div 8;
  { up to 8 bits: the table has the colour }
  if (FColorType in [kPngGray, kPngIndexed]) and (FBitDepth <= 8) then
  begin
    Mask := 1 shl FBitDepth - 1;
    Shift := 8;
    for I := 0 to Count - 1 do
    begin
      { the highest bits are the leftmost pixel }
      Dec(Shift, FBitDepth);
      Dst^ := FTable[(Row^ shr Shift) and Mask];
      Inc(Dst, Step);
      if Shift = 0 then
      begin
        Shift := 8;
        Inc(Row);
      end;
    end;
    Exit;
  end;
  { more bits, or more numbers for each pixel }
  for I := 0 to Count - 1 do
  begin
    { one colour can be transparent, if the picture has no alpha }
    case FColorType of
      kPngGray:
        if FHasTransparent and (Row[0] = FTransparent[0]) and (Row[1] = FTransparent[1]) then
          Dst^ := 0
        else
          Dst^ := Packed_(Row[0], Row[0], Row[0], 255);
      kPngGrayAlpha:
        Dst^ := Packed_(Row[0], Row[0], Row[0], Row[Size]);
      kPngRgb:
        if FHasTransparent and ((Size = 1) and (Row[0] = FTransparent[1]) and (Row[1] = FTransparent[3]) and
          (Row[2] = FTransparent[5]) or (Size = 2) and CompareMem(Row, @FTransparent[0], 6)) then
          Dst^ := 0
        else
          Dst^ := Packed_(Row[0], Row[Size], Row[2 * Size], 255);
    else
      Dst^ := Packed_(Row[0], Row[Size], Row[2 * Size], Row[3 * Size]);
    end;
    Inc(Dst, Step);
    Inc(Row, Size * kChannels[FColorType]);
  end;
end;

{ the one of three neighbours that is nearest to A + B - C }
function Paeth(A, B, C: LongInt): Byte; inline;
var
  PA, PB, PC: LongInt;
begin
  PA := Abs(B - C);
  PB := Abs(A - C);
  PC := Abs(A + B - 2 * C);
  if (PA <= PB) and (PA <= PC) then
    Result := A
  else if PB <= PC then
    Result := B
  else
    Result := C;
end;

{ Row is what is left after what the bytes before and above say. Above is nil in the first row. Left is how far the
  pixel before is. False if there is no such filter }
function Unfilter(Filter: Byte; Row, Above: PByte; Count, Left: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := Filter <= 4;
  { none, left, above, the mean value, or the nearest }
  case Filter of
    1:
      for I := Left to Count - 1 do
        Row[I] := Byte(Row[I] + Row[I - Left]);
    2:
      if Above <> nil then
        for I := 0 to Count - 1 do
          Row[I] := Byte(Row[I] + Above[I]);
    3:
      for I := 0 to Count - 1 do
        if Above = nil then
        begin
          if I >= Left then
            Row[I] := Byte(Row[I] + Row[I - Left] shr 1);
        end
        else if I < Left then
          Row[I] := Byte(Row[I] + Above[I] shr 1)
        else
          Row[I] := Byte(Row[I] + (Row[I - Left] + Above[I]) shr 1);
    4:
      for I := 0 to Count - 1 do
        if Above = nil then
        begin
          if I >= Left then
            Row[I] := Byte(Row[I] + Row[I - Left]);
        end
        else if I < Left then
          Row[I] := Byte(Row[I] + Above[I])
        else
          Row[I] := Byte(Row[I] + Paeth(Row[I - Left], Above[I], Above[I - Left]));
  end;
end;

function TPngDecoder.ReadPixels(Pixels: PLongWord; Stride: SizeInt; IsPremultiplied: Boolean): Boolean;
type
  TPass = record
    X, Y, StepX, StepY: LongInt;
  end;
const
  kPasses: array[0..6] of TPass = ((X: 0; Y: 0; StepX: 8; StepY: 8), (X: 4; Y: 0; StepX: 8; StepY: 8),
    (X: 0; Y: 4; StepX: 4; StepY: 8), (X: 2; Y: 0; StepX: 4; StepY: 4), (X: 0; Y: 2; StepX: 2; StepY: 4),
    (X: 1; Y: 0; StepX: 2; StepY: 2), (X: 0; Y: 1; StepX: 1; StepY: 2));
  kWhole: TPass = (X: 0; Y: 0; StepX: 1; StepY: 1);
var
  Joined, Raw: TBytes;
  Total: Int64;
  Count, At: SizeInt;
  I, Last, Y, W, H, RowSize: LongInt;
  Pass: TPass;
  Kind: AnsiString;
  Above: PByte;

  { the part of the picture that a pass draws }
  procedure Choose(Index: LongInt);
  begin
    Pass := kWhole;
    if FIsInterlaced then
      Pass := kPasses[Index];
    { how many pixels and rows it has, and how many bytes a row }
    W := (FFrameWidth - Pass.X + Pass.StepX - 1) div Pass.StepX;
    H := (FFrameHeight - Pass.Y + Pass.StepY - 1) div Pass.StepY;
    RowSize := (Int64(W) * BitsPerPixel + 7) div 8;
    { there are no rows without pixels }
    if W = 0 then
      H := 0;
  end;

begin
  Result := False;
  { what the caller wants }
  FIsPremultiplied := IsPremultiplied;
  if (FColorType = kPngIndexed) and not FHasPalette then
    Exit;
  if FIsAnimated and not FHasFrameControl then
  begin
    { this one is only for those that cannot move pictures: the first comes later }
    if not JoinData('IDAT', Joined) or not ReadUntil('fdAT') or not FHasFrameControl then
      Exit;
    JoinData('fdAT', Joined);
  end
  else
  begin
    { the first picture of all is in the pieces that every PNG has }
    SetString(Kind, PAnsiChar(@FData[FOffset + 4]), 4);
    JoinData(Kind, Joined);
  end;
  if (FColorType in [kPngGray, kPngIndexed]) and (FBitDepth <= 8) then
    MakeTable;
  { the seven passes of an interlaced picture, or one }
  Last := 0;
  if FIsInterlaced then
    Last := High(kPasses);
  { how much there will be when it is unpacked: a byte for the filter comes before each row }
  Total := 0;
  for I := 0 to Last do
  begin
    Choose(I);
    Total := Total + Int64(H) * (RowSize + 1);
  end;
  Raw := nil;
  SetLength(Raw, Total);
  { all of it is unpacked at once }
  Count := Unpack(Joined, Raw);
  Joined := nil;
  { where the first picture begins }
  Pixels := Pixels + FFrameTop * Stride + FFrameLeft;
  At := 0;
  { one pass after the other }
  for I := 0 to Last do
  begin
    Choose(I);
    Above := nil;
    for Y := 0 to H - 1 do
    begin
      { not enough data, or a filter that does not exist }
      if (At + 1 + RowSize > Count) or
        not Unfilter(Raw[At], @Raw[At + 1], Above, RowSize, (BitsPerPixel + 7) div 8) then
        Exit(False);
      { the next row needs this one }
      Above := @Raw[At + 1];
      ExpandRow(Above, W, Pixels + (Pass.Y + Y * Pass.StepY) * Stride + Pass.X, Pass.StepX);
      At := At + 1 + RowSize;
    end;
  end;
  Result := True;
end;

end.
