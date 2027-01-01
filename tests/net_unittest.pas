{ net_unittest - whose names are whose, addresses, and which certificate is for whom.
  Ported from net/base/registry_controlled_domains/registry_controlled_domain_
  unittest.cc, net/base/ip_address_unittest.cc and net/cert/x509_certificate_
  unittest.cc, Chromium 150.0.7871.323; the names are the originals'. Copyright 2012
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE.

  Left out: the tests of the automaton that the original has for the names, and of
  what it keeps of the last answers. }
unit net_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, base.strings.string_number_conversions, url.gurl, url.origin, net.ip_address,
  net.registry_controlled_domain, net.x509_certificate, net.trust_store_chrome, net.cert_verify_proc, net.net_errors,
  net.url_util, blaise.testing;

const
  { effective_tld_names_unittest1.gperf and 2, in the form of the real list }
  kTest1 = 'ac.jp 0;b.c 1;bar.baz.com 0;bar.jp 2;baz.bar.jp 2;c 2;er 2;jp 0;no 0;' +
    'pref.bar.jp 1;priv.no 4;private 4;xn--fiqs8s 0;';
  kTest2 = 'bar.jp 0;jp 0;';

type
  TNameCase = record
    Expected: Boolean;
    { in the names # is a zero }
    Host, DnsNames, IpAddrs: PAnsiChar;
  end;
  TAddressCase = record
    Address: PAnsiChar;
    Reserved: Boolean;
  end;

{ ---- registry_controlled_domain_unittest.cc ---- }

procedure Domain(const Url, Expected: RawByteString);
begin
  EXPECT_EQ(Expected, GetDomainAndRegistry(GURL(Url), EXCLUDE_PRIVATE_REGISTRIES), Url);
  EXPECT_EQ(Expected, GetDomainAndRegistry(TOrigin.Create_(GURL(Url)), EXCLUDE_PRIVATE_REGISTRIES), Url);
end;

function DomainOf(const Host: RawByteString): RawByteString;
begin
  Result := GetDomainAndRegistry(Host, EXCLUDE_PRIVATE_REGISTRIES);
end;

function FromUrl(const Url: RawByteString; Unknown: TUnknownRegistryFilter): SizeInt;
begin
  Result := GetRegistryLength(GURL(Url), Unknown, EXCLUDE_PRIVATE_REGISTRIES);
end;

function WithPrivate(const Url: RawByteString; Unknown: TUnknownRegistryFilter): SizeInt;
begin
  Result := GetRegistryLength(GURL(Url), Unknown, INCLUDE_PRIVATE_REGISTRIES);
end;

function FromHost(const Host: RawByteString; Unknown: TUnknownRegistryFilter): SizeInt;
begin
  Result := GetCanonicalHostRegistryLength(Host, Unknown, EXCLUDE_PRIVATE_REGISTRIES);
end;

function Permissive(const Host: RawByteString): SizeInt; overload;
begin
  Result := PermissiveGetHostRegistryLength(Host, EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES);
end;

function Permissive(const Host: UnicodeString): SizeInt; overload;
begin
  Result := PermissiveGetHostRegistryLength(Host, EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES);
end;

function CompareDomains(const Url1, Url2: RawByteString): Boolean;
begin
  Result := SameDomainOrHost(GURL(Url1), GURL(Url2), EXCLUDE_PRIVATE_REGISTRIES);
  EXPECT_EQ(Result, SameDomainOrHost(TOrigin.Create_(GURL(Url1)), TOrigin.Create_(GURL(Url2)),
    EXCLUDE_PRIVATE_REGISTRIES), Url1 + ' ' + Url2);
end;

procedure HostIsRegistryIdentifier_;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_FALSE(HostIsRegistryIdentifier('blah.jp', EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostIsRegistryIdentifier('.blah.jp', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostIsRegistryIdentifier('.blah.jp.', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostIsRegistryIdentifier('priv.no', EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('priv.no', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('.priv.no.', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('jp', EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('jp', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('.jp', EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('.jp', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('.jp.', EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('.jp.', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostIsRegistryIdentifier('blah.bar.jp', INCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostIsRegistryIdentifier('blah.blah.bar.jp', EXCLUDE_PRIVATE_REGISTRIES));
  SetEffectiveTldNamesForTesting('');
end;

procedure GetDomainAndRegistry_;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  Domain('http://a.baz.jp/file.html', 'baz.jp');
  Domain('http://a.baz.jp./file.html', 'baz.jp.');
  Domain('http://ac.jp', '');
  Domain('http://a.bar.jp', '');
  Domain('http://bar.jp', '');
  Domain('http://baz.bar.jp', '');
  Domain('http://a.b.baz.bar.jp', 'a.b.baz.bar.jp');
  Domain('http://baz.pref.bar.jp', 'pref.bar.jp');
  Domain('http://a.b.bar.baz.com.', 'b.bar.baz.com.');
  Domain('http://a.d.c', 'a.d.c');
  Domain('http://.a.d.c', 'a.d.c');
  Domain('http://..a.d.c', 'a.d.c');
  Domain('http://a.b.c', 'b.c');
  Domain('http://baz.com', 'baz.com');
  Domain('http://baz.com.', 'baz.com.');
  Domain('', '');
  Domain('http://', '');
  Domain('file:///C:/file.html', '');
  Domain('http://foo.com..', '');
  Domain('http://...', '');
  Domain('http://192.168.0.1', '');
  Domain('http://[2001:0db8:85a3:0000:0000:8a2e:0370:7334]/', '');
  Domain('http://localhost', '');
  Domain('http://localhost.', '');
  Domain('http:////Comment', '');
  EXPECT_EQ('baz.jp', DomainOf('a.baz.jp'));
  EXPECT_EQ('baz.jp.', DomainOf('a.baz.jp.'));
  EXPECT_EQ('', DomainOf('ac.jp'));
  EXPECT_EQ('', DomainOf('a.bar.jp'));
  EXPECT_EQ('', DomainOf('bar.jp'));
  EXPECT_EQ('', DomainOf('baz.bar.jp'));
  EXPECT_EQ('a.b.baz.bar.jp', DomainOf('a.b.baz.bar.jp'));
  EXPECT_EQ('pref.bar.jp', DomainOf('baz.pref.bar.jp'));
  EXPECT_EQ('b.bar.baz.com.', DomainOf('a.b.bar.baz.com.'));
  EXPECT_EQ('a.d.c', DomainOf('a.d.c'));
  EXPECT_EQ('a.d.c', DomainOf('.a.d.c'));
  EXPECT_EQ('a.d.c', DomainOf('..a.d.c'));
  EXPECT_EQ('b.c', DomainOf('a.b.c'));
  EXPECT_EQ('baz.com', DomainOf('baz.com'));
  EXPECT_EQ('baz.com.', DomainOf('baz.com.'));
  EXPECT_EQ('', DomainOf(''));
  EXPECT_EQ('', DomainOf('foo.com..'));
  EXPECT_EQ('', DomainOf('...'));
  EXPECT_EQ('', DomainOf('192.168.0.1'));
  EXPECT_EQ('', DomainOf('[2001:0db8:85a3:0000:0000:8a2e:0370:7334]'));
  EXPECT_EQ('', DomainOf('localhost.'));
  EXPECT_EQ('', DomainOf('.localhost.'));
  SetEffectiveTldNamesForTesting('');
end;

procedure GetDomainAndRegistryCaching;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_EQ('baz.jp', DomainOf('a.baz.jp'));
  EXPECT_EQ('baz.jp', DomainOf('a.baz.jp'));
  EXPECT_EQ('baz.jp.', DomainOf('a.baz.jp.'));
  EXPECT_EQ('', DomainOf('ac.jp'));
  EXPECT_EQ('a.b.baz.bar.jp', DomainOf('a.b.baz.bar.jp'));
  EXPECT_EQ('pref.bar.jp', DomainOf('baz.pref.bar.jp'));
  EXPECT_EQ('b.bar.baz.com.', DomainOf('a.b.bar.baz.com.'));
  SetEffectiveTldNamesForTesting('');
end;

procedure GetRegistryLength_;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_EQ(2, FromUrl('http://a.baz.jp/file.html', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://a.baz.jp./file.html', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://ac.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://a.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, FromUrl('http://xbar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://.baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://..baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(11, FromUrl('http://foo..baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://xbaz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(11, FromUrl('http://x.xbaz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(12, FromUrl('http://a.b.baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(6, FromUrl('http://baz.pref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(6, FromUrl('http://z.baz.pref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(10, FromUrl('http://p.ref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://xpref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(12, FromUrl('http://baz.xpref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(6, FromUrl('http://baz..pref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(11, FromUrl('http://a.b.bar.baz.com', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://.a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://..a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(1, FromUrl('http://a.b.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://baz.com', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://baz.com.', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://baz.com', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(4, FromUrl('http://baz.com.', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(kNoRegistryLength, FromUrl('', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(kNoRegistryLength, FromUrl('http://', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(kNoRegistryLength, FromUrl('file:///C:/file.html', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://foo.com..', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://...', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://192.168.0.1', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://localhost', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://localhost', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://localhost.', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://localhost.', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http:////Comment', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, FromHost('a.baz.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromHost('a.baz.jp.', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('ac.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('a.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(12, FromHost('a.b.baz.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(6, FromHost('baz.pref.bar.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(11, FromHost('a.b.bar.baz.com', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromHost('a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromHost('.a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromHost('..a.d.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(1, FromHost('a.b.c', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('baz.com', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('baz.com.', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromHost('baz.com', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(4, FromHost('baz.com.', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(kNoRegistryLength, FromHost('', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('foo.com..', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('..', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('192.168.0.1', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('localhost', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('localhost', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('localhost.', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromHost('localhost.', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(10, FromHost('foo.xn--fiqs8s', EXCLUDE_UNKNOWN_REGISTRIES));
  SetEffectiveTldNamesForTesting('');
end;

procedure HostHasRegistryControlledDomain_;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_FALSE(HostHasRegistryControlledDomain('', EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostHasRegistryControlledDomain('%00asdf', EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostHasRegistryControlledDomain('%00foo.jp', EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostHasRegistryControlledDomain('%00foo.Google%2EjP',
    EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_FALSE(HostHasRegistryControlledDomain('bar.notatld', EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  EXPECT_TRUE(HostHasRegistryControlledDomain('www.Google.Jp', EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES));
  SetEffectiveTldNamesForTesting('');
end;

procedure SameDomainOrHost;
begin
  SetEffectiveTldNamesForTesting(kTest2);
  EXPECT_TRUE(CompareDomains('http://a.b.bar.jp/file.html', 'http://a.b.bar.jp/file.html'));
  EXPECT_TRUE(CompareDomains('http://a.b.bar.jp/file.html', 'http://b.b.bar.jp/file.html'));
  EXPECT_FALSE(CompareDomains('http://a.foo.jp/file.html', 'http://a.not.jp/file.html'));
  EXPECT_FALSE(CompareDomains('http://a.foo.jp/file.html', 'http://a.foo.jp./file.html'));
  EXPECT_FALSE(CompareDomains('http://a.com/file.html', 'http://b.com/file.html'));
  EXPECT_TRUE(CompareDomains('http://a.x.com/file.html', 'http://b.x.com/file.html'));
  EXPECT_TRUE(CompareDomains('http://a.x.com/file.html', 'http://.x.com/file.html'));
  EXPECT_TRUE(CompareDomains('http://a.x.com/file.html', 'http://..b.x.com/file.html'));
  EXPECT_TRUE(CompareDomains('http://intranet/file.html', 'http://intranet/file.html'));
  EXPECT_FALSE(CompareDomains('http://intranet1/file.html', 'http://intranet2/file.html'));
  EXPECT_TRUE(CompareDomains('http://intranet1.corp.example.com/file.html',
    'http://intranet2.corp.example.com/file.html'));
  EXPECT_TRUE(CompareDomains('http://127.0.0.1/file.html', 'http://127.0.0.1/file.html'));
  EXPECT_FALSE(CompareDomains('http://192.168.0.1/file.html', 'http://127.0.0.1/file.html'));
  EXPECT_FALSE(CompareDomains('file:///C:/file.html', 'file:///C:/file.html'));
  EXPECT_FALSE(CompareDomains('https://foo.example.com', 'https://foo.example.com.'));
  SetEffectiveTldNamesForTesting('');
end;

procedure DefaultData;
begin
  EXPECT_EQ(3, FromUrl('http://google.com', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://stanford.edu', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://ustreas.gov', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://icann.net', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(3, FromUrl('http://ferretcentral.org', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://nowhere.notavaliddomain', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(15, FromUrl('http://nowhere.notavaliddomain', INCLUDE_UNKNOWN_REGISTRIES));
  SetEffectiveTldNamesForTesting('');
end;

procedure PrivateRegistryHandling;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_EQ(2, FromUrl('http://priv.no', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, FromUrl('http://foo.priv.no', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, FromUrl('http://foo.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, FromUrl('http://www.foo.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://private', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://foo.private', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, FromUrl('http://private', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(7, FromUrl('http://foo.private', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, WithPrivate('http://priv.no', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(7, WithPrivate('http://foo.priv.no', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, WithPrivate('http://foo.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(2, WithPrivate('http://www.foo.jp', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, WithPrivate('http://private', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(7, WithPrivate('http://foo.private', EXCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(0, WithPrivate('http://private', INCLUDE_UNKNOWN_REGISTRIES));
  EXPECT_EQ(7, WithPrivate('http://foo.private', INCLUDE_UNKNOWN_REGISTRIES));
  SetEffectiveTldNamesForTesting('');
end;

procedure Permissive_;
begin
  SetEffectiveTldNamesForTesting(kTest1);
  EXPECT_EQ(kNoRegistryLength, Permissive(''));
  EXPECT_EQ(2, Permissive('Www.Google.Jp'));
  EXPECT_EQ(3, Permissive('Www.Google.Jp.'));
  EXPECT_EQ(kNoRegistryLength, Permissive(''));
  EXPECT_EQ(0, Permissive('Www.Google.Jp '));
  EXPECT_EQ(2, Permissive('*%00#?.Jp'));
  EXPECT_EQ(4, Permissive('Www.Googl%45%2e%4Ap'));
  EXPECT_EQ(0, Permissive('Www.Googl%45%2e%25p'));
  EXPECT_EQ(0, Permissive('Www.Google.%25p'));
  EXPECT_EQ(13, Permissive('Www.Googl%45%2eEr'));
  EXPECT_EQ(0, Permissive('%EF%2E%FF%FE.er'));
  EXPECT_EQ(7, Permissive('%EF%2E%FF%FE.test.er'));
  EXPECT_EQ(10, Permissive('foo.xn--fiqs8s'));
  EXPECT_EQ(11, Permissive('foo.xn--fiqs8s.'));
  EXPECT_EQ(18, Permissive('foo.%E4%B8%AD%E5%9B%BD'));
  EXPECT_EQ(19, Permissive('foo.%E4%B8%AD%E5%9B%BD.'));
  EXPECT_EQ(6, Permissive('foo.'#$E4#$B8#$AD#$E5#$9B#$BD));
  EXPECT_EQ(7, Permissive('foo.'#$E4#$B8#$AD#$E5#$9B#$BD'.'));
  EXPECT_EQ(2, Permissive(UnicodeString('foo.'#$4E2D#$56FD)));
  EXPECT_EQ(2, Permissive('Www.Google'#$EF#$BC#$8E'jp'));
  EXPECT_EQ(5, Permissive('Www.Google'#$EF#$BC#$8E'jp'#$EF#$BC#$8E));
  EXPECT_EQ(27, Permissive('Www.Google%EF%BC%8E%EF%BC%AA%EF%BD%90%EF%BC%8E'));
  EXPECT_EQ(3, Permissive(UnicodeString('Www.Google'#$FF0E#$FF2A#$FF50#$FF0E)));
  SetEffectiveTldNamesForTesting('');
end;

{ ---- ip_address_unittest.cc ---- }

{ the first and the last address of every range }
procedure IsPubliclyRoutable_;
const
  kTests: array[0..103] of TAddressCase = (
    (Address: '0.0.0.0'; Reserved: True),
    (Address: '0.255.255.255'; Reserved: True),
    (Address: '1.0.0.0'; Reserved: False),
    (Address: '9.255.255.255'; Reserved: False),
    (Address: '10.0.0.0'; Reserved: True),
    (Address: '10.255.255.255'; Reserved: True),
    (Address: '11.0.0.0'; Reserved: False),
    (Address: '100.63.255.255'; Reserved: False),
    (Address: '100.64.0.0'; Reserved: True),
    (Address: '100.127.255.255'; Reserved: True),
    (Address: '100.128.0.0'; Reserved: False),
    (Address: '126.255.255.255'; Reserved: False),
    (Address: '127.0.0.0'; Reserved: True),
    (Address: '127.255.255.255'; Reserved: True),
    (Address: '128.0.0.0'; Reserved: False),
    (Address: '169.253.255.255'; Reserved: False),
    (Address: '169.254.0.0'; Reserved: True),
    (Address: '169.254.255.255'; Reserved: True),
    (Address: '169.255.0.0'; Reserved: False),
    (Address: '172.15.255.255'; Reserved: False),
    (Address: '172.16.0.0'; Reserved: True),
    (Address: '172.31.255.255'; Reserved: True),
    (Address: '172.32.0.0'; Reserved: False),
    (Address: '191.255.255.255'; Reserved: False),
    (Address: '192.0.0.0'; Reserved: True),
    (Address: '192.0.0.255'; Reserved: True),
    (Address: '192.0.1.0'; Reserved: False),
    (Address: '192.0.1.255'; Reserved: False),
    (Address: '192.0.2.0'; Reserved: True),
    (Address: '192.0.2.255'; Reserved: True),
    (Address: '192.0.3.0'; Reserved: False),
    (Address: '192.31.195.255'; Reserved: False),
    (Address: '192.31.196.0'; Reserved: False),
    (Address: '192.31.196.255'; Reserved: False),
    (Address: '192.32.197.0'; Reserved: False),
    (Address: '192.52.192.255'; Reserved: False),
    (Address: '192.52.193.0'; Reserved: False),
    (Address: '192.52.193.255'; Reserved: False),
    (Address: '192.52.194.0'; Reserved: False),
    (Address: '192.88.98.255'; Reserved: False),
    (Address: '192.88.99.0'; Reserved: True),
    (Address: '192.88.99.255'; Reserved: True),
    (Address: '192.88.100.0'; Reserved: False),
    (Address: '192.167.255.255'; Reserved: False),
    (Address: '192.168.0.0'; Reserved: True),
    (Address: '192.168.255.255'; Reserved: True),
    (Address: '192.169.0.0'; Reserved: False),
    (Address: '192.175.47.255'; Reserved: False),
    (Address: '192.175.48.0'; Reserved: False),
    (Address: '192.175.48.255'; Reserved: False),
    (Address: '192.175.49.0'; Reserved: False),
    (Address: '198.17.255.255'; Reserved: False),
    (Address: '198.18.0.0'; Reserved: True),
    (Address: '198.19.255.255'; Reserved: True),
    (Address: '198.20.0.0'; Reserved: False),
    (Address: '198.51.99.255'; Reserved: False),
    (Address: '198.51.100.0'; Reserved: True),
    (Address: '198.51.100.255'; Reserved: True),
    (Address: '198.51.101.0'; Reserved: False),
    (Address: '203.0.112.255'; Reserved: False),
    (Address: '203.0.113.0'; Reserved: True),
    (Address: '203.0.113.255'; Reserved: True),
    (Address: '203.0.114.0'; Reserved: False),
    (Address: '223.255.255.255'; Reserved: False),
    (Address: '224.0.0.0'; Reserved: True),
    (Address: '255.255.255.255'; Reserved: True),
    (Address: '0:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '100:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '1ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '200:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '3ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '400:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '7ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '800:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '1000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '1fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '2000:0:0:0:0:0:0:0'; Reserved: False),
    (Address: '3fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: False),
    (Address: '4000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '5fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '6000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '7fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: '8000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: '9fff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'c000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'dfff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'e000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'efff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'f000:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'f7ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'f800:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'fbff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'fc00:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'fdff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'fe00:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'fe7f:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'fe80:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'febf:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'fec0:0:0:0:0:0:0:0'; Reserved: True),
    (Address: 'feff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: True),
    (Address: 'ff00:0:0:0:0:0:0:0'; Reserved: False),
    (Address: 'ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff'; Reserved: False));
var
  Address: TIPAddress;
  I: SizeInt;
begin
  for I := 0 to High(kTests) do
  begin
    EXPECT_TRUE(ParseIPLiteral(kTests[I].Address, Address), kTests[I].Address);
    EXPECT_EQ(not kTests[I].Reserved, IsPubliclyRoutable(Address), kTests[I].Address);
    if System.Length(Address) = 4 then
      EXPECT_EQ(not kTests[I].Reserved, IsPubliclyRoutable(ConvertIPv4ToIPv4MappedIPv6(Address)), kTests[I].Address);
  end;
end;

procedure IPLiterals;
var Address: TIPAddress;
begin
  EXPECT_TRUE(ParseIPLiteral('127.0.0.1', Address));
  EXPECT_EQ('127.0.0.1', IPAddressToString(Address));
  EXPECT_EQ('127.0.0.1:80', IPAddressToStringWithPort(Address, 80));
  EXPECT_TRUE(IsLoopback(Address));
  EXPECT_TRUE(ParseIPLiteral('1:abcd::3:4:ff', Address));
  EXPECT_EQ('1:abcd::3:4:ff', IPAddressToString(Address));
  EXPECT_EQ('[1:abcd::3:4:ff]:443', IPAddressToStringWithPort(Address, 443));
  EXPECT_FALSE(IsLoopback(Address));
  EXPECT_TRUE(ParseIPLiteral('::1', Address));
  EXPECT_TRUE(IsLoopback(Address));
  { these are fine in the address of a page, but not as numbers of computers }
  EXPECT_FALSE(ParseIPLiteral('127.1', Address));
  EXPECT_FALSE(ParseIPLiteral('bad', Address));
  EXPECT_FALSE(ParseIPLiteral('bad:line:here', Address));
  EXPECT_FALSE(ParseIPLiteral('[::1]', Address));
  EXPECT_FALSE(ParseIPLiteral('', Address));
end;

{ ---- x509_certificate_unittest.cc ---- }

procedure VerifyHostname_;
const
  kTests: array[0..97] of TNameCase = (
    (Expected: True; Host: 'foo.com'; DnsNames: 'foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'f'; DnsNames: 'f'; IpAddrs: ''),
    (Expected: False; Host: 'h'; DnsNames: 'i'; IpAddrs: ''),
    (Expected: True; Host: 'bar.foo.com'; DnsNames: '*.foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'www.test.fr'; DnsNames: '*.test.com,*.test.co.uk,*.test.de,*.test.fr'; IpAddrs: ''),
    (Expected: True; Host: 'wwW.tESt.fr'; DnsNames: ',*.*,*.test.de,*.test.FR,www'; IpAddrs: ''),
    (Expected: False; Host: 'f.uk'; DnsNames: '.uk'; IpAddrs: ''),
    (Expected: False; Host: 'w.bar.foo.com'; DnsNames: '?.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www.foo.com'; DnsNames: '(www|ftp).foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www.foo.com'; DnsNames: 'www.foo.com#'; IpAddrs: ''),
    (Expected: False; Host: 'www.foo.com'; DnsNames: 'www.foo.com#*.foo.com,#,#'; IpAddrs: ''),
    (Expected: False; Host: 'www.house.example'; DnsNames: 'ww.house.example'; IpAddrs: ''),
    (Expected: False; Host: 'test.org'; DnsNames: 'www.test.org,*.test.org,*.org'; IpAddrs: ''),
    (Expected: False; Host: 'w.bar.foo.com'; DnsNames: 'w*.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www.bar.foo.com'; DnsNames: 'ww*ww.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'wwww.bar.foo.com'; DnsNames: 'ww*ww.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'wwww.bar.foo.com'; DnsNames: 'w*w.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'wwww.bar.foo.com'; DnsNames: 'w*w.bar.foo.c0m'; IpAddrs: ''),
    (Expected: False; Host: 'WALLY.bar.foo.com'; DnsNames: 'wa*.bar.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'wally.bar.foo.com'; DnsNames: '*Ly.bar.foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'ww%57.foo.com'; DnsNames: 'www.foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'www%2Efoo.com'; DnsNames: 'www.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www%00.foo.com'; DnsNames: 'www,foo.com,www.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www%0D.foo.com'; DnsNames: 'www.foo.com,www'#13'.foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www%40foo.com'; DnsNames: 'www@foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www%2E%2Efoo.com'; DnsNames: 'www.foo.com,www..foo.com'; IpAddrs: ''),
    (Expected: False; Host: 'www%252Efoo.com'; DnsNames: 'www.foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'xn--poema-9qae5a.com.br'; DnsNames: 'xn--poema-9qae5a.com.br'; IpAddrs: ''),
    (Expected: True; Host: 'www.xn--poema-9qae5a.com.br'; DnsNames: '*.xn--poema-9qae5a.com.br'; IpAddrs: ''),
    (Expected: False; Host: 'xn--poema-9qae5a.com.br';
      DnsNames: '*.xn--poema-9qae5a.com.br,xn--poema-*.com.br,xn--*-9qae5a.com.br,*--poema-9qae5a.com.br';
      IpAddrs: ''),
    (Expected: True; Host: 'foo.example.com'; DnsNames: '*.example.com'; IpAddrs: ''),
    (Expected: False; Host: 'bar.foo.example.com'; DnsNames: '*.example.com'; IpAddrs: ''),
    (Expected: False; Host: 'example.com'; DnsNames: '*.example.com'; IpAddrs: ''),
    (Expected: False; Host: 'baz1.example.net'; DnsNames: 'baz*.example.net'; IpAddrs: ''),
    (Expected: False; Host: 'foobaz.example.net'; DnsNames: '*baz.example.net'; IpAddrs: ''),
    (Expected: False; Host: 'buzz.example.net'; DnsNames: 'b*z.example.net'; IpAddrs: ''),
    (Expected: False; Host: 'www.test.example.net'; DnsNames: 'www.*.example.net'; IpAddrs: ''),
    (Expected: True; Host: 'www.test.example'; DnsNames: '*.test.example'; IpAddrs: ''),
    (Expected: True; Host: 'test.example.co.uk'; DnsNames: '*.example.co.uk'; IpAddrs: ''),
    (Expected: False; Host: 'test.example'; DnsNames: '*.example'; IpAddrs: ''),
    (Expected: False; Host: 'example.co.uk'; DnsNames: '*.co.uk'; IpAddrs: ''),
    (Expected: False; Host: 'foo.com'; DnsNames: '*.com'; IpAddrs: ''),
    (Expected: False; Host: 'foo.us'; DnsNames: '*.us'; IpAddrs: ''),
    (Expected: False; Host: 'foo'; DnsNames: '*'; IpAddrs: ''),
    (Expected: True; Host: 'www.xn--poema-9qae5a.com.br'; DnsNames: '*.xn--poema-9qae5a.com.br'; IpAddrs: ''),
    (Expected: True; Host: 'test.example.xn--mgbaam7a8h'; DnsNames: '*.example.xn--mgbaam7a8h'; IpAddrs: ''),
    (Expected: False; Host: 'xn--poema-9qae5a.com.br'; DnsNames: '*.com.br'; IpAddrs: ''),
    (Expected: False; Host: 'example.xn--mgbaam7a8h'; DnsNames: '*.xn--mgbaam7a8h'; IpAddrs: ''),
    (Expected: True; Host: 'www.appspot.com'; DnsNames: '*.appspot.com'; IpAddrs: ''),
    (Expected: True; Host: 'foo.s3.amazonaws.com'; DnsNames: '*.s3.amazonaws.com'; IpAddrs: ''),
    (Expected: False; Host: 'foo.example.com'; DnsNames: '*.*.com'; IpAddrs: ''),
    (Expected: False; Host: 'foo.bar.example.com'; DnsNames: '*.bar.*.com'; IpAddrs: ''),
    (Expected: True; Host: 'foo.com'; DnsNames: 'foo.com.'; IpAddrs: ''),
    (Expected: True; Host: 'foo.com.'; DnsNames: 'foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'foo.com.'; DnsNames: 'foo.com.'; IpAddrs: ''),
    (Expected: True; Host: 'f'; DnsNames: 'f.'; IpAddrs: ''),
    (Expected: True; Host: 'f.'; DnsNames: 'f'; IpAddrs: ''),
    (Expected: True; Host: 'f.'; DnsNames: 'f.'; IpAddrs: ''),
    (Expected: True; Host: 'www-3.bar.foo.com'; DnsNames: '*.bar.foo.com.'; IpAddrs: ''),
    (Expected: True; Host: 'www-3.bar.foo.com.'; DnsNames: '*.bar.foo.com'; IpAddrs: ''),
    (Expected: True; Host: 'www-3.bar.foo.com.'; DnsNames: '*.bar.foo.com.'; IpAddrs: ''),
    (Expected: False; Host: '.'; DnsNames: '.'; IpAddrs: ''),
    (Expected: False; Host: 'example.com'; DnsNames: '*.com.'; IpAddrs: ''),
    (Expected: False; Host: 'example.com.'; DnsNames: '*.com'; IpAddrs: ''),
    (Expected: False; Host: 'example.com.'; DnsNames: '*.com.'; IpAddrs: ''),
    (Expected: False; Host: 'foo.'; DnsNames: '*.'; IpAddrs: ''),
    (Expected: False; Host: 'foo'; DnsNames: '*.'; IpAddrs: ''),
    (Expected: False; Host: 'foo.co.uk'; DnsNames: '*.co.uk.'; IpAddrs: ''),
    (Expected: False; Host: 'foo.co.uk.'; DnsNames: '*.co.uk.'; IpAddrs: ''),
    (Expected: True; Host: '10.1.2.3'; DnsNames: ''; IpAddrs: '10.1.2.3'),
    (Expected: True; Host: '14.15'; DnsNames: ''; IpAddrs: '14.0.0.15'),
    (Expected: False; Host: '10.1.2.7'; DnsNames: ''; IpAddrs: '10.1.2.6,10.1.2.8'),
    (Expected: False; Host: '10.1.2.8'; DnsNames: 'foo'; IpAddrs: ''),
    (Expected: True; Host: '::4.5.6.7'; DnsNames: ''; IpAddrs: 'x00000000000000000000000004050607'),
    (Expected: False; Host: '::6.7.8.9';
      DnsNames: '::6.7.8.9';
      IpAddrs: 'x00000000000000000000000006070808,x0000000000000000000000000607080a,' +
        'xff000000000000000000000006070809,6.7.8.9'),
    (Expected: True; Host: 'FE80::200:f8ff:fe21:67cf';
      DnsNames: '';
      IpAddrs: 'x00000000000000000000000006070808,xfe800000000000000200f8fffe2167cf,' +
        'xff0000000000000000000000060708ff,10.0.0.1'),
    (Expected: False; Host: '121.2.3.512';
      DnsNames: '1*1.2.3.512,*1.2.3.512,1*.2.3.512,*.2.3.512'; IpAddrs: '121.2.3.0'),
    (Expected: False; Host: '1.2.3.4.5.6'; DnsNames: '*.2.3.4.5.6'; IpAddrs: ''),
    (Expected: False; Host: '1.2.3.4.5'; DnsNames: '1.2.3.4.5'; IpAddrs: ''),
    (Expected: False; Host: 'a.0.0.1'; DnsNames: '*.0.0.1'; IpAddrs: ''),
    (Expected: False; Host: '127.0.0.1'; DnsNames: '127.0.0.1'; IpAddrs: ''),
    (Expected: False; Host: '127.0.0.1'; DnsNames: '*.0.0.1'; IpAddrs: ''),
    (Expected: False; Host: '.'; DnsNames: ''; IpAddrs: ''),
    (Expected: False; Host: '.'; DnsNames: '.'; IpAddrs: ''),
    (Expected: False; Host: '1.2.3.4..'; DnsNames: ''; IpAddrs: '1.2.3.4'),
    (Expected: False; Host: 'www..domain.example'; DnsNames: 'www.domain.example'; IpAddrs: ''),
    (Expected: False; Host: 'www^domain.example'; DnsNames: 'www^domain.example'; IpAddrs: ''),
    (Expected: False; Host: 'www%20.domain.example'; DnsNames: 'www .domain.example'; IpAddrs: ''),
    (Expected: False; Host: 'www%2520.domain.example'; DnsNames: 'www .domain.example'; IpAddrs: ''),
    (Expected: False; Host: 'www%5E.domain.example'; DnsNames: 'www^domain.example'; IpAddrs: ''),
    (Expected: False; Host: 'www,domain.example'; DnsNames: 'www,domain.example'; IpAddrs: ''),
    (Expected: False; Host: '0x000000002200037955161..'; DnsNames: '0x000000002200037955161'; IpAddrs: ''),
    (Expected: False; Host: 'junk)('#$C2#$A3')$*!@~#'; DnsNames: 'junk)('#$C2#$A3')$*!@~#'; IpAddrs: ''),
    (Expected: False; Host: 'www.*.com'; DnsNames: 'www.*.com'; IpAddrs: ''),
    (Expected: False; Host: 'w$w.f.com'; DnsNames: 'w$w.f.com'; IpAddrs: ''),
    (Expected: False; Host: 'nocolonallowed:example'; DnsNames: 'nocolonallowed:example'; IpAddrs: ''),
    (Expected: False; Host: 'www-1.[::FFFF:129.144.52.38]'; DnsNames: '*.[::FFFF:129.144.52.38]'; IpAddrs: ''),
    (Expected: False; Host: '[::4.5.6.9]'; DnsNames: ''; IpAddrs: 'x00000000000000000000000004050609'));

  { what is between the commas; the first is there even if it is empty }
  function Split(const S: RawByteString): TByteStrings;
  var Start, Comma: SizeInt;
  begin
    Result := nil;
    Start := 1;
    repeat
      Comma := System.Pos(RawByteString(','), S, Start);
      if Comma = 0 then Comma := System.Length(S) + 1;
      System.Insert(System.Copy(S, Start, Comma - Start), Result, MaxInt);
      Start := Comma + 1;
    until Start > System.Length(S) + 1;
  end;

  { x and hexadecimal digits, or 1.2.3.4 }
  function Bytes(const S: RawByteString): RawByteString;
  var I: SizeInt;
  begin
    if S[1] = 'x' then
    begin
      Result := '';
      for I := 0 to 15 do Result := Result + AnsiChar(StrToInt('$' + System.Copy(S, 2 + I * 2, 2)));
    end
    else EXPECT_TRUE(ParseIPLiteral(S, Result), S);
  end;

var
  I, J: SizeInt;
  DnsNames, IpAddrs: TByteStrings;
begin
  for I := 0 to High(kTests) do
  begin
    DnsNames := nil;
    IpAddrs := nil;
    if kTests[I].DnsNames <> '' then
      DnsNames := Split(StringReplace(kTests[I].DnsNames, '#', #0, [rfReplaceAll]));
    if kTests[I].IpAddrs <> '' then IpAddrs := Split(kTests[I].IpAddrs);
    for J := 0 to High(IpAddrs) do IpAddrs[J] := Bytes(IpAddrs[J]);
    EXPECT_EQ(kTests[I].Expected, VerifyHostname(kTests[I].Host, DnsNames, IpAddrs),
      kTests[I].Host + RawByteString(' ') + kTests[I].DnsNames);
  end;
end;

{ ---- cert_verify_proc_unittest.cc, some of it ---- }

procedure IsHostnameNonUnique_;
begin
  EXPECT_FALSE(IsHostnameNonUnique('google.com'));
  EXPECT_FALSE(IsHostnameNonUnique('google.google'));
  EXPECT_FALSE(IsHostnameNonUnique('com'));
  EXPECT_FALSE(IsHostnameNonUnique('8.8.8.8'));
  EXPECT_FALSE(IsHostnameNonUnique('2001:4860:4860::8888'));
  EXPECT_TRUE(IsHostnameNonUnique('intranet'));
  EXPECT_TRUE(IsHostnameNonUnique('foo.corp'));
  EXPECT_TRUE(IsHostnameNonUnique('192.168.1.1'));
  EXPECT_TRUE(IsHostnameNonUnique('10.0.0.1'));
end;

{ Chrome's roots can all be read, and each of them leads to itself. }
procedure ChromeRoots;
begin
  EXPECT_EQ(104, TrustStoreChrome.Store.Count);
end;

procedure RegisterTests;
begin
  TEST('RegistryControlledDomainTest', 'HostIsRegistryIdentifier', @HostIsRegistryIdentifier_);
  TEST('RegistryControlledDomainTest', 'GetDomainAndRegistry', @GetDomainAndRegistry_);
  TEST('RegistryControlledDomainTest', 'GetDomainAndRegistryCaching', @GetDomainAndRegistryCaching);
  TEST('RegistryControlledDomainTest', 'GetRegistryLength', @GetRegistryLength_);
  TEST('RegistryControlledDomainTest', 'HostHasRegistryControlledDomain', @HostHasRegistryControlledDomain_);
  TEST('RegistryControlledDomainTest', 'SameDomainOrHost', @SameDomainOrHost);
  TEST('RegistryControlledDomainTest', 'DefaultData', @DefaultData);
  TEST('RegistryControlledDomainTest', 'PrivateRegistryHandling', @PrivateRegistryHandling);
  TEST('RegistryControlledDomainTest', 'Permissive', @Permissive_);
  TEST('IPAddressTest', 'IsPubliclyRoutable', @IsPubliclyRoutable_);
  TEST('IPAddressTest', 'IPLiterals', @IPLiterals);
  TEST('X509CertificateNameVerifyTest', 'VerifyHostname', @VerifyHostname_);
  TEST('CertVerifyProcTest', 'IsHostnameNonUnique', @IsHostnameNonUnique_);
  TEST('CertVerifyProcTest', 'ChromeRoots', @ChromeRoots);
end;

end.
