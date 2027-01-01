{ url.scheme_host_port - the three parts of a web address that say whom one is
  talking to. Ported from url/scheme_host_port.h and .cc, Chromium
  150.0.7871.323. Copyright 2015 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  For questions of safety there are origins, which are made of these: two
  that are the same here may belong to pages that must not see each other.

    A := TSchemeHostPort.Create(GURL('https://example.com/a?b'));
    A.Scheme is https, A.Host example.com, A.Port 443

  It is not valid when the scheme is not standard, as with data: and blob:,
  or when the parts are not canonical. A file: address may have no host.

  What is different here: the counting of memory is left out. }
unit url.scheme_host_port;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses base.strings.string_view, url.url_parse, url.gurl;

type
  { are the parts known to be canonical, or is that to be found out? }
  TConstructPolicy = (CHECK_CANONICALIZATION, ALREADY_CANONICALIZED);

  TSchemeHostPort = record
  private
    FScheme, FHost: RawByteString;
    FPort: Word;
    { the text, and where its parts are in it }
    function SerializeInternal(var Parsed: TParsed): RawByteString;
  public
    { one that is not valid }
    class operator Initialize(var A: TSchemeHostPort);
    { Host is what a canonical address would have: small letters, no
      international ones, IPv6 in brackets }
    constructor Create(const AScheme, AHost: RawByteString; APort: Word;
      Policy: TConstructPolicy = TConstructPolicy.CHECK_CANONICALIZATION); overload;
    constructor Create(const Url: TGURL); overload;
    property Scheme: RawByteString read FScheme;
    { empty for file:///, and if it is not valid }
    property Host: RawByteString read FHost;
    { 0 also if the scheme has none }
    property Port: Word read FPort;
    function IsValid: Boolean;
    { http://example.com, with the port if it is not the scheme's own }
    function Serialize: RawByteString;
    function GetURL: TGURL;
    { WebView of old Android: its pages have addresses that are not right }
    class function ShouldDiscardHostAndPort(const AScheme: RawByteString): Boolean; static;
    class operator Equal(const A, B: TSchemeHostPort): Boolean;
    class operator NotEqual(const A, B: TSchemeHostPort): Boolean;
    { by port, then scheme, then host }
    class operator LessThan(const A, B: TSchemeHostPort): Boolean;
  end;

implementation

uses base.strings.string_number_conversions, url.url_canon, url.url_constants, url.url_util;

function Contains(const Schemes: TStringArray; const Scheme: RawByteString): Boolean;
var S: RawByteString;
begin
  for S in Schemes do
    if S = Scheme then Exit(True);
  Result := False;
end;

{ does the canonicalizer leave it as it is? }
function IsCanonicalHost(const Host: RawByteString; IsFileScheme: Boolean): Boolean;
var
  Output: TCanonOutput;
  HostInfo: TCanonHostInfo;
begin
  if IsFileScheme then CanonicalizeFileHostVerbose(SV(Host), Component(0, Length(Host)), Output, HostInfo)
  else CanonicalizeSpecialHostVerbose(SV(Host), Component(0, Length(Host)), Output, HostInfo);
  if HostInfo.OutHost.IsNonempty and (HostInfo.Family <> TFamily.BROKEN) then
  begin
    Assert(HostInfo.OutHost.Len = Output.Length);
    Result := Output.View = Host;
  end
  { an empty host has nothing that could be wrong }
  else Result := Host = '';
end;

{ Blink's ShouldTreatAsOpaqueOrigin must know the same }
function IsValidInput(const Scheme, Host: RawByteString; Port: Word; Policy: TConstructPolicy): Boolean;
var
  SchemeType: TSchemeType;

  { It takes some time to find out, so it is not done for what comes from an
    address }
  function HostIsCanonical: Boolean;
  begin
    Assert((Policy = TConstructPolicy.CHECK_CANONICALIZATION) or IsCanonicalHost(Host, Scheme = kFileScheme));
    Result := (Policy = TConstructPolicy.ALREADY_CANONICALIZED) or IsCanonicalHost(Host, Scheme = kFileScheme);
  end;

begin
  Result := False;
  { about: and its like are opaque origins }
  if (Scheme = '') or Contains(GetNoAccessSchemes, Scheme) then Exit;
  if not GetStandardSchemeType(SV(Scheme), SchemeType) then
    { local ones that are not standard may be origins; their host can be
      empty }
    Exit(Contains(GetLocalSchemes, Scheme) or AllowNonStandardSchemesForAndroidWebView);
  case SchemeType of
    TSchemeType.SCHEME_WITH_HOST_AND_PORT, TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION:
      { these need a host, since they are on the net }
      Result := (Host <> '') and HostIsCanonical;
    TSchemeType.SCHEME_WITH_HOST:
      { only file: may do without a host }
      Result := (Port = 0) and ((Host <> '') or (Scheme = kFileScheme)) and HostIsCanonical;
    { filesystem: is made of the address inside, never of itself }
    TSchemeType.SCHEME_WITHOUT_AUTHORITY: ;
  end;
end;

class operator TSchemeHostPort.Initialize(var A: TSchemeHostPort);
begin
  A.FPort := 0;
end;

constructor TSchemeHostPort.Create(const AScheme, AHost: RawByteString; APort: Word; Policy: TConstructPolicy);
var
  H: RawByteString;
  P: Word;
begin
  { the parts of such an address mean nothing, so none are kept }
  if ShouldDiscardHostAndPort(AScheme) then
  begin
    H := '';
    P := 0;
  end
  else
  begin
    H := AHost;
    P := APort;
  end;
  if IsValidInput(AScheme, H, P, Policy) then
  begin
    FScheme := AScheme;
    FHost := H;
    FPort := P;
  end
  { one that is not right becomes one that is not valid; nothing of it stays }
  else
  begin
    FScheme := '';
    FHost := '';
    FPort := 0;
  end;
end;

constructor TSchemeHostPort.Create(const Url: TGURL);
var P: LongInt;
begin
  if not Url.IsValid then
  begin
    Self := Default(TSchemeHostPort);
    Exit;
  end;
  P := Url.EffectiveIntPort;
  { 0 stands for a scheme without ports }
  if P = PORT_UNSPECIFIED then P := 0;
  Assert((P >= 0) and (P <= 65535));
  Self := TSchemeHostPort.Create(Url.Scheme, Url.Host, P, TConstructPolicy.ALREADY_CANONICALIZED);
end;

function TSchemeHostPort.IsValid: Boolean;
begin
  Result := FScheme <> '';
end;

function TSchemeHostPort.SerializeInternal(var Parsed: TParsed): RawByteString;
var
  DefaultPort: LongInt;
  P: RawByteString;
begin
  Result := '';
  if not IsValid then Exit;
  Parsed.Scheme := Component(0, Length(FScheme));
  Result := FScheme + kStandardSchemeSeparator;
  if FHost <> '' then
  begin
    Parsed.Host := Component(Length(Result), Length(FHost));
    Result := Result + FHost;
  end;
  { without one, the scheme has no ports, or none that is known }
  DefaultPort := DefaultPortForScheme(SV(FScheme));
  { the default one is not written, so that the text is canonical }
  if (DefaultPort = PORT_UNSPECIFIED) or (FPort = DefaultPort) then Exit;
  P := NumberToString(FPort);
  Result := Result + ':';
  Parsed.Port := Component(Length(Result), Length(P));
  Result := Result + P;
end;

function TSchemeHostPort.Serialize: RawByteString;
var Parsed: TParsed;
begin
  Result := SerializeInternal(Parsed);
end;

function TSchemeHostPort.GetURL: TGURL;
var
  Parsed: TParsed;
  S: RawByteString;
begin
  S := SerializeInternal(Parsed);
  if not IsValid then Exit(TGURL.Create(S, Parsed, False));
  if FHost = '' then
  begin
    { file:// becomes file:/// }
    CHECK((FScheme = kFileScheme) or not IsStandardScheme(SV(FScheme)));
    Exit(GURL(S));
  end;
  { a canonical address has a slash behind the host }
  if IsStandardScheme(SV(FScheme)) then
  begin
    Parsed.Path := Component(Length(S), 1);
    S := S + '/';
  end;
  Result := TGURL.Create(S, Parsed, True);
end;

class function TSchemeHostPort.ShouldDiscardHostAndPort(const AScheme: RawByteString): Boolean;
begin
  Result := IsAndroidWebViewHackEnabledScheme(SV(AScheme));
end;

class operator TSchemeHostPort.Equal(const A, B: TSchemeHostPort): Boolean;
begin
  Result := (A.FPort = B.FPort) and (A.FScheme = B.FScheme) and (A.FHost = B.FHost);
end;

class operator TSchemeHostPort.NotEqual(const A, B: TSchemeHostPort): Boolean;
begin
  Result := not (A = B);
end;

class operator TSchemeHostPort.LessThan(const A, B: TSchemeHostPort): Boolean;
begin
  { numbers first, as they are faster to compare than texts }
  if A.FPort <> B.FPort then Result := A.FPort < B.FPort
  else if A.FScheme <> B.FScheme then Result := A.FScheme < B.FScheme
  else Result := A.FHost < B.FHost;
end;

end.
