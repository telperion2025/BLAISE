{ media.mpeg_audio - how long a sound in an MP3 file is. After Chromium 150's media/formats/mpeg/: the head of a frame
  as in mpeg1_audio_stream_parser.cc, and tags at the beginning as in mpeg_audio_stream_parser_base.cc. Copyright 2014
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: Chromium asks FFmpeg, which believes the number of frames that the first frame may tell. Here
  the frames are counted. }
unit media.mpeg_audio;

{$mode delphi}{$H+}

interface

uses
  SysUtils;

{ in seconds. False if it is no such file }
function MpegAudioDuration(const Data: TBytes; out Duration: Double): Boolean;

implementation

const
  { of the head of a frame, which is 4 bytes with all that is needed }
  kHeaderSize = 4;
  { of the head of an ID3 tag }
  kID3HeaderSize = 10;
  { version and layer, as they are in the head of a frame }
  kVersion1 = 3;
  kVersionReserved = 1;
  kLayer1 = 3;
  kLayer3 = 1;
  kLayerReserved = 0;
  { by version and layer, the column in kBitrates }
  kVersionLayerMap: array[0..3, 0..3] of Byte = ((5, 4, 4, 3), (5, 5, 5, 5), (5, 4, 4, 3), (5, 2, 1, 0));
  { in thousands of bits a second. Neither the first nor the last row can be used: one leaves the rate open, the other
    is forbidden }
  kBitrates: array[0..15, 0..5] of Word = (
    (0, 0, 0, 0, 0, 0), (32, 32, 32, 32, 8, 0), (64, 48, 40, 48, 16, 0), (96, 56, 48, 56, 24, 0),
    (128, 64, 56, 64, 32, 0), (160, 80, 64, 80, 40, 0), (192, 96, 80, 96, 48, 0), (224, 112, 96, 112, 56, 0),
    (256, 128, 112, 128, 64, 0), (288, 160, 128, 144, 80, 0), (320, 192, 160, 160, 96, 0),
    (352, 224, 192, 176, 112, 0), (384, 256, 224, 192, 128, 0), (416, 320, 256, 224, 144, 0),
    (448, 384, 320, 256, 160, 0), (0, 0, 0, 0, 0, 0));
  { by the index in the head, and version }
  kSampleRates: array[0..3, 0..3] of Word = ((11025, 0, 22050, 44100), (12000, 0, 24000, 48000),
    (8000, 0, 16000, 32000), (0, 0, 0, 0));

type
  TFrameHeader = record
    { the last one with its head, so that the next frame can be found }
    SampleRate, SampleCount, FrameSize: LongInt;
    { does it hold no sound, but tell something about the file? }
    IsMetadata: Boolean;
  end;

{ reads the head of the frame at Start. False if there is none, and then the sound has ended }
function ParseHeader(const Data: TBytes; Start: SizeInt; out Header: TFrameHeader): Boolean;
var
  Version, Layer, Bitrate, Tag: LongInt;
  IsPadded, IsMono: Boolean;
begin
  Header := Default(TFrameHeader);
  { a frame begins with eleven bits that are set }
  if (Start + kHeaderSize > Length(Data)) or (Data[Start] <> $FF) or (Data[Start + 1] and $E0 <> $E0) then
    Exit(False);
  Version := Data[Start + 1] shr 3 and 3;
  Layer := Data[Start + 1] shr 1 and 3;
  if (Version = kVersionReserved) or (Layer = kLayerReserved) then
    Exit(False);
  Bitrate := kBitrates[Data[Start + 2] shr 4, kVersionLayerMap[Version, Layer]];
  Header.SampleRate := kSampleRates[Data[Start + 2] shr 2 and 3, Version];
  if (Bitrate = 0) or (Header.SampleRate = 0) then
    Exit(False);
  { one more unit, so that on the average the rate is what it should be }
  IsPadded := Data[Start + 2] and 2 <> 0;
  IsMono := Data[Start + 3] shr 6 = 3;
  { how many samples there are, for each of the two sides }
  if Layer = kLayer1 then
    Header.SampleCount := 384
  else if (Layer = kLayer3) and (Version <> kVersion1) then
    Header.SampleCount := 576
  else
    Header.SampleCount := 1152;
  if Layer = kLayer1 then
  begin
    { Layer I counts in units of 4 bytes, the others in bytes }
    Header.FrameSize := 4 * (12 * Bitrate * 1000 div Header.SampleRate);
    if IsPadded then
      Inc(Header.FrameSize, 4);
  end
  else
  begin
    { bits by 8, for as long as the samples take }
    Header.FrameSize := Header.SampleCount div 8 * Bitrate * 1000 div Header.SampleRate;
    if IsPadded then
      Inc(Header.FrameSize);
  end;
  Result := True;
  { only Layer III has such a frame }
  if Layer <> kLayer3 then
    Exit;
  { Xing or Info, after what a frame without sound has there }
  if Version = kVersion1 then
    Tag := 32
  else
    Tag := 17;
  { with one side there is less to tell about: 17 and 9 }
  if IsMono then
    Tag := (Tag + 2) div 2;
  Inc(Tag, kHeaderSize);
  { it would be outside of the frame, or of the file }
  if (Tag + 4 > Header.FrameSize) or (Start + Tag + 4 > Length(Data)) then
    Exit;
  Inc(Tag, Start);
  Header.IsMetadata := (Data[Tag] = Ord('X')) and (Data[Tag + 1] = Ord('i')) and (Data[Tag + 2] = Ord('n'))
    and (Data[Tag + 3] = Ord('g')) or (Data[Tag] = Ord('I')) and (Data[Tag + 1] = Ord('n'))
    and (Data[Tag + 2] = Ord('f')) and (Data[Tag + 3] = Ord('o'));
end;

{ where the sound begins }
function EndOfTags(const Data: TBytes): SizeInt;
var
  Size: SizeInt;
begin
  Result := 0;
  { there may be more than one, each with ID3 in front }
  while (Result + kID3HeaderSize <= Length(Data)) and (Data[Result] = Ord('I')) and (Data[Result + 1] = Ord('D'))
    and (Data[Result + 2] = Ord('3')) do
  begin
    { of each byte only 7 bits count }
    Size := (Data[Result + 6] and $7F) shl 21 or (Data[Result + 7] and $7F) shl 14
      or (Data[Result + 8] and $7F) shl 7 or Data[Result + 9] and $7F;
    { the same again at the end }
    if Data[Result + 5] and $10 <> 0 then
      Inc(Size, kID3HeaderSize);
    Inc(Result, kID3HeaderSize + Size);
  end;
end;

function MpegAudioDuration(const Data: TBytes; out Duration: Double): Boolean;
var
  Header: TFrameHeader;
  Place: SizeInt;
begin
  Duration := 0;
  Place := EndOfTags(Data);
  Result := False;
  { from frame to frame, without a look into them }
  while ParseHeader(Data, Place, Header) do
  begin
    Result := True;
    { a frame that only tells something is not heard }
    if not Header.IsMetadata then
      Duration := Duration + Header.SampleCount / Double(Header.SampleRate);
    Inc(Place, Header.FrameSize);
  end;
end;

end.
