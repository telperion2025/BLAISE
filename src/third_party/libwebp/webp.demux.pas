{ webp.demux - what is in a WebP file: where the pictures are and what else. After src/demux/demux.c, and
  ParseHeadersInternal in src/dec/webp_dec.c, of libwebp, which is in Chromium 150's third_party/libwebp; and
  third_party/blink/renderer/platform/image-decoders/webp/webp_image_decoder.cc. Copyright 2010-2012 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/libwebp.txt and LICENSE.

  What is different here:
  - All of a file is there from the beginning, so one that breaks off is broken. }
unit webp.demux;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}

interface

uses SysUtils;

type
  TWebpFrame = record
    X, Y, Width, Height: LongInt;
    HasAlpha: Boolean;
    { of a moving one: how long it is shown, in milliseconds, whether its place is emptied afterwards, and whether it is
      put over what is there instead of taking its place }
    Duration: LongInt;
    IsCleared, IsOver: Boolean;
    { 0 while nothing was found }
    Number: LongInt;
    IsLossless: Boolean;
    { the contents of the chunks; and where they begin }
    Image, Alpha: PByte;
    ImageSize, AlphaSize: SizeInt;
  end;

  TWebpDemuxer = class
  private type
    { kMore: it breaks off }
    TState = (kOk, kMore, kError);
  private
    FData: TBytes;
    FPosition, FEnd: SizeInt;
    { where it ought to end }
    FRiffEnd: SizeInt;
    FFlags: LongInt;
    { with the longer header, and with more in it than there ought to be }
    FIsExtended, FHasMore: Boolean;
    FWidth, FHeight: LongInt;
    FFrames: array of TWebpFrame;
    { there may be more room in FFrames }
    FFrameCount: LongInt;
    FPlays: LongInt;
    FFrameIsIncomplete, FFramesFit: Boolean;
    FProfile: TBytes;
    function Left: SizeInt; inline;
    function IsTooLarge(Size: Int64): Boolean; inline;
    function Tag(Offset: SizeInt): LongWord;
    function Number(Offset: SizeInt; Count: LongInt): Int64;
    function ReadFrame(var Frame: TWebpFrame; Number_: LongInt; Least: SizeInt; out IsComplete: Boolean): TState;
    function AddFrame(const Frame: TWebpFrame; IsComplete: Boolean): Boolean;
    function ReadSingle: TState;
    function ReadAnimated(Size: Int64): TState;
    function ReadChunks: TState;
    function ReadExtended: TState;
  public
    constructor Create(const Data: TBytes);
    { False if it is broken }
    function Read: Boolean;
    function IsAnimated: Boolean;
    { if not, it is not looked at whether pixels have any }
    function HasAlpha: Boolean;
    { one of FrameCount, from 0 }
    function GetFrame(Index: LongInt): TWebpFrame;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
    property FrameCount: LongInt read FFrameCount;
    { the first one }
    property Frame: TWebpFrame index 0 read GetFrame;
    { how often a moving one is shown. 0: for ever }
    property Plays: LongInt read FPlays;
    { nil if there is none }
    property Profile: TBytes read FProfile;
  end;

{ writes its pixels, as numbers $AARRGGBB. False if there is an error in it, and then only what comes before is there }
function ReadWebpFrame(const Frame: TWebpFrame; Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;

implementation

uses webp.lossless, webp.lossy;

function ReadWebpFrame(const Frame: TWebpFrame; Pixels: PLongWord; Stride: LongInt; Premultiply: Boolean): Boolean;
var
  Lossless: TWebpLossless;
  Lossy: TWebpLossy;
begin
  { the two kinds have nothing in common but the file }
  if Frame.IsLossless then
  begin
    Lossless := TWebpLossless.Create(Frame.Image, Frame.ImageSize);
    Result := Lossless.ReadHeader and Lossless.ReadPixels(Pixels, Stride, Premultiply);
    Lossless.Free;
  end
  else
  begin
    { the lossy kind has its alpha in a piece of its own }
    Lossy := TWebpLossy.Create(Frame.Image, Frame.ImageSize, Frame.Alpha, Frame.AlphaSize);
    Result := Lossy.ReadHeader and Lossy.ReadPixels(Pixels, Stride, Premultiply);
    Lossy.Free;
  end;
end;

const
  { the letters, the first one lowest }
  kRiff = $46464952;
  kWebp = $50424557;
  kLossy = $20385056;
  kLossless = $4C385056;
  kExtended = $58385056;
  kAlpha = $48504C41;
  kAnimation = $4D494E41;
  kAnimationFrame = $464D4E41;
  kProfile = $50434349;

  { the sizes of the headers, in bytes }
  kChunkHeader = 8;
  kRiffHeader = 12;
  kExtendedSize = 10;
  kFrameSize = 16;
  { the most a piece may say about its length, and the most pixels a picture may have }
  kLargestChunk = Int64($FFFFFFFF) - kChunkHeader - 1;
  kLargestArea = Int64(1) shl 32;

  { what is in the file, as the longer header says it }
  kAnimationFlag = 2;
  kAlphaFlag = 16;
  kProfileFlag = 32;
  { with those for EXIF and XMP }
  kAllFlags = $3E;

constructor TWebpDemuxer.Create(const Data: TBytes);
begin
  FData := Data;
  FEnd := Length(Data);
end;

{ how many bytes are left }
function TWebpDemuxer.Left: SizeInt;
begin
  Result := FEnd - FPosition;
end;

{ does it go beyond the end that the file gives itself? }
function TWebpDemuxer.IsTooLarge(Size: Int64): Boolean;
begin
  Result := Size > FRiffEnd - FPosition;
end;

{ the lowest byte comes first }
function TWebpDemuxer.Number(Offset: SizeInt; Count: LongInt): Int64;
var
  I: LongInt;
begin
  Result := 0;
  for I := Count - 1 downto 0 do
    Result := Result shl 8 or FData[Offset + I];
end;

{ the four letters of a piece }
function TWebpDemuxer.Tag(Offset: SizeInt): LongWord;
begin
  Result := Number(Offset, 4);
end;

function TWebpDemuxer.IsAnimated: Boolean;
begin
  Result := FFlags and kAnimationFlag <> 0;
end;

function TWebpDemuxer.HasAlpha: Boolean;
begin
  Result := FFlags and kAlphaFlag <> 0;
end;

function TWebpDemuxer.GetFrame(Index: LongInt): TWebpFrame;
begin
  Result := Default(TWebpFrame);
  if Index < FFrameCount then
    Result := FFrames[Index];
end;

{ one picture, with its alpha before it. Least is how much there must be }
function TWebpDemuxer.ReadFrame(var Frame: TWebpFrame; Number_: LongInt; Least: SizeInt;
  out IsComplete: Boolean): TState;
var
  IsDone, HasAlphaChunk, HasImage, HasBit, IsRight: Boolean;
  Chunk: LongWord;
  Size, Padded, Available: Int64;
begin
  HasAlphaChunk := False;
  HasImage := False;
  IsComplete := False;
  { it breaks off before the first piece }
  if (Left < kChunkHeader) or (Left < Least) then
    Exit(kMore);
  Result := kOk;
  { a piece of alpha, and one with the picture }
  repeat
    IsDone := False;
    { what it is, and how long }
    Chunk := Tag(FPosition);
    Size := Number(FPosition + 4, 4);
    Inc(FPosition, kChunkHeader);
    if Size > kLargestChunk then
      Exit(kError);
    { pieces have an even length }
    Padded := Size + Size and 1;
    Available := Padded;
    if IsTooLarge(Padded) then
      Exit(kError);
    { there is less than the piece promises }
    if Padded > Left then
    begin
      Available := Left;
      Result := kMore;
    end;
    { the alpha comes first }
    if (Chunk = kAlpha) and not HasAlphaChunk then
    begin
      HasAlphaChunk := True;
      Frame.Alpha := @FData[FPosition];
      Frame.AlphaSize := Size;
      Frame.HasAlpha := True;
      Frame.Number := Number_;
      Inc(FPosition, Available);
    end
    { a picture without loss has its alpha in itself }
    else if (Chunk = kLossless) and HasAlphaChunk then
      Exit(kError)
    { the picture. Its own header says how large it is }
    else if ((Chunk = kLossless) or (Chunk = kLossy)) and not HasImage then
    begin
      Frame.IsLossless := Chunk = kLossless;
      Frame.Image := @FData[FPosition];
      Frame.ImageSize := Size;
      HasBit := False;
      if Frame.IsLossless then
        IsRight := ReadWebpLosslessInfo(Frame.Image, Available, Frame.Width, Frame.Height, HasBit)
      else
        IsRight := ReadWebpLossyInfo(Frame.Image, Available, Size, Frame.Width, Frame.Height);
      { this header must be right }
      if not IsRight then
        Exit(kError);
      HasImage := True;
      Frame.HasAlpha := Frame.HasAlpha or HasBit;
      Frame.Number := Number_;
      IsComplete := Result = kOk;
      Inc(FPosition, Available);
    end
    { any other piece ends the picture }
    else
    begin
      Dec(FPosition, kChunkHeader);
      IsDone := True;
    end;
    { the end of the file, or too little left for a piece }
    if FPosition = FRiffEnd then
      IsDone := True
    else if Left < kChunkHeader then
      Result := kMore;
  until IsDone or (Result <> kOk);
  { there was no picture }
  if (Result = kOk) and not HasImage then
    Result := kError;
end;

{ False if there was one that breaks off }
function TWebpDemuxer.AddFrame(const Frame: TWebpFrame; IsComplete: Boolean): Boolean;
begin
  { after one that breaks off no other may come }
  Result := not FFrameIsIncomplete;
  if not Result then
    Exit;
  FFrameIsIncomplete := not IsComplete;
  if FFrameCount = Length(FFrames) then
    SetLength(FFrames, FFrameCount * 2 + 1);
  FFrames[FFrameCount] := Frame;
  Inc(FFrameCount);
  { alpha comes first, and it all lies within the picture }
  if (Frame.Alpha <> nil) and (Frame.Alpha > Frame.Image) then
    FFramesFit := False;
  { it must lie within the animation, or be as large as the file says }
  if IsAnimated then
  begin
    if (Int64(Frame.X) + Frame.Width > FWidth) or (Int64(Frame.Y) + Frame.Height > FHeight) then
      FFramesFit := False;
  end
  else if (Frame.Width <> FWidth) or (Frame.Height <> FHeight) then
    FFramesFit := False;
end;

{ a file with one picture }
function TWebpDemuxer.ReadSingle: TState;
var
  Frame: TWebpFrame;
  IsComplete: Boolean;
begin
  { there can be only one }
  if (FFrameCount > 0) or IsTooLarge(kChunkHeader) then
    Exit(kError);
  if Left < kChunkHeader then
    Exit(kMore);
  Frame := Default(TWebpFrame);
  Result := ReadFrame(Frame, 1, 0, IsComplete);
  { there is something wrong, or nothing }
  if (Result = kError) or (Frame.Number = 0) then
    Exit;
  if not HasAlpha and (Frame.Alpha <> nil) then
  begin
    { it isn't meant }
    Frame.Alpha := nil;
    Frame.AlphaSize := 0;
    Frame.HasAlpha := False;
  end;
  { the short form has no size but that of the picture }
  if not FIsExtended then
  begin
    FWidth := Frame.Width;
    FHeight := Frame.Height;
    if Frame.HasAlpha then
      FFlags := FFlags or kAlphaFlag;
  end;
  if not AddFrame(Frame, IsComplete) then
    Result := kError;
end;

{ one picture of an animation }
function TWebpDemuxer.ReadAnimated(Size: Int64): TState;
var
  Frame: TWebpFrame;
  Start: SizeInt;
  IsComplete: Boolean;
begin
  { its header must be there in full }
  if IsTooLarge(kFrameSize) or (Size < kFrameSize) then
    Exit(kError);
  if Left < kFrameSize then
    Exit(kMore);
  Frame := Default(TWebpFrame);
  { where it is, in steps of two pixels, and how large }
  Frame.X := 2 * Number(FPosition, 3);
  Frame.Y := 2 * Number(FPosition + 3, 3);
  Frame.Width := Number(FPosition + 6, 3) + 1;
  Frame.Height := Number(FPosition + 9, 3) + 1;
  { how long it is to be seen, and how it is put over the one before }
  Frame.Duration := Number(FPosition + 12, 3);
  Frame.IsCleared := FData[FPosition + 15] and 1 <> 0;
  Frame.IsOver := FData[FPosition + 15] and 2 = 0;
  Inc(FPosition, kFrameSize);
  { this is more than any picture may have }
  if Int64(Frame.Width) * Frame.Height >= kLargestArea then
    Exit(kError);
  Start := FPosition;
  Result := ReadFrame(Frame, FFrameCount + 1, Size - kFrameSize, IsComplete);
  { it may not be longer than its piece }
  if FPosition - Start > Size - kFrameSize then
    Result := kError;
  if (Result <> kError) and IsAnimated and (Frame.Number > 0) then
    if not AddFrame(Frame, IsComplete) then
      Result := kError;
end;

{ all that comes after the header of the longer form }
function TWebpDemuxer.ReadChunks: TState;
var
  Chunk: LongWord;
  Size, Padded: Int64;
  HasAnimation: Boolean;

  { a piece that is not needed. The colour profile is kept }
  procedure Skip;
  begin
    if Padded <= Left then
    begin
      if (Chunk = kProfile) and (FFlags and kProfileFlag <> 0) and (FProfile = nil) then
        FProfile := Copy(FData, FPosition, Size);
      Inc(FPosition, Padded);
    end
    else
      Result := kMore;
  end;

begin
  Result := kOk;
  HasAnimation := False;
  repeat
    { what it is, and how long }
    Chunk := Tag(FPosition);
    Size := Number(FPosition + 4, 4);
    Inc(FPosition, kChunkHeader);
    if Size > kLargestChunk then
      Exit(kError);
    Padded := Size + Size and 1;
    if IsTooLarge(Padded) then
      Exit(kError);
    case Chunk of
      { the header cannot come twice }
      kExtended:
        Exit(kError);
      { one picture, which an animation cannot have like this }
      kAlpha, kLossy, kLossless:
        begin
          if HasAnimation or IsAnimated then
            Exit(kError);
          Dec(FPosition, kChunkHeader);
          Result := ReadSingle;
        end;
      { the header of the animation }
      kAnimation:
        begin
          { a colour, and how often it is repeated }
          if Padded < 6 then
            Exit(kError);
          if Left >= 6 then
            FPlays := Number(FPosition + 4, 2);
          Skip;
          HasAnimation := True;
        end;
      { one of its pictures }
      kAnimationFrame:
        begin
          if not HasAnimation then
            Exit(kError);
          Result := ReadAnimated(Padded);
        end;
    { profiles, Exif and whatever else there may be }
    else
      Skip;
    end;
    { the end of the file }
    if FPosition = FRiffEnd then
      Break;
    if (Result = kOk) and (Left < kChunkHeader) then
      Result := kMore;
  until Result <> kOk;
end;

{ the longer header: what there is, and how large it all is }
function TWebpDemuxer.ReadExtended: TState;
var
  Size: Int64;
begin
  if Left < kChunkHeader then
    Exit(kMore);
  FIsExtended := True;
  Size := Number(FPosition + 4, 4);
  Inc(FPosition, kChunkHeader);
  { it may have more in it than is known, but not less }
  if (Size > kLargestChunk) or (Size < kExtendedSize) then
    Exit(kError);
  FHasMore := Size > kExtendedSize;
  Size := Size + Size and 1;
  if IsTooLarge(Size) then
    Exit(kError);
  if Left < Size then
    Exit(kMore);
  { the flags, and the size less 1 in three bytes each }
  FFlags := FData[FPosition];
  FWidth := Number(FPosition + 4, 3) + 1;
  FHeight := Number(FPosition + 7, 3) + 1;
  if Int64(FWidth) * FHeight >= kLargestArea then
    Exit(kError);
  Inc(FPosition, Size);
  { at least one piece must follow }
  if IsTooLarge(kChunkHeader) then
    Exit(kError);
  if Left < kChunkHeader then
    Exit(kMore);
  Result := ReadChunks;
end;

function TWebpDemuxer.Read: Boolean;
var
  Size: Int64;
  State: TState;
begin
  Result := False;
  { RIFF, the length, and WEBP }
  if (FEnd < kRiffHeader + kChunkHeader) or (Tag(0) <> kRiff) or (Tag(8) <> kWebp) then
    Exit;
  Size := Number(4, 4);
  if (Size < kChunkHeader) or (Size > kLargestChunk) then
    Exit;
  { what comes after its own end does not count }
  FRiffEnd := Size + kChunkHeader;
  if FEnd > FRiffEnd then
    FEnd := FRiffEnd;
  FPosition := kRiffHeader;
  FFramesFit := True;
  State := kError;
  { less than a chunk may be left if the size is wrong }
  if FRiffEnd >= kRiffHeader + 4 then
    { the first piece tells the kind }
    case Tag(FPosition) of
      kLossy, kLossless: State := ReadSingle;
      kExtended: State := ReadExtended;
    end;
  { all must be right, as a browser shows nothing of a broken animation }
  Result := (State = kOk) and (FFrameCount > 0) and FFramesFit and not FFrameIsIncomplete;
  { the header of an ordinary one is read a second time, which is stricter }
  if FIsExtended then
    Result := Result and (FFlags and not kAllFlags = 0) and (IsAnimated or HasAlpha or not FHasMore);
end;

end.
