{ chrome.downloads - keeps files that pages offer, and reads those that somebody sends. In place of Chromium 150's
  chrome/browser/download/download_target_determiner.*, net/base/filename_util.* and
  components/download/internal/common/base_file.*. Copyright 2012 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: a file is only written once all of it is there, and it always goes into the folder Downloads
  of the person, under a name that no other file there has. A page never decides about more than the last part of the
  name. }
unit chrome.downloads;

{$mode delphi}{$H+}

interface

uses blink.fetcher;

{ The name for the file, from what the server says, what the page says, and the address, in this order. It can neither
  lead to another folder nor hide the file. }
function SuggestedFileName(const Answer: TFetched; const Name: UnicodeString): UnicodeString;
{ The folder for downloads, which is made if it is not there. '' if there can be none }
function DownloadFolder: RawByteString;
{ Name, or something like "Name (1).txt" if there is such a file already or one that is on its way there }
function FreeFileName(const Folder, Name: RawByteString): RawByteString;
{ Writes it. '' if that does not work, or else where it is }
function SaveDownload(const Answer: TFetched; const Name: UnicodeString): UnicodeString;
{ the kind of a file by the end of its name, as pages see it }
function MimeTypeOfFile(const Name: RawByteString): UnicodeString;

const
  { what is behind the name of a file as long as it is not all there }
  kUnfinished = '.part';

implementation

uses
  SysUtils, base.strings.string_view, blaise.platform, blink.string_functions, blink.text_encoding, url.gurl,
  url.url_util;

type
  TEnding = record
    Ending, Kind: RawByteString;
  end;

const
  { more than one of a kind: the first is used for a name without an ending }
  kEndings: array[0..32] of TEnding = (
    (Ending: 'html'; Kind: 'text/html'), (Ending: 'htm'; Kind: 'text/html'), (Ending: 'txt'; Kind: 'text/plain'),
    (Ending: 'css'; Kind: 'text/css'), (Ending: 'csv'; Kind: 'text/csv'), (Ending: 'js'; Kind: 'text/javascript'),
    (Ending: 'json'; Kind: 'application/json'), (Ending: 'xml'; Kind: 'text/xml'), (Ending: 'pdf'; Kind:
    'application/pdf'), (Ending: 'zip'; Kind: 'application/zip'), (Ending: 'gz'; Kind: 'application/gzip'),
    (Ending: 'tar'; Kind: 'application/x-tar'), (Ending: 'png'; Kind: 'image/png'), (Ending: 'jpg'; Kind:
    'image/jpeg'), (Ending: 'jpeg'; Kind: 'image/jpeg'), (Ending: 'gif'; Kind: 'image/gif'), (Ending: 'webp'; Kind:
    'image/webp'), (Ending: 'avif'; Kind: 'image/avif'), (Ending: 'svg'; Kind: 'image/svg+xml'), (Ending: 'ico'; Kind:
    'image/x-icon'), (Ending: 'bmp'; Kind: 'image/bmp'), (Ending: 'mp3'; Kind: 'audio/mpeg'), (Ending: 'ogg'; Kind:
    'audio/ogg'), (Ending: 'wav'; Kind: 'audio/wav'), (Ending: 'mp4'; Kind: 'video/mp4'), (Ending: 'webm'; Kind:
    'video/webm'), (Ending: 'woff2'; Kind: 'font/woff2'), (Ending: 'ttf'; Kind: 'font/ttf'), (Ending: 'epub'; Kind:
    'application/epub+zip'), (Ending: 'doc'; Kind: 'application/msword'), (Ending: 'docx'; Kind:
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document'), (Ending: 'xlsx'; Kind:
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'), (Ending: 'exe'; Kind:
    'application/x-msdownload'));

function EndingOf(const Name: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  for I := Length(Name) downto 2 do
    if Name[I] = '.' then Exit(LowerCase(Copy(Name, I + 1, Length(Name)))) else if Name[I] = '/' then Break;
  Result := '';
end;

function MimeTypeOfFile(const Name: RawByteString): UnicodeString;
var
  Entry: TEnding;
begin
  for Entry in kEndings do
    if Entry.Ending = EndingOf(Name) then Exit(UnicodeString(Entry.Kind));
  Result := '';
end;

{ One of the parameters of the header Content-Disposition, as in "attachment; filename=x". Quotation marks around it go.
  '' if it is not there. }
function ParameterOf(const Header, Name: RawByteString): RawByteString;
var
  I, Start: SizeInt;
  Found: RawByteString;
  IsQuoted: Boolean;
begin
  Result := '';
  { the first word is the kind }
  I := Pos(';', Header);
  while (I > 0) and (I <= Length(Header)) do
  begin
    Inc(I);
    while (I <= Length(Header)) and (Header[I] in [' ', #9]) do Inc(I);
    Start := I;
    while (I <= Length(Header)) and not (Header[I] in ['=', ';']) do Inc(I);
    Found := LowerCase(Trim(Copy(Header, Start, I - Start)));
    if (I > Length(Header)) or (Header[I] = ';') then Continue;
    Inc(I);
    while (I <= Length(Header)) and (Header[I] in [' ', #9]) do Inc(I);
    Result := '';
    IsQuoted := (I <= Length(Header)) and (Header[I] = '"');
    if IsQuoted then Inc(I);
    while I <= Length(Header) do
    begin
      if IsQuoted and (Header[I] = '"') or not IsQuoted and (Header[I] = ';') then Break;
      { a mark within quotation marks }
      if IsQuoted and (Header[I] = '\') and (I < Length(Header)) then Inc(I);
      Result := Result + Header[I];
      Inc(I);
    end;
    while (I <= Length(Header)) and (Header[I] <> ';') do Inc(I);
    if Found = Name then Exit(Trim(Result));
  end;
  Result := '';
end;

{ of the form UTF-8'en'na%C3%AFve.txt }
function DecodedParameter(const Value: RawByteString): UnicodeString;
var
  First, Second: SizeInt;
begin
  First := Pos(#39, Value);
  if First = 0 then Exit('');
  Second := First + 1;
  while (Second <= Length(Value)) and (Value[Second] <> #39) do Inc(Second);
  if LowerCase(Copy(Value, 1, First - 1)) <> 'utf-8' then Exit('');
  Result := UTF8Decode(DecodeUrlEscapeSequences(SV(Copy(Value, Second + 1, Length(Value))),
    TDecodeUrlMode.kUtf8OrIsomorphic));
end;

function IsDeviceName(const Name: UnicodeString): Boolean;
var
  Small: UnicodeString;
begin
  Small := ToAsciiLowerString(Name);
  Result := (Small = 'con') or (Small = 'prn') or (Small = 'aux') or (Small = 'nul') or (Length(Small) = 4) and
    ((Copy(Small, 1, 3) = 'com') or (Copy(Small, 1, 3) = 'lpt')) and (Small[4] >= '0') and (Small[4] <= '9');
end;

{ Only the last part, without what a system or somebody who looks at the file could stumble over. }
function Harmless(const Name: UnicodeString): UnicodeString;
const
  { bytes; more is refused by many systems }
  kLongest = 200;
var
  I: SizeInt;
begin
  Result := '';
  for I := 1 to Length(Name) do
    case Name[I] of
      '/', '\': Result := '';
      #0..#31, #127, ':', '*', '?', '"', '<', '>', '|': Result := Result + '_';
      { these turn the direction of writing round, so that the end of a name is not seen at its end }
      #$202A..#$202E, #$2066..#$2069, #$200E, #$200F: ;
    else
      Result := Result + Name[I];
    end;
  Result := Trim(Result);
  { a point at the beginning hides a file, and one at the end is lost on Windows }
  while (Result <> '') and (Result[1] in ['.', ' ']) do Delete(Result, 1, 1);
  while (Result <> '') and (Result[Length(Result)] in ['.', ' ']) do SetLength(Result, Length(Result) - 1);
  { devices of Windows, which has these names in every folder. An ending makes no difference }
  I := Pos(UnicodeString('.'), Result);
  if I = 0 then I := Length(Result) + 1;
  if IsDeviceName(Copy(Result, 1, I - 1)) then Result := '_' + Result;
  { the ending stays }
  while Length(UTF8Encode(Result)) > kLongest do Delete(Result, Length(Result) div 2, 1);
end;

function SuggestedFileName(const Answer: TFetched; const Name: UnicodeString): UnicodeString;
var
  Header: RawByteString;
  Entry: TEnding;
begin
  Header := Answer.Header('Content-Disposition');
  Result := Harmless(DecodedParameter(ParameterOf(Header, 'filename*')));
  if Result = '' then Result := Harmless(UTF8Decode(ParameterOf(Header, 'filename')));
  if Result = '' then Result := Harmless(Name);
  if (Result = '') and not Answer.Url.SchemeIs('data') and not Answer.Url.SchemeIs('blob') then
    Result := Harmless(UTF8Decode(DecodeUrlEscapeSequences(SV(Answer.Url.ExtractFileName),
      TDecodeUrlMode.kUtf8OrIsomorphic)));
  if Result = '' then Result := 'download';
  { a file without an ending gets the one of its kind }
  if EndingOf(UTF8Encode(Result)) = '' then
    for Entry in kEndings do
      if Entry.Kind = Answer.MimeType then Exit(Result + '.' + UnicodeString(Entry.Ending));
end;

function DownloadFolder: RawByteString;
begin
  Result := PlatformHome;
  if Result = '' then Exit;
  Result := Result + '/Downloads';
  if not PlatformMakeFolder(Result) then Result := '';
end;

function FreeFileName(const Folder, Name: RawByteString): RawByteString;
var
  Base, Ending: RawByteString;
  Known: TPlatformNames;
  Count: LongInt;

  { Some systems take capitals and small letters for the same }
  function IsTaken(const Wanted: RawByteString): Boolean;
  var
    I: SizeInt;
    Old: RawByteString;
  begin
    for I := 0 to High(Known) do
    begin
      Old := LowerCase(Known[I].Name);
      if (Old = LowerCase(Wanted)) or (Old = LowerCase(Wanted) + kUnfinished) then Exit(True);
    end;
    Result := False;
  end;

begin
  Base := Name;
  Ending := EndingOf(Base);
  if Ending <> '' then
  begin
    Ending := Copy(Base, Length(Base) - Length(Ending), Length(Ending) + 1);
    SetLength(Base, Length(Base) - Length(Ending));
  end;
  Known := PlatformFolder(Folder);
  { "file (1).txt", if there is a "file.txt" already }
  for Count := 0 to 9999 do
  begin
    Result := Base + Ending;
    if Count > 0 then Result := Base + ' (' + RawByteString(IntToStr(Count)) + ')' + Ending;
    if not IsTaken(Result) then Exit;
  end;
  Result := '';
end;

function SaveDownload(const Answer: TFetched; const Name: UnicodeString): UnicodeString;
var
  Folder, Full: RawByteString;
begin
  Folder := DownloadFolder;
  if Folder = '' then Exit('');
  Full := FreeFileName(Folder, UTF8Encode(SuggestedFileName(Answer, Name)));
  if (Full = '') or not PlatformWriteFile(Folder + '/' + Full, Answer.Body) then Exit('');
  Result := UTF8Decode(Folder + '/' + Full);
end;

end.
