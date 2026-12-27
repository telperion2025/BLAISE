{ blink.fetcher - gets what an address leads to. In place of Chromium 150's
  third_party/blink/renderer/platform/loader/fetch. Copyright 2013 The Chromium Authors. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see LICENSE.

  What is different here: whoever has the page says how something is got, and does that at once. What belongs to that
  answer happens later, in a task. }
unit blink.fetcher;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses
  SysUtils, url.gurl, blink.text_resource_decoder;

type
  THeader = record
    Name, Value: RawByteString;
  end;
  THeaders = array of THeader;

  TFetchRequest = record
    Method: RawByteString;
    Url, Referrer: TGURL;
    Headers: THeaders;
    Body: RawByteString;
  end;

  TFetched = record
    { of HTTP }
    Status: LongInt;
    StatusText: RawByteString;
    { where it came from in the end }
    Url: TGURL;
    Headers: THeaders;
    Body: RawByteString;
    { the first one of that name, or '' }
    function Header(const Name: RawByteString): RawByteString;
    { without what follows it, in small letters }
    function MimeType: RawByteString;
    { of the header Content-Type. '' if that says nothing }
    function Charset: RawByteString;
    { 200 to 299 }
    function IsOk: Boolean;
    { Fallback: the encoding if neither the headers nor the text itself say one }
    function Text(Kind: TResourceContentType; const Fallback: RawByteString; out Encoding: RawByteString):
      UnicodeString;
      overload;
    function Text(Kind: TResourceContentType; const Fallback: RawByteString = 'UTF-8'): UnicodeString; overload;
  end;

var
  { asks for what is not in the address itself. False if there is no answer }
  OnFetch: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  { of a blob: address }
  OnFetchBlob: function(const Url: TGURL; out Answer: TFetched): Boolean;

function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean; overload;
function Fetch(const Url: TGURL; out Answer: TFetched): Boolean; overload;
function IsXMLMimeType(const S: RawByteString): Boolean;
function IsJavaScriptMimeType(const S: RawByteString): Boolean;
{ of a Content-Type }
function MimeTypeOf(const S: RawByteString): RawByteString;
{ '' if it has none of that name }
function MimeParameter(const S, Name: RawByteString): RawByteString;
procedure AddHeader(var Headers: THeaders; const Name, Value: RawByteString);

implementation

uses
  base.containers.span, blink.network_utils, blink.text_encoding;

procedure AddHeader(var Headers: THeaders; const Name, Value: RawByteString);
begin
  SetLength(Headers, Length(Headers) + 1);
  Headers[High(Headers)].Name := Name;
  Headers[High(Headers)].Value := Value;
end;

function MimeTypeOf(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  I := Pos(';', S);
  if I = 0 then
    I := Length(S) + 1;
  Result := LowerCase(Trim(Copy(S, 1, I - 1)));
end;

function MimeParameter(const S, Name: RawByteString): RawByteString;
var
  I, Start: SizeInt;
  Key: RawByteString;
begin
  I := Pos(';', S);
  while (I > 0) and (I <= Length(S)) do
  begin
    Inc(I);
    Start := I;
    while (I <= Length(S)) and not (S[I] in ['=', ';']) do
      Inc(I);
    Key := LowerCase(Trim(Copy(S, Start, I - Start)));
    Result := '';
    if (I <= Length(S)) and (S[I] = '=') then
    begin
      Inc(I);
      if (I <= Length(S)) and (S[I] = '"') then
      begin
        Inc(I);
        while (I <= Length(S)) and (S[I] <> '"') do
        begin
          if (S[I] = '\') and (I < Length(S)) then
            Inc(I);
          Result := Result + S[I];
          Inc(I);
        end;
        while (I <= Length(S)) and (S[I] <> ';') do
          Inc(I);
      end
      else
      begin
        Start := I;
        while (I <= Length(S)) and (S[I] <> ';') do
          Inc(I);
        Result := Trim(Copy(S, Start, I - Start));
      end;
    end;
    if Key = Name then
      Exit;
  end;
  Result := '';
end;

function IsXMLMimeType(const S: RawByteString): Boolean;
begin
  Result := (S = 'text/xml') or (S = 'application/xml') or (S = 'text/xsl') or ((Pos('/', S) > 1) and
    (Copy(S, Length(S) - 3, 4) = '+xml'));
end;

function IsJavaScriptMimeType(const S: RawByteString): Boolean;
const
  kNames: array[0..15] of RawByteString = ('application/ecmascript', 'application/javascript',
    'application/x-ecmascript', 'application/x-javascript', 'text/ecmascript', 'text/javascript', 'text/javascript1.0',
    'text/javascript1.1', 'text/javascript1.2', 'text/javascript1.3', 'text/javascript1.4', 'text/javascript1.5',
    'text/jscript', 'text/livescript', 'text/x-ecmascript', 'text/x-javascript');
var
  Name: RawByteString;
begin
  for Name in kNames do
    if S = Name then
      Exit(True);
  Result := False;
end;

function TFetched.Header(const Name: RawByteString): RawByteString;
var
  H: THeader;
begin
  for H in Headers do
    if SameText(H.Name, Name) then
      Exit(H.Value);
  Result := '';
end;

function TFetched.MimeType: RawByteString;
begin
  Result := MimeTypeOf(Header('Content-Type'));
end;

function TFetched.Charset: RawByteString;
begin
  Result := MimeParameter(Header('Content-Type'), 'charset');
end;

function TFetched.IsOk: Boolean;
begin
  Result := (Status >= 200) and (Status < 300);
end;

function TFetched.Text(Kind: TResourceContentType; const Fallback: RawByteString;
  out Encoding: RawByteString): UnicodeString;
var
  Decoder: TTextResourceDecoder;
  Said: TTextEncoding;
begin
  Said := TTextEncoding.Create(Charset);
  if Said.IsValid then
  begin
    { only a byte order mark counts for more }
    Encoding := Said.Name;
    if Copy(Body, 1, 3) = #$EF#$BB#$BF then
      Encoding := 'UTF-8'
    else if Copy(Body, 1, 2) = #$FE#$FF then
      Encoding := 'UTF-16BE'
    else if Copy(Body, 1, 2) = #$FF#$FE then
      Encoding := 'UTF-16LE';
    Result := TTextEncoding.Create(Encoding).Decode(AsByteSpan(Body));
    if (Result <> '') and (Result[1] = #$FEFF) then
      Delete(Result, 1, 1);
    Exit;
  end;
  Decoder := TTextResourceDecoder.Create(Kind, TTextEncoding.Create(Fallback));
  Result := Decoder.Decode(AsByteSpan(Body));
  Encoding := Decoder.Encoding.Name;
end;

function TFetched.Text(Kind: TResourceContentType; const Fallback: RawByteString): UnicodeString;
var
  Encoding: RawByteString;
begin
  Result := Text(Kind, Fallback, Encoding);
end;

function FetchData(const Url: TGURL; out Answer: TFetched): Boolean;
var
  Data: TBytes;
  Content, Kind: RawByteString;
  I: SizeInt;
begin
  Content := Url.GetContent;
  I := Pos(',', Content);
  if I = 0 then
    Exit(False);
  Kind := Trim(Copy(Content, 1, I - 1));
  if SameText(Copy(Kind, Length(Kind) - 6, 7), ';base64') then
    Kind := Trim(Copy(Kind, 1, Length(Kind) - 7));
  if (Kind <> '') and (Kind[1] = ';') then
    Kind := 'text/plain' + Kind;
  if Pos('/', Kind) < 2 then
    Kind := 'text/plain;charset=US-ASCII';
  Data := nil;
  Result := ReadDataUrl(Url, Data) or (I = Length(Content));
  if not Result then
    Exit;
  Answer.Status := 200;
  Answer.StatusText := 'OK';
  AddHeader(Answer.Headers, 'Content-Type', Kind);
  if Data <> nil then
    SetString(Answer.Body, PAnsiChar(@Data[0]), Length(Data));
end;

function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean;
begin
  Answer.Status := 0;
  Answer.StatusText := '';
  Answer.Url := Request.Url;
  Answer.Headers := nil;
  Answer.Body := '';
  if not Request.Url.IsValid then
    Exit(False);
  if Request.Url.SchemeIs('data') then
    Exit(FetchData(Request.Url, Answer));
  if Request.Url.SchemeIs('blob') then
    Exit(Assigned(OnFetchBlob) and OnFetchBlob(Request.Url, Answer));
  Result := Assigned(OnFetch) and OnFetch(Request, Answer);
end;

function Fetch(const Url: TGURL; out Answer: TFetched): Boolean;
var
  Request: TFetchRequest;
begin
  Request.Method := 'GET';
  Request.Url := Url;
  Request.Referrer := GURL;
  Request.Headers := nil;
  Request.Body := '';
  Result := Fetch(Request, Answer);
end;

end.
