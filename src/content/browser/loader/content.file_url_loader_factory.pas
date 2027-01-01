{ content.file_url_loader_factory - gets what a file: address leads to. In place of Chromium 150's
  content/browser/loader/file_url_loader_factory.cc. Copyright 2017 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: a file is read at once and as a whole. Who may ask for one is decided by blink.fetcher and by
  the frame that is to show it. }
unit content.file_url_loader_factory;

{$mode delphi}{$H+}

interface

uses
  url.gurl;

type
  TLoadedFile = record
    { where it was in the end: the address of a folder ends with a / }
    Url: TGURL;
    { as in the header Content-Type }
    ContentType: RawByteString;
    Bytes: RawByteString;
  end;

{ The file, or a page that lists what is in a folder. 0, or one of the numbers in net.net_errors }
function LoadFile(const Url: TGURL; out Loaded: TLoadedFile): LongInt;

implementation

uses
  SysUtils, Math, base.strings.string_view, base.strings.string_util, blaise.platform, net.net_errors,
  net.mime_util, net.filename_util, net.directory_listing;

const
  { All of it is kept in memory. Whatever is larger is no page and no picture. }
  kLargestFile = 512 * 1024 * 1024;
  { so much of the beginning is looked at, as net/base/mime_sniffer.cc does it }
  kBytesToSniff = 1024;

{ A text has none of the characters that only have a meaning for machines. The rule of the original's sniffer. }
function LooksLikeText(const Bytes: RawByteString): Boolean;
var
  C: AnsiChar;
begin
  for C in Copy(Bytes, 1, kBytesToSniff) do
    if C in [#0..#8, #11, #14..#26, #28..#31] then
      Exit(False);
  Result := True;
end;

{ Nobody has sent a file, and so nobody says how its text is encoded. If all of it can be UTF-8, then it is, as good as
  certainly. But a page may say something about itself, and what a style sheet or a script is written in goes by the
  page that uses it. }
function TypeOf(const Path, Bytes: RawByteString): RawByteString;
begin
  Result := GetMimeTypeFromFile(Path);
  if Result = '' then
    if LooksLikeText(Bytes) then
      Result := 'text/plain'
    else
      Result := 'application/octet-stream';
  if Copy(Result, 1, 5) <> 'text/' then
    Exit;
  if (Result = 'text/css') or (Result = 'text/javascript') or (Result = 'text/xml') then
    Exit;
  if (Result = 'text/html') and (Pos('charset', LowerCase(Copy(Bytes, 1, kBytesToSniff))) > 0) then
    Exit;
  if IsStringUTF8(SV(Bytes)) then
    Result := Result + ';charset=utf-8';
end;

{ Is there a folder of that name? One with nothing in it gives no names, so then it is looked for in the folder around
  it. The root is always there. }
function IsFolder(const Path: RawByteString): Boolean;
var
  I: SizeInt;
  Name: TPlatformName;
  Own: RawByteString;
begin
  I := Length(Path);
  while (I > 0) and (Path[I] <> '/') do
    Dec(I);
  Own := Copy(Path, I + 1, Length(Path));
  if Own = '' then
    Exit(True);
  for Name in PlatformFolder(Copy(Path, 1, Max(I - 1, 1))) do
    if Name.IsFolder and (Name.Name = Own) then
      Exit(True);
  Result := False;
end;

function LoadFile(const Url: TGURL; out Loaded: TLoadedFile): LongInt;
var
  Path, Inside: RawByteString;
  Names: TPlatformNames;
begin
  Loaded.Url := Url;
  Loaded.ContentType := '';
  Loaded.Bytes := '';
  if not FileURLToFilePath(Url, Path) then
    Exit(ERR_FILE_NOT_FOUND);
  { With a / at the end it can only be a folder. }
  if (Path[Length(Path)] <> '/') and PlatformFile(Path, kLargestFile, Loaded.Bytes) then
  begin
    Loaded.ContentType := TypeOf(Path, Loaded.Bytes);
    Exit(OK);
  end;
  while (Length(Path) > 1) and (Path[Length(Path)] = '/') do
    Delete(Path, Length(Path), 1);
  Names := PlatformFolder(Path);
  if (Names = nil) and not IsFolder(Path) then
    { The first byte can be read, but not all of them. }
    if PlatformFilePart(Path, 0, 1, Inside) and (Inside <> '') then
      Exit(ERR_FILE_TOO_BIG)
    else
      Exit(ERR_FILE_NOT_FOUND);
  if Path <> '/' then
    Path := Path + '/';
  { What is relative on the page counts from the folder itself. }
  Loaded.Url := FilePathToFileURL(Path);
  Loaded.ContentType := 'text/html;charset=utf-8';
  Loaded.Bytes := GetDirectoryListing(Path, Names);
  Result := OK;
end;

end.
