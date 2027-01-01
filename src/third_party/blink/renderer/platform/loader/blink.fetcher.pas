{ blink.fetcher - gets what an address leads to. In place of Chromium 150's
  third_party/blink/renderer/platform/loader/fetch. Copyright 2013 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: whoever has the page says how something is got, and does that at once. What belongs to that
  answer happens later, in a task. }
unit blink.fetcher;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  SysUtils, url.gurl, blink.event_loop, blink.cookie_jar, blink.text_resource_decoder;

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
  { What becomes of an answer that has been kept. kNoStore: neither looks nor keeps. kReload: does not look. kNoCache:
    asks whether it is still good. The last two take it however old it is. }
  TFetchCache = (kDefault, kNoStore, kReload, kNoCache, kForceCache, kOnlyIfCached);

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
    Cache: TFetchCache;
    { What it is for, as Sec-Fetch-Dest says it: document, iframe, image, script, style, font and so on. '' if only a
      script knows that. }
    Destination: RawByteString;
    { for the cookies: which page asks, and within which }
    Asker: TCookieAsker;
    { of a link with the attribute download: whatever comes is saved, and FileName is what the page calls it }
    IsForFile: Boolean;
    FileName: UnicodeString;
    { For the page in the address line, when the browser is another process: the number of its frame, how it changes the
      history, and what the page may not do. The answer may become a page in yet another process then. 0 for all else }
    Frame: Int64;
    Kind, Sandbox: LongInt;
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
    { why there is none: one of the numbers in net.net_errors, or 0 if nobody knows }
    Error: LongInt;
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

type
  { one question to a server that is on its way, without redirects }
  TFetchStep = class
  public
    Answer: TFetched;
    { there is an answer }
    IsThere: Boolean;
    destructor Destroy; override;
    { goes on, and says whether it is over }
    function IsDone: Boolean; virtual; abstract;
  end;

  { A step whose answer was there at once. }
  TReadyStep = class(TFetchStep)
  public
    function IsDone: Boolean; override;
  end;

var
  { asks for what is not in the address itself: one step, without redirects. False if there is no answer }
  OnFetch: function(const Request: TFetchRequest; out Answer: TFetched): Boolean;
  { The same without waiting, for the real network. If it is there, OnFetch is not asked }
  OnStartFetch: function(const Request: TFetchRequest): TFetchStep;
  { In a page process, which reaches neither the network nor files: the browser does the whole of it, with redirects,
    cookies and all checks, and gives the answer. nil in the browser itself }
  OnFetchElsewhere: function(const Request: TFetchRequest): TFetchStep;
  { of a blob: address }
  OnFetchBlob: function(const Url: TGURL; out Answer: TFetched): Boolean;

{ The way that everything goes: pages, pictures, scripts, and what scripts ask for themselves. It waits for the answer,
  but not if that has been asked for with StartFetch or FetchLater and is there. }
function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean; overload;
function Fetch(const Url: TGURL; out Answer: TFetched): Boolean; overload;
{ Asks for something that will be wanted soon. }
procedure StartFetch(const Request: TFetchRequest);
{ For a task that needs the answer. False if Fetch can give it at once. True if it is still on its way: then the task
  has to end, and runs again when the answer is there. }
function FetchLater(const Request: TFetchRequest; Task: TTask): Boolean;
{ lets all go on that are on their way, as far as they can }
procedure AdvanceFetches;
function HasRunningFetches: Boolean;
{ Everything that Fetch does, as a step of somebody else: the browser's side of OnFetchElsewhere. IsDone has to be asked
  again whenever something has come from the network. }
function StartWholeFetch(const Request: TFetchRequest): TFetchStep;
{ forgets them }
procedure DropFetches;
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
  net.net_errors, blaise.platform, url.origin, base.containers.span, base.strings.string_view, net.http_util,
    net.url_util,
  net.registry_controlled_domain, blink.heap,
  content.file_url_loader_factory, blink.network_utils, blink.text_encoding;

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
  { A record holds whatever lay in the memory before, unless it is cleared. A field that was forgotten here, IsForFile,
    once made the browser save the pictures and scripts of pages as downloads. }
  Result := Default(TFetchRequest);
  Result.Method := 'GET';
  Result.Url := AUrl;
  Result.Referrer := GURL;
  Result.Mode := TFetchMode.kAny;
  Result.Credentials := TFetchCredentials.kInclude;
  Result.Redirect := TFetchRedirect.kFollow;
  Result.Cache := TFetchCache.kDefault;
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

{ --- one request on its way --- }

type
  { of whoever asks to the address: the same origin, only the same site, or another one }
  TSiteRelation = (kNone, kSameOrigin, kSameSite, kCrossSite);

  { One step after the other, until there is an answer that leads nowhere else. }
  TFetchJob = class
  private type
    TState = (kBegin, kElsewhere, kNextStep, kPreflight, kAnswer, kDone);
  private
    { FAsked: what was asked for. FRequest changes with each step }
    FAsked, FRequest: TFetchRequest;
    FState: TState;
    FStep: TFetchStep;
    { how many redirects there have been }
    FRedirects: LongInt;
    FDelay: Double;
    { the other side has to agree }
    FIsCross: Boolean;
    { how far from home it has been }
    FSite: TSiteRelation;
    procedure NoteSite;
    procedure AddFetchMetadata(var Sent: TFetchRequest);
    function SendsCookies: Boolean;
    { of the origin that asks }
    function IsAllowed(const Answer: TFetched): Boolean;
    { the headers that need permission, sorted and each once }
    function WantedHeaders: TStringArray;
    { asks whether it may ask at all. False if there is no need to }
    function BeginPreflight: Boolean;
    function PreflightSaysYes(const Answer: TFetched): Boolean;
    procedure Ask(const Request: TFetchRequest);
    procedure Send;
    procedure NextStep;
    procedure TakeAnswer;
    procedure Finish(HasAnswer: Boolean);
    procedure ReadFile;
  public
    Answer: TFetched;
    IsThere: Boolean;
    constructor Create(const Request: TFetchRequest);
    destructor Destroy; override;
    { goes on as far as it can without waiting. True when it is over }
    function Advance: Boolean;
  end;

destructor TFetchStep.Destroy;
begin
  inherited;
end;

function TReadyStep.IsDone: Boolean;
begin
  Result := True;
end;

constructor TFetchJob.Create(const Request: TFetchRequest);
begin
  inherited Create;
  FAsked := Request;
  FRequest := Request;
  Answer.Url := Request.Url;
  Answer.Kind := TAnswerKind.kBasic;
end;

destructor TFetchJob.Destroy;
begin
  FStep.Free;
  inherited;
end;

{ The furthest of all addresses on the way is what counts. }
procedure TFetchJob.NoteSite;
var
  From, To_: TOrigin;
  Site: TSiteRelation;
begin
  if FAsked.Origin = '' then
    Exit;
  Site := TSiteRelation.kCrossSite;
  if FAsked.Origin <> 'null' then
  begin
    From := TOrigin.Create_(TGURL.Create(SV(FAsked.Origin)));
    To_ := TOrigin.Create_(FRequest.Url);
    if From.Serialize = To_.Serialize then
      Site := TSiteRelation.kSameOrigin
    else if (From.Scheme = To_.Scheme) and SameDomainOrHost(From, To_, INCLUDE_PRIVATE_REGISTRIES) then
      Site := TSiteRelation.kSameSite;
  end;
  if Site > FSite then
    FSite := Site;
end;

{ The headers Accept and Sec-Fetch-..., by which a server sees what the answer is for, and may refuse it. After
  services/network/sec_header_helpers.cc. }
procedure TFetchJob.AddFetchMetadata(var Sent: TFetchRequest);
const
  kSites: array[TSiteRelation] of RawByteString = ('none', 'same-origin', 'same-site', 'cross-site');
  kModes: array[TFetchMode] of RawByteString = ('no-cors', 'same-origin', 'no-cors', 'cors');
var
  Value: RawByteString;
  IsPage: Boolean;
begin
  IsPage := (Sent.Destination = 'document') or (Sent.Destination = 'iframe') or (Sent.Destination = 'frame');
  if not FindHeader(Sent.Headers, 'Accept', Value) then
  begin
    Value := '*/*';
    if IsPage then
      Value := 'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,image/apng,*/*;q=0.8'
    else if Sent.Destination = 'image' then
      Value := 'image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8'
    else if Sent.Destination = 'style' then
      Value := 'text/css,*/*;q=0.1';
    AddHeader(Sent.Headers, 'Accept', Value);
  end;
  if IsPage then
    AddHeader(Sent.Headers, 'Upgrade-Insecure-Requests', '1');
  { nobody on the way may see these }
  if not Sent.Url.SchemeIsCryptographic and not IsLocalhost(Sent.Url) then
    Exit;
  AddHeader(Sent.Headers, 'Sec-Fetch-Site', kSites[FSite]);
  if IsPage then
    AddHeader(Sent.Headers, 'Sec-Fetch-Mode', 'navigate')
  else
    AddHeader(Sent.Headers, 'Sec-Fetch-Mode', kModes[Sent.Mode]);
  if Sent.Destination = '' then
    AddHeader(Sent.Headers, 'Sec-Fetch-Dest', 'empty')
  else
    AddHeader(Sent.Headers, 'Sec-Fetch-Dest', Sent.Destination);
end;

{ With kSameOrigin only as long as it has never left the origin that asks. }
function TFetchJob.SendsCookies: Boolean;
begin
  Result := (FRequest.Credentials = TFetchCredentials.kInclude) or
    ((FRequest.Credentials = TFetchCredentials.kSameOrigin) and not FIsCross and
    ((FRequest.Origin = '') or (TOrigin.Create_(FRequest.Url).Serialize = FRequest.Origin)));
end;

{ Has the other side said that this origin may see the answer? With cookies an asterisk is not enough. }
function TFetchJob.IsAllowed(const Answer: TFetched): Boolean;
var
  Value: RawByteString;
begin
  if not FindHeader(Answer.Headers, 'Access-Control-Allow-Origin', Value) then
    Exit(False);
  if (Value = '*') and (FRequest.Credentials <> TFetchCredentials.kInclude) then
    Exit(True);
  if Value <> FRequest.Origin then
    Exit(False);
  Result := (FRequest.Credentials <> TFetchCredentials.kInclude) or
    (Answer.Header('Access-Control-Allow-Credentials') = 'true');
end;

function TFetchJob.WantedHeaders: TStringArray;
var
  H: THeader;
  J: SizeInt;
begin
  Result := nil;
  for H in FRequest.Headers do
    if not IsSafelistedHeader(H.Name, H.Value) then
    begin
      J := 0;
      while (J < Length(Result)) and (Result[J] < LowerCase(H.Name)) do
        Inc(J);
      if (J = Length(Result)) or (Result[J] <> LowerCase(H.Name)) then
        Insert(LowerCase(H.Name), Result, J);
    end;
end;

{ The question goes to the same address with the method OPTIONS, if the request is one that a plain page could not have
  made. }
function TFetchJob.BeginPreflight: Boolean;
var
  Asks: TFetchRequest;
  Names, Name: RawByteString;
begin
  { Nothing special about it. }
  if (WantedHeaders = nil) and ((FRequest.Method = 'GET') or (FRequest.Method = 'HEAD') or
    (FRequest.Method = 'POST')) then
    Exit(False);
  Asks := TFetchRequest.Get(FRequest.Url);
  Asks.Method := 'OPTIONS';
  AddHeader(Asks.Headers, 'Accept', '*/*');
  AddHeader(Asks.Headers, 'Access-Control-Request-Method', FRequest.Method);
  Names := '';
  for Name in WantedHeaders do
  begin
    if Names <> '' then
      Names := Names + ',';
    Names := Names + Name;
  end;
  if Names <> '' then
    AddHeader(Asks.Headers, 'Access-Control-Request-Headers', Names);
  AddHeader(Asks.Headers, 'Origin', FRequest.Origin);
  Ask(Asks);
  Result := True;
end;

{ The answer has to allow the method and each of the headers. }
function TFetchJob.PreflightSaysYes(const Answer: TFetched): Boolean;
var
  Allowed, Name: RawByteString;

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
      if SameText(Part, Name) or ((Part = '*') and (FRequest.Credentials <> TFetchCredentials.kInclude)) then
        Exit(True);
    until Rest = '';
  end;

begin
  if not Answer.IsOk or not IsAllowed(Answer) then
    Exit(False);
  FindHeader(Answer.Headers, 'Access-Control-Allow-Methods', Allowed);
  if (FRequest.Method <> 'GET') and (FRequest.Method <> 'HEAD') and (FRequest.Method <> 'POST') and
    not IsIn(Allowed, FRequest.Method) then
    Exit(False);
  FindHeader(Answer.Headers, 'Access-Control-Allow-Headers', Allowed);
  for Name in WantedHeaders do
    if not IsIn(Allowed, Name) then
      Exit(False);
  Result := True;
end;

{ Over the network, or of whoever plays its part in a test. }
procedure TFetchJob.Ask(const Request: TFetchRequest);
begin
  FreeAndNil(FStep);
  if Assigned(OnStartFetch) then
    FStep := OnStartFetch(Request)
  else
  begin
    FStep := TReadyStep.Create;
    FStep.IsThere := Assigned(OnFetch) and OnFetch(Request, FStep.Answer);
  end;
end;

{ Sends the request once, with all headers that the browser adds. }
procedure TFetchJob.Send;
var
  Sent: TFetchRequest;
  Value: RawByteString;
begin
  Sent := FRequest;
  Sent.Headers := Copy(FRequest.Headers);
  AddFetchMetadata(Sent);
  Value := ReferrerFor(FRequest.Url, FRequest.Referrer, FRequest.ReferrerPolicy);
  if Value <> '' then
    AddHeader(Sent.Headers, 'Referer', Value);
  { Who asks is said to other origins, and whenever something may be changed by the request. }
  if (FRequest.Origin <> '') and (FIsCross and (FRequest.Mode = TFetchMode.kCors) or ((FRequest.Method <> 'GET') and
    (FRequest.Method <> 'HEAD'))) then
    AddHeader(Sent.Headers, 'Origin', FRequest.Origin);
  if SendsCookies then
  begin
    Value := CookiesFor(FRequest.Url, FRequest.Method, FRequest.Asker);
    if Value <> '' then
      AddHeader(Sent.Headers, 'Cookie', Value);
  end;
  Ask(Sent);
  FState := TState.kAnswer;
end;

{ A page may not be told why there is no answer: it gets one without anything in it. }
procedure TFetchJob.Finish(HasAnswer: Boolean);
begin
  IsThere := HasAnswer;
  FState := TState.kDone;
  FreeAndNil(FStep);
  Answer.Delay := FDelay;
  if HasAnswer then
    Exit;
  Answer.Status := 0;
  Answer.StatusText := '';
  Answer.Headers := nil;
  Answer.Body := '';
end;

{ Looks whether whoever asks may do that. }
procedure TFetchJob.NextStep;
begin
  if (FRequest.Mode <> TFetchMode.kAny) and (TOrigin.Create_(FRequest.Url).Serialize <> FRequest.Origin) then
    FIsCross := True;
  NoteSite;
  { Once it has been elsewhere, it counts as such to the end, even if it comes back. }
  if FIsCross then
  begin
    if (FRequest.Mode = TFetchMode.kSameOrigin) or not FRequest.Url.SchemeIsHTTPOrHTTPS or
      (FRequest.Mode = TFetchMode.kNoCors) and (FRequest.Redirect <> TFetchRedirect.kFollow) then
    begin
      Finish(False);
      Exit;
    end;
    if (FRequest.Mode = TFetchMode.kCors) and BeginPreflight then
    begin
      FState := TState.kPreflight;
      Exit;
    end;
  end;
  Send;
end;

{ Keeps the cookies, and looks whether whoever asks may see the answer, and whether it leads somewhere else. }
procedure TFetchJob.TakeAnswer;
const
  kMaxRedirects = 20;
var
  H: THeader;
  Place: RawByteString;
  Next: TGURL;
  K: SizeInt;
begin
  if not FStep.IsThere then
  begin
    { only a page as a whole says why }
    if FRequest.Mode = TFetchMode.kAny then
      Answer.Error := FStep.Answer.Error;
    Finish(False);
    Exit;
  end;
  Answer := FStep.Answer;
  if SendsCookies then
    for H in Answer.Headers do
      if SameText(H.Name, 'Set-Cookie') then
        TakeCookie(FRequest.Url, H.Value, Answer.Header('Date'), FRequest.Asker);
  FDelay := FDelay + Answer.Delay;
  { The time that a real network would have taken, which is only counted here. }
  SumOfDelays := SumOfDelays + Answer.Delay;
  Answer.Url := FRequest.Url;
  Answer.IsRedirected := FRedirects > 0;
  Answer.HasCredentials := FRequest.Credentials = TFetchCredentials.kInclude;
  Answer.Kind := TAnswerKind.kBasic;
  if FIsCross then
    { What was not allowed is hidden, or the whole of it is an error. }
    if FRequest.Mode = TFetchMode.kNoCors then
      Answer.Kind := TAnswerKind.kOpaque
    else if FRequest.Mode = TFetchMode.kCors then
    begin
      Answer.Kind := TAnswerKind.kCors;
      if not IsAllowed(Answer) then
      begin
        Finish(False);
        Exit;
      end;
    end;
  { Does it lead somewhere else? }
  Place := Answer.Header('Location');
  case Answer.Status of
    301..303, 307, 308: ;
  else
    Finish(True);
    Exit;
  end;
  if FRequest.Redirect = TFetchRedirect.kError then
  begin
    Finish(False);
    Exit;
  end;
  if FRequest.Redirect = TFetchRedirect.kManual then
  begin
    Answer.Kind := TAnswerKind.kOpaqueRedirect;
    Finish(True);
    Exit;
  end;
  if Place = '' then
  begin
    Finish(True);
    Exit;
  end;
  Next := FRequest.Url.Resolve(SV(UTF8Decode(Place)));
  { Too many of them go round in a circle. }
  if not Next.IsValid or not Next.SchemeIsHTTPOrHTTPS or (FRedirects = kMaxRedirects) then
  begin
    Answer.Error := ERR_UNSAFE_REDIRECT;
    if FRedirects = kMaxRedirects then
      Answer.Error := ERR_TOO_MANY_REDIRECTS;
    Finish(False);
    Exit;
  end;
  Inc(FRedirects);
  { The part behind the # goes along, unless the new address has its own. }
  if FRequest.Url.HasRef and not Next.HasRef then
    Next := Next.Resolve(SV('#' + UTF8Decode(FRequest.Url.Ref)));
  { a second change of the other side: then nobody knows who asks }
  if FIsCross and (FRequest.Mode = TFetchMode.kCors) and
    (TOrigin.Create_(Next).Serialize <> TOrigin.Create_(FRequest.Url).Serialize) then
    FRequest.Origin := 'null';
  { A form that was sent is not sent again to the next address, but that is simply asked for. }
  if (Answer.Status = 303) and (FRequest.Method <> 'GET') and (FRequest.Method <> 'HEAD') or
    ((Answer.Status = 301) or (Answer.Status = 302)) and (FRequest.Method = 'POST') then
  begin
    FRequest.Method := 'GET';
    FRequest.Body := '';
    FRequest.HasBody := False;
    { these are of what was asked for as well }
    FRequest.Headers := Copy(FRequest.Headers);
    for K := High(FRequest.Headers) downto 0 do
      if SameText(Copy(FRequest.Headers[K].Name, 1, 8), 'Content-') then
        Delete(FRequest.Headers, K, 1);
  end;
  { The policy may change on the way. }
  if FindHeader(Answer.Headers, 'Referrer-Policy', Place) then
    FRequest.ReferrerPolicy := LowerCase(Place);
  FRequest.Url := Next;
  FState := TState.kNextStep;
end;

{ A file of this computer. Only pages that are files themselves get one, and only to show it: a picture, a script, a
  style sheet, a frame. What a script asks for in order to read it does not come through, or a page that somebody has
  saved could look at all that is on the computer, and send it away. Fonts are asked for as if they were to be read, but
  no script sees anything of them. The same rules as in the original. }
procedure TFetchJob.ReadFile;
var
  Loaded: TLoadedFile;
begin
  if not FRequest.Asker.IsOfFile or not (FRequest.Mode in [TFetchMode.kAny, TFetchMode.kNoCors]) and
    (FRequest.Destination <> 'font') then
  begin
    Answer.Error := ERR_ACCESS_DENIED;
    Finish(False);
    Exit;
  end;
  Answer.Error := LoadFile(FRequest.Url, Loaded);
  if Answer.Error = OK then
  begin
    Answer.Status := 200;
    Answer.StatusText := 'OK';
    Answer.Url := Loaded.Url;
    Answer.Body := Loaded.Bytes;
    if FRequest.Mode <> TFetchMode.kAny then
      Answer.Kind := TAnswerKind.kOpaque;
    AddHeader(Answer.Headers, 'Content-Type', Loaded.ContentType);
  end;
  Finish(Answer.Error = OK);
end;

function TFetchJob.Advance: Boolean;
begin
  repeat
    case FState of
      TState.kBegin:
        { These need no server. }
        if not FRequest.Url.IsValid then
          Finish(False)
        else if FRequest.Url.SchemeIs('data') then
        begin
          IsThere := FetchData(FRequest.Url, Answer);
          Answer.Url := FRequest.Url;
          Finish(IsThere);
        end
        else if FRequest.Url.SchemeIs('blob') then
        begin
          IsThere := Assigned(OnFetchBlob) and OnFetchBlob(FRequest.Url, Answer);
          Answer.Url := FRequest.Url;
          FState := TState.kDone;
        end
        else if Assigned(OnFetchElsewhere) then
        begin
          FStep := OnFetchElsewhere(FRequest);
          FState := TState.kElsewhere;
        end
        else if FRequest.Url.SchemeIsFile then
          ReadFile
        else
          FState := TState.kNextStep;
      TState.kElsewhere:
        begin
          if not FStep.IsDone then
            Exit(False);
          Answer := FStep.Answer;
          IsThere := FStep.IsThere;
          FState := TState.kDone;
          FreeAndNil(FStep);
        end;
      TState.kNextStep:
        NextStep;
      TState.kPreflight:
        begin
          if not FStep.IsDone then
            Exit(False);
          if FStep.IsThere and PreflightSaysYes(FStep.Answer) then
            Send
          else
            Finish(False);
        end;
      TState.kAnswer:
        begin
          if not FStep.IsDone then
            Exit(False);
          TakeAnswer;
        end;
    end;
  until FState = TState.kDone;
  Result := True;
end;

{ --- those that nobody waits for --- }

type
  { They go on while other things happen. }
  TRunningFetches = class(TGarbageCollected)
  public
    Items: array of record
      Job: TFetchJob;
      { runs when the answer is there; nil if nobody has asked for it yet }
      Task: TTask;
      { the same one once it has been told that the answer is there }
      Told: TTask;
      IsDone: Boolean;
      Since: Int64;
    end;
    procedure Trace(Visitor: TVisitor); override;
    procedure Remove(Index: SizeInt);
    { -1 if there is none }
    function Find(const Request: TFetchRequest): SizeInt;
  end;

const
  { so long an answer is kept that was asked for in advance, in microseconds }
  kUnusedPreloadTimeout = 60 * 1000000;

var
  Running: TPersistent<TRunningFetches>;

procedure TRunningFetches.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Items) do
  begin
    Visitor.Trace(Items[I].Task);
    Visitor.Trace(Items[I].Told);
  end;
end;

procedure TRunningFetches.Remove(Index: SizeInt);
begin
  Items[Index].Job.Free;
  Delete(Items, Index, 1);
end;

{ Would the two get the same answer? What a frame gets when it is sent elsewhere is only for that frame: if the page is
  shown by another process, the answer says no more than that nothing comes here. }
function IsSameRequest(const A, B: TFetchRequest): Boolean;
var
  I: SizeInt;
begin
  Result := (A.Method = B.Method) and (A.Destination = B.Destination) and (A.Cache = B.Cache) and
    (A.Url.Spec = B.Url.Spec) and (A.Mode = B.Mode) and (A.IsForFile = B.IsForFile) and (A.Frame = B.Frame) and
    (A.Credentials = B.Credentials) and (A.Redirect = B.Redirect) and (A.Origin = B.Origin) and
    (A.ReferrerPolicy = B.ReferrerPolicy) and (A.Referrer.Spec = B.Referrer.Spec) and (A.Body = B.Body) and
    (Length(A.Headers) = Length(B.Headers));
  if Result then
    for I := 0 to High(A.Headers) do
      if (A.Headers[I].Name <> B.Headers[I].Name) or (A.Headers[I].Value <> B.Headers[I].Value) then
        Exit(False);
end;

{ An answer whose task was canceled before it came to take it is passed over. It would be old by now, and a frame that is
  sent to the same address once more would get the one of the first time. }
function TRunningFetches.Find(const Request: TFetchRequest): SizeInt;
begin
  for Result := 0 to High(Items) do
    if ((Items[Result].Told = nil) or not Items[Result].Told.IsCanceled) and
      IsSameRequest(Items[Result].Job.FAsked, Request) then
      Exit;
  Result := -1;
end;

procedure AdvanceFetches;
var
  I: SizeInt;
  R: TRunningFetches;
begin
  R := Running.Obj;
  if R = nil then
    Exit;
  I := 0;
  while I < Length(R.Items) do
  begin
    { nobody wants it any more }
    if (R.Items[I].Task <> nil) and R.Items[I].Task.IsCanceled or
      (R.Items[I].Told <> nil) and R.Items[I].Told.IsCanceled or
      R.Items[I].IsDone and (PlatformMicros - R.Items[I].Since > kUnusedPreloadTimeout) then
    begin
      R.Remove(I);
      Continue;
    end;
    if not R.Items[I].IsDone and R.Items[I].Job.Advance then
    begin
      R.Items[I].IsDone := True;
      R.Items[I].Since := PlatformMicros;
      if R.Items[I].Task <> nil then
        PostTask(R.Items[I].Task, R.Items[I].Job.Answer.Delay);
      { it is told only once }
      R.Items[I].Told := R.Items[I].Task;
      R.Items[I].Task := nil;
    end;
    Inc(I);
  end;
end;

function HasRunningFetches: Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Running.Obj <> nil then
    for I := 0 to High(Running.Obj.Items) do
      if not Running.Obj.Items[I].IsDone then
        Exit(True);
end;

procedure StartFetch(const Request: TFetchRequest);
var
  I: SizeInt;
begin
  { in a test everything is there at once }
  if not Assigned(OnStartFetch) and not Assigned(OnFetchElsewhere) or not Request.Url.SchemeIsHTTPOrHTTPS then
    Exit;
  if Running.Obj = nil then
    Running.Obj := TRunningFetches.Create;
  if Running.Obj.Find(Request) >= 0 then
    Exit;
  I := Length(Running.Obj.Items);
  SetLength(Running.Obj.Items, I + 1);
  Running.Obj.Items[I].Job := TFetchJob.Create(Request);
  { the first question goes out now }
  if Running.Obj.Items[I].Job.Advance then
  begin
    Running.Obj.Items[I].IsDone := True;
    Running.Obj.Items[I].Since := PlatformMicros;
  end;
end;

function FetchLater(const Request: TFetchRequest; Task: TTask): Boolean;
var
  I: SizeInt;
begin
  StartFetch(Request);
  if Running.Obj = nil then
    Exit(False);
  I := Running.Obj.Find(Request);
  if (I < 0) or Running.Obj.Items[I].IsDone then
    Exit(False);
  if Running.Obj.Items[I].Task <> nil then
  begin
    { somebody else waits for the same: so it is asked for twice, but then the second comes from the cache }
    I := Length(Running.Obj.Items);
    SetLength(Running.Obj.Items, I + 1);
    Running.Obj.Items[I].Job := TFetchJob.Create(Request);
  end;
  Running.Obj.Items[I].Task := Task;
  Result := True;
end;

procedure DropFetches;
begin
  if Running.Obj <> nil then
    while Running.Obj.Items <> nil do
      Running.Obj.Remove(High(Running.Obj.Items));
end;

{ --- for those that wait --- }

function Fetch(const Request: TFetchRequest; out Answer: TFetched): Boolean;
var
  Job: TFetchJob;
  I: SizeInt;
begin
  Job := nil;
  if Running.Obj <> nil then
  begin
    I := Running.Obj.Find(Request);
    { one whose task has not run yet is left to that }
    if (I >= 0) and (Running.Obj.Items[I].Task = nil) then
    begin
      Job := Running.Obj.Items[I].Job;
      Delete(Running.Obj.Items, I, 1);
    end;
  end;
  if Job = nil then
    Job := TFetchJob.Create(Request);
  while not Job.Advance do
  begin
    { the others go on meanwhile }
    WaitForNetwork(-1);
    AdvanceFetches;
  end;
  Answer := Job.Answer;
  Result := Job.IsThere;
  Job.Free;
end;

type
  { a TFetchJob that belongs to nobody here }
  TWholeStep = class(TFetchStep)
  public
    Job: TFetchJob;
    destructor Destroy; override;
    function IsDone: Boolean; override;
  end;

destructor TWholeStep.Destroy;
begin
  Job.Free;
  inherited;
end;

function TWholeStep.IsDone: Boolean;
begin
  if Job = nil then
    Exit(True);
  Result := Job.Advance;
  if not Result then
    Exit;
  Answer := Job.Answer;
  IsThere := Job.IsThere;
  FreeAndNil(Job);
end;

function StartWholeFetch(const Request: TFetchRequest): TFetchStep;
var
  Step: TWholeStep;
begin
  Step := TWholeStep.Create;
  Step.Job := TFetchJob.Create(Request);
  Result := Step;
end;

function Fetch(const Url: TGURL; out Answer: TFetched): Boolean;
begin
  Result := Fetch(TFetchRequest.Get(Url), Answer);
end;

end.
