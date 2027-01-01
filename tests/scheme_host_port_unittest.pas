{ scheme_host_port_unittest - ported from url/scheme_host_port_unittest.cc,
  Chromium 150.0.7871.323. The names are the original's. Copyright 2015 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit scheme_host_port_unittest;

{$mode delphi}{$H+}

interface

uses url.gurl;

procedure RegisterTests;
{ for origin_unittest too }
procedure ExpectParsedUrlsEqual(const A, B: TGURL);

implementation

uses
  base.strings.string_view, url.url_parse, url.url_canon, url.url_util, url.scheme_host_port, blaise.testing;

{ a scheme, a host and a port, which say together who a page belongs to }
type
  TTupleCase = record
    Scheme, Host: PAnsiChar;
    Port: Word;
  end;
  { with lengths, for there are #0s in them }
  TNullCase = record
    Scheme, Host: RawByteString;
    Port: Word;
  end;
  { an address, and what should be found in it }
  TUrlCase = record
    Url, Scheme, Host: PAnsiChar;
    Port: Word;
  end;
  TPair = record
    Url, Expected: PAnsiChar;
  end;

{ right ones }
const
  kExplicitCases: array[0..6] of TTupleCase = (
    (Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Scheme: 'http'; Host: 'example.com'; Port: 0),
    (Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Scheme: 'file'; Host: ''; Port: 0),
    (Scheme: 'file'; Host: 'example.com'; Port: 0));
  { wrong ones: no scheme, no host where one is needed, or characters that may
    not be there }
  kInvalidCases: array[0..17] of TTupleCase = (
    (Scheme: ''; Host: ''; Port: 0),
    (Scheme: 'data'; Host: ''; Port: 0),
    (Scheme: 'blob'; Host: ''; Port: 0),
    (Scheme: 'filesystem'; Host: ''; Port: 0),
    (Scheme: 'http'; Host: ''; Port: 80),
    (Scheme: 'data'; Host: 'example.com'; Port: 80),
    (Scheme: 'git'; Host: ''; Port: 0),
    (Scheme: 'git'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: #$E2#$98#$83'.net'; Port: 80),
    (Scheme: 'http'#10'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#13'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#10; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#13; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#10'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#13'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#10; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#13; Port: 80),
    (Scheme: 'file'; Host: ''; Port: 80));
  { with a character 0, at which other languages would stop reading }
  kNullCases: array[0..5] of TNullCase = (
    (Scheme: 'http'#0'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#0; Host: 'example.com'; Port: 80),
    (Scheme: #0'http'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#0'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#0; Port: 80),
    (Scheme: 'http'; Host: #0'example.com'; Port: 80));
  { addresses in full }
  kUrlCases: array[0..12] of TUrlCase = (
    (Url: 'http://192.168.9.1/'; Scheme: 'http'; Host: '192.168.9.1'; Port: 80),
    (Url: 'http://[2001:db8::1]/'; Scheme: 'http'; Host: '[2001:db8::1]'; Port: 80),
    (Url: 'http://'#$E2#$98#$83'.net/'; Scheme: 'http'; Host: 'xn--n3h.net'; Port: 80),
    (Url: 'http://example.com/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Url: 'http://example.com:123/'; Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Url: 'https://example.com/'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Url: 'https://example.com:123/'; Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Url: 'file:///etc/passwd'; Scheme: 'file'; Host: ''; Port: 0),
    (Url: 'file://example.com/etc/passwd'; Scheme: 'file'; Host: 'example.com'; Port: 0),
    (Url: 'http://u:p@example.com/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Url: 'http://u:p@example.com/path'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Url: 'http://u:p@example.com/path?123'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Url: 'http://u:p@example.com/path?123#hash'; Scheme: 'http'; Host: 'example.com'; Port: 80));
  { how they are written; the usual port is left out }
  kSerializationCases: array[0..9] of TPair = (
    (Url: 'http://192.168.9.1/'; Expected: 'http://192.168.9.1'),
    (Url: 'http://[2001:db8::1]/'; Expected: 'http://[2001:db8::1]'),
    (Url: 'http://'#$E2#$98#$83'.net/'; Expected: 'http://xn--n3h.net'),
    (Url: 'http://example.com/'; Expected: 'http://example.com'),
    (Url: 'http://example.com:123/'; Expected: 'http://example.com:123'),
    (Url: 'https://example.com/'; Expected: 'https://example.com'),
    (Url: 'https://example.com:123/'; Expected: 'https://example.com:123'),
    (Url: 'file:///etc/passwd'; Expected: 'file://'),
    (Url: 'file://example.com/etc/passwd'; Expected: 'file://example.com'),
    (Url: 'https://example.com:0/'; Expected: 'https://example.com:0'));
  { in the order in which they are to be sorted }
  kTuples: array[0..7] of TTupleCase = (
    (Scheme: 'http'; Host: 'a'; Port: 80),
    (Scheme: 'http'; Host: 'b'; Port: 80),
    (Scheme: 'https'; Host: 'a'; Port: 80),
    (Scheme: 'https'; Host: 'b'; Port: 80),
    (Scheme: 'http'; Host: 'a'; Port: 81),
    (Scheme: 'http'; Host: 'b'; Port: 81),
    (Scheme: 'https'; Host: 'a'; Port: 81),
    (Scheme: 'https'; Host: 'b'; Port: 81));

{ the same text, with the same parts at the same places }
procedure ExpectParsedUrlsEqual(const A, B: TGURL);
var P, Q: TParsed;
begin
  EXPECT_EQ(A.PossiblyInvalidSpec, B.PossiblyInvalidSpec);
  P := A.ParsedForPossiblyInvalidSpec;
  Q := B.ParsedForPossiblyInvalidSpec;
  EXPECT_TRUE(P.Scheme = Q.Scheme);
  EXPECT_TRUE(P.Username = Q.Username);
  EXPECT_TRUE(P.Password = Q.Password);
  EXPECT_TRUE(P.Host = Q.Host);
  EXPECT_TRUE(P.Port = Q.Port);
  EXPECT_TRUE(P.Path = Q.Path);
  EXPECT_TRUE(P.Query = Q.Query);
  EXPECT_TRUE(P.Ref = Q.Ref);
end;

{ all of it must be empty }
procedure ExpectInvalid(const Tuple: TSchemeHostPort; const What: RawByteString);
begin
  EXPECT_EQ(SV(''), Tuple.Scheme, What);
  EXPECT_EQ(SV(''), Tuple.Host, What);
  EXPECT_EQ(0, Tuple.Port, What);
  EXPECT_FALSE(Tuple.IsValid, What);
  EXPECT_TRUE(Tuple = Tuple);
  ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);
end;

{ all of it must be right, and give the same address again }
procedure ExpectTuple(Scheme, Host: PAnsiChar; Port: Word; const Tuple: TSchemeHostPort);
begin
  EXPECT_EQ(Z(Scheme), Tuple.Scheme);
  EXPECT_EQ(Z(Host), Tuple.Host);
  EXPECT_EQ(Port, Tuple.Port);
  EXPECT_TRUE(Tuple.IsValid);
  EXPECT_TRUE(Tuple = Tuple);
  ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);
end;

procedure TestInvalid;
const
  kUrls: array[0..16] of PAnsiChar = (
    { schemes that have no tuples: about:, data:, javascript: }
    'about:blank', 'about:blank#ref', 'about:blank?query=123', 'about:srcdoc', 'about:srcdoc#ref',
    'about:srcdoc?query=123', 'data:text/html,Hello!', 'javascript:alert(1)',
    { ones that nobody knows }
    'git:/', 'git://', 'git:///', 'git://host/', 'git://host/path',
    { a port where there is none, and no address at all }
    'file://example.com:443/etc/passwd', '#!^%!$!&*',
    { an origin would look inside of these }
    'blob:https://example.com/uuid-goes-here', 'filesystem:https://example.com/temporary/yay.png');
var
  C: PAnsiChar;
  Invalid, Tuple: TSchemeHostPort;
begin
  Invalid := Default(TSchemeHostPort);
  ExpectInvalid(Invalid, 'as it begins');
  for C in kUrls do
  begin
    { an address becomes a tuple, or not }
    Tuple := TSchemeHostPort.Create(GURL(Z(C)));
    ExpectInvalid(Tuple, C);
    EXPECT_TRUE(Tuple = Invalid);
    EXPECT_TRUE(Invalid = Tuple);
  end;
end;

{ made from its parts }
procedure TestExplicitConstruction;
var C: TTupleCase;
begin
  for C in kExplicitCases do ExpectTuple(C.Scheme, C.Host, C.Port, TSchemeHostPort.Create(C.Scheme, C.Host, C.Port));
end;

procedure TestInvalidConstruction;
var C: TTupleCase;
begin
  for C in kInvalidCases do ExpectInvalid(TSchemeHostPort.Create(C.Scheme, C.Host, C.Port), C.Scheme + '://' + C.Host);
end;

{ a character 0 must not cut off what is behind it }
procedure TestInvalidConstructionWithEmbeddedNulls;
var C: TNullCase;
begin
  for C in kNullCases do ExpectInvalid(TSchemeHostPort.Create(C.Scheme, C.Host, C.Port), C.Scheme + '://' + C.Host);
end;

{ from an address, which brings its parts into their usual form }
procedure TestGURLConstruction;
var C: TUrlCase;
begin
  for C in kUrlCases do
  begin
    EXPECT_TRUE(GURL(Z(C.Url)).IsValid, C.Url);
    ExpectTuple(C.Scheme, C.Host, C.Port, TSchemeHostPort.Create(GURL(Z(C.Url))));
  end;
end;

{ as text again }
procedure TestSerialization;
var
  C: TPair;
  Tuple: TSchemeHostPort;
begin
  for C in kSerializationCases do
  begin
    Tuple := TSchemeHostPort.Create(GURL(Z(C.Url)));
    EXPECT_EQ(Z(C.Expected), Tuple.Serialize);
    ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);
  end;
end;

procedure TestComparison;
var
  I, J: LongInt;
  Current, ToCompare: TSchemeHostPort;
begin
  { these are in order }
  for I := 0 to High(kTuples) do
  begin
    Current := TSchemeHostPort.Create(kTuples[I].Scheme, kTuples[I].Host, kTuples[I].Port);
    for J := I to High(kTuples) do
    begin
      ToCompare := TSchemeHostPort.Create(kTuples[J].Scheme, kTuples[J].Host, kTuples[J].Port);
      { before all that come later, and not before itself }
      EXPECT_EQ(I < J, Current < ToCompare);
      EXPECT_EQ(J < I, ToCompare < Current);
    end;
  end;
end;

{ Some schemes may have an empty host, and some may not }
procedure TestEmptyHostGurlConversion;
var
  Registry: TScopedSchemeRegistryForTests;
  Tuple: TSchemeHostPort;
begin
  Registry := TScopedSchemeRegistryForTests.Create;
  AddStandardScheme('chrome', TSchemeType.SCHEME_WITH_HOST);
  AddLocalScheme('local-nonstandard');

  EXPECT_FALSE(GURL('chrome:').IsValid);
  EXPECT_FALSE(GURL('chrome://').IsValid);
  Tuple := TSchemeHostPort.Create('chrome', '', 0);
  EXPECT_FALSE(Tuple.IsValid);
  EXPECT_FALSE(Tuple.GetURL.IsValid);
  ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);

  { files need no host }
  Tuple := TSchemeHostPort.Create('file', '', 0);
  EXPECT_TRUE(Tuple.IsValid);
  ExpectParsedUrlsEqual(GURL('file:///'), Tuple.GetURL);
  ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);

  { nor does a scheme of a program of this computer }
  Tuple := TSchemeHostPort.Create('local-nonstandard', '', 0);
  EXPECT_TRUE(Tuple.IsValid);
  ExpectParsedUrlsEqual(GURL(Tuple.Serialize), Tuple.GetURL);
  Registry.Free;
end;

procedure RegisterTests;
begin
  TEST('SchemeHostPortTest', 'Invalid', @TestInvalid);
  TEST('SchemeHostPortTest', 'ExplicitConstruction', @TestExplicitConstruction);
  TEST('SchemeHostPortTest', 'InvalidConstruction', @TestInvalidConstruction);
  TEST('SchemeHostPortTest', 'InvalidConstructionWithEmbeddedNulls', @TestInvalidConstructionWithEmbeddedNulls);
  TEST('SchemeHostPortTest', 'GURLConstruction', @TestGURLConstruction);
  TEST('SchemeHostPortTest', 'Serialization', @TestSerialization);
  TEST('SchemeHostPortTest', 'Comparison', @TestComparison);
  TEST('SchemeHostPortTest', 'EmptyHostGurlConversion', @TestEmptyHostGurlConversion);
end;

end.
