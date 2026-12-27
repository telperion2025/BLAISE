{ media.file_info - what a file with a film or a sound says about itself: how long it is, what is in it, how large its
  pictures are. In place of FFmpeg, which Chromium 150 asks through media/filters/ffmpeg_demuxer.cc. Written for BLAISE,
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here: nothing is decoded. WebM, MP4, Ogg, WAV and MP3 are known. A file that says nothing about how
  long it is gets the time of its last block. }
unit media.file_info;

{$mode delphi}{$H+}

interface

type
  TMediaFileInfo = record
    { in seconds; 0 if that could not be found out }
    Duration: Double;
    HasAudio, HasVideo: Boolean;
    { of the first film in it, as they are to be shown }
    Width, Height: LongInt;
  end;

{ False if it is nothing known, or nothing is in it }
function ReadMediaFileInfo(const Data: RawByteString; out Info: TMediaFileInfo): Boolean;

implementation

uses
  SysUtils, media.mpeg_audio;

type
  TReader = record
    Data: RawByteString;
    Info: TMediaFileInfo;
    { of WebM: nanoseconds in one unit, and the time of the last block in units }
    Scale: Double;
    LastTime: Double;
    ClusterTime: Double;
    { from 1. 0 beyond the end }
    function At(I: SizeInt): Byte; inline;
    function Whole(I: SizeInt; Count: LongInt): QWord;
    function Letters(I: SizeInt): RawByteString;
    { of an element of WebM: the number at I, which then is behind it. IsSize: without the bit that tells its length }
    function VarInt(var I: SizeInt; IsSize: Boolean; out Value: Int64): Boolean;
    procedure ReadTrack(I, Stop: SizeInt);
    procedure ReadVideo(I, Stop: SizeInt);
    procedure ReadElements(I, Stop: SizeInt);
    procedure ReadWebM;
    procedure ReadBoxes(I, Stop: SizeInt; Depth: LongInt);
    procedure ReadOgg;
    procedure ReadWave;
  end;

const
  { elements of WebM }
  kSegment = $18538067;
  kInfoElement = $1549A966;
  kTimecodeScale = $2AD7B1;
  kDurationElement = $4489;
  kTracks = $1654AE6B;
  kTrackEntry = $AE;
  kTrackType = $83;
  kVideoElement = $E0;
  kPixelWidth = $B0;
  kPixelHeight = $BA;
  kDisplayWidth = $54B0;
  kDisplayHeight = $54BA;
  kDisplayUnit = $54B2;
  kCluster = $1F43B675;
  kClusterTime = $E7;
  kSimpleBlock = $A3;
  kBlockGroup = $A0;
  kBlock = $A1;

function TReader.At(I: SizeInt): Byte;
begin
  if (I >= 1) and (I <= Length(Data)) then
    Result := Ord(Data[I])
  else
    Result := 0;
end;

function TReader.Whole(I: SizeInt; Count: LongInt): QWord;
begin
  Result := 0;
  while Count > 0 do
  begin
    Result := Result shl 8 or At(I);
    Inc(I);
    Dec(Count);
  end;
end;

function TReader.Letters(I: SizeInt): RawByteString;
begin
  Result := Copy(Data, I, 4);
end;

function DoubleOf(Bits: QWord): Double;
begin
  Move(Bits, Result, SizeOf(Result));
end;

function SingleOf(Bits: LongWord): Single;
begin
  Move(Bits, Result, SizeOf(Result));
end;

function TReader.VarInt(var I: SizeInt; IsSize: Boolean; out Value: Int64): Boolean;
var
  Count: LongInt;
  First: Byte;
begin
  Value := 0;
  First := At(I);
  if First = 0 then
    Exit(False);
  Count := 1;
  while First and ($100 shr Count) = 0 do
    Inc(Count);
  Value := Int64(Whole(I, Count));
  if IsSize then
  begin
    Value := Value and ((Int64(1) shl (7 * Count)) - 1);
    if Value = (Int64(1) shl (7 * Count)) - 1 then
      { it goes on until its parent ends }
      Value := High(Int64);
  end;
  Inc(I, Count);
  Result := True;
end;

procedure TReader.ReadVideo(I, Stop: SizeInt);
var
  Id, Size, Value, Units, ShownWidth, ShownHeight: Int64;
begin
  Units := 0;
  ShownWidth := 0;
  ShownHeight := 0;
  while (I < Stop) and VarInt(I, False, Id) and VarInt(I, True, Size) and (Size <= Stop - I) do
  begin
    if Size <= 8 then
      Value := Int64(Whole(I, Size))
    else
      Value := 0;
    case Id of
      kPixelWidth: Info.Width := Value;
      kPixelHeight: Info.Height := Value;
      kDisplayWidth: ShownWidth := Value;
      kDisplayHeight: ShownHeight := Value;
      kDisplayUnit: Units := Value;
    end;
    Inc(I, Size);
  end;
  if (Units = 0) and (ShownWidth > 0) and (ShownHeight > 0) then
  begin
    Info.Width := ShownWidth;
    Info.Height := ShownHeight;
  end;
end;

procedure TReader.ReadTrack(I, Stop: SizeInt);
var
  Id, Size: Int64;
begin
  while (I < Stop) and VarInt(I, False, Id) and VarInt(I, True, Size) and (Size <= Stop - I) do
  begin
    if Id = kTrackType then
      case Whole(I, Size) of
        1: Info.HasVideo := True;
        2: Info.HasAudio := True;
      end
    else if (Id = kVideoElement) and (Info.Width = 0) then
      ReadVideo(I, I + Size);
    Inc(I, Size);
  end;
end;

procedure TReader.ReadElements(I, Stop: SizeInt);
var
  Id, Size, Track: Int64;
  Place: SizeInt;
  Time: Double;
begin
  while (I < Stop) and VarInt(I, False, Id) and VarInt(I, True, Size) do
  begin
    if Size > Stop - I then
      Size := Stop - I;
    case Id of
      kSegment, kInfoElement, kTracks, kBlockGroup: ReadElements(I, I + Size);
      kCluster:
      begin
        ClusterTime := 0;
        ReadElements(I, I + Size);
      end;
      kTrackEntry: ReadTrack(I, I + Size);
      kTimecodeScale: Scale := Whole(I, Size);
      kDurationElement:
        if Size = 8 then
          Info.Duration := DoubleOf(Whole(I, 8))
        else if Size = 4 then
          Info.Duration := SingleOf(Whole(I, 4));
      kClusterTime: ClusterTime := Whole(I, Size);
      kSimpleBlock, kBlock:
      begin
        Place := I;
        if VarInt(Place, True, Track) then
        begin
          Time := ClusterTime + SmallInt(Whole(Place, 2));
          if Time > LastTime then
            LastTime := Time;
        end;
      end;
    end;
    Inc(I, Size);
  end;
end;

procedure TReader.ReadWebM;
begin
  Scale := 1000000;
  ReadElements(1, Length(Data) + 1);
  if Info.Duration <= 0 then
    Info.Duration := LastTime;
  Info.Duration := Info.Duration * Scale / 1000000000;
end;

{ of MP4 }
procedure TReader.ReadBoxes(I, Stop: SizeInt; Depth: LongInt);
var
  Size: Int64;
  Head, First, Units: LongInt;
  Kind: RawByteString;
  Duration: Double;

  { a number of 32 bits, or of 64 in the newer kind of box }
  function DurationAt(Place: SizeInt): Double;
  begin
    if At(First) = 1 then
      Result := Whole(Place, 8)
    else if Whole(Place, 4) = $FFFFFFFF then
      Result := 0
    else
      Result := Whole(Place, 4);
  end;

begin
  while I + 8 <= Stop do
  begin
    Size := Whole(I, 4);
    Kind := Letters(I + 4);
    Head := 8;
    if Size = 1 then
    begin
      Size := Int64(Whole(I + 8, 8));
      Head := 16;
    end
    else if Size = 0 then
      Size := Stop - I;
    if (Size < Head) or (Size > Stop - I) then
      Exit;
    First := I + Head;
    if ((Kind = 'moov') or (Kind = 'trak') or (Kind = 'mdia') or (Kind = 'mvex')) and (Depth < 8) then
      ReadBoxes(First, I + Size, Depth + 1)
    else if Kind = 'mvhd' then
    begin
      if At(First) = 1 then
      begin
        Units := Whole(First + 20, 4);
        Duration := DurationAt(First + 24);
      end
      else
      begin
        Units := Whole(First + 12, 4);
        Duration := DurationAt(First + 16);
      end;
      if Units > 0 then
      begin
        Scale := Units;
        Info.Duration := Duration / Scale;
      end;
    end
    else if (Kind = 'mehd') and (Info.Duration = 0) and (Scale > 0) then
      Info.Duration := DurationAt(First + 4) / Scale
    else if (Kind = 'tkhd') and (Info.Width = 0) then
    begin
      Info.Width := Whole(I + Size - 8, 2);
      Info.Height := Whole(I + Size - 4, 2);
      { turned by a quarter }
      if (Whole(I + Size - 44, 4) = 0) and (Whole(I + Size - 40, 4) <> 0) then
      begin
        Units := Info.Width;
        Info.Width := Info.Height;
        Info.Height := Units;
      end;
    end
    else if Kind = 'hdlr' then
      if Letters(First + 8) = 'vide' then
        Info.HasVideo := True
      else if Letters(First + 8) = 'soun' then
        Info.HasAudio := True;
    Inc(I, Size);
  end;
end;

procedure TReader.ReadOgg;
var
  I: SizeInt;
  Rate, Skipped, Segments, K, Size: LongInt;
  Position, Last: Int64;
begin
  Rate := 0;
  Skipped := 0;
  Last := 0;
  I := 1;
  while Letters(I) = 'OggS' do
  begin
    { this is written with the lowest byte first }
    Position := Int64(SwapEndian(Whole(I + 6, 8)));
    if Position > Last then
      Last := Position;
    Segments := At(I + 26);
    Size := 27 + Segments;
    for K := 0 to Segments - 1 do
      Inc(Size, At(I + 27 + K));
    if Rate = 0 then
    begin
      K := I + 27 + Segments;
      if Copy(Data, K, 7) = #1'vorbis' then
        Rate := SwapEndian(LongWord(Whole(K + 12, 4)))
      else if Copy(Data, K, 8) = 'OpusHead' then
      begin
        Rate := 48000;
        Skipped := At(K + 10) or At(K + 11) shl 8;
      end;
    end;
    Inc(I, Size);
  end;
  Info.HasAudio := Rate > 0;
  if Rate > 0 then
    Info.Duration := (Last - Skipped) / Rate;
end;

procedure TReader.ReadWave;
var
  I, Size: SizeInt;
  Speed: LongWord;
begin
  I := 13;
  Speed := 0;
  while I + 8 <= Length(Data) do
  begin
    Size := SwapEndian(LongWord(Whole(I + 4, 4)));
    if Letters(I) = 'fmt ' then
      Speed := SwapEndian(LongWord(Whole(I + 16, 4)))
    else if (Letters(I) = 'data') and (Speed > 0) then
    begin
      if Size > Length(Data) - I - 7 then
        Size := Length(Data) - I - 7;
      Info.HasAudio := True;
      Info.Duration := Size / Speed;
      Exit;
    end;
    Inc(I, 8 + Size + Size and 1);
  end;
end;

function ReadMediaFileInfo(const Data: RawByteString; out Info: TMediaFileInfo): Boolean;
var
  R: TReader;
  Bytes: TBytes;
begin
  R := Default(TReader);
  R.Data := Data;
  if R.Whole(1, 4) = $1A45DFA3 then
    R.ReadWebM
  else if R.Letters(5) = 'ftyp' then
    R.ReadBoxes(1, Length(Data) + 1, 0)
  else if R.Letters(1) = 'OggS' then
    R.ReadOgg
  else if (R.Letters(1) = 'RIFF') and (R.Letters(9) = 'WAVE') then
    R.ReadWave
  else if Data <> '' then
  begin
    SetLength(Bytes, Length(Data));
    Move(Data[1], Bytes[0], Length(Data));
    R.Info.HasAudio := MpegAudioDuration(Bytes, R.Info.Duration);
  end;
  Info := R.Info;
  if not Info.HasVideo then
  begin
    Info.Width := 0;
    Info.Height := 0;
  end;
  Result := Info.HasAudio or Info.HasVideo;
end;

end.
