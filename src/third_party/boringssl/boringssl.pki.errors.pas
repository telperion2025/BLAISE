{ boringssl.pki.errors - what is wrong with certificates, in words. After
  pki/cert_errors.cc, cert_error_params.cc and common_cert_errors.cc of BoringSSL at
  the commit in versions.sh. Copyright 2016-2017 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  Reading and checking certificates does not stop at the first thing that is wrong,
  but collects errors, which make a chain invalid, and warnings, which do not. That
  is what the page about an unsafe connection has to say.

  What is different here:
  - What an error is, is its text. The original compares addresses of the texts.
  - The parameters of an error are its text already, lines and all, instead of
    objects that would write it. }
unit boringssl.pki.errors;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.bytestring;

type
  TCertErrorId = RawByteString;
  TCertErrorSeverity = (SEVERITY_WARNING, SEVERITY_HIGH);
  TCertError = record
    Severity: TCertErrorSeverity;
    Id: TCertErrorId;
    { further lines, or nothing }
    Params: RawByteString;
  end;

  { the errors of one certificate }
  PCertErrors = ^TCertErrors;
  TCertErrors = record
    Nodes: array of TCertError;
    procedure Add(Severity: TCertErrorSeverity; const Id: TCertErrorId; const Params: RawByteString);
    procedure AddError(const Id: TCertErrorId; const Params: RawByteString = '');
    procedure AddWarning(const Id: TCertErrorId; const Params: RawByteString = '');
    { whether this one is there as an error, not only as a warning }
    function ContainsError(const Id: TCertErrorId): Boolean;
    function ContainsHighSeverityErrors: Boolean;
    function ToDebugString: RawByteString;
  end;

  { those of a chain: by the place of the certificate, and those of no single one }
  TCertPathErrors = record
    CertErrors: array of TCertErrors;
    OtherErrors: TCertErrors;
    { good until the next call }
    function GetErrorsForCert(Index: SizeInt): PCertErrors;
    function ContainsError(const Id: TCertErrorId): Boolean;
    function ContainsHighSeverityErrors: Boolean;
    { If all errors are the same one, that and where it was first seen, with -1 for no
      single certificate; '' otherwise. }
    function FindSingleHighSeverityError(out Depth: SizeInt): TCertErrorId;
    { Names has the names of the certificates, for people }
    function ToDebugString(const Names: array of RawByteString): RawByteString;
  end;

const
  kInternalError = 'Internal error';
  kValidityFailedNotAfter = 'Time is after notAfter';
  kValidityFailedNotBefore = 'Time is before notBefore';
  kDistrustedByTrustStore = 'Distrusted by trust store';
  kSignatureAlgorithmMismatch = 'Certificate.signatureAlgorithm != TBSCertificate.signature';
  kChainIsEmpty = 'Chain is empty';
  kUnconsumedCriticalExtension = 'Unconsumed critical extension';
  kKeyCertSignBitNotSet = 'keyCertSign bit is not set';
  kKeyUsageIncorrectForRcsMlsClient = 'KeyUsage must have only the digitalSignature bit set for rcsMlsClient auth';
  kMaxPathLengthViolated = 'max_path_length reached';
  kBasicConstraintsIndicatesNotCa = 'Basic Constraints indicates not a CA';
  kTargetCertShouldNotBeCa =
    'Certificate has Basic Constraints indicating it is a CA when it should not be a CA';
  kMissingBasicConstraints = 'Does not have Basic Constraints';
  kNotPermittedByNameConstraints = 'Not permitted by name constraints';
  kTooManyNameConstraintChecks = 'Too many name constraints checks';
  kSubjectDoesNotMatchIssuer = 'subject does not match issuer';
  kVerifySignedDataFailed = 'VerifySignedData failed';
  kSignatureAlgorithmsDifferentEncoding =
    'Certificate.signatureAlgorithm is encoded differently than TBSCertificate.signature';
  kEkuLacksServerAuth = 'The extended key usage does not include server auth';
  kEkuLacksServerAuthButHasAnyEKU =
    'The extended key usage does not include server auth but instead includes anyExtendedKeyUsage';
  kEkuLacksClientAuth = 'The extended key usage does not include client auth';
  kEkuLacksClientAuthButHasAnyEKU =
    'The extended key usage does not include client auth but instead includes anyExtendedKeyUsage';
  kEkuHasProhibitedOCSPSigning =
    'The extended key usage includes OCSP signing which is not permitted for this use';
  kEkuHasProhibitedTimeStamping =
    'The extended key usage includes time stamping which is not permitted for this use';
  kEkuHasProhibitedCodeSigning =
    'The extended key usage includes code signing which is not permitted for this use';
  kEkuNotPresent = 'Certificate does not have extended key usage';
  kCertIsNotTrustAnchor = 'Certificate is not a trust anchor';
  kNoValidPolicy = 'No valid policy';
  kPolicyMappingAnyPolicy = 'PolicyMappings must not map anyPolicy';
  kFailedParsingSpki = 'Couldn''t parse SubjectPublicKeyInfo';
  kUnacceptableSignatureAlgorithm = 'Unacceptable signature algorithm';
  kUnacceptablePublicKey = 'Unacceptable public key';
  kNoIssuersFound = 'No matching issuer found';
  kDeadlineExceeded = 'Deadline exceeded';
  kIterationLimitExceeded = 'Iteration limit exceeded';
  kDepthLimitExceeded = 'Depth limit exceeded';

{ parameters: one or two pieces of DER in hexadecimal digits, or numbers }
function CertErrorDer(const Name: RawByteString; const Der: TCBS): RawByteString;
function CertErrorNumber(const Name: RawByteString; Value: Int64): RawByteString;
{ capital letters, as the errors have them }
function CertHexEncode(const Cbs: TCBS): RawByteString;

implementation

function CertHexEncode(const Cbs: TCBS): RawByteString;
const
  Digits: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  I: SizeInt;
begin
  SetLength(Result, Cbs.Len * 2);
  for I := 0 to Cbs.Len - 1 do
  begin
    Result[2 * I + 1] := Digits[Cbs.Data[I] shr 4];
    Result[2 * I + 2] := Digits[Cbs.Data[I] and 15];
  end;
end;

function CertErrorDer(const Name: RawByteString; const Der: TCBS): RawByteString;
begin
  Result := Name + ': ' + CertHexEncode(Der);
end;

function CertErrorNumber(const Name: RawByteString; Value: Int64): RawByteString;
var
  S: ShortString;
begin
  System.Str(Value, S);
  Result := Name + ': ' + S;
end;

{ TCertErrors }

procedure TCertErrors.Add(Severity: TCertErrorSeverity; const Id: TCertErrorId; const Params: RawByteString);
var
  N: SizeInt;
begin
  N := System.Length(Nodes);
  SetLength(Nodes, N + 1);
  Nodes[N].Severity := Severity;
  Nodes[N].Id := Id;
  Nodes[N].Params := Params;
end;

procedure TCertErrors.AddError(const Id: TCertErrorId; const Params: RawByteString);
begin
  Add(SEVERITY_HIGH, Id, Params);
end;

procedure TCertErrors.AddWarning(const Id: TCertErrorId; const Params: RawByteString);
begin
  Add(SEVERITY_WARNING, Id, Params);
end;

function TCertErrors.ContainsError(const Id: TCertErrorId): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Nodes) do
    if (Nodes[I].Severity = SEVERITY_HIGH) and (Nodes[I].Id = Id) then Exit(True);
  Result := False;
end;

function TCertErrors.ContainsHighSeverityErrors: Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Nodes) do
    if Nodes[I].Severity = SEVERITY_HIGH then Exit(True);
  Result := False;
end;

function TCertErrors.ToDebugString: RawByteString;
var
  I, J: SizeInt;
begin
  Result := '';
  for I := 0 to High(Nodes) do
  begin
    if Nodes[I].Severity = SEVERITY_WARNING then
      Result := Result + 'WARNING: '
    else
      Result := Result + 'ERROR: ';
    Result := Result + Nodes[I].Id + #10;
    if Nodes[I].Params = '' then Continue;
    { its lines two spaces further in }
    Result := Result + '  ';
    for J := 1 to System.Length(Nodes[I].Params) do
    begin
      Result := Result + Nodes[I].Params[J];
      if Nodes[I].Params[J] = #10 then Result := Result + '  ';
    end;
    Result := Result + #10;
  end;
end;

{ TCertPathErrors }

function TCertPathErrors.GetErrorsForCert(Index: SizeInt): PCertErrors;
begin
  if Index > High(CertErrors) then SetLength(CertErrors, Index + 1);
  Result := @CertErrors[Index];
end;

function TCertPathErrors.ContainsError(const Id: TCertErrorId): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(CertErrors) do
    if CertErrors[I].ContainsError(Id) then Exit(True);
  Result := OtherErrors.ContainsError(Id);
end;

function TCertPathErrors.ContainsHighSeverityErrors: Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(CertErrors) do
    if CertErrors[I].ContainsHighSeverityErrors then Exit(True);
  Result := OtherErrors.ContainsHighSeverityErrors;
end;

function TCertPathErrors.FindSingleHighSeverityError(out Depth: SizeInt): TCertErrorId;
var
  I, J: SizeInt;
  Errors: PCertErrors;
begin
  Result := '';
  Depth := -1;
  for I := -1 to High(CertErrors) do
  begin
    if I < 0 then
      Errors := @OtherErrors
    else
      Errors := @CertErrors[I];
    for J := 0 to High(Errors.Nodes) do
    begin
      if Errors.Nodes[J].Severity <> SEVERITY_HIGH then Continue;
      if Result = '' then
      begin
        Result := Errors.Nodes[J].Id;
        Depth := I;
      end
      else if Result <> Errors.Nodes[J].Id then
        Exit('');
    end;
  end;
end;

function TCertPathErrors.ToDebugString(const Names: array of RawByteString): RawByteString;
var
  I: SizeInt;
  S: RawByteString;
  Number: ShortString;
begin
  Result := '';
  for I := 0 to High(CertErrors) do
  begin
    S := CertErrors[I].ToDebugString;
    if S = '' then Continue;
    System.Str(I, Number);
    Result := Result + '----- Certificate i=' + Number;
    if I <= High(Names) then Result := Result + ' (' + Names[I] + ')';
    Result := Result + ' -----'#10 + S + #10;
  end;
  S := OtherErrors.ToDebugString;
  if S <> '' then Result := Result + '----- Other errors (not certificate specific) -----'#10 + S + #10;
end;

end.
