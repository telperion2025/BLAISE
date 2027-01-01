{ net_http_unittest - what stands in the headers of HTTP, and answers in pieces.
  Ported from net/http/http_util_unittest.cc, http_response_headers_unittest.cc and
  http_chunked_decoder_unittest.cc, Chromium 150.0.7871.323; the names are the
  originals'. Copyright 2011 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  The tables are in net_data.inc, which tools/net_tests.py makes. Left out: what
  concerns places in a text where we give back copies, and headers for a disk or
  another process. }
unit net_http_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  net.transport_security_state,
  SysUtils, url.gurl, base.time.time, net.http_util, net.http_response_headers, net.http_chunked_decoder,
  net.net_errors, blaise.testing;

{$I net_data.inc}

const
  kUnsafeHeaders: array[0..30] of RawByteString = (
    'sec-', 'sEc-', 'sec-foo', 'sEc-FoO', 'proxy-', 'pRoXy-', 'proxy-foo', 'pRoXy-FoO', 'accept-charset',
    'accept-encoding', 'access-control-request-headers', 'access-control-request-method',
    'access-control-request-private-network', 'connection', 'content-length', 'cookie', 'cookie2', 'date',
    'dnt', 'expect', 'host', 'keep-alive', 'origin', 'referer', 'set-cookie', 'te', 'trailer',
    'transfer-encoding', 'upgrade', 'user-agent', 'via');
  kSafeHeaders: array[0..41] of RawByteString = (
    'foo', 'x-', 'x-foo', 'content-disposition', 'update', 'accept-charseta', 'accept_charset',
    'accept-encodinga', 'accept_encoding', 'access-control-request-headersa', 'access-control-request-header',
    'access_control_request_header', 'access-control-request-methoda', 'access_control_request_method',
    'connectiona', 'content-lengtha', 'content_length', 'content-transfer-encoding', 'cookiea', 'cookie2a',
    'cookie3', 'content-transfer-encodinga', 'content_transfer_encoding', 'datea', 'expecta', 'hosta',
    'keep-alivea', 'keep_alive', 'origina', 'referera', 'referrer', 'tea', 'trailera', 'transfer-encodinga',
    'transfer_encoding', 'upgradea', 'user-agenta', 'user_agent', 'viaa', 'x-http-method',
    'x-http-method-override', 'x-method-override');

type
  THeaders = THttpResponseHeaders;

{ ---- http_util_unittest.cc ---- }

procedure IsSafeHeader_;
const
  kWithMethods: array[0..2] of RawByteString = ('x-http-method', 'x-http-method-override', 'x-method-override');
  { behind a + those that are safe }
  kMethods: array[0..11] of RawByteString = ('connect', 'trace', 'track', 'CONNECT', 'cOnnEcT', '+get', '+get,post',
    'get,connect', 'get, connect', 'get,connect ,post', 'get,,,,connect', 'trace,get,PUT');
var Name, Value: RawByteString;
begin
  for Name in kUnsafeHeaders do
  begin
    EXPECT_FALSE(IsSafeHeader(Name, ''), Name);
    EXPECT_FALSE(IsSafeHeader(UpperCase(Name), ''), Name);
  end;
  for Name in kSafeHeaders do
  begin
    EXPECT_TRUE(IsSafeHeader(Name, ''), Name);
    EXPECT_TRUE(IsSafeHeader(UpperCase(Name), ''), Name);
  end;
  for Name in kWithMethods do
    for Value in kMethods do
      if Value[1] = '+' then EXPECT_TRUE(IsSafeHeader(Name, Copy(Value, 2, 99)), Value)
      else EXPECT_FALSE(IsSafeHeader(Name, Value), Value);
end;

{ names and values with | between }
function Joined(const Pairs: TNameValues): RawByteString;
var I: LongInt;
begin
  Result := '';
  for I := 0 to High(Pairs) do Result := Result + Pairs[I].Name + '=' + Pairs[I].Value + '|';
end;

function JoinedList(const List: TStringArray): RawByteString;
var I: LongInt;
begin
  Result := '';
  for I := 0 to High(List) do Result := Result + List[I] + '|';
end;

procedure HeadersIterator;
begin
  EXPECT_EQ('foo=1|bar=hello world|baz=3|',
    Joined(ParseHeaderLines('foo: 1'#9#13#10'bar: hello world'#13#10'baz: 3 '#13#10, #13#10)));
end;

procedure HeadersIterator_Malformed;
begin
  EXPECT_EQ('foo=1|bar=4|', Joined(ParseHeaderLines('foo: 1'#10': 2'#10'3'#10'bar: 4', #10)));
  EXPECT_EQ('', Joined(ParseHeaderLines('[ignore me] /: 3'#13#10, #13#10)));
  EXPECT_EQ('bar=4|', Joined(ParseHeaderLines('[ignore me] /: 3'#13#10'bar: 4'#10, #13#10)));
end;

procedure ValuesIterator;
begin
  EXPECT_EQ('must-revalidate|no-cache="foo, bar"|private|',
    JoinedList(SplitValues(' must-revalidate,   no-cache="foo, bar"'#9', private ', ',')));
  EXPECT_EQ('foopy|', JoinedList(SplitValues(', foopy , '#9' ,,,', ',')));
  EXPECT_EQ('|foopy|||||', JoinedList(SplitValues(', foopy , '#9' ,,,', ',', False)));
  EXPECT_EQ('', JoinedList(SplitValues(' '#9' ', ',')));
  EXPECT_EQ('|', JoinedList(SplitValues(' '#9' ', ',', False)));
end;

procedure Unquote_;
begin
  EXPECT_EQ('xyz"abc', Unquote('"xyz\"abc"'));
  EXPECT_EQ('xyz\abc', Unquote('"xyz\\abc"'));
  EXPECT_EQ('xyz\\\abc', Unquote('"xyz\\\\\\abc"'));
  EXPECT_EQ('xyzXabc', Unquote('"xyz\Xabc"'));
  EXPECT_EQ('X', Unquote('X'));
  EXPECT_EQ('"', Unquote('"'));
  EXPECT_EQ('foo"bar', Unquote('"foo"bar"'));
  EXPECT_EQ('foo', Unquote('"foo\"'));
end;

procedure StrictUnquote_;
const
  kRight: array[0..5, 0..1] of RawByteString = (('"xyz\"abc"', 'xyz"abc'), ('"xyz\\abc"', 'xyz\abc'),
    ('"xyz\\\\\\abc"', 'xyz\\\abc'), ('"xyz\Xabc"', 'xyzXabc'), ('""', ''), ('"\\"', '\'));
  kWrong: array[0..8] of RawByteString = ('X', '', '"', '"xyz', '"abc''', '"abc\"', '"\"', '''x"''', '''''');
var
  I: LongInt;
  S: RawByteString;
begin
  for I := 0 to High(kRight) do
  begin
    EXPECT_TRUE(StrictUnquote(kRight[I, 0], S), kRight[I, 0]);
    EXPECT_EQ(kRight[I, 1], S);
  end;
  for I := 0 to High(kWrong) do EXPECT_FALSE(StrictUnquote(kWrong[I], S), kWrong[I]);
  EXPECT_TRUE(StrictUnquote('"x''"', S));
  EXPECT_EQ('x''', S);
end;

procedure Quote_;
begin
  EXPECT_EQ('"xyz\"abc"', Quote('xyz"abc'));
  EXPECT_EQ('"xyz\\abc"', Quote('xyz\abc'));
  EXPECT_EQ('"xyzXabc"', Quote('xyzXabc'));
end;

{ nowhere is npos in the original }
function Place(const S: RawByteString): Int64;
begin
  if S = 'std::string::npos' then Result := 0 else Result := StrToInt64(S);
end;

procedure LocateEnd;
var I: LongInt;
begin
  for I := 0 to High(LocateEndOfHeadersTests) do
    EXPECT_EQ(Place(LocateEndOfHeadersTests[I, 1]),
      LocateEndOfHeaders(PAnsiChar(LocateEndOfHeadersTests[I, 0]), Length(LocateEndOfHeadersTests[I, 0])));
  for I := 0 to High(LocateEndOfAdditionalHeadersTests) do
    EXPECT_EQ(Place(LocateEndOfAdditionalHeadersTests[I, 1]), LocateEndOfAdditionalHeaders(
      PAnsiChar(LocateEndOfAdditionalHeadersTests[I, 0]), Length(LocateEndOfAdditionalHeadersTests[I, 0])));
end;

function Replaced(const S: RawByteString; Old, New: AnsiChar): RawByteString;
var I: SizeInt;
begin
  Result := S;
  UniqueString(Result);
  for I := 1 to Length(Result) do
    if Result[I] = Old then Result[I] := New;
end;

procedure AssembleRawHeaders_;
var I: LongInt;
begin
  for I := 0 to High(AssembleRawHeadersTests) do
    EXPECT_EQ(AssembleRawHeadersTests[I, 1],
      Replaced(AssembleRawHeaders(Replaced(AssembleRawHeadersTests[I, 0], '|', #0)), #0, '|'), IntToStr(I));
end;

procedure RequestUrlSanitize;
var I: LongInt;
begin
  for I := 0 to High(RequestUrlSanitizeTests) do
    EXPECT_EQ(RequestUrlSanitizeTests[I, 1], SpecForRequest(GURL(RequestUrlSanitizeTests[I, 0])));
end;

procedure GenerateAcceptLanguageHeader_;
begin
  EXPECT_EQ('', GenerateAcceptLanguageHeader(''));
  EXPECT_EQ('es', GenerateAcceptLanguageHeader('es'));
  EXPECT_EQ('en-US,fr;q=0.9,de;q=0.8', GenerateAcceptLanguageHeader('en-US,fr,de'));
  EXPECT_EQ('en-US,fr;q=0.9,de;q=0.8,ko;q=0.7,zh-CN;q=0.6,ja;q=0.5',
    GenerateAcceptLanguageHeader('en-US,fr,de,ko,zh-CN,ja'));
end;

procedure ParseContentType_;
var
  I: LongInt;
  MimeType, Charset, Boundary: RawByteString;
  HadCharset: Boolean;
begin
  for I := 0 to High(ParseContentTypeTests) do
  begin
    MimeType := '';
    Charset := '';
    Boundary := '';
    HadCharset := False;
    ParseContentType(ParseContentTypeTests[I, 0], MimeType, Charset, HadCharset, Boundary);
    EXPECT_EQ(ParseContentTypeTests[I, 1], MimeType, ParseContentTypeTests[I, 0]);
    EXPECT_EQ(ParseContentTypeTests[I, 2], Charset, ParseContentTypeTests[I, 0]);
    EXPECT_EQ(ParseContentTypeTests[I, 3] = 'true', HadCharset, ParseContentTypeTests[I, 0]);
    EXPECT_EQ(ParseContentTypeTests[I, 4], Boundary, ParseContentTypeTests[I, 0]);
  end;
end;

procedure ParseContentResetCharset;
var
  MimeType, Charset, Boundary: RawByteString;
  HadCharset: Boolean;

  procedure Next(const ContentType, ExpectedType, ExpectedCharset: RawByteString; ExpectedHad: Boolean);
  begin
    ParseContentType(ContentType, MimeType, Charset, HadCharset, Boundary);
    EXPECT_EQ(ExpectedType, MimeType);
    EXPECT_EQ(ExpectedCharset, Charset);
    EXPECT_EQ(ExpectedHad, HadCharset);
  end;

begin
  MimeType := '';
  Charset := '';
  Boundary := '';
  HadCharset := False;
  Next('Text/Html', 'text/html', '', False);
  Next('tExt/hTml;charset=utf-8', 'text/html', 'utf-8', True);
  { the same type without one keeps it, and another type does not }
  Next('teXt/htMl', 'text/html', 'utf-8', True);
  Next('texT/plaiN', 'text/plain', '', True);
end;

procedure ParseContentRangeHeader;
var
  I: LongInt;
  First, Last, Whole: Int64;
begin
  for I := 0 to High(ParseContentRangeHeaderTests) do
  begin
    EXPECT_EQ(ParseContentRangeHeaderTests[I, 1] = 'true',
      ParseContentRangeHeaderFor206(ParseContentRangeHeaderTests[I, 0], First, Last, Whole),
      ParseContentRangeHeaderTests[I, 0]);
    EXPECT_EQ(StrToInt64(ParseContentRangeHeaderTests[I, 2]), First, ParseContentRangeHeaderTests[I, 0]);
    EXPECT_EQ(StrToInt64(ParseContentRangeHeaderTests[I, 3]), Last, ParseContentRangeHeaderTests[I, 0]);
    EXPECT_EQ(StrToInt64(ParseContentRangeHeaderTests[I, 4]), Whole, ParseContentRangeHeaderTests[I, 0]);
  end;
end;

function TimeOf(const S: RawByteString): TTime;
begin
  EXPECT_TRUE(TTime.FromUTCString(PAnsiChar(S), Result), S);
end;

procedure ParseRetryAfterHeader_;
const
  kWrong: array[0..6] of RawByteString = ('', '-3', '-2', '-1', '+0', '+1', 'Mon, 1 Jan 1900 12:34:56 GMT');
  kRight: array[0..6] of LongInt = (0, 1, 2, 3, 60, 3600, 86400);
var
  Now, Later: TTime;
  After: TTimeDelta;
  S: RawByteString;
  N: LongInt;
begin
  Now := TimeOf('Wed, 5 Nov 2014 22:39:30 GMT');
  Later := TimeOf('Thu, 1 Jan 2015 12:34:56 GMT');
  for S in kWrong do EXPECT_FALSE(ParseRetryAfterHeader(S, Now, After), S);
  for N in kRight do
  begin
    EXPECT_TRUE(ParseRetryAfterHeader(IntToStr(N), Now, After));
    EXPECT_EQ(N, After.InSeconds);
  end;
  EXPECT_TRUE(ParseRetryAfterHeader('Thu, 1 Jan 2015 12:34:56 GMT', Now, After));
  EXPECT_EQ((Later - Now).InSeconds, After.InSeconds);
end;

procedure TimeFormatHTTP_;
begin
  EXPECT_EQ('Sat, 30 Apr 2011 22:42:07 GMT', TimeFormatHTTP(TimeOf('Sat, 30 Apr 2011 22:42:07 GMT')));
end;

{ Expected ends with ! if the rest is wrong }
procedure Pairs(const S, Expected: RawByteString; OptionalValues: Boolean = False; StrictQuotes: Boolean = False);
var
  List: TNameValues;
  Got: RawByteString;
  Good: Boolean;
begin
  Good := ParseNameValuePairs(S, ';', List, OptionalValues, StrictQuotes);
  Got := Joined(List);
  if not Good then Got := Got + '!';
  EXPECT_EQ(Expected, Got, S);
end;

procedure NameValuePairsIterator;
begin
  Pairs('', '');
  { ' is no quotation mark, and " is one }
  Pairs('alpha=1; beta= 2 ;cappa ='' 3; foo='';cappa =" 3; foo=";delta= " \"4\" "; e= " ''5''"; e=6;' +
    'f="\"\h\e\l\l\o\ \w\o\r\l\d\"";g=""; h="hello"',
    'alpha=1|beta=2|cappa='' 3|foo=''|cappa= 3; foo=|delta= "4" |e= ''5''|e=6|f="hello world"|g=|h=hello|');
end;

procedure NameValuePairsIteratorOptionalValues;
begin
  Pairs('alpha=1; beta;cappa ;  delta; e    ; f=1', 'alpha=1|!');
  Pairs('alpha=1; beta;cappa ;  delta; e    ; f=1', 'alpha=1|beta=|cappa=|delta=|e=|f=1|', True);
end;

procedure NameValuePairsIteratorIllegalInputs;
begin
  Pairs('alpha=1; beta', 'alpha=1|!');
  Pairs('beta', '!');
  Pairs('alpha=1; "beta"=2', 'alpha=1|!');
  Pairs('"beta"=2', '!');
  Pairs('alpha=1;beta=', 'alpha=1|!');
  Pairs('alpha=1;beta=;cappa=2', 'alpha=1|!');
end;

procedure NameValuePairsIteratorSeparatorsAndQuotes;
begin
  Pairs(' ; ;;alpha=1; ;; ; beta= 2;cappa=3;;; ; ', 'alpha=1|beta=2|cappa=3|');
  Pairs('name="value', 'name=value|');
  Pairs('foo=bar; name="value\"', 'foo=bar|!', False, True);
  Pairs('foo="bar"; name="va"lue"', 'foo=bar|!', False, True);
  Pairs('foo="bar"; name="value', 'foo=bar|!', False, True);
  Pairs('foo="bar"; name=''value; ok=it''', 'foo=bar|name=''value|ok=it''|', False, True);
end;

procedure HasValidators_;
const
  kEtags: array[0..3] of RawByteString = ('', '"strong"', 'W/"weak"', '""');
  kDates: array[0..2] of RawByteString = ('', 'Tue, 15 Nov 1994 12:45:26 GMT', 'invalid');
var E, D: LongInt;
begin
  for E := 0 to 3 do
    for D := 0 to 2 do
    begin
      EXPECT_FALSE(HasValidators(HTTP_0_9, kEtags[E], kDates[D]));
      { 1.0 knows only the date, and 1.1 both }
      EXPECT_EQ(D = 1, HasValidators(HTTP_1_0, kEtags[E], kDates[D]));
      EXPECT_EQ((D = 1) or (E > 0), HasValidators(HTTP_1_1, kEtags[E], kDates[D]));
    end;
end;

procedure IsValidHeaderValue_;
var
  C: AnsiChar;
  S: RawByteString;
begin
  EXPECT_FALSE(IsValidHeaderValue('X-Requested-With: chrome'#0'Sec-Unsafe: injected'));
  EXPECT_FALSE(IsValidHeaderValue('X-Requested-With: chrome'#13#10'Sec-Unsafe: injected'));
  EXPECT_FALSE(IsValidHeaderValue('X-Requested-With: chrome'#10'Sec-Unsafe: injected'));
  EXPECT_FALSE(IsValidHeaderValue('X-Requested-With: chrome'#13'Sec-Unsafe: injected'));
  S := #9;
  for C := ' ' to '~' do S := S + C;
  for C := #$80 to #$FF do S := S + C;
  EXPECT_TRUE(IsValidHeaderValue(S));
end;

procedure IsToken_;
var C: AnsiChar;
begin
  for C := #0 to #$FF do
    EXPECT_EQ(not (C in [#0..' ', #$7F..#$FF, '(', ')', '<', '>', '@', ',', ';', ':', '\', '"', '/', '[', ']', '?',
      '=', #$7B, #$7D]), IsTokenChar(C), IntToStr(Ord(C)));
  EXPECT_TRUE(IsToken('valid'));
  EXPECT_TRUE(IsToken('!'));
  EXPECT_FALSE(IsToken(''));
  EXPECT_FALSE(IsToken('hello, world'));
  EXPECT_FALSE(IsToken(#0));
end;

procedure LWS;
var C: AnsiChar;
begin
  for C := #0 to #$FF do EXPECT_EQ((C = ' ') or (C = #9), IsLWS(C));
  EXPECT_EQ('', TrimLWS(''));
  EXPECT_EQ('a', TrimLWS(' a '));
  EXPECT_EQ(#1'z'#$FF, TrimLWS(' '#1'z'#$FF' '));
  EXPECT_EQ('a b', TrimLWS(' a b '));
  EXPECT_EQ(#13'a'#10, TrimLWS(#13'a'#10));
  EXPECT_EQ('a '#9' b', TrimLWS(' '#9' a '#9' b'#9' '#9));
end;

procedure ParseContentEncoding_;
var
  I, J, K: LongInt;
  List: TStringArray;
  S: RawByteString;
begin
  for I := 0 to High(ParseContentEncodingTests) do
  begin
    if ParseContentEncoding(ParseContentEncodingTests[I, 0], List) then
    begin
      { in the original it is a set, and in order }
      for J := 1 to High(List) do
        for K := J downto 1 do
          if List[K] < List[K - 1] then
          begin
            S := List[K];
            List[K] := List[K - 1];
            List[K - 1] := S;
          end;
      S := JoinedList(List);
      SetLength(S, Length(S) - Ord(S <> ''));
    end
    else S := 'INVALID';
    EXPECT_EQ(ParseContentEncodingTests[I, 1], S, ParseContentEncodingTests[I, 0]);
  end;
end;

procedure ExpandLanguageList_;
const
  kLists: array[0..10, 0..1] of RawByteString = (('', ''), ('en-US', 'en-US,en'), ('fr', 'fr'),
    ('en-US,en-CA', 'en-US,en-CA,en'), ('en-US,en-CA,fr', 'en-US,en-CA,en,fr'),
    ('en-US,en-CA,fr,en-AU', 'en-US,en-CA,en,fr,en-AU'), ('en-US,en-CA,fr-CA', 'en-US,en-CA,en,fr-CA,fr'),
    ('en-US,fr-CA,it,fr,es-AR,it-IT', 'en-US,en,fr-CA,fr,it,es-AR,es,it-IT'), ('en-US, fr', 'en-US,en,fr'),
    ('x-private-agreement-subtags', 'x-private-agreement-subtags'), ('i-klingon', 'i-klingon'));
var I: LongInt;
begin
  for I := 0 to High(kLists) do EXPECT_EQ(kLists[I, 1], ExpandLanguageList(kLists[I, 0]));
end;

{ ---- http_response_headers_unittest.cc ---- }

{ the lines in the tables end with #10 }
function Parsed(const Text: RawByteString): THeaders;
begin
  Result := THeaders.FromRaw(Replaced(Text, #10, #0) + #0);
end;

function ToSimpleString(const Headers: THeaders): RawByteString;
var I: LongInt;
begin
  Result := Headers.StatusLine + #10;
  for I := 0 to High(Headers.Lines) do
    Result := Result + Headers.Lines[I].Name + ': ' + Headers.Lines[I].Value + #10;
end;

procedure TestCommon;
var
  I: LongInt;
  H: THeaders;
  Version: RawByteString;
begin
  for I := 0 to High(ResponseHeadersTests) do
  begin
    H := Parsed(ResponseHeadersTests[I, 0]);
    EXPECT_EQ(ResponseHeadersTests[I, 1], ToSimpleString(H));
    { as HttpVersion(1,1) }
    Version := ResponseHeadersTests[I, 2];
    EXPECT_EQ(StrToInt(Version[Pos('(', Version) + 1]) shl 8 + StrToInt(Version[Length(Version) - 1]), H.Version);
    EXPECT_EQ(StrToInt(ResponseHeadersTests[I, 3]), H.ResponseCode);
    EXPECT_EQ(ResponseHeadersTests[I, 4], H.GetStatusText);
  end;
end;

procedure EnumerateHeader_;
const kValues: array[0..6] of RawByteString = ('', '', 'private', 'no-cache="set-cookie,server"', '', 'no-store', '');
var
  H: THeaders;
  Iter: SizeInt;
  I: LongInt;
  V: RawByteString;
begin
  H := Parsed('HTTP/1.1 200 OK'#10'Cache-control:,,private , no-cache="set-cookie,server",'#10 +
    'cache-Control: no-store'#10'cache-Control:'#10);
  Iter := 0;
  for I := 0 to High(kValues) do
  begin
    EXPECT_TRUE(H.EnumerateHeader(Iter, 'cache-control', V));
    EXPECT_EQ(kValues[I], V);
  end;
  EXPECT_FALSE(H.EnumerateHeader(Iter, 'cache-control', V));

  { these commas are no lists }
  H := Parsed('HTTP/1.1 401 OK'#10'WWW-Authenticate:Digest realm=foobar, nonce=x, domain=y'#10 +
    'WWW-Authenticate:Basic realm=quatar'#10'Date: Tue, 07 Aug 2007 23:10:55 GMT'#10);
  Iter := 0;
  EXPECT_TRUE(H.EnumerateHeader(Iter, 'WWW-Authenticate', V));
  EXPECT_EQ('Digest realm=foobar, nonce=x, domain=y', V);
  EXPECT_TRUE(H.EnumerateHeader(Iter, 'WWW-Authenticate', V));
  EXPECT_EQ('Basic realm=quatar', V);
  EXPECT_FALSE(H.EnumerateHeader(Iter, 'WWW-Authenticate', V));
  EXPECT_EQ('Tue, 07 Aug 2007 23:10:55 GMT', H.FirstValue('date'));
end;

procedure DefaultDateToGMT;
var
  H: THeaders;
  Expected, Got: TTime;
begin
  Expected := TimeOf('Tue, 07 Aug 2007 23:10:55 GMT');
  H := Parsed('HTTP/1.1 200 OK'#10'Date: Tue, 07 Aug 2007 23:10:55'#10 +
    'Last-Modified: Tue, 07 Aug 2007 19:10:55 EDT'#10'Expires: Tue, 07 Aug 2007 23:10:55 UTC'#10);
  EXPECT_TRUE(H.GetDateValue(Got));
  EXPECT_TRUE(Got = Expected);
  EXPECT_TRUE(H.GetLastModifiedValue(Got));
  EXPECT_TRUE(Got = Expected);
end;

procedure GetAgeValue_;

  { -1 stands for none }
  function Age(const S: RawByteString): Int64;
  var Value: TTimeDelta;
  begin
    if Parsed('HTTP/1.1 200 OK'#10'Age: ' + S + #10).GetAgeValue(Value) then Result := Value.InSeconds
    else Result := -1;
  end;

begin
  EXPECT_EQ(10, Age('10'));
  EXPECT_EQ(0, Age('0'));
  EXPECT_EQ(-1, Age('donkey'));
  EXPECT_EQ(-1, Age('-10'));
  EXPECT_EQ(-1, Age('+10'));
  EXPECT_EQ($FFFFFFFF, Age('999999999999999999999999999999999999999999'));
end;

procedure GetMimeType;
var
  I: LongInt;
  H: THeaders;
  MimeType, Charset, All: RawByteString;
begin
  for I := 0 to High(MimeTypeTests) do
  begin
    H := Parsed(MimeTypeTests[I, 0]);
    H.GetMimeTypeAndCharset(MimeType, Charset);
    EXPECT_EQ(MimeTypeTests[I, 1], MimeType, MimeTypeTests[I, 0]);
    EXPECT_EQ(MimeTypeTests[I, 3], Charset, MimeTypeTests[I, 0]);
    H.GetNormalizedHeader('content-type', All);
    EXPECT_EQ(MimeTypeTests[I, 5], All);
  end;
end;

procedure RequiresValidation_;
const
  kNames: array[TValidationType] of RawByteString = ('VALIDATION_NONE', 'VALIDATION_ASYNCHRONOUS',
    'VALIDATION_SYNCHRONOUS');
var I: LongInt;
begin
  for I := 0 to High(RequiresValidationTests) do
    EXPECT_EQ(RequiresValidationTests[I, 1], kNames[Parsed(RequiresValidationTests[I, 0]).RequiresValidation(
      TimeOf('Wed, 28 Nov 2007 00:40:09 GMT'), TimeOf('Wed, 28 Nov 2007 00:40:12 GMT'),
      TimeOf('Wed, 28 Nov 2007 00:45:20 GMT'))], RequiresValidationTests[I, 0]);
end;

procedure Update_;
var
  I: LongInt;
  H: THeaders;
begin
  for I := 0 to High(UpdateTests) do
  begin
    H := Parsed(UpdateTests[I, 0]);
    H.Update(Parsed(UpdateTests[I, 1]));
    EXPECT_EQ(UpdateTests[I, 2], ToSimpleString(H));
  end;
end;

procedure EnumerateHeaderLines;
var
  I: LongInt;
  S: RawByteString;
begin
  for I := 0 to High(EnumerateHeaderTests) do
  begin
    S := ToSimpleString(Parsed(EnumerateHeaderTests[I, 0]));
    EXPECT_EQ(EnumerateHeaderTests[I, 1], Copy(S, Pos(#10, S) + 1, MaxInt));
  end;
end;

procedure IsRedirect_;
var
  I: LongInt;
  Location: RawByteString;
begin
  for I := 0 to High(IsRedirectTests) do
  begin
    EXPECT_EQ(IsRedirectTests[I, 2] = 'true', Parsed(IsRedirectTests[I, 0]).IsRedirect(Location),
      IsRedirectTests[I, 0]);
    EXPECT_EQ(IsRedirectTests[I, 1], Location, IsRedirectTests[I, 0]);
  end;
end;

{ the numbers stand by themselves, or in ByteCount(), or it is nullopt }
function Number(const S: RawByteString): Int64;
begin
  if S = 'std::nullopt' then Exit(-1);
  if S[Length(S)] = ')' then Result := StrToInt64(Copy(S, Pos('(', S) + 1, Length(S) - Pos('(', S) - 1))
  else if S = 'std::numeric_limits<int64_t>::max()' then Result := High(Int64)
  else Result := StrToInt64(S);
end;

procedure Numbers;
var I: LongInt;
begin
  for I := 0 to High(ContentLengthTests) do
    EXPECT_EQ(Number(ContentLengthTests[I, 1]), Parsed(ContentLengthTests[I, 0]).GetContentLength,
      ContentLengthTests[I, 0]);
  for I := 0 to High(GetInt64HeaderValueTests) do
    EXPECT_EQ(Number(GetInt64HeaderValueTests[I, 1]),
      Parsed(GetInt64HeaderValueTests[I, 0]).GetInt64HeaderValue('heaDer'), GetInt64HeaderValueTests[I, 0]);
end;

procedure ContentRange;
var
  I: LongInt;
  First, Last, Whole: Int64;
begin
  for I := 0 to High(ContentRangeTests) do
  begin
    EXPECT_EQ(ContentRangeTests[I, 1] = 'true', Parsed(ContentRangeTests[I, 0]).GetContentRangeFor206(
      First, Last, Whole));
    EXPECT_EQ(StrToInt64(ContentRangeTests[I, 2]), First);
    EXPECT_EQ(StrToInt64(ContentRangeTests[I, 3]), Last);
    EXPECT_EQ(StrToInt64(ContentRangeTests[I, 4]), Whole);
  end;
end;

procedure YesOrNo;
var
  I: LongInt;
  H: THeaders;
begin
  for I := 0 to High(KeepAliveTests) do
    EXPECT_EQ(KeepAliveTests[I, 1] = 'true', Parsed(KeepAliveTests[I, 0]).IsKeepAlive, KeepAliveTests[I, 0]);
  for I := 0 to High(StrongValidatorsTest) do
  begin
    H := Parsed(StrongValidatorsTest[I, 0]);
    EXPECT_EQ(StrongValidatorsTest[I, 1] = 'true', H.HasStrongValidators, StrongValidatorsTest[I, 0]);
    if H.HasStrongValidators then EXPECT_TRUE(H.HasValidators);
  end;
end;

procedure GetNormalizedHeader_;
var H: THeaders;

  procedure Check(const Name, Expected: RawByteString);
  var V: RawByteString;
  begin
    EXPECT_TRUE(H.GetNormalizedHeader(Name, V), Name);
    EXPECT_EQ(Expected, V, Name);
  end;

begin
  H := Parsed('HTTP/1.1 200 OK'#10'a:'#10'b: '#10'c:*'#10'd: *'#10'e:    '#10'a: '#10'b:*'#10'c:'#10'd:*'#10'a:'#10);
  Check('a', ', , ');
  Check('b', ', *');
  Check('c', '*, ');
  Check('d', '*, *');
  Check('e', '');
  EXPECT_FALSE(H.HasHeader('f'));
  H := Parsed('HTTP/1.1 200 OK'#10'a: foo, bar'#10'b: , foo, bar,'#10'c: ,,,'#10'd:  ,  ,  ,  '#10 +
    'e:'#9','#9','#9','#9#10'a: ,');
  Check('a', 'foo, bar, ,');
  Check('b', ', foo, bar,');
  Check('c', ',,,');
  Check('d', ',  ,  ,');
  Check('e', ','#9','#9',');
end;

procedure AddSetRemove;
const kBegin = 'HTTP/1.1 200 OK'#10'connection: keep-alive'#10'Cache-control: max-age=10000'#10;
var
  H: THeaders;
  I, Between: LongInt;
begin
  H := Parsed(kBegin);
  H.AddHeader('Content-Length', '450');
  EXPECT_EQ(kBegin + 'Content-Length: 450'#10, ToSimpleString(H));
  H.AddHeader('Content-Length', '   42    ');
  EXPECT_EQ(kBegin + 'Content-Length: 450'#10'Content-Length: 42'#10, ToSimpleString(H));
  H.SetHeader('Content-Length', '   42    ');
  EXPECT_EQ(kBegin + 'Content-Length: 42'#10, ToSimpleString(H));
  H.SetHeader('connection', 'close');
  EXPECT_EQ('HTTP/1.1 200 OK'#10'Cache-control: max-age=10000'#10'Content-Length: 42'#10'connection: close'#10,
    ToSimpleString(H));
  for I := 0 to High(RemoveHeaderTests) do
  begin
    H := Parsed(RemoveHeaderTests[I, 0]);
    H.RemoveHeader(RemoveHeaderTests[I, 1]);
    EXPECT_EQ(RemoveHeaderTests[I, 2], ToSimpleString(H));
  end;
  for I := 0 to High(RemoveHeadersTests) do
  begin
    H := Parsed(RemoveHeadersTests[I, 0]);
    Between := Pos(#1, RemoveHeadersTests[I, 1]);
    H.RemoveHeaders([Copy(RemoveHeadersTests[I, 1], 1, Between - 1),
      Copy(RemoveHeadersTests[I, 1], Between + 1, MaxInt)]);
    EXPECT_EQ(RemoveHeadersTests[I, 2], ToSimpleString(H));
  end;
  for I := 0 to High(ReplaceStatusTests) do
  begin
    H := Parsed(ReplaceStatusTests[I, 0]);
    H.ReplaceStatusLine(ReplaceStatusTests[I, 1]);
    EXPECT_EQ(ReplaceStatusTests[I, 2], ToSimpleString(H));
  end;
end;

function WithCacheControl(const S: RawByteString): THeaders;
begin
  Result := Parsed('HTTP/1.1 200 OK'#10'Cache-Control: ' + S + #10);
end;

procedure MaxAge;

  { -1 stands for none }
  function Age(const S: RawByteString): Int64;
  var Value: TTimeDelta;
  begin
    if WithCacheControl(S).GetMaxAgeValue(Value) then Result := Value.InSeconds else Result := -1;
  end;

var I: LongInt;
begin
  EXPECT_EQ(-1, Age('nocache'));
  EXPECT_EQ(-1, Age('max-age=,private'));
  EXPECT_EQ(-1, Age('max-age= ,private'));
  EXPECT_EQ(-1, Age('max-age=1 2'));
  EXPECT_EQ(-1, Age('max-age=-7'));
  EXPECT_EQ(-1, Age('max-age = 7'));
  EXPECT_EQ(7, Age('max-age= 7  '));
  EXPECT_EQ(10, Age('max-age=10, max-age=20'));
  EXPECT_EQ(20, Age('max-age10, max-age=now, max-age=20, max-age=30'));
  EXPECT_EQ(15, Age('Max-aGe=15'));
  EXPECT_EQ(TTimeDelta.FiniteMax.InSeconds, Age('max-age=99999999999999999999'));
  for I := 0 to High(MaxAgeTests) do
    EXPECT_EQ(Number(MaxAgeTests[I, 1]), Age('max-age=' + MaxAgeTests[I, 0]), MaxAgeTests[I, 0]);
end;

procedure StaleWhileRevalidate;

  function Stale(const S: RawByteString): Int64;
  var Value: TTimeDelta;
  begin
    if WithCacheControl(S).GetStaleWhileRevalidateValue(Value) then Result := Value.InSeconds else Result := -1;
  end;

begin
  EXPECT_EQ(-1, Stale('max-age=3600'));
  EXPECT_EQ(-1, Stale('max-age=3600,stale-while-revalidate='));
  EXPECT_EQ(-1, Stale('max-age=3600,stale-while-revalidate=true'));
  EXPECT_EQ(7200, Stale('max-age=3600,stale-while-revalidate=7200'));
  EXPECT_EQ(1, Stale('stale-while-revalidate=1,stale-while-revalidate=7200'));
end;

procedure GetCurrentAge_;
var I: LongInt;
begin
  for I := 0 to High(GetCurrentAgeTests) do
    EXPECT_EQ(StrToInt(GetCurrentAgeTests[I, 4]), Parsed(GetCurrentAgeTests[I, 0]).GetCurrentAge(
      TimeOf(GetCurrentAgeTests[I, 1]), TimeOf(GetCurrentAgeTests[I, 2]), TimeOf(GetCurrentAgeTests[I, 3])).InSeconds,
      GetCurrentAgeTests[I, 0]);
end;

procedure GetFreshnessLifetimes_;

  procedure Check(const S: RawByteString; Freshness, Staleness: LongInt);
  var Lifetimes: TFreshnessLifetimes;
  begin
    Lifetimes := WithCacheControl(S).GetFreshnessLifetimes(TTime.Now);
    EXPECT_EQ(Freshness, Lifetimes.Freshness.InSeconds, S);
    EXPECT_EQ(Staleness, Lifetimes.Staleness.InSeconds, S);
  end;

begin
  Check('max-age10, max-age=8a0, max-age= 500, max-age=900', 500, 0);
  Check('max-age=300, stale-while-revalidate=600', 300, 600);
  Check('max-age=400, must-revalidate, stale-while-revalidate=200', 400, 0);
  Check('no-store', 0, 0);
  Check('no-cache', 0, 0);
  Check('max-age=500, stale-while-revalidate=600, no-store', 0, 0);
end;

{ the parts of an inner list of a table }
function SplitParts(const S: RawByteString): TStringArray;
var I, Start: SizeInt;
begin
  Result := nil;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = #1) then
    begin
      System.Insert(Copy(S, Start, I - Start), Result, MaxInt);
      Start := I + 1;
    end;
end;

procedure Builder;
var
  I, J: LongInt;
  H: THeaders;
  Parts: TStringArray;
  Lines: TNameValues;
begin
  EXPECT_EQ('HTTP/1.0 200', THeaders.Build(HTTP_1_0, '200', nil).StatusLine);
  EXPECT_EQ('HTTP/1.1 200', THeaders.Build(HTTP_1_1, '200', nil).StatusLine);
  EXPECT_EQ('HTTP/2.0 200', THeaders.Build(HTTP_2_0, '200', nil).StatusLine);
  for I := 0 to High(BuilderStatusLineTests) do
  begin
    H := THeaders.Build(HTTP_1_1, BuilderStatusLineTests[I, 0], nil);
    EXPECT_EQ(BuilderStatusLineTests[I, 1], H.StatusLine);
    EXPECT_EQ(StrToInt(BuilderStatusLineTests[I, 2]), H.ResponseCode);
    EXPECT_EQ(BuilderStatusLineTests[I, 3], H.GetStatusText);
  end;
  for I := 0 to High(BuilderHeadersTests) do
  begin
    { names and values, one after the other }
    Parts := SplitParts(BuilderHeadersTests[I, 0]);
    Lines := nil;
    SetLength(Lines, Length(Parts) div 2);
    for J := 0 to High(Lines) do
    begin
      Lines[J].Name := Parts[2 * J];
      Lines[J].Value := Parts[2 * J + 1];
    end;
    EXPECT_EQ(BuilderHeadersTests[I, 1], ToSimpleString(THeaders.Build(HTTP_1_1, '200', Lines)));
  end;
end;

{ ---- http_chunked_decoder_unittest.cc ---- }

{ The pieces come one after the other. FailAt: in this one there must be an error. }
procedure Chunks(const Pieces: array of RawByteString; const Expected: RawByteString; Eof: Boolean = True;
  AfterEof: LongInt = 0; FailAt: LongInt = -1);
var
  Decoder: THttpChunkedDecoder;
  I: LongInt;
  N: SizeInt;
  Piece, Whole: RawByteString;
begin
  Decoder.Init;
  EXPECT_FALSE(Decoder.ReachedEof);
  Whole := '';
  for I := 0 to High(Pieces) do
  begin
    Piece := Pieces[I];
    UniqueString(Piece);
    N := Decoder.FilterBuf(PAnsiChar(Piece), Length(Piece));
    if N < 0 then
    begin
      EXPECT_EQ(ERR_INVALID_CHUNKED_ENCODING, N);
      EXPECT_EQ(FailAt, I, Pieces[0]);
      Exit;
    end;
    Whole := Whole + Copy(Piece, 1, N);
  end;
  EXPECT_EQ(FailAt, -1, Pieces[0]);
  EXPECT_EQ(Expected, Whole);
  EXPECT_EQ(Eof, Decoder.ReachedEof);
  EXPECT_EQ(AfterEof, Decoder.BytesAfterEof);
end;

procedure Fails(const Pieces: array of RawByteString; At: LongInt);
begin
  Chunks(Pieces, '', False, 0, At);
end;

procedure ChunkedDecoder;
begin
  Chunks(['B'#13#10'hello hello'#13#10'0'#13#10#13#10], 'hello hello');
  Chunks(['5'#13#10'hello'#13#10], 'hello', False);
  Chunks(['5'#13#10'hello'#13#10, '1'#13#10' '#13#10, '5'#13#10'world'#13#10, '0'#13#10#13#10], 'hello world');
  Chunks(['5', #13, #10, 'hello', #13, #10, '0', #13, #10, #13, #10], 'hello');
  Chunks(['5'#13, #10, 'hello'#13, #10, '0'#13, #10#13, #10], 'hello');
  Chunks(['5'#10'hello'#10, '1'#10' '#10, '5'#10'world'#10, '0'#10#10], 'hello world');
  Chunks(['5;x=0'#13#10'hello'#13#10, '0;y="2 "'#13#10#13#10], 'hello');
  Chunks(['5'#13#10'hello'#13#10, '0'#13#10, 'Foo: 1'#13#10, 'Bar: 2'#13#10, #13#10], 'hello');
  Chunks(['5'#13#10'hello'#13#10, '0'#13#10, 'Foo: 1'#13#10], 'hello', False);
  Chunks(['5      '#13#10'hello'#13#10, '0'#13#10#13#10], 'hello');
  Chunks(['5'#13#10'hello'#13#10'0'#13#10#13#10'extra bytes'], 'hello', True, 11);
  Chunks(['5', #13, #10, 'hello', #13, #10, '0', #13, #10, #13, #10'extra bytes'], 'hello', True, 11);
  Chunks(['5'#13#10'hello'#13#10'0'#13#10#13#10'extra', ' bytes'], 'hello', True, 11);
end;

procedure ChunkedDecoderInvalid;
const
  kSizes: array[0..11] of RawByteString = ('48469410265455838241', '0x5', '5'#9, '5'#12, '5'#11, '5H', ' 5', '', '-5',
    '+5', '8000000000000000', '10000000000000000');
var S: RawByteString;
begin
  for S in kSizes do Fails([S + #13#10'hello'#13#10, '0'#13#10#13#10], 0);
  Fails(['8'#13#10'12345678'#13#10'-5'#13#10'hello'#13#10], 0);
  Fails(['5'#13#10'hello', '1'#13#10' '#13#10, '0'#13#10#13#10], 1);
  Fails(['5'#13#10'hello'#13#10, #13#10#13#10#13#10#13#10, '0'#13#10#13#10], 1);
  Fails([StringOfChar(AnsiChar('0'), 16384), '5'], 1);
  Fails(['5;', StringOfChar(AnsiChar('0'), 16384)], 1);
  Fails([StringOfChar(AnsiChar('A'), 16383), 'BC'#10], 1);
end;

procedure ReallyBigChunks;
const kPiece = $10000;
var
  Decoder: THttpChunkedDecoder;
  Data, S: RawByteString;
  I: LongInt;
  Size, Written: Int64;
begin
  SetLength(Data, kPiece);
  for I := 0 to kPiece - 1 do Data[I + 1] := AnsiChar(I and $FF);
  Size := $C0000000;
  while Size <= $100000000 do
  begin
    Decoder.Init;
    S := IntToHex(Size, 9) + #13#10;
    EXPECT_EQ(0, Decoder.FilterBuf(PAnsiChar(S), Length(S)));
    Written := 0;
    while Written < Size do
    begin
      if Decoder.FilterBuf(PAnsiChar(Data), kPiece) <> kPiece then EXPECT_TRUE(False, 'too few');
      Inc(Written, kPiece);
    end;
    EXPECT_FALSE(Decoder.ReachedEof);
    S := #13#10'0'#13#10#13#10;
    UniqueString(S);
    EXPECT_EQ(0, Decoder.FilterBuf(PAnsiChar(S), Length(S)));
    EXPECT_TRUE(Decoder.ReachedEof);
    Inc(Size, $40000000);
  end;
  for I := 0 to kPiece - 1 do
    if Data[I + 1] <> AnsiChar(I and $FF) then EXPECT_TRUE(False, 'changed');
end;

{ --- hosts that want TLS --- }

{ BogusHeaders of http_security_headers_unittest.cc }
procedure BogusHeaders;
const
  kBad: array[0..40] of RawByteString = (
    '    ', 'abc', '  abc', '  abc   ', 'max-age', '  max-age', '  max-age  ', 'max-age=', '   max-age=',
    '   max-age  =', '   max-age=   ', '   max-age  =     ', '   max-age  =     xy', '   max-age  =     3488a923',
    'max-age=3488a923  ', 'max-ag=3488923', 'max-aged=3488923', 'max-age==3488923', 'amax-age=3488923',
    'max-age=-3488923', 'max-age=+3488923', 'max-age=13####', 'max-age=9223372036854775807#####',
    'max-age=18446744073709551615####', 'max-age=999999999999999999999999$.&#!', 'max-age=3488923     e',
    'max-age=3488923     includesubdomain', 'max-age=3488923includesubdomains', 'max-age=3488923=includesubdomains',
    'max-age=3488923 includesubdomainx', 'max-age=3488923 includesubdomain=',
    'max-age=3488923 includesubdomain=true', 'max-age=3488923 includesubdomainsx',
    'max-age=3488923 includesubdomains x', 'max-age=34889.23 includesubdomains', 'max-age=34889 includesubdomains',
    ';;;; ;;;', ';;;; includeSubDomains;;;', '   includeSubDomains;  ', ';', 'max-age; ;');
var
  Text: RawByteString;
  MaxAge: TTimeDelta;
  IncludeSubdomains: Boolean;
begin
  EXPECT_FALSE(ParseHSTSHeader('', MaxAge, IncludeSubdomains));
  for Text in kBad do
    if ParseHSTSHeader(Text, MaxAge, IncludeSubdomains) then
      EXPECT_EQ('', Text);
end;

{ ValidSTSHeaders }
procedure ValidSTSHeaders;
const
  kGood: array[0..10] of record
    Text: RawByteString;
    MaxAge: Int64;
    IncludeSubdomains: Boolean;
  end = (
    (Text: 'max-age=243'; MaxAge: 243; IncludeSubdomains: False),
    (Text: '  Max-agE    = 567'; MaxAge: 567; IncludeSubdomains: False),
    (Text: 'incLudesUbdOmains; max-age=123'; MaxAge: 123; IncludeSubdomains: True),
    (Text: '   incLudesUbdOmains; max-age=123; pumpkin=kitten'; MaxAge: 123; IncludeSubdomains: True),
    (Text: '   pumpkin; incLudesUbdOmains; max-age=123  '; MaxAge: 123; IncludeSubdomains: True),
    (Text: 'animal="squirrel; distinguished"; incLudesUbdOmains; max-age=123'; MaxAge: 123; IncludeSubdomains: True),
    (Text: 'max-age=39408299  ;incLudesUbdOmains'; MaxAge: 39408299; IncludeSubdomains: True),
    (Text: 'max-age=394082038  ; incLudesUbdOmains;'; MaxAge: 315360000; IncludeSubdomains: True),
    (Text: ';; max-age=394082038  ;'; MaxAge: 315360000; IncludeSubdomains: False),
    (Text: 'incLudesUbdOmains   ; max-age=394082038 ;;'; MaxAge: 315360000; IncludeSubdomains: True),
    (Text: '  max-age=999999999999999999999999999999999999999999999  ;  incLudesUbdOmains   '; MaxAge: 315360000; IncludeSubdomains: True));
var
  I: LongInt;
  MaxAge: TTimeDelta;
  IncludeSubdomains: Boolean;
begin
  for I := 0 to High(kGood) do
  begin
    EXPECT_TRUE(ParseHSTSHeader(kGood[I].Text, MaxAge, IncludeSubdomains));
    EXPECT_EQ(kGood[I].MaxAge, MaxAge.InSeconds);
    EXPECT_TRUE(kGood[I].IncludeSubdomains = IncludeSubdomains);
  end;
end;

{ DomainNameOddities, SubdomainMatches, AddHSTSHeader_... of transport_security_state_unittest.cc }
procedure Upgrades;
var
  State: TTransportSecurityState;
begin
  State := TTransportSecurityState.Create;
  EXPECT_FALSE(State.ShouldUpgradeToSSL('example.com'));
  EXPECT_TRUE(State.AddHSTSHeader('example.com', 'max-age=1000; includeSubDomains'));
  EXPECT_TRUE(State.ShouldUpgradeToSSL('example.com'));
  EXPECT_TRUE(State.ShouldUpgradeToSSL('example.com.'));
  EXPECT_TRUE(State.ShouldUpgradeToSSL('foo.bar.example.com'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('notexample.com'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('com'));
  { a name below it says something else, and only for itself }
  EXPECT_TRUE(State.AddHSTSHeader('www.other.com', 'max-age=1000'));
  EXPECT_TRUE(State.ShouldUpgradeToSSL('www.other.com'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('a.www.other.com'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('other.com'));
  { it wants it no longer }
  EXPECT_TRUE(State.AddHSTSHeader('example.com', 'max-age=0'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('example.com'));
  EXPECT_FALSE(State.ShouldUpgradeToSSL('foo.example.com'));
  { an address of numbers has no names below it, and cannot ask for this }
  State.AddHSTSHeader('192.0.2.1', 'max-age=1000');
  EXPECT_FALSE(State.ShouldUpgradeToSSL('192.0.2.1'));
  State.Free;
end;

procedure RegisterTests;
begin
  TEST('HttpUtilTest', 'IsSafeHeader', @IsSafeHeader_);
  TEST('HttpUtilTest', 'HeadersIterator', @HeadersIterator);
  TEST('HttpUtilTest', 'HeadersIterator_Malformed', @HeadersIterator_Malformed);
  TEST('HttpUtilTest', 'ValuesIterator', @ValuesIterator);
  TEST('HttpUtilTest', 'Unquote', @Unquote_);
  TEST('HttpUtilTest', 'StrictUnquote', @StrictUnquote_);
  TEST('HttpUtilTest', 'Quote', @Quote_);
  TEST('HttpUtilTest', 'LocateEnd', @LocateEnd);
  TEST('HttpUtilTest', 'AssembleRawHeaders', @AssembleRawHeaders_);
  TEST('HttpUtilTest', 'RequestUrlSanitize', @RequestUrlSanitize);
  TEST('HttpUtilTest', 'GenerateAcceptLanguageHeader', @GenerateAcceptLanguageHeader_);
  TEST('HttpUtilTest', 'ParseContentType', @ParseContentType_);
  TEST('HttpUtilTest', 'ParseContentResetCharset', @ParseContentResetCharset);
  TEST('HttpUtilTest', 'ParseContentRangeHeader', @ParseContentRangeHeader);
  TEST('HttpUtilTest', 'ParseRetryAfterHeader', @ParseRetryAfterHeader_);
  TEST('HttpUtilTest', 'TimeFormatHTTP', @TimeFormatHTTP_);
  TEST('HttpUtilTest', 'NameValuePairsIterator', @NameValuePairsIterator);
  TEST('HttpUtilTest', 'NameValuePairsIteratorOptionalValues', @NameValuePairsIteratorOptionalValues);
  TEST('HttpUtilTest', 'NameValuePairsIteratorIllegalInputs', @NameValuePairsIteratorIllegalInputs);
  TEST('HttpUtilTest', 'NameValuePairsIteratorSeparatorsAndQuotes', @NameValuePairsIteratorSeparatorsAndQuotes);
  TEST('HttpUtilTest', 'HasValidators', @HasValidators_);
  TEST('HttpUtilTest', 'IsValidHeaderValue', @IsValidHeaderValue_);
  TEST('HttpUtilTest', 'IsToken', @IsToken_);
  TEST('HttpUtilTest', 'LWS', @LWS);
  TEST('HttpUtilTest', 'ParseContentEncoding', @ParseContentEncoding_);
  TEST('HttpUtilTest', 'ExpandLanguageList', @ExpandLanguageList_);
  TEST('HttpResponseHeadersTest', 'TestCommon', @TestCommon);
  TEST('HttpResponseHeadersTest', 'EnumerateHeader', @EnumerateHeader_);
  TEST('HttpResponseHeadersTest', 'DefaultDateToGMT', @DefaultDateToGMT);
  TEST('HttpResponseHeadersTest', 'GetAgeValue', @GetAgeValue_);
  TEST('HttpResponseHeadersTest', 'GetMimeType', @GetMimeType);
  TEST('HttpResponseHeadersTest', 'RequiresValidation', @RequiresValidation_);
  TEST('HttpResponseHeadersTest', 'Update', @Update_);
  TEST('HttpResponseHeadersTest', 'EnumerateHeaderLines', @EnumerateHeaderLines);
  TEST('HttpResponseHeadersTest', 'IsRedirect', @IsRedirect_);
  TEST('HttpResponseHeadersTest', 'Numbers', @Numbers);
  TEST('HttpResponseHeadersTest', 'ContentRange', @ContentRange);
  TEST('HttpResponseHeadersTest', 'YesOrNo', @YesOrNo);
  TEST('HttpResponseHeadersTest', 'GetNormalizedHeader', @GetNormalizedHeader_);
  TEST('HttpResponseHeadersTest', 'AddSetRemove', @AddSetRemove);
  TEST('HttpResponseHeadersTest', 'MaxAge', @MaxAge);
  TEST('HttpResponseHeadersTest', 'StaleWhileRevalidate', @StaleWhileRevalidate);
  TEST('HttpResponseHeadersTest', 'GetCurrentAge', @GetCurrentAge_);
  TEST('HttpResponseHeadersTest', 'GetFreshnessLifetimes', @GetFreshnessLifetimes_);
  TEST('HttpResponseHeadersTest', 'Builder', @Builder);
  TEST('HttpChunkedDecoderTest', 'ChunkedDecoder', @ChunkedDecoder);
  TEST('HttpChunkedDecoderTest', 'ChunkedDecoderInvalid', @ChunkedDecoderInvalid);
  TEST('HttpChunkedDecoderTest', 'ReallyBigChunks', @ReallyBigChunks);
  TEST('HttpSecurityHeadersTest', 'BogusHeaders', @BogusHeaders);
  TEST('HttpSecurityHeadersTest', 'ValidSTSHeaders', @ValidSTSHeaders);
  TEST('TransportSecurityStateTest', 'Upgrades', @Upgrades);
end;

end.
