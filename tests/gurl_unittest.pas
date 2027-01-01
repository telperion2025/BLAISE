{ gurl_unittest - ported from url/gurl_unittest.cc and gurl_abstract_tests.h,
  Chromium 150.0.7871.323. The names are the original's. Copyright 2013 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: DebugAlias, whose macro keeps an address readable in what a crash
  leaves behind. }
unit gurl_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  base.strings.string_view, base.strings.string_number_conversions, base.strings.utf_string_conversions, url.url_parse,
  url.url_canon, url.url_constants, url.gurl, url.origin, url.scheme_host_port,
  blaise.testing;

{ the kinds of cases; the lists of them follow }
type
  TPair = record
    Input, Expected: PAnsiChar;
  end;
  { nil if it has no address inside }
  TInnerCase = record
    Input, Expected, InnerExpected: PAnsiChar;
  end;
  TResolveCase = record
    Base, Relative: PAnsiChar;
    ExpectedValid: Boolean;
    Expected: PAnsiChar;
  end;
  TReplaceCase = record
    Base, Replacement, Expected: PAnsiChar;
  end;
  TFlagCase = record
    Spec: PAnsiChar;
    Expected: Boolean;
  end;
  TPortCase = record
    Spec: PAnsiChar;
    ExpectedIntPort: LongInt;
  end;
  TInvalidCase = record
    Url, Spec, Scheme, Host, Port, Path: PAnsiChar;
  end;
  THostCase = record
    Input, ExpectedHost, ExpectedPlainHost: PAnsiChar;
  end;
  TEqualCase = record
    UrlA, UrlB: PAnsiChar;
    AreEqual: Boolean;
  end;

const
  { an address, another one that is seen from there, and where that leads }
  kResolveCases: array[0..68] of TResolveCase = (
    (Base: 'http://www.google.com/'; Relative: 'foo.html'; ExpectedValid: true; Expected: 'http://www.google.com/foo.html'),
    (Base: 'http://www.google.com/foo/'; Relative: 'bar'; ExpectedValid: true; Expected: 'http://www.google.com/foo/bar'),
    (Base: 'http://www.google.com/foo/'; Relative: '/bar'; ExpectedValid: true; Expected: 'http://www.google.com/bar'),
    (Base: 'http://www.google.com/foo'; Relative: 'bar'; ExpectedValid: true; Expected: 'http://www.google.com/bar'),
    (Base: 'http://www.google.com/'; Relative: 'http://images.google.com/foo.html'; ExpectedValid: true; Expected: 'http://images.google.com/foo.html'),
    (Base: 'http://www.google.com/'; Relative: 'http://images.'#9'google.'#10'com/'#13'foo.html'; ExpectedValid: true; Expected: 'http://images.google.com/foo.html'),
    (Base: 'http://www.google.com/blah/bloo?c#d'; Relative: '../../../hello/./world.html?a#b'; ExpectedValid: true; Expected: 'http://www.google.com/hello/world.html?a#b'),
    (Base: 'http://www.google.com/foo#bar'; Relative: '#com'; ExpectedValid: true; Expected: 'http://www.google.com/foo#com'),
    (Base: 'http://www.google.com/'; Relative: 'Https:images.google.com'; ExpectedValid: true; Expected: 'https://images.google.com/'),
    (Base: 'data:blahblah'; Relative: 'http://google.com/'; ExpectedValid: true; Expected: 'http://google.com/'),
    (Base: 'data:blahblah'; Relative: 'http:google.com'; ExpectedValid: true; Expected: 'http://google.com/'),
    (Base: 'data:blahblah'; Relative: 'https:google.com'; ExpectedValid: true; Expected: 'https://google.com/'),
    (Base: 'git:opaque'; Relative: ''; ExpectedValid: false; Expected: ''),
    (Base: 'git:opaque'; Relative: 'path'; ExpectedValid: false; Expected: ''),
    (Base: 'git:/a'; Relative: 'b'; ExpectedValid: true; Expected: 'git:/b'),
    (Base: 'filesystem:http://www.google.com/type/'; Relative: 'foo.html'; ExpectedValid: true; Expected: 'filesystem:http://www.google.com/type/foo.html'),
    (Base: 'filesystem:http://www.google.com/type/'; Relative: '../foo.html'; ExpectedValid: true; Expected: 'filesystem:http://www.google.com/type/foo.html'),
    (Base: 'file:///some/dir/ip-relative.html'; Relative: '10.0.0.7:8080/foo.html'; ExpectedValid: true; Expected: 'file:///some/dir/10.0.0.7:8080/foo.html'),
    (Base: 'file:///some/dir/'; Relative: '1://host'; ExpectedValid: true; Expected: 'file:///some/dir/1://host'),
    (Base: 'file:///some/dir/'; Relative: 'x1://host'; ExpectedValid: true; Expected: 'x1://host'),
    (Base: 'file:///some/dir/'; Relative: 'X1://host'; ExpectedValid: true; Expected: 'x1://host'),
    (Base: 'file:///some/dir/'; Relative: 'x.://host'; ExpectedValid: true; Expected: 'x.://host'),
    (Base: 'file:///some/dir/'; Relative: 'x+://host'; ExpectedValid: true; Expected: 'x+://host'),
    (Base: 'file:///some/dir/'; Relative: 'x-://host'; ExpectedValid: true; Expected: 'x-://host'),
    (Base: 'file:///some/dir/'; Relative: 'x!://host'; ExpectedValid: true; Expected: 'file:///some/dir/x!://host'),
    (Base: 'file:///some/dir/'; Relative: '://host'; ExpectedValid: true; Expected: 'file:///some/dir/://host'),
    (Base: 'git://host'; Relative: ''; ExpectedValid: true; Expected: 'git://host'),
    (Base: 'git://host'; Relative: '.'; ExpectedValid: true; Expected: 'git://host/'),
    (Base: 'git://host'; Relative: '..'; ExpectedValid: true; Expected: 'git://host/'),
    (Base: 'git://host'; Relative: 'a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host'; Relative: '/a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host/'; Relative: ''; ExpectedValid: true; Expected: 'git://host/'),
    (Base: 'git://host/'; Relative: '.'; ExpectedValid: true; Expected: 'git://host/'),
    (Base: 'git://host/'; Relative: '..'; ExpectedValid: true; Expected: 'git://host/'),
    (Base: 'git://host/'; Relative: 'a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host/'; Relative: '/a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host/b'; Relative: 'a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host/b/c'; Relative: 'a'; ExpectedValid: true; Expected: 'git://host/b/a'),
    (Base: 'git://host/b/c'; Relative: '../a'; ExpectedValid: true; Expected: 'git://host/a'),
    (Base: 'git://host'; Relative: 'git:opaque'; ExpectedValid: true; Expected: 'git:opaque'),
    (Base: 'git://host/path#ref'; Relative: 'git:opaque'; ExpectedValid: true; Expected: 'git:opaque'),
    (Base: 'git:/path'; Relative: 'git:opaque'; ExpectedValid: true; Expected: 'git:opaque'),
    (Base: 'https://host/path'; Relative: 'git:opaque'; ExpectedValid: true; Expected: 'git:opaque'),
    (Base: 'git:/'; Relative: ''; ExpectedValid: true; Expected: 'git:/'),
    (Base: 'git:/'; Relative: '.'; ExpectedValid: true; Expected: 'git:/'),
    (Base: 'git:/'; Relative: '..'; ExpectedValid: true; Expected: 'git:/'),
    (Base: 'git:/'; Relative: 'a'; ExpectedValid: true; Expected: 'git:/a'),
    (Base: 'git:/'; Relative: '/a'; ExpectedValid: true; Expected: 'git:/a'),
    (Base: 'git:/#ref'; Relative: ''; ExpectedValid: true; Expected: 'git:/'),
    (Base: 'git:/#ref'; Relative: 'a'; ExpectedValid: true; Expected: 'git:/a'),
    (Base: 'git://'; Relative: ''; ExpectedValid: true; Expected: 'git://'),
    (Base: 'git://'; Relative: '.'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git://'; Relative: '..'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git://'; Relative: 'a'; ExpectedValid: true; Expected: 'git:///a'),
    (Base: 'git://'; Relative: '/a'; ExpectedValid: true; Expected: 'git:///a'),
    (Base: 'git:///'; Relative: ''; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git:///'; Relative: '.'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git:///'; Relative: '..'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git:///'; Relative: 'a'; ExpectedValid: true; Expected: 'git:///a'),
    (Base: 'git:///'; Relative: '/a'; ExpectedValid: true; Expected: 'git:///a'),
    (Base: 'git:///#ref'; Relative: ''; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git:///#ref'; Relative: 'a'; ExpectedValid: true; Expected: 'git:///a'),
    (Base: 'git://host/'; Relative: '//'; ExpectedValid: true; Expected: 'git://'),
    (Base: 'git://host/'; Relative: '//a'; ExpectedValid: true; Expected: 'git://a'),
    (Base: 'git://host/'; Relative: '///'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git://host/'; Relative: '////'; ExpectedValid: true; Expected: 'git:////'),
    (Base: 'git://host/'; Relative: '////..'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git://host/'; Relative: '////../..'; ExpectedValid: true; Expected: 'git:///'),
    (Base: 'git://host/'; Relative: '////../../..'; ExpectedValid: true; Expected: 'git:///'));
  { what belongs together for safety: scheme, host and port, without names and
    passwords }
  kOriginCases: array[0..9] of TPair = (
    (Input: 'http://www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'javascript:window.alert("hello,world");'; Expected: ''),
    (Input: 'http://user:pass@www.google.com:21/blah#baz'; Expected: 'http://www.google.com:21/'),
    (Input: 'http://user@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://:pass@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://:@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'filesystem:http://www.google.com/temp/foo?q#b'; Expected: 'http://www.google.com/'),
    (Input: 'filesystem:http://user:pass@google.com:21/blah#baz'; Expected: 'http://google.com:21/'),
    (Input: 'blob:null/guid-goes-here'; Expected: ''),
    (Input: 'blob:http://origin/guid-goes-here'; Expected: ''));
  { what the next page may learn about where the user came from }
  kReferrerCases: array[0..9] of TPair = (
    (Input: 'http://www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://user:pass@www.google.com:21/blah#baz'; Expected: 'http://www.google.com:21/blah'),
    (Input: 'http://user@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://:pass@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://:@www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'http://www.google.com/temp/foo?q#b'; Expected: 'http://www.google.com/temp/foo?q'),
    (Input: 'not a url'; Expected: ''),
    (Input: 'unknown-scheme://foo.html'; Expected: ''),
    (Input: 'file:///tmp/test.html'; Expected: ''),
    (Input: 'https://www.google.com'; Expected: 'https://www.google.com/'));
  { the same without everything behind the host }
  kEmptyPathCases: array[0..4] of TPair = (
    (Input: 'http://www.google.com'; Expected: 'http://www.google.com/'),
    (Input: 'javascript:window.alert("hello, world");'; Expected: ''),
    (Input: 'http://www.google.com/foo/bar.html?baz=22'; Expected: 'http://www.google.com/'),
    (Input: 'filesystem:http://www.google.com/temporary/bar.html?baz=22'; Expected: 'filesystem:http://www.google.com/temporary/'),
    (Input: 'filesystem:file:///temporary/bar.html?baz=22'; Expected: 'filesystem:file:///temporary/'));
  { without the last part of the path }
  kFilenameCases: array[0..26] of TPair = (
    (Input: 'https://www.google.com'; Expected: 'https://www.google.com/'),
    (Input: 'https://www.google.com/'; Expected: 'https://www.google.com/'),
    (Input: 'https://www.google.com/maps.htm'; Expected: 'https://www.google.com/'),
    (Input: 'https://www.google.com/maps/'; Expected: 'https://www.google.com/maps/'),
    (Input: 'https://www.google.com/index.html'; Expected: 'https://www.google.com/'),
    (Input: 'https://www.google.com/index.html?q=maps'; Expected: 'https://www.google.com/'),
    (Input: 'https://www.google.com/index.html#maps/'; Expected: 'https://www.google.com/'),
    (Input: 'https://foo:bar@www.google.com/maps.htm'; Expected: 'https://foo:bar@www.google.com/'),
    (Input: 'https://www.google.com/maps/au/index.html'; Expected: 'https://www.google.com/maps/au/'),
    (Input: 'https://www.google.com/maps/au/north'; Expected: 'https://www.google.com/maps/au/'),
    (Input: 'https://www.google.com/maps/au/north/'; Expected: 'https://www.google.com/maps/au/north/'),
    (Input: 'https://www.google.com/maps/au/index.html?q=maps#fragment/'; Expected: 'https://www.google.com/maps/au/'),
    (Input: 'http://www.google.com:8000/maps/au/index.html?q=maps#fragment/'; Expected: 'http://www.google.com:8000/maps/au/'),
    (Input: 'https://www.google.com/maps/au/north/?q=maps#fragment'; Expected: 'https://www.google.com/maps/au/north/'),
    (Input: 'https://www.google.com/maps/au/north?q=maps#fragment'; Expected: 'https://www.google.com/maps/au/'),
    (Input: 'filesystem:http://www.google.com/temporary/bar.html?baz=22'; Expected: 'filesystem:http://www.google.com/temporary/'),
    (Input: 'file:///temporary/bar.html?baz=22'; Expected: 'file:///temporary/'),
    (Input: 'ftp://foo/test/index.html'; Expected: 'ftp://foo/test/'),
    (Input: 'gopher://foo/test/index.html'; Expected: 'gopher://foo/test/'),
    (Input: 'ws://foo/test/index.html'; Expected: 'ws://foo/test/'),
    (Input: 'chrome://foo/bar.html'; Expected: 'chrome://foo/'),
    (Input: 'httpa://foo/test/index.html'; Expected: 'httpa://foo/test/'),
    (Input: 'blob:https://foo.bar/test/index.html'; Expected: ''),
    (Input: 'about:blank'; Expected: ''),
    (Input: 'data:foobar'; Expected: ''),
    (Input: 'scheme:opaque_data'; Expected: ''),
    (Input: 'foobar'; Expected: ''));
  { without what stands behind # }
  kRefCases: array[0..28] of TPair = (
    (Input: 'https://www.google.com/index.html'; Expected: 'https://www.google.com/index.html'),
    (Input: 'https://www.google.com/index.html#maps/'; Expected: 'https://www.google.com/index.html'),
    (Input: 'https://foo:bar@www.google.com/maps.htm'; Expected: 'https://foo:bar@www.google.com/maps.htm'),
    (Input: 'https://foo:bar@www.google.com/maps.htm#fragment'; Expected: 'https://foo:bar@www.google.com/maps.htm'),
    (Input: 'https://www.google.com/maps/au/index.html?q=maps'; Expected: 'https://www.google.com/maps/au/index.html?q=maps'),
    (Input: 'https://www.google.com/maps/au/index.html?q=maps#fragment/'; Expected: 'https://www.google.com/maps/au/index.html?q=maps'),
    (Input: 'http://www.google.com:8000/maps/au/index.html?q=maps'; Expected: 'http://www.google.com:8000/maps/au/index.html?q=maps'),
    (Input: 'http://www.google.com:8000/maps/au/index.html?q=maps#fragment/'; Expected: 'http://www.google.com:8000/maps/au/index.html?q=maps'),
    (Input: 'https://www.google.com/maps/au/north/?q=maps'; Expected: 'https://www.google.com/maps/au/north/?q=maps'),
    (Input: 'https://www.google.com/maps/au/north?q=maps#fragment'; Expected: 'https://www.google.com/maps/au/north?q=maps'),
    (Input: 'filesystem:http://www.google.com/temporary/bar.html?baz=22'; Expected: 'filesystem:http://www.google.com/temporary/bar.html?baz=22'),
    (Input: 'file:///temporary/bar.html?baz=22#fragment'; Expected: 'file:///temporary/bar.html?baz=22'),
    (Input: 'ftp://foo/test/index.html'; Expected: 'ftp://foo/test/index.html'),
    (Input: 'ftp://foo/test/index.html#fragment'; Expected: 'ftp://foo/test/index.html'),
    (Input: 'gopher://foo/test/index.html'; Expected: 'gopher://foo/test/index.html'),
    (Input: 'gopher://foo/test/index.html#fragment'; Expected: 'gopher://foo/test/index.html'),
    (Input: 'ws://foo/test/index.html'; Expected: 'ws://foo/test/index.html'),
    (Input: 'ws://foo/test/index.html#fragment'; Expected: 'ws://foo/test/index.html'),
    (Input: 'chrome://foo/bar.html'; Expected: 'chrome://foo/bar.html'),
    (Input: 'chrome://foo/bar.html#fragment'; Expected: 'chrome://foo/bar.html'),
    (Input: 'httpa://foo/test/index.html'; Expected: 'httpa://foo/test/index.html'),
    (Input: 'httpa://foo/test/index.html#fragment'; Expected: 'httpa://foo/test/index.html'),
    (Input: 'blob:https://foo.bar/test/index.html'; Expected: 'blob:https://foo.bar/test/index.html'),
    (Input: 'blob:https://foo.bar/test/index.html#fragment'; Expected: 'blob:https://foo.bar/test/index.html'),
    (Input: 'about:blank'; Expected: 'about:blank'),
    (Input: 'about:blank#ref'; Expected: 'about:blank'),
    (Input: 'data:foobar'; Expected: 'data:foobar'),
    (Input: 'scheme:opaque_data'; Expected: 'scheme:opaque_data'),
    (Input: 'foobar'; Expected: ''));
  { another host in an address of a kind that nobody knows }
  kReplaceHostCases: array[0..5] of TReplaceCase = (
    (Base: 'git:/'; Replacement: 'host'; Expected: 'git://host/'),
    (Base: 'git:/a'; Replacement: 'host'; Expected: 'git://host/a'),
    (Base: 'git://'; Replacement: 'host'; Expected: 'git://host'),
    (Base: 'git:///'; Replacement: 'host'; Expected: 'git://host/'),
    (Base: 'git://h/a'; Replacement: 'host'; Expected: 'git://host/a'),
    (Base: 'git://u:p@h:80/'; Replacement: ''; Expected: 'git:///'));
  { another path there; it must not look like a host }
  kReplacePathCases: array[0..7] of TReplaceCase = (
    (Base: 'git:/'; Replacement: 'a'; Expected: 'git:/a'),
    (Base: 'git:/'; Replacement: ''; Expected: 'git:/'),
    (Base: 'git:/'; Replacement: '//a'; Expected: 'git:/.//a'),
    (Base: 'git:/'; Replacement: '/.//a'; Expected: 'git:/.//a'),
    (Base: 'git://'; Replacement: 'a'; Expected: 'git:///a'),
    (Base: 'git:///'; Replacement: 'a'; Expected: 'git:///a'),
    (Base: 'git://host'; Replacement: 'a'; Expected: 'git://host/a'),
    (Base: 'git://host/b'; Replacement: 'a'; Expected: 'git://host/a'));
  { what is sent to the server; for an address within another, the inner one
    too }
  kPathCases: array[0..6] of TInnerCase = (
    (Input: 'http://www.google.com'; Expected: '/'; InnerExpected: nil),
    (Input: 'http://www.google.com/'; Expected: '/'; InnerExpected: nil),
    (Input: 'http://www.google.com/foo/bar.html?baz=22'; Expected: '/foo/bar.html?baz=22'; InnerExpected: nil),
    (Input: 'http://www.google.com/foo/bar.html#ref'; Expected: '/foo/bar.html'; InnerExpected: nil),
    (Input: 'http://www.google.com/foo/bar.html?query#ref'; Expected: '/foo/bar.html?query'; InnerExpected: nil),
    (Input: 'filesystem:http://www.google.com/temporary/foo/bar.html?query#ref'; Expected: '/foo/bar.html?query'; InnerExpected: '/temporary'),
    (Input: 'filesystem:http://www.google.com/temporary/foo/bar.html?query'; Expected: '/foo/bar.html?query'; InnerExpected: '/temporary'));
  { the port that is used if none is written }
  kPortTests: array[0..14] of TPortCase = (
    (Spec: 'http://www.google.com/'; ExpectedIntPort: 80),
    (Spec: 'http://www.google.com:80/'; ExpectedIntPort: 80),
    (Spec: 'http://www.google.com:443/'; ExpectedIntPort: 443),
    (Spec: 'https://www.google.com/'; ExpectedIntPort: 443),
    (Spec: 'https://www.google.com:443/'; ExpectedIntPort: 443),
    (Spec: 'https://www.google.com:80/'; ExpectedIntPort: 80),
    (Spec: 'ftp://www.google.com/'; ExpectedIntPort: 21),
    (Spec: 'ftp://www.google.com:21/'; ExpectedIntPort: 21),
    (Spec: 'ftp://www.google.com:80/'; ExpectedIntPort: 80),
    (Spec: 'file://www.google.com/'; ExpectedIntPort: PORT_UNSPECIFIED),
    (Spec: 'file://www.google.com:443/'; ExpectedIntPort: PORT_UNSPECIFIED),
    (Spec: 'data:www.google.com:90'; ExpectedIntPort: PORT_UNSPECIFIED),
    (Spec: 'data:www.google.com'; ExpectedIntPort: PORT_UNSPECIFIED),
    (Spec: 'filesystem:http://www.google.com:90/t/foo'; ExpectedIntPort: PORT_UNSPECIFIED),
    (Spec: 'filesystem:file:///t/foo'; ExpectedIntPort: PORT_UNSPECIFIED));
  { is the host a number instead of a name? }
  kIPTests: array[0..7] of TFlagCase = (
    (Spec: 'http://www.google.com/'; Expected: false),
    (Spec: 'http://192.168.9.1/'; Expected: true),
    (Spec: 'http://192.168.9.1.2/'; Expected: false),
    (Spec: 'http://192.168.m.1/'; Expected: false),
    (Spec: 'http://2001:db8::1/'; Expected: false),
    (Spec: 'http://[2001:db8::1]/'; Expected: true),
    (Spec: ''; Expected: false),
    (Spec: 'some random input!'; Expected: false));
  { the host with and without its square brackets }
  kHostCases: array[0..9] of THostCase = (
    (Input: 'http://www.google.com'; ExpectedHost: 'www.google.com'; ExpectedPlainHost: 'www.google.com'),
    (Input: 'http://[2001:db8::1]/'; ExpectedHost: '[2001:db8::1]'; ExpectedPlainHost: '2001:db8::1'),
    (Input: 'http://[::]/'; ExpectedHost: '[::]'; ExpectedPlainHost: '::'),
    (Input: 'http://[]/'; ExpectedHost: '[]'; ExpectedPlainHost: ''),
    (Input: 'http://[x]/'; ExpectedHost: '[x]'; ExpectedPlainHost: 'x'),
    (Input: 'http://[x/'; ExpectedHost: '[x'; ExpectedPlainHost: '[x'),
    (Input: 'http://x]/'; ExpectedHost: 'x]'; ExpectedPlainHost: 'x]'),
    (Input: 'http://[/'; ExpectedHost: '['; ExpectedPlainHost: '['),
    (Input: 'http://]/'; ExpectedHost: ']'; ExpectedPlainHost: ']'),
    (Input: ''; ExpectedHost: ''; ExpectedPlainHost: ''));
  { the port is wrong, but the parts can still be read }
  kInvalidCases: array[0..1] of TInvalidCase = (
    (Url: 'http:google.com:foo'; Spec: 'http://google.com:foo/'; Scheme: 'http'; Host: 'google.com'; Port: 'foo'; Path: '/'),
    (Url: 'https:google.com:foo'; Spec: 'https://google.com:foo/'; Scheme: 'https'; Host: 'google.com'; Port: 'foo'; Path: '/'));
  { all behind the scheme, without what stands behind # }
  kContentCases: array[0..12] of TPair = (
    (Input: 'null'; Expected: ''),
    (Input: 'not-a-standard-scheme:this is arbitrary content'; Expected: 'this is arbitrary content'),
    (Input: 'view-source:http://example.com/path'; Expected: 'http://example.com/path'),
    (Input: 'blob:http://example.com/GUID'; Expected: 'http://example.com/GUID'),
    (Input: 'blob:http://user:password@example.com/GUID'; Expected: 'http://user:password@example.com/GUID'),
    (Input: 'http://www.example.com/GUID#ref'; Expected: 'www.example.com/GUID'),
    (Input: 'http://me:secret@example.com/GUID/#ref'; Expected: 'me:secret@example.com/GUID/'),
    (Input: 'data:text/html,Question?<div style="color: #bad">idea</div>'; Expected: 'text/html,Question?%3Cdiv%20style=%22color:%20'),
    (Input: 'filesystem:http://example.com/path'; Expected: '/'),
    (Input: 'javascript:#'; Expected: '#'),
    (Input: 'javascript:alert(''#'');'; Expected: 'alert(''#'');'),
    (Input: 'blob://http://example.com/GUID'; Expected: 'http//example.com/GUID'),
    (Input: 'git://host/path#fragment'; Expected: 'host/path'));
  { the path of kinds that a browser does not take apart }
  kNonStandardPathCases: array[0..10] of TPair = (
    (Input: 'null'; Expected: ''),
    (Input: 'not-a-standard-scheme:this is arbitrary content'; Expected: 'this is arbitrary content'),
    (Input: 'view-source:http://example.com/path'; Expected: 'http://example.com/path'),
    (Input: 'blob:http://example.com/GUID'; Expected: 'http://example.com/GUID'),
    (Input: 'blob:http://user:password@example.com/GUID'; Expected: 'http://user:password@example.com/GUID'),
    (Input: 'http://www.example.com/GUID#ref'; Expected: '/GUID'),
    (Input: 'http://me:secret@example.com/GUID/#ref'; Expected: '/GUID/'),
    (Input: 'data:text/html,Question?<div style="color: #bad">idea</div>'; Expected: 'text/html,Question'),
    (Input: 'blob://http://example.com/GUID'; Expected: '//example.com/GUID'),
    (Input: 'git://host/path#fragment'; Expected: '/path'),
    (Input: 'filesystem:http://example.com/path'; Expected: '/'));
  { are they the same, whatever stands behind #? }
  kEqualCases: array[0..21] of TEqualCase = (
    (UrlA: 'http://a.com'; UrlB: 'http://a.com'; AreEqual: true),
    (UrlA: 'http://a.com'; UrlB: 'http://b.com'; AreEqual: false),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://a.com#foo'; AreEqual: true),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://b.com#foo'; AreEqual: false),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://a.com#bar'; AreEqual: true),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://b.com#bar'; AreEqual: false),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://a.com'; AreEqual: true),
    (UrlA: 'http://a.com#foo'; UrlB: 'http://b.com'; AreEqual: false),
    (UrlA: 'http://a.com#'; UrlB: 'http://a.com#'; AreEqual: true),
    (UrlA: 'http://a.com#'; UrlB: 'http://a.com'; AreEqual: true),
    (UrlA: 'http://aaa'; UrlB: 'http://aab'; AreEqual: false),
    (UrlA: 'http://aaa#foo'; UrlB: 'http://aab#foo'; AreEqual: false),
    (UrlA: 'http://123#a'; UrlB: 'http://123456#a'; AreEqual: false),
    (UrlA: 'blob:http://a.com#foo'; UrlB: 'blob:http://a.com#foo'; AreEqual: true),
    (UrlA: 'blob:http://a.com#foo'; UrlB: 'blob:http://a.com#bar'; AreEqual: true),
    (UrlA: 'blob:http://a.com#foo'; UrlB: 'blob:http://b.com#bar'; AreEqual: false),
    (UrlA: 'filesystem:http://a.com#foo'; UrlB: 'filesystem:http://a.com#foo'; AreEqual: true),
    (UrlA: 'filesystem:http://a.com#foo'; UrlB: 'filesystem:http://a.com#bar'; AreEqual: true),
    (UrlA: 'filesystem:http://a.com#foo'; UrlB: 'filesystem:http://b.com#bar'; AreEqual: false),
    (UrlA: 'data:text/html,a#foo'; UrlB: 'data:text/html,a#bar'; AreEqual: true),
    (UrlA: 'data:text/html,a#foo'; UrlB: 'data:text/html,a#foo'; AreEqual: true),
    (UrlA: 'data:text/html,a#foo'; UrlB: 'data:text/html,b#foo'; AreEqual: false));
  { addresses that are good, and those that are not }
  kValid: array[0..10] of PAnsiChar = (
    'http://google.com',
    'unknown://google.com',
    'http://user:pass@google.com',
    'http://google.com:12345',
    'http://google.com:0',
    'http://google.com/path',
    'http://google.com//path',
    'http://google.com?k=v#fragment',
    'http://user:pass@google.com:12345/path?k=v#fragment',
    'http:/path',
    'http:path');
  kInvalid: array[0..7] of PAnsiChar = (
    'http://?k=v',
    'http:://google.com',
    'http//google.com',
    'http://google.com:12three45',
    'file://server:123',
    'file://server:0',
    '://google.com',
    'path');

{ the address as it is written afterwards, even if it is wrong }
function TypesTestCase(const Src: TStringView): RawByteString;
begin
  Result := GURL(Src).PossiblyInvalidSpec;
end;

{ the usual kinds are forgiving about slashes, and unknown ones are not }
procedure TestTypes;
begin
  EXPECT_EQ(SV('something:///HOSTNAME.com/'), TypesTestCase(SV('something:///HOSTNAME.com/')));
  EXPECT_EQ(SV('http://hostname.com/'), TypesTestCase(SV('http:HOSTNAME.com')));
  EXPECT_EQ(SV('http://hostname.com/'), TypesTestCase(SV('http:/HOSTNAME.com')));
  EXPECT_EQ(SV('http://hostname.com/'), TypesTestCase(SV('http://HOSTNAME.com')));
  EXPECT_EQ(SV('http://hostname.com/'), TypesTestCase(SV('http:///HOSTNAME.com')));
{$ifdef WINDOWS}
  { Windows also takes a path of its own }
  EXPECT_EQ(SV('file:///C:/foo.txt'), TypesTestCase(SV('c:\foo.txt')));
  EXPECT_EQ(SV('file:///Z:/foo.txt'), TypesTestCase(SV('Z|foo.txt')));
  EXPECT_EQ(SV('file://server/foo.txt'), TypesTestCase(SV('\\server\foo.txt')));
  EXPECT_EQ(SV('file://server/foo.txt'), TypesTestCase(SV('//server/foo.txt')));
{$endif}
end;

{ each part of an address by itself }
procedure TestComponents;
var EmptyUrl, Url, UrlSpecialPass, UrlPathCollapse, UrlIdna, UrlNonAscii, UrlPercentEscaped: TGURL;
begin
  EmptyUrl := GURL(u(''));
  EXPECT_TRUE(EmptyUrl.IsEmpty);
  EXPECT_FALSE(EmptyUrl.IsValid);
  Url := GURL(u('http://user:pass@google.com:99/foo;bar?q=a#ref'));
  EXPECT_FALSE(Url.IsEmpty);
  EXPECT_TRUE(Url.IsValid);
  EXPECT_TRUE(Url.SchemeIs('http'));
  EXPECT_FALSE(Url.SchemeIsFile);
  EXPECT_EQ(SV('http://user:pass@google.com:99/foo;bar?q=a#ref'), Url.Spec);
  EXPECT_EQ(SV('http'), Url.Scheme);
  EXPECT_EQ(SV('user'), Url.Username);
  EXPECT_EQ(SV('pass'), Url.Password);
  EXPECT_EQ(SV('google.com'), Url.Host);
  EXPECT_EQ(SV('99'), Url.Port);
  EXPECT_EQ(99, Url.IntPort);
  EXPECT_EQ(SV('/foo;bar'), Url.Path);
  EXPECT_EQ(SV('q=a'), Url.Query);
  EXPECT_EQ(SV('ref'), Url.Ref);
  { signs in a password that would mean something else are written as numbers }
  UrlSpecialPass := GURL(SV('http://user:%40!$&''()*+,;=:@google.com:12345'));
  EXPECT_TRUE(UrlSpecialPass.IsValid);
  EXPECT_EQ(SV('%40!$&%27()*+,%3B%3D%3A'), UrlSpecialPass.Password);
  EXPECT_EQ(SV('google.com'), UrlSpecialPass.Host);
  EXPECT_EQ(SV('12345'), UrlSpecialPass.Port);
  { the dots in the path are worked out }
  UrlPathCollapse := GURL(SV('http://example.com/a/./b/c/d/../../e'));
  EXPECT_EQ(SV('/a/b/e'), UrlPathCollapse.Path);
  { a host with an umlaut is written as the network needs it }
  UrlIdna := GURL(SV('http://B'#$C3#$BC'cher.exAMple/'));
  EXPECT_EQ(SV('xn--bcher-kva.example'), UrlIdna.Host);
  { other letters are written as numbers }
  UrlNonAscii := GURL(SV('http://example.com/foo/a'#$CE#$B2'c%2Etxt?q=r'#$F0#$9F#$99#$82's'));
  EXPECT_EQ(SV('/foo/a%CE%B2c%2Etxt'), UrlNonAscii.Path);
  EXPECT_EQ(SV('q=r%F0%9F%99%82s'), UrlNonAscii.Query);
  { what was written as a number stays so, but for the dots }
  UrlPercentEscaped := GURL(SV('http://example.com/a/./%2e/i%2E%2F%2fj?q=r%2Es'));
  EXPECT_EQ(SV('/a/i%2E%2F%2fj'), UrlPercentEscaped.Path);
  EXPECT_EQ(SV('q=r%2Es'), UrlPercentEscaped.Query);
end;

{ one that was never given an address }
procedure TestEmpty;
var Url: TGURL;
begin
  Url := GURL;
  EXPECT_FALSE(Url.IsValid);
  EXPECT_EQ(SV(''), Url.Spec);
  EXPECT_EQ(SV(''), Url.Scheme);
  EXPECT_EQ(SV(''), Url.Username);
  EXPECT_EQ(SV(''), Url.Password);
  EXPECT_EQ(SV(''), Url.Host);
  EXPECT_EQ(SV(''), Url.Port);
  EXPECT_EQ(PORT_UNSPECIFIED, Url.IntPort);
  EXPECT_EQ(SV(''), Url.Path);
  EXPECT_EQ(SV(''), Url.Query);
  EXPECT_EQ(SV(''), Url.Ref);
end;

{ a copy has all parts, also that of a wrong one }
procedure TestCopy;
var Url, Url2, Invalid, Invalid2: TGURL;
begin
  Url := GURL(u('http://user:pass@google.com:99/foo;bar?q=a#ref'));
  Url2 := Url;
  EXPECT_TRUE(Url2.IsValid);
  EXPECT_EQ(SV('http://user:pass@google.com:99/foo;bar?q=a#ref'), Url2.Spec);
  EXPECT_EQ(SV('http'), Url2.Scheme);
  EXPECT_EQ(SV('user'), Url2.Username);
  EXPECT_EQ(SV('pass'), Url2.Password);
  EXPECT_EQ(SV('google.com'), Url2.Host);
  EXPECT_EQ(SV('99'), Url2.Port);
  EXPECT_EQ(99, Url2.IntPort);
  EXPECT_EQ(SV('/foo;bar'), Url2.Path);
  EXPECT_EQ(SV('q=a'), Url2.Query);
  EXPECT_EQ(SV('ref'), Url2.Ref);
  Invalid := GURL;
  Invalid2 := Invalid;
  EXPECT_FALSE(Invalid2.IsValid);
  EXPECT_EQ(SV(''), Invalid2.Spec);
  EXPECT_EQ(SV(''), Invalid2.Scheme);
  EXPECT_EQ(SV(''), Invalid2.Username);
  EXPECT_EQ(SV(''), Invalid2.Password);
  EXPECT_EQ(SV(''), Invalid2.Host);
  EXPECT_EQ(SV(''), Invalid2.Port);
  EXPECT_EQ(PORT_UNSPECIFIED, Invalid2.IntPort);
  EXPECT_EQ(SV(''), Invalid2.Path);
  EXPECT_EQ(SV(''), Invalid2.Query);
  EXPECT_EQ(SV(''), Invalid2.Ref);
end;

{ the same if something was there before }
procedure TestAssign;
var Url, Url2, Invalid, Invalid2: TGURL;
begin
  Url := GURL(u('http://user:pass@google.com:99/foo;bar?q=a#ref'));
  Url2 := GURL;
  Url2 := Url;
  EXPECT_TRUE(Url2.IsValid);
  EXPECT_EQ(SV('http://user:pass@google.com:99/foo;bar?q=a#ref'), Url2.Spec);
  EXPECT_EQ(SV('http'), Url2.Scheme);
  EXPECT_EQ(SV('user'), Url2.Username);
  EXPECT_EQ(SV('pass'), Url2.Password);
  EXPECT_EQ(SV('google.com'), Url2.Host);
  EXPECT_EQ(SV('99'), Url2.Port);
  EXPECT_EQ(99, Url2.IntPort);
  EXPECT_EQ(SV('/foo;bar'), Url2.Path);
  EXPECT_EQ(SV('q=a'), Url2.Query);
  EXPECT_EQ(SV('ref'), Url2.Ref);
  Invalid := GURL;
  Invalid2 := GURL;
  Invalid2 := Invalid;
  EXPECT_FALSE(Invalid2.IsValid);
  EXPECT_EQ(SV(''), Invalid2.Spec);
  EXPECT_EQ(SV(''), Invalid2.Scheme);
  EXPECT_EQ(SV(''), Invalid2.Username);
  EXPECT_EQ(SV(''), Invalid2.Password);
  EXPECT_EQ(SV(''), Invalid2.Host);
  EXPECT_EQ(SV(''), Invalid2.Port);
  EXPECT_EQ(PORT_UNSPECIFIED, Invalid2.IntPort);
  EXPECT_EQ(SV(''), Invalid2.Path);
  EXPECT_EQ(SV(''), Invalid2.Query);
  EXPECT_EQ(SV(''), Invalid2.Ref);
end;

procedure TestSelfAssign;
var A: TGURL;
begin
  A := GURL('filesystem:http://example.com/temporary/');
  A := A;
  { with what a function makes of it, too }
  A := A.Resolve(SV('.'));
  EXPECT_EQ(SV('filesystem:http://example.com/temporary/'), A.Spec);
  EXPECT_EQ(SV('example.com'), A.InnerUrl.Host);
end;

{ with an address in the address, which must be copied too }
procedure TestCopyFileSystem;
var Url, Url2, Inner: TGURL;
begin
  Url := GURL(u('filesystem:https://user:pass@google.com:99/t/foo;bar?q=a#ref'));
  Url2 := Url;
  EXPECT_TRUE(Url2.IsValid);
  EXPECT_EQ(SV('filesystem:https://google.com:99/t/foo;bar?q=a#ref'), Url2.Spec);
  EXPECT_EQ(SV('filesystem'), Url2.Scheme);
  EXPECT_EQ(SV(''), Url2.Username);
  EXPECT_EQ(SV(''), Url2.Password);
  EXPECT_EQ(SV(''), Url2.Host);
  EXPECT_EQ(SV(''), Url2.Port);
  EXPECT_EQ(PORT_UNSPECIFIED, Url2.IntPort);
  EXPECT_EQ(SV('/foo;bar'), Url2.Path);
  EXPECT_EQ(SV('q=a'), Url2.Query);
  EXPECT_EQ(SV('ref'), Url2.Ref);
  Inner := Url2.InnerUrl;
  EXPECT_TRUE(Url2.HasInnerUrl);
  EXPECT_EQ(SV('https'), Inner.Scheme);
  EXPECT_EQ(SV(''), Inner.Username);
  EXPECT_EQ(SV(''), Inner.Password);
  EXPECT_EQ(SV('google.com'), Inner.Host);
  EXPECT_EQ(SV('99'), Inner.Port);
  EXPECT_EQ(99, Inner.IntPort);
  EXPECT_EQ(SV('/t'), Inner.Path);
  EXPECT_EQ(SV(''), Inner.Query);
  EXPECT_EQ(SV(''), Inner.Ref);
end;

{ the two lists from above }
procedure TestIsValid;
var C: PAnsiChar;
begin
  for C in kValid do EXPECT_TRUE(GURL(Z(C)).IsValid, C);
  for C in kInvalid do EXPECT_FALSE(GURL(Z(C)).IsValid, C);
end;

{ too many slashes in front of the host do no harm }
procedure TestExtraSlashesBeforeAuthority;
var Url: TGURL;
begin
  Url := GURL(SV('http:///host'));
  EXPECT_EQ(SV('host'), Url.Host);
  EXPECT_EQ(SV('/'), Url.Path);
end;

{ a wrong address still has parts }
procedure TestComponentGettersWorkEvenForInvalidURL;
var
  C: TInvalidCase;
  A: TGURL;
begin
  for C in kInvalidCases do
  begin
    A := GURL(Z(C.Url));
    EXPECT_FALSE(A.IsValid);
    EXPECT_EQ(Z(C.Spec), A.PossiblyInvalidSpec);
    EXPECT_EQ(Z(C.Scheme), A.Scheme);
    EXPECT_EQ(SV(''), A.Username);
    EXPECT_EQ(SV(''), A.Password);
    EXPECT_EQ(Z(C.Host), A.Host);
    EXPECT_EQ(Z(C.Port), A.Port);
    EXPECT_EQ(PORT_INVALID, A.IntPort);
    EXPECT_EQ(Z(C.Path), A.Path);
    EXPECT_EQ(SV(''), A.Query);
    EXPECT_EQ(SV(''), A.Ref);
  end;
end;

{ the list from above, once in UTF-8 and once in UTF-16 }
procedure TestResolve;
var
  C: TResolveCase;
  Input, Output: TGURL;
begin
  for C in kResolveCases do
  begin
    Input := GURL(Z(C.Base));
    Output := Input.Resolve(Z(C.Relative));
    EXPECT_EQ(C.ExpectedValid, Output.IsValid, C.Expected);
    EXPECT_EQ(Z(C.Expected), Output.Spec);
    EXPECT_EQ(Output.SchemeIsFileSystem, Output.HasInnerUrl, C.Expected);
    { the same in UTF-16 }
    Input := GURL(UTF8ToUTF16(Z(C.Base)));
    Output := Input.Resolve(SV(UTF8ToUTF16(Z(C.Relative))));
    EXPECT_EQ(C.ExpectedValid, Output.IsValid, C.Expected);
    EXPECT_EQ(Z(C.Expected), Output.Spec);
    EXPECT_EQ(Output.SchemeIsFileSystem, Output.HasInnerUrl, C.Expected);
  end;
end;

{ from here on each test goes through one of the lists }
procedure TestGetOrigin;
var C: TPair;
begin
  for C in kOriginCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).DeprecatedGetOriginAsURL.Spec);
end;

procedure TestGetAsReferrer;
var C: TPair;
begin
  for C in kReferrerCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).GetAsReferrer.Spec);
end;

procedure TestGetWithEmptyPath;
var C: TPair;
begin
  for C in kEmptyPathCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).GetWithEmptyPath.Spec);
end;

procedure TestGetWithoutFilename;
var C: TPair;
begin
  for C in kFilenameCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).GetWithoutFilename.Spec);
end;

procedure TestGetWithoutRef;
var C: TPair;
begin
  for C in kRefCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).GetWithoutRef.Spec);
end;

{ some parts are replaced or taken out, and the rest stays }
procedure TestReplacements;
var
  C: TReplaceCase;
  R: TReplacements;

  { what Base becomes with R, which is empty again after that }
  procedure Check(const Base, Expected: RawByteString);
  var Output: TGURL;
  begin
    Output := GURL(Base).ReplaceComponents(R);
    EXPECT_EQ(Expected, Output.Spec);
    EXPECT_EQ(Output.SchemeIsFileSystem, Output.HasInnerUrl, Expected);
    if Output.SchemeIsFileSystem then EXPECT_EQ(Expected, Output.InnerUrl.Spec);
    R := Default(TReplacements);
  end;

begin
  R.SetPathStr(SV('/'));
  R.ClearQuery;
  R.ClearRef;
  Check('http://www.google.com/foo/bar.html?foo#bar', 'http://www.google.com/');

  R.SetSchemeStr(SV('http'));
  R.SetHostStr(SV('www.google.com'));
  R.SetPortStr(SV('99'));
  R.SetPathStr(SV('/foo'));
  R.SetQueryStr(SV('search'));
  R.SetRefStr(SV('ref'));
  Check('file:///C:/foo/bar.txt', 'http://www.google.com:99/foo?search#ref');

{$ifdef WINDOWS}
  R.SetSchemeStr(SV('file'));
  R.ClearUsername;
  R.ClearPassword;
  R.ClearHost;
  R.ClearPort;
  R.SetPathStr(SV('c:\'));
  R.ClearQuery;
  R.ClearRef;
  Check('http://www.google.com/foo/bar.html?foo#bar', 'file:///C:/');
{$endif}

  R.SetPathStr(SV('/'));
  R.ClearQuery;
  R.ClearRef;
  Check('filesystem:http://www.google.com/foo/bar.html?foo#bar', 'filesystem:http://www.google.com/foo/');

  { lengthens the address }
  R.SetPathStr(SV('bar.html'));
  R.SetQueryStr(SV('foo'));
  R.SetRefStr(SV('bar'));
  Check('filesystem:http://www.google.com/foo/', 'filesystem:http://www.google.com/foo/bar.html?foo#bar');

  { not special ones }
  R.SetPathStr(SV('b'));
  Check('steam:a', 'steam:b');

  R.SetHostStr(SV('b1'));
  R.SetPortStr(SV('99'));
  R.SetPathStr(SV('b2'));
  R.SetQueryStr(SV('b3=b4'));
  R.SetRefStr(SV('b5'));
  Check('git://a1/a2?a3=a4#a5', 'git://b1:99/b2?b3=b4#b5');

  { where there is no Host, there is no user, password or Port }
  R.SetUsernameStr(SV('x'));
  Check('git:///', 'git:///');
  R.SetPasswordStr(SV('x'));
  Check('git:///', 'git:///');
  R.SetPortStr(SV('80'));
  Check('git:///', 'git:///');

  for C in kReplaceHostCases do
  begin
    R.SetHostStr(Z(C.Replacement));
    EXPECT_EQ(Z(C.Expected), GURL(Z(C.Base)).ReplaceComponents(R).Spec);
  end;
  R := Default(TReplacements);
  for C in kReplacePathCases do
  begin
    R.SetPathStr(Z(C.Replacement));
    EXPECT_EQ(Z(C.Expected), GURL(Z(C.Base)).ReplaceComponents(R).Spec);
  end;
end;

{ the space at the end stays when the part behind # is taken out }
procedure TestClearFragmentOnDataUrl;
var
  Url, UrlNoRef, ImportUrl, ReparsedUrl: TGURL;
  Repl: TReplacements;
begin
  Url := GURL(SV(' data: one # two '));
  EXPECT_TRUE(Url.IsValid);
  EXPECT_EQ(SV('data: one #%20two'), Url.Spec);
  repl.ClearRef;
  UrlNoRef := Url.ReplaceComponents(repl);
  EXPECT_TRUE(UrlNoRef.IsValid);
  EXPECT_EQ(SV('data: one '), UrlNoRef.Spec);
  { made of its parts, as another process gets it }
  ImportUrl := TGURL.Create(UrlNoRef.Spec, UrlNoRef.ParsedForPossiblyInvalidSpec, UrlNoRef.IsValid);
  EXPECT_TRUE(ImportUrl.IsValid);
  EXPECT_TRUE(UrlNoRef = ImportUrl);
  EXPECT_EQ(SV('data: one '), ImportUrl.Spec);
  EXPECT_EQ(SV(' one '), ImportUrl.Path);
  { read again it loses the space, so it is another address }
  ReparsedUrl := GURL(UrlNoRef.Spec);
  EXPECT_TRUE(ReparsedUrl.IsValid);
  EXPECT_EQ(SV('data: one'), ReparsedUrl.Spec);
end;

{ with the query, but without what stands behind # }
procedure TestPathForRequest;
var
  C: TInnerCase;
  A, Inner: TGURL;
begin
  for C in kPathCases do
  begin
    A := GURL(Z(C.Input));
    EXPECT_EQ(Z(C.Expected), A.PathForRequest);
    EXPECT_EQ(Z(C.Expected), A.PathForRequestPiece);
    EXPECT_EQ(C.InnerExpected = nil, not A.HasInnerUrl);
    if A.HasInnerUrl and (C.InnerExpected <> nil) then
    begin
      Inner := A.InnerUrl;
      EXPECT_EQ(Z(C.InnerExpected), Inner.PathForRequest);
      EXPECT_EQ(Z(C.InnerExpected), Inner.PathForRequestPiece);
    end;
  end;
end;

procedure TestEffectiveIntPort;
var C: TPortCase;
begin
  for C in kPortTests do EXPECT_EQ(C.ExpectedIntPort, GURL(Z(C.Spec)).EffectiveIntPort, C.Spec);
end;

procedure TestIPAddress;
var C: TFlagCase;
begin
  for C in kIPTests do EXPECT_EQ(C.Expected, GURL(Z(C.Spec)).HostIsIPAddress, C.Spec);
end;

procedure TestHostNoBrackets;
var
  C: THostCase;
  A: TGURL;
begin
  for C in kHostCases do
  begin
    A := GURL(Z(C.Input));
    EXPECT_EQ(Z(C.ExpectedHost), A.Host);
    EXPECT_EQ(Z(C.ExpectedPlainHost), A.HostNoBrackets);
    EXPECT_EQ(Z(C.ExpectedPlainHost), A.HostNoBracketsPiece);
  end;
end;

{ is it this host, or one that belongs to it? }
procedure TestDomainIs;
var Url1, Url2, Url3, Url4, Url5, InvalidUrl, UrlWithEscapeChars: TGURL;
begin
  Url1 := GURL(SV('http://google.com/foo'));
  EXPECT_TRUE(Url1.DomainIs(SV('google.com')));
  Url2 := GURL(SV('http://www.google.com:99/foo'));
  EXPECT_TRUE(Url2.DomainIs(SV('google.com')));
  Url3 := GURL(SV('http://www.google.com.cn/foo'));
  EXPECT_FALSE(Url3.DomainIs(SV('google.com')));
  Url4 := GURL(SV('http://www.iamnotgoogle.com/foo'));
  EXPECT_FALSE(Url4.DomainIs(SV('google.com')));
  { the question must be in small letters }
  Url5 := GURL(SV('http://www.google.com/foo'));
  EXPECT_FALSE(Url5.DomainIs(SV('Google.com')));
  InvalidUrl := GURL(SV('google.com'));
  EXPECT_FALSE(InvalidUrl.IsValid);
  EXPECT_FALSE(InvalidUrl.DomainIs(SV('google.com')));
  { signs that are allowed, although they look odd }
  UrlWithEscapeChars := GURL(SV('https://www.,.test'));
  EXPECT_TRUE(UrlWithEscapeChars.IsValid);
  EXPECT_EQ(UrlWithEscapeChars.Host, SV('www.,.test'));
  EXPECT_TRUE(UrlWithEscapeChars.DomainIs(SV(',.test')));
end;

{ a dot at the end means the same host, but only one }
procedure TestDomainIsTerminatingDotBehavior;
var UrlWithDot, UrlWithoutDot, UrlWithTwoDots: TGURL;
begin
  UrlWithDot := GURL(SV('http://www.google.com./foo'));
  EXPECT_TRUE(UrlWithDot.DomainIs(SV('google.com')));
  EXPECT_TRUE(UrlWithDot.DomainIs(SV('google.com.')));
  EXPECT_TRUE(UrlWithDot.DomainIs(SV('.com')));
  EXPECT_TRUE(UrlWithDot.DomainIs(SV('.com.')));
  UrlWithoutDot := GURL(SV('http://google.com/foo'));
  EXPECT_FALSE(UrlWithoutDot.DomainIs(SV('google.com.')));
  UrlWithTwoDots := GURL(SV('http://www.google.com../foo'));
  EXPECT_FALSE(UrlWithTwoDots.DomainIs(SV('google.com')));
end;

{ the inner address counts }
procedure TestDomainIsWithFilesystemScheme;
var Url1, Url2: TGURL;
begin
  Url1 := GURL(SV('filesystem:http://www.google.com:99/foo/'));
  EXPECT_TRUE(Url1.DomainIs(SV('google.com')));
  Url2 := GURL(SV('filesystem:http://www.iamnotgoogle.com/foo/'));
  EXPECT_FALSE(Url2.DomainIs(SV('google.com')));
end;

{ line ends and tabulators are left out }
procedure TestNewlines;
var Url1, Url2, Url3, Url4: TGURL;
begin
  Url1 := GURL(SV(' '#9' ht'#10'tp://'#9'www.goo'#13'gle.com/as'#10'df '#10' '));
  EXPECT_EQ(SV('http://www.google.com/asdf'), Url1.Spec);
  EXPECT_FALSE(Url1.ParsedForPossiblyInvalidSpec.PotentiallyDanglingMarkup);
  Url2 := Url1.Resolve(SV(' '#10' /fo'#9'o'#13' '));
  EXPECT_EQ(SV('http://www.google.com/foo'), Url2.Spec);
  EXPECT_FALSE(Url2.ParsedForPossiblyInvalidSpec.PotentiallyDanglingMarkup);
  { with a line end and a < it could be text that a page did not mean to send }
  Url3 := GURL(SV(' '#9' ht'#10'tp://'#9'www.goo'#13'gle.com/as'#10'df< '#10' '));
  EXPECT_EQ(SV('http://www.google.com/asdf%3C'), Url3.Spec);
  EXPECT_TRUE(Url3.ParsedForPossiblyInvalidSpec.PotentiallyDanglingMarkup);
  Url4 := Url1.Resolve(SV(' '#10' /fo'#9'o<'#13' '));
  EXPECT_EQ(SV('http://www.google.com/foo%3C'), Url4.Spec);
  EXPECT_TRUE(Url4.ParsedForPossiblyInvalidSpec.PotentiallyDanglingMarkup);
end;

{ only the kinds that are known to have a host }
procedure TestIsStandard;
var A, B, C, D: TGURL;
begin
  a := GURL(SV('http:foo/bar'));
  EXPECT_TRUE(a.IsStandard);
  b := GURL(SV('foo:bar/baz'));
  EXPECT_FALSE(b.IsStandard);
  c := GURL(SV('foo://bar/baz'));
  EXPECT_FALSE(c.IsStandard);
  d := GURL(SV('cid:bar@baz'));
  EXPECT_FALSE(d.IsStandard);
end;

{ is it a web page? }
procedure TestSchemeIsHTTPOrHTTPS;
begin
  EXPECT_TRUE(GURL(SV('http://bar/')).SchemeIsHTTPOrHTTPS);
  EXPECT_TRUE(GURL(SV('HTTPS://BAR')).SchemeIsHTTPOrHTTPS);
  EXPECT_FALSE(GURL(SV('ftp://bar/')).SchemeIsHTTPOrHTTPS);
end;

{ what is known about the scheme must go along }
procedure TestSchemeIsHTTPOrHTTPSAfterSwap;
var Url1, Url2: TGURL;
begin
  Url1 := GURL(SV('http://example.com'));
  Url2 := GURL(SV('ftp://example.com'));
  EXPECT_TRUE(Url1.SchemeIsHTTPOrHTTPS);
  EXPECT_FALSE(Url2.SchemeIsHTTPOrHTTPS);
  Url1.Swap(Url2);
  EXPECT_FALSE(Url1.SchemeIsHTTPOrHTTPS);
  EXPECT_TRUE(Url2.SchemeIsHTTPOrHTTPS);
end;

{ it must be found out again }
procedure TestSchemeIsHTTPOrHTTPSAfterReplaceComponents;
var
  Url, NewUrl: TGURL;
  Replacements: TReplacements;
begin
  Url := GURL(SV('http://example.com'));
  EXPECT_TRUE(Url.SchemeIsHTTPOrHTTPS);
  Replacements.SetSchemeStr(SV('ftp'));
  NewUrl := Url.ReplaceComponents(Replacements);
  EXPECT_FALSE(NewUrl.SchemeIsHTTPOrHTTPS);
end;

{ the new address has its own }
procedure TestSchemeIsHTTPOrHTTPSAfterResolve;
var Url, NewUrl, NewUrl2: TGURL;
begin
  Url := GURL(SV('http://example.com/foo'));
  EXPECT_TRUE(Url.SchemeIsHTTPOrHTTPS);
  NewUrl := Url.Resolve(SV('bar'));
  EXPECT_TRUE(NewUrl.SchemeIsHTTPOrHTTPS);
  NewUrl2 := Url.Resolve(SV('ftp://elsewhere.com'));
  EXPECT_FALSE(NewUrl2.SchemeIsHTTPOrHTTPS);
end;

{ for connections that stay open }
procedure TestSchemeIsWSOrWSS;
begin
  EXPECT_TRUE(GURL(SV('WS://BAR/')).SchemeIsWSOrWSS);
  EXPECT_TRUE(GURL(SV('wss://bar/')).SchemeIsWSOrWSS);
  EXPECT_FALSE(GURL(SV('http://bar/')).SchemeIsWSOrWSS);
end;

{ are they encrypted? }
procedure TestSchemeIsCryptographic;
begin
  EXPECT_TRUE(GURL(SV('https://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_TRUE(GURL(SV('HTTPS://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_TRUE(GURL(SV('HtTpS://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_TRUE(GURL(SV('wss://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_TRUE(GURL(SV('WSS://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_TRUE(GURL(SV('WsS://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_FALSE(GURL(SV('http://foo.bar.com/')).SchemeIsCryptographic);
  EXPECT_FALSE(GURL(SV('ws://foo.bar.com/')).SchemeIsCryptographic);
end;

{ the same for the name alone }
procedure TestSchemeIsCryptographicStatic;
begin
  EXPECT_TRUE(TGURL.SchemeIsCryptographic('https'));
  EXPECT_TRUE(TGURL.SchemeIsCryptographic('wss'));
  EXPECT_FALSE(TGURL.SchemeIsCryptographic('http'));
  EXPECT_FALSE(TGURL.SchemeIsCryptographic('ws'));
  EXPECT_FALSE(TGURL.SchemeIsCryptographic('ftp'));
end;

procedure TestSchemeIsBlob;
begin
  EXPECT_TRUE(GURL(SV('BLOB://BAR/')).SchemeIsBlob);
  EXPECT_TRUE(GURL(SV('blob://bar/')).SchemeIsBlob);
  EXPECT_FALSE(GURL(SV('http://bar/')).SchemeIsBlob);
end;

{ what comes without the network, but not from a file }
procedure TestSchemeIsLocal;
begin
  EXPECT_TRUE(GURL(SV('BLOB://BAR/')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('blob://bar/')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('DATA:TEXT/HTML,BAR')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('data:text/html,bar')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('ABOUT:BAR')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('about:bar')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('FILESYSTEM:HTTP://FOO.EXAMPLE/BAR')).SchemeIsLocal);
  EXPECT_TRUE(GURL(SV('filesystem:http://foo.example/bar')).SchemeIsLocal);
  EXPECT_FALSE(GURL(SV('http://bar/')).SchemeIsLocal);
  EXPECT_FALSE(GURL(SV('file:///bar')).SchemeIsLocal);
end;

procedure TestContentForNonStandardURLs;
var
  C: TPair;
  A: TGURL;
begin
  for C in kContentCases do
  begin
    A := GURL(Z(C.Input));
    EXPECT_EQ(Z(C.Expected), A.GetContent, C.Input);
    EXPECT_EQ(Z(C.Expected), A.GetContentPiece, C.Input);
  end;
end;

procedure TestPathForNonStandardURLs;
var C: TPair;
begin
  for C in kNonStandardPathCases do EXPECT_EQ(Z(C.Expected), GURL(Z(C.Input)).Path, C.Input);
end;

procedure TestEqualsIgnoringRef;
var C: TEqualCase;
begin
  for C in kEqualCases do
  begin
    EXPECT_EQ(C.AreEqual, GURL(Z(C.UrlA)).EqualsIgnoringRef(GURL(Z(C.UrlB))), C.UrlA + ' ' + C.UrlB);
    EXPECT_EQ(C.AreEqual, GURL(Z(C.UrlB)).EqualsIgnoringRef(GURL(Z(C.UrlA))), C.UrlB + ' ' + C.UrlA);
  end;
end;

{ a wrong name is written with the sign for a wrong character }
procedure TestInvalidHost;
var Url: TGURL;
begin
  Url := GURL(SV('http://%T%Ae'));
  EXPECT_FALSE(Url.IsValid);
  EXPECT_TRUE(Url.SchemeIs(kHttpScheme));
  EXPECT_EQ(Url.Host, SV('%25t%EF%BF%BD'));
end;

procedure TestPortZero;
var
  PortZeroUrl, DefaultPort: TGURL;
  Tuple: TSchemeHostPort;
  ResolvedOrigin: TOrigin;
begin
  PortZeroUrl := GURL('http://127.0.0.1:0/blah');
  { a Port of 0 is one like any other in an address }
  EXPECT_TRUE(PortZeroUrl.IsValid);
  EXPECT_EQ(SV('0'), PortZeroUrl.Port);
  EXPECT_EQ(SV('127.0.0.1'), PortZeroUrl.Host);
  EXPECT_EQ(SV('http'), PortZeroUrl.Scheme);
  Tuple := TSchemeHostPort.Create(PortZeroUrl);
  EXPECT_TRUE(Tuple.IsValid);
  EXPECT_EQ(PortZeroUrl.Scheme, Tuple.Scheme);
  EXPECT_EQ(PortZeroUrl.Host, Tuple.Host);
  EXPECT_EQ(PortZeroUrl.Port, NumberToString(Tuple.Port));
  { were the tuple not valid, this would be an opaque one }
  ResolvedOrigin := TOrigin.Resolve(PortZeroUrl, TOrigin.Create_(GURL('http://other.com')));
  EXPECT_FALSE(ResolvedOrigin.Opaque);
  EXPECT_EQ(PortZeroUrl.Scheme, ResolvedOrigin.Scheme);
  EXPECT_EQ(PortZeroUrl.Host, ResolvedOrigin.Host);
  EXPECT_EQ(PortZeroUrl.Port, NumberToString(ResolvedOrigin.Port));
  { and not the same as none }
  DefaultPort := GURL('http://127.0.0.1/foo');
  EXPECT_EQ(0, TSchemeHostPort.Create(PortZeroUrl).Port);
  EXPECT_EQ(80, TSchemeHostPort.Create(DefaultPort).Port);
  EXPECT_FALSE(TOrigin.Create_(DefaultPort).IsSameOriginWith(ResolvedOrigin));
end;

{ ---- gurl_abstract_tests.h ---- }

{ the empty page: what stands behind ? and # does not matter }
procedure TestIsAboutBlankTest;
const
  kAboutBlankUrls: array[0..4] of PAnsiChar = ('about:blank', 'about:blank?foo', 'about:blank#foo', 'about:blank/#foo',
    'about:blank?foo#foo');
  kNotAboutBlankUrls: array[0..15] of PAnsiChar = ('', 'about', 'about:', 'about:blanky', 'about:blan',
    'about:about:blank:', 'data:blank', 'http:blank', 'about://blank', 'about:blank/foo', 'about://:8000/blank',
    'about://foo:foo@/blank', 'foo@about:blank', 'foo:bar@about:blank', 'about:blank:8000', 'about:blANk');
var C: PAnsiChar;
begin
  for C in kAboutBlankUrls do EXPECT_TRUE(GURL(Z(C)).IsAboutBlank, C);
  for C in kNotAboutBlankUrls do EXPECT_FALSE(GURL(Z(C)).IsAboutBlank, C);
end;

{ the page whose text stands in the page around it }
procedure TestIsAboutSrcdocTest;
const
  kAboutSrcdocUrls: array[0..4] of PAnsiChar = ('about:srcdoc', 'about:srcdoc/', 'about:srcdoc?foo', 'about:srcdoc/#foo',
    'about:srcdoc?foo#foo');
  kNotAboutSrcdocUrls: array[0..17] of PAnsiChar = ('', 'about', 'about:', 'about:srcdocx', 'about:srcdo',
    'about:about:srcdoc:', 'data:srcdoc', 'http:srcdoc', 'about:srcdo', 'about://srcdoc', 'about://srcdoc\',
    'about:srcdoc/foo', 'about://:8000/srcdoc', 'about://foo:foo@/srcdoc', 'foo@about:srcdoc', 'foo:bar@about:srcdoc',
    'about:srcdoc:8000', 'about:srCDOc');
var C: PAnsiChar;
begin
  for C in kAboutSrcdocUrls do EXPECT_TRUE(GURL(Z(C)).IsAboutSrcdoc, C);
  for C in kNotAboutSrcdocUrls do EXPECT_FALSE(GURL(Z(C)).IsAboutSrcdoc, C);
end;

procedure RegisterTests;
begin
  TEST('GURLTest', 'Types', @TestTypes);
  TEST('GURLTest', 'Components', @TestComponents);
  TEST('GURLTest', 'Empty', @TestEmpty);
  TEST('GURLTest', 'Copy', @TestCopy);
  TEST('GURLTest', 'Assign', @TestAssign);
  TEST('GURLTest', 'SelfAssign', @TestSelfAssign);
  TEST('GURLTest', 'CopyFileSystem', @TestCopyFileSystem);
  TEST('GURLTest', 'IsValid', @TestIsValid);
  TEST('GURLTest', 'ExtraSlashesBeforeAuthority', @TestExtraSlashesBeforeAuthority);
  TEST('GURLTest', 'ComponentGettersWorkEvenForInvalidURL', @TestComponentGettersWorkEvenForInvalidURL);
  TEST('GURLTest', 'Resolve', @TestResolve);
  TEST('GURLTest', 'GetOrigin', @TestGetOrigin);
  TEST('GURLTest', 'GetAsReferrer', @TestGetAsReferrer);
  TEST('GURLTest', 'GetWithEmptyPath', @TestGetWithEmptyPath);
  TEST('GURLTest', 'GetWithoutFilename', @TestGetWithoutFilename);
  TEST('GURLTest', 'GetWithoutRef', @TestGetWithoutRef);
  TEST('GURLTest', 'Replacements', @TestReplacements);
  TEST('GURLTest', 'ClearFragmentOnDataUrl', @TestClearFragmentOnDataUrl);
  TEST('GURLTest', 'PathForRequest', @TestPathForRequest);
  TEST('GURLTest', 'EffectiveIntPort', @TestEffectiveIntPort);
  TEST('GURLTest', 'IPAddress', @TestIPAddress);
  TEST('GURLTest', 'HostNoBrackets', @TestHostNoBrackets);
  TEST('GURLTest', 'DomainIs', @TestDomainIs);
  TEST('GURLTest', 'DomainIsTerminatingDotBehavior', @TestDomainIsTerminatingDotBehavior);
  TEST('GURLTest', 'DomainIsWithFilesystemScheme', @TestDomainIsWithFilesystemScheme);
  TEST('GURLTest', 'Newlines', @TestNewlines);
  TEST('GURLTest', 'IsStandard', @TestIsStandard);
  TEST('GURLTest', 'SchemeIsHTTPOrHTTPS', @TestSchemeIsHTTPOrHTTPS);
  TEST('GURLTest', 'SchemeIsHTTPOrHTTPSAfterSwap', @TestSchemeIsHTTPOrHTTPSAfterSwap);
  TEST('GURLTest', 'SchemeIsHTTPOrHTTPSAfterReplaceComponents', @TestSchemeIsHTTPOrHTTPSAfterReplaceComponents);
  TEST('GURLTest', 'SchemeIsHTTPOrHTTPSAfterResolve', @TestSchemeIsHTTPOrHTTPSAfterResolve);
  TEST('GURLTest', 'SchemeIsWSOrWSS', @TestSchemeIsWSOrWSS);
  TEST('GURLTest', 'SchemeIsCryptographic', @TestSchemeIsCryptographic);
  TEST('GURLTest', 'SchemeIsCryptographicStatic', @TestSchemeIsCryptographicStatic);
  TEST('GURLTest', 'SchemeIsBlob', @TestSchemeIsBlob);
  TEST('GURLTest', 'SchemeIsLocal', @TestSchemeIsLocal);
  TEST('GURLTest', 'ContentForNonStandardURLs', @TestContentForNonStandardURLs);
  TEST('GURLTest', 'PathForNonStandardURLs', @TestPathForNonStandardURLs);
  TEST('GURLTest', 'EqualsIgnoringRef', @TestEqualsIgnoringRef);
  TEST('GURLTest', 'InvalidHost', @TestInvalidHost);
  TEST('GURLTest', 'PortZero', @TestPortZero);
  TEST('GURLTest', 'IsAboutBlankTest', @TestIsAboutBlankTest);
  TEST('GURLTest', 'IsAboutSrcdocTest', @TestIsAboutSrcdocTest);
end;

end.
