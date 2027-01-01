{ components.localized_error - what is shown in place of a page that could not be had, and what somebody can do about it.
  After Chromium 150's components/error_page/common/localized_error.cc. Copyright 2012 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: it is in English only, and the page has neither scripts nor a game. The advice is shorter. }
unit components.localized_error;

{$mode delphi}{$H+}

interface

uses
  url.gurl;

{ a whole page in HTML. Error is one of net.net_errors, or 0 if nobody knows }
function ErrorPageFor(const Url: TGURL; Error: LongInt): RawByteString;

implementation

uses
  SysUtils, net.net_errors, net.filename_util;

type
  TExplanation = record
    Error: LongInt;
    { with %s for the name of the server, or of the file }
    Title, Summary: RawByteString;
  end;

const
  kExplanations: array[0..16] of TExplanation = (
    (Error: ERR_FILE_NOT_FOUND; Title: 'There is no such file'; Summary: '<b>%s</b> is not there, or may not be read.'),
    (Error: ERR_FILE_TOO_BIG; Title: 'This file is too big'; Summary: '<b>%s</b> is too big to be shown as a page.'),
    (Error: ERR_OUT_OF_MEMORY; Title: 'Not enough memory';
      Summary: 'This computer does not have enough memory for the page from <b>%s</b> together with all that is open. ' +
      'It may help to close other tabs.'),
    (Error: ERR_NAME_NOT_RESOLVED; Title: 'This site can''t be reached';
      Summary: 'No computer with the name <b>%s</b> was found. Is there a mistake in the address?'),
    (Error: ERR_INTERNET_DISCONNECTED; Title: 'No internet'; Summary: 'This computer has no connection to the network.'),
    (Error: ERR_ADDRESS_UNREACHABLE; Title: 'No internet'; Summary: 'No way leads from this computer to <b>%s</b>.'),
    (Error: ERR_CONNECTION_REFUSED; Title: 'This site can''t be reached';
      Summary: '<b>%s</b> is there, but does not take connections.'),
    (Error: ERR_CONNECTION_TIMED_OUT; Title: 'This site can''t be reached'; Summary: '<b>%s</b> took too long to answer.'),
    (Error: ERR_TIMED_OUT; Title: 'This site can''t be reached'; Summary: '<b>%s</b> took too long to answer.'),
    (Error: ERR_CONNECTION_RESET; Title: 'This site can''t be reached';
      Summary: 'The connection to <b>%s</b> was cut off.'),
    (Error: ERR_CONNECTION_CLOSED; Title: 'This site can''t be reached';
      Summary: '<b>%s</b> has ended the connection without an answer.'),
    (Error: ERR_EMPTY_RESPONSE; Title: 'This page isn''t working'; Summary: '<b>%s</b> has sent nothing.'),
    (Error: ERR_INVALID_RESPONSE; Title: 'This page isn''t working';
      Summary: '<b>%s</b> has sent something that is no answer.'),
    (Error: ERR_TOO_MANY_REDIRECTS; Title: 'This page isn''t working';
      Summary: '<b>%s</b> sends its visitors round in a circle.'),
    (Error: ERR_TUNNEL_CONNECTION_FAILED; Title: 'This site can''t be reached';
      Summary: 'The proxy that this computer uses does not let it reach <b>%s</b>.'),
    (Error: ERR_PROXY_CONNECTION_FAILED; Title: 'No internet';
      Summary: 'The proxy that this computer is to use does not answer.'),
    (Error: ERR_SSL_PROTOCOL_ERROR; Title: 'This site can''t provide a secure connection';
      Summary: '<b>%s</b> does not speak TLS as it should.'));

function Escaped(const Text: RawByteString): RawByteString;
begin
  Result := StringReplace(Text, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
end;

function ErrorPageFor(const Url: TGURL; Error: LongInt): RawByteString;
var
  Title, Summary, Name, Place: RawByteString;
  I: LongInt;
begin
  Title := 'This site can''t be reached';
  Summary := '<b>%s</b> could not be opened.';
  if IsCertificateError(Error) then
  begin
    Title := 'Your connection is not private';
    Summary := 'The certificate with which this server shows that it is <b>%s</b> is not right. Somebody else may be ' +
      'answering in its place, so the page is not opened.';
  end;
  for I := 0 to High(kExplanations) do
    if kExplanations[I].Error = Error then
    begin
      Title := kExplanations[I].Title;
      Summary := kExplanations[I].Summary;
    end;
  { a file has no server, but a name }
  Place := Url.Host;
  if Url.SchemeIsFile and not FileURLToFilePath(Url, Place) then Place := Url.Spec;
  Name := 'ERR_FAILED';
  if Error <> 0 then Name := ErrorToShortString(Error);
  Result := '<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + Escaped(Place) + '</title><style>' +
    'body{margin:14vh auto 0;max-width:600px;padding:0 24px;font:16px/1.5 system-ui,sans-serif;color:#5f6368}' +
    'h1{font-size:24px;font-weight:500;color:#202124;margin:0 0 16px}code{font-size:12px}' +
    'a{display:inline-block;margin-top:24px;padding:8px 18px;border-radius:18px;background:#0b57d0;color:#fff;' +
    'text-decoration:none}</style></head><body><h1>' + Title + '</h1><p>' +
    StringReplace(Summary, '%s', Escaped(Place), [rfReplaceAll]) + '</p><p><code>' + Name + '</code></p><a href="' +
    StringReplace(Escaped(Url.Spec), '"', '&quot;', [rfReplaceAll]) + '">Try again</a></body></html>';
end;

end.
