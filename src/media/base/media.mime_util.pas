{ media.mime_util - whether films and sounds of a type can be played. In place of media/base/mime_util_internal.cc of
  Chromium 150. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: it says what Chromium with all its codecs says on a computer without help from its graphics
  card. What is known is a short list of patterns, not all profiles and levels one by one. }
unit media.mime_util;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  TMediaSupport = (kNo, kMaybe, kProbably);

{ Kind: such as video/webm. HasCodecs: whether anything is said of them; Codecs: with commas between them }
function MediaSupportOf(const Kind: RawByteString; HasCodecs: Boolean; const Codecs: RawByteString): TMediaSupport;

implementation

uses
  SysUtils;

type
  { how a codec is written: exactly, or with something after that }
  TContainer = record
    Kind: RawByteString;
    { with spaces around each }
    Codecs: RawByteString;
    { there is only one, and it need not be said }
    IsClear: Boolean;
  end;

const
  kSoundOfMP4 = ' mp4a mp3 flac opus ac-4 ';
  kFilmOfMP4 = ' avc1 avc3 mp4a mp3 flac opus vp09 av01 ';
  kFilmOfWebM = ' vp8 vp8.0 vp9 vp9.0 vp09 av01 opus vorbis ';
  kContainers: array[0..21] of TContainer = (
    (Kind: 'audio/wav'; Codecs: ' 1 '; IsClear: False), (Kind: 'audio/x-wav'; Codecs: ' 1 '; IsClear: False),
    (Kind: 'audio/webm'; Codecs: ' opus vorbis '; IsClear: False),
    (Kind: 'video/webm'; Codecs: kFilmOfWebM; IsClear: False),
    (Kind: 'audio/ogg'; Codecs: ' opus vorbis flac '; IsClear: False),
    (Kind: 'video/ogg'; Codecs: ' opus vorbis flac '; IsClear: False),
    (Kind: 'application/ogg'; Codecs: ' opus vorbis flac '; IsClear: False),
    (Kind: 'audio/flac'; Codecs: ''; IsClear: True), (Kind: 'audio/mpeg'; Codecs: ' mp3 '; IsClear: True),
    (Kind: 'audio/mp3'; Codecs: ''; IsClear: True), (Kind: 'audio/x-mp3'; Codecs: ''; IsClear: True),
    (Kind: 'audio/aac'; Codecs: ''; IsClear: True), (Kind: 'audio/mp4'; Codecs: kSoundOfMP4; IsClear: False),
    (Kind: 'audio/x-m4a'; Codecs: kSoundOfMP4; IsClear: False),
    (Kind: 'video/mp4'; Codecs: kFilmOfMP4; IsClear: False), (Kind: 'video/x-m4v'; Codecs: kFilmOfMP4; IsClear: False),
    (Kind: 'video/3gpp'; Codecs: kFilmOfMP4; IsClear: False),
    (Kind: 'video/x-matroska'; Codecs: kFilmOfWebM; IsClear: False),
    (Kind: 'application/x-mpegurl'; Codecs: kFilmOfMP4; IsClear: False),
    (Kind: 'application/vnd.apple.mpegurl'; Codecs: kFilmOfMP4; IsClear: False),
    (Kind: 'audio/mpegurl'; Codecs: kFilmOfMP4; IsClear: False),
    (Kind: 'audio/x-mpegurl'; Codecs: kFilmOfMP4; IsClear: False));

{ Whether all of it could be a number in hexadecimal. }
function IsHex(const S: RawByteString): Boolean;
var
  C: AnsiChar;
begin
  for C in S do
    if not (C in ['0'..'9', 'a'..'f', 'A'..'F']) then
      Exit(False);
  Result := True;
end;

{ The rest of the name says which profile and level it is, for example avc1.42E01E. With that Chromium can promise to
  play it ("probably"); a bare avc1 only gets a "maybe". }
function SupportOfCodec(const Codec, Name: RawByteString): TMediaSupport;
var
  Rest: RawByteString;
begin
  Rest := Copy(Codec, Length(Name) + 2, Length(Codec));
  if (Name = 'avc1') or (Name = 'avc3') then
  begin
    if (Length(Rest) = 6) and IsHex(Rest) then
      Exit(TMediaSupport.kProbably);
    { it does not say which profile }
    if (Rest = '') and (Pos('.', Codec) = 0) then
      Exit(TMediaSupport.kMaybe);
    Exit(TMediaSupport.kNo);
  end;
  if Name = 'mp4a' then
  begin
    Rest := LowerCase(Rest);
    if (Rest = '40') or (Rest = '') then
      Exit(TMediaSupport.kMaybe);
    { The object types of MPEG: 40.2 is AAC as nearly everybody has it, 66 to 68 are AAC of MPEG-2, 69 and 6b are MP3. }
    if (Rest = '66') or (Rest = '67') or (Rest = '68') or (Rest = '69') or (Rest = '6b') or (Rest = '40.2')
      or (Rest = '40.02') or (Rest = '40.5') or (Rest = '40.05') or (Rest = '40.29') or (Rest = '40.42') then
      Exit(TMediaSupport.kProbably);
    Exit(TMediaSupport.kNo);
  end;
  if (Name = 'vp09') or (Name = 'av01') then
  begin
    if Length(Rest) >= 8 then
      Exit(TMediaSupport.kProbably);
    Exit(TMediaSupport.kNo);
  end;
  Result := TMediaSupport.kProbably;
end;

{ canPlayType(). The answer is that of Chromium, no matter whether BLAISE can play it yet: pages choose by it which file
  they give us. One unknown codec in the list spoils it all, and the least certain one decides. }
function MediaSupportOf(const Kind: RawByteString; HasCodecs: Boolean; const Codecs: RawByteString): TMediaSupport;
var
  C: TContainer;
  Rest, Codec, Name: RawByteString;
  Found: TMediaSupport;
  HasAny: Boolean;
  Comma: SizeInt;
begin
  for C in kContainers do
    if C.Kind = Kind then
    begin
      Result := TMediaSupport.kProbably;
      HasAny := False;
      if HasCodecs and (Trim(Codecs) <> '') then
      begin
        Rest := Codecs + ',';
        while Rest <> '' do
        begin
          Comma := Pos(',', Rest);
          Codec := Trim(Copy(Rest, 1, Comma - 1));
          Rest := Copy(Rest, Comma + 1, Length(Rest));
          Name := Codec;
          HasAny := True;
          if Pos(' ' + Name + ' ', C.Codecs) = 0 then
          begin
            if Pos('.', Name) > 0 then
              Name := Copy(Name, 1, Pos('.', Name) - 1);
            { These have nothing after a point, so with a point they are something else. }
            if (Pos(' ' + Name + ' ', C.Codecs) = 0) or (Name = '1') or (Name = 'vp8') or (Name = 'vp9')
              or (Name = 'opus') or (Name = 'vorbis') or (Name = 'flac') or (Name = 'mp3') then
              Exit(TMediaSupport.kNo);
          end;
          Found := SupportOfCodec(Codec, Name);
          if Found < Result then
            Result := Found;
        end;
      end;
      if not HasAny and not C.IsClear then
        Result := TMediaSupport.kMaybe;
      Exit;
    end;
  Result := TMediaSupport.kNo;
end;

end.
