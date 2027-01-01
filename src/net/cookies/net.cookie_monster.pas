{ net.cookie_monster - keeps all cookies, and says which go along to an address.
  Ported from net/cookies/cookie_monster.cc, canonical_cookie.cc, cookie_base.cc and
  cookie_util.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. Portions of
  cookie_monster.cc and canonical_cookie.cc go back to code of mozilla.org, copyright (C)
  2003 Netscape Communications Corporation, by Darin Fisher and others: MPL 1.1/GPL
  2.0/LGPL 2.1, used here under the LGPL 2.1, see licences.

  A cookie is a few words that a server gives to the browser, and that the browser says
  again with each question to that server. That is how a shop knows whose basket it is.
  So nobody may get at the cookies of another: they go only to the host that has set them
  or, if it wants so, to those beside it under the same registered name. And since another
  site can make the browser ask, too, a cookie can say whether it wants to go along then
  (SameSite).

  What is different here:
  - They are only in memory. The original is so, too, in a private window.
  - What Chromium has as an experiment is not here (cookies bound to a scheme or port),
    nor are the counts and warnings for those who write web pages.
  - The redirects before an address do not count for SameSite, as in the original with its
    ordinary settings.
  - Cookies of one page within others (Partitioned) are kept apart by the site of the
    outermost page alone. }
unit net.cookie_monster;

{$mode delphi}{$H+}

interface

uses base.time.time, url.gurl, net.parsed_cookie;

type
  { How close the page that asks is to the one that is asked, from the furthest. The
    second is a click that sends a form: old cookies do not go along with that. }
  TSameSiteContext = (sscCrossSite, sscLaxMethodUnsafe, sscLax, sscStrict);

  { who wants to have the cookies, or to set one }
  TCookieOptions = record
    { a script: some cookies are not for its eyes }
    ExcludeHttpOnly: Boolean;
    Context: TSameSiteContext;
    { The site of the outermost page, as SiteOf gives it. '' if there is none: then there
      are no cookies with Partitioned. }
    PartitionKey: RawByteString;
  end;

  TCanonicalCookie = record
    { Domain: with a dot at the beginning, if it is for hosts under it as well }
    Name, Value, Domain, Path: RawByteString;
    { Expires is null if it ends with the browser }
    Created, Expires, LastAccess: TTime;
    Secure, HttpOnly: Boolean;
    SameSite: TCookieSameSite;
    Priority: TCookiePriority;
    { '' if it is not kept apart }
    PartitionKey: RawByteString;
    function IsExpired(const Now: TTime): Boolean;
    function IsDomainMatch(const Host: RawByteString): Boolean;
    function IsOnPath(const UrlPath: RawByteString): Boolean;
    { whether it goes along with a question to Url }
    function IncludeForRequestUrl(const Url: TGURL; const Options: TCookieOptions; const Now: TTime): Boolean;
    { whether an answer from Url, or a script there, may set it }
    function IsSetPermitted(const Url: TGURL; const Options: TCookieOptions): Boolean;
  end;
  TCookieList = array of TCanonicalCookie;

  TCookieMonster = class
  private
    FCookies: TCookieList;
    FChanges: Int64;
    procedure Remove(Index: SizeInt);
    procedure GarbageCollect(const Now: TTime; const Key: RawByteString);
  public
    { a line behind Set-Cookie. ServerTime: what the header Date says, or null. False if
      it may not be set. }
    function SetCookie(const Url: TGURL; const Line: RawByteString; const Options: TCookieOptions;
      const ServerTime: TTime): Boolean;
    function SetCanonicalCookie(const Cookie: TCanonicalCookie; const Url: TGURL;
      const Options: TCookieOptions): Boolean;
    { those that go along, in the order in which they are sent }
    function GetCookies(const Url: TGURL; const Options: TCookieOptions): TCookieList;
    procedure DeleteAll;
    { Those of the last time, from net.persistent_cookie_store. Before there are any others. }
    procedure Load(const List: TCookieList);
    { grows each time that one of those that outlive the program comes, goes or changes }
    property Changes: Int64 read FChanges;
    { all of them, for tests and settings }
    property Cookies: TCookieList read FCookies;
  end;

{ 'a=1; b=2' }
function BuildCookieLine(const Cookies: TCookieList): RawByteString;
{ False if it is not to be taken }
function CreateCanonicalCookie(const Url: TGURL; const Line: RawByteString; const Now, ServerTime: TTime;
  const PartitionKey: RawByteString; out Cookie: TCanonicalCookie): Boolean;
{ Null if it is none. A date may be written in many ways, and its parts may be in any
  order. }
function ParseCookieExpirationTime(const Text: RawByteString): TTime;
{ False if a server at Url may not set cookies for Wanted; '' is for the host alone }
function GetCookieDomainWithString(const Url: TGURL; const Wanted: RawByteString; out Domain: RawByteString): Boolean;

{ scheme and registered name, where http and ws, and https and wss, are the same }
function SiteOf(const Url: TGURL): RawByteString;
{ For a question. TopPage: what stands in the address line; not valid if there is none.
  Initiator: the page that has asked, not valid if it was the person. IsMainFrame: the
  answer will be what stands in the address line. }
function ComputeSameSiteContextForRequest(const Method: RawByteString; const Url, TopPage, Initiator: TGURL;
  IsMainFrame: Boolean): TSameSiteContext;
{ for the cookies that come with the answer }
function ComputeSameSiteContextForResponse(const Url, TopPage, Initiator: TGURL; IsMainFrame: Boolean):
  TSameSiteContext;
{ for document.cookie of a page at Url }
function ComputeSameSiteContextForScriptGet(const Url, TopPage, Initiator: TGURL): TSameSiteContext;
function ComputeSameSiteContextForScriptSet(const Url, TopPage: TGURL): TSameSiteContext;

implementation

uses
  base.strings.string_view, base.strings.string_number_conversions, url.url_canon, net.http_util, net.url_util,
  net.registry_controlled_domain;

const
  { ---- how many there may be ---- }
  kDomainMaxCookies = 180;
  kDomainPurgeCookies = 30;
  kMaxCookies = 3300;
  kPurgeCookies = 300;
  { how many of each priority are safe if a site has too many }
  kDomainCookiesQuota: array[TCookiePriority] of LongInt = (30, 50, 70);
  kSafeFromGlobalPurgeDays = 30;
  { nobody has to be remembered longer }
  kMaxAgeDays = 400;
  { So long a cookie without SameSite still goes along when a form is sent from another
    site: many ways to sign in need that. }
  kLaxAllowUnsafeMaxAgeMinutes = 2;

  { ---- names that promise something ---- }
  kPrefixes: array[0..3] of RawByteString = ('__secure-', '__host-http-', '__http-', '__host-');

{ whether nobody on the way can read or change what is said; and this computer itself is
  as good }
function CanSeeSecureCookies(const Url: TGURL): Boolean;
begin
  Result := Url.SchemeIsCryptographic or IsLocalhost(Url);
end;

function CookieDomainAsHost(const Domain: RawByteString): RawByteString;
begin
  if (Domain <> '') and (Domain[1] = '.') then Result := Copy(Domain, 2, MaxInt)
  else Result := Domain;
end;

{ what cookies are counted by }
function KeyOf(const Domain: RawByteString): RawByteString;
begin
  Result := GetDomainAndRegistry(Domain, INCLUDE_PRIVATE_REGISTRIES);
  if Result = '' then Result := Domain;
  Result := CookieDomainAsHost(Result);
end;

function EffectiveDomain(const Url: TGURL; const Host: RawByteString): RawByteString;
begin
  if Url.SchemeIsHTTPOrHTTPS or Url.SchemeIsWSOrWSS then
    Result := GetDomainAndRegistry(Host, INCLUDE_PRIVATE_REGISTRIES)
  else Result := CookieDomainAsHost(Host);
end;

function GetCookieDomainWithString(const Url: TGURL; const Wanted: RawByteString; out Domain: RawByteString): Boolean;
var
  Host, UrlDomain: RawByteString;
  Info: TCanonHostInfo;
  Matches: Boolean;
begin
  Result := False;
  Domain := '';
  Host := Url.Host;
  if (Length(Host) >= 2) and (Copy(Host, Length(Host) - 1, 2) = '..') then Exit;
  Matches := EqualsNoCase(Host, Wanted) or
    (Wanted <> '') and (Wanted[1] = '.') and EqualsNoCase(Host, Copy(Wanted, 2, MaxInt));
  if (Wanted = '') or Url.HostIsIPAddress and Matches then
  begin
    if Url.IsStandard then Domain := Host
    else
    begin
      Domain := CanonicalizeHost(Host, Info);
      if (Domain <> '') and (Domain[1] = '.') or (Domain = '') and (Host <> '') then Exit;
    end;
    Exit(True);
  end;
  { numbers have nobody under them }
  if Url.HostIsIPAddress or (Pos('%', Wanted) > 0) then Exit;
  Domain := CanonicalizeHost(Wanted, Info);
  if Domain = '' then Exit;
  if Domain[1] <> '.' then Domain := '.' + Domain;
  UrlDomain := EffectiveDomain(Url, Host);
  if UrlDomain = '' then
  begin
    { a registry, such as co.uk, or a name that is not known: only for itself }
    Domain := LowerCase(CookieDomainAsHost(Wanted));
    Exit(Host = Domain);
  end;
  if UrlDomain <> EffectiveDomain(Url, Domain) then Exit;
  { it must be the host itself or one above it }
  if Length(Host) < Length(Domain) then Result := Copy(Domain, 2, MaxInt) = Host
  else Result := Copy(Host, Length(Host) - Length(Domain) + 1, MaxInt) = Domain;
end;

function ParseCookieExpirationTime(const Text: RawByteString): TTime;
const
  kMonths: array[1..12] of RawByteString = (
    'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec');
  kDelimiters = [#9, ' '..'/', ';'..'@', '['..'`', #$7B..'~'];
var
  Exploded: TTime.TExploded;
  HasDay, HasMonth, HasTime, HasYear: Boolean;
  I, Start: SizeInt;
  Month, Number: LongInt;
  Token: RawByteString;

  { hours, minutes and seconds with colons between them }
  function ReadTime: Boolean;
  var
    Parts: array[0..2] of LongWord;
    K, From, Colon: SizeInt;
  begin
    Result := False;
    From := 1;
    for K := 0 to 2 do
    begin
      Colon := From;
      while (Colon <= Length(Token)) and (Token[Colon] <> ':') do Inc(Colon);
      { a colon must be behind the first two, and none behind the third }
      if (Colon <= Length(Token)) <> (K < 2) then Exit;
      if not StringToUint(SV(Copy(Token, From, Colon - From)), Parts[K]) or (Parts[K] > 9999) then Exit;
      From := Colon + 1;
    end;
    Exploded.hour := Parts[0];
    Exploded.minute := Parts[1];
    Exploded.second := Parts[2];
    Result := True;
  end;

begin
  Result := Default(TTime);
  Exploded := Default(TTime.TExploded);
  HasDay := False;
  HasMonth := False;
  HasTime := False;
  HasYear := False;
  I := 1;
  while I <= Length(Text) do
  begin
    if Text[I] in kDelimiters then
    begin
      Inc(I);
      Continue;
    end;
    Start := I;
    while (I <= Length(Text)) and not (Text[I] in kDelimiters) do Inc(I);
    Token := Copy(Text, Start, I - Start);
    if not (Token[1] in ['0'..'9']) then
    begin
      { a month, or something that does not matter }
      if not HasMonth then
        for Month := 1 to 12 do
          if LowerCase(Copy(Token, 1, 3)) = kMonths[Month] then
          begin
            Exploded.month := Month;
            HasMonth := True;
            Break;
          end;
    end
    else if Pos(':', Token) > 0 then
    begin
      if not HasTime then HasTime := ReadTime;
    end
    else if not HasDay and (Length(Token) <= 2) then
    begin
      if StringToInt(SV(Token), Number) then
      begin
        Exploded.day_of_month := Number;
        HasDay := True;
      end;
    end
    else if not HasYear and (Length(Token) <= 5) then
      if StringToInt(SV(Token), Number) then
      begin
        Exploded.year := Number;
        HasYear := True;
      end;
  end;
  if not (HasDay and HasMonth and HasTime and HasYear) then Exit;
  case Exploded.year of
    70..99: Inc(Exploded.year, 1900);
    0..69: Inc(Exploded.year, 2000);
  end;
  if TTime.FromUTCExploded(Exploded, Result) then
  begin
    { null means that there is none }
    if Result.is_null then Result := TTime.FromInternalValue(1);
    Exit;
  end;
  Result := Default(TTime);
end;

{ ---- names with a promise: whoever reads one knows how it was set ---- }

{ which of kPrefixes it has, or -1 }
function PrefixOf(const Name: RawByteString): LongInt;
begin
  for Result := 0 to High(kPrefixes) do
    if StartsWithNoCase(Name, kPrefixes[Result]) then Exit;
  Result := -1;
end;

function IsCookiePrefixValid(const Url: TGURL; const Parsed: TParsedCookie): Boolean;
var
  Prefix: LongInt;
  Domain: RawByteString;
begin
  { without a name, the value could look like one that has a promise }
  if Parsed.Name = '' then Exit(PrefixOf(Parsed.Value) < 0);
  Prefix := PrefixOf(Parsed.Name);
  if Prefix < 0 then Exit(True);
  { all of them: it came over a line that nobody can listen to }
  Result := Parsed.Has('secure') and CanSeeSecureCookies(Url);
  { __Http-: no script has made it }
  if Prefix in [1, 2] then Result := Result and Parsed.Has('httponly');
  { __Host-: it is for this host alone, and for all of it }
  if Prefix in [1, 3] then
  begin
    Domain := Parsed.Get('domain');
    Result := Result and (Parsed.Get('path') = '/') and
      ((Domain = '') or Url.HostIsIPAddress and (Url.Host = Domain));
  end;
end;

{ ---- one cookie ---- }

function CreateCanonicalCookie(const Url: TGURL; const Line: RawByteString; const Now, ServerTime: TTime;
  const PartitionKey: RawByteString; out Cookie: TCanonicalCookie): Boolean;
var
  Parsed: TParsedCookie;
  Path, UrlPath: RawByteString;
  Slash: SizeInt;
  MaxAge: Int64;
  Latest: TTime;
begin
  Result := False;
  Cookie := Default(TCanonicalCookie);
  if not Url.IsValid or not Parsed.Parse(Line) then Exit;
  if not GetCookieDomainWithString(Url, Parsed.Get('domain'), Cookie.Domain) then Exit;
  if not IsCookiePrefixValid(Url, Parsed) then Exit;
  Cookie.Name := Parsed.Name;
  Cookie.Value := Parsed.Value;
  Path := Parsed.Get('path');
  if (Path = '') or (Path[1] <> '/') then
  begin
    { the folder in which the address is }
    UrlPath := Url.Path;
    Slash := Length(UrlPath);
    while (Slash > 0) and (UrlPath[Slash] <> '/') do Dec(Slash);
    if Slash <= 1 then Path := '/' else Path := Copy(UrlPath, 1, Slash - 1);
  end;
  Cookie.Path := Path;
  Cookie.Secure := Parsed.Has('secure');
  Cookie.HttpOnly := Parsed.Has('httponly');
  Cookie.SameSite := Parsed.SameSite;
  Cookie.Priority := Parsed.Priority;
  if Parsed.Has('partitioned') and (PartitionKey <> '') then
  begin
    if not Cookie.Secure or not CanSeeSecureCookies(Url) then Exit;
    Cookie.PartitionKey := PartitionKey;
  end;
  { ---- how long ---- }
  Latest := Now + base.time.time.Days(kMaxAgeDays);
  { StringToInt64 gives the largest or smallest number if it is beyond that }
  if Parsed.Has('max-age') and (StringToInt64(SV(Parsed.Get('max-age')), MaxAge) or (MaxAge = System.High(Int64)) or
    (MaxAge = System.Low(Int64))) then
  begin
    if MaxAge <= 0 then Cookie.Expires := TTime.Min
    else if MaxAge > Int64(kMaxAgeDays) * 86400 then Cookie.Expires := Latest
    else Cookie.Expires := Now + base.time.time.Seconds(MaxAge);
  end
  else
  begin
    Cookie.Expires := ParseCookieExpirationTime(Parsed.Get('expires'));
    { by the clock of the server, which may be wrong }
    if not Cookie.Expires.is_null and not ServerTime.is_null and not Cookie.Expires.is_max then
      Cookie.Expires := Cookie.Expires + (Now - ServerTime);
  end;
  if not Cookie.Expires.is_null and (Cookie.Expires > Latest) then Cookie.Expires := Latest;
  Cookie.Created := Now;
  Cookie.LastAccess := Now;
  Result := True;
end;

function TCanonicalCookie.IsExpired(const Now: TTime): Boolean;
begin
  Result := not Expires.is_null and (Now >= Expires);
end;

function TCanonicalCookie.IsDomainMatch(const Host: RawByteString): Boolean;
begin
  if Host = Domain then Exit(True);
  if (Domain = '') or (Domain[1] <> '.') then Exit(False);
  Result := (Copy(Domain, 2, MaxInt) = Host) or
    (Length(Host) > Length(Domain)) and (Copy(Host, Length(Host) - Length(Domain) + 1, MaxInt) = Domain);
end;

{ /foo is for /foo and /foo/bar, but not for /football }
function TCanonicalCookie.IsOnPath(const UrlPath: RawByteString): Boolean;
begin
  if (Path = '') or (Copy(UrlPath, 1, Length(Path)) <> Path) then Exit(False);
  Result := (Length(Path) = Length(UrlPath)) or (Path[Length(Path)] = '/') or (UrlPath[Length(Path) + 1] = '/');
end;

function TCanonicalCookie.IncludeForRequestUrl(const Url: TGURL; const Options: TCookieOptions;
  const Now: TTime): Boolean;
begin
  Result := False;
  if Options.ExcludeHttpOnly and HttpOnly then Exit;
  if Secure and not CanSeeSecureCookies(Url) then Exit;
  if not IsDomainMatch(Url.Host) or not IsOnPath(Url.Path) then Exit;
  if (PartitionKey <> '') and (PartitionKey <> Options.PartitionKey) then Exit;
  case SameSite of
    { whoever wants to go everywhere must at least be safe on the way }
    cssNoRestriction: Result := Secure;
    cssStrict: Result := Options.Context = sscStrict;
    cssLax: Result := Options.Context >= sscLax;
    cssUnspecified:
      if Now - Created <= base.time.time.Minutes(kLaxAllowUnsafeMaxAgeMinutes) then
        Result := Options.Context >= sscLaxMethodUnsafe
      else Result := Options.Context >= sscLax;
  end;
end;

function TCanonicalCookie.IsSetPermitted(const Url: TGURL; const Options: TCookieOptions): Boolean;
begin
  Result := False;
  if not (Url.SchemeIsHTTPOrHTTPS or Url.SchemeIsWSOrWSS) then Exit;
  if not IsDomainMatch(Url.Host) then Exit;
  if Secure and not CanSeeSecureCookies(Url) then Exit;
  if Options.ExcludeHttpOnly and HttpOnly then Exit;
  if SameSite = cssNoRestriction then Exit(Secure);
  Result := Options.Context >= sscLax;
end;

function BuildCookieLine(const Cookies: TCookieList): RawByteString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to High(Cookies) do
  begin
    if I > 0 then Result := Result + '; ';
    if Cookies[I].Name <> '' then Result := Result + Cookies[I].Name + '=';
    Result := Result + Cookies[I].Value;
  end;
end;

{ ---- which site ---- }

function SiteOf(const Url: TGURL): RawByteString;
var Host: RawByteString;
begin
  if not Url.IsValid then Exit('');
  Result := Url.Scheme;
  if Result = 'ws' then Result := 'http'
  else if Result = 'wss' then Result := 'https';
  Host := GetDomainAndRegistry(Url, INCLUDE_PRIVATE_REGISTRIES);
  if Host = '' then Host := Url.Host;
  { a page that has come from nowhere is close to nobody }
  if Host = '' then Exit('');
  Result := Result + '://' + Host;
end;

function ComputeContext(const Url, TopPage, Initiator: TGURL; IsHttp, IsMainFrame: Boolean): TSameSiteContext;
var Site: RawByteString;
begin
  Site := SiteOf(Url);
  if (Site = '') or not IsMainFrame and (SiteOf(TopPage) <> Site) then Exit(sscCrossSite);
  if not Initiator.IsValid or (SiteOf(Initiator) = Site) then Exit(sscStrict);
  { somebody has clicked on a link that was on another site }
  if not IsHttp or IsMainFrame then Result := sscLax
  else Result := sscCrossSite;
end;

function ComputeSameSiteContextForRequest(const Method: RawByteString; const Url, TopPage, Initiator: TGURL;
  IsMainFrame: Boolean): TSameSiteContext;
begin
  Result := ComputeContext(Url, TopPage, Initiator, True, IsMainFrame);
  if (Result = sscLax) and not IsMethodSafe(Method) then Result := sscLaxMethodUnsafe;
end;

function ComputeSameSiteContextForResponse(const Url, TopPage, Initiator: TGURL; IsMainFrame: Boolean):
  TSameSiteContext;
begin
  { what stands in the address line may always set its own }
  if IsMainFrame then Exit(sscLax);
  Result := ComputeContext(Url, TopPage, Initiator, True, False);
  if Result = sscStrict then Result := sscLax;
end;

function ComputeSameSiteContextForScriptGet(const Url, TopPage, Initiator: TGURL): TSameSiteContext;
begin
  Result := ComputeContext(Url, TopPage, Initiator, False, False);
end;

function ComputeSameSiteContextForScriptSet(const Url, TopPage: TGURL): TSameSiteContext;
begin
  if SiteOf(Url) = SiteOf(TopPage) then Result := sscLax else Result := sscCrossSite;
end;

{ ---- TCookieMonster ---- }

procedure TCookieMonster.Remove(Index: SizeInt);
begin
  if not FCookies[Index].Expires.is_null then Inc(FChanges);
  System.Delete(FCookies, Index, 1);
end;

procedure TCookieMonster.DeleteAll;
begin
  FCookies := nil;
  Inc(FChanges);
end;

procedure TCookieMonster.Load(const List: TCookieList);
begin
  FCookies := Copy(List);
end;

function TCookieMonster.SetCookie(const Url: TGURL; const Line: RawByteString; const Options: TCookieOptions;
  const ServerTime: TTime): Boolean;
var Cookie: TCanonicalCookie;
begin
  Result := CreateCanonicalCookie(Url, Line, TTime.Now, ServerTime, Options.PartitionKey, Cookie) and
    SetCanonicalCookie(Cookie, Url, Options);
end;

function TCookieMonster.SetCanonicalCookie(const Cookie: TCanonicalCookie; const Url: TGURL;
  const Options: TCookieOptions): Boolean;
var
  I, Old: SizeInt;
  New: TCanonicalCookie;

  { Whether one of them could hide the other from the server: the same name, hosts of
    which one is under the other, and a path under that of the safe one. }
  function CouldHide(const Safe: TCanonicalCookie): Boolean;
  var A, B: RawByteString;
  begin
    Result := False;
    if (Safe.Name <> Cookie.Name) or (Safe.PartitionKey <> Cookie.PartitionKey) then Exit;
    A := CookieDomainAsHost(Safe.Domain);
    B := CookieDomainAsHost(Cookie.Domain);
    if (A <> B) and (Copy(A, Length(A) - Length(B), MaxInt) <> '.' + B) and
      (Copy(B, Length(B) - Length(A), MaxInt) <> '.' + A) then Exit;
    Result := Safe.IsOnPath(Cookie.Path);
  end;

begin
  Result := False;
  if not Cookie.IsSetPermitted(Url, Options) then Exit;
  Old := -1;
  for I := 0 to High(FCookies) do
  begin
    { somebody who can change what is said on the way must not replace a safe one }
    if FCookies[I].Secure and not CanSeeSecureCookies(Url) and CouldHide(FCookies[I]) then Exit;
    if (FCookies[I].Name = Cookie.Name) and (FCookies[I].Domain = Cookie.Domain) and
      (FCookies[I].Path = Cookie.Path) and (FCookies[I].PartitionKey = Cookie.PartitionKey) then
    begin
      { nor a script one that it may not see }
      if Options.ExcludeHttpOnly and FCookies[I].HttpOnly then Exit;
      Old := I;
    end;
  end;
  New := Cookie;
  if Old >= 0 then
  begin
    { it keeps its place in the order if it says the same }
    if FCookies[Old].Value = New.Value then New.Created := FCookies[Old].Created;
    Remove(Old);
  end;
  { to delete one, a server sets it once more with a time that is over }
  if not New.IsExpired(New.LastAccess) then
  begin
    System.Insert(New, FCookies, MaxInt);
    if not New.Expires.is_null then Inc(FChanges);
  end;
  GarbageCollect(New.LastAccess, KeyOf(New.Domain));
  Result := True;
end;

{ throws away those that have been used least lately, if there are too many }
procedure TCookieMonster.GarbageCollect(const Now: TTime; const Key: RawByteString);
type
  TIndexes = array of SizeInt;
var
  Mine: TIndexes;
  Doomed: array of Boolean;
  Goal: SizeInt;

  { those of one site, or all, the least used first, without those that are over }
  procedure Collect(const Key: RawByteString);
  var I, J: SizeInt; T: SizeInt;
  begin
    Mine := nil;
    for I := High(FCookies) downto 0 do
      if FCookies[I].IsExpired(Now) and ((Key = '') or (KeyOf(FCookies[I].Domain) = Key)) then Remove(I);
    for I := 0 to High(FCookies) do
      if (Key = '') or (KeyOf(FCookies[I].Domain) = Key) then System.Insert(I, Mine, MaxInt);
    { most are in order already }
    for I := 1 to High(Mine) do
    begin
      T := Mine[I];
      J := I;
      while (J > 0) and (FCookies[T].LastAccess < FCookies[Mine[J - 1]].LastAccess) do
      begin
        Mine[J] := Mine[J - 1];
        Dec(J);
      end;
      Mine[J] := T;
    end;
    SetLength(Doomed, 0);
    SetLength(Doomed, Length(FCookies));
  end;

  procedure Purge(Priority: TCookiePriority; ProtectSecure: Boolean);
  var
    I: SizeInt;
    Eligible, Safe, Quota: LongInt;
  begin
    Quota := kDomainCookiesQuota[Priority];
    Eligible := 0;
    Safe := 0;
    for I := 0 to High(Mine) do
      if (FCookies[Mine[I]].Priority = Priority) and not Doomed[Mine[I]] then
      begin
        Inc(Eligible);
        if FCookies[Mine[I]].Secure then Inc(Safe);
      end;
    if Eligible <= Quota then Exit;
    if not ProtectSecure or (Safe < Quota) then Safe := Quota;
    Dec(Eligible, Safe);
    for I := 0 to High(Mine) do
    begin
      if (Goal = 0) or (Eligible <= 0) then Exit;
      if (FCookies[Mine[I]].Priority <> Priority) or Doomed[Mine[I]] or
        ProtectSecure and FCookies[Mine[I]].Secure then Continue;
      Doomed[Mine[I]] := True;
      Dec(Goal);
      Dec(Eligible);
    end;
  end;

  procedure Sweep;
  var I: SizeInt;
  begin
    for I := High(FCookies) downto 0 do
      if Doomed[I] then Remove(I);
  end;

var
  I, Count: SizeInt;
  SafeDate: TTime;
  Round: Boolean;
begin
  { counting them takes a while, and most of the time there are few }
  if Length(FCookies) <= kDomainMaxCookies then Exit;
  Count := 0;
  for I := 0 to High(FCookies) do
    if KeyOf(FCookies[I].Domain) = Key then Inc(Count);
  if Count > kDomainMaxCookies then
  begin
    Collect(Key);
    if Length(Mine) > kDomainMaxCookies then
    begin
      Goal := Length(Mine) - (kDomainMaxCookies - kDomainPurgeCookies);
      Purge(cpLow, True);
      Purge(cpLow, False);
      Purge(cpMedium, True);
      Purge(cpHigh, True);
      Purge(cpMedium, False);
      Purge(cpHigh, False);
      Sweep;
    end;
  end;
  if Length(FCookies) > kMaxCookies then
  begin
    Collect('');
    if Length(Mine) > kMaxCookies then
    begin
      Goal := Length(Mine) - (kMaxCookies - kPurgeCookies);
      SafeDate := Now - base.time.time.Days(kSafeFromGlobalPurgeDays);
      { those that are not safe on the way go first; and none that was used lately }
      for Round := False to True do
        for I := 0 to High(Mine) do
          if (Goal > 0) and (FCookies[Mine[I]].Secure = Round) and (FCookies[Mine[I]].LastAccess < SafeDate) then
          begin
            Doomed[Mine[I]] := True;
            Dec(Goal);
          end;
      Sweep;
    end;
  end;
end;

function TCookieMonster.GetCookies(const Url: TGURL; const Options: TCookieOptions): TCookieList;
var
  I, J: SizeInt;
  Now: TTime;
  Cookie: TCanonicalCookie;
begin
  Result := nil;
  if not Url.IsValid or not (Url.SchemeIsHTTPOrHTTPS or Url.SchemeIsWSOrWSS) then Exit;
  Now := TTime.Now;
  for I := High(FCookies) downto 0 do
    if FCookies[I].IsExpired(Now) then Remove(I);
  for I := 0 to High(FCookies) do
  begin
    if not FCookies[I].IncludeForRequestUrl(Url, Options, Now) then Continue;
    FCookies[I].LastAccess := Now;
    Cookie := FCookies[I];
    { long paths first, and then old ones }
    J := Length(Result);
    while (J > 0) and ((Length(Result[J - 1].Path) < Length(Cookie.Path)) or
      (Length(Result[J - 1].Path) = Length(Cookie.Path)) and (Cookie.Created < Result[J - 1].Created)) do Dec(J);
    System.Insert(Cookie, Result, J);
  end;
end;

end.
