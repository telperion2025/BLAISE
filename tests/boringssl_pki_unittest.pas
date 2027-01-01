{ boringssl_pki_unittest - reading and checking certificates, against the cases of
  BoringSSL and of the PKITS, which tools/cert_tests.py packs into cert_data.inc.
  After pki/verify_certificate_chain_unittest.cc, nist_pkits_unittest.cc,
  parsed_certificate_unittest.cc, verify_signed_data_unittest.cc,
  verify_name_match_unittest.cc, name_constraints_unittest.cc and
  path_builder_unittest.cc of BoringSSL at the commit in versions.sh. Copyright
  2015-2024 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  Apache License 2.0, see licences/apache-2.0.txt.

  What is wrong with a chain is compared word for word with what BoringSSL says. }
unit boringssl_pki_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.base64, compression_utils, boringssl.bytestring, boringssl.evp, boringssl.pki.der,
  boringssl.pki.errors, boringssl.pki.names, boringssl.pki.certificate, boringssl.pki.verify, blaise.testing,
  file_test;

{$I cert_data.inc}

type
  TTestBody = procedure(T: TFileTest) is nested;

var
  { the cases, unpacked }
  Text: RawByteString;

{ every case of one kind }
procedure ForEach(const Kind: RawByteString; Body: TTestBody);
var
  Zipped: RawByteString;
  T: TFileTest;
  Count: LongInt;
begin
  if Text = '' then
    EXPECT_TRUE(Base64Decode(SV(kCertTests), Zipped) and GzipUncompress(Zipped, Text));
  T := TFileTest.Create(Text);
  Count := 0;
  while T.ReadNext do
    if T.HasAttribute('Kind') and (T.GetAttribute('Kind') = Kind) then
    begin
      Inc(Count);
      Body(T);
    end;
  T.Free;
  EXPECT_TRUE(Count > 0, Kind + ' has cases');
end;

{ The certificates stand in the first block, in the order of their numbers. }
var
  AllCerts: array of RawByteString;

procedure LoadCerts;
var
  T: TFileTest;
  N: LongInt;
  S: ShortString;

  procedure Nothing(T: TFileTest);
  begin
  end;

begin
  if AllCerts <> nil then Exit;
  ForEach('name', Nothing);
  T := TFileTest.Create(Text);
  T.ReadNext;
  N := 0;
  repeat
    System.Str(N, S);
    if not T.HasAttribute('c' + S) then Break;
    SetLength(AllCerts, N + 1);
    AllCerts[N] := T.GetBytes('c' + S);
    Inc(N);
  until False;
  T.Free;
end;

{ \n is a new line }
function Unescape(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := '';
  I := 1;
  while I <= System.Length(S) do
  begin
    if (S[I] = '\') and (I < System.Length(S)) then
    begin
      Inc(I);
      if S[I] = 'n' then
        Result := Result + #10
      else
        Result := Result + S[I];
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

{ the certificates of a list like 'c3 c17' }
function Chain(const List: RawByteString): TParsedCertificateList;
var
  I, N: LongInt;
  Errors: TCertErrors;
begin
  LoadCerts;
  Result := nil;
  I := 1;
  while I <= System.Length(List) do
  begin
    { the letter c }
    Inc(I);
    N := 0;
    while (I <= System.Length(List)) and (List[I] in ['0'..'9']) do
    begin
      N := N * 10 + Ord(List[I]) - Ord('0');
      Inc(I);
    end;
    { and the space }
    Inc(I);
    Errors.Nodes := nil;
    SetLength(Result, System.Length(Result) + 1);
    Result[High(Result)] := ParseCertificate(AllCerts[N], Errors);
    EXPECT_TRUE(Result[High(Result)] <> nil, 'certificate ' + List + ': ' + Errors.ToDebugString);
  end;
end;

{ whether S has this word between separators }
function HasWord(const S, Word_: RawByteString; Separator: AnsiChar): Boolean;
begin
  Result := System.Pos(Separator + Word_ + Separator, Separator + S + Separator) > 0;
end;

function NamesOf(const Certs: TParsedCertificateList): TOidList;
var
  I: SizeInt;
begin
  Result := nil;
  SetLength(Result, System.Length(Certs));
  for I := 0 to High(Certs) do Result[I] := Certs[I].Get.SubjectName;
end;

procedure TestVerifyCertificateChain;

  procedure One(T: TFileTest);
  const
    kPurposes: array[TKeyPurpose] of RawByteString = ('ANY_EKU', 'SERVER_AUTH', 'CLIENT_AUTH', 'SERVER_AUTH_STRICT',
      'CLIENT_AUTH_STRICT', 'SERVER_AUTH_STRICT_LEAF', 'CLIENT_AUTH_STRICT_LEAF');
  var
    Certs: TParsedCertificateList;
    Trust: TCertificateTrust;
    Name: RawByteString;
    Purpose, P: TKeyPurpose;
    Time: TGeneralizedTime;
    Delegate: TSimplePathBuilderDelegate;
    Policies: TOidList;
    Errors: TCertPathErrors;
  begin
    Certs := Chain(T.GetAttribute('Certs'));
    Name := T.GetAttribute('Trust');
    if System.Copy(Name, 1, 22) = 'TRUSTED_ANCHOR_OR_LEAF' then
      Trust := TCertificateTrust.Make(TRUSTED_ANCHOR_OR_LEAF)
    else if System.Copy(Name, 1, 14) = 'TRUSTED_ANCHOR' then
      Trust := TCertificateTrust.Make(TRUSTED_ANCHOR)
    else if System.Copy(Name, 1, 12) = 'TRUSTED_LEAF' then
      Trust := TCertificateTrust.Make(TRUSTED_LEAF)
    else if Name = 'DISTRUSTED' then
      Trust := TCertificateTrust.Make(DISTRUSTED)
    else
      Trust := TCertificateTrust.Make(UNSPECIFIED);
    Trust.EnforceAnchorExpiry := System.Pos('EXPIRATION', Name) > 0;
    Trust.RequireAnchorBasicConstraints := System.Pos('REQUIRE_BASIC_CONSTRAINTS', Name) > 0;
    Trust.EnforceAnchorConstraints := (System.Pos('WITH_CONSTRAINTS', Name) > 0) or
      (System.Pos('AND_CONSTRAINTS', Name) > 0);
    Trust.RequireLeafSelfsigned := System.Pos('REQUIRE_SELF_SIGNED', Name) > 0;
    Purpose := ANY_EKU;
    for P := Low(TKeyPurpose) to High(TKeyPurpose) do
      if kPurposes[P] = T.GetAttribute('Purpose') then Purpose := P;
    EXPECT_EQ(T.GetAttribute('Purpose'), kPurposes[Purpose], T.Where);
    EXPECT_TRUE(ParseUTCTime(CBS_of(T.GetAttribute('Time')), Time));
    Delegate := TSimplePathBuilderDelegate.Create(1024, T.GetAttribute('Digest') = 'ALLOW_SHA_1');
    Errors := Default(TCertPathErrors);
    VerifyCertificateChain(Certs, Trust, Delegate, Time, Purpose, DefaultPolicyOptions, Policies, Errors);
    Delegate.Free;
    EXPECT_EQ(Unescape(T.GetAttribute('Errors')), Errors.ToDebugString(NamesOf(Certs)), T.GetAttribute('Name'));
  end;

begin
  ForEach('chain', One);
end;

{ the policies in a list of the PKITS, sorted }
function PolicySet(const List: RawByteString): TOidList;
const
  kTestPolicy = RawByteString(#$60#$86#$48#$01#$65#$03#$02#$01#$30);

  procedure Add(const Name, Oid: RawByteString);
  begin
    if System.Pos(Name, List) = 0 then Exit;
    SetLength(Result, System.Length(Result) + 1);
    Result[High(Result)] := Oid;
  end;

begin
  Result := nil;
  Add('anyPolicy', kAnyPolicyOid);
  Add('NIST-test-policy-1', kTestPolicy + #1);
  Add('NIST-test-policy-2', kTestPolicy + #2);
  Add('NIST-test-policy-3', kTestPolicy + #3);
  Add('NIST-test-policy-6', kTestPolicy + #6);
end;

procedure TestPKITS;

  function Joined(const List: TOidList): RawByteString;
  var
    I: SizeInt;
  begin
    Result := '';
    for I := 0 to High(List) do Result := Result + OidToString(CBS_of(List[I])) + ' ';
  end;

  procedure One(T: TFileTest);
  var
    Certs: TParsedCertificateList;
    Delegate: TSimplePathBuilderDelegate;
    Options: TPolicyOptions;
    Policies: TOidList;
    Errors: TCertPathErrors;
    Flags: RawByteString;
  begin
    Certs := Chain(T.GetAttribute('Certs'));
    Delegate := TSimplePathBuilderDelegate.Create(1024, True);
    Flags := T.GetAttribute('Flags');
    Options.InitialExplicitPolicy := Flags[1] = '1';
    Options.InitialPolicyMappingInhibit := Flags[2] = '1';
    Options.InitialAnyPolicyInhibit := Flags[3] = '1';
    Options.UserInitialPolicySet := PolicySet(T.GetAttribute('Initial'));
    Errors := Default(TCertPathErrors);
    { the day on which the suite was published }
    VerifyCertificateChain(Certs, TCertificateTrust.Make(TRUSTED_ANCHOR), Delegate, 20110415000000, ANY_EKU, Options,
      Policies, Errors);
    Delegate.Free;
    EXPECT_EQ(T.GetAttribute('Valid') = '1', not Errors.ContainsHighSeverityErrors, T.GetAttribute('Name'));
    EXPECT_EQ(Joined(PolicySet(T.GetAttribute('Policies'))), Joined(Policies), T.GetAttribute('Name'));
    if T.GetAttribute('Valid') = '0' then
      EXPECT_EQ(Unescape(T.GetAttribute('Errors')), Errors.ToDebugString(NamesOf(Certs)), T.GetAttribute('Name'));
  end;

begin
  ForEach('pkits', One);
end;

procedure TestParseCertificate;

  procedure One(T: TFileTest);
  var
    Errors: TCertErrors;
    Cert: IParsedCertificate;
    C: TParsedCertificate;
    Name: RawByteString;
  begin
    Errors.Nodes := nil;
    Name := T.GetAttribute('Name');
    Cert := ParseCertificate(T.GetBytes('Der'), Errors);
    EXPECT_EQ(Unescape(T.GetAttribute('Errors')), Errors.ToDebugString, Name);
    { errors are the reason why there is none, and warnings are not }
    EXPECT_EQ(Errors.ContainsHighSeverityErrors, Cert = nil, Name);
    if Cert = nil then Exit;
    C := Cert.Get;
    if Name = 'extended_key_usage.pem' then
      EXPECT_TRUE(C.HasExtendedKeyUsage and (System.Length(C.ExtendedKeyUsage) = 4), Name)
    else if Name = 'key_usage.pem' then
      EXPECT_TRUE(C.HasKeyUsage and (C.KeyUsage.UnusedBits = 5) and AssertsBit(C.KeyUsage, 0) and
        not AssertsBit(C.KeyUsage, 1) and AssertsBit(C.KeyUsage, 2), Name)
    else if Name = 'policies.pem' then
      EXPECT_TRUE(C.HasPolicyOids and (System.Length(C.PolicyOids) = 2), Name)
    else if Name = 'basic_constraints_not_ca.pem' then
      EXPECT_TRUE(C.HasBasicConstraints and not C.IsCa and not C.HasPathLen, Name)
    else if Name = 'basic_constraints_ca_no_path.pem' then
      EXPECT_TRUE(C.HasBasicConstraints and C.IsCa and not C.HasPathLen, Name)
    else if Name = 'basic_constraints_ca_path_9.pem' then
      EXPECT_TRUE(C.IsCa and C.HasPathLen and (C.PathLen = 9), Name)
    else if Name = 'basic_constraints_pathlen_255.pem' then
      EXPECT_TRUE(C.IsCa and C.HasPathLen and (C.PathLen = 255), Name)
    else if Name = 'policy_constraints_inhibit_require.pem' then
      EXPECT_TRUE((C.RequireExplicitPolicy = 5) and (C.InhibitPolicyMapping = 2), Name)
    else if Name = 'inhibit_any_policy.pem' then
      EXPECT_EQ(3, C.InhibitAnyPolicy, Name)
    else if Name = 'extensions_real.pem' then
    begin
      EXPECT_EQ(7, System.Length(C.Extensions), Name);
      EXPECT_EQ('c07a98688d89fbab05640c117daa7d65b8cacc4e', EncodeHex(CBS_string(C.AuthorityKeyIdentifier)), Name);
      EXPECT_EQ('4add06161bbcf668b576f581b6bb621aba5a812f', EncodeHex(CBS_string(C.SubjectKeyIdentifier)), Name);
    end;
  end;

begin
  ForEach('certificate', One);
end;

procedure TestVerifySignedData;

  procedure One(T: TFileTest);
  var
    Algorithm, Signature, Data, Spki: RawByteString;
    Cbs, Bits: TCBS;
    Value: TBitString;
    Key: TEVP_PKEY;
    Valid: Boolean;
  begin
    Algorithm := T.GetBytes('Algorithm');
    Signature := T.GetBytes('Signature');
    Data := T.GetBytes('Data');
    Spki := T.GetBytes('Key');
    Cbs := CBS_of(Signature);
    EXPECT_TRUE(CBS_get_asn1(Cbs, Bits, CBS_ASN1_BITSTRING) and ParseBitString(Bits, Value));
    Valid := EVP_PKEY_from_subject_public_key_info(Key, CBS_of(Spki)) and (Value.UnusedBits = 0) and
      VerifySignedData(ParseSignatureAlgorithm(CBS_of(Algorithm)), CBS_of(Data), Value.Bytes, Key);
    EXPECT_EQ(T.GetAttribute('Valid') = '1', Valid, T.GetAttribute('Name'));
  end;

begin
  ForEach('signature', One);
end;

{ The names are called after what is in them: "ascii-UTF8-case_swap-extra_rdn". Two are the
  same if they differ only in the kind of string and in spaces and capital letters. }
procedure TestVerifyNameMatch;
const
  kMangled: array[0..2] of RawByteString = ('-unmangled', '-case_swap', '-extra_whitespace');
var
  Names, Ders: TOidList;

  procedure Load(T: TFileTest);
  begin
    SetLength(Names, System.Length(Names) + 1);
    SetLength(Ders, System.Length(Names));
    Names[High(Names)] := T.GetAttribute('Name');
    Ders[High(Ders)] := T.GetBytes('Der');
  end;

  { what is in the sequence }
  function Contents(I: SizeInt): TCBS;
  var
    Cbs: TCBS;
  begin
    Cbs := CBS_of(Ders[I]);
    if not CBS_get_asn1(Cbs, Result, CBS_ASN1_SEQUENCE) or (Cbs.Len > 0) then CBS_init(Result, nil, -1);
  end;

  { what is left if one takes away what makes no difference; T61 is a kind for itself }
  function Meaning(Name: RawByteString): RawByteString;
  const
    kKinds: array[0..3] of RawByteString = ('-PRINTABLESTRING', '-UTF8', '-BMPSTRING', '-UNIVERSALSTRING');
  var
    I, P: SizeInt;

    procedure Remove(const What: RawByteString);
    begin
      P := System.Pos(What, Name);
      if P > 0 then System.Delete(Name, P, System.Length(What));
    end;

  begin
    if System.Pos('T61', Name) > 0 then Exit(Name);
    for I := 0 to High(kKinds) do Remove(kKinds[I]);
    for I := 0 to High(kMangled) do Remove(kMangled[I]);
    Remove('_1');
    Remove('_2');
    if (Name = 'unicode-mixed-unnormalized') then Name := 'unicode-mixed-normalized';
    Result := Name;
  end;

var
  I, J: SizeInt;
  Normal: TOidList;
  Errors: TCertErrors;
  Same: Boolean;
begin
  ForEach('name', Load);
  SetLength(Normal, System.Length(Names));
  for I := 0 to High(Names) do
  begin
    Errors.Nodes := nil;
    if System.Copy(Names[I], 1, 7) = 'invalid' then
    begin
      EXPECT_TRUE((Contents(I).Len < 0) or not NormalizeName(Contents(I), Normal[I], Errors), Names[I]);
      Normal[I] := Names[I];
    end
    else
      EXPECT_TRUE(NormalizeName(Contents(I), Normal[I], Errors), Names[I] + ' ' + Errors.ToDebugString);
  end;
  for I := 0 to High(Names) do
  begin
    if System.Copy(Names[I], 1, 7) = 'invalid' then Continue;
    for J := 0 to High(Names) do
    begin
      if System.Copy(Names[J], 1, 7) = 'invalid' then Continue;
      Same := Meaning(Names[I]) = Meaning(Names[J]);
      EXPECT_EQ(Same, VerifyNameMatch(Contents(I), Contents(J)), Names[I] + ' ' + Names[J]);
      EXPECT_EQ(Same, Normal[I] = Normal[J], 'normal ' + Names[I] + ' ' + Names[J]);
    end;
  end;
end;

procedure TestNameConstraints;

  procedure One(T: TFileTest);
  var
    Constraints: TNameConstraints;
    Value, San, Subject, Dns, Directory: RawByteString;
    Names: TGeneralNames;
    Errors: TCertErrors;
    HasNames, Critical: Boolean;
    SubjectCbs: TCBS;

    { what is in the sequence }
    function Inside(const Der: RawByteString): TCBS;
    var
      Cbs: TCBS;
    begin
      Cbs := CBS_of(Der);
      Result := Cbs;
      if Der <> '' then EXPECT_TRUE(CBS_get_asn1(Cbs, Result, CBS_ASN1_SEQUENCE));
    end;

    procedure Only(Kind: TGeneralNameType; const Cbs: TCBS);
    begin
      SetLength(Names.Names, 1);
      Names.Names[0].Kind := Kind;
      Names.Names[0].Value := Cbs;
      Names.Present := [Kind];
      HasNames := True;
    end;

  begin
    Value := T.GetBytes('Constraints');
    for Critical := False to True do
    begin
      Errors.Nodes := nil;
      Names.Names := nil;
      Names.Present := [];
      EXPECT_TRUE(ParseNameConstraints(CBS_of(Value), Critical, Constraints, Errors), T.GetAttribute('Name'));
      HasNames := T.HasAttribute('San');
      Subject := '';
      if HasNames then
      begin
        San := T.GetBytes('San');
        EXPECT_TRUE(ParseGeneralNames(CBS_of(San), Names, Errors));
      end;
      if T.HasAttribute('Subject') then Subject := T.GetBytes('Subject');
      if T.HasAttribute('Dns') then
      begin
        Dns := T.GetAttribute('Dns');
        Only(DNS_NAME, CBS_of(Dns));
      end
      else if T.HasAttribute('Directory') then
      begin
        Directory := T.GetBytes('Directory');
        Only(DIRECTORY_NAME, Inside(Directory));
      end;
      SubjectCbs := Inside(Subject);
      Errors.Nodes := nil;
      IsPermittedCert(Constraints, SubjectCbs, HasNames, Names, Errors);
      EXPECT_EQ(T.GetAttribute('Valid') = '1', not Errors.ContainsHighSeverityErrors, T.GetAttribute('Name') + ' ' +
        T.Where);
    end;
  end;

begin
  ForEach('constraint', One);
end;

var
  PathNames: array of RawByteString;
  PathCerts: array of IParsedCertificate;

{ the certificates that the tests of paths call by name }
procedure LoadPathCerts;

  procedure Add(const Name: RawByteString; const Cert: IParsedCertificate);
  begin
    SetLength(PathNames, System.Length(PathNames) + 1);
    SetLength(PathCerts, System.Length(PathNames));
    PathNames[High(PathNames)] := Name;
    PathCerts[High(PathCerts)] := Cert;
  end;

  procedure One(T: TFileTest);
  var
    Certs: TParsedCertificateList;
  begin
    Certs := Chain(T.GetAttribute('Certs'));
    if T.GetAttribute('Name') = 'oldchain' then
    begin
      Add('target', Certs[0]);
      Add('oldintermediate', Certs[1]);
      Add('oldroot', Certs[2]);
    end
    else if T.GetAttribute('Name') = 'longrolloverchain' then
    begin
      Add('newintermediate', Certs[1]);
      Add('newroot', Certs[2]);
      Add('newrootrollover', Certs[3]);
    end
    else if System.Length(Certs) = 1 then
      Add(T.GetAttribute('Name'), Certs[0]);
  end;

begin
  if PathNames = nil then ForEach('path', One);
end;

{ Looks for a way for the first of the certificates. Those before the bar are trusted, one
  with ! before it is distrusted, and those after the bar are known. The answer has the
  ways that were tried, with + for those that are good. }
function Build(const Target, Known: RawByteString; Time: TGeneralizedTime; out B: TCertPathBuilder;
  IterationLimit: LongInt = 0; DepthLimit: LongInt = 0; ValidPathLimit: LongInt = 1): RawByteString;
var
  Store: TTrustStore;
  Delegate: TSimplePathBuilderDelegate;

  function Find(const Name: RawByteString): IParsedCertificate;
  var
    I: SizeInt;
  begin
    for I := 0 to High(PathNames) do
      if PathNames[I] = Name then Exit(PathCerts[I]);
    EXPECT_TRUE(False, 'no certificate ' + Name);
    Result := nil;
  end;

var
  I, J, K: SizeInt;
  Word_: RawByteString;
  AfterBar: Boolean;
begin
  LoadPathCerts;
  Store := TTrustStore.Create;
  Delegate := TSimplePathBuilderDelegate.Create(1024, True);
  B := TCertPathBuilder.Create(Find(Target), Store, Delegate, Time, ANY_EKU);
  B.IterationLimit := IterationLimit;
  B.DepthLimit := DepthLimit;
  B.ValidPathLimit := ValidPathLimit;
  AfterBar := False;
  Word_ := '';
  for I := 1 to System.Length(Known) + 1 do
  begin
    if (I <= System.Length(Known)) and (Known[I] <> ' ') then
    begin
      Word_ := Word_ + Known[I];
      Continue;
    end;
    if Word_ = '|' then
      AfterBar := True
    else if AfterBar then
      B.AddIntermediate(Find(Word_))
    else if (Word_ <> '') and (Word_[1] = '!') then
      Store.AddCertificate(Find(System.Copy(Word_, 2, 99)), TCertificateTrust.Make(DISTRUSTED))
    else if Word_ <> '' then
      Store.AddTrustAnchor(Find(Word_));
    Word_ := '';
  end;
  B.Run;
  Result := '';
  for I := 0 to High(B.Paths) do
  begin
    if I > 0 then Result := Result + ' ';
    if B.Paths[I].IsValid then
      Result := Result + '+'
    else
      Result := Result + '-';
    for J := 0 to High(B.Paths[I].Certs) do
      for K := 0 to High(PathCerts) do
        if PathCerts[K].Get.Der = B.Paths[I].Certs[J].Get.Der then
        begin
          if J > 0 then Result := Result + ',';
          Result := Result + PathNames[K];
          Break;
        end;
  end;
  Delegate.Free;
  Store.Free;
end;

procedure TestPathBuilderMultiRoot;
const
  Now = 20170301000000;
var
  B: TCertPathBuilder;
begin
  EXPECT_EQ('+A-by-B,B-by-F', Build('A-by-B', 'A-by-B B-by-F', Now, B), 'TargetHasNameAndSpkiOfTrustAnchor');
  B.Free;
  EXPECT_EQ('-A-by-B', Build('A-by-B', 'A-by-B', Now, B), 'TargetWithSameNameAsTrustAnchorFails');
  EXPECT_TRUE(B.Paths[0].Errors.ContainsError(kNoIssuersFound));
  B.Free;
  EXPECT_EQ('-B-by-C,C-by-D,D-by-D', Build('B-by-C', 'D-by-D | D-by-D C-by-D', 20160101000000, B),
    'SelfSignedTrustAnchorSupplementalCert');
  B.Free;
  EXPECT_EQ('+E-by-E,E-by-E', Build('E-by-E', 'E-by-E F-by-E', Now, B), 'TargetIsSelfSignedTrustAnchor');
  B.Free;
  EXPECT_EQ('+A-by-B,B-by-F', Build('A-by-B', 'B-by-F', Now, B), 'TargetDirectlySignedByTrustAnchor');
  B.Free;
  EXPECT_EQ('+A-by-B,B-by-C,C-by-D', Build('A-by-B', 'D-by-D C-by-D | B-by-C C-by-D', Now, B), 'TestLongChain');
  B.Free;
  EXPECT_EQ('-A-by-B,B-by-F,F-by-E', Build('A-by-B', '| B-by-F F-by-E', Now, B), 'TestOnlyPartialPathResult');
  B.Free;
  Build('A-by-B', '!D-by-D | B-by-F F-by-E B-by-C C-by-D', Now, B);
  EXPECT_EQ('CN=D Root CA - Multi-root',
    B.Paths[B.BestResultIndex].Certs[High(B.Paths[B.BestResultIndex].Certs)].Get.SubjectName,
    'TestDistrustedPathPreferredOverPartialPath');
  EXPECT_FALSE(B.HasValidPath);
  B.Free;
  { in whatever order the certificates came, the newer ones are tried first }
  EXPECT_EQ('-A-by-B,B-by-F,F-by-E -A-by-B,B-by-C,C-by-E +A-by-B,B-by-C,C-by-D,D-by-D',
    Build('A-by-B', 'D-by-D | B-by-C B-by-F F-by-E C-by-D C-by-E', Now, B), 'TestCertIssuerOrdering');
  B.Free;
  EXPECT_EQ('-A-by-B,B-by-F,F-by-E -A-by-B,B-by-C,C-by-E +A-by-B,B-by-C,C-by-D,D-by-D',
    Build('A-by-B', 'D-by-D | C-by-E C-by-D F-by-E B-by-F B-by-C', Now, B), 'TestCertIssuerOrdering, reversed');
  B.Free;
  EXPECT_EQ('-A-by-B,B-by-C', Build('A-by-B', 'D-by-D | B-by-C C-by-D', Now, B, 1), 'TestIterationLimit');
  EXPECT_TRUE(B.ExceededIterationLimit);
  EXPECT_EQ(2, B.IterationCount);
  B.Free;
  EXPECT_EQ('+A-by-B,B-by-C,C-by-D,D-by-D', Build('A-by-B', 'D-by-D | B-by-C C-by-D', Now, B, 5), 'TestIterationLimit');
  EXPECT_FALSE(B.ExceededIterationLimit);
  EXPECT_EQ(3, B.IterationCount);
  B.Free;
  EXPECT_EQ('-A-by-B,B-by-C', Build('A-by-B', 'D-by-D | B-by-C C-by-D', Now, B, 0, 2), 'TestDepthLimit');
  EXPECT_TRUE(B.Paths[0].Errors.ContainsError(kDepthLimitExceeded));
  B.Free;
  EXPECT_EQ('+A-by-B,B-by-C,C-by-D,D-by-D', Build('A-by-B', 'D-by-D | B-by-C C-by-D', Now, B, 0, 5), 'TestDepthLimit');
  B.Free;
  EXPECT_EQ('-A-by-B,B-by-F,F-by-E +A-by-B,B-by-C,C-by-D',
    Build('A-by-B', 'E-by-E C-by-D | B-by-C B-by-F F-by-E', Now, B, 0, 3), 'TestDepthLimitMultiplePaths');
  B.Free;
end;

procedure TestPathBuilderKeyRollover;
const
  Now = 20150302120000;
  kKnown = 'oldroot newroot | oldintermediate newintermediate';
  kAll: array[1..4] of RawByteString = ('+target,newintermediate,newroot', '-target,newintermediate,oldroot',
    '+target,oldintermediate,oldroot', '-target,oldintermediate,newroot');
  { how many ways there are with that many steps, and where it stopped }
  kPaths: array[1..7] of Byte = (0, 1, 2, 2, 2, 3, 4);
  kPartial: array[1..7] of RawByteString = ('-target,newintermediate', '-target,newintermediate',
    '-target,newintermediate', '-target', '-target,oldintermediate', '-target,oldintermediate',
    '-target,oldintermediate');
  { and how many until so many good ones have been found }
  kPathsForLimit: array[0..5] of Byte = (4, 1, 3, 4, 4, 4);

  function First(N: LongInt): RawByteString;
  var
    I: LongInt;
  begin
    Result := '';
    for I := 1 to N do
    begin
      if I > 1 then Result := Result + ' ';
      Result := Result + kAll[I];
    end;
  end;

var
  B: TCertPathBuilder;
  I: LongInt;
  Wanted: RawByteString;
begin
  EXPECT_EQ('+target,newintermediate,newrootrollover,oldroot',
    Build('target', 'oldroot | newintermediate newrootrollover', Now, B), 'TestRolloverOnlyOldRootTrusted');
  B.Free;
  EXPECT_EQ('+target,newintermediate,newroot',
    Build('target', 'oldroot newroot | oldintermediate newintermediate newrootrollover', Now, B),
    'TestRolloverBothRootsTrusted');
  B.Free;
  EXPECT_EQ('-target', Build('target', 'newroot', Now, B), 'TestAnchorsNoMatchAndNoIssuerSources');
  B.Free;
  EXPECT_EQ('-target,newintermediate,newroot -target,newintermediate,newrootrollover',
    Build('target', '| newintermediate newroot newrootrollover', Now, B), 'TestReturnsPartialPathEndedByLoopChecker');
  B.Free;
  EXPECT_EQ('+target,oldintermediate,oldroot', Build('target', 'newroot oldroot | oldintermediate', Now, B),
    'TestMultipleRootMatchesOnlyOneWorks');
  B.Free;
  EXPECT_EQ(First(4), Build('target', kKnown, Now, B, 0, 0, 0), 'ExploreAllPaths');
  B.Free;
  for I := 1 to 7 do
  begin
    Wanted := First(kPaths[I]);
    if Wanted <> '' then Wanted := Wanted + ' ';
    EXPECT_EQ(Wanted + kPartial[I], Build('target', kKnown, Now, B, I, 0, 0), 'ExploreAllPathsWithIterationLimit');
    EXPECT_TRUE(B.ExceededIterationLimit);
    B.Free;
  end;
  for I := 0 to 5 do
  begin
    EXPECT_EQ(First(kPathsForLimit[I]), Build('target', kKnown, Now, B, 0, 0, I), 'ExplorePathsWithPathLimit');
    B.Free;
  end;
  Build('newintermediate', 'newintermediate', Now, B);
  EXPECT_FALSE(B.HasValidPath, 'TestEndEntityIsTrustRoot');
  B.Free;
  Build('newroot', 'oldroot | newrootrollover', Now, B);
  EXPECT_FALSE(B.HasValidPath, 'TestEndEntityHasSameNameAndSpkiAsIntermediate');
  EXPECT_TRUE(B.Paths[B.BestResultIndex].Errors.ContainsError(kVerifySignedDataFailed));
  B.Free;
  EXPECT_EQ('+newroot,newrootrollover', Build('newroot', 'newrootrollover', Now, B),
    'TestEndEntityHasSameNameAndSpkiAsTrustAnchor');
  B.Free;
end;

procedure TestTimes;
var
  T: TGeneralizedTime;
begin
  EXPECT_EQ(Int64(19700101000000), TimeFromPosix(0));
  EXPECT_EQ(Int64(20000229235959), TimeFromPosix(951868799));
  EXPECT_EQ(Int64(20380119031408), TimeFromPosix(Int64(2147483648)));
  EXPECT_EQ(Int64(19691231235959), TimeFromPosix(-1));
  EXPECT_TRUE(ParseUTCTime(CBS_of('500101000000Z'), T));
  EXPECT_EQ(Int64(19500101000000), T);
  EXPECT_TRUE(ParseUTCTime(CBS_of('491231235960Z'), T));
  EXPECT_EQ(Int64(20491231235960), T);
  EXPECT_TRUE(ParseGeneralizedTime(CBS_of('20000229000000Z'), T));
  EXPECT_FALSE(ParseGeneralizedTime(CBS_of('21000229000000Z'), T));
  EXPECT_FALSE(ParseGeneralizedTime(CBS_of('20230101240000Z'), T));
  EXPECT_FALSE(ParseGeneralizedTime(CBS_of('20230101000000+'), T));
  EXPECT_FALSE(ParseUTCTime(CBS_of('2301010000Z'), T));
  EXPECT_EQ('1.2.840.113549.1.9.1', OidToString(CBS_of(kTypeEmailAddressOid)));
  EXPECT_EQ('2.5.4.3', OidToString(CBS_of(kTypeCommonNameOid)));
end;

procedure RegisterTests;
begin
  TEST('BoringSSLPki', 'VerifyCertificateChain', @TestVerifyCertificateChain);
  TEST('BoringSSLPki', 'PKITS', @TestPKITS);
  TEST('BoringSSLPki', 'ParseCertificate', @TestParseCertificate);
  TEST('BoringSSLPki', 'VerifySignedData', @TestVerifySignedData);
  TEST('BoringSSLPki', 'VerifyNameMatch', @TestVerifyNameMatch);
  TEST('BoringSSLPki', 'NameConstraints', @TestNameConstraints);
  TEST('BoringSSLPki', 'PathBuilderMultiRoot', @TestPathBuilderMultiRoot);
  TEST('BoringSSLPki', 'PathBuilderKeyRollover', @TestPathBuilderKeyRollover);
  TEST('BoringSSLPki', 'Times', @TestTimes);
end;

end.
