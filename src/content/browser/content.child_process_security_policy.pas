{ content.child_process_security_policy - what a page process may ask the browser for. In place of Chromium 150's
  content/browser/child_process_security_policy_impl.*, content/browser/site_info.*, the checks in
  services/network/cors/cors_url_loader_factory.cc, and content/browser/renderer_host/ancestor_throttle.cc. Copyright
  2012-2025 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Each page process belongs to one site, for example https://example.com with all that ends in .example.com. As soon as
  it has the first page of a site it is locked to it. All that Blink says in there about who asks could be a lie, if a
  page has found a mistake in this program and does what it wants with its process. So the browser believes only what
  fits to the site of the process, and puts right or refuses the rest.

  A page may have parts of other sites in it, in iframes. In this version these are in the process of the page around
  them, so the process may also speak for the origins of all documents that the browser has handed to it for an iframe:
  its guests. That is the largest hole that is left. Whoever breaks out of the scripts of a page can put a page of
  another site into it, and read that, as far as the other site lets itself be shown within others. It does not help him
  much, because hardly any site sends cookies along then that say who the person is; see SameSite in net.cookie_monster.
    }
unit content.child_process_security_policy;

{$mode delphi}{$H+}

interface

uses
  url.gurl, blink.cookie_jar, blink.fetcher;

const
  { the site of all files of this computer }
  kSiteOfFiles = 'file:';

type
  TSiteLock = class
  private
    FGuests: array of RawByteString;
    { where the browser itself has sent this process }
    FCommanded: array of RawByteString;
    FMediaUrls: TArray<RawByteString>;
    function IsCommanded(const Request: TFetchRequest): Boolean;
    { makes what is said about who asks true, or at least harmless }
    procedure CleanAsker(var Asker: TCookieAsker);
  public
    { '' until it has got a page: then it belongs to nobody, and may ask only for what the browser orders }
    Site: RawByteString;
    { May this stand in the address line for one of its pages? That goes also for what says nothing of a site, such as
      data: }
    function AllowsAddress(const Address: UnicodeString): Boolean;
    { May it speak for this origin, as it is written in the header Origin? 'null' is nobody, so everybody may }
    function AllowsOrigin(const Origin: RawByteString): Boolean;
    { is the address of the site, or of a guest? }
    function AllowsUrl(const Url: TGURL): Boolean;
    { Somebody has asked for this address outside the page: in the address line, or in the list of old tabs }
    procedure Command(const Url: TGURL);
    { Puts it right. False if it is not allowed. The answer to it has to go through CleanAnswer }
    function CheckRequest(var Request: TFetchRequest): Boolean;
    { Takes out what the page must not get. False if it gets nothing at all }
    function CleanAnswer(const Request: TFetchRequest; var Answer: TFetched): Boolean;
    { for document.cookie }
    function CheckCookies(const Page: TGURL; var Asker: TCookieAsker): Boolean;
    { of a storage area: an origin, and maybe ^ and the site of the page around it }
    function AllowsArea(const Key: UnicodeString): Boolean;
    { of a WebSocket }
    function CheckSocket(const Url: TGURL; const Origin: RawByteString; var Asker: TCookieAsker): Boolean;
    { the guests go with the page that they were in }
    procedure ForgetGuests;
  end;

{ To which process a page of this address belongs. '' for one that has no site, such as about:blank }
function SiteForUrl(const Url: TGURL): RawByteString;
{ Does the page let itself be shown within one of Top? Top is not valid if there are several sites around it }
function AllowsFraming(const Answer: TFetched; const Top: TGURL): Boolean;

implementation

uses
  SysUtils, base.strings.string_view, net.cookie_monster, network.orb, url.origin, blink.fetch_headers,
  net.net_errors;

const
  { as many are remembered }
  kMostCommanded = 100;
  { an origin that belongs to nobody, as Blink writes it for a page in a sandbox }
  kNobody = 'data:,';

function SiteForUrl(const Url: TGURL): RawByteString;
begin
  if not Url.IsValid or Url.SchemeIs('about') or Url.SchemeIs('javascript') then Exit('');
  if Url.SchemeIsFile then Exit(kSiteOfFiles);
  { it has the origin that made it in it }
  if Url.SchemeIs('blob') then Exit(SiteForUrl(TGURL.Create(SV(Url.GetContent))));
  Result := SiteOf(Url);
  { for example data: they are all together in one, which has nothing that is worth stealing }
  if Result = '' then Result := Url.Scheme + ':';
end;

{ --- TSiteLock --- }

function TSiteLock.AllowsOrigin(const Origin: RawByteString): Boolean;
var
  Url: TGURL;
  Guest: RawByteString;
begin
  if Origin = 'null' then Exit(True);
  if Site = '' then Exit(False);
  Url := TGURL.Create(SV(Origin));
  { It must be written as we would write it. Otherwise it could mean one thing here and another one for a server. }
  if not Url.IsValid or not Url.SchemeIsHTTPOrHTTPS or (TOrigin.Create_(Url).Serialize <> Origin) then Exit(False);
  if SiteForUrl(Url) = Site then Exit(True);
  for Guest in FGuests do
    if Guest = Origin then Exit(True);
  Result := False;
end;

function TSiteLock.AllowsUrl(const Url: TGURL): Boolean;
begin
  if not Url.IsValid or (Site = '') then Exit(False);
  if Url.SchemeIsHTTPOrHTTPS then Exit(AllowsOrigin(TOrigin.Create_(Url).Serialize));
  Result := SiteForUrl(Url) = Site;
end;

function TSiteLock.AllowsAddress(const Address: UnicodeString): Boolean;
var
  Url: TGURL;
begin
  if Address = '' then Exit(True);
  Url := TGURL.Create(SV(UTF8Encode(Address)));
  if not Url.IsValid then Exit(False);
  if Url.SchemeIs('about') or Url.SchemeIs('data') then Exit(True);
  Result := (Site <> '') and (SiteForUrl(Url) = Site);
end;

procedure TSiteLock.Command(const Url: TGURL);
begin
  if not Url.IsValid then Exit;
  if Length(FCommanded) >= kMostCommanded then Delete(FCommanded, 0, 1);
  Insert(RawByteString(Url.Spec), FCommanded, Length(FCommanded));
end;

function TSiteLock.IsCommanded(const Request: TFetchRequest): Boolean;
var
  Spec: RawByteString;
begin
  { what belongs to the site it can have anyway }
  if (Site <> '') and (SiteForUrl(Request.Url) = Site) then Exit(True);
  if Request.Method <> 'GET' then Exit(False);
  for Spec in FCommanded do
    if Spec = Request.Url.Spec then Exit(True);
  Result := False;
end;

procedure TSiteLock.CleanAsker(var Asker: TCookieAsker);
begin
  Asker.IsPage := True;
  Asker.IsOfFile := Site = kSiteOfFiles;
  { whoever says that he is somebody else is a stranger }
  if not AllowsUrl(Asker.Initiator) then Asker.Initiator := TGURL.Create(SV(kNobody));
  { a guest is never in the address line }
  if Asker.TopPage.IsValid and (SiteForUrl(Asker.TopPage) <> Site) then Asker.TopPage := GURL;
  if (Asker.TopSite <> Site) and (Asker.TopSite <> SiteOf(TGURL.Create(SV(kNobody)))) then Asker.TopSite := Site;
end;

function TSiteLock.CheckRequest(var Request: TFetchRequest): Boolean;
var
  I: SizeInt;
  IsPage, IsFrame: Boolean;
begin
  Result := False;
  if not Request.Url.IsValid then Exit;
  { Before the first page there is nobody who could ask. Only what the browser has ordered may be fetched. Which site it
    is comes out at the end, as the address may lead elsewhere. }
  if (Site = '') and not ((Request.Destination = 'document') and IsCommanded(Request)) then Exit;
  if Request.Url.SchemeIsFile then
  begin
    if Site <> kSiteOfFiles then Exit;
  end
  else if not Request.Url.SchemeIsHTTPOrHTTPS then Exit;
  { Whatever is in the first line and in the headers must not be able to begin a new line. Then it would be another
    request, for which nobody was asked. }
  if not IsToken(Request.Method) or IsForbiddenMethod(Request.Method) then Exit;
  { it could belong to somebody else }
  Request.Headers := Copy(Request.Headers);
  for I := High(Request.Headers) downto 0 do
    if not IsToken(Request.Headers[I].Name) or not IsHeaderValue(Request.Headers[I].Value) or
      IsForbiddenRequestHeader(Request.Headers[I].Name, Request.Headers[I].Value) then Delete(Request.Headers, I, 1);
  if not AllowsUrl(Request.Referrer) then Request.Referrer := GURL;
  IsPage := Request.Destination = 'document';
  IsFrame := Request.Destination = 'iframe';
  if IsPage or IsFrame then
  begin
    Request.Mode := TFetchMode.kAny;
    Request.Credentials := TFetchCredentials.kInclude;
    Request.Redirect := TFetchRedirect.kFollow;
    if IsPage and (Request.Frame = 0) then Exit;
    { The person has written the address, or the browser wants an old page back. Then nobody has asked, and all cookies
      go along. }
    if IsPage and not Request.Asker.IsPage and IsCommanded(Request) then
    begin
      Request.Asker := Default(TCookieAsker);
      Request.Asker.IsMainFrame := True;
      Request.Asker.IsOfFile := Site = kSiteOfFiles;
      Request.Origin := '';
      Exit(True);
    end;
    if not AllowsOrigin(Request.Origin) then Request.Origin := 'null';
  end
  else
  begin
    if Request.Origin = '' then Request.Origin := 'null';
    if not AllowsOrigin(Request.Origin) then Exit;
    { Only whoever reads answers says that he wants to see where an address leads. }
    if (Request.Redirect = TFetchRedirect.kManual) and (Request.Mode = TFetchMode.kAny) then Exit;
  end;
  CleanAsker(Request.Asker);
  Request.Asker.IsMainFrame := IsPage;
  Result := True;
end;

function TSiteLock.CleanAnswer(const Request: TFetchRequest; var Answer: TFetched): Boolean;
var
  I: SizeInt;
  Origin: RawByteString;
begin
  { cookies that no script may see must not be in the memory of the process either }
  Answer.Headers := Copy(Answer.Headers);
  for I := High(Answer.Headers) downto 0 do
    if SameText(Answer.Headers[I].Name, 'Set-Cookie') or SameText(Answer.Headers[I].Name, 'Set-Cookie2') then
      Delete(Answer.Headers, I, 1);
  if Request.Destination = 'document' then Exit(True);
  Origin := TOrigin.Create_(Answer.Url).Serialize;
  if Request.Destination = 'iframe' then
  begin
    if not AllowsFraming(Answer, Request.Asker.TopPage) then
    begin
      Answer := Default(TFetched);
      Answer.Error := ERR_BLOCKED_BY_RESPONSE;
      Exit(False);
    end;
    if not AllowsOrigin(Origin) then Insert(Origin, FGuests, Length(FGuests));
    Exit(True);
  end;
  { its own files, and what the other side has said that it may be read }
  if (Origin = Request.Origin) and (Origin <> 'null') or (Answer.Kind = TAnswerKind.kCors) or
    (Site = kSiteOfFiles) and Answer.Url.SchemeIsFile then Exit(True);
  if Answer.Kind = TAnswerKind.kOpaqueRedirect then
  begin
    { where it leads is a secret }
    Answer.Headers := nil;
    Answer.Body := '';
    Exit(True);
  end;
  if not BlocksOpaqueResponse(Answer, FMediaUrls) then Exit(True);
  Answer := Default(TFetched);
  Result := False;
end;

function TSiteLock.CheckCookies(const Page: TGURL; var Asker: TCookieAsker): Boolean;
begin
  Result := Page.SchemeIsHTTPOrHTTPS and AllowsUrl(Page);
  CleanAsker(Asker);
  Asker.IsMainFrame := False;
end;

function TSiteLock.AllowsArea(const Key: UnicodeString): Boolean;
var
  Origin, Around: RawByteString;
  At_: SizeInt;
begin
  Origin := UTF8Encode(Key);
  At_ := Pos('^', Origin);
  if At_ > 0 then
  begin
    Around := Copy(Origin, At_ + 1, Length(Origin));
    Origin := Copy(Origin, 1, At_ - 1);
    if (Around <> Site) and (Around <> SiteOf(TGURL.Create(SV(kNobody)))) then Exit(False);
  end;
  if Origin = 'file://' then Exit(Site = kSiteOfFiles);
  Result := (Origin <> 'null') and AllowsOrigin(Origin);
  { what a site has as a guest is not what it has at home }
  if Result and (At_ = 0) then Result := SiteForUrl(TGURL.Create(SV(Origin))) = Site;
end;

function TSiteLock.CheckSocket(const Url: TGURL; const Origin: RawByteString; var Asker: TCookieAsker): Boolean;
begin
  Result := (Site <> '') and Url.IsValid and (Url.SchemeIs('ws') or Url.SchemeIs('wss')) and AllowsOrigin(Origin);
  CleanAsker(Asker);
  Asker.IsMainFrame := False;
end;

procedure TSiteLock.ForgetGuests;
begin
  FGuests := nil;
end;

{ --- may it be shown within another page? --- }

{ One word of the list in frame-ancestors: *, 'self', https:, or [scheme://]host[:port], whose host may begin with *. }
function MatchesSource(Word: RawByteString; const Top, Self_: TGURL): Boolean;
var
  Scheme, Host, Port: RawByteString;
  At_: SizeInt;

  { http also stands for https, as the original has it }
  function IsScheme(const Wanted: RawByteString): Boolean;
  begin
    Result := Top.SchemeIs(Wanted) or (Wanted = 'http') and Top.SchemeIs('https');
  end;

begin
  Word := LowerCase(Word);
  if Word = '*' then Exit(Top.SchemeIsHTTPOrHTTPS);
  if Word = '''self''' then Exit(TOrigin.Create_(Top).IsSameOriginWith(Self_));
  if Copy(Word, 1, 1) = '''' then Exit(False);
  Scheme := '';
  At_ := Pos('://', Word);
  if At_ > 0 then
  begin
    Scheme := Copy(Word, 1, At_ - 1);
    Delete(Word, 1, At_ + 2);
  end
  else if Copy(Word, Length(Word), 1) = ':' then Exit(IsScheme(Copy(Word, 1, Length(Word) - 1)));
  { a path means nothing here }
  At_ := Pos('/', Word);
  if At_ > 0 then SetLength(Word, At_ - 1);
  Host := Word;
  Port := '';
  At_ := LastDelimiter(':', Word);
  if At_ > 0 then
  begin
    Host := Copy(Word, 1, At_ - 1);
    Port := Copy(Word, At_ + 1, Length(Word));
  end;
  if Scheme = '' then Scheme := Self_.Scheme;
  if not IsScheme(Scheme) then Exit(False);
  if Host = '*' then Result := True
  else if Copy(Host, 1, 2) = '*.' then
    Result := (Length(Top.Host) > Length(Host) - 1) and
      (Copy(Top.Host, Length(Top.Host) - Length(Host) + 2, Length(Host)) = Copy(Host, 2, Length(Host)))
  else Result := Top.Host = Host;
  if not Result or (Port = '*') then Exit;
  if Port = '' then Result := not Top.HasPort
  else Result := (Port = Top.Port) or not Top.HasPort and (StrToIntDef(string(Port), 0) = Top.EffectiveIntPort);
end;

{ The directive frame-ancestors of Content-Security-Policy, and if there is none the older header X-Frame-Options. }
function AllowsFraming(const Answer: TFetched; const Top: TGURL): Boolean;
var
  H: THeader;
  Policies, Directive, Word, Value: RawByteString;
  HasPolicy, IsFine: Boolean;

  { the first part up to C, which is taken off }
  function Next(var Text: RawByteString; C: AnsiChar): RawByteString;
  var
    At_: SizeInt;
  begin
    At_ := Pos(C, Text);
    if At_ = 0 then At_ := Length(Text) + 1;
    Result := Trim(Copy(Text, 1, At_ - 1));
    Delete(Text, 1, At_);
  end;

  { each policy has to agree }
  procedure Look(Policy: RawByteString);
  begin
    while Policy <> '' do
    begin
      Directive := StringReplace(Next(Policy, ';'), #9, ' ', [rfReplaceAll]);
      if not SameText(Next(Directive, ' '), 'frame-ancestors') then Continue;
      HasPolicy := True;
      IsFine := False;
      while Directive <> '' do
      begin
        Word := Next(Directive, ' ');
        if (Word <> '') and Top.IsValid and MatchesSource(Word, Top, Answer.Url) then IsFine := True;
        { whoever is around it }
        if Word = '*' then IsFine := True;
      end;
      if not IsFine then Result := False;
      { only the first one of the same name counts }
      Exit;
    end;
  end;

begin
  Result := True;
  HasPolicy := False;
  for H in Answer.Headers do
    if SameText(H.Name, 'Content-Security-Policy') then
    begin
      { several policies may be in one line, with commas between them }
      Policies := H.Value;
      while Policies <> '' do Look(Next(Policies, ','));
    end;
  if HasPolicy or not FindHeader(Answer.Headers, 'X-Frame-Options', Value) then Exit;
  { More than one means that somebody is not sure. The strictest counts then. }
  while Value <> '' do
  begin
    Word := UpperCase(Next(Value, ','));
    if Word = 'DENY' then Result := False;
    if (Word = 'SAMEORIGIN') and not (Top.IsValid and TOrigin.Create_(Top).IsSameOriginWith(Answer.Url)) then
      Result := False;
  end;
end;

end.
