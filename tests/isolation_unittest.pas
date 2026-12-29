{ isolation_unittest - which answers the browser keeps from a page process, and which requests of one it believes.
  After services/network/orb/orb_impl_unittest.cc and content/browser/child_process_security_policy_unittest.cc of
  Chromium 150, which test the same rules with other means. Copyright 2009-2025 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit isolation_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, blaise.testing, blink.cookie_jar, blink.fetcher,
  content.child_process_security_policy, network.orb, url.gurl;

function UrlOf(const Text: RawByteString): TGURL;
begin
  Result := TGURL.Create(SV(Text));
end;

function AnswerOf(const Address, Kind, Body: RawByteString; const Header: RawByteString = '';
  const Value: RawByteString = ''): TFetched;
begin
  Result := Default(TFetched);
  Result.Status := 200;
  Result.Url := UrlOf(Address);
  Result.Body := Body;
  if Kind <> '' then AddHeader(Result.Headers, 'Content-Type', Kind);
  if Header <> '' then AddHeader(Result.Headers, Header, Value);
end;

{ --- which answers --- }

procedure Sniffing;
begin
  EXPECT_TRUE(LooksLikeHtml('<!doctype html>'));
  EXPECT_TRUE(LooksLikeHtml(#$EF#$BB#$BF'  <HTML><body>'));
  EXPECT_TRUE(LooksLikeHtml('<!-- a comment -->'#10'<script>'));
  { what is behind a comment on the same line does not count: scripts may have such a line }
  EXPECT_FALSE(LooksLikeHtml('<!-- var x; --> <html>'));
  EXPECT_FALSE(LooksLikeHtml('var x = "<html>";'));
  EXPECT_FALSE(LooksLikeHtml(''));
  EXPECT_FALSE(LooksLikeHtml('<!-- without an end'));
  EXPECT_TRUE(LooksLikeXml('  <?xml version="1.0"?>'));
  EXPECT_FALSE(LooksLikeXml('<x>'));
  EXPECT_TRUE(LooksLikeData('{"key" : 1}'));
  EXPECT_TRUE(LooksLikeData(' { "a\"b" : 1}'));
  EXPECT_FALSE(LooksLikeData('{"use strict"; }'));
  EXPECT_FALSE(LooksLikeData('{ key: 1}'));
  EXPECT_FALSE(LooksLikeData('{}'));
  EXPECT_TRUE(LooksLikeData(')]}'''#10'[1, 2]'));
  EXPECT_TRUE(LooksLikeData('for(;;);{"x":1}'));
  EXPECT_FALSE(LooksLikeData('for (var i = 0;;) x();'));
end;

procedure Blocking;
var
  Media: TArray<RawByteString>;

  function IsBlocked(const Kind, Body: RawByteString; const Header: RawByteString = '';
    const Value: RawByteString = ''): Boolean;
  begin
    Result := BlocksOpaqueResponse(AnswerOf('https://b.test/x', Kind, Body, Header, Value), Media);
  end;

var
  Part: TFetched;
begin
  Media := nil;
  EXPECT_FALSE(IsBlocked('image/png', #$89'PNG'#13#10#$1A#10));
  { many servers say something wrong about pictures }
  EXPECT_FALSE(IsBlocked('text/html', #$FF#$D8#$FF#$E0));
  EXPECT_FALSE(IsBlocked('text/css', '<html>'));
  EXPECT_FALSE(IsBlocked('image/svg+xml', '<?xml version="1.0"?>'));
  EXPECT_FALSE(IsBlocked('text/javascript', 'alert(1)'));
  EXPECT_FALSE(IsBlocked('text/html', 'alert(1)'));
  EXPECT_FALSE(IsBlocked('', '{"secret": 1}'));
  EXPECT_TRUE(IsBlocked('application/json; charset=utf-8', '{"secret": 1}'));
  EXPECT_TRUE(IsBlocked('text/javascript', '{"secret": 1}'));
  EXPECT_TRUE(IsBlocked('text/html', '<html>'));
  EXPECT_TRUE(IsBlocked('application/xml', '<?xml version="1.0"?>'));
  EXPECT_TRUE(IsBlocked('application/pdf', 'abc'));
  EXPECT_TRUE(IsBlocked('text/csv', 'a,b'));
  EXPECT_FALSE(IsBlocked('text/plain', 'abc'));
  EXPECT_TRUE(IsBlocked('text/plain', 'abc', 'X-Content-Type-Options', 'NoSniff'));
  EXPECT_TRUE(IsBlocked('application/json', '[1]', 'X-Content-Type-Options', 'nosniff, other'));
  { the middle of a file: only if its beginning was a film }
  Part := AnswerOf('https://b.test/film', 'application/octet-stream', 'abc', 'Content-Range', 'bytes 100-102/200');
  Part.Status := 206;
  EXPECT_TRUE(BlocksOpaqueResponse(Part, Media));
  EXPECT_FALSE(BlocksOpaqueResponse(AnswerOf('https://b.test/film', 'application/octet-stream', #0#0#0#8'ftypmp42'),
    Media));
  EXPECT_FALSE(BlocksOpaqueResponse(Part, Media));
end;

{ --- which requests --- }

procedure Sites;
begin
  EXPECT_EQ('https://example.co.uk', string(SiteForUrl(UrlOf('https://a.b.example.co.uk:8080/x'))));
  EXPECT_EQ('http://127.0.0.1', string(SiteForUrl(UrlOf('http://127.0.0.1:8080/x'))));
  { everybody can have a page there }
  EXPECT_EQ('https://a.github.io', string(SiteForUrl(UrlOf('https://a.github.io/'))));
  EXPECT_EQ('file:', string(SiteForUrl(UrlOf('file:///home/x'))));
  EXPECT_EQ('data:', string(SiteForUrl(UrlOf('data:text/html,x'))));
  EXPECT_EQ('https://a.test', string(SiteForUrl(UrlOf('blob:https://a.test/1234'))));
  EXPECT_EQ('', string(SiteForUrl(UrlOf('about:blank'))));
end;

function RequestOf(const Address, Origin: RawByteString): TFetchRequest;
begin
  Result := TFetchRequest.Get(UrlOf(Address));
  Result.Origin := Origin;
  Result.Destination := 'image';
  Result.Asker.IsPage := True;
  Result.Asker.Initiator := UrlOf(Origin);
  Result.Asker.TopPage := UrlOf(Origin);
  Result.Asker.TopSite := 'https://a.test';
end;

procedure Requests;
var
  Lock: TSiteLock;
  R: TFetchRequest;
begin
  Lock := TSiteLock.Create;
  { nothing before it has a site }
  R := RequestOf('https://a.test/x', 'https://a.test');
  EXPECT_FALSE(Lock.CheckRequest(R));
  Lock.Site := 'https://a.test';
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_EQ('https://a.test/', string(R.Asker.TopPage.Spec));
  R := RequestOf('https://b.test/x', 'https://www.a.test');
  EXPECT_TRUE(Lock.CheckRequest(R));
  { it says that it is another one }
  R := RequestOf('https://b.test/x', 'https://b.test');
  EXPECT_FALSE(Lock.CheckRequest(R));
  R := RequestOf('https://b.test/x', 'http://a.test');
  EXPECT_FALSE(Lock.CheckRequest(R));
  { or that it is the browser }
  R := RequestOf('https://b.test/x', '');
  R.Asker := Default(TCookieAsker);
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_TRUE(R.Asker.IsPage);
  EXPECT_EQ('data:,', string(R.Asker.Initiator.Spec));
  EXPECT_EQ('null', string(R.Origin));
  { or that the page in the address line is another one }
  R := RequestOf('https://b.test/x', 'https://a.test');
  R.Asker.TopPage := UrlOf('https://b.test/');
  R.Asker.TopSite := 'https://b.test';
  R.Asker.Initiator := UrlOf('https://b.test/');
  R.Referrer := UrlOf('https://b.test/secret');
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_FALSE(R.Asker.TopPage.IsValid);
  EXPECT_EQ('https://a.test', string(R.Asker.TopSite));
  EXPECT_EQ('data:,', string(R.Asker.Initiator.Spec));
  EXPECT_FALSE(R.Referrer.IsValid);
  { files }
  R := RequestOf('file:///etc/passwd', 'null');
  R.Asker.IsOfFile := True;
  EXPECT_FALSE(Lock.CheckRequest(R));
  { headers that only the browser writes, and those that would be more than one line }
  R := RequestOf('https://a.test/x', 'https://a.test');
  AddHeader(R.Headers, 'X-Mine', 'yes');
  AddHeader(R.Headers, 'Cookie', 'a=b');
  AddHeader(R.Headers, 'Sec-Fetch-Site', 'none');
  AddHeader(R.Headers, 'X-Two', 'a'#13#10'Cookie: a=b');
  AddHeader(R.Headers, 'X: y'#13#10'Cookie', 'a=b');
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_EQ(1, Length(R.Headers));
  R.Method := 'GET / HTTP/1.1'#13#10'Cookie:a=b'#13#10;
  EXPECT_FALSE(Lock.CheckRequest(R));
  R.Method := 'TRACE';
  EXPECT_FALSE(Lock.CheckRequest(R));
  Lock.Free;
end;

procedure Navigations;
var
  Lock: TSiteLock;
  R: TFetchRequest;

  procedure Begin_(const Address: RawByteString);
  begin
    R := TFetchRequest.Get(UrlOf(Address));
    R.Destination := 'document';
    R.Frame := 1;
  end;

begin
  Lock := TSiteLock.Create;
  Lock.Site := 'https://a.test';
  { nobody has asked for that: so it is taken for a wish of the page, and strict cookies stay at home }
  Begin_('https://b.test/pay');
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_TRUE(R.Asker.IsPage and R.Asker.IsMainFrame);
  EXPECT_EQ('data:,', string(R.Asker.Initiator.Spec));
  { the person has }
  Lock.Command(UrlOf('https://b.test/pay'));
  Begin_('https://b.test/pay');
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_FALSE(R.Asker.IsPage);
  { but not for a form }
  Begin_('https://b.test/pay');
  R.Method := 'POST';
  EXPECT_TRUE(Lock.CheckRequest(R));
  EXPECT_TRUE(R.Asker.IsPage);
  EXPECT_EQ('null', string(R.Origin));
  Begin_('file:///etc/passwd');
  EXPECT_FALSE(Lock.CheckRequest(R));
  Begin_('https://a.test/');
  R.Frame := 0;
  EXPECT_FALSE(Lock.CheckRequest(R));
  Lock.Free;
end;

procedure Answers;
var
  Lock: TSiteLock;
  R: TFetchRequest;
  A: TFetched;
begin
  Lock := TSiteLock.Create;
  Lock.Site := 'https://a.test';
  { the memory of the process never has what a script may not see }
  A := AnswerOf('https://a.test/x', 'text/html', '<html>', 'Set-Cookie', 'id=1; HttpOnly');
  R := RequestOf('https://a.test/x', 'https://a.test');
  EXPECT_TRUE(Lock.CleanAnswer(R, A));
  EXPECT_EQ(1, Length(A.Headers));
  { the same site is not the same origin }
  A := AnswerOf('https://b.a.test/x', 'text/html', '<html>');
  EXPECT_FALSE(Lock.CleanAnswer(R, A));
  EXPECT_EQ('', string(A.Body));
  A := AnswerOf('https://b.test/x', 'application/json', '{"secret":1}');
  EXPECT_FALSE(Lock.CleanAnswer(R, A));
  A := AnswerOf('https://b.test/x', 'application/json', '{"secret":1}');
  A.Kind := TAnswerKind.kCors;
  EXPECT_TRUE(Lock.CleanAnswer(R, A));
  { A page in an iframe becomes a guest. From then on the process may speak for it, but not for others }
  EXPECT_FALSE(Lock.AllowsOrigin('https://b.test'));
  R.Destination := 'iframe';
  A := AnswerOf('https://b.test/x', 'text/html', '<html>');
  EXPECT_TRUE(Lock.CleanAnswer(R, A));
  EXPECT_TRUE(Lock.AllowsOrigin('https://b.test'));
  EXPECT_FALSE(Lock.AllowsOrigin('https://www.b.test'));
  { unless it does not want to be there }
  A := AnswerOf('https://c.test/x', 'text/html', '<html>', 'X-Frame-Options', 'deny');
  EXPECT_FALSE(Lock.CleanAnswer(R, A));
  EXPECT_FALSE(Lock.AllowsOrigin('https://c.test'));
  { what it has at home it does not get here }
  EXPECT_TRUE(Lock.AllowsArea('https://a.test'));
  EXPECT_FALSE(Lock.AllowsArea('https://b.test'));
  EXPECT_TRUE(Lock.AllowsArea('https://b.test^https://a.test'));
  EXPECT_FALSE(Lock.AllowsArea('https://b.test^https://b.test'));
  EXPECT_FALSE(Lock.AllowsArea('https://c.test^https://a.test'));
  EXPECT_FALSE(Lock.AllowsArea('file://'));
  EXPECT_FALSE(Lock.AllowsArea('null'));
  Lock.ForgetGuests;
  EXPECT_FALSE(Lock.AllowsOrigin('https://b.test'));
  Lock.Free;
end;

procedure Framing;

  function IsFine(const Name, Value, Top: RawByteString): Boolean;
  begin
    Result := AllowsFraming(AnswerOf('https://b.test/x', 'text/html', '', Name, Value), UrlOf(Top));
  end;

begin
  EXPECT_TRUE(IsFine('X-Other', 'deny', 'https://a.test/'));
  EXPECT_FALSE(IsFine('X-Frame-Options', 'DENY', 'https://b.test/'));
  EXPECT_TRUE(IsFine('X-Frame-Options', 'SameOrigin', 'https://b.test/'));
  EXPECT_FALSE(IsFine('X-Frame-Options', 'SAMEORIGIN', 'https://www.b.test/'));
  EXPECT_FALSE(IsFine('X-Frame-Options', 'SAMEORIGIN', ''));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'default-src *; frame-ancestors ''none''', 'https://b.test/'));
  EXPECT_TRUE(IsFine('Content-Security-Policy', 'frame-ancestors ''self''', 'https://b.test/'));
  EXPECT_TRUE(IsFine('Content-Security-Policy', 'frame-ancestors https://a.test', 'https://a.test/'));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'frame-ancestors https://a.test', 'https://a.test:81/'));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'frame-ancestors https://a.test', 'http://a.test/'));
  EXPECT_TRUE(IsFine('Content-Security-Policy', 'frame-ancestors x.test *.a.test', 'https://b.a.test/'));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'frame-ancestors *.a.test', 'https://a.test/'));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'frame-ancestors *.a.test', 'https://ba.test/'));
  EXPECT_FALSE(IsFine('Content-Security-Policy', 'frame-ancestors *, frame-ancestors ''none''', 'https://a.test/'));
  EXPECT_TRUE(IsFine('Content-Security-Policy', 'script-src *', 'https://a.test/'));
end;

procedure Others;
var
  Lock: TSiteLock;
  Asker: TCookieAsker;
begin
  Lock := TSiteLock.Create;
  Lock.Site := 'https://a.test';
  Asker := Default(TCookieAsker);
  EXPECT_TRUE(Lock.CheckCookies(UrlOf('https://a.test/'), Asker));
  EXPECT_TRUE(Asker.IsPage);
  EXPECT_FALSE(Lock.CheckCookies(UrlOf('https://b.test/'), Asker));
  EXPECT_TRUE(Lock.CheckSocket(UrlOf('wss://b.test/'), 'https://a.test', Asker));
  EXPECT_FALSE(Lock.CheckSocket(UrlOf('wss://b.test/'), 'https://b.test', Asker));
  EXPECT_FALSE(Lock.CheckSocket(UrlOf('https://b.test/'), 'https://a.test', Asker));
  EXPECT_FALSE(Lock.AllowsOrigin('https://a.test/'));
  EXPECT_FALSE(Lock.AllowsOrigin('https://a.test'#13#10'X: y'));
  Lock.Free;
end;

procedure RegisterTests;
begin
  TEST('OpaqueResponseTest', 'Sniffing', Sniffing);
  TEST('OpaqueResponseTest', 'Blocking', Blocking);
  TEST('SecurityPolicyTest', 'Sites', Sites);
  TEST('SecurityPolicyTest', 'Requests', Requests);
  TEST('SecurityPolicyTest', 'Navigations', Navigations);
  TEST('SecurityPolicyTest', 'Answers', Answers);
  TEST('SecurityPolicyTest', 'Framing', Framing);
  TEST('SecurityPolicyTest', 'Others', Others);
end;

end.
