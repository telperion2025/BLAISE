{ net.x509_certificate - certificates as the network sees them: whether one is for
  a host, and how they are written as text.
  Ported from parts of net/cert/x509_certificate.cc, and bssl's pki/pem.cc,
  Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: the certificate itself is TParsedCertificate of
  BoringSSL's part; there is no second class around it. }
unit net.x509_certificate;

{$mode delphi}{$H+}

interface

uses boringssl.pki.certificate;

type
  { names and addresses, or whole certificates, as strings }
  TByteStrings = array of RawByteString;

{ Whether a certificate with these names and addresses (of 4 or 16 bytes) is for the
  host. *.foo.com is for one more part before foo.com, and nothing else has a
  meaning: neither w*.foo.com nor *.com. }
function VerifyHostname(const Hostname: RawByteString; const DnsNames, IpAddrs: TByteStrings): Boolean;
{ the same for the names that are in a certificate }
function VerifyNameMatch(Cert: TParsedCertificate; const Hostname: RawByteString): Boolean;
{ the names and addresses that a certificate is for }
procedure GetSubjectAltName(Cert: TParsedCertificate; out DnsNames, IpAddrs: TByteStrings);

{ Text between -----BEGIN CERTIFICATE----- and END: all certificates of it. What
  cannot be read is passed over. }
function CertificatesFromPEM(const Pem: RawByteString): TByteStrings;

implementation

uses
  base.strings.string_view, base.base64, url.url_canon, boringssl.bytestring, boringssl.pki.names, net.url_util,
  net.registry_controlled_domain;

{ foo.example.com is foo and .example.com }
procedure SplitAtDot(const Name: RawByteString; out Host, Domain: RawByteString);
var Dot: SizeInt;
begin
  Dot := System.Pos(RawByteString('.'), Name);
  if Dot = 0 then Dot := System.Length(Name) + 1;
  Host := System.Copy(Name, 1, Dot - 1);
  Domain := System.Copy(Name, Dot, MaxInt);
end;

function IsOnlyDigitsAndDots(const Name: RawByteString): Boolean;
var C: AnsiChar;
begin
  for C in Name do
    if not (C in ['0'..'9', '.']) then Exit(False);
  Result := True;
end;

function VerifyHostname(const Hostname: RawByteString; const DnsNames, IpAddrs: TByteStrings): Boolean;
var
  Info: TCanonHostInfo;
  Reference, ReferenceHost, ReferenceDomain, Presented, PresentedHost, PresentedDomain, Address: RawByteString;
  AllowWildcards: Boolean;
  RegistryLength, I: SizeInt;
begin
  Result := False;
  { The words are those of RFC 6125: the reference is the host that is wanted, and
    what is presented is what the server says it is. }
  Reference := CanonicalizeHostSupportsBareIPV6(Hostname, Info);
  if Reference = '' then Exit;

  { an address must be there as an address: as a name it does not count }
  if Info.IsIPAddress then
  begin
    SetString(Address, PAnsiChar(@Info.Address[0]), Info.AddressLength);
    for I := 0 to High(IpAddrs) do
      if IpAddrs[I] = Address then Exit(True);
    Exit;
  end;

  if (Reference = '.') or not IsCanonicalizedHostCompliant(Reference) then Exit;
  if Reference[System.Length(Reference)] = '.' then System.Delete(Reference, System.Length(Reference), 1);
  SplitAtDot(Reference, ReferenceHost, ReferenceDomain);

  { Nobody can own all of *.com or *.co.uk, so these are never right, and neither is a
    wildcard under an ending that is not known. *.appspot.com is, as one company owns
    it. So there are always at least two parts after the wildcard. }
  AllowWildcards := False;
  if ReferenceDomain <> '' then
  begin
    RegistryLength := GetCanonicalHostRegistryLength(Reference, INCLUDE_UNKNOWN_REGISTRIES,
      EXCLUDE_PRIVATE_REGISTRIES);
    AllowWildcards := ((RegistryLength = 0) or (RegistryLength <> System.Length(ReferenceDomain) - 1)) and
      not IsOnlyDigitsAndDots(Reference);
  end;

  for I := 0 to High(DnsNames) do
  begin
    { a zero in the middle of a name was once a way to cheat }
    if (DnsNames[I] = '') or (System.Pos(RawByteString(#0), DnsNames[I]) > 0) then Continue;
    Presented := LowerCase(DnsNames[I]);
    if Presented[System.Length(Presented)] = '.' then System.Delete(Presented, System.Length(Presented), 1);
    { the wildcard stands for one character at least }
    if System.Length(Presented) > System.Length(Reference) then Continue;
    SplitAtDot(Presented, PresentedHost, PresentedDomain);
    if PresentedDomain <> ReferenceDomain then Continue;
    if PresentedHost = '*' then
    begin
      if AllowWildcards then Exit(True);
    end
    else if PresentedHost = ReferenceHost then Exit(True);
  end;
end;

procedure GetSubjectAltName(Cert: TParsedCertificate; out DnsNames, IpAddrs: TByteStrings);
var I: SizeInt;
begin
  DnsNames := nil;
  IpAddrs := nil;
  if not Cert.HasSubjectAltNames then Exit;
  for I := 0 to High(Cert.SubjectAltNames.Names) do
    with Cert.SubjectAltNames.Names[I] do
      case Kind of
        DNS_NAME: System.Insert(CBS_string(Value), DnsNames, MaxInt);
        IP_ADDRESS: System.Insert(CBS_string(Value), IpAddrs, MaxInt);
      end;
end;

function VerifyNameMatch(Cert: TParsedCertificate; const Hostname: RawByteString): Boolean;
var DnsNames, IpAddrs: TByteStrings;
begin
  GetSubjectAltName(Cert, DnsNames, IpAddrs);
  Result := VerifyHostname(Hostname, DnsNames, IpAddrs);
end;

function CertificatesFromPEM(const Pem: RawByteString): TByteStrings;
const
  kBegin: RawByteString = '-----BEGIN CERTIFICATE-----';
  kEnd: RawByteString = '-----END CERTIFICATE-----';
var
  First, Last: SizeInt;
  Der: RawByteString;
begin
  Result := nil;
  Last := 1;
  repeat
    First := System.Pos(kBegin, Pem, Last);
    if First = 0 then Break;
    Inc(First, System.Length(kBegin));
    Last := System.Pos(kEnd, Pem, First);
    if Last = 0 then Break;
    { the ends of the lines do not count }
    if Base64Decode(SV(System.Copy(Pem, First, Last - First)), Der, TBase64DecodePolicy.kForgiving) then
      System.Insert(Der, Result, MaxInt);
  until False;
end;

end.
