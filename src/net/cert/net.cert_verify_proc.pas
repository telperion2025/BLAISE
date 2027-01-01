{ net.cert_verify_proc - may the certificate of a server be trusted? It must be for
  the host, be good today, and lead to a root.
  Ported from net/cert/cert_verify_proc.cc, cert_verify_proc_builtin.cc and
  cert_status_flags.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Whether a certificate has been withdrawn is not looked up. Chrome gets a short
    list of such over the network, and does not ask for the others either.
  - Whether it is in the public logs is not checked (Certificate Transparency).
  - A maker's certificate that the server has left out is fetched with FetchIssuer,
    if there is one. Without it such a server cannot be trusted.
  - Left out: extended validation, the qualified certificates of the European Union,
    and the limit for one French root that is not in the list any more. }
unit net.cert_verify_proc;

{$mode delphi}{$H+}

interface

uses boringssl.pki.certificate, boringssl.pki.der, net.x509_certificate, net.trust_store_chrome;

const
  { ---- cert_status_flags_list.h: what is wrong ---- }
  CERT_STATUS_COMMON_NAME_INVALID = 1 shl 0;
  CERT_STATUS_DATE_INVALID = 1 shl 1;
  CERT_STATUS_AUTHORITY_INVALID = 1 shl 2;
  CERT_STATUS_INVALID = 1 shl 7;
  CERT_STATUS_NON_UNIQUE_NAME = 1 shl 10;
  CERT_STATUS_WEAK_KEY = 1 shl 11;
  CERT_STATUS_VALIDITY_TOO_LONG = 1 shl 15;

type
  TCertStatus = LongWord;

  TCertVerifyResult = record
    { the flags above }
    CertStatus: TCertStatus;
    { the way that was found, the server's first and the root last; if there was none,
      the best try }
    VerifiedCerts: TParsedCertificateList;
    { whether the root is one of Chrome's, not one that the user has added }
    IsIssuedByKnownRoot: Boolean;
    { what was wrong, for whoever wants to know exactly }
    Details: RawByteString;
  end;

  { fetches a certificate from an address with http; '' if it cannot }
  TFetchIssuer = function(const Uri: RawByteString): RawByteString;

var
  FetchIssuer: TFetchIssuer = nil;

{ Checks what a server has sent, its own certificate first, at a time. OK or the
  error of the network that says best what is wrong. }
function VerifyCertificate(const Certs: TByteStrings; const Hostname: RawByteString; Time: TGeneralizedTime;
  Store: TTrustStoreChrome; out VerifyResult: TCertVerifyResult): LongInt; overload;
{ now, and with the roots of Chrome }
function VerifyCertificate(const Certs: TByteStrings; const Hostname: RawByteString;
  out VerifyResult: TCertVerifyResult): LongInt; overload;

{ the error for the worst of the flags }
function MapCertStatusToNetError(Status: TCertStatus): LongInt;
{ whether it is good for longer than the makers of browsers and certificates have
  agreed upon }
function HasTooLongValidity(Cert: TParsedCertificate): Boolean;
{ whether the name can only be right within some house or company: such ones no public
  maker may give certificates for }
function IsHostnameNonUnique(const Hostname: RawByteString): Boolean;

implementation

uses
  url.url_canon, blaise.platform, boringssl.pki.errors, boringssl.pki.verify, net.net_errors, net.ip_address,
  net.url_util, net.registry_controlled_domain;

const
  kPathBuilderIterationLimit = 20;
  { longer keys are wanted in new certificates anyway }
  kMinRsaModulusLengthBits = 1024;
  kMaxVerificationMicros = 60 * 1000000;
  { how many certificates are fetched for one server }
  kMaxFetchesPerCert = 5;
  kChromeRootConstraintsFailed = 'Path does not satisfy CRS constraints';

type
  { what Chrome adds to the usual conditions }
  TPathBuilderDelegate = class(TSimplePathBuilderDelegate)
    Store: TTrustStoreChrome;
    Deadline: Int64;
    procedure CheckPathAfterVerification(const Certs: TParsedCertificateList; var Errors: TCertPathErrors); override;
    function IsDeadlineExpired: Boolean; override;
  end;

procedure TPathBuilderDelegate.CheckPathAfterVerification(const Certs: TParsedCertificateList;
  var Errors: TCertPathErrors);
var NotAfter: Int64;
begin
  NotAfter := Store.NotAfterFor(Certs[High(Certs)].Get);
  if (NotAfter <> 0) and (TimeToPosix(Certs[0].Get.NotBefore) > NotAfter) then
    Errors.OtherErrors.AddError(kChromeRootConstraintsFailed);
end;

function TPathBuilderDelegate.IsDeadlineExpired: Boolean;
begin
  Result := PlatformMicros > Deadline;
end;

function MapCertStatusToNetError(Status: TCertStatus): LongInt;
begin
  { What cannot be overlooked comes first. }
  if Status and CERT_STATUS_INVALID <> 0 then Exit(ERR_CERT_INVALID);
  if Status and CERT_STATUS_AUTHORITY_INVALID <> 0 then Exit(ERR_CERT_AUTHORITY_INVALID);
  if Status and CERT_STATUS_COMMON_NAME_INVALID <> 0 then Exit(ERR_CERT_COMMON_NAME_INVALID);
  if Status and CERT_STATUS_WEAK_KEY <> 0 then Exit(ERR_CERT_WEAK_KEY);
  if Status and CERT_STATUS_DATE_INVALID <> 0 then Exit(ERR_CERT_DATE_INVALID);
  if Status and CERT_STATUS_VALIDITY_TOO_LONG <> 0 then Exit(ERR_CERT_VALIDITY_TOO_LONG);
  if Status and CERT_STATUS_NON_UNIQUE_NAME <> 0 then Exit(ERR_CERT_NON_UNIQUE_NAME);
  Result := OK;
end;

function MapPathBuilderErrorsToCertStatus(const Errors: TCertPathErrors): TCertStatus;
begin
  Result := 0;
  if not Errors.ContainsHighSeverityErrors then Exit;
  if Errors.ContainsError(kUnacceptablePublicKey) then Result := Result or CERT_STATUS_WEAK_KEY;
  if Errors.ContainsError(kValidityFailedNotAfter) or Errors.ContainsError(kValidityFailedNotBefore) then
    Result := Result or CERT_STATUS_DATE_INVALID;
  if Errors.ContainsError(kDistrustedByTrustStore) or Errors.ContainsError(kVerifySignedDataFailed) or
    Errors.ContainsError(kNoIssuersFound) or Errors.ContainsError(kSubjectDoesNotMatchIssuer) or
    Errors.ContainsError(kDeadlineExceeded) or Errors.ContainsError(kIterationLimitExceeded) or
    Errors.ContainsError(kChromeRootConstraintsFailed) then
    Result := Result or CERT_STATUS_AUTHORITY_INVALID;
  { something else, so it was not made properly }
  if Result = 0 then Result := CERT_STATUS_INVALID;
end;

function HasTooLongValidity(Cert: TParsedCertificate): Boolean;
const
  kDay = 86400;
var
  Start, Expiry: Int64;
  Days: LongInt;
begin
  Start := TimeToPosix(Cert.NotBefore);
  Expiry := TimeToPosix(Cert.NotAfter);
  if Start > Expiry then Exit(True);
  { the later it was made, the shorter it may be }
  if Cert.NotBefore >= 20290315000000 then Days := 47
  else if Cert.NotBefore >= 20270315000000 then Days := 100
  else if Cert.NotBefore >= 20260315000000 then Days := 200
  else Days := 398;
  Result := Expiry - Start > Days * Int64(kDay);
end;

function IsHostnameNonUnique(const Hostname: RawByteString): Boolean;
var
  Info: TCanonHostInfo;
  Name, Address: RawByteString;
begin
  Name := CanonicalizeHostSupportsBareIPV6(Hostname, Info);
  { what is no name at all gets other errors }
  if Name = '' then Exit(False);
  if Info.IsIPAddress then
  begin
    SetString(Address, PAnsiChar(@Info.Address[0]), Info.AddressLength);
    Exit(not IsPubliclyRoutable(Address));
  end;
  Result := not HostHasRegistryControlledDomain(Name, EXCLUDE_UNKNOWN_REGISTRIES, EXCLUDE_PRIVATE_REGISTRIES) and
    not HostIsRegistryIdentifier(Name, EXCLUDE_PRIVATE_REGISTRIES);
end;

{ Tries all ways from Target to a root. If one certificate is missing in between, and
  the last one before the gap says where it can be had, it is fetched, and all is
  tried again. }
procedure BuildPath(const Target: IParsedCertificate; const Certs: TByteStrings; Time: TGeneralizedTime;
  Store: TTrustStoreChrome; out Path: TCertPath; out Found: Boolean);
var
  Delegate: TPathBuilderDelegate;
  Builder: TCertPathBuilder;
  Intermediates: TParsedCertificateList;
  Cert: IParsedCertificate;
  Errors: TCertErrors;
  I, Fetches: SizeInt;
  Uri, Der: RawByteString;
begin
  Path := Default(TCertPath);
  Intermediates := nil;
  for I := 1 to High(Certs) do
  begin
    Errors := Default(TCertErrors);
    Cert := ParseCertificate(Certs[I], Errors);
    { servers send all kinds of things, which do not matter if there is a way }
    if Cert <> nil then System.Insert(Cert, Intermediates, MaxInt);
  end;

  Delegate := TPathBuilderDelegate.Create(kMinRsaModulusLengthBits);
  Delegate.Store := Store;
  Delegate.Deadline := PlatformMicros + kMaxVerificationMicros;
  Fetches := 0;
  try
    repeat
      Builder := TCertPathBuilder.Create(Target, Store.Store, Delegate, Time, SERVER_AUTH);
      try
        for I := 0 to High(Intermediates) do Builder.AddIntermediate(Intermediates[I]);
        Builder.IterationLimit := kPathBuilderIterationLimit;
        Builder.Run;
        Found := Builder.HasValidPath;
        if System.Length(Builder.Paths) > 0 then Path := Builder.Paths[Builder.BestResultIndex];
      finally
        Builder.Free;
      end;

      if Found or not Assigned(FetchIssuer) or (Fetches = kMaxFetchesPerCert) or (Path.Certs = nil) or
        not Path.Errors.ContainsError(kNoIssuersFound) then Break;
      Cert := Path.Certs[High(Path.Certs)];
      Uri := '';
      for I := 0 to High(Cert.Get.CaIssuersUris) do
        if (Uri = '') and (System.Copy(Cert.Get.CaIssuersUris[I], 1, 7) = 'http://') then
          Uri := Cert.Get.CaIssuersUris[I];
      if Uri = '' then Break;
      Der := FetchIssuer(Uri);
      Errors := Default(TCertErrors);
      Cert := ParseCertificate(Der, Errors);
      if Cert = nil then Break;
      { it was there already, so it is no help }
      for I := 0 to High(Intermediates) do
        if Intermediates[I].Get.Der = Der then Exit;
      System.Insert(Cert, Intermediates, MaxInt);
      Inc(Fetches);
    until False;
  finally
    Delegate.Free;
  end;
end;

function VerifyCertificate(const Certs: TByteStrings; const Hostname: RawByteString; Time: TGeneralizedTime;
  Store: TTrustStoreChrome; out VerifyResult: TCertVerifyResult): LongInt;
var
  Target: IParsedCertificate;
  Errors: TCertErrors;
  Path: TCertPath;
  Found: Boolean;
  Status: TCertStatus;
begin
  VerifyResult := Default(TCertVerifyResult);
  if Certs = nil then Exit(ERR_CERT_INVALID);
  Target := ParseCertificate(Certs[0], Errors);
  if Target = nil then
  begin
    VerifyResult.CertStatus := CERT_STATUS_INVALID;
    VerifyResult.Details := Errors.ToDebugString;
    Exit(ERR_CERT_INVALID);
  end;

  BuildPath(Target, Certs, Time, Store, Path, Found);
  if Path.Certs = nil then Status := CERT_STATUS_AUTHORITY_INVALID
  else
  begin
    VerifyResult.VerifiedCerts := Path.Certs;
    VerifyResult.IsIssuedByKnownRoot := (Path.LastCertTrust.Kind in [TRUSTED_ANCHOR, TRUSTED_ANCHOR_OR_LEAF]) and
      Store.IsKnownRoot(Path.Certs[High(Path.Certs)].Get);
    Status := MapPathBuilderErrorsToCertStatus(Path.Errors);
    if not Found then
    begin
      if Status = 0 then Status := CERT_STATUS_INVALID;
      VerifyResult.Details := Path.ToDebugString;
    end;
  end;

  if not VerifyNameMatch(Target.Get, Hostname) then Status := Status or CERT_STATUS_COMMON_NAME_INVALID;
  { what public makers have promised, others need not keep }
  if VerifyResult.IsIssuedByKnownRoot then
  begin
    if HasTooLongValidity(Target.Get) then Status := Status or CERT_STATUS_VALIDITY_TOO_LONG;
    if IsHostnameNonUnique(Hostname) then Status := Status or CERT_STATUS_NON_UNIQUE_NAME;
  end;
  VerifyResult.CertStatus := Status;
  Result := MapCertStatusToNetError(Status);
end;

function VerifyCertificate(const Certs: TByteStrings; const Hostname: RawByteString;
  out VerifyResult: TCertVerifyResult): LongInt;
begin
  Result := VerifyCertificate(Certs, Hostname, TimeFromPosix(PlatformTimeOfDay div 1000000), TrustStoreChrome,
    VerifyResult);
end;

end.
