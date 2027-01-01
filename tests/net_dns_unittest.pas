{ net_dns_unittest - names of computers: the files that say whom to ask, and the packets
  that go to and fro.
  Ported from net/dns/dns_hosts_unittest.cc, dns_query_unittest.cc and
  dns_response_unittest.cc, Chromium 150.0.7871.323; the names are the originals'.
  Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE. }
unit net_dns_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses net.ip_address, net.host_resolver, net.net_errors, blaise.testing;

{ 'name=address name=address …' }
function Shown(const Hosts: TDnsHosts): RawByteString;
var I: LongInt;
begin
  Result := '';
  for I := 0 to High(Hosts) do
  begin
    if I > 0 then Result := Result + ' ';
    Result := Result + Hosts[I].Name + '=' + IPAddressToString(Hosts[I].Address);
  end;
end;

procedure ParseHosts_;
const
  kContents: RawByteString =
    '127.0.0.1       localhost # standard'#10 +
    #10 +
    '1.0.0.1 localhost # ignored, first hit above'#10 +
    'fe00::x example company # ignored, malformed IPv6'#10 +
    '1.0.0.300 company # ignored, malformed IPv4'#10 +
    '1.0.0.1 # ignored, missing hostname'#10 +
    '1.0.0.1'#9' CoMpANy # normalized to ''company'' '#10 +
    '::1'#9'localhost ip6-localhost ip6-loopback # comment # within a comment'#10 +
    #9' fe00::0 ip6-localnet'#13#10 +
    '2048::2 example'#10 +
    '2048::1 company example # ignored for ''example'' '#10 +
    '127.0.0.1 cache1'#10 +
    '256.0.0.0 cache3 # bogus'#10 +
    '127.0.0.2 cache5'#10 +
    '127.0.0.3 .foo # entries with leading dot are ignored'#10 +
    '127.0.0.3 . # just a dot is ignored'#10 +
    '127.0.0.4 bar. # trailing dot is allowed, for now'#10 +
    'gibberish'#10 +
    '127.0.0.5 f'#$C3#$B3#$C3#$B3'.test # canonicalizes to ''xn--f-vgaa.test'' due to RFC3490'#10 +
    '127.0.0.6 127.0.0.1 # ignore IP host'#10 +
    '127.0.0.1 comma1,comma2'#10 +
    '2048::3 [::1] # ignore IP host';
begin
  EXPECT_EQ('localhost=127.0.0.1 company=1.0.0.1 localhost=::1 ip6-localhost=::1 ip6-loopback=::1 ' +
    'ip6-localnet=fe00:: example=2048::2 company=2048::1 cache1=127.0.0.1 cache5=127.0.0.2 bar=127.0.0.4 ' +
    'xn--f-vgaa.test=127.0.0.5', Shown(ParseHosts(kContents)));
  EXPECT_EQ('', Shown(ParseHosts('')));
  EXPECT_EQ('', Shown(ParseHosts(' ')));
  EXPECT_EQ('localhost=127.0.0.1', Shown(ParseHosts('127.0.0.1 localhost')));
  EXPECT_EQ('localhost=127.0.0.1', Shown(ParseHosts('127.0.0.1 localhost ')));
  EXPECT_EQ('localhost=127.0.0.1', Shown(ParseHosts('127.0.0.1 localhost # comment')));
  EXPECT_EQ('localhost=127.0.0.1', Shown(ParseHosts('127.0.0.1 localhost'#13#10)));
end;

procedure ParseResolvConf_;
var Config: TDnsConfig;
begin
  Config := ParseResolvConf('# made by dhcp'#10'nameserver 10.0.2.3'#10'nameserver  fe80::1%eth0 '#10 +
    'nameserver bogus'#10'search a.example b.example'#10'options ndots:2 attempts:3 rotate'#10 +
    'nameserver 1.1.1.1'#10'nameserver 9.9.9.9');
  EXPECT_EQ(3, Length(Config.Nameservers));
  EXPECT_EQ('10.0.2.3', IPAddressToString(Config.Nameservers[0]));
  EXPECT_EQ('fe80::1', IPAddressToString(Config.Nameservers[1]));
  EXPECT_EQ('1.1.1.1', IPAddressToString(Config.Nameservers[2]));
  EXPECT_EQ(2, Length(Config.Search));
  EXPECT_EQ('b.example', Config.Search[1]);
  EXPECT_EQ(2, Config.Ndots);
  EXPECT_EQ(3, Config.Attempts);
  Config := ParseResolvConf('');
  EXPECT_EQ(1, Length(Config.Nameservers));
  EXPECT_EQ('127.0.0.1', IPAddressToString(Config.Nameservers[0]));
end;

procedure PrepareSearch_;
var
  Config: TDnsConfig;

  function Names(const Host: RawByteString): RawByteString;
  var Name: RawByteString;
  begin
    Result := '';
    for Name in PrepareSearch(Host, Config) do Result := Result + Name + ' ';
  end;

begin
  Config := ParseResolvConf('search a.example b.example');
  EXPECT_EQ('www.example.com ', Names('www.example.com'));
  EXPECT_EQ('printer.a.example printer.b.example ', Names('printer'));
  EXPECT_EQ('com. ', Names('com.'));
  EXPECT_EQ('', Names('a b'));
  EXPECT_EQ('', Names('a..b'));
end;

procedure DottedName;
begin
  EXPECT_EQ(#3'com'#0, DottedNameToNetwork('com'));
  EXPECT_EQ(#6'google'#3'com'#0, DottedNameToNetwork('google.com'));
  EXPECT_EQ(#6'google'#3'com'#0, DottedNameToNetwork('google.com.'));
  EXPECT_EQ('', DottedNameToNetwork(''));
  EXPECT_EQ('', DottedNameToNetwork('.'));
  EXPECT_EQ('', DottedNameToNetwork('google..com'));
  EXPECT_EQ('', DottedNameToNetwork(StringOfChar(AnsiChar('x'), 64) + '.com'));
  EXPECT_EQ(64 + 5, Length(DottedNameToNetwork(StringOfChar(AnsiChar('x'), 63) + '.com')));
end;

procedure QueryConstructor;
begin
  EXPECT_EQ(#$be#$ef#1#0#0#1#0#0#0#0#0#0#3'www'#7'example'#3'com'#0#0#1#0#1,
    BuildDnsQuery($beef, 'www.example.com', kTypeA));
end;

const
  kResponse: RawByteString =
    #$ca#$fe#$81#$80#0#1#0#2#0#0#0#1 +
    #$0a'codereview'#8'chromium'#3'org'#0#0#1#0#1 +
    { CNAME: ghs.l.google.com }
    #$c0#$0c#0#5#0#1#0#1#$24#$74#0#$12 + #3'ghs'#1'l'#6'google'#3'com'#0 +
    { and that one's address }
    #$c0#$35#0#1#0#1#0#0#0#$35#0#4#$4a#$7d#$5f#$79 +
    #0#0#$29#$10#0#0#0#0#0#0#8#0#$FF#0#4#$DE#$AD#$BE#$EF;

procedure InitParse;
var
  Query: RawByteString;
  Answer: TDnsAnswer;
begin
  Query := BuildDnsQuery($cafe, 'codereview.chromium.org', kTypeA);
  EXPECT_FALSE(ParseDnsResponse(Copy(kResponse, 1, Length(Query) - 1), Query, Answer));
  EXPECT_FALSE(ParseDnsResponse(kResponse, BuildDnsQuery($beef, 'codereview.chromium.org', kTypeA), Answer));
  EXPECT_FALSE(ParseDnsResponse(kResponse, BuildDnsQuery($cafe, 'codereview.chromium.org', kTypeCNAME), Answer));
  EXPECT_TRUE(ParseDnsResponse(kResponse, Query, Answer));
  EXPECT_EQ(0, Answer.ResponseCode);
  EXPECT_EQ(1, Length(Answer.Addresses));
  EXPECT_EQ('74.125.95.121', IPAddressToString(Answer.Addresses[0]));
  { the smaller of the two }
  EXPECT_EQ(53, Answer.Ttl);
end;

procedure InitParseWrong;
var
  Query, Packet: RawByteString;
  Answer: TDnsAnswer;
  I: LongInt;
begin
  Query := BuildDnsQuery($cafe, 'codereview.chromium.org', kTypeA);
  { a question is no answer }
  Packet := kResponse;
  Packet[3] := #1;
  EXPECT_FALSE(ParseDnsResponse(Packet, Query, Answer));
  { two questions }
  Packet := kResponse;
  Packet[6] := #2;
  EXPECT_FALSE(ParseDnsResponse(Packet, Query, Answer));
  { too long, no such name }
  Packet := kResponse;
  Packet[3] := #$83;
  EXPECT_TRUE(ParseDnsResponse(Packet, Query, Answer));
  EXPECT_TRUE(Answer.Truncated);
  Packet := kResponse;
  Packet[4] := #$83;
  EXPECT_TRUE(ParseDnsResponse(Packet, Query, Answer));
  EXPECT_EQ(3, Answer.ResponseCode);
  { a name that points to itself }
  Packet := kResponse;
  Packet[Length(Query) + 2] := AnsiChar(Length(Query));
  EXPECT_TRUE(ParseDnsResponse(Packet, Query, Answer));
  EXPECT_EQ(0, Length(Answer.Addresses));
  { cut off anywhere it never does harm }
  for I := Length(Query) to Length(kResponse) - 20 do
  begin
    EXPECT_TRUE(ParseDnsResponse(Copy(kResponse, 1, I), Query, Answer));
    EXPECT_EQ(0, Length(Answer.Addresses));
  end;
end;

procedure ResolveWithoutServers;
var
  Resolver: THostResolver;
  Config: TDnsConfig;
  List: TIPAddressList;

  procedure Check(const Host, Expected: RawByteString);
  begin
    EXPECT_EQ(OK, Resolver.Resolve(Host, List), Host);
    if List <> nil then EXPECT_EQ(Expected, IPAddressToString(List[0]), Host);
  end;

begin
  Resolver := THostResolver.Create;
  Config := ParseResolvConf('');
  Resolver.SetConfig(Config, ParseHosts('10.0.0.1 box'#10'2001:db8::1 box'));
  Check('127.0.0.2', '127.0.0.2');
  Check('::1', '::1');
  Check('localhost', '127.0.0.1');
  Check('foo.localhost.', '127.0.0.1');
  Check('BOX', '2001:db8::1');
  EXPECT_EQ(2, Length(List));
  EXPECT_EQ(ERR_NAME_NOT_RESOLVED, Resolver.Resolve('no name', List));
  Resolver.Free;
end;

procedure RegisterTests;
begin
  TEST('DnsHostsTest', 'ParseHosts', @ParseHosts_);
  TEST('DnsConfigTest', 'ParseResolvConf', @ParseResolvConf_);
  TEST('DnsTransactionTest', 'PrepareSearch', @PrepareSearch_);
  TEST('DnsNamesUtilTest', 'DottedNameToNetwork', @DottedName);
  TEST('DnsQueryTest', 'Constructor', @QueryConstructor);
  TEST('DnsResponseTest', 'InitParse', @InitParse);
  TEST('DnsResponseTest', 'InitParseWrong', @InitParseWrong);
  TEST('HostResolverTest', 'ResolveWithoutServers', @ResolveWithoutServers);
end;

end.
