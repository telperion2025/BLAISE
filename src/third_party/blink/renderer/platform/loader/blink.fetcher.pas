{ blink.fetcher - gets what an address leads to. In place of Chromium 150's
  third_party/blink/renderer/platform/loader/fetch. Copyright 2013 The Chromium Authors. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see LICENSE.

  What is different here: whoever has the page says how something is got, and does that at once. What belongs to that
  answer happens later, in a task. }
unit blink.fetcher;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  SysUtils, url.gurl, blink.cookie_jar, blink.text_resource_decoder;

type
  THeader = record
    Name, Value: RawByteString;
  end;
  { In the order in which they came. The same name may be there more than once, and capitals make no difference. }
  THeaders = array of THeader;

  { What is allowed if the address belongs to another origin than whoever asks. kNoCors: it may be asked for, but not
    seen. kCors: the other side has to agree. }
  TFetchMode = (kAny, kSameOrigin, kNoCors, kCors);
  { Whether cookies go along: to the same origin, never, or always. }
  TFetchCredentials = (kSameOrigin, kOmit, kInclude);
  { What happens if the server answers that it is somewhere else. }
  TFetchRedirect = (kFollow, kError, kManual);

  { All that there is to know about what is asked for, and by whom. }
  TFetchRequest = record
    Method: RawByteString;
    { Referrer: the page that asks }
    Url, Referrer: TGURL;
    Headers: THeaders;
    Body: RawByteString;
    HasBody: Boolean;
    { of the page that asks. '' if that does not matter }
    Origin: RawByteString;
    Mode: TFetchMode;
    Credentials: TFetchCredentials;
    Redirect: TFetchRedirect;
    { a word, or '' }
    ReferrerPolicy: RawByteString;
    { for the cookies: which page asks, and within which }
    Asker: TCookieAsker;
    class function Get(const AUrl: TGURL): TFetchRequest; static;
  end;

  { how much of it whoever has asked may see }
  TAnswerKind = (kBasic, kCors, kOpaque, kOpaqueRedirect);

  { The answer, with all its bytes. }
  TFetched = record
    { of HTTP }
    Status: LongInt;
    StatusText: RawByteString;
    { where it came from in the end }
    Url: TGURL;
    Headers: THeaders;
    Body: RawByteString;
    Kind: TAnswerKind;
    IsRedirected: Boolean;
    { of kCors: it was asked for with cookies }
    HasCredentials: Boolean;
    { milliseconds until it is there }
    Delay: Double;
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
  { asks for what is not in the address itself: one step, without redirects. False if there is no answer }
  OnFetch: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  { of a blob: address }
  OnFetchBlob: function(const Url: TGURL; out Answer: TFetched): Boolean;

{ The way that everything goes: pages, pictures, scripts, and what scripts ask for themselves. }
function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean; overload;
function Fetch(const Url: TGURL; out Answer: TFetched): Boolean; overload;
function IsXMLMimeType(const S: RawByteString): Boolean;
function IsJavaScriptMimeType(const S: RawByteString): Boolean;
{ of a Content-Type }
function MimeTypeOf(const S: RawByteString): RawByteString;
{ '' if it has none of that name }
function MimeParameter(const S, Name: RawByteString): RawByteString;
procedure AddHeader(var Headers: THeaders; const Name, Value: RawByteString);
{ all of one name, with ', ' between them. False if there is none }
function FindHeader(const Headers: THeaders; const Name: RawByteString; out Value: RawByteString): Boolean;
{ what is said to Url of the page that asks: an address, or '' }
function ReferrerFor(const Url, Page: TGURL; Policy: RawByteString): RawByteString;
{ a header that any page may send to any other }
function IsSafelistedHeader(const Name, Value: RawByteString): Boolean;

var
  { how long all answers so far should have taken, in milliseconds }
  SumOfDelays: Double;

implementation

uses
  url.origin, base.containers.span, base.strings.string_view, net.http_util, blink.network_utils,
  blink.text_encoding;

{ Also if there is one of this name already. }
procedure AddHeader(var Headers: THeaders; const Name, Value: RawByteString);
begin
  SetLength(Headers, Length(Headers) + 1);
  Headers[High(Headers)].Name := Name;
  Headers[High(Headers)].Value := Value;
end;

{ What is before the first semicolon. }
function MimeTypeOf(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  I := Pos(';', S);
  if I = 0 then
    I := Length(S) + 1;
  Result := LowerCase(Trim(Copy(S, 1, I - 1)));
end;

{ Goes through the parameters behind the type. A value may be in quotation marks, and then a backslash makes the next
  character an ordinary one. }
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
    { The first one of this name counts. }
    if Key = Name then
      Exit;
  end;
  Result := '';
end;

{ Those that a browser reads as XML. }
function IsXMLMimeType(const S: RawByteString): Boolean;
begin
  Result := (S = 'text/xml') or (S = 'application/xml') or (S = 'text/xsl') or ((Pos('/', S) > 1) and
    (Copy(S, Length(S) - 3, 4) = '+xml'));
end;

{ All names that JavaScript has ever had. None of them may have anything else behind it. }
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

{ Only the first one: see FindHeader for all of them. }
function TFetched.Header(const Name: RawByteString): RawByteString;
var
  H: THeader;
begin
  for H in Headers do
    if SameText(H.Name, Name) then
      Exit(H.Value);
  Result := '';
end;

{ Some servers send several headers Content-Type. Then the last one that says something counts, as in Chromium }
procedure TakeContentType(const Headers: THeaders; out MimeType, Charset: RawByteString);
var
  H: THeader;
  HadCharset: Boolean;
  Boundary: RawByteString;
begin
  MimeType := '';
  Charset := '';
  HadCharset := False;
  for H in Headers do
    if SameText(H.Name, 'Content-Type') then
      ParseContentType(H.Value, MimeType, Charset, HadCharset, Boundary);
end;

function TFetched.MimeType: RawByteString;
var
  Charset: RawByteString;
begin
  TakeContentType(Headers, Result, Charset);
end;

function TFetched.Charset: RawByteString;
var
  MimeType: RawByteString;
begin
  TakeContentType(Headers, MimeType, Result);
end;

function TFetched.IsOk: Boolean;
begin
  Result := (Status >= 200) and (Status < 300);
end;

{ Finds out how the bytes are encoded and makes text of them. Encoding says what it was. }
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
    { The three marks that a text can begin with. }
    if Copy(Body, 1, 3) = #$EF#$BB#$BF then
      Encoding := 'UTF-8'
    else if Copy(Body, 1, 2) = #$FE#$FF then
      Encoding := 'UTF-16BE'
    else if Copy(Body, 1, 2) = #$FF#$FE then
      Encoding := 'UTF-16LE';
    Result := TTextEncoding.Create(Encoding).Decode(AsByteSpan(Body));
    { The mark itself is not part of the text. }
    if (Result <> '') and (Result[1] = #$FEFF) then
      Delete(Result, 1, 1);
    Exit;
  end;
  { The server says nothing: the text is searched for a hint, such as @charset or meta. }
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

{ A data: address has everything in it: a type, maybe the word base64, a comma and the data. }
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
  { Without a type it is plain text, but with the parameters that it has. }
  if (Kind <> '') and (Kind[1] = ';') then
    Kind := 'text/plain' + Kind;
  if Pos('/', Kind) < 2 then
    Kind := 'text/plain;charset=US-ASCII';
  Data := nil;
  { Nothing behind the comma is no error. }
  Result := ReadDataUrl(Url, Data) or (I = Length(Content));
  if not Result then
    Exit;
  Answer.Status := 200;
  Answer.StatusText := 'OK';
  AddHeader(Answer.Headers, 'Content-Type', Kind);
  if Data <> nil then
    SetString(Answer.Body, PAnsiChar(@Data[0]), Length(Data));
end;

{ As the browser itself asks for something: with cookies, and without looking at origins. }
class function TFetchRequest.Get(const AUrl: TGURL): TFetchRequest;
begin
  Result.Method := 'GET';
  Result.Url := AUrl;
  Result.Referrer := GURL;
  Result.Headers := nil;
  Result.Body := '';
  Result.HasBody := False;
  Result.Origin := '';
  Result.Mode := TFetchMode.kAny;
  Result.Credentials := TFetchCredentials.kInclude;
  Result.Redirect := TFetchRedirect.kFollow;
  Result.ReferrerPolicy := '';
  Result.Asker := Default(TCookieAsker);
end;

{ All of one name, with a comma between them, as the standard joins them. }
function FindHeader(const Headers: THeaders; const Name: RawByteString; out Value: RawByteString): Boolean;
var
  H: THeader;
begin
  Result := False;
  Value := '';
  for H in Headers do
    if SameText(H.Name, Name) then
    begin
      if Result then
        Value := Value + ', ';
      Value := Value + H.Value;
      Result := True;
    end;
end;

{ The header Referer, and document.referrer. The policy of the page says how much others may know of its address. }
function ReferrerFor(const Url, Page: TGURL; Policy: RawByteString): RawByteString;
var
  Whole, Short: RawByteString;
  IsSame, IsDowngrade: Boolean;
begin
  if not Page.IsValid or not Page.SchemeIsHTTPOrHTTPS then
    Exit('');
  if Policy = '' then
    Policy := 'strict-origin-when-cross-origin';
  { Never with a name, a password or the part behind the #. One that is too long is made short. }
  Whole := Page.GetAsReferrer.Spec;
  Short := TOrigin.Create_(Page).Serialize + '/';
  if Length(Whole) > 4096 then
    Whole := Short;
  IsSame := TOrigin.Create_(Page).IsSameOriginWith(Url);
  { From a safe connection to one that others can read. }
  IsDowngrade := Page.SchemeIs('https') and not Url.SchemeIs('https');
  Result := '';
  if Policy = 'unsafe-url' then
    Result := Whole
  else if Policy = 'origin' then
    Result := Short
  else if Policy = 'no-referrer-when-downgrade' then
  begin
    if not IsDowngrade then
      Result := Whole;
  end
  else if Policy = 'same-origin' then
  begin
    if IsSame then
      Result := Whole;
  end
  else if Policy = 'strict-origin' then
  begin
    if not IsDowngrade then
      Result := Short;
  end
  else if Policy = 'origin-when-cross-origin' then
  begin
    Result := Short;
    if IsSame then
      Result := Whole;
  end
  else if Policy = 'strict-origin-when-cross-origin' then
    if IsSame then
      Result := Whole
    else if not IsDowngrade then
      Result := Short;
end;

{ A header that any page may send to any other, as a form could have sent it, too. All others need a question first. }
function IsSafelistedHeader(const Name, Value: RawByteString): Boolean;
var
  Key, Kind: RawByteString;
  C: AnsiChar;
begin
  Key := LowerCase(Name);
  if Length(Value) > 128 then
    Exit(False);
  if (Key = 'accept') or (Key = 'content-type') then
    for C in Value do
      if (C < ' ') and (C <> #9) or (C in ['"', '(', ')', ':', '<', '>', '?', '@', '[', '\', ']', '{', '}', #127]) then
        Exit(False);
  if Key = 'content-type' then
  begin
    Kind := MimeTypeOf(Value);
    Exit((Kind = 'application/x-www-form-urlencoded') or (Kind = 'multipart/form-data') or (Kind = 'text/plain'));
  end;
  if (Key = 'accept-language') or (Key = 'content-language') then
    for C in Value do
      if not (C in ['0'..'9', 'A'..'Z', 'a'..'z', ' ', '*', ',', '-', '.', ';', '=']) then
        Exit(False);
  Result := (Key = 'accept') or (Key = 'accept-language') or (Key = 'content-language');
end;

{ --- }

type
  { One request on its way: one step after the other, until there is an answer that leads nowhere else. }
  TJourney = record
    Request: TFetchRequest;
    { the other side has to agree }
    IsCross: Boolean;
    function SendsCookies: Boolean;
    { of the origin that asks }
    function IsAllowed(const Answer: TFetched): Boolean;
    { asks first whether it may ask at all }
    function Preflight: Boolean;
    function Step(out Answer: TFetched): Boolean;
  end;

{ With kSameOrigin only as long as it has never left the origin that asks. }
function TJourney.SendsCookies: Boolean;
begin
  Result := (Request.Credentials = TFetchCredentials.kInclude) or
    ((Request.Credentials = TFetchCredentials.kSameOrigin) and not IsCross and
    ((Request.Origin = '') or (TOrigin.Create_(Request.Url).Serialize = Request.Origin)));
end;

{ Has the other side said that this origin may see the answer? With cookies an asterisk is not enough. }
function TJourney.IsAllowed(const Answer: TFetched): Boolean;
var
  Value: RawByteString;
begin
  if not FindHeader(Answer.Headers, 'Access-Control-Allow-Origin', Value) then
    Exit(False);
  if (Value = '*') and (Request.Credentials <> TFetchCredentials.kInclude) then
    Exit(True);
  if Value <> Request.Origin then
    Exit(False);
  Result := (Request.Credentials <> TFetchCredentials.kInclude) or
    (Answer.Header('Access-Control-Allow-Credentials') = 'true');
end;

{ Asks first whether it may ask at all, if the request is one that a plain page could not have made. True if there is no
  need to ask, or if the answer is yes. }
function TJourney.Preflight: Boolean;
var
  Asks: TFetchRequest;
  Answer: TFetched;
  H: THeader;
  Names, Allowed: RawByteString;
  Wanted: array of RawByteString;
  I, J: LongInt;

  { Is Name in a list with commas? An asterisk stands for all, but not if cookies go along. }
  function IsIn(const List, Name: RawByteString): Boolean;
  var
    Rest, Part: RawByteString;
    I: SizeInt;
  begin
    Result := False;
    Rest := List + ',';
    repeat
      I := Pos(',', Rest);
      Part := Trim(Copy(Rest, 1, I - 1));
      Delete(Rest, 1, I);
      if SameText(Part, Name) or ((Part = '*') and (Request.Credentials <> TFetchCredentials.kInclude)) then
        Exit(True);
    until Rest = '';
  end;

begin
  Wanted := nil;
  { The headers that need permission, sorted and each once. }
  for H in Request.Headers do
    if not IsSafelistedHeader(H.Name, H.Value) then
    begin
      J := 0;
      while (J < Length(Wanted)) and (Wanted[J] < LowerCase(H.Name)) do
        Inc(J);
      if (J = Length(Wanted)) or (Wanted[J] <> LowerCase(H.Name)) then
        Insert(LowerCase(H.Name), Wanted, J);
    end;
  { Nothing special about it. }
  if (Wanted = nil) and ((Request.Method = 'GET') or (Request.Method = 'HEAD') or (Request.Method = 'POST')) then
    Exit(True);
  { The question goes to the same address with the method OPTIONS. }
  Asks := TFetchRequest.Get(Request.Url);
  Asks.Method := 'OPTIONS';
  AddHeader(Asks.Headers, 'Accept', '*/*');
  AddHeader(Asks.Headers, 'Access-Control-Request-Method', Request.Method);
  Names := '';
  for I := 0 to High(Wanted) do
  begin
    if I > 0 then
      Names := Names + ',';
    Names := Names + Wanted[I];
  end;
  if Names <> '' then
    AddHeader(Asks.Headers, 'Access-Control-Request-Headers', Names);
  AddHeader(Asks.Headers, 'Origin', Request.Origin);
  if not Assigned(OnFetch) or not OnFetch(Asks, Answer) or not Answer.IsOk or not IsAllowed(Answer) then
    Exit(False);
  { The answer has to allow the method and each of the headers. }
  FindHeader(Answer.Headers, 'Access-Control-Allow-Methods', Allowed);
  if (Request.Method <> 'GET') and (Request.Method <> 'HEAD') and (Request.Method <> 'POST') and
    not IsIn(Allowed, Request.Method) then
    Exit(False);
  FindHeader(Answer.Headers, 'Access-Control-Allow-Headers', Allowed);
  for I := 0 to High(Wanted) do
    if not IsIn(Allowed, Wanted[I]) then
      Exit(False);
  Result := True;
end;

{ Sends the request once, with all headers that the browser adds, and keeps the cookies of the answer. }
function TJourney.Step(out Answer: TFetched): Boolean;
var
  Sent: TFetchRequest;
  Value: RawByteString;
  H: THeader;
begin
  Sent := Request;
  Sent.Headers := Copy(Request.Headers);
  if not FindHeader(Sent.Headers, 'Accept', Value) then
    AddHeader(Sent.Headers, 'Accept', '*/*');
  Value := ReferrerFor(Request.Url, Request.Referrer, Request.ReferrerPolicy);
  if Value <> '' then
    AddHeader(Sent.Headers, 'Referer', Value);
  { Who asks is said to other origins, and whenever something may be changed by the request. }
  if (Request.Origin <> '') and (IsCross and (Request.Mode = TFetchMode.kCors) or ((Request.Method <> 'GET') and
    (Request.Method <> 'HEAD'))) then
    AddHeader(Sent.Headers, 'Origin', Request.Origin);
  if SendsCookies then
  begin
    Value := CookiesFor(Request.Url, Request.Method, Request.Asker);
    if Value <> '' then
      AddHeader(Sent.Headers, 'Cookie', Value);
  end;
  Result := Assigned(OnFetch) and OnFetch(Sent, Answer);
  if Result and SendsCookies then
    for H in Answer.Headers do
      if SameText(H.Name, 'Set-Cookie') then
        TakeCookie(Request.Url, H.Value, Answer.Header('Date'), Request.Asker);
end;

{ Follows redirects and looks at each step whether whoever asks may do and see that. }
function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean;
const
  kMaxRedirects = 20;
var
  J: TJourney;
  I, K: LongInt;
  Place: RawByteString;
  Next: TGURL;
  Delay: Double;

  { A page may not be told why: an answer without anything in it. }
  function Fail: Boolean;
  begin
    Answer.Status := 0;
    Answer.StatusText := '';
    Answer.Headers := nil;
    Answer.Body := '';
    Answer.Delay := Delay;
    Result := False;
  end;

begin
  Answer.Status := 0;
  Answer.StatusText := '';
  Answer.Url := Request.Url;
  Answer.Headers := nil;
  Answer.Body := '';
  Answer.Kind := TAnswerKind.kBasic;
  Answer.IsRedirected := False;
  Answer.HasCredentials := False;
  Answer.Delay := 0;
  Delay := 0;
  if not Request.Url.IsValid then
    Exit(False);
  { These two need no server. }
  if Request.Url.SchemeIs('data') then
  begin
    Result := FetchData(Request.Url, Answer);
    Answer.Url := Request.Url;
    Exit;
  end;
  if Request.Url.SchemeIs('blob') then
  begin
    Result := Assigned(OnFetchBlob) and OnFetchBlob(Request.Url, Answer);
    Answer.Url := Request.Url;
    Exit;
  end;
  { From here on J.Request changes with each step, while Request stays what was asked for. }
  J.Request := Request;
  J.IsCross := False;
  for I := 0 to kMaxRedirects do
  begin
    if (Request.Mode <> TFetchMode.kAny) and (TOrigin.Create_(J.Request.Url).Serialize <> J.Request.Origin) then
      J.IsCross := True;
    { Once it has been elsewhere, it counts as such to the end, even if it comes back. }
    if J.IsCross then
    begin
      if (Request.Mode = TFetchMode.kSameOrigin) or not J.Request.Url.SchemeIsHTTPOrHTTPS then
        Exit(Fail);
      if (Request.Mode = TFetchMode.kNoCors) and (Request.Redirect <> TFetchRedirect.kFollow) then
        Exit(Fail);
      if (Request.Mode = TFetchMode.kCors) and not J.Preflight then
        Exit(Fail);
    end;
    if not J.Step(Answer) then
      Exit(Fail);
    Delay := Delay + Answer.Delay;
    { The time that a real network would have taken, which is only counted here. }
    SumOfDelays := SumOfDelays + Answer.Delay;
    Answer.Url := J.Request.Url;
    Answer.IsRedirected := I > 0;
    Answer.HasCredentials := Request.Credentials = TFetchCredentials.kInclude;
    Answer.Kind := TAnswerKind.kBasic;
    if J.IsCross then
      { What was not allowed is hidden, or the whole of it is an error. }
      if Request.Mode = TFetchMode.kNoCors then
        Answer.Kind := TAnswerKind.kOpaque
      else if Request.Mode = TFetchMode.kCors then
      begin
        Answer.Kind := TAnswerKind.kCors;
        if not J.IsAllowed(Answer) then
          Exit(Fail);
      end;
    Answer.Delay := Delay;
    { Does it lead somewhere else? }
    Place := Answer.Header('Location');
    case Answer.Status of
      301..303, 307, 308: ;
    else
      Exit(True);
    end;
    if Request.Redirect = TFetchRedirect.kError then
      Exit(Fail);
    if Request.Redirect = TFetchRedirect.kManual then
    begin
      Answer.Kind := TAnswerKind.kOpaqueRedirect;
      Exit(True);
    end;
    if Place = '' then
      Exit(True);
    Next := J.Request.Url.Resolve(SV(UTF8Decode(Place)));
    if not Next.IsValid or not Next.SchemeIsHTTPOrHTTPS then
      Exit(Fail);
    { The part behind the # goes along, unless the new address has its own. }
    if J.Request.Url.HasRef and not Next.HasRef then
      Next := Next.Resolve(SV('#' + UTF8Decode(J.Request.Url.Ref)));
    { a second change of the other side: then nobody knows who asks }
    if J.IsCross and (Request.Mode = TFetchMode.kCors) and
      (TOrigin.Create_(Next).Serialize <> TOrigin.Create_(J.Request.Url).Serialize) then
      J.Request.Origin := 'null';
    { A form that was sent is not sent again to the next address, but that is simply asked for. }
    if (Answer.Status = 303) and (J.Request.Method <> 'GET') and (J.Request.Method <> 'HEAD') or
      ((Answer.Status = 301) or (Answer.Status = 302)) and (J.Request.Method = 'POST') then
    begin
      J.Request.Method := 'GET';
      J.Request.Body := '';
      J.Request.HasBody := False;
      for K := High(J.Request.Headers) downto 0 do
        if SameText(Copy(J.Request.Headers[K].Name, 1, 8), 'Content-') then
          Delete(J.Request.Headers, K, 1);
    end;
    { The policy may change on the way. }
    if FindHeader(Answer.Headers, 'Referrer-Policy', Place) then
      J.Request.ReferrerPolicy := LowerCase(Place);
    J.Request.Url := Next;
  end;
  { Too many redirects: they go round in a circle. }
  Result := Fail;
end;

function Fetch(const Url: TGURL; out Answer: TFetched): Boolean;
begin
  Result := Fetch(TFetchRequest.Get(Url), Answer);
end;

end.
