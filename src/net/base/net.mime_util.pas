{ net.mime_util - what kind a file is of, going by the end of its name. Ported from net/base/mime_util.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here: only the two tables count, and the system is not asked. So a file is the same everywhere. The
  way back, from a kind to the end of a name, is not here, as nobody needs it yet. }
unit net.mime_util;

{$mode delphi}{$H+}

interface

{ Of a file with that name, such as text/html. '' if the end of the name says nothing that is known }
function GetMimeTypeFromFile(const Name: RawByteString): RawByteString;
{ Extension: without the dot. Capitals make no difference }
function GetMimeTypeFromExtension(const Extension: RawByteString): RawByteString;

implementation

uses
  SysUtils;

type
  TMimeInfo = record
    Kind: RawByteString;
    { with commas between them }
    Extensions: RawByteString;
  end;

{ The same end of a name may be there more than once: the first one counts. The original asks the system between the two
  tables, which is why there are two of them. }
const
  kPrimaryMappings: array[0..28] of TMimeInfo = (
    (Kind: 'video/webm'; Extensions: 'webm'), (Kind: 'audio/mpeg'; Extensions: 'mp3'),
    (Kind: 'application/wasm'; Extensions: 'wasm'), (Kind: 'application/x-chrome-extension'; Extensions: 'crx'),
    (Kind: 'application/xhtml+xml'; Extensions: 'xhtml,xht,xhtm'), (Kind: 'audio/flac'; Extensions: 'flac'),
    (Kind: 'audio/matroska'; Extensions: 'mka'), (Kind: 'audio/mp3'; Extensions: 'mp3'),
    (Kind: 'audio/ogg'; Extensions: 'ogg,oga,opus'), (Kind: 'audio/wav'; Extensions: 'wav'),
    (Kind: 'audio/webm'; Extensions: 'webm'), (Kind: 'audio/x-m4a'; Extensions: 'm4a'),
    (Kind: 'image/avif'; Extensions: 'avif'), (Kind: 'image/gif'; Extensions: 'gif'),
    (Kind: 'image/jpeg'; Extensions: 'jpeg,jpg,jpe'), (Kind: 'image/jxl'; Extensions: 'jxl'),
    (Kind: 'image/png'; Extensions: 'png'), (Kind: 'image/apng'; Extensions: 'png,apng'),
    (Kind: 'image/svg+xml'; Extensions: 'svg,svgz'), (Kind: 'image/webp'; Extensions: 'webp'),
    (Kind: 'multipart/related'; Extensions: 'mht,mhtml'), (Kind: 'text/css'; Extensions: 'css'),
    (Kind: 'text/html'; Extensions: 'html,htm,shtml,shtm'), (Kind: 'text/javascript'; Extensions: 'js,mjs'),
    (Kind: 'text/xml'; Extensions: 'xml'), (Kind: 'video/matroska'; Extensions: 'mkv'),
    (Kind: 'video/mp4'; Extensions: 'mp4,m4v'), (Kind: 'video/ogg'; Extensions: 'ogv,ogm'),
    (Kind: 'text/csv'; Extensions: 'csv'));
  kSecondaryMappings: array[0..43] of TMimeInfo = (
    (Kind: 'image/x-icon'; Extensions: 'ico'), (Kind: 'application/epub+zip'; Extensions: 'epub'),
    (Kind: 'application/font-woff'; Extensions: 'woff'), (Kind: 'application/gzip'; Extensions: 'gz,tgz'),
    (Kind: 'application/javascript'; Extensions: 'js'), (Kind: 'application/json'; Extensions: 'json'),
    (Kind: 'application/msword'; Extensions: 'doc,dot'),
    (Kind: 'application/octet-stream'; Extensions: 'bin,exe,com'), (Kind: 'application/pdf'; Extensions: 'pdf'),
    (Kind: 'application/pkcs7-mime'; Extensions: 'p7m,p7c,p7z'),
    (Kind: 'application/pkcs7-signature'; Extensions: 'p7s'),
    (Kind: 'application/postscript'; Extensions: 'ps,eps,ai'), (Kind: 'application/rdf+xml'; Extensions: 'rdf'),
    (Kind: 'application/rss+xml'; Extensions: 'rss'), (Kind: 'application/rtf'; Extensions: 'rtf'),
    (Kind: 'application/vnd.android.package-archive'; Extensions: 'apk'),
    (Kind: 'application/vnd.mozilla.xul+xml'; Extensions: 'xul'),
    (Kind: 'application/vnd.ms-excel'; Extensions: 'xls'), (Kind: 'application/vnd.ms-powerpoint'; Extensions: 'ppt'),
    (Kind: 'application/vnd.openxmlformats-officedocument.presentationml.presentation'; Extensions: 'pptx'),
    (Kind: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'; Extensions: 'xlsx'),
    (Kind: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'; Extensions: 'docx'),
    (Kind: 'application/x-gzip'; Extensions: 'gz,tgz'), (Kind: 'application/x-mpegurl'; Extensions: 'm3u8'),
    (Kind: 'application/x-shockwave-flash'; Extensions: 'swf,swl'), (Kind: 'application/x-tar'; Extensions: 'tar'),
    (Kind: 'application/x-x509-ca-cert'; Extensions: 'cer,crt'), (Kind: 'application/zip'; Extensions: 'zip'),
    (Kind: 'audio/webm'; Extensions: 'weba'), (Kind: 'image/bmp'; Extensions: 'bmp'),
    (Kind: 'image/jpeg'; Extensions: 'jfif,pjpeg,pjp'), (Kind: 'image/tiff'; Extensions: 'tiff,tif'),
    (Kind: 'image/vnd.microsoft.icon'; Extensions: 'ico'), (Kind: 'image/x-png'; Extensions: 'png'),
    (Kind: 'image/x-xbitmap'; Extensions: 'xbm'), (Kind: 'message/rfc822'; Extensions: 'eml'),
    (Kind: 'text/calendar'; Extensions: 'ics'), (Kind: 'text/html'; Extensions: 'ehtml'),
    (Kind: 'text/markdown'; Extensions: 'md'), (Kind: 'text/plain'; Extensions: 'txt,text'),
    (Kind: 'text/vtt'; Extensions: 'vtt'), (Kind: 'text/x-sh'; Extensions: 'sh'),
    (Kind: 'text/xml'; Extensions: 'xsl,xbl,xslt'), (Kind: 'video/mpeg'; Extensions: 'mpeg,mpg,mpe'));

{ With a comma at both ends each one can be looked for as a whole. }
function Find(const Table: array of TMimeInfo; const Extension: RawByteString): RawByteString;
var
  Info: TMimeInfo;
begin
  for Info in Table do
    if Pos(',' + Extension + ',', ',' + Info.Extensions + ',') > 0 then
      Exit(Info.Kind);
  Result := '';
end;

function GetMimeTypeFromExtension(const Extension: RawByteString): RawByteString;
var
  Lower: RawByteString;
begin
  if (Extension = '') or (Pos(',', Extension) > 0) then
    Exit('');
  Lower := LowerCase(Extension);
  Result := Find(kPrimaryMappings, Lower);
  if Result = '' then
    Result := Find(kSecondaryMappings, Lower);
end;

function GetMimeTypeFromFile(const Name: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  { from the end to the last dot, but not into the name of the folder }
  I := Length(Name);
  while (I > 0) and not (Name[I] in ['.', '/', '\']) do
    Dec(I);
  if (I = 0) or (Name[I] <> '.') then
    Exit('');
  Result := GetMimeTypeFromExtension(Copy(Name, I + 1, Length(Name)));
end;

end.
