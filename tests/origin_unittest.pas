{ origin_unittest - ported from url/origin_unittest.cc and
  origin_abstract_tests.h, Chromium 150.0.7871.323. The names are the
  original's. Copyright 2015 The Chromium Authors; Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  Different here: a copy does not draw the nonce, see url.origin. So
  OpaqueOriginComparison expects it to be undrawn until two are put in order.
  Left out: DebugAlias, whose macro keeps an origin readable in what a crash
  leaves behind. }
unit origin_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  base.strings.string_view, base.strings.string_util, base.unguessable_token, url.url_canon, url.url_util, url.gurl,
  url.origin, url.scheme_host_port, scheme_host_port_unittest, blaise.testing;

{ an address, and the three parts of the origin that must come out }
type
  TTupleCase = record
    Input, Scheme, Host: PAnsiChar;
    Port: Word;
  end;
  { how the origin is written for pages, and how for people who look for
    mistakes }
  TSerializationCase = record
    Url, Expected, Log: PAnsiChar;
  end;
  { there are #0s in some }
  TPartsCase = record
    Scheme, Host: RawByteString;
    Port: Word;
  end;
  { is the host of the address in this domain? }
  TDomainCase = record
    Url, Domain: PAnsiChar;
    Expected: Boolean;
  end;
  { the kinds of origins from which addresses are opened }
  TDerivedOrigin = (kRegular, kOpaquePrecursor, kOpaqueUnique, kFile, kFileOpaquePrecursor, kFileHost, kFileHostOpaquePrecursor,
    kNewStandard, kNewStandardOpaquePrecursor, kNonStandardScheme, kNonStandardOpaquePrecursor, kNoAccess,
    kNoAccessOpaquePrecursor, kLocalNonStandard, kLocalNonStandardOpaquePrecursor);
  { may a page with this origin have opened something with this address? }
  TDerivedCase = record
    Url: PAnsiChar;
    Origin: TDerivedOrigin;
    Expected: Boolean;
  end;

const
  { an opaque origin is the same as no other one, and these addresses have
    such }
  kOpaqueFromValid: array[0..10] of PAnsiChar = (
    'data:text/html,Hello!', 'javascript:alert(1)', 'about:blank', 'blob:null/foo', 'blob:data:foo',
    'blob:about://blank/', 'blob:about:blank/', 'blob:blob:http://www.example.com/guid-goes-here',
    'blob:filesystem:ws:b/.', 'blob:filesystem:ftp://a/b', 'blob:blob:file://localhost/foo/bar');
  { not valid at all }
  kOpaqueFromInvalid: array[0..21] of PAnsiChar = (
    'file://example.com:443/etc/passwd', 'http', 'http:', 'http:/', 'http://', 'http://:', 'http://:1',
    'http::///invalid.example.com/', 'http://example.com:65536/', 'http://example.com:-1/',
    'http://example.com:18446744073709551616/', 'http://example.com:18446744073709551616999/',
    'filesystem:http://example.com/', 'filesystem:local:baz./type/', 'filesystem:local://hostname/type/',
    'filesystem:unknown-scheme://hostname/type/', 'filesystem:filesystem:http://example.org:88/foo/bar', 'http://[]/',
    'http://[2001:0db8:0000:0000:0000:0000:0000:0000:0001]/', 'unknown-scheme', 'local-std-with-host:',
    'noaccess-std-with-host:');
  { scheme, host and port, with the usual port if none is there }
  kTupleOrigins: array[0..40] of TTupleCase = (
    (Input: 'file:///etc/passwd'; Scheme: 'file'; Host: ''; Port: 0),
    (Input: 'file://example.com/etc/passwd'; Scheme: 'file'; Host: 'example.com'; Port: 0),
    (Input: 'file:///'; Scheme: 'file'; Host: ''; Port: 0),
    (Input: 'file://hostname/C:/dir/file.txt'; Scheme: 'file'; Host: 'hostname'; Port: 0),
    (Input: 'http://example.com/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'http://example.com:80/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'http://example.com:123/'; Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Input: 'http://example.com:0/'; Scheme: 'http'; Host: 'example.com'; Port: 0),
    (Input: 'http://example.com:65535/'; Scheme: 'http'; Host: 'example.com'; Port: 65535),
    (Input: 'https://example.com/'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Input: 'https://example.com:443/'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Input: 'https://example.com:123/'; Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Input: 'https://example.com:0/'; Scheme: 'https'; Host: 'example.com'; Port: 0),
    (Input: 'https://example.com:65535/'; Scheme: 'https'; Host: 'example.com'; Port: 65535),
    (Input: 'http://user:pass@example.com/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'http://example.com:123/?query'; Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Input: 'https://example.com/#1234'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Input: 'https://u:p@example.com:123/?query#1234'; Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Input: 'http://example/'; Scheme: 'http'; Host: 'example'; Port: 80),
    { the origin of what is in it counts }
    (Input: 'blob:http://example.com/guid-goes-here'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'blob:http://example.com:123/guid-goes-here'; Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Input: 'blob:https://example.com/guid-goes-here'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Input: 'blob:http://u:p@example.com/guid-goes-here'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'filesystem:http://example.com/type/'; Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Input: 'filesystem:http://example.com:123/type/'; Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Input: 'filesystem:https://example.com/type/'; Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Input: 'filesystem:https://example.com:123/type/'; Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Input: 'filesystem:local-std-with-host:baz./type/'; Scheme: 'local-std-with-host'; Host: 'baz.'; Port: 0),
    { numbers, in whatever way they are written }
    (Input: 'http://192.168.9.1/'; Scheme: 'http'; Host: '192.168.9.1'; Port: 80),
    (Input: 'http://[2001:db8::1]/'; Scheme: 'http'; Host: '[2001:db8::1]'; Port: 80),
    (Input: 'http://[2001:0db8:0000:0000:0000:0000:0000:0001]/'; Scheme: 'http'; Host: '[2001:db8::1]'; Port: 80),
    (Input: 'http://1/'; Scheme: 'http'; Host: '0.0.0.1'; Port: 80),
    (Input: 'http://1:1/'; Scheme: 'http'; Host: '0.0.0.1'; Port: 1),
    (Input: 'http://3232237825/'; Scheme: 'http'; Host: '192.168.9.1'; Port: 80),
    { letters that are not English }
    (Input: 'http://'#$E2#$98#$83'.net/'; Scheme: 'http'; Host: 'xn--n3h.net'; Port: 80),
    (Input: 'blob:http://'#$E2#$98#$83'.net/'; Scheme: 'http'; Host: 'xn--n3h.net'; Port: 80),
    (Input: 'local-std-with-host:'#$E2#$86#$91#$E2#$86#$91#$E2#$86#$93#$E2#$86#$93#$E2#$86#$90#$E2#$86#$92#$E2#$86#$90#$E2#$86#$92'ba.'#$E2#$86#$91#$E2#$86#$91#$E2#$86#$93#$E2#$86#$93#$E2#$86#$90#$E2#$86#$92#$E2#$86#$90#$E2#$86#$92'ba.0.bg'; Scheme: 'local-std-with-host'; Host: 'xn--ba-rzuadaibfa.xn--ba-rzuadaibfa.0.bg'; Port: 0),
    (Input: 'ftp://example.com/'; Scheme: 'ftp'; Host: 'example.com'; Port: 21),
    (Input: 'ws://example.com/'; Scheme: 'ws'; Host: 'example.com'; Port: 80),
    (Input: 'wss://example.com/'; Scheme: 'wss'; Host: 'example.com'; Port: 443),
    (Input: 'wss://user:pass@example.com/'; Scheme: 'wss'; Host: 'example.com'; Port: 443));
  { schemes that only the test has added, by their names }
  kCustomOpaque: array[0..10] of PAnsiChar = (
    'unknown-scheme:foo', 'unknown-scheme://bar', 'loca:foo', 'ocal:foo', 'local-suffix:foo', 'prefix-local:foo',
    'noaccess-std-with-host:foo', 'noaccess-std-with-host://bar', 'noaccess://host', 'local-noaccess://host',
    'local-noaccess-std-with-host://host');
  kCustomTuple: array[0..11] of TTupleCase = (
    (Input: 'local-std-with-host:20'; Scheme: 'local-std-with-host'; Host: '0.0.0.20'; Port: 0),
    (Input: 'local-std-with-host:20.'; Scheme: 'local-std-with-host'; Host: '0.0.0.20'; Port: 0),
    (Input: 'local-std-with-host:foo'; Scheme: 'local-std-with-host'; Host: 'foo'; Port: 0),
    (Input: 'local-std-with-host://bar:20'; Scheme: 'local-std-with-host'; Host: 'bar'; Port: 0),
    (Input: 'local-std-with-host:baz.'; Scheme: 'local-std-with-host'; Host: 'baz.'; Port: 0),
    (Input: 'local-std-with-host:baz..'; Scheme: 'local-std-with-host'; Host: 'baz..'; Port: 0),
    (Input: 'local-std-with-host:baz..bar'; Scheme: 'local-std-with-host'; Host: 'baz..bar'; Port: 0),
    (Input: 'local-std-with-host:baz...'; Scheme: 'local-std-with-host'; Host: 'baz...'; Port: 0),
    (Input: 'local:'; Scheme: 'local'; Host: ''; Port: 0),
    (Input: 'local:foo'; Scheme: 'local'; Host: ''; Port: 0),
    (Input: 'std-with-host://host'; Scheme: 'std-with-host'; Host: 'host'; Port: 0),
    (Input: 'local-std-with-host://host'; Scheme: 'local-std-with-host'; Host: 'host'; Port: 0));
  kNonSpecialTuple: array[0..1] of TTupleCase = (
    (Input: 'local://bar'; Scheme: 'local'; Host: 'bar'; Port: 0),
    (Input: 'also-local://bar'; Scheme: 'also-local'; Host: 'bar'; Port: 0));
  { as pages see it, and with all that is inside }
  kSerialization: array[0..17] of TSerializationCase = (
    (Url: 'http://192.168.9.1/'; Expected: 'http://192.168.9.1'; Log: 'http://192.168.9.1'),
    (Url: 'http://[2001:db8::1]/'; Expected: 'http://[2001:db8::1]'; Log: 'http://[2001:db8::1]'),
    (Url: 'http://'#$E2#$98#$83'.net/'; Expected: 'http://xn--n3h.net'; Log: 'http://xn--n3h.net'),
    (Url: 'http://example.com/'; Expected: 'http://example.com'; Log: 'http://example.com'),
    (Url: 'http://example.com:123/'; Expected: 'http://example.com:123'; Log: 'http://example.com:123'),
    (Url: 'https://example.com/'; Expected: 'https://example.com'; Log: 'https://example.com'),
    (Url: 'https://example.com:123/'; Expected: 'https://example.com:123'; Log: 'https://example.com:123'),
    (Url: 'file:///etc/passwd'; Expected: 'file://'; Log: 'file:// [internally: file://]'),
    (Url: 'file://example.com/etc/passwd'; Expected: 'file://'; Log: 'file:// [internally: file://example.com]'),
    (Url: 'data:,'; Expected: 'null'; Log: 'null [internally: (nonce TBD) anonymous]'),
    (Url: 'git:'; Expected: 'null'; Log: 'null [internally: (nonce TBD) anonymous]'),
    (Url: 'git:/'; Expected: 'null'; Log: 'null [internally: (nonce TBD) anonymous]'),
    (Url: 'git://host/path'; Expected: 'null'; Log: 'null [internally: (nonce TBD) anonymous]'),
    (Url: 'local-and-standard://host/path'; Expected: 'local-and-standard://host'; Log: 'local-and-standard://host'),
    (Url: 'local-and-standard://host:123/path'; Expected: 'local-and-standard://host'; Log: 'local-and-standard://host'),
    (Url: 'standard-but-noaccess://host/path'; Expected: 'null'; Log: 'null [internally: (nonce TBD) anonymous]'),
    (Url: 'local-but-nonstandard://host/path'; Expected: 'local-but-nonstandard://host'; Log: 'local-but-nonstandard://host'),
    (Url: 'local-but-nonstandard://host:123/path'; Expected: 'local-but-nonstandard://host'; Log: 'local-but-nonstandard://host'));
  { as an old program wants it }
  kSerializationWebView: array[0..1] of TSerializationCase = (
    (Url: 'nonstandard://host/path'; Expected: 'nonstandard://'; Log: 'nonstandard://'),
    (Url: 'nonstandard://host:123/path'; Expected: 'nonstandard://'; Log: 'nonstandard://'));
  { parts that are put together without being looked at again }
  kFromTuple: array[0..2] of TPartsCase = (
    (Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Scheme: 'https'; Host: 'example.com'; Port: 443));
  kUnsafely: array[0..6] of TPartsCase = (
    (Scheme: 'http'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'; Port: 123),
    (Scheme: 'https'; Host: 'example.com'; Port: 443),
    (Scheme: 'https'; Host: 'example.com'; Port: 123),
    (Scheme: 'http'; Host: 'example.com'; Port: 0),
    (Scheme: 'file'; Host: ''; Port: 0),
    (Scheme: 'file'; Host: 'example.com'; Port: 0));
  { parts that no address could have }
  kUnsafelyInvalid: array[0..18] of TPartsCase = (
    (Scheme: ''; Host: ''; Port: 33),
    (Scheme: 'data'; Host: ''; Port: 0),
    (Scheme: 'blob'; Host: ''; Port: 0),
    (Scheme: 'filesystem'; Host: ''; Port: 0),
    (Scheme: 'data'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: #$E2#$98#$83'.net'; Port: 80),
    (Scheme: 'http'#10'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#13'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#10; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#13; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#10'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#13'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#10; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#13; Port: 80),
    (Scheme: 'unknown-scheme'; Host: 'example.com'; Port: 80),
    (Scheme: 'host-only'; Host: #13; Port: 0),
    (Scheme: 'host-only'; Host: 'example.com'; Port: 22),
    (Scheme: 'host-only'; Host: ''; Port: 0),
    (Scheme: 'file'; Host: ''; Port: 123));
  { with a character 0, which could make two names look alike }
  kUnsafelyNulls: array[0..7] of TPartsCase = (
    (Scheme: 'http'#0'more'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'#0; Host: 'example.com'; Port: 80),
    (Scheme: #0'http'; Host: 'example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#0'not-example.com'; Port: 80),
    (Scheme: 'http'; Host: 'example.com'#0; Port: 80),
    (Scheme: 'http'; Host: #0'example.com'; Port: 80),
    (Scheme: ''; Host: #0; Port: 0),
    (Scheme: #0; Host: ''; Port: 0));
  { the end of the host, but only up to a point }
  kDomainIs: array[0..15] of TDomainCase = (
    (Url: 'http://google.com/foo'; Domain: 'google.com'; Expected: True),
    (Url: 'http://www.google.com:99/foo'; Domain: 'google.com'; Expected: True),
    (Url: 'http://www.google.com.cn/foo'; Domain: 'google.com'; Expected: False),
    (Url: 'http://www.google.comm'; Domain: 'google.com'; Expected: False),
    (Url: 'http://www.iamnotgoogle.com/foo'; Domain: 'google.com'; Expected: False),
    (Url: 'http://www.google.com/foo'; Domain: 'Google.com'; Expected: False),
    (Url: 'http://www.google.com./foo'; Domain: 'google.com'; Expected: True),
    (Url: 'http://www.google.com./foo'; Domain: 'google.com.'; Expected: True),
    (Url: 'http://www.google.com./foo'; Domain: '.com'; Expected: True),
    (Url: 'http://www.google.com./foo'; Domain: '.com.'; Expected: True),
    (Url: 'http://google.com/foo'; Domain: 'google.com.'; Expected: False),
    (Url: 'http://www.google.com../foo'; Domain: 'google.com'; Expected: False),
    (Url: 'filesystem:http://www.google.com:99/foo/'; Domain: 'google.com'; Expected: True),
    (Url: 'filesystem:http://www.iamnotgoogle.com/foo/'; Domain: 'google.com'; Expected: False),
    (Url: 'file:///home/user/text.txt'; Domain: ''; Expected: False),
    (Url: 'file:///home/user/text.txt'; Domain: 'txt'; Expected: False));
  { what may be opened from where }
  kDerived: array[0..53] of TDerivedCase = (
    (Url: 'https://a.com'; Origin: kRegular; Expected: True),
    (Url: 'https://a.com'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'https://a.com'; Origin: kOpaqueUnique; Expected: False),
    (Url: 'https://b.com'; Origin: kRegular; Expected: False),
    (Url: 'https://b.com'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'data:text/html,foo'; Origin: kRegular; Expected: False),
    (Url: 'data:text/html,foo'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'data:text/html,foo'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'about:blank'; Origin: kRegular; Expected: True),
    (Url: 'about:blank'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'about:blank'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'about:srcdoc'; Origin: kRegular; Expected: True),
    (Url: 'about:srcdoc'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'about:srcdoc'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'blob:https://a.com/foo'; Origin: kRegular; Expected: True),
    (Url: 'blob:https://a.com/foo'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'blob:https://a.com/foo'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'filesystem:https://a.com/foo'; Origin: kRegular; Expected: True),
    (Url: 'filesystem:https://a.com/foo'; Origin: kOpaquePrecursor; Expected: True),
    (Url: 'filesystem:https://a.com/foo'; Origin: kOpaqueUnique; Expected: False),
    (Url: 'file:///etc/passwd'; Origin: kRegular; Expected: False),
    (Url: 'file:///etc/passwd'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'file:///etc/passwd'; Origin: kFile; Expected: True),
    (Url: 'file:///etc/passwd'; Origin: kFileOpaquePrecursor; Expected: True),
    (Url: 'file:///etc/passwd'; Origin: kOpaqueUnique; Expected: False),
    (Url: 'file://a.com/etc/passwd'; Origin: kRegular; Expected: False),
    (Url: 'file://a.com/etc/passwd'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'file://a.com/etc/passwd'; Origin: kFileHost; Expected: True),
    (Url: 'file://a.com/etc/passwd'; Origin: kFileHostOpaquePrecursor; Expected: True),
    (Url: 'file://a.com/etc/passwd'; Origin: kOpaqueUnique; Expected: False),
    (Url: 'new-standard://host/foo'; Origin: kNewStandard; Expected: True),
    (Url: 'new-standard://host/foo'; Origin: kNewStandardOpaquePrecursor; Expected: True),
    (Url: 'new-standard://host/foo'; Origin: kOpaqueUnique; Expected: False),
    (Url: 'new-standard://host2/foo'; Origin: kNewStandard; Expected: False),
    (Url: 'new-standard://host2/foo'; Origin: kNewStandardOpaquePrecursor; Expected: False),
    (Url: 'non-standard-scheme://a.com/foo'; Origin: kRegular; Expected: False),
    (Url: 'non-standard-scheme://a.com/foo'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'non-standard-scheme://b.com/foo2'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'non-standard-scheme://b.com/foo3'; Origin: kNonStandardScheme; Expected: True),
    (Url: 'non-standard-scheme://b.com/foo4'; Origin: kNonStandardOpaquePrecursor; Expected: True),
    (Url: 'standard-but-noaccess://a.com/foo'; Origin: kRegular; Expected: False),
    (Url: 'standard-but-noaccess://a.com/foo'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'standard-but-noaccess://a.com/foo'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'standard-but-noaccess://a.com/foo'; Origin: kNoAccess; Expected: True),
    (Url: 'standard-but-noaccess://a.com/foo'; Origin: kNoAccessOpaquePrecursor; Expected: True),
    (Url: 'standard-but-noaccess://b.com/foo'; Origin: kNoAccess; Expected: True),
    (Url: 'standard-but-noaccess://b.com/foo'; Origin: kNoAccessOpaquePrecursor; Expected: True),
    (Url: 'local-but-nonstandard://a.com'; Origin: kRegular; Expected: False),
    (Url: 'local-but-nonstandard://a.com'; Origin: kOpaquePrecursor; Expected: False),
    (Url: 'local-but-nonstandard://a.com'; Origin: kOpaqueUnique; Expected: True),
    (Url: 'local-but-nonstandard://a.com'; Origin: kLocalNonStandard; Expected: True),
    (Url: 'local-but-nonstandard://a.com'; Origin: kLocalNonStandardOpaquePrecursor; Expected: True),
    (Url: 'local-but-nonstandard://b.com'; Origin: kLocalNonStandard; Expected: False),
    (Url: 'local-but-nonstandard://b.com'; Origin: kLocalNonStandardOpaquePrecursor; Expected: False));

{ from an address as text }
function OriginOf(const Url: RawByteString): TOrigin;
begin
  Result := TOrigin.Create_(GURL(Url));
end;

{ ---- origin_abstract_tests.h ---- }

function SetUpAbstract: TScopedSchemeRegistryForTests;
const
  kSchemes: array[0..10] of PAnsiChar = ('noaccess', 'std-with-host', 'noaccess-std-with-host', 'local',
    'local-noaccess', 'local-std-with-host', 'local-noaccess-std-with-host', 'also-local', 'sec', 'sec-std-with-host',
    'sec-noaccess');
var
  C: PAnsiChar;
  Scheme: RawByteString;
begin
  { all are gone again when this is freed }
  Result := TScopedSchemeRegistryForTests.Create;
  for C in kSchemes do
  begin
    Scheme := C;
    { the names say what each scheme is }
    if Pos('noaccess', Scheme) > 0 then AddNoAccessScheme(Scheme);
    if Pos('std-with-host', Scheme) > 0 then AddStandardScheme(Scheme, TSchemeType.SCHEME_WITH_HOST);
    if Pos('local', Scheme) > 0 then AddLocalScheme(Scheme);
    if Pos('sec', Scheme) > 0 then AddSecureScheme(Scheme);
  end;
end;

{ both ways, as it must be the same }
procedure EXPECT_SAME_ORIGIN(const A, B: TOrigin);
begin
  EXPECT_TRUE(A.IsSameOriginWith(B), A.GetDebugString + ' and ' + B.GetDebugString);
  EXPECT_TRUE(B.IsSameOriginWith(A), B.GetDebugString + ' and ' + A.GetDebugString);
end;

procedure EXPECT_CROSS_ORIGIN(const A, B: TOrigin);
begin
  EXPECT_FALSE(A.IsSameOriginWith(B), A.GetDebugString + ' and ' + B.GetDebugString);
  EXPECT_FALSE(B.IsSameOriginWith(A), B.GetDebugString + ' and ' + A.GetDebugString);
end;

{ what is so for all }
procedure VerifyOriginInvariants(const Origin: TOrigin);
var
  OriginCopy, AboutBlank1, AboutBlank2: TOrigin;
  Derived: array[0..2] of TOrigin;
  I: LongInt;
begin
  { the same as itself, and as its copy }
  EXPECT_SAME_ORIGIN(Origin, Origin);
  OriginCopy := Origin;
  EXPECT_EQ(Origin.Scheme, OriginCopy.Scheme);
  EXPECT_EQ(Origin.Host, OriginCopy.Host);
  EXPECT_EQ(Origin.Port, OriginCopy.Port);
  EXPECT_EQ(Origin.Opaque, OriginCopy.Opaque);
  EXPECT_SAME_ORIGIN(Origin, OriginCopy);
  { and as no other }
  EXPECT_CROSS_ORIGIN(Origin, TOrigin.Create_(GURL));
  EXPECT_CROSS_ORIGIN(Origin, OriginOf('https://not-in-the-list.test/'));
  { about:blank belongs to who opens it }
  AboutBlank1 := TOrigin.Resolve(GURL('about:blank'), Origin);
  AboutBlank2 := TOrigin.Resolve(GURL('about:blank?bar#foo'), Origin);
  EXPECT_SAME_ORIGIN(Origin, AboutBlank1);
  EXPECT_SAME_ORIGIN(Origin, AboutBlank2);
  { opaque ones that come from it know that }
  Derived[0] := Origin.DeriveNewOpaqueOrigin;
  Derived[1] := TOrigin.Resolve(GURL('data:text/html,baz'), Origin);
  Derived[2] := AboutBlank1.DeriveNewOpaqueOrigin;
  for I := 0 to 2 do
  begin
    EXPECT_TRUE(Derived[I].Opaque);
    EXPECT_SAME_ORIGIN(Derived[I], Derived[I]);
    EXPECT_CROSS_ORIGIN(Origin, Derived[I]);
    EXPECT_TRUE(Origin.GetTupleOrPrecursorTupleIfOpaque = Derived[I].GetTupleOrPrecursorTupleIfOpaque);
  end;
end;

{ an origin that nobody else has, and that does not know where it is from }
procedure TestUniqueOpaqueOrigin(const Input: RawByteString);
var Origin: TOrigin;
begin
  Origin := OriginOf(Input);
  EXPECT_TRUE(Origin.Opaque, Input);
  if not Origin.Opaque then Exit;
  EXPECT_EQ(SV(''), Origin.Scheme);
  EXPECT_EQ(SV(''), Origin.Host);
  EXPECT_EQ(0, Origin.Port);
  EXPECT_TRUE(Default(TSchemeHostPort) = Origin.GetTupleOrPrecursorTupleIfOpaque);
  EXPECT_EQ(SV('null'), Origin.Serialize);
  VerifyOriginInvariants(Origin);
  { the same address again gives another one }
  EXPECT_CROSS_ORIGIN(Origin, OriginOf(Input));
end;

{ an address with a real origin }
procedure TestTuple(const C: TTupleCase);
var
  Origin: TOrigin;
  What: RawByteString;
begin
  What := C.Input;
  EXPECT_TRUE(GURL(What).IsValid, What);
  Origin := OriginOf(What);
  EXPECT_FALSE(Origin.Opaque, What);
  if Origin.Opaque then Exit;
  EXPECT_EQ(Z(C.Scheme), Origin.Scheme, What);
  EXPECT_EQ(Z(C.Host), Origin.Host, What);
  EXPECT_EQ(C.Port, Origin.Port, What);
  EXPECT_TRUE(TSchemeHostPort.Create(C.Scheme, C.Host, C.Port) = Origin.GetTupleOrPrecursorTupleIfOpaque, What);
  { its text gives it again, but for file:, where that never says the host }
  if (Origin.Scheme <> 'file') or (Origin.Host = '') then EXPECT_SAME_ORIGIN(Origin, OriginOf(Origin.Serialize));
  VerifyOriginInvariants(Origin);
end;

{ for old Android's WebView }
procedure TestNonStandardSchemeWithAndroidWebViewHack;
var
  Registry: TScopedSchemeRegistryForTests;
  Origin: TOrigin;
begin
  Registry := SetUpAbstract;
  { there every scheme has an origin }
  EnableNonStandardSchemesForAndroidWebView;
  { these are not opaque there }
  Origin := OriginOf('unknown-scheme://');
  EXPECT_FALSE(Origin.Opaque);
  EXPECT_EQ(SV('unknown-scheme'), Origin.Scheme);
  EXPECT_EQ(SV(''), Origin.Host);
  EXPECT_EQ(0, Origin.Port);
  { about: is all the same }
  EXPECT_TRUE(OriginOf('about:blank').Opaque);
  Registry.Free;
end;

procedure TestAndroidWebViewHackWithStandardCompliantNonSpecialSchemeURLParsing;
var
  Registry: TScopedSchemeRegistryForTests;
  A: TOrigin;
begin
  Registry := SetUpAbstract;
  EnableNonStandardSchemesForAndroidWebView;
  { what is not standard has neither host nor port, so all of a scheme's are
    the same }
  A := OriginOf('non-standard://a.com:80');
  EXPECT_EQ(SV(''), A.Host);
  EXPECT_EQ(0, A.Port);
  EXPECT_EQ(SV('non-standard://'), A.Serialize);
  EXPECT_FALSE(A.Opaque);
  EXPECT_SAME_ORIGIN(A, OriginOf('non-standard://b.com:90'));
  EXPECT_CROSS_ORIGIN(A, OriginOf('another-non-standard://a.com:80'));
  { for what is standard nothing changes }
  A := OriginOf('https://a.com:80');
  EXPECT_EQ(SV('a.com'), A.Host);
  EXPECT_EQ(80, A.Port);
  EXPECT_EQ(SV('https://a.com:80'), A.Serialize);
  EXPECT_FALSE(A.Opaque);
  EXPECT_CROSS_ORIGIN(A, OriginOf('https://b.com:80'));
  Registry.Free;
end;

{ these must all have an opaque one }
procedure TestOpaque(const Inputs: array of PAnsiChar; Valid: Boolean);
var
  Registry: TScopedSchemeRegistryForTests;
  C: PAnsiChar;
begin
  Registry := SetUpAbstract;
  for C in Inputs do
  begin
    EXPECT_EQ(Valid, GURL(Z(C)).IsValid, C);
    TestUniqueOpaqueOrigin(C);
  end;
  Registry.Free;
end;

{ and these a real one }
procedure TestTuples(const Cases: array of TTupleCase);
var
  Registry: TScopedSchemeRegistryForTests;
  C: TTupleCase;
begin
  Registry := SetUpAbstract;
  for C in Cases do TestTuple(C);
  Registry.Free;
end;

procedure TestOpaqueOriginsFromValidUrls;
begin
  TestOpaque(kOpaqueFromValid, True);
end;

procedure TestOpaqueOriginsFromInvalidUrls;
begin
  TestOpaque(kOpaqueFromInvalid, False);
end;

procedure TestTupleOrigins;
begin
  TestTuples(kTupleOrigins);
end;

procedure TestCustomSchemes_OpaqueOrigins;
begin
  TestOpaque(kCustomOpaque, True);
end;

procedure TestCustomSchemes_TupleOrigins;
begin
  TestTuples(kCustomTuple);
end;

procedure TestCustomSchemes_TupleOrigins_StandardCompliantNonSpecialSchemeFlag;
begin
  TestTuples(kNonSpecialTuple);
end;

{ ---- origin_unittest.cc ---- }

{ other schemes than for the tests before }
function SetUp: TScopedSchemeRegistryForTests;
begin
  Result := TScopedSchemeRegistryForTests.Create;
  AddLocalScheme('local-but-nonstandard');
  AddLocalScheme('also-local-but-nonstandard');
  AddStandardScheme('local-and-standard', TSchemeType.SCHEME_WITH_HOST);
  AddLocalScheme('local-and-standard');
  AddStandardScheme('standard-but-noaccess', TSchemeType.SCHEME_WITH_HOST);
  AddNoAccessScheme('standard-but-noaccess');
end;

{ with all ways to compare }
procedure DoEqualityComparisons(const A, B: TOrigin; ShouldCompareEqual: Boolean);
var What: RawByteString;
begin
  What := A.GetDebugString + ' and ' + B.GetDebugString;
  EXPECT_EQ(ShouldCompareEqual, A.IsSameOriginWith(B), What);
  EXPECT_EQ(ShouldCompareEqual, B.IsSameOriginWith(A), What);
  EXPECT_EQ(ShouldCompareEqual, A = B, What);
  EXPECT_EQ(ShouldCompareEqual, B = A, What);
  EXPECT_EQ(not ShouldCompareEqual, B <> A, What);
  EXPECT_EQ(not ShouldCompareEqual, A <> B, What);
end;

{ no parts, and nothing before it }
procedure ExpectAnonymous(const A: TOrigin);
begin
  EXPECT_TRUE(A.Opaque);
  EXPECT_EQ(SV(''), A.Scheme);
  EXPECT_EQ(SV(''), A.Host);
  EXPECT_EQ(0, A.Port);
  EXPECT_TRUE(Default(TSchemeHostPort) = A.GetTupleOrPrecursorTupleIfOpaque);
  EXPECT_FALSE(A.GetTupleOrPrecursorTupleIfOpaque.IsValid);
end;

{ its secret number is made only when it is needed }
procedure TestOpaqueOriginComparison;
var A, B, C, Google: TOrigin;
begin
  ExpectAnonymous(A);
  ExpectAnonymous(B);
  { that they are two can be told without drawing anything }
  DoEqualityComparisons(A, B, False);
  DoEqualityComparisons(B, B, True);
  DoEqualityComparisons(A, A, True);
  EXPECT_EQ(SV('null [internally: (nonce TBD) anonymous]'), A.GetDebugString);
  EXPECT_FALSE(A.HasNonceBeenDrawn);
  EXPECT_FALSE(B.HasNonceBeenDrawn);

  { a copy is the same, and does not draw it either }
  B := A;
  EXPECT_FALSE(A.HasNonceBeenDrawn);
  EXPECT_FALSE(B.HasNonceBeenDrawn);
  DoEqualityComparisons(A, B, True);
  DoEqualityComparisons(B, B, True);
  DoEqualityComparisons(A, A, True);

  { a new one in place of the first; the copy stays what it was }
  A := TOrigin.Create_(GURL);
  EXPECT_FALSE(A.HasNonceBeenDrawn);
  EXPECT_FALSE(B.HasNonceBeenDrawn);
  DoEqualityComparisons(A, B, False);
  DoEqualityComparisons(B, B, True);
  DoEqualityComparisons(A, A, True);

  { to say which is first, it is drawn }
  if B < A then
  begin
    C := A;
    A := B;
    B := C;
  end;
  EXPECT_TRUE(A.HasNonceBeenDrawn);
  EXPECT_TRUE(B.HasNonceBeenDrawn);
  EXPECT_TRUE(A < B);
  EXPECT_FALSE(B < A);
  DoEqualityComparisons(A, B, False);
  DoEqualityComparisons(B, B, True);
  DoEqualityComparisons(A, A, True);

  { without precursor they come before all others }
  Google := OriginOf('http://www.google.com');
  EXPECT_TRUE(A < Google);
  EXPECT_TRUE(B < Google);
  EXPECT_TRUE(B = TOrigin.Resolve(GURL, B));
  EXPECT_TRUE(B = TOrigin.Resolve(GURL('about:blank'), B));
  EXPECT_TRUE(B = TOrigin.Resolve(GURL('about:srcdoc'), B));
  EXPECT_TRUE(B = TOrigin.Resolve(GURL('about:blank?hello#whee'), B));
end;

{ the same origin has the same number for tables }
procedure TestHashing;
var Origin, Opaque, OpaqueCopy: TOrigin;
begin
  Origin := OriginOf('http://www.google.com');
  EXPECT_FALSE(Opaque.HasNonceBeenDrawn);
  OpaqueCopy := Opaque;
  { this needs the secret number }
  EXPECT_TRUE(OpaqueCopy.Hash = Opaque.Hash);
  EXPECT_TRUE(Opaque.HasNonceBeenDrawn);
  EXPECT_TRUE(Origin.Hash = OriginOf('http://www.google.com/other').Hash);
  EXPECT_FALSE(Origin.Hash = Opaque.Hash);
end;

{ no address, only the parts }
procedure TestConstructFromTuple;
var
  C: TPartsCase;
  Origin: TOrigin;
begin
  for C in kFromTuple do
  begin
    Origin := TOrigin.CreateFromNormalizedTuple(C.Scheme, C.Host, C.Port);
    EXPECT_EQ(C.Scheme, Origin.Scheme);
    EXPECT_EQ(C.Host, Origin.Host);
    EXPECT_EQ(C.Port, Origin.Port);
  end;
end;

{ one address, written in both ways }
procedure CheckSerialization(const C: TSerializationCase);
var
  Url: TGURL;
  Origin: TOrigin;
begin
  Url := GURL(Z(C.Url));
  EXPECT_TRUE(Url.IsValid, C.Url);
  Origin := TOrigin.Create_(Url);
  ExpectParsedUrlsEqual(GURL(Origin.Serialize), Origin.GetURL);
  EXPECT_EQ(Z(C.Expected), Origin.Serialize);
  EXPECT_EQ(Z(C.Log), Origin.GetDebugString);
end;

procedure TestSerialization;
var
  Registry: TScopedSchemeRegistryForTests;
  C: TSerializationCase;
begin
  Registry := SetUp;
  for C in kSerialization do CheckSerialization(C);
  Registry.Free;
end;

procedure TestSerializationWithAndroidWebViewHackEnabled;
var
  Registry: TScopedSchemeRegistryForTests;
  C: TSerializationCase;
begin
  Registry := SetUp;
  EnableNonStandardSchemesForAndroidWebView;
  for C in kSerializationWebView do CheckSerialization(C);
  Registry.Free;
end;

{ so that they can be put in order }
procedure TestComparison;
const
  { in order, by port, scheme and host }
  kUrls: array[0..8] of PAnsiChar = ('data:uniqueness', 'http://a:80', 'http://b:80', 'https://a:80', 'https://b:80',
    'http://a:81', 'http://b:81', 'https://a:81', 'https://b:81');
var
  Origins: array[0..High(kUrls)] of TOrigin;
  I, J: LongInt;
begin
  for I := 0 to High(kUrls) do Origins[I] := OriginOf(kUrls[I]);
  for I := 0 to High(kUrls) do
    for J := I to High(kUrls) do
    begin
      { the list is in order, so the places tell which is first }
      EXPECT_EQ(I < J, Origins[I] < Origins[J]);
      EXPECT_EQ(J < I, Origins[J] < Origins[I]);
    end;
end;

{ from parts that must be right already }
procedure TestUnsafelyCreate;
var
  C: TPartsCase;
  Origin, Opaque, Again: TOrigin;
  Nonce: TUnguessableToken;
begin
  for C in kUnsafely do
  begin
    EXPECT_TRUE(TOrigin.UnsafelyCreateTupleOriginWithoutNormalization(C.Scheme, C.Host, C.Port, Origin), C.Host);
    EXPECT_EQ(C.Scheme, Origin.Scheme);
    EXPECT_EQ(C.Host, Origin.Host);
    EXPECT_EQ(C.Port, Origin.Port);
    EXPECT_FALSE(Origin.Opaque);
    EXPECT_TRUE(Origin.IsSameOriginWith(Origin));
    ExpectParsedUrlsEqual(GURL(Origin.Serialize), Origin.GetURL);

    { the same with a secret number that is given }
    Nonce := TUnguessableToken.Create_;
    EXPECT_TRUE(TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization(C.Scheme, C.Host, C.Port, Nonce, Opaque));
    EXPECT_TRUE(Opaque.Opaque);
    EXPECT_FALSE(Opaque = Origin);
    EXPECT_TRUE(Opaque.GetTupleOrPrecursorTupleIfOpaque = Origin.GetTupleOrPrecursorTupleIfOpaque);
    { the same nonce makes the same origin }
    EXPECT_TRUE(TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization(C.Scheme, C.Host, C.Port, Nonce, Again));
    EXPECT_TRUE(Opaque = Again);
    EXPECT_FALSE(Opaque = Origin.DeriveNewOpaqueOrigin);
  end;
end;

{ wrong parts must be refused }
procedure TestUnsafelyCreateUniqueOnInvalidInput;
var
  Registry: TScopedSchemeRegistryForTests;
  C: TPartsCase;
  Origin: TOrigin;
  Token: TUnguessableToken;
begin
  Registry := SetUp;
  AddStandardScheme('host-only', TSchemeType.SCHEME_WITH_HOST);
  AddStandardScheme('host-port-only', TSchemeType.SCHEME_WITH_HOST_AND_PORT);
  for C in kUnsafelyInvalid do
  begin
    EXPECT_FALSE(TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization(C.Scheme, C.Host, C.Port,
      TUnguessableToken.Null, Origin), C.Scheme + '://' + C.Host);
    EXPECT_FALSE(TOrigin.UnsafelyCreateTupleOriginWithoutNormalization(C.Scheme, C.Host, C.Port, Origin),
      C.Scheme + '://' + C.Host);
  end;
  { all three empty are no origin, but a good precursor }
  EXPECT_FALSE(TOrigin.UnsafelyCreateTupleOriginWithoutNormalization('', '', 0, Origin));
  Token := TUnguessableToken.Create_;
  EXPECT_TRUE(TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization('', '', 0, Token, Origin));
  EXPECT_TRUE(Origin.Opaque);
  EXPECT_TRUE(Origin.GetNonceForSerialization = Token);
  EXPECT_TRUE(Origin.GetTupleOrPrecursorTupleIfOpaque = Default(TSchemeHostPort));
  Registry.Free;
end;

{ names end where they end, and not at a 0 }
procedure TestUnsafelyCreateUniqueViaEmbeddedNulls;
var
  C: TPartsCase;
  Origin: TOrigin;
begin
  for C in kUnsafelyNulls do
  begin
    EXPECT_FALSE(TOrigin.UnsafelyCreateTupleOriginWithoutNormalization(C.Scheme, C.Host, C.Port, Origin));
    EXPECT_FALSE(TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization(C.Scheme, C.Host, C.Port,
      TUnguessableToken.Null, Origin));
  end;
end;

{ is it in this domain? }
procedure TestDomainIs;
var
  C: TDomainCase;
  Url: TGURL;
  Origin: TOrigin;
begin
  for C in kDomainIs do
  begin
    Url := GURL(Z(C.Url));
    EXPECT_TRUE(Url.IsValid);
    Origin := TOrigin.Create_(Url);
    EXPECT_EQ(C.Expected, Origin.DomainIs(Z(C.Domain)), C.Url);
    { an opaque one is in no domain }
    EXPECT_FALSE(Origin.DeriveNewOpaqueOrigin.DomainIs(Z(C.Domain)), C.Url);
  end;
  { not valid }
  Url := GURL('google.com');
  EXPECT_FALSE(Url.IsValid);
  Origin := TOrigin.Create_(Url);
  EXPECT_FALSE(Origin.DomainIs(SV('google.com')));
  EXPECT_FALSE(Origin.DomainIs(SV('')));
  EXPECT_FALSE(Origin.DomainIs(SV('com')));
end;

{ what a page may have opened }
procedure TestCanBeDerivedFrom;
var
  Registry: TScopedSchemeRegistryForTests;
  Origins: array[TDerivedOrigin] of TOrigin;
  C: TDerivedCase;
begin
  Registry := SetUp;
  AddStandardScheme('new-standard', TSchemeType.SCHEME_WITH_HOST);
  { kOpaqueUnique is as it begins }
  Origins[kRegular] := OriginOf('https://a.com/');
  Origins[kOpaquePrecursor] := Origins[kRegular].DeriveNewOpaqueOrigin;
  Origins[kFile] := OriginOf('file:///foo/bar');
  Origins[kFileOpaquePrecursor] := Origins[kFile].DeriveNewOpaqueOrigin;
  Origins[kFileHost] := OriginOf('file://a.com/foo/bar');
  Origins[kFileHostOpaquePrecursor] := Origins[kFileHost].DeriveNewOpaqueOrigin;
  Origins[kNonStandardScheme] := OriginOf('non-standard-scheme:foo');
  Origins[kNonStandardOpaquePrecursor] := Origins[kNonStandardScheme].DeriveNewOpaqueOrigin;
  { added above }
  Origins[kNewStandard] := OriginOf('new-standard://host/');
  Origins[kNewStandardOpaquePrecursor] := Origins[kNewStandard].DeriveNewOpaqueOrigin;
  Origins[kNoAccess] := OriginOf('standard-but-noaccess://b.com');
  Origins[kNoAccessOpaquePrecursor] := Origins[kNoAccess].DeriveNewOpaqueOrigin;
  Origins[kLocalNonStandard] := OriginOf('local-but-nonstandard://a.com');
  Origins[kLocalNonStandardOpaquePrecursor] := Origins[kLocalNonStandard].DeriveNewOpaqueOrigin;
  for C in kDerived do
    EXPECT_EQ(C.Expected, Origins[C.Origin].CanBeDerivedFrom(GURL(Z(C.Url))),
      Origins[C.Origin].GetDebugString + ', ' + C.Url);
  Registry.Free;
end;

{ the text for people who look for mistakes }
procedure TestGetDebugString;

  { with a nonce that is drawn, whatever it is }
  procedure ExpectWithNonce(const Origin: TOrigin; const Before, After: RawByteString);
  var S: RawByteString;
  begin
    { the secret number has 32 digits }
    S := Origin.GetDebugString;
    EXPECT_EQ(Length(Before) + 32 + Length(After), Length(S));
    EXPECT_EQ(Before, Copy(S, 1, Length(Before)));
    EXPECT_EQ(After, Copy(S, Length(Before) + 33, Length(S)));
    EXPECT_EQ(Origin.GetNonceForSerialization.ToString, Copy(S, Length(Before) + 1, 32));
  end;

var Http, HttpOpaque, Data, DataDerived: TOrigin;
begin
  Http := OriginOf('http://192.168.9.1');
  EXPECT_EQ(SV('http://192.168.9.1'), Http.GetDebugString);
  { knows where it is from }
  HttpOpaque := Http.DeriveNewOpaqueOrigin;
  ExpectWithNonce(HttpOpaque, 'null [internally: (', ') derived from http://192.168.9.1]');
  EXPECT_EQ(SV('null [internally: derived from http://192.168.9.1]'), HttpOpaque.GetDebugString(False));
  Data := OriginOf('data:');
  EXPECT_EQ(SV('null [internally: (nonce TBD) anonymous]'), Data.GetDebugString);
  DataDerived := Data.DeriveNewOpaqueOrigin;
  ExpectWithNonce(DataDerived, 'null [internally: (', ') anonymous]');
  EXPECT_EQ(SV('null [internally: anonymous]'), DataDerived.GetDebugString(False));
  EXPECT_EQ(SV('file:// [internally: file://]'), OriginOf('file:///etc/passwd').GetDebugString);
  EXPECT_EQ(SV('file:// [internally: file://example.com]'), OriginOf('file://example.com/etc/passwd').GetDebugString);
end;

{ written and read again, for another process }
procedure TestDeserialize;
const
  kUrls: array[0..6] of PAnsiChar = ('https://a.com', 'http://a', 'http://a:80', 'file://a.com/etc/passwd',
    'file:///etc/passwd', 'http://192.168.1.1', 'http://[2001:db8::1]/');
var
  C: PAnsiChar;
  Origin, Deserialized: TOrigin;
  Text: RawByteString;
begin
  for C in kUrls do
  begin
    Origin := OriginOf(C);
    EXPECT_TRUE(Origin.SerializeWithNonce(Text), C);
    EXPECT_TRUE(TOrigin.Deserialize(SV(Text), Deserialized), C);
    DoEqualityComparisons(Origin, Deserialized, True);
    EXPECT_EQ(Origin.GetDebugString, Deserialized.GetDebugString);
  end;
end;

{ not what was written by it }
procedure TestDeserializeInvalid;
const
  kTexts: array[0..4] of PAnsiChar = ('', 'deadbeef', '0123456789', 'https://a.com', 'https://192.168.1.1');
var
  C: PAnsiChar;
  Origin: TOrigin;
begin
  for C in kTexts do EXPECT_FALSE(TOrigin.Deserialize(Z(C), Origin), C);
end;

{ opaque ones whose number was not made yet }
procedure TestSerializeTBDNonce;
const
  kUrls: array[0..5] of PAnsiChar = ('data:uniqueness', 'data:,', 'data:text/html,Hello!', 'javascript:alert(1)',
    'about:blank', 'google.com');
var
  C: PAnsiChar;
  Origin, Deserialized: TOrigin;
  Text: RawByteString;
begin
  for C in kUrls do
  begin
    Origin := OriginOf(C);
    EXPECT_TRUE(Origin.SerializeWithNonce(Text), C);
    EXPECT_TRUE(TOrigin.Deserialize(SV(Text), Deserialized), C);
    { they cannot be compared: neither has a nonce yet }
    EXPECT_EQ(Origin.GetDebugString, Deserialized.GetDebugString);
  end;
  { and one that was made of nothing }
  Origin := TOrigin.Create_(GURL);
  EXPECT_TRUE(Origin.SerializeWithNonce(Text));
  EXPECT_TRUE(TOrigin.Deserialize(SV(Text), Deserialized));
  EXPECT_EQ(Origin.GetDebugString, Deserialized.GetDebugString);
  { with the nonce they can }
  for C in kUrls do
  begin
    Origin := OriginOf(C);
    EXPECT_TRUE(Origin.SerializeWithNonceAndInitIfNeeded(Text), C);
    EXPECT_TRUE(TOrigin.Deserialize(SV(Text), Deserialized), C);
    EXPECT_TRUE(Origin = Deserialized, C);
  end;
end;

{ now with a number, which must arrive too }
procedure TestDeserializeValidNonce;
var
  Opaque, Deserialized: TOrigin;
  Text: RawByteString;
begin
  { this draws it }
  Opaque.GetNonceForSerialization;
  EXPECT_TRUE(Opaque.SerializeWithNonce(Text));
  EXPECT_TRUE(TOrigin.Deserialize(SV(Text), Deserialized));
  DoEqualityComparisons(Opaque, Deserialized, True);
  EXPECT_EQ(Opaque.GetDebugString, Deserialized.GetDebugString);
end;

{ with origins and with addresses }
procedure TestIsSameOriginWith;
var
  Opaque, Foo, Bar: TOrigin;
  FooUrl, BarUrl: TGURL;
begin
  FooUrl := GURL('https://foo.com/path');
  Foo := TOrigin.Create_(FooUrl);
  BarUrl := GURL('https://bar.com/path');
  Bar := TOrigin.Create_(BarUrl);
  EXPECT_FALSE(Opaque.IsSameOriginWith(Foo));
  EXPECT_FALSE(Opaque.IsSameOriginWith(FooUrl));
  EXPECT_TRUE(Foo.IsSameOriginWith(Foo));
  EXPECT_TRUE(Foo.IsSameOriginWith(FooUrl));
  EXPECT_FALSE(Foo.IsSameOriginWith(Bar));
  EXPECT_FALSE(Foo.IsSameOriginWith(BarUrl));
  { not even though about:blank may have this origin: here nobody asks who has
    opened it }
  EXPECT_FALSE(Foo.IsSameOriginWith(GURL('about:blank')));
  EXPECT_FALSE(Foo.IsSameOriginWith(GURL));
  EXPECT_TRUE(Foo.IsSameOriginWith(GURL('blob:https://foo.com/guid')));
end;

{ schemes that only the test knows }
procedure TestIsSameOriginLocalNonStandardScheme;
var
  Registry: TScopedSchemeRegistryForTests;
  A, B: TOrigin;
begin
  Registry := SetUp;
  A := OriginOf('local-but-nonstandard://a.com/');
  B := OriginOf('local-but-nonstandard://b.com/');
  EXPECT_TRUE(A.IsSameOriginWith(A));
  EXPECT_TRUE(A.IsSameOriginWith(GURL('local-but-nonstandard://a.com/')));
  EXPECT_FALSE(A.IsSameOriginWith(B));
  EXPECT_FALSE(A.IsSameOriginWith(GURL('local-but-nonstandard://b.com/')));
  Registry.Free;
end;

{ the old way to look at schemes that nobody knows }
procedure TestOriginWithAndroidWebViewHackEnabled;
var
  Registry: TScopedSchemeRegistryForTests;
  AUrl, BUrl, AnotherUrl: TGURL;
  A, B: TOrigin;
begin
  Registry := SetUp;
  EnableNonStandardSchemesForAndroidWebView;
  AUrl := GURL('nonstandard://a.com/');
  BUrl := GURL('nonstandard://b.com/');
  A := TOrigin.Create_(AUrl);
  B := TOrigin.Create_(BUrl);
  { the host does not count there }
  EXPECT_TRUE(A.IsSameOriginWith(A));
  EXPECT_TRUE(A.IsSameOriginWith(AUrl));
  EXPECT_TRUE(A.IsSameOriginWith(B));
  EXPECT_TRUE(A.IsSameOriginWith(BUrl));
  EXPECT_TRUE(A.CanBeDerivedFrom(BUrl));
  AnotherUrl := GURL('another-nonstandard://a.com/');
  EXPECT_FALSE(A.IsSameOriginWith(TOrigin.Create_(AnotherUrl)));
  EXPECT_FALSE(A.IsSameOriginWith(AnotherUrl));
  EXPECT_FALSE(A.CanBeDerivedFrom(AnotherUrl));
  Registry.Free;
end;

procedure RegisterTests;
begin
  TEST('UrlOrigin/AbstractOriginTest', 'NonStandardSchemeWithAndroidWebViewHack',
    @TestNonStandardSchemeWithAndroidWebViewHack);
  TEST('UrlOrigin/AbstractOriginTest', 'AndroidWebViewHackWithStandardCompliantNonSpecialSchemeURLParsing',
    @TestAndroidWebViewHackWithStandardCompliantNonSpecialSchemeURLParsing);
  TEST('UrlOrigin/AbstractOriginTest', 'OpaqueOriginsFromValidUrls', @TestOpaqueOriginsFromValidUrls);
  TEST('UrlOrigin/AbstractOriginTest', 'OpaqueOriginsFromInvalidUrls', @TestOpaqueOriginsFromInvalidUrls);
  TEST('UrlOrigin/AbstractOriginTest', 'TupleOrigins', @TestTupleOrigins);
  TEST('UrlOrigin/AbstractOriginTest', 'CustomSchemes_OpaqueOrigins', @TestCustomSchemes_OpaqueOrigins);
  TEST('UrlOrigin/AbstractOriginTest', 'CustomSchemes_TupleOrigins', @TestCustomSchemes_TupleOrigins);
  TEST('UrlOrigin/AbstractOriginTest', 'CustomSchemes_TupleOrigins_StandardCompliantNonSpecialSchemeFlag',
    @TestCustomSchemes_TupleOrigins_StandardCompliantNonSpecialSchemeFlag);
  TEST('OriginTest', 'OpaqueOriginComparison', @TestOpaqueOriginComparison);
  TEST('OriginTest', 'Hashing', @TestHashing);
  TEST('OriginTest', 'ConstructFromTuple', @TestConstructFromTuple);
  TEST('OriginTest', 'Serialization', @TestSerialization);
  TEST('OriginTest', 'SerializationWithAndroidWebViewHackEnabled', @TestSerializationWithAndroidWebViewHackEnabled);
  TEST('OriginTest', 'Comparison', @TestComparison);
  TEST('OriginTest', 'UnsafelyCreate', @TestUnsafelyCreate);
  TEST('OriginTest', 'UnsafelyCreateUniqueOnInvalidInput', @TestUnsafelyCreateUniqueOnInvalidInput);
  TEST('OriginTest', 'UnsafelyCreateUniqueViaEmbeddedNulls', @TestUnsafelyCreateUniqueViaEmbeddedNulls);
  TEST('OriginTest', 'DomainIs', @TestDomainIs);
  TEST('OriginTest', 'CanBeDerivedFrom', @TestCanBeDerivedFrom);
  TEST('OriginTest', 'GetDebugString', @TestGetDebugString);
  TEST('OriginTest', 'Deserialize', @TestDeserialize);
  TEST('OriginTest', 'DeserializeInvalid', @TestDeserializeInvalid);
  TEST('OriginTest', 'SerializeTBDNonce', @TestSerializeTBDNonce);
  TEST('OriginTest', 'DeserializeValidNonce', @TestDeserializeValidNonce);
  TEST('OriginTest', 'IsSameOriginWith', @TestIsSameOriginWith);
  TEST('OriginTest', 'IsSameOriginLocalNonStandardScheme', @TestIsSameOriginLocalNonStandardScheme);
  TEST('OriginTest', 'OriginWithAndroidWebViewHackEnabled', @TestOriginWithAndroidWebViewHackEnabled);
end;

end.
