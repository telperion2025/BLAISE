{ net.proxy_config - which proxy to ask for an address, if any.
  Ported from net/proxy_resolution/proxy_config_service_linux.cc (the part that reads the
  environment), proxy_host_matching_rules.cc and net/base/scheme_host_port_matcher_rule.cc,
  Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Where a network lets nobody out directly there is a proxy: a computer that asks for
  one. Which one it is stands in http_proxy, https_proxy or all_proxy, and which hosts
  are asked directly all the same in no_proxy.

  What is different here:
  - Only proxies that speak HTTP. Others (SOCKS, HTTPS) give an error rather than a
    connection that goes past the proxy: whoever has set one wants it used.
  - The names of the variables may be in capitals too, as many programs have them. }
unit net.proxy_config;

{$mode delphi}{$H+}

interface

uses url.gurl, net.http_util;

type
  TProxyServer = record
    { '' if there is none: directly }
    Host: RawByteString;
    Port: Word;
    { what a name and password give for the header Proxy-Authorization, or '' }
    Authorization: RawByteString;
    { there is one, but we cannot speak with it }
    Unsupported: Boolean;
    function IsDirect: Boolean;
  end;

  TProxyConfig = record
    { for http, https, ws and wss: the last two like https, as in Chromium }
    Http, Https: TProxyServer;
    Bypass: TStringArray;
    function Resolve(const Url: TGURL): TProxyServer;
    function ShouldBypassProxy(const Url: TGURL): Boolean;
  end;

{ 'http://name:password@proxy.example:8080', or only 'proxy.example' }
function ParseProxyServer(const Text: RawByteString): TProxyServer;
function ParseBypassRules(const Text: RawByteString): TStringArray;
{ from http_proxy and so on }
function ProxyConfigFromEnvironment: TProxyConfig;

implementation

uses
  base.strings.string_view, base.strings.string_number_conversions, base.base64, blaise.platform, net.ip_address,
  url.url_util, net.url_util;

function TProxyServer.IsDirect: Boolean;
begin
  Result := (Host = '') and not Unsupported;
end;

function ParseProxyServer(const Text: RawByteString): TProxyServer;
var
  Url: TGURL;
  S: RawByteString;
begin
  Result := Default(TProxyServer);
  S := TrimLWS(Text);
  if (S = '') or EqualsNoCase(S, 'direct://') then Exit;
  if Pos('://', S) = 0 then S := 'http://' + S;
  Url := TGURL.Create(SV(S));
  if not Url.IsValid or (Url.Scheme <> 'http') then
  begin
    Result.Unsupported := True;
    Exit;
  end;
  Result.Host := Url.HostNoBrackets;
  Result.Port := Url.EffectiveIntPort;
  if Url.HasUsername or Url.HasPassword then
    Result.Authorization := 'Basic ' + Base64Encode(SV(
      DecodeUrlEscapeSequences(Url.UsernamePiece, TDecodeUrlMode.kUtf8OrIsomorphic) + ':' +
      DecodeUrlEscapeSequences(Url.PasswordPiece, TDecodeUrlMode.kUtf8OrIsomorphic)));
end;

function ParseBypassRules(const Text: RawByteString): net.http_util.TStringArray;
var I: SizeInt;
begin
  Result := SplitValues(Text, ',');
  { both 'example.com' and '.example.com' mean the host and all under it }
  for I := 0 to High(Result) do Result[I] := LowerCase(Result[I]);
end;

{ 'google.com' for www.google.com, and also for notgoogle.com: that is how Chromium has
  it for the environment }
function EndsWith(const S, Suffix: RawByteString): Boolean;
begin
  Result := (Length(S) >= Length(Suffix)) and
    (Copy(S, Length(S) - Length(Suffix) + 1, Length(Suffix)) = Suffix);
end;

{ Rule: 'host', '*.host', '.host', 'host:port', '10.0.0.0/8', '[::1]:80', '<local>' }
function RuleMatches(const Rule, Host: RawByteString; const Address: TIPAddress; Port: LongInt): Boolean;
var
  Name, Rest: RawByteString;
  Prefix: TIPAddress;
  Wanted, At: LongInt;
begin
  Result := False;
  Name := Rule;
  { a name without a dot is in the same house }
  if Name = '<local>' then Exit((Address = '') and (Pos('.', Host) = 0));
  At := Pos('://', Name);
  if At > 0 then Delete(Name, 1, At + 2);
  At := Pos('/', Name);
  if At > 0 then
  begin
    { all addresses that begin with the same bits }
    if not ParseIPLiteral(Copy(Name, 1, At - 1), Prefix) or
      not StringToInt(SV(Copy(Name, At + 1, 3)), Wanted) or (Wanted < 0) or (Wanted > 8 * Length(Prefix)) then Exit;
    Exit((Address <> '') and IPAddressMatchesPrefix(Address, Prefix, Wanted));
  end;
  { a port, unless the colon is one of an address of IPv6 }
  if not ParseIPLiteral(Name, Prefix) then
  begin
    At := Length(Name);
    while (At > 0) and (Name[At] in ['0'..'9']) do Dec(At);
    if (At > 0) and (At < Length(Name)) and (Name[At] = ':') then
    begin
      Rest := Copy(Name, At + 1, MaxInt);
      if not StringToInt(SV(Rest), Wanted) or (Wanted <> Port) then Exit;
      SetLength(Name, At - 1);
    end;
    if (Name <> '') and (Name[1] = '[') then Name := Copy(Name, 2, Length(Name) - 2);
  end;
  if ParseIPLiteral(Name, Prefix) then Exit(Address = Prefix);
  if (Name <> '') and (Name[1] = '*') then Delete(Name, 1, 1);
  if (Name <> '') and (Name[1] = '.') and (Copy(Name, 2, MaxInt) = Host) then Exit(True);
  Result := EndsWith(Host, Name);
end;

function TProxyConfig.ShouldBypassProxy(const Url: TGURL): Boolean;
var
  Host: RawByteString;
  Address: TIPAddress;
  I: SizeInt;
begin
  Host := Url.HostNoBrackets;
  if not ParseIPLiteral(Host, Address) then Address := '';
  { no proxy knows what is on this computer, or on its own wire }
  if IsLocalhost(Url) then Exit(True);
  if (Length(Address) = 4) and IPAddressMatchesPrefix(Address, IPAddress(169, 254, 0, 0), 16) then Exit(True);
  if (Length(Address) = 16) and (Ord(Address[1]) = $FE) and (Ord(Address[2]) and $C0 = $80) then Exit(True);
  for I := 0 to High(Bypass) do
    if RuleMatches(Bypass[I], Host, Address, Url.EffectiveIntPort) then Exit(True);
  Result := False;
end;

function TProxyConfig.Resolve(const Url: TGURL): TProxyServer;
begin
  if Url.Scheme = 'http' then Result := Http else Result := Https;
  if not Result.IsDirect and ShouldBypassProxy(Url) then Result := Default(TProxyServer);
end;

function ProxyConfigFromEnvironment: TProxyConfig;

  function Get(const Name: RawByteString): RawByteString;
  var P: PAnsiChar;
  begin
    P := PlatformEnv(Name);
    if (P = nil) or (P^ = #0) then P := PlatformEnv(System.UpCase(Name));
    Result := P;
  end;

begin
  Result.Http := ParseProxyServer(Get('all_proxy'));
  Result.Https := Result.Http;
  if Result.Http.IsDirect then
  begin
    Result.Http := ParseProxyServer(Get('http_proxy'));
    Result.Https := ParseProxyServer(Get('https_proxy'));
  end;
  Result.Bypass := ParseBypassRules(Get('no_proxy'));
end;

end.
