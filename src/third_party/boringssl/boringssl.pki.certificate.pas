{ boringssl.pki.certificate - reading a certificate. After pki/parsed_certificate.cc,
  parse_certificate.cc, certificate_policies.cc and extended_key_usage.cc of
  BoringSSL at the commit in versions.sh. Copyright 2015-2024 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0, see
  licences/apache-2.0.txt.

  A certificate says: this public key belongs to this name, from this day to that
  one, and I, the maker, have signed it. The part that is signed is the "TBS
  certificate", to be signed. Version 3, the only one in use, adds extensions, each
  with a kind and a flag "critical": whoever does not understand a critical one must
  refuse the certificate.

  This unit takes one apart and refuses what is not written as the rules want; it
  does not judge whether the certificate is any good. That is what
  boringssl.pki.verify does.

  What is different here:
  - A certificate is an object behind an interface, so that chains and stores can
    share it and the last one frees it. The pieces point into its bytes.
  - Of the extensions with addresses of the maker's servers only those where its own
    certificate can be found are kept; revocation lists are not read. }
unit boringssl.pki.certificate;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.bytestring, boringssl.evp, boringssl.pki.der, boringssl.pki.errors, boringssl.pki.names;

const
  { bits of the key usage }
  KEY_USAGE_BIT_DIGITAL_SIGNATURE = 0;
  KEY_USAGE_BIT_KEY_CERT_SIGN = 5;

type
  TParsedExtension = record
    Oid, Value: TCBS;
    Critical: Boolean;
  end;
  TParsedExtensions = array of TParsedExtension;

  { kinds of things, as bytes }
  TOidList = array of RawByteString;
  TPolicyMapping = record
    IssuerPolicy, SubjectPolicy: TCBS;
  end;

  TParsedCertificate = class;
  IParsedCertificate = interface
    function Get: TParsedCertificate;
  end;
  TParsedCertificateList = array of IParsedCertificate;

  TParsedCertificate = class(TInterfacedObject, IParsedCertificate)
  public
    { all of it, and the part that is signed }
    Der: RawByteString;
    TbsTlv: TCBS;
    { the algorithm as it stands outside of the signed part, and read; and inside }
    SignatureAlgorithmTlv, TbsSignatureAlgorithmTlv: TCBS;
    SignatureAlgorithm: TSignatureAlgorithm;
    SignatureValue: TBitString;

    { 1 to 3 }
    Version: LongInt;
    SerialNumber: TCBS;
    IssuerTlv, SubjectTlv, SpkiTlv: TCBS;
    NotBefore, NotAfter: TGeneralizedTime;
    { the names in the form in which they can be compared }
    NormalizedIssuer, NormalizedSubject: RawByteString;

    { a whole sequence, or nothing; and what is in it, in the order of the kinds }
    ExtensionsTlv: TCBS;
    Extensions: TParsedExtensions;

    HasBasicConstraints, IsCa, HasPathLen: Boolean;
    { how many certificates of makers may follow }
    PathLen: Byte;
    HasKeyUsage: Boolean;
    KeyUsage: TBitString;
    HasExtendedKeyUsage: Boolean;
    ExtendedKeyUsage: array of TCBS;
    HasSubjectAltNames: Boolean;
    SubjectAltNamesValue: TCBS;
    SubjectAltNames: TGeneralNames;
    HasNameConstraints: Boolean;
    NameConstraints: TNameConstraints;
    { where the maker's certificate is }
    CaIssuersUris: array of RawByteString;
    HasPolicyOids: Boolean;
    PolicyOids: TOidList;
    { -1 if they are not there }
    RequireExplicitPolicy, InhibitPolicyMapping, InhibitAnyPolicy: LongInt;
    HasPolicyConstraints: Boolean;
    PolicyMappings: array of TPolicyMapping;
    { numbers that tell apart several keys of one maker: of this certificate's key, and
      of the one it was signed with }
    HasSubjectKeyIdentifier, HasAuthorityKeyIdentifier: Boolean;
    SubjectKeyIdentifier, AuthorityKeyIdentifier: TCBS;

    function Get: TParsedCertificate;
    { its name for people, or '' }
    function SubjectName: RawByteString;
    function IssuerName: RawByteString;
  private
    function Parse(var Errors: TCertErrors): Boolean;
    function ParseTbs(var Errors: TCertErrors): Boolean;
    function ParseExtensions(Tlv: TCBS): Boolean;
    function UseExtensions(var Errors: TCertErrors): Boolean;
    function ParsePolicyConstraints(Value: TCBS): Boolean;
    function ParsePolicyMappings(Value: TCBS): Boolean;
    function ParseAuthorityInfoAccess(Value: TCBS): Boolean;
    function ParseAuthorityKeyIdentifier(Value: TCBS): Boolean;
  end;

{ nil if it is not one }
function ParseCertificate(const Der: RawByteString; var Errors: TCertErrors): IParsedCertificate;

{ The policies out of their extension, sorted. FailUnknownQualifiers refuses notes of
  kinds that are not known, as must be done if the extension is critical. }
function ParseCertificatePolicies(Value: TCBS; FailUnknownQualifiers: Boolean;
  out Oids: TOidList; var Errors: TCertErrors): Boolean;

implementation

const
  kContext = CBS_ASN1_CONTEXT_SPECIFIC;
  kContextConstructed = CBS_ASN1_CONTEXT_SPECIFIC or CBS_ASN1_CONSTRUCTED;

{ the order of the bytes, as the original's sorted map has it }
function CompareCBS(const A, B: TCBS): SizeInt;
var
  I: SizeInt;
begin
  I := 0;
  while (I < A.Len) and (I < B.Len) do
  begin
    if A.Data[I] <> B.Data[I] then Exit(SizeInt(A.Data[I]) - B.Data[I]);
    Inc(I);
  end;
  Result := A.Len - B.Len;
end;

{ the next element with its head, which must be a sequence }
function ReadSequenceTLV(var Cbs: TCBS; out Tlv: TCBS): Boolean;
begin
  Result := CBS_get_asn1_element(Cbs, Tlv, CBS_ASN1_SEQUENCE);
end;

{ the contents of a sequence after which nothing may follow }
function OnlySequence(Cbs: TCBS; out Contents: TCBS): Boolean;
begin
  Result := CBS_get_asn1(Cbs, Contents, CBS_ASN1_SEQUENCE) and (Cbs.Len = 0);
end;

function ReadUTCOrGeneralizedTime(var Cbs: TCBS; out Time: TGeneralizedTime): Boolean;
var
  Value: TCBS;
  Tag: TCBS_ASN1_TAG;
begin
  Time := 0;
  if not CBS_get_any_asn1(Cbs, Value, Tag) then Exit(False);
  if Tag = CBS_ASN1_UTCTIME then
    Result := ParseUTCTime(Value, Time)
  else
    Result := (Tag = CBS_ASN1_GENERALIZEDTIME) and ParseGeneralizedTime(Value, Time);
end;

{ the notes that a policy may carry, which nobody reads }
function ParsePolicyQualifiers(Qualifiers: TCBS; OnlyKnown: Boolean; var Errors: TCertErrors): Boolean;
var
  One, Oid, Qualifier: TCBS;
  Tag: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
begin
  Result := False;
  if Qualifiers.Len = 0 then
  begin
    Errors.AddError('The policy qualifiers SEQUENCE is empty');
    Exit;
  end;
  while Qualifiers.Len > 0 do
  begin
    if not CBS_get_asn1(Qualifiers, One, CBS_ASN1_SEQUENCE) or not CBS_get_asn1(One, Oid, CBS_ASN1_OBJECT) then Exit;
    if OnlyKnown and not CBS_mem_equal(Oid, kCpsPointerId) and not CBS_mem_equal(Oid, kUserNoticeId) then
    begin
      Errors.AddError('Unknown policy qualifier OID (not CPS or User Notice)', CertErrorDer('oid', Oid));
      Exit;
    end;
    if not CBS_get_any_asn1_element(One, Qualifier, Tag, HeaderLen) then
    begin
      Errors.AddError('PolicyQualifierInfo is missing qualifier');
      Exit;
    end;
    if One.Len > 0 then
    begin
      Errors.AddError('PolicyQualifierInfo has trailing data');
      Exit;
    end;
  end;
  Result := True;
end;

{ Sorts by halves, so that a certificate with thousands of policies does not cost much. }
procedure SortStrings(var A: TOidList; First, Last: SizeInt);
var
  I, J: SizeInt;
  Middle, T: RawByteString;
begin
  while First < Last do
  begin
    I := First;
    J := Last;
    Middle := A[First + (Last - First) div 2];
    repeat
      while A[I] < Middle do Inc(I);
      while A[J] > Middle do Dec(J);
      if I <= J then
      begin
        T := A[I];
        A[I] := A[J];
        A[J] := T;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    if J - First < Last - I then
    begin
      SortStrings(A, First, J);
      First := I;
    end
    else
    begin
      SortStrings(A, I, Last);
      Last := J;
    end;
  end;
end;

function ParseCertificatePolicies(Value: TCBS; FailUnknownQualifiers: Boolean;
  out Oids: TOidList; var Errors: TCertErrors): Boolean;
var
  Policies, One, Oid, Qualifiers: TCBS;
  N, I: SizeInt;
begin
  Oids := nil;
  Result := False;
  if not OnlySequence(Value, Policies) then Exit;
  if Policies.Len = 0 then
  begin
    Errors.AddError('Policies is an empty SEQUENCE');
    Exit;
  end;
  N := 0;
  while Policies.Len > 0 do
  begin
    if not CBS_get_asn1(Policies, One, CBS_ASN1_SEQUENCE) or not CBS_get_asn1(One, Oid, CBS_ASN1_OBJECT) then Exit;
    if N = System.Length(Oids) then SetLength(Oids, N * 2 + 4);
    Oids[N] := CBS_string(Oid);
    Inc(N);
    if One.Len = 0 then Continue;
    if not CBS_get_asn1(One, Qualifiers, CBS_ASN1_SEQUENCE) then Exit;
    if One.Len > 0 then
    begin
      Errors.AddError('PolicyInformation has trailing data');
      Exit;
    end;
    if not ParsePolicyQualifiers(Qualifiers, FailUnknownQualifiers or CBS_mem_equal(Oid, kAnyPolicyOid), Errors) then
    begin
      Errors.AddError('Failed parsing policy qualifiers');
      Exit;
    end;
  end;
  SetLength(Oids, N);
  SortStrings(Oids, 0, N - 1);
  for I := 1 to N - 1 do
    if Oids[I] = Oids[I - 1] then
    begin
      Errors.AddError('Policies contains duplicate OIDs', CertErrorDer('oid', CBS_of(Oids[I])));
      Exit;
    end;
  Result := True;
end;

{ TParsedCertificate }

function TParsedCertificate.Get: TParsedCertificate;
begin
  Result := Self;
end;

function NameOf(Tlv: TCBS): RawByteString;
var
  Contents: TCBS;
begin
  if not CBS_get_asn1(Tlv, Contents, CBS_ASN1_SEQUENCE) or not ConvertToRFC2253(Contents, Result) then Result := '';
end;

function TParsedCertificate.SubjectName: RawByteString;
begin
  Result := NameOf(SubjectTlv);
end;

function TParsedCertificate.IssuerName: RawByteString;
begin
  Result := NameOf(IssuerTlv);
end;

{ Sorts the extensions by kind, two of which may not be the same. }
function TParsedCertificate.ParseExtensions(Tlv: TCBS): Boolean;
var
  List, One, Flag: TCBS;
  E: TParsedExtension;
  HasFlag: Boolean;
  N, I: SizeInt;
  Order: SizeInt;
begin
  if not OnlySequence(Tlv, List) or (List.Len = 0) then Exit(False);
  N := 0;
  while List.Len > 0 do
  begin
    if not CBS_get_asn1(List, One, CBS_ASN1_SEQUENCE) or not CBS_get_asn1(One, E.Oid, CBS_ASN1_OBJECT) or
      not CBS_get_optional_asn1(One, Flag, HasFlag, CBS_ASN1_BOOLEAN) then
      Exit(False);
    { a flag that is false must be left out }
    E.Critical := False;
    if HasFlag and (not ParseBool(Flag, E.Critical) or not E.Critical) then Exit(False);
    if not CBS_get_asn1(One, E.Value, CBS_ASN1_OCTETSTRING) or (One.Len > 0) then Exit(False);
    SetLength(Extensions, N + 1);
    I := N;
    while I > 0 do
    begin
      Order := CompareCBS(Extensions[I - 1].Oid, E.Oid);
      if Order = 0 then Exit(False);
      if Order < 0 then Break;
      Extensions[I] := Extensions[I - 1];
      Dec(I);
    end;
    Extensions[I] := E;
    Inc(N);
  end;
  Result := True;
end;

{ the signed part }
function TParsedCertificate.ParseTbs(var Errors: TCertErrors): Boolean;
var
  Tbs, Piece, Validity, Whole: TCBS;
  Present, Negative: Boolean;
  Bits: TBitString;
  V: QWord;
  Tag: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
  Which: LongInt;

  function Fail(const Id: TCertErrorId): Boolean;
  begin
    Errors.AddError(Id);
    Result := False;
  end;

const
  kUniqueIds: array[1..2] of RawByteString = ('issuerUniqueId', 'subjectUniqueId');
begin
  Whole := TbsTlv;
  if not CBS_get_asn1(Whole, Tbs, CBS_ASN1_SEQUENCE) then Exit(Fail('Failed parsing TBSCertificate SEQUENCE'));

  { the version, counted from 0, and left out if it is that }
  Version := 1;
  if not CBS_get_optional_asn1(Tbs, Piece, Present, kContextConstructed or 0) then
    Exit(Fail('Failed reading version'));
  if Present then
  begin
    if not CBS_get_asn1(Piece, Validity, CBS_ASN1_INTEGER) or not ParseUint64(Validity, V) or (V > 2) or
      (Piece.Len > 0) then
      Exit(Fail('Failed parsing version'));
    if V = 0 then Exit(Fail('Version explicitly V1 (should be omitted)'));
    Version := V + 1;
  end;

  if not CBS_get_asn1(Tbs, SerialNumber, CBS_ASN1_INTEGER) then Exit(Fail('Failed reading serialNumber'));
  if not CBS_is_valid_asn1_integer(SerialNumber, Negative) then
    Exit(Fail('Serial number is not a valid INTEGER'));
  if Negative then Errors.AddWarning('Serial number is negative');
  if (SerialNumber.Len = 1) and (SerialNumber.Data[0] = 0) then Errors.AddWarning('Serial number is zero');
  if SerialNumber.Len > 20 then
  begin
    Errors.AddError('Serial number is longer than 20 octets', CertErrorNumber('length', SerialNumber.Len));
    Exit(False);
  end;

  if not ReadSequenceTLV(Tbs, TbsSignatureAlgorithmTlv) then Exit(Fail('Failed reading signature'));
  if not ReadSequenceTLV(Tbs, IssuerTlv) then Exit(Fail('Failed reading issuer'));
  if not CBS_get_any_asn1_element(Tbs, Piece, Tag, HeaderLen) then Exit(Fail('Failed reading validity'));
  if not OnlySequence(Piece, Validity) or not ReadUTCOrGeneralizedTime(Validity, NotBefore) or
    not ReadUTCOrGeneralizedTime(Validity, NotAfter) or (Validity.Len > 0) then
    Exit(Fail('Failed parsing validity'));
  if not ReadSequenceTLV(Tbs, SubjectTlv) then Exit(Fail('Failed reading subject'));
  if not ReadSequenceTLV(Tbs, SpkiTlv) then Exit(Fail('Failed reading subjectPublicKeyInfo'));

  { two numbers that version 2 had and nobody uses }
  for Which := 1 to 2 do
  begin
    if not CBS_get_optional_asn1(Tbs, Piece, Present, kContext or LongWord(Which)) then
      Exit(Fail('Failed reading ' + kUniqueIds[Which]));
    if not Present then Continue;
    if not ParseBitString(Piece, Bits) then Exit(Fail('Failed parsing ' + kUniqueIds[Which]));
    if Version < 2 then Exit(Fail('Unexpected ' + kUniqueIds[Which] + ' (must be V2 or V3 certificate)'));
  end;

  if not CBS_get_optional_asn1(Tbs, Piece, Present, kContextConstructed or 3) then
    Exit(Fail('Failed reading extensions SEQUENCE'));
  if Present then
  begin
    ExtensionsTlv := Piece;
    if not OnlySequence(Piece, Validity) then Exit(Fail('Failed reading extensions SEQUENCE'));
    if Version <> 3 then Exit(Fail('Unexpected extensions (must be V3 certificate)'));
  end;
  if Tbs.Len > 0 then Exit(Fail('Unconsumed data inside TBSCertificate'));
  Result := True;
end;

function TParsedCertificate.ParsePolicyConstraints(Value: TCBS): Boolean;
var
  Contents, Piece: TCBS;
  Present: Boolean;
  V: Byte;
begin
  if not OnlySequence(Value, Contents) or (Contents.Len = 0) then Exit(False);
  if not CBS_get_optional_asn1(Contents, Piece, Present, kContext or 0) then Exit(False);
  if Present then
  begin
    if not ParseUint8(Piece, V) then Exit(False);
    RequireExplicitPolicy := V;
  end;
  if not CBS_get_optional_asn1(Contents, Piece, Present, kContext or 1) then Exit(False);
  if Present then
  begin
    if not ParseUint8(Piece, V) then Exit(False);
    InhibitPolicyMapping := V;
  end;
  Result := Contents.Len = 0;
end;

function TParsedCertificate.ParsePolicyMappings(Value: TCBS): Boolean;
var
  Contents, Pair: TCBS;
  N: SizeInt;
begin
  if not OnlySequence(Value, Contents) or (Contents.Len = 0) then Exit(False);
  N := 0;
  while Contents.Len > 0 do
  begin
    if N = System.Length(PolicyMappings) then SetLength(PolicyMappings, N * 2 + 4);
    if not (CBS_get_asn1(Contents, Pair, CBS_ASN1_SEQUENCE) and
      CBS_get_asn1(Pair, PolicyMappings[N].IssuerPolicy, CBS_ASN1_OBJECT) and
      CBS_get_asn1(Pair, PolicyMappings[N].SubjectPolicy, CBS_ASN1_OBJECT) and (Pair.Len = 0)) then
      Exit(False);
    Inc(N);
  end;
  SetLength(PolicyMappings, N);
  Result := True;
end;

function TParsedCertificate.ParseAuthorityInfoAccess(Value: TCBS): Boolean;
var
  Contents, One, Method, Location: TCBS;
  Tag: TCBS_ASN1_TAG;
begin
  { what follows the sequence is not looked at, in the original either }
  if not CBS_get_asn1(Value, Contents, CBS_ASN1_SEQUENCE) or (Contents.Len = 0) then Exit(False);
  while Contents.Len > 0 do
  begin
    if not (CBS_get_asn1(Contents, One, CBS_ASN1_SEQUENCE) and CBS_get_asn1(One, Method, CBS_ASN1_OBJECT) and
      CBS_get_any_asn1(One, Location, Tag) and (One.Len = 0)) then
      Exit(False);
    { an address of the web }
    if Tag <> (kContext or 6) then Continue;
    if not IsAscii(Location) then Exit(False);
    if CBS_mem_equal(Method, kAdCaIssuersOid) then
    begin
      SetLength(CaIssuersUris, System.Length(CaIssuersUris) + 1);
      CaIssuersUris[High(CaIssuersUris)] := CBS_string(Location);
    end;
  end;
  Result := True;
end;

function TParsedCertificate.ParseAuthorityKeyIdentifier(Value: TCBS): Boolean;
var
  Contents, Unused: TCBS;
  HasIssuer, HasSerial: Boolean;
begin
  Result := OnlySequence(Value, Contents) and
    CBS_get_optional_asn1(Contents, AuthorityKeyIdentifier, HasAuthorityKeyIdentifier, kContext or 0) and
    CBS_get_optional_asn1(Contents, Unused, HasIssuer, kContextConstructed or 1) and
    CBS_get_optional_asn1(Contents, Unused, HasSerial, kContext or 2) and
    { the maker's name and number are only good together }
    (HasIssuer = HasSerial) and (Contents.Len = 0);
end;

{ Brings the names into their form, and reads those extensions that have to do with whom to trust }
function TParsedCertificate.UseExtensions(var Errors: TCertErrors): Boolean;
var
  I: SizeInt;
  E: TParsedExtension;
  Contents, Piece, Subject: TCBS;
  Present, AllZeros: Boolean;
  B: Byte;

  { looks for the extension }
  function Find(const Oid: RawByteString): Boolean;
  var
    I: SizeInt;
  begin
    for I := 0 to High(Extensions) do
      if CBS_mem_equal(Extensions[I].Oid, Oid) then
      begin
        E := Extensions[I];
        Exit(True);
      end;
    Result := False;
  end;

  function Fail(const Id: TCertErrorId): Boolean;
  begin
    Errors.AddError(Id);
    Result := False;
  end;

begin
  Subject := SubjectTlv;
  CBS_get_asn1(Subject, Contents, CBS_ASN1_SEQUENCE);
  if not NormalizeName(Contents, NormalizedSubject, Errors) then Exit(Fail('Failed normalizing subject'));
  Subject := IssuerTlv;
  CBS_get_asn1(Subject, Contents, CBS_ASN1_SEQUENCE);
  if not NormalizeName(Contents, NormalizedIssuer, Errors) then Exit(Fail('Failed normalizing issuer'));
  if ExtensionsTlv.Len = 0 then Exit(True);
  if not ParseExtensions(ExtensionsTlv) then Exit(Fail('Failed parsing extensions'));

  if Find(kBasicConstraintsOid) then
  begin
    HasBasicConstraints := True;
    if not OnlySequence(E.Value, Contents) or
      not CBS_get_optional_asn1(Contents, Piece, Present, CBS_ASN1_BOOLEAN) or
      Present and not ParseBool(Piece, IsCa) or
      not CBS_get_optional_asn1(Contents, Piece, HasPathLen, CBS_ASN1_INTEGER) or
      HasPathLen and not ParseUint8(Piece, PathLen) or (Contents.Len > 0) then
      Exit(Fail('Failed parsing basic constraints'));
  end;

  if Find(kKeyUsageOid) then
  begin
    HasKeyUsage := True;
    Contents := E.Value;
    if not CBS_get_asn1(Contents, Piece, CBS_ASN1_BITSTRING) or (Contents.Len > 0) or
      not ParseBitString(Piece, KeyUsage) then
      Exit(Fail('Failed parsing key usage'));
    { a key that may be used for nothing is a mistake }
    AllZeros := True;
    for I := 0 to KeyUsage.Bytes.Len - 1 do AllZeros := AllZeros and (KeyUsage.Bytes.Data[I] = 0);
    if AllZeros then Exit(Fail('Failed parsing key usage'));
  end;

  if Find(kExtKeyUsageOid) then
  begin
    HasExtendedKeyUsage := True;
    if not OnlySequence(E.Value, Contents) or (Contents.Len = 0) then
      Exit(Fail('Failed parsing extended key usage'));
    while Contents.Len > 0 do
    begin
      if not CBS_get_asn1(Contents, Piece, CBS_ASN1_OBJECT) then Exit(Fail('Failed parsing extended key usage'));
      SetLength(ExtendedKeyUsage, System.Length(ExtendedKeyUsage) + 1);
      ExtendedKeyUsage[High(ExtendedKeyUsage)] := Piece;
    end;
  end;

  if Find(kSubjectAltNameOid) then
  begin
    HasSubjectAltNames := True;
    SubjectAltNamesValue := E.Value;
    if not ParseGeneralNames(E.Value, SubjectAltNames, Errors) then
      Exit(Fail('Failed parsing subjectAltName'));
    { without a name in its usual place these must be looked at }
    Subject := SubjectTlv;
    CBS_get_asn1(Subject, Contents, CBS_ASN1_SEQUENCE);
    if (Contents.Len = 0) and not E.Critical then
      Exit(Fail('Empty subject and subjectAltName is not critical'));
  end;

  if Find(kNameConstraintsOid) then
  begin
    HasNameConstraints := True;
    if not ParseNameConstraints(E.Value, E.Critical, NameConstraints, Errors) then
      Exit(Fail('Failed parsing name constraints'));
  end;

  if Find(kAuthorityInfoAccessOid) and not ParseAuthorityInfoAccess(E.Value) then
    Exit(Fail('Failed parsing authority info access'));

  if Find(kCertificatePoliciesOid) then
  begin
    HasPolicyOids := True;
    if not ParseCertificatePolicies(E.Value, False, PolicyOids, Errors) then
      Exit(Fail('Failed parsing certificate policies'));
  end;

  if Find(kPolicyConstraintsOid) then
  begin
    HasPolicyConstraints := True;
    if not ParsePolicyConstraints(E.Value) then Exit(Fail('Failed parsing policy constraints'));
  end;

  if Find(kPolicyMappingsOid) and not ParsePolicyMappings(E.Value) then
    Exit(Fail('Failed parsing policy mappings'));

  if Find(kInhibitAnyPolicyOid) then
  begin
    Contents := E.Value;
    if not CBS_get_asn1(Contents, Piece, CBS_ASN1_INTEGER) or (Contents.Len > 0) or not ParseUint8(Piece, B) then
      Exit(Fail('Failed parsing inhibit any policy'));
    InhibitAnyPolicy := B;
  end;

  if Find(kSubjectKeyIdentifierOid) then
  begin
    HasSubjectKeyIdentifier := True;
    Contents := E.Value;
    if not CBS_get_asn1(Contents, SubjectKeyIdentifier, CBS_ASN1_OCTETSTRING) or (Contents.Len > 0) then
      Exit(Fail('Failed parsing subject key identifier'));
  end;

  if Find(kAuthorityKeyIdentifierOid) and not ParseAuthorityKeyIdentifier(E.Value) then
    Exit(Fail('Failed parsing authority key identifier'));
  Result := True;
end;

function TParsedCertificate.Parse(var Errors: TCertErrors): Boolean;
var
  Whole, Contents, Bits: TCBS;
  Id: TCertErrorId;
begin
  Whole := CBS_of(Der);
  Id := '';
  if not CBS_get_asn1(Whole, Contents, CBS_ASN1_SEQUENCE) then
    Id := 'Failed parsing Certificate SEQUENCE'
  else if not ReadSequenceTLV(Contents, TbsTlv) then
    Id := 'Couldn''t read tbsCertificate as SEQUENCE'
  else if not ReadSequenceTLV(Contents, SignatureAlgorithmTlv) then
    Id := 'Couldn''t read Certificate.signatureAlgorithm as SEQUENCE'
  else if not CBS_get_asn1(Contents, Bits, CBS_ASN1_BITSTRING) or not ParseBitString(Bits, SignatureValue) then
    Id := 'Couldn''t read Certificate.signatureValue as BIT STRING'
  else if Contents.Len > 0 then
    Id := 'Unconsumed data inside Certificate SEQUENCE'
  else if Whole.Len > 0 then
    Id := 'Unconsumed data after Certificate SEQUENCE';
  if Id <> '' then
  begin
    Errors.AddError(Id);
    Errors.AddError('Failed parsing Certificate');
    Exit(False);
  end;
  RequireExplicitPolicy := -1;
  InhibitPolicyMapping := -1;
  InhibitAnyPolicy := -1;
  if not ParseTbs(Errors) then
  begin
    Errors.AddError('Failed parsing TBSCertificate');
    Exit(False);
  end;
  SignatureAlgorithm := ParseSignatureAlgorithm(SignatureAlgorithmTlv);
  Result := UseExtensions(Errors);
end;

function ParseCertificate(const Der: RawByteString; var Errors: TCertErrors): IParsedCertificate;
var
  Cert: TParsedCertificate;
begin
  Cert := TParsedCertificate.Create;
  Result := Cert;
  Cert.Der := Der;
  if not Cert.Parse(Errors) then Result := nil;
end;

end.
