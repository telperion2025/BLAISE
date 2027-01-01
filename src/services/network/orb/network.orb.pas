{ network.orb - Opaque Response Blocking: which answers a page never gets to see, although it may ask for them. After
  Chromium 150.0.7871.323: services/network/orb/orb_impl.*, orb_mimetypes.*, orb_sniffers.*, and the numbers of
  pictures, sounds and films from net/base/mime_sniffer.cc. Copyright 2012-2025 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A page may use pictures, scripts and style sheets of every other site, with the cookies of the person, and no script
  can read them. But whoever has got hold of the page process can read all of its memory. He would only have to write
  <img src="https://bank.example/account.json">. So the browser looks at each such answer before the page process gets
  it. What is neither a picture nor a sound, a film, a style sheet or a script stays outside.

  What is different here: the answer is there as a whole when this looks at it, so there is only one question, and
  nothing that is still undecided. The first 1024 bytes are looked at, as in the original. }
unit network.orb;

{$mode delphi}{$H+}

interface

uses
  blink.fetcher;

{ Is it to be kept from a page of another origin? The caller has made sure that it is one, and that the other side has
  not agreed to be read. MediaUrls: from which addresses films and sounds have come before, whose middle may be asked
  for; a new one is added }
function BlocksOpaqueResponse(const Answer: TFetched; var MediaUrls: TArray<RawByteString>): Boolean;

{ the parts of it, for tests }
type
  TMimeKind = (kHtml, kXml, kJson, kPlain, kOthers, kNeverSniffed);

function KindOfMimeType(const Kind: RawByteString): TMimeKind;
function LooksLikeHtml(const Data: RawByteString): Boolean;
function LooksLikeXml(const Data: RawByteString): Boolean;
{ JSON, or something that begins in a way that keeps others from running it as a script }
function LooksLikeData(const Data: RawByteString): Boolean;

implementation

uses
  SysUtils, StrUtils;

const
  kBytesToSniff = 1024;
  { as many as are remembered }
  kMostMediaUrls = 100;

{ --- what the header says --- }

const
  kNever: array[0..30] of RawByteString = (
    { archives }
    'application/gzip', 'application/x-gzip', 'application/x-protobuf', 'application/zip',
    'text/event-stream',
    { what people write in an office }
    'application/msexcel', 'application/mspowerpoint', 'application/msword', 'application/msword-template',
    'application/pdf', 'application/vnd.ces-quickpoint', 'application/vnd.ces-quicksheet',
    'application/vnd.ces-quickword', 'application/vnd.ms-excel', 'application/vnd.ms-excel.sheet.macroenabled.12',
    'application/vnd.ms-powerpoint', 'application/vnd.ms-powerpoint.presentation.macroenabled.12',
    'application/vnd.ms-word', 'application/vnd.ms-word.document.12',
    'application/vnd.ms-word.document.macroenabled.12', 'application/vnd.msword',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'application/vnd.openxmlformats-officedocument.presentationml.template',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.template',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.template',
    'application/vnd.presentation-openxml', 'application/vnd.presentation-openxmlm',
    'application/vnd.spreadsheet-openxml', 'application/vnd.wordprocessing-openxml');
  kNeverToo: array[0..2] of RawByteString = ('text/csv', 'multipart/signed', 'multipart/byteranges');

function KindOfMimeType(const Kind: RawByteString): TMimeKind;
var
  I: LongInt;
begin
  if (Kind = 'image/svg+xml') or (Kind = 'application/dash+xml') then Exit(kOthers);
  if Kind = 'text/html' then Exit(kHtml);
  if (Kind = 'application/json') or (Kind = 'text/json') or (Kind = 'application/json+protobuf') or
    AnsiEndsStr('+json', Kind) then Exit(kJson);
  if (Kind = 'application/xml') or (Kind = 'text/xml') or AnsiEndsStr('+xml', Kind) then Exit(kXml);
  if Kind = 'text/plain' then Exit(kPlain);
  for I := 0 to High(kNever) do
    if kNever[I] = Kind then Exit(kNeverSniffed);
  for I := 0 to High(kNeverToo) do
    if kNeverToo[I] = Kind then Exit(kNeverSniffed);
  Result := kOthers;
end;

function IsAudioOrVideo(const Kind: RawByteString): Boolean;
begin
  Result := AnsiStartsStr('audio/', Kind) or AnsiStartsStr('video/', Kind) or (Kind = 'application/ogg') or
    (Kind = 'application/dash+xml') or (Kind = 'application/vnd.apple.mpegurl') or (Kind = 'text/vtt');
end;

{ --- what the bytes say --- }

type
  TSignature = record
    { a dot stands for any byte }
    Bytes: RawByteString;
    IsMedia: Boolean;
  end;

const
  { Pictures, and sounds and films. The original says for each what it is; here it is enough which of the two. }
  kSignatures: array[0..33] of TSignature = (
    (Bytes: 'GIF87a'; IsMedia: False),
    (Bytes: 'GIF89a'; IsMedia: False),
    (Bytes: #$89'PNG'#13#10#$1A#10; IsMedia: False),
    (Bytes: #$FF#$D8#$FF; IsMedia: False),
    (Bytes: 'BM'; IsMedia: False),
    (Bytes: 'RIFF....WEBPVP'; IsMedia: False),
    (Bytes: '#define'; IsMedia: False),
    (Bytes: #0#0#1#0; IsMedia: False),
    { those from cameras }
    (Bytes: 'II'#$2A#0#$10#0#0#0'CR'; IsMedia: False),
    (Bytes: 'II'#$1A#0#0#0'HEAPCCDR'; IsMedia: False),
    (Bytes: #0'MRM'; IsMedia: False),
    (Bytes: 'MMOR'; IsMedia: False),
    (Bytes: 'IIRO'; IsMedia: False),
    (Bytes: 'IIRS'; IsMedia: False),
    (Bytes: 'FUJIFILMCCD-RAW '; IsMedia: False),
    (Bytes: 'IIU'#0#8#0#0#0; IsMedia: False),
    (Bytes: 'IIU'#0#$18#0#0#0; IsMedia: False),
    (Bytes: 'MMMMRaw'; IsMedia: False),
    (Bytes: 'FOVb'; IsMedia: False),
    (Bytes: 'II*'; IsMedia: False),
    (Bytes: 'I I'; IsMedia: False),
    (Bytes: 'MM'#0'*'; IsMedia: False),
    { sounds and films }
    (Bytes: 'RIFF....WAVEfmt '; IsMedia: True),
    (Bytes: 'RIFF....AVI LIST'; IsMedia: True),
    (Bytes: 'OggS'#0; IsMedia: True),
    (Bytes: '....ftyp'; IsMedia: True),
    (Bytes: '....moov'; IsMedia: True),
    (Bytes: 'FLV'; IsMedia: True),
    (Bytes: 'fLaC'; IsMedia: True),
    (Bytes: '#!AMR'#10; IsMedia: True),
    (Bytes: 'ID3'; IsMedia: True),
    (Bytes: '.RMF'; IsMedia: True),
    (Bytes: #$30#$26#$B2#$75#$8E#$66#$CF#$11#$A6#$D9#0#$AA#0#$62#$CE#$6C; IsMedia: True),
    (Bytes: #$1A#$45#$DF#$A3; IsMedia: True));

function Matches(const Data, Signature: RawByteString): Boolean;
var
  I: SizeInt;
begin
  if Length(Data) < Length(Signature) then Exit(False);
  for I := 1 to Length(Signature) do
    if (Signature[I] <> '.') and (Data[I] <> Signature[I]) then Exit(False);
  Result := True;
end;

function IsKnownFile(const Data: RawByteString; out IsMedia: Boolean): Boolean;
var
  I: LongInt;
begin
  IsMedia := False;
  for I := 0 to High(kSignatures) do
    if Matches(Data, kSignatures[I].Bytes) then
    begin
      IsMedia := kSignatures[I].IsMedia;
      Exit(True);
    end;
  { MPEG: a sound begins with eleven bits that are all set, a film with 0, 0, 1 and a byte from B0 to BF }
  IsMedia := (Length(Data) > 1) and (Data[1] = #$FF) and (Ord(Data[2]) and $E0 = $E0) or
    (Copy(Data, 1, 3) = #0#0#1) and (Length(Data) > 3) and (Ord(Data[4]) and $F0 = $B0);
  Result := IsMedia;
end;

{ the mark that some put in front of a text in UTF-8 }
function WithoutMark(const Data: RawByteString): RawByteString;
begin
  Result := Data;
  if Copy(Result, 1, 3) = #$EF#$BB#$BF then Delete(Result, 1, 3);
end;

{ the place of the first character from At_ on that is no space }
function SkipSpace(const Data: RawByteString; At_: SizeInt): SizeInt;
begin
  Result := At_;
  while (Result <= Length(Data)) and (Data[Result] in [' ', #9, #10, #13]) do Inc(Result);
end;

{ Tags that are often the first in a page. Before them there may be comments. But a script may begin like that, too:
  there such a comment goes to the end of its line. }
function LooksLikeHtml(const Data: RawByteString): Boolean;
const
  kTags: array[0..13] of RawByteString = ('<!doctype html', '<script', '<html', '<head', '<iframe', '<h1', '<div',
    '<font', '<table', '<a', '<style', '<title', '<b', '<p');
var
  Text: RawByteString;
  At_: SizeInt;
  I: LongInt;
begin
  Result := False;
  Text := WithoutMark(Data);
  At_ := 1;
  while At_ <= Length(Text) do
  begin
    At_ := SkipSpace(Text, At_);
    for I := 0 to High(kTags) do
      if LowerCase(Copy(Text, At_, Length(kTags[I]))) = kTags[I] then Exit(True);
    if Copy(Text, At_, 4) <> '<!--' then Exit;
    At_ := PosEx('-->', Text, At_ + 4);
    if At_ = 0 then Exit;
    Inc(At_, 3);
    { a line also ends at two characters of Unicode }
    while (At_ <= Length(Text)) and not (Text[At_] in [#10, #13]) and (Copy(Text, At_, 3) <> #$E2#$80#$A8) and
      (Copy(Text, At_, 3) <> #$E2#$80#$A9) do Inc(At_);
    { the rest of that character is no space, and so ends the search }
  end;
end;

function LooksLikeXml(const Data: RawByteString): Boolean;
var
  Text: RawByteString;
begin
  Text := WithoutMark(Data);
  Result := Copy(Text, SkipSpace(Text, 1), 5) = '<?xml';
end;

{ An object whose first name has a colon behind it: {"name":. No script begins like this. }
function LooksLikeJson(const Text: RawByteString): Boolean;
var
  At_: SizeInt;
begin
  Result := False;
  At_ := SkipSpace(Text, 1);
  if Copy(Text, At_, 1) <> '{' then Exit;
  At_ := SkipSpace(Text, At_ + 1);
  if Copy(Text, At_, 1) <> '"' then Exit;
  Inc(At_);
  while (At_ <= Length(Text)) and (Text[At_] <> '"') do
  begin
    { a character behind a backslash is never the end }
    if Text[At_] = '\' then Inc(At_);
    Inc(At_);
  end;
  At_ := SkipSpace(Text, At_ + 1);
  Result := Copy(Text, At_, 1) = ':';
end;

function LooksLikeData(const Data: RawByteString): Boolean;
const
  { what sites put in front of data so that nobody can use it as a script }
  kPrefixes: array[0..6] of RawByteString = (')]}''', '{}&&', '{} &&', 'for(;;);', 'while(1);', 'for (;;);',
    'while (1);');
var
  Text: RawByteString;
  I: LongInt;
begin
  Text := WithoutMark(Data);
  for I := 0 to High(kPrefixes) do
    if AnsiStartsStr(kPrefixes[I], Text) then Exit(True);
  Result := LooksLikeJson(Text);
end;

{ --- the whole question --- }

{ X-Content-Type-Options: the first word counts }
function HasNoSniff(const Answer: TFetched): Boolean;
var
  Value: RawByteString;
begin
  Value := Answer.Header('X-Content-Type-Options') + ',';
  Result := SameText(Trim(Copy(Value, 1, Pos(',', Value) - 1)), 'nosniff');
end;

{ An answer that is only a part of a file, and not its beginning: Content-Range: bytes 100-199/1000 }
function IsMiddle(const Answer: TFetched): Boolean;
var
  Value: RawByteString;
begin
  if Answer.Status <> 206 then Exit(False);
  Value := LowerCase(Trim(Answer.Header('Content-Range')));
  if not AnsiStartsStr('bytes', Value) then Exit(False);
  Value := Trim(Copy(Value, 6, Length(Value)));
  Result := StrToInt64Def(Trim(Copy(Value, 1, Pos('-', Value) - 1)), 0) > 0;
end;

function BlocksOpaqueResponse(const Answer: TFetched; var MediaUrls: TArray<RawByteString>): Boolean;
var
  Kind, Start: RawByteString;
  Url: RawByteString;
  IsMedia: Boolean;
begin
  Kind := Answer.MimeType;
  if Kind <> '' then
  begin
    if (Kind = 'text/css') or (Kind = 'image/svg+xml') or IsAudioOrVideo(Kind) then Exit(False);
    case KindOfMimeType(Kind) of
      kNeverSniffed: Exit(True);
      kHtml, kJson, kXml, kPlain:
        if HasNoSniff(Answer) then Exit(True);
    end;
  end;
  if IsMiddle(Answer) then
  begin
    { one could otherwise ask for the middle of a file, where nothing says what it is }
    for Url in MediaUrls do
      if Url = Answer.Url.Spec then Exit(False);
    Exit(True);
  end;
  Start := Copy(Answer.Body, 1, kBytesToSniff);
  if IsKnownFile(Start, IsMedia) then
  begin
    if IsMedia then
    begin
      if Length(MediaUrls) >= kMostMediaUrls then Delete(MediaUrls, 0, 1);
      Insert(RawByteString(Answer.Url.Spec), MediaUrls, Length(MediaUrls));
    end;
    Exit(False);
  end;
  if Kind = '' then Exit(False);
  Result := LooksLikeHtml(Start) or LooksLikeXml(Start) or LooksLikeData(Start);
end;

end.
