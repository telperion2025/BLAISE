{ blink.image_decoder - what kind of picture some bytes are, how large it is, and its pixels. After Chromium 150's
  third_party/blink/renderer/platform/image-decoders/image_decoder.*, and the decoders beside it. Copyright 2006 Apple
  Inc., 2010 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Sizes are read without a decoder. SVG is not one of the kinds, because it is a document. }
unit blink.image_decoder;
{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses SysUtils, skia.pixmap;

type
  { AVIF is only measured, and not drawn yet }
  TImageKind = (kUnknown, kPng, kJpeg, kGif, kWebp, kBmp, kIco, kAvif);

  TImageInfo = record
    Kind: TImageKind;
    { as it is to be seen, after it was turned }
    Width, Height: LongInt;
    { 1 to 8, as EXIF has it. From 5 on it lies on its side }
    Orientation: LongInt;
  end;

  { one picture of a moving one: where it is, how long it is shown in milliseconds, what becomes of its place afterwards,
    and whether it is put over what is there instead of taking its place }
  TFrameEnd = (kStays, kClears, kRestores);
  TMovingFrame = record
    Left, Top, Width, Height: LongInt;
    Duration: LongInt;
    End_: TFrameEnd;
    IsOver: Boolean;
  end;

  { A picture that moves. Each of its pictures may be only what has changed since the one before, so to show one all
    before it are needed. }
  TMovingImage = class
  private
    FWidth, FHeight, FPlays: LongInt;
    FFrames: array of TMovingFrame;
    { FCanvas is how it looks with the frame FDrawn, or -1 if there is none yet. FBefore is what was there before that
      frame, if that is to come back }
    FCanvas, FBefore: TSkBitmap;
    FDrawn: LongInt;
    procedure Add(const Frame: TMovingFrame);
    procedure DrawNext;
  protected
    { begins with the first one again }
    procedure Restart; virtual; abstract;
    { the pixels of the next one, multiplied by alpha, into Part, which is as large as the frame and empty }
    procedure ReadNext(const Part: TSkPixmap); virtual; abstract;
  public
    function Count: LongInt;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    { in milliseconds }
    function Duration(Index: LongInt): LongInt;
    { how it looks with this one }
    function Render(Index: LongInt): TSkBitmap;
    { how often all of it is shown. 0: for ever }
    property Plays: LongInt read FPlays;
  end;

{ False if it is no picture, or a broken one }
function ReadImageInfo(const Data: TBytes; out Info: TImageInfo): Boolean;
{ its pixels, not yet turned. Of one that moves the first picture; of one that breaks off what comes before. False if
  there is nothing to be shown, or if it cannot be made of Width by Height at once. In its own size it can }
function DecodeImage(const Data: TBytes; const Info: TImageInfo; Width, Height: LongInt;
  out Bitmap: TSkBitmap): Boolean;
{ nil if it does not move }
function OpenMovingImage(const Data: TBytes; const Info: TImageInfo): TMovingImage;

implementation

uses Math, jpeg.decoder, png.decoder, webp.demux, wuffs.gif, skia.color, skia.color_space, skia.icc,
  blink.bmp_image_reader;

const
  { Chromium does not draw larger ones }
  kLargestSide = 1 shl 26;

type
  { numbers beyond the end are 0 }
  TReader = record
    Data: TBytes;
    IsLittle: Boolean;
    function Byte_(Offset: SizeInt): LongInt;
    function Word_(Offset: SizeInt): LongInt;
    function Long(Offset: SizeInt): Int64;
    function HasText(Offset: SizeInt; const Text: RawByteString): Boolean;
  end;

function TReader.Byte_(Offset: SizeInt): LongInt;
begin
  if (Offset < 0) or (Offset >= Length(Data)) then
    Result := 0
  else
    Result := Data[Offset];
end;

function TReader.Word_(Offset: SizeInt): LongInt;
begin
  if IsLittle then
    Result := Byte_(Offset) or Byte_(Offset + 1) shl 8
  else
    Result := Byte_(Offset) shl 8 or Byte_(Offset + 1);
end;

function TReader.Long(Offset: SizeInt): Int64;
begin
  if IsLittle then
    Result := Int64(Word_(Offset)) or Int64(Word_(Offset + 2)) shl 16
  else
    Result := Int64(Word_(Offset)) shl 16 or Word_(Offset + 2);
end;

{ is this text there? }
function TReader.HasText(Offset: SizeInt; const Text: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Offset + Length(Text) > Length(Data) then
    Exit;
  for I := 1 to Length(Text) do
    if Data[Offset + I - 1] <> Ord(Text[I]) then
      Exit;
  Result := True;
end;

{ how the picture was held when it was taken. Offset is where the TIFF header is }
function ReadExifOrientation(Reader: TReader; Offset, Size: SizeInt): LongInt;
const
  kOrientationTag = $112;
  kShort = 3;
var
  Directory, Entry: SizeInt;
  I: LongInt;
begin
  { upright, if nothing is said }
  Result := 1;
  if Size < 14 then
    Exit;
  { the order of the bytes is said at its start }
  if Reader.HasText(Offset, 'II*'#0) then
    Reader.IsLittle := True
  else if Reader.HasText(Offset, 'MM'#0'*') then
    Reader.IsLittle := False
  else
    Exit;
  { a list with the properties }
  Directory := Reader.Long(Offset + 4);
  if Directory > Size - 2 then
    Exit;
  Directory := Directory + Offset;
  { 12 bytes for each entry: tag, type, count, value }
  for I := 0 to Reader.Word_(Directory) - 1 do
  begin
    Entry := Directory + 2 + I * 12;
    if Entry + 12 > Offset + Size then
      Exit;
    { one number of 16 bits, or it is not what it should be }
    if (Reader.Word_(Entry) = kOrientationTag) and (Reader.Word_(Entry + 2) = kShort) and
      (Reader.Long(Entry + 4) = 1) then
    begin
      Result := Reader.Word_(Entry + 8);
      { anything else is a mistake }
      if (Result < 1) or (Result > 8) then
        Result := 1;
      Exit;
    end;
  end;
end;

{ only as much is read as the size needs }
procedure ReadPng(const Data: TBytes; var Info: TImageInfo);
var
  Decoder: TPngDecoder;
  Reader: TReader;
begin
  Decoder := TPngDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    Info.Width := Decoder.Width;
    Info.Height := Decoder.Height;
    { PNG can have EXIF as well }
    Reader.Data := Decoder.Exif;
    Info.Orientation := ReadExifOrientation(Reader, 0, Length(Reader.Data));
  end;
  Decoder.Free;
end;

{ Pixels, which are not yet multiplied by alpha, become sRGB, and are multiplied }
procedure ApplyProfile(const Pixels: TSkPixmap; const Profile: TSkIccProfile);
var
  Space: TSkColorSpace;
begin
  { the color space that comes nearest to the profile }
  Space := Profile.ColorSpace;
  { both steps at once }
  if Space.IsNearly(TSkColorSpace.SRGB) then
    Profile.Convert(Pixels, Space, kSkPremul)
  else
  begin
    { first into that space, exactly, and then from there }
    if not Profile.IsNearly(Space) then
      Profile.Convert(Pixels, Space, kSkUnpremul);
    SkConvertToSRGB(Pixels, Space);
  end;
end;

{ the pixels of the picture that the decoder is at, with their colours as they should be }
procedure ReadPngPixels(Decoder: TPngDecoder; const Pixels: TSkPixmap);
var
  Profile: TSkIccProfile;
  Space: TSkColorSpace;
  HasProfile, HasSpace: Boolean;
  Stride: SizeInt;
begin
  { broken profiles are ignored }
  HasProfile := (Decoder.Profile <> nil) and Profile.Read(Decoder.Profile);
  { a profile for gray in a picture with colors }
  if HasProfile and Profile.IsGray and not (Decoder.ColorType in [kPngGray, kPngGrayAlpha]) then
  begin
    { it cannot be meant }
    HasProfile := False;
    HasSpace := False;
  end
  else
    { without a profile there may be a gamma or primaries }
    HasSpace := not HasProfile and Decoder.ColorSpace(Space);
  { it would change nothing }
  HasProfile := HasProfile and not Profile.IsNearly(TSkColorSpace.SRGB);
  { the decoder counts from the corner of the whole. One of a moving picture is in Pixels by itself }
  Stride := Pixels.RowBytes div 4;
  { multiplied by alpha now, or after the colors are right }
  Decoder.ReadPixels(PLongWord(Pixels.Addr32(0, 0)) - Decoder.FrameTop * Stride - Decoder.FrameLeft, Stride,
    not HasProfile and not HasSpace);
  if HasProfile then
    ApplyProfile(Pixels, Profile)
  else if HasSpace then
    SkConvertToSRGB(Pixels, Space);
end;

{ all of the picture, in its own size }
procedure DecodePng(const Data: TBytes; var Bitmap: TSkBitmap);
var
  Decoder: TPngDecoder;
begin
  Decoder := TPngDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    Bitmap.Allocate(Decoder.Width, Decoder.Height);
    ReadPngPixels(Decoder, Bitmap.Pixmap);
  end;
  Decoder.Free;
end;

procedure ReadGif(const Data: TBytes; var Info: TImageInfo);
var
  Decoder: TGifDecoder;
begin
  Decoder := TGifDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    Info.Width := Decoder.Width;
    Info.Height := Decoder.Height;
  end;
  Decoder.Free;
end;

procedure DecodeGif(const Data: TBytes; var Bitmap: TSkBitmap);
var
  Decoder: TGifDecoder;
begin
  Decoder := TGifDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    { the area of the whole picture, of which the first frame may only fill a part }
    Bitmap.Allocate(Decoder.Width, Decoder.Height);
    Decoder.ReadPixels(PLongWord(Bitmap.Pixmap.Addr32(0, 0)), Bitmap.Pixmap.RowBytes div 4);
  end;
  Decoder.Free;
end;

procedure ReadJpeg(const Data: TBytes; var Info: TImageInfo);
var
  Decoder: TJpegDecoder;
  Reader: TReader;
begin
  Decoder := TJpegDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    Info.Width := Decoder.Width;
    Info.Height := Decoder.Height;
    { where cameras say how they were held }
    Reader.Data := Decoder.Exif;
    Info.Orientation := ReadExifOrientation(Reader, 0, Length(Reader.Data));
  end;
  Decoder.Free;
end;

procedure DecodeJpeg(const Data: TBytes; Width, Height: LongInt; var Bitmap: TSkBitmap);
var
  Decoder: TJpegDecoder;
  Profile: TSkIccProfile;
  HasProfile: Boolean;
begin
  Decoder := TJpegDecoder.Create(Data);
  if Decoder.ReadInfo then
  begin
    { the smallest size that is not too small }
    if Decoder.CanScale then
    begin
      Decoder.Scale := 1;
      while (Decoder.Scale < 8) and ((Decoder.OutputWidth < Width) or (Decoder.OutputHeight < Height)) do
        Decoder.Scale := Decoder.Scale + 1;
    end;
    { the caller must have asked for a size that is possible }
    if (Decoder.OutputWidth = Width) and (Decoder.OutputHeight = Height) then
    begin
      HasProfile := (Decoder.Profile <> nil) and Profile.Read(Decoder.Profile);
      { profiles for ink are not known here }
      case Decoder.ColorSpace of
        kJpegCMYK, kJpegYCCK: HasProfile := False;
        kJpegRGB, kJpegYCbCr: HasProfile := HasProfile and not Profile.IsGray;
      end;
      Bitmap.Allocate(Width, Height);
      Decoder.ReadPixels(PLongWord(Bitmap.Pixmap.Addr32(0, 0)), Bitmap.Pixmap.RowBytes div 4);
      if HasProfile and not Profile.IsNearly(TSkColorSpace.SRGB) then
        ApplyProfile(Bitmap.Pixmap, Profile);
    end;
  end;
  Decoder.Free;
end;

procedure ReadWebp(const Data: TBytes; var Info: TImageInfo);
var
  Demuxer: TWebpDemuxer;
begin
  { the container, which may have several frames }
  Demuxer := TWebpDemuxer.Create(Data);
  if Demuxer.Read then
  begin
    Info.Width := Demuxer.Width;
    Info.Height := Demuxer.Height;
  end;
  Demuxer.Free;
end;

procedure DecodeWebp(const Data: TBytes; var Bitmap: TSkBitmap);
var
  Demuxer: TWebpDemuxer;
  Frame: TWebpFrame;
  Profile: TSkIccProfile;
  HasProfile, Premultiply: Boolean;
begin
  Demuxer := TWebpDemuxer.Create(Data);
  if Demuxer.Read then
  begin
    Frame := Demuxer.Frame;
    { not for moving ones, as in Chromium }
    HasProfile := not Demuxer.IsAnimated and (Demuxer.Profile <> nil) and Profile.Read(Demuxer.Profile) and
      not Profile.IsGray and not Profile.IsNearly(TSkColorSpace.SRGB);
    Premultiply := Demuxer.HasAlpha and not HasProfile;
    Bitmap.Allocate(Demuxer.Width, Demuxer.Height);
    { the frame has its place in the picture }
    if ReadWebpFrame(Frame, PLongWord(Bitmap.Pixmap.Addr32(Frame.X, Frame.Y)), Bitmap.Pixmap.RowBytes div 4,
      Premultiply) and HasProfile then
      ApplyProfile(Bitmap.Pixmap, Profile);
  end;
  Demuxer.Free;
end;

{ the header of the file, and what comes after it }
function OpenBmp(const Data: TBytes): TBmpImageReader;
const
  kHeaderSize = 14;
var
  Reader: TReader;
  Offset: SizeInt;
begin
  Reader.Data := Data;
  Reader.IsLittle := True;
  Offset := 0;
  { there are several in it }
  if Reader.HasText(0, 'BA') then
    Offset := kHeaderSize;
  if not Reader.HasText(Offset, 'BM') or (Length(Data) < Offset + kHeaderSize) then
    Exit(nil);
  { nil if it is none }
  Result := TBmpImageReader.Create(Data, Offset + kHeaderSize, Reader.Long(Offset + 10), False);
end;

procedure ReadBmp(const Data: TBytes; var Info: TImageInfo);
var
  Reader: TBmpImageReader;
begin
  Reader := OpenBmp(Data);
  if (Reader <> nil) and Reader.ReadHeader then
  begin
    Info.Width := Reader.Width;
    Info.Height := Reader.Height;
  end;
  Reader.Free;
end;

{ False if there is something wrong with it }
function ReadBmpPixels(Reader: TBmpImageReader; var Bitmap: TSkBitmap): Boolean;
begin
  Bitmap.Allocate(Reader.Width, Reader.Height);
  Result := Reader.ReadPixels(Bitmap);
  if Reader.HasProfile and not Reader.Profile.IsNearly(TSkColorSpace.SRGB) then
    ApplyProfile(Bitmap.Pixmap, Reader.Profile)
  else if Reader.HasSpace and not Reader.Space.IsNearly(TSkColorSpace.SRGB) then
    SkConvertToSRGB(Bitmap.Pixmap, Reader.Space);
end;

procedure DecodeBmp(const Data: TBytes; var Bitmap: TSkBitmap);
var
  Reader: TBmpImageReader;
begin
  Reader := OpenBmp(Data);
  if (Reader <> nil) and Reader.ReadHeader then
    ReadBmpPixels(Reader, Bitmap);
  Reader.Free;
end;

{ the largest of those that are in it, and of these the one with the most colours. Offset is where it is }
procedure ReadIco(const Data: TBytes; var Info: TImageInfo; out Offset: Int64);
const
  kCursor = 2;
  kEntrySize = 16;
var
  Reader: TReader;
  Count, I, Width, Height, Bits, MostBits, Colors: LongInt;
  Start: Int64;
begin
  { the header has 6 bytes, and the third number says how many there are }
  Reader.Data := Data;
  Reader.IsLittle := True;
  Offset := 0;
  MostBits := 0;
  Count := Reader.Word_(4);
  if Length(Data) < 6 + Count * kEntrySize then
    Exit;
  for I := 0 to Count - 1 do
  begin
    Start := 6 + I * kEntrySize;
    { 0 is 256 }
    Width := (Reader.Byte_(Start) + 255) and 255 + 1;
    Height := (Reader.Byte_(Start + 1) + 255) and 255 + 1;
    Bits := 0;
    { in a cursor this number is something else }
    if Reader.Word_(2) <> kCursor then
      Bits := Reader.Word_(Start + 6);
    if Bits = 0 then
    begin
      { the number of bits that so many colors need }
      Colors := (Reader.Byte_(Start + 2) + 255) and 255;
      while Colors > 0 do
      begin
        Inc(Bits);
        Colors := Colors shr 1;
      end;
    end;
    { the picture would be within the list }
    if Reader.Long(Start + 12) < 6 + Count * kEntrySize then
    begin
      Info.Width := 0;
      Exit;
    end;
    { larger, or as large with more colors }
    if (Width * Height > Info.Width * Info.Height) or (Width * Height = Info.Width * Info.Height) and
      (Bits > MostBits) then
    begin
      Info.Width := Width;
      Info.Height := Height;
      MostBits := Bits;
      Offset := Reader.Long(Start + 12);
    end;
  end;
end;

procedure DecodeIco(const Data: TBytes; var Bitmap: TSkBitmap);
var
  Info: TImageInfo;
  Offset: Int64;
  Reader: TBmpImageReader;
  Whole: TReader;
begin
  Info := Default(TImageInfo);
  ReadIco(Data, Info, Offset);
  Whole.Data := Data;
  { newer icons have a PNG in them }
  if Whole.HasText(Offset, #137'PNG') then
  begin
    DecodePng(Copy(Data, Offset, Length(Data)), Bitmap);
    { the list said something else, so it is not trusted }
    if (Bitmap.Pixmap.Width <> Info.Width) or (Bitmap.Pixmap.Height <> Info.Height) then
      Bitmap := Default(TSkBitmap);
    Exit;
  end;
  { the header of the file is left out in icons }
  Reader := TBmpImageReader.Create(Data, Offset, 0, True);
  if Reader.ReadHeader and (Reader.Width = Info.Width) and (Reader.Height = Info.Height) then
    ReadBmpPixels(Reader, Bitmap);
  Reader.Free;
end;

{ the size is in a property of the picture, somewhere in the boxes at the start }
procedure ReadAvif(const Reader: TReader; var Info: TImageInfo);
var
  I: SizeInt;
begin
  for I := 0 to Length(Reader.Data) - 16 do
    { the largest one, as there may be a small one for alpha }
    if Reader.HasText(I, 'ispe') and (Reader.Long(I + 8) * Reader.Long(I + 12) > Int64(Info.Width) * Info.Height) then
    begin
      Info.Width := Reader.Long(I + 8);
      Info.Height := Reader.Long(I + 12);
    end
    { the pixels begin here }
    else if Reader.HasText(I, 'mdat') then
      Exit;
end;

function ReadImageInfo(const Data: TBytes; out Info: TImageInfo): Boolean;
var
  Reader: TReader;
  Side: LongInt;
  Offset: Int64;
begin
  Info := Default(TImageInfo);
  Info.Orientation := 1;
  Reader.Data := Data;
  Reader.IsLittle := False;
  { the first bytes say what it is. What the server says does not matter }
  if Reader.HasText(0, #137'PNG'#13#10#26#10) then
  begin
    Info.Kind := TImageKind.kPng;
    ReadPng(Data, Info);
  end
  else if Reader.HasText(0, #255#216#255) then
  begin
    Info.Kind := TImageKind.kJpeg;
    ReadJpeg(Data, Info);
  end
  else if Reader.HasText(0, 'GIF87a') or Reader.HasText(0, 'GIF89a') then
  begin
    Info.Kind := TImageKind.kGif;
    ReadGif(Data, Info);
  end
  { VP8, VP8L or VP8X follow }
  else if Reader.HasText(0, 'RIFF') and Reader.HasText(8, 'WEBPVP') then
  begin
    Info.Kind := TImageKind.kWebp;
    ReadWebp(Data, Info);
  end
  else if Reader.HasText(0, 'BM') or Reader.HasText(0, 'BA') then
  begin
    Info.Kind := TImageKind.kBmp;
    ReadBmp(Data, Info);
  end
  { an icon or a cursor }
  else if Reader.HasText(0, #0#0#1#0) or Reader.HasText(0, #0#0#2#0) then
  begin
    Info.Kind := TImageKind.kIco;
    ReadIco(Data, Info, Offset);
  end
  else if Reader.HasText(4, 'ftypavif') or Reader.HasText(4, 'ftypavis') then
  begin
    Info.Kind := TImageKind.kAvif;
    ReadAvif(Reader, Info);
  end;
  { not too large in all }
  Result := (Info.Width > 0) and (Info.Height > 0) and (Info.Width < kLargestSide) and
    (Info.Height < kLargestSide) and (Int64(Info.Width) * Info.Height < 1 shl 29);
  { it lies on its side, so the sides change places }
  if Info.Orientation >= 5 then
  begin
    Side := Info.Width;
    Info.Width := Info.Height;
    Info.Height := Side;
  end;
end;

function DecodeImage(const Data: TBytes; const Info: TImageInfo; Width, Height: LongInt;
  out Bitmap: TSkBitmap): Boolean;
var
  OwnWidth, OwnHeight: LongInt;
begin
  Bitmap := Default(TSkBitmap);
  OwnWidth := Info.Width;
  OwnHeight := Info.Height;
  { the picture in the file is not turned yet }
  if Info.Orientation >= 5 then
  begin
    OwnWidth := Info.Height;
    OwnHeight := Info.Width;
  end;
  if Info.Kind = TImageKind.kJpeg then
    DecodeJpeg(Data, Width, Height, Bitmap)
  { all others only come in their own size }
  else if (Width <> OwnWidth) or (Height <> OwnHeight) then
    Exit(False);
  case Info.Kind of
    TImageKind.kPng: DecodePng(Data, Bitmap);
    TImageKind.kGif: DecodeGif(Data, Bitmap);
    TImageKind.kWebp: DecodeWebp(Data, Bitmap);
    TImageKind.kBmp: DecodeBmp(Data, Bitmap);
    TImageKind.kIco: DecodeIco(Data, Bitmap);
  end;
  { some decoders leave nothing after a mistake }
  Result := not Bitmap.IsEmpty;
end;

{ ---- pictures that move ----------------------------------------------------------- }

type
  TMovingGif = class(TMovingImage)
  private
    FData: TBytes;
    FDecoder: TGifDecoder;
    { the pixels of the picture that comes next were not read yet }
    FIsAtPixels: Boolean;
  protected
    procedure Restart; override;
    procedure ReadNext(const Part: TSkPixmap); override;
  public
    constructor Create(const Data: TBytes);
    destructor Destroy; override;
  end;

  TMovingPng = class(TMovingImage)
  private
    FData: TBytes;
    FDecoder: TPngDecoder;
    FIsAtPixels: Boolean;
  protected
    procedure Restart; override;
    procedure ReadNext(const Part: TSkPixmap); override;
  public
    constructor Create(const Data: TBytes);
    destructor Destroy; override;
  end;

  TMovingWebp = class(TMovingImage)
  private
    FDemuxer: TWebpDemuxer;
    FNext: LongInt;
  protected
    procedure Restart; override;
    procedure ReadNext(const Part: TSkPixmap); override;
  public
    constructor Create(const Data: TBytes);
    destructor Destroy; override;
  end;

{ TMovingImage }

{ A frame may say that it is far larger than the whole. Such a one ends the list, as no program makes them. }
procedure TMovingImage.Add(const Frame: TMovingFrame);
begin
  Insert(Frame, FFrames, Length(FFrames));
end;

function TMovingImage.Count: LongInt;
begin
  Result := Length(FFrames);
end;

{ Many pictures say 0 so as to flash as fast as possible, and all browsers take a tenth of a second for that. }
function TMovingImage.Duration(Index: LongInt): LongInt;
begin
  Result := FFrames[Index].Duration;
  if Result <= 10 then
    Result := 100;
end;

function CopyOf(const Bitmap: TSkBitmap): TSkBitmap;
var
  Y: LongInt;
begin
  Result.Allocate(Bitmap.Pixmap.Width, Bitmap.Pixmap.Height);
  for Y := 0 to Bitmap.Pixmap.Height - 1 do
    Move(Bitmap.Pixmap.Addr32(0, Y)^, Result.Pixmap.Addr32(0, Y)^, Bitmap.Pixmap.Width * 4);
end;

{ Src over Dst, both multiplied by alpha }
function Over(Src, Dst: LongWord): LongWord; inline;
var
  Rest, Even, Odd: LongWord;
begin
  { how much of what is below is seen, from 0 to 256 }
  Rest := 256 - Src shr 24;
  { two of the four numbers at a time }
  Even := ((Dst and $FF00FF) * Rest) shr 8 and $FF00FF;
  Odd := ((Dst shr 8) and $FF00FF) * Rest and $FF00FF00;
  Result := Src + (Even or Odd);
end;

{ Puts the frame after FDrawn onto the canvas. }
procedure TMovingImage.DrawNext;
var
  Frame, Last: TMovingFrame;
  Part: TSkBitmap;
  X, Y, FromX, ToX, ToY: LongInt;
  Src, Dst: PLongWord;
begin
  if FDrawn < 0 then
  begin
    Restart;
    FCanvas.Allocate(FWidth, FHeight);
  end
  else
  begin
    { what the one before leaves behind }
    Last := FFrames[FDrawn];
    case Last.End_ of
      TFrameEnd.kClears:
        for Y := Last.Top to Min(Last.Top + Last.Height, FHeight) - 1 do
          if Last.Left < FWidth then
            FillDWord(FCanvas.Pixmap.Addr32(Last.Left, Y)^, Min(Last.Width, FWidth - Last.Left), 0);
      TFrameEnd.kRestores:
        FCanvas := FBefore;
    end;
  end;
  FBefore := Default(TSkBitmap);
  Inc(FDrawn);
  Frame := FFrames[FDrawn];
  if Frame.End_ = TFrameEnd.kRestores then
    FBefore := CopyOf(FCanvas);
  Part.Allocate(Max(Frame.Width, 1), Max(Frame.Height, 1));
  ReadNext(Part.Pixmap);
  { what is outside of the whole is not seen }
  FromX := Frame.Left;
  ToX := Min(Frame.Left + Frame.Width, FWidth) - 1;
  ToY := Min(Frame.Top + Frame.Height, FHeight) - 1;
  if ToX < FromX then
    Exit;
  for Y := Frame.Top to ToY do
  begin
    Src := Part.Pixmap.Addr32(0, Y - Frame.Top);
    Dst := FCanvas.Pixmap.Addr32(FromX, Y);
    if not Frame.IsOver then
      Move(Src^, Dst^, (ToX - FromX + 1) * 4)
    else
      for X := FromX to ToX do
      begin
        if Src^ shr 24 = 255 then
          Dst^ := Src^
        else if Src^ <> 0 then
          Dst^ := Over(Src^, Dst^);
        Inc(Src);
        Inc(Dst);
      end;
  end;
end;

{ Mostly the next one is asked for. To go back means to begin again. }
function TMovingImage.Render(Index: LongInt): TSkBitmap;
begin
  if Index < FDrawn then
    FDrawn := -1;
  while FDrawn < Index do
    DrawNext;
  Result := CopyOf(FCanvas);
end;

{ TMovingGif }

{ Goes through the whole file once, without reading any pixels. }
constructor TMovingGif.Create(const Data: TBytes);
var
  Frame: TMovingFrame;
begin
  inherited Create;
  FData := Data;
  FDrawn := -1;
  Restart;
  FWidth := FDecoder.Width;
  FHeight := FDecoder.Height;
  if FIsAtPixels then
    repeat
      Frame.Left := FDecoder.Left;
      Frame.Top := FDecoder.Top;
      Frame.Width := FDecoder.Right - FDecoder.Left;
      Frame.Height := FDecoder.Bottom - FDecoder.Top;
      if Int64(Frame.Width) * Frame.Height > Max(4 * Int64(FWidth) * FHeight, 1 shl 20) then
        Break;
      Frame.Duration := FDecoder.Duration;
      Frame.End_ := TFrameEnd.kStays;
      case FDecoder.Disposal of
        kGifClear: Frame.End_ := TFrameEnd.kClears;
        kGifRestore: Frame.End_ := TFrameEnd.kRestores;
      end;
      { it has colours and holes, and nothing between }
      Frame.IsOver := True;
      { one that breaks off is not shown }
      if not FDecoder.SkipPixels then
        Break;
      Add(Frame);
    until not FDecoder.NextPicture;
  { how often it is repeated can stand anywhere }
  FPlays := FDecoder.Plays;
end;

destructor TMovingGif.Destroy;
begin
  FDecoder.Free;
  inherited;
end;

procedure TMovingGif.Restart;
begin
  FDecoder.Free;
  FDecoder := TGifDecoder.Create(FData);
  FIsAtPixels := FDecoder.ReadInfo;
end;

procedure TMovingGif.ReadNext(const Part: TSkPixmap);
var
  Stride: SizeInt;
begin
  if not FIsAtPixels and not FDecoder.NextPicture then
    Exit;
  FIsAtPixels := False;
  { the decoder counts from the corner of the whole }
  Stride := Part.RowBytes div 4;
  FDecoder.ReadPixels(PLongWord(Part.Addr32(0, 0)) - FDecoder.Top * Stride - FDecoder.Left, Stride);
end;

{ TMovingPng }

constructor TMovingPng.Create(const Data: TBytes);
var
  Frame: TMovingFrame;
begin
  inherited Create;
  FData := Data;
  FDrawn := -1;
  Restart;
  FWidth := FDecoder.Width;
  FHeight := FDecoder.Height;
  FPlays := FDecoder.Plays;
  if FIsAtPixels then
    repeat
      Frame.Left := FDecoder.FrameLeft;
      Frame.Top := FDecoder.FrameTop;
      Frame.Width := FDecoder.FrameWidth;
      Frame.Height := FDecoder.FrameHeight;
      Frame.Duration := FDecoder.Duration;
      Frame.End_ := TFrameEnd.kStays;
      case FDecoder.Disposal of
        kPngClear: Frame.End_ := TFrameEnd.kClears;
        kPngRestore: Frame.End_ := TFrameEnd.kRestores;
      end;
      Frame.IsOver := FDecoder.IsOver;
      Add(Frame);
    until not FDecoder.NextPicture;
end;

destructor TMovingPng.Destroy;
begin
  FDecoder.Free;
  inherited;
end;

procedure TMovingPng.Restart;
begin
  FDecoder.Free;
  FDecoder := TPngDecoder.Create(FData);
  FIsAtPixels := FDecoder.ReadInfo and FDecoder.FirstPicture;
end;

procedure TMovingPng.ReadNext(const Part: TSkPixmap);
begin
  if not FIsAtPixels and not FDecoder.NextPicture then
    Exit;
  FIsAtPixels := False;
  ReadPngPixels(FDecoder, Part);
end;

{ TMovingWebp }

constructor TMovingWebp.Create(const Data: TBytes);
var
  Source: TWebpFrame;
  Frame: TMovingFrame;
  I: LongInt;
begin
  inherited Create;
  FDrawn := -1;
  FDemuxer := TWebpDemuxer.Create(Data);
  if not FDemuxer.Read or not FDemuxer.IsAnimated then
    Exit;
  FWidth := FDemuxer.Width;
  FHeight := FDemuxer.Height;
  FPlays := FDemuxer.Plays;
  for I := 0 to FDemuxer.FrameCount - 1 do
  begin
    Source := FDemuxer.GetFrame(I);
    Frame.Left := Source.X;
    Frame.Top := Source.Y;
    Frame.Width := Source.Width;
    Frame.Height := Source.Height;
    Frame.Duration := Source.Duration;
    Frame.End_ := TFrameEnd.kStays;
    if Source.IsCleared then
      Frame.End_ := TFrameEnd.kClears;
    Frame.IsOver := Source.IsOver;
    Add(Frame);
  end;
end;

destructor TMovingWebp.Destroy;
begin
  FDemuxer.Free;
  inherited;
end;

procedure TMovingWebp.Restart;
begin
  FNext := 0;
end;

procedure TMovingWebp.ReadNext(const Part: TSkPixmap);
begin
  ReadWebpFrame(FDemuxer.GetFrame(FNext), PLongWord(Part.Addr32(0, 0)), Part.RowBytes div 4, FDemuxer.HasAlpha);
  Inc(FNext);
end;

function OpenMovingImage(const Data: TBytes; const Info: TImageInfo): TMovingImage;
begin
  Result := nil;
  { one that has to be turned does not move here. No camera makes such a picture }
  if Info.Orientation > 1 then
    Exit;
  case Info.Kind of
    TImageKind.kGif: Result := TMovingGif.Create(Data);
    TImageKind.kPng: Result := TMovingPng.Create(Data);
    TImageKind.kWebp: Result := TMovingWebp.Create(Data);
  end;
  if (Result <> nil) and (Result.Count < 2) then
    FreeAndNil(Result);
end;

end.
