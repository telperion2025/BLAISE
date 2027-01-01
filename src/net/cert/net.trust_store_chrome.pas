{ net.trust_store_chrome - the certificates that Chrome trusts without anybody's
  signature, the roots, and those a user has added.
  Ported from net/cert/internal/trust_store_chrome.cc, Chromium 150.0.7871.323.
  Copyright 2021 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The roots are those of the version that is ported: tools/net.py puts them into
    the program. Chrome gets newer ones over the network.
  - A few roots may only be used for certificates that were written into the public
    logs before a certain day: their owners have lost Chrome's trust. The original
    looks at the times in the logs' signatures, and only if it checks these. Here the
    day on which the certificate begins to be good counts.
  - Left out: extended validation, the lists of the European Union, and Merkle trees. }
unit net.trust_store_chrome;

{$mode delphi}{$H+}

interface

uses boringssl.pki.certificate, boringssl.pki.verify, net.x509_certificate;

type
  TTrustStoreChrome = class
  private
    FRoots: TParsedCertificateList;
    FSctNotAfter: array of Int64;
    FStore: TTrustStore;
    FAdded: TParsedCertificateList;
  public
    { with Chrome's roots in it }
    constructor Create;
    destructor Destroy; override;
    { the certificate of a user or a company, such as that of a proxy; without any
      conditions }
    procedure AddTrustedRoot(const Der: RawByteString);
    { those of a file; how many there were }
    function AddTrustedRootsFromPEM(const Pem: RawByteString): LongInt;
    { whether it is one of Chrome's own }
    function IsKnownRoot(Cert: TParsedCertificate): Boolean;
    { Seconds since 1970, after which certificates under this root are not good any
      more; 0 for no limit, and always so for one the user has added. }
    function NotAfterFor(Cert: TParsedCertificate): Int64;
    { to build paths with }
    property Store: TTrustStore read FStore;
  end;

{ the one that all connections use; it reads the roots when it is first asked for }
function TrustStoreChrome: TTrustStoreChrome;

implementation

uses base.strings.string_view, base.base64, boringssl.pki.errors;

type
  TChromeRoot = record
    { whether its own dates and limits count }
    EnforceExpiry, EnforceConstraints: Boolean;
    { seconds since 1970, or 0 }
    SctNotAfter: Int64;
    { in base64 }
    Certificate: PAnsiChar;
  end;

{$I net.chrome_root_store.inc}

var
  TheStore: TTrustStoreChrome;

function TrustStoreChrome: TTrustStoreChrome;
begin
  if TheStore = nil then TheStore := TTrustStoreChrome.Create;
  Result := TheStore;
end;

constructor TTrustStoreChrome.Create;
var
  I: SizeInt;
  Der: RawByteString;
  Errors: TCertErrors;
  Trust: TCertificateTrust;
begin
  FStore := TTrustStore.Create;
  SetLength(FRoots, System.Length(kChromeRoots));
  SetLength(FSctNotAfter, System.Length(kChromeRoots));
  for I := 0 to High(kChromeRoots) do
  begin
    Base64Decode(SV(RawByteString(kChromeRoots[I].Certificate)), Der);
    FRoots[I] := ParseCertificate(Der, Errors);
    FSctNotAfter[I] := kChromeRoots[I].SctNotAfter;
    Trust := TCertificateTrust.Make(TRUSTED_ANCHOR);
    Trust.EnforceAnchorExpiry := kChromeRoots[I].EnforceExpiry;
    Trust.EnforceAnchorConstraints := kChromeRoots[I].EnforceConstraints;
    FStore.AddCertificate(FRoots[I], Trust);
  end;
end;

destructor TTrustStoreChrome.Destroy;
begin
  FStore.Free;
  inherited;
end;

procedure TTrustStoreChrome.AddTrustedRoot(const Der: RawByteString);
var
  Cert: IParsedCertificate;
  Errors: TCertErrors;
begin
  Cert := ParseCertificate(Der, Errors);
  if Cert = nil then Exit;
  System.Insert(Cert, FAdded, MaxInt);
  { also if Chrome has it already, with its conditions }
  FStore.AddTrustAnchor(Cert);
end;

function TTrustStoreChrome.AddTrustedRootsFromPEM(const Pem: RawByteString): LongInt;
var
  Certs: TByteStrings;
  I: SizeInt;
begin
  Certs := CertificatesFromPEM(Pem);
  for I := 0 to High(Certs) do AddTrustedRoot(Certs[I]);
  Result := System.Length(Certs);
end;

{ the place of a certificate in a list, or -1 }
function IndexOf(const List: TParsedCertificateList; Cert: TParsedCertificate): SizeInt;
var I: SizeInt;
begin
  for I := 0 to High(List) do
    if (List[I].Get = Cert) or (List[I].Get.Der = Cert.Der) then Exit(I);
  Result := -1;
end;

function TTrustStoreChrome.IsKnownRoot(Cert: TParsedCertificate): Boolean;
begin
  Result := IndexOf(FRoots, Cert) >= 0;
end;

function TTrustStoreChrome.NotAfterFor(Cert: TParsedCertificate): Int64;
var I: SizeInt;
begin
  Result := 0;
  if IndexOf(FAdded, Cert) >= 0 then Exit;
  I := IndexOf(FRoots, Cert);
  if I >= 0 then Result := FSctNotAfter[I];
end;

finalization
  TheStore.Free;
end.
