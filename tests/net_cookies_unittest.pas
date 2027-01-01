{ net_cookies_unittest - what is said about a cookie, who may set it, and to whom it goes.
  Ported from net/cookies/parsed_cookie_unittest.cc, cookie_util_unittest.cc,
  canonical_cookie_unittest.cc and cookie_monster_unittest.cc, Chromium 150.0.7871.323;
  the names are the originals'. Copyright 2012 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: what concerns changing a cookie, disks, threads, experiments and counts. }
unit net_cookies_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, base.time.time, url.gurl, net.parsed_cookie, net.cookie_monster, blaise.testing;

{$I net_data.inc}

function AsUrl(const S: RawByteString): TGURL;
begin
  Result := TGURL.Create(SV(S));
end;

{ ---- ParsedCookieTest ---- }

{ 'name|value|attributes', or 'invalid' }
function Parsed(const Line: RawByteString): RawByteString;
var Cookie: TParsedCookie;
begin
  if not Cookie.Parse(Line) then Exit('invalid');
  Result := Cookie.Name + '|' + Cookie.Value + '|' + IntToStr(Cookie.NumberOfAttributes);
end;

procedure TestBasic;
begin
  EXPECT_EQ('a|b|0', Parsed('a=b'));
  EXPECT_EQ('invalid', Parsed(''));
  EXPECT_EQ('invalid', Parsed('     '));
  EXPECT_EQ('invalid', Parsed('=;'));
  EXPECT_EQ('invalid', Parsed('=; path=/; secure;'));
  EXPECT_EQ('invalid', Parsed('= ; path=/; secure;'));
  EXPECT_EQ('invalid', Parsed(' ;='));
  EXPECT_EQ('invalid', Parsed('=  ;'));
end;

procedure TestQuoted;
const
  kValues: array[0..13] of array[0..1] of RawByteString = (
    ('""zzz "ppp" "', '""zzz "ppp" "'), ('"""""""""""', '"""""""""""'), ('"xyz""', '"xyz""'),
    ('foo"bar', 'foo"bar'), ('"', '"'), ('""', '""'), ('"abc', '"abc'), ('abc"', 'abc"'),
    ('"a,b"', '"a,b"'), ('" abc "', '" abc "'), (' "abc" ', '"abc"'), ('"\"abc\""', '"\"abc\""'),
    ('" "', '" "'), ('abc"def"ghi', 'abc"def"ghi'));
var
  I: LongInt;
  Cookie: TParsedCookie;
begin
  for I := 0 to High(kValues) do
  begin
    EXPECT_TRUE(Cookie.Parse('aBc=' + kValues[I, 0] + ' ; path="/"  ; httponly '));
    EXPECT_EQ('aBc', Cookie.Name);
    EXPECT_EQ(kValues[I, 1], Cookie.Value);
    { the quotation marks are part of the path too, which nobody expects }
    EXPECT_EQ('"/"', Cookie.Get('path'));
    EXPECT_TRUE(Cookie.Has('httponly'));
    EXPECT_FALSE(Cookie.Has('secure'));
  end;
end;

procedure TestNameless;
var Cookie: TParsedCookie;
begin
  EXPECT_TRUE(Cookie.Parse('BLAHHH; path=/; secure;'));
  EXPECT_EQ('', Cookie.Name);
  EXPECT_EQ('BLAHHH', Cookie.Value);
  EXPECT_EQ('/', Cookie.Get('path'));
  EXPECT_TRUE(Cookie.Has('secure'));
  EXPECT_EQ('|ABC|1', Parsed('=ABC; path=/'));
  EXPECT_EQ('|"BLA\"HHH"|2', Parsed('"BLA\"HHH"; path=/; secure;'));
  EXPECT_EQ('a||0', Parsed('a='));
end;

procedure TestAttributeCase;
var Cookie: TParsedCookie;
begin
  EXPECT_TRUE(Cookie.Parse('BLAH; Path=/; sECuRe; httpONLY; sAmESitE=LaX; pRIoRitY=hIgH; pARtitIoNeD;'));
  EXPECT_TRUE(Cookie.Has('secure') and Cookie.Has('httponly') and Cookie.Has('partitioned'));
  EXPECT_EQ(Ord(cssLax), Ord(Cookie.SameSite));
  EXPECT_EQ(Ord(cpHigh), Ord(Cookie.Priority));
  EXPECT_EQ(6, Cookie.NumberOfAttributes);
end;

procedure Whitespace;
begin
  EXPECT_EQ('A|BC|4', Parsed('  A  = BC  ;secure;;;   samesite = lax     '));
  EXPECT_EQ('|BC|4', Parsed('    = BC  ;secure;;;   samesite = lax     '));
  EXPECT_EQ('A|== BC|4', Parsed('  A=== BC  ;secure;;;   httponly'));
  EXPECT_EQ('ANCUUID|zohNumRKgI0oxyhSsV3Z7D|2',
    Parsed('ANCUUID=zohNumRKgI0oxyhSsV3Z7D  ; expires=Sun, 18-Apr-2027 21:06:29 GMT ; path=/  ;   '));
end;

procedure EnforceSizeConstraints;
var Cookie: TParsedCookie;
begin
  EXPECT_TRUE(Cookie.Parse('a=' + StringOfChar('b', 4095)));
  EXPECT_FALSE(Cookie.Parse('a=' + StringOfChar('b', 4096)));
  EXPECT_FALSE(Cookie.Parse(StringOfChar('b', 4097)));
  { an attribute that is too long is passed over }
  EXPECT_TRUE(Cookie.Parse('a=b; path=/' + StringOfChar('p', 1023)));
  EXPECT_TRUE(Cookie.Has('path'));
  EXPECT_TRUE(Cookie.Parse('a=b; path=/' + StringOfChar('p', 1024)));
  EXPECT_FALSE(Cookie.Has('path'));
end;

procedure EmbeddedTerminator;
begin
  EXPECT_EQ('invalid', Parsed('AAA=BB'#0'ZYX'));
  EXPECT_EQ('invalid', Parsed('AAA=BB'#13'ZYX'));
  EXPECT_EQ('invalid', Parsed('AAA=BB'#10'ZYX'));
  EXPECT_EQ('invalid', Parsed('AAA=B'#127'B'));
  EXPECT_EQ('invalid', Parsed('AAA=BB; path=/'#1));
  EXPECT_EQ('AAA|B'#9'B|0', Parsed('AAA=B'#9'B'));
end;

procedure MultipleDomainAttributes;
var Cookie: TParsedCookie;
begin
  EXPECT_TRUE(Cookie.Parse('name=value; domain=foo.com; domain=bar.com'));
  EXPECT_EQ('bar.com', Cookie.Get('domain'));
  EXPECT_TRUE(Cookie.Parse('name=value; domain=foo.com; domain='));
  EXPECT_EQ('', Cookie.Get('domain'));
end;

{ ---- CookieUtilTest ---- }

{ 'no' if it may not }
function Domain(const Address, Wanted: RawByteString): RawByteString;
begin
  if not GetCookieDomainWithString(AsUrl(Address), Wanted, Result) then Result := 'no';
end;

procedure GetCookieDomainWithString_;
begin
  EXPECT_EQ('example.com', Domain('http://example.com', ''));
  EXPECT_EQ('localhost', Domain('foo://LOCALhost', ''));
  EXPECT_EQ('host', Domain('git://HOST', ''));
  EXPECT_EQ('no', Domain('git://%2eHOST', ''));
  { on Windows this is a file on the drive O }
  EXPECT_EQ({$ifdef WINDOWS}''{$else}'no'{$endif}, Domain('o://%2e', ''));
  EXPECT_EQ('no', Domain('foo://'#5'.localhost', ''));
  EXPECT_EQ('192.0.2.3', Domain('http://192.0.2.3', '192.0.2.3'));
  EXPECT_EQ('192.0.2.3', Domain('http://192.0.2.3', '.192.0.2.3'));
  EXPECT_EQ('no', Domain('http://a.test', 'a%2Etest'));
  EXPECT_EQ('no', Domain('http://a.test', 'a^test'));
  { registries only for themselves }
  EXPECT_EQ('gov.uk', Domain('http://gov.uk', 'gov.uk'));
  EXPECT_EQ('gov.uk', Domain('http://gov.uk', '.gov.uk'));
  EXPECT_EQ('gov.uk', Domain('http://gov.uk', 'GoV.Uk'));
  EXPECT_EQ('no', Domain('http://nhs.gov.uk', 'gov.uk'));
  EXPECT_EQ('no', Domain('http://portal.globex.com', 'portal.initech.com'));
  EXPECT_EQ('.globex.com', Domain('http://globex.com', 'globex.com'));
  EXPECT_EQ('.globex.com', Domain('http://globex.com', '.globex.com'));
  EXPECT_EQ('no', Domain('http://globex.com', 'mail.globex.com'));
  EXPECT_EQ('.globex.com', Domain('http://mail.globex.com', 'globex.com'));
  EXPECT_EQ('no', Domain('http://myglobex.com', 'globex.com'));
  EXPECT_EQ('no', Domain('http://l.globex.com', 'portal.globex.com'));
  EXPECT_EQ('no', Domain('http://portal.globex.com', 'l.globex.com'));
  EXPECT_EQ('', Domain('file:///C:/bar.html', ''));
  EXPECT_EQ('no', Domain('http://foo.com../', 'foo.com..'));
  EXPECT_EQ('no', Domain('http://foo.com/', '.foo.com..'));
  EXPECT_EQ('no', Domain('http://foo.com/', '.foo.com.'));
  EXPECT_EQ('no', Domain('http://192.0.2.3/', '192'));
  EXPECT_EQ('no', Domain('http://0.0.16.0/0000000', '00000000'));
  EXPECT_EQ('bar', Domain('http://bar/', 'bar'));
end;

procedure TestCookieDateParsing;
var
  I: LongInt;
  Time: TTime;
begin
  for I := 0 to High(CookieDateParsingTests) do
  begin
    Time := ParseCookieExpirationTime(CookieDateParsingTests[I, 0]);
    EXPECT_EQ(CookieDateParsingTests[I, 1] = 'true', not Time.is_null, CookieDateParsingTests[I, 0]);
    if not Time.is_null then
      EXPECT_EQ(StrToInt64(CookieDateParsingTests[I, 2]), Round(Time.InSecondsFSinceUnixEpoch),
        CookieDateParsingTests[I, 0]);
  end;
end;

function OnPath(const CookiePath, UrlPath: RawByteString): Boolean;
var Cookie: TCanonicalCookie;
begin
  Cookie := Default(TCanonicalCookie);
  Cookie.Path := CookiePath;
  Result := Cookie.IsOnPath(UrlPath);
end;

procedure TestIsOnPath;
begin
  EXPECT_TRUE(OnPath('/', '/'));
  EXPECT_TRUE(OnPath('/', '/test'));
  EXPECT_TRUE(OnPath('/', '/test/bar.html'));
  EXPECT_FALSE(OnPath('', '/'));
  EXPECT_FALSE(OnPath('/test', '/'));
  EXPECT_TRUE(OnPath('/test', '/test'));
  EXPECT_FALSE(OnPath('/test', '/testtest/'));
  EXPECT_TRUE(OnPath('/test', '/test/bar.html'));
  EXPECT_TRUE(OnPath('/test/', '/test/sample/bar.html'));
  EXPECT_FALSE(OnPath('/test', '/TEST'));
end;

function Match(const CookieDomain, Host: RawByteString): Boolean;
var Cookie: TCanonicalCookie;
begin
  Cookie := Default(TCanonicalCookie);
  Cookie.Domain := CookieDomain;
  Result := Cookie.IsDomainMatch(Host);
end;

procedure TestIsDomainMatch;
begin
  EXPECT_TRUE(Match('example.com', 'example.com'));
  EXPECT_FALSE(Match('www.example.com', 'example.com'));
  EXPECT_TRUE(Match('.example.com', 'example.com'));
  EXPECT_TRUE(Match('.example.com', 'www.example.com'));
  EXPECT_FALSE(Match('.www.example.com', 'example.com'));
  EXPECT_FALSE(Match('example.com', 'www.example.com'));
  EXPECT_FALSE(Match('.example.com', 'example.de'));
  EXPECT_FALSE(Match('.example.com', 'badexample.com'));
  EXPECT_FALSE(Match('', 'example.com'));
end;

{ ---- same site or not ---- }

procedure ForRequest;

  function Context(const Method, Address, Top, Initiator: RawByteString; Main: Boolean = False): LongInt;
  begin
    Result := Ord(ComputeSameSiteContextForRequest(Method, AsUrl(Address), AsUrl(Top), AsUrl(Initiator), Main));
  end;

const
  kSite: RawByteString = 'https://example.test/';
  kSub: RawByteString = 'https://sub.example.test/x';
  kOther: RawByteString = 'https://other.test/';
begin
  EXPECT_EQ(Ord(sscStrict), Context('GET', kSite, kSite, kSite));
  EXPECT_EQ(Ord(sscStrict), Context('GET', kSub, kSite, kSite));
  EXPECT_EQ(Ord(sscCrossSite), Context('GET', kSite, kOther, kOther));
  EXPECT_EQ(Ord(sscCrossSite), Context('GET', kSite, kSite, kOther), 'another page within this one');
  EXPECT_EQ(Ord(sscCrossSite), Context('GET', 'http://example.test/', kSite, kSite), 'another scheme');
  EXPECT_EQ(Ord(sscStrict), Context('GET', 'wss://example.test/', kSite, kSite));
  { what will stand in the address line }
  EXPECT_EQ(Ord(sscStrict), Context('GET', kSite, '', '', True));
  EXPECT_EQ(Ord(sscStrict), Context('POST', kSite, '', kSub, True));
  EXPECT_EQ(Ord(sscLax), Context('GET', kSite, '', kOther, True));
  EXPECT_EQ(Ord(sscLaxMethodUnsafe), Context('POST', kSite, '', kOther, True));
  EXPECT_EQ(Ord(sscLax), Ord(ComputeSameSiteContextForResponse(AsUrl(kSite), AsUrl(''), AsUrl(kOther), True)));
  EXPECT_EQ(Ord(sscLax), Ord(ComputeSameSiteContextForResponse(AsUrl(kSite), AsUrl(kSite), AsUrl(kSite), False)));
  EXPECT_EQ(Ord(sscCrossSite),
    Ord(ComputeSameSiteContextForResponse(AsUrl(kSite), AsUrl(kOther), AsUrl(kOther), False)));
  { two users of one company that gives out names }
  EXPECT_EQ(Ord(sscCrossSite), Context('GET', 'https://a.github.io/', 'https://b.github.io/', 'https://b.github.io/'));
end;

{ ---- CanonicalCookieTest ---- }

function Create_(const Address, Line: RawByteString; out Cookie: TCanonicalCookie): Boolean;
begin
  Result := CreateCanonicalCookie(AsUrl(Address), Line, TTime.Now, Default(TTime), 'https://top.test', Cookie);
end;

procedure Create;
var Cookie: TCanonicalCookie;
begin
  EXPECT_TRUE(Create_('http://www.example.com/test/foo.html', 'A=2', Cookie));
  EXPECT_EQ('A', Cookie.Name);
  EXPECT_EQ('2', Cookie.Value);
  EXPECT_EQ('www.example.com', Cookie.Domain);
  EXPECT_EQ('/test', Cookie.Path);
  EXPECT_FALSE(Cookie.Secure or Cookie.HttpOnly);
  EXPECT_TRUE(Create_('http://www.example.com/', 'A=2', Cookie));
  EXPECT_EQ('/', Cookie.Path);
  EXPECT_TRUE(Create_('http://www.example.com/a/b', 'A=2; path=c', Cookie));
  EXPECT_EQ('/a', Cookie.Path);
  EXPECT_TRUE(Create_('http://www.example.com/a/b', 'A=2; domain=Example.Com; path=/c', Cookie));
  EXPECT_EQ('.example.com', Cookie.Domain);
  EXPECT_EQ('/c', Cookie.Path);
  EXPECT_FALSE(Create_('http://www.example.com/', 'A=2; domain=com', Cookie));
  EXPECT_FALSE(Create_('http://a.github.io/', 'A=2; domain=github.io', Cookie));
  { a part of its own for each outermost page, but only over a safe line }
  EXPECT_TRUE(Create_('https://www.example.com/', 'A=2; Partitioned; Secure', Cookie));
  EXPECT_EQ('https://top.test', Cookie.PartitionKey);
  EXPECT_FALSE(Create_('https://www.example.com/', 'A=2; Partitioned', Cookie));
end;

procedure CreateWithExpires;
var
  Cookie: TCanonicalCookie;
  Now: TTime;

  { seconds from now; 0 if it ends with the browser }
  function Seconds_(const Line: RawByteString; Server: TTime): Int64; overload;
  begin
    EXPECT_TRUE(CreateCanonicalCookie(AsUrl('https://a.test/'), 'A=1; ' + Line, Now, Server, '', Cookie), Line);
    if Cookie.Expires.is_null then Exit(0);
    if Cookie.Expires.is_min then Exit(-1);
    Result := (Cookie.Expires - Now).InSeconds;
  end;

  function Seconds_(const Line: RawByteString): Int64; overload;
  begin
    Result := Seconds_(Line, Default(TTime));
  end;

begin
  { a Friday }
  Now := ParseCookieExpirationTime('1 Jan 2027 00:00:00');
  EXPECT_EQ(0, Seconds_('path=/'));
  EXPECT_EQ(60, Seconds_('max-age=60'));
  EXPECT_EQ(-1, Seconds_('max-age=0'));
  EXPECT_EQ(-1, Seconds_('max-age=-20'));
  EXPECT_EQ(400 * 86400, Seconds_('max-age=99999999999999999999999'));
  EXPECT_EQ(-1, Seconds_('max-age=-99999999999999999999999'));
  EXPECT_EQ(0, Seconds_('max-age=abc'));
  EXPECT_EQ(3600, Seconds_('expires=Fri, 01 Jan 2027 01:00:00 GMT'));
  EXPECT_EQ(60, Seconds_('expires=Fri, 01 Jan 2027 01:00:00 GMT; max-age=60'), 'max-age counts');
  EXPECT_EQ(400 * 86400, Seconds_('expires=Fri, 01 Jan 2037 01:00:00 GMT'));
  EXPECT_EQ(0, Seconds_('expires=blah'));
  EXPECT_EQ(0, Seconds_('expires='));
  { the clock of the server is an hour behind }
  EXPECT_EQ(7200, Seconds_('expires=Fri, 01 Jan 2027 01:00:00 GMT', ParseCookieExpirationTime('31 Dec 2026 23:00:00')));
end;

procedure CookiePrefixes;
var Cookie: TCanonicalCookie;

  procedure Check(Good: Boolean; const Address, Line: RawByteString);
  begin
    EXPECT_EQ(Good, Create_(Address, Line, Cookie), Address + ' ' + Line);
  end;

begin
  Check(False, 'https://a.test/', '__Secure-A=B');
  Check(True, 'https://a.test/', '__Secure-A=B; Secure');
  Check(False, 'http://a.test/', '__Secure-A=B; Secure');
  Check(True, 'http://localhost/', '__Secure-A=B; Secure');
  Check(False, 'https://a.test/', '__SeCuRe-A=B');
  Check(False, 'https://a.test/', '__Host-A=B; Path=/');
  Check(True, 'https://a.test/', '__Host-A=B; Secure; Path=/');
  Check(False, 'https://a.test/', '__Host-A=B; Secure');
  Check(False, 'https://a.test/', '__Host-A=B; Secure; Path=/x');
  Check(False, 'https://a.test/', '__Host-A=B; Secure; Path=/; Domain=a.test');
  Check(True, 'https://127.0.0.1/', '__Host-A=B; Secure; Path=/; Domain=127.0.0.1');
  Check(False, 'https://a.test/', '__Http-A=B; Secure');
  Check(True, 'https://a.test/', '__Http-A=B; Secure; HttpOnly');
  Check(False, 'https://a.test/', '__Host-Http-A=B; Secure; HttpOnly');
  Check(True, 'https://a.test/', '__Host-Http-A=B; Secure; HttpOnly; Path=/');
  Check(True, 'https://a.test/', '__Secure=B');
  { without a name it would look like one }
  Check(False, 'https://a.test/', '=__Secure-A=B; Secure');
  Check(False, 'https://a.test/', '__Host-A; Secure; Path=/');
end;

{ ---- CookieMonsterTest ---- }

type
  TJar = class(TCookieMonster)
    Options: TCookieOptions;
    constructor Create;
    function Put(const Address, Line: RawByteString): Boolean;
    function Get(const Address: RawByteString): RawByteString;
  end;

constructor TJar.Create;
begin
  inherited;
  Options.Context := sscStrict;
  Options.PartitionKey := 'https://top.test';
end;

function TJar.Put(const Address, Line: RawByteString): Boolean;
begin
  Result := SetCookie(AsUrl(Address), Line, Options, Default(TTime));
end;

function TJar.Get(const Address: RawByteString): RawByteString;
begin
  Result := BuildCookieLine(GetCookies(AsUrl(Address), Options));
end;

procedure Order;
var Jar: TJar;
begin
  Jar := TJar.Create;
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'a=1'));
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'b=2; path=/foo'));
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'c=3; domain=a.test'));
  EXPECT_TRUE(Jar.Put('http://www.a.test/', '=nameless'));
  EXPECT_EQ('b=2; a=1; c=3; nameless', Jar.Get('http://www.a.test/foo/x'));
  EXPECT_EQ('a=1; c=3; nameless', Jar.Get('http://www.a.test/fool'));
  EXPECT_EQ('c=3', Jar.Get('http://other.a.test/'));
  EXPECT_EQ('c=3', Jar.Get('https://a.test/'));
  EXPECT_EQ('', Jar.Get('http://b.test/'));
  EXPECT_EQ('', Jar.Get('ftp://a.test/'));
  { the same value keeps its place, and another does not }
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'a=1'));
  EXPECT_EQ('a=1; c=3; nameless', Jar.Get('http://www.a.test/'));
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'a=9'));
  EXPECT_EQ('c=3; nameless; a=9', Jar.Get('http://www.a.test/'));
  { gone }
  EXPECT_TRUE(Jar.Put('http://www.a.test/', 'a=; max-age=0'));
  EXPECT_EQ('c=3; nameless', Jar.Get('http://www.a.test/'));
  Jar.Free;
end;

procedure SecureAndHttpOnly;
var Jar: TJar;
begin
  Jar := TJar.Create;
  EXPECT_FALSE(Jar.Put('http://a.test/', 's=1; secure'));
  EXPECT_TRUE(Jar.Put('http://localhost/', 's=1; secure'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 's=1; secure'));
  EXPECT_EQ('', Jar.Get('http://a.test/'));
  EXPECT_EQ('s=1', Jar.Get('https://a.test/'));
  { over a line that others can change, nobody replaces or hides it }
  EXPECT_FALSE(Jar.Put('http://a.test/', 's=2'));
  EXPECT_FALSE(Jar.Put('http://a.test/', 's=2; path=/deep/er'));
  EXPECT_TRUE(Jar.Put('http://a.test/', 't=2'));
  { nor does a script see or replace what is not for it }
  EXPECT_TRUE(Jar.Put('https://a.test/', 'h=1; httponly'));
  EXPECT_EQ('s=1; t=2; h=1', Jar.Get('https://a.test/'));
  Jar.Options.ExcludeHttpOnly := True;
  EXPECT_EQ('s=1; t=2', Jar.Get('https://a.test/'));
  EXPECT_FALSE(Jar.Put('https://a.test/', 'h=2'));
  EXPECT_FALSE(Jar.Put('https://a.test/', 'i=2; httponly'));
  Jar.Free;
end;

procedure IncludeForRequestURLSameSite;
var Jar: TJar;
begin
  Jar := TJar.Create;
  EXPECT_TRUE(Jar.Put('https://a.test/', 'strict=1; samesite=strict'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 'lax=1; samesite=lax'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 'none=1; samesite=none; secure'));
  EXPECT_FALSE(Jar.Put('https://a.test/', 'bad=1; samesite=none'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 'new=1'));
  EXPECT_EQ('strict=1; lax=1; none=1; new=1', Jar.Get('https://a.test/'));
  Jar.Options.Context := sscLax;
  EXPECT_EQ('lax=1; none=1; new=1', Jar.Get('https://a.test/'));
  Jar.Options.Context := sscLaxMethodUnsafe;
  EXPECT_EQ('none=1; new=1', Jar.Get('https://a.test/'));
  Jar.Options.Context := sscCrossSite;
  EXPECT_EQ('none=1', Jar.Get('https://a.test/'));
  EXPECT_FALSE(Jar.Put('https://a.test/', 'x=1; samesite=lax'));
  EXPECT_FALSE(Jar.Put('https://a.test/', 'x=1'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 'x=1; samesite=none; secure'));
  Jar.Free;
end;

procedure Partitioned;
var Jar: TJar;
begin
  Jar := TJar.Create;
  EXPECT_TRUE(Jar.Put('https://a.test/', 'p=1; samesite=none; secure; partitioned'));
  EXPECT_EQ('p=1', Jar.Get('https://a.test/'));
  Jar.Options.PartitionKey := 'https://elsewhere.test';
  EXPECT_EQ('', Jar.Get('https://a.test/'));
  EXPECT_TRUE(Jar.Put('https://a.test/', 'p=2; samesite=none; secure; partitioned'));
  EXPECT_EQ('p=2', Jar.Get('https://a.test/'));
  Jar.Options.PartitionKey := 'https://top.test';
  EXPECT_EQ('p=1', Jar.Get('https://a.test/'));
  Jar.Free;
end;

procedure TestHostGarbageCollection;
var
  Jar: TJar;
  I: LongInt;
  All: RawByteString;
begin
  Jar := TJar.Create;
  EXPECT_TRUE(Jar.Put('https://b.test/', 'other=1'));
  for I := 1 to 20 do Jar.Put('https://a.test/', 'low' + IntToStr(I) + '=1; priority=low');
  for I := 1 to 20 do Jar.Put('https://a.test/', 'safe' + IntToStr(I) + '=1; secure');
  for I := 1 to 140 do Jar.Put('https://a.test/', 'n' + IntToStr(I) + '=1');
  EXPECT_EQ(181, Length(Jar.Cookies));
  Jar.Put('https://www.a.test/', 'last=1');
  { 150 are left of that site, and none of another has gone }
  EXPECT_EQ(151, Length(Jar.Cookies));
  All := Jar.Get('https://a.test/');
  EXPECT_TRUE(Pos('low1=', All) > 0, 'there are few of those');
  EXPECT_TRUE(Pos('safe1=', All) > 0, 'safe ones stay longer');
  EXPECT_TRUE(Pos('n1=', All) = 0);
  EXPECT_TRUE(Pos('n31=', All) = 0);
  EXPECT_TRUE(Pos('n32=', All) > 0);
  EXPECT_EQ('last=1', Jar.Get('https://www.a.test/'));
  EXPECT_EQ('other=1', Jar.Get('https://b.test/'));
  Jar.Free;
end;

procedure RegisterTests;
begin
  TEST('ParsedCookieTest', 'TestBasic', TestBasic);
  TEST('ParsedCookieTest', 'TestQuoted', TestQuoted);
  TEST('ParsedCookieTest', 'TestNameless', TestNameless);
  TEST('ParsedCookieTest', 'TestAttributeCase', TestAttributeCase);
  TEST('ParsedCookieTest', 'Whitespace', Whitespace);
  TEST('ParsedCookieTest', 'EnforceSizeConstraints', EnforceSizeConstraints);
  TEST('ParsedCookieTest', 'EmbeddedTerminator', EmbeddedTerminator);
  TEST('ParsedCookieTest', 'MultipleDomainAttributes', MultipleDomainAttributes);
  TEST('CookieUtilTest', 'GetCookieDomainWithString', GetCookieDomainWithString_);
  TEST('CookieUtilTest', 'TestCookieDateParsing', TestCookieDateParsing);
  TEST('CookieUtilTest', 'TestIsOnPath', TestIsOnPath);
  TEST('CookieUtilTest', 'TestIsDomainMatch', TestIsDomainMatch);
  TEST('CookieUtilComputeSameSiteContextTest', 'ForRequest', ForRequest);
  TEST('CanonicalCookieTest', 'Create', Create);
  TEST('CanonicalCookieTest', 'CreateWithExpires', CreateWithExpires);
  TEST('CanonicalCookieTest', 'CookiePrefixes', CookiePrefixes);
  TEST('CookieMonsterTest', 'Order', Order);
  TEST('CookieMonsterTest', 'SecureAndHttpOnly', SecureAndHttpOnly);
  TEST('CookieMonsterTest', 'IncludeForRequestURLSameSite', IncludeForRequestURLSameSite);
  TEST('CookieMonsterTest', 'Partitioned', Partitioned);
  TEST('CookieMonsterTest', 'TestHostGarbageCollection', TestHostGarbageCollection);
end;

end.
