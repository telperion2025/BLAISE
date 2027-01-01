{ boringssl.pki.verify - whether a certificate can be trusted. After
  pki/verify_certificate_chain.cc, path_builder.cc, simple_path_builder_delegate.cc,
  trust_store.cc and trust_store_in_memory.cc of BoringSSL at the commit in
  versions.sh. Copyright 2015-2024 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  A browser knows a hundred or two makers of certificates, the "roots", and trusts
  whatever they have signed, and whatever those have signed whom they allowed to
  sign. A server sends its own certificate and those in between. The path from the
  server's, the "target" or "leaf", to a root has to be found first, since several
  certificates may have the same name, and what the server sends may be in any order
  or be of no use. That is the work of TCertPathBuilder: it tries makers one after
  the other, the most promising first, and turns back where there is no way.

  Then the path is checked from the root down, as chapter 6 of RFC 5280 says: every
  signature, every day of validity, every name, that whoever signed was allowed to,
  and that nobody went beyond the limits set further up. The policies, a kind of
  label for how carefully a certificate was made, are followed along a graph; hardly
  anybody uses them, but the rules say how.

  What is different here:
  - Anchors that are Merkle trees are left out, with everything that is for them.
  - All certificates are there from the start: nothing is asked for from the
    network while a path is looked for. The caller may add what it found and try
    again.
  - There is no cache of signatures that were checked, and no log for finding
    mistakes.
  - Of the purposes only those of servers and clients of TLS are there. }
unit boringssl.pki.verify;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.bytestring, boringssl.evp, boringssl.pki.der, boringssl.pki.errors, boringssl.pki.names,
  boringssl.pki.certificate;

type
  TCertificateTrustType = (
    { distrusted: a chain with this one in it is never good }
    DISTRUSTED,
    { nothing is known about it: trusted if somebody trusted has signed it }
    UNSPECIFIED,
    { a root; a target that may be trusted without anybody's signature; and both }
    TRUSTED_ANCHOR, TRUSTED_LEAF, TRUSTED_ANCHOR_OR_LEAF);

  TCertificateTrust = record
    Kind: TCertificateTrustType;
    { for roots: whether their own dates and limits count, which they do not in the
      standard, and whether they must say that they are makers }
    EnforceAnchorExpiry, EnforceAnchorConstraints, RequireAnchorBasicConstraints: Boolean;
    { for targets: whether they must have signed themselves }
    RequireLeafSelfsigned: Boolean;
    { all flags off }
    class function Make(Kind: TCertificateTrustType): TCertificateTrust; static;
  end;

  { what the certificate is wanted for; the strict ones take warnings for errors }
  TKeyPurpose = (ANY_EKU, SERVER_AUTH, CLIENT_AUTH, SERVER_AUTH_STRICT, CLIENT_AUTH_STRICT, SERVER_AUTH_STRICT_LEAF,
    CLIENT_AUTH_STRICT_LEAF);

  { What a caller decides for itself. }
  TVerifyCertificateChainDelegate = class
    function IsSignatureAlgorithmAcceptable(Algorithm: TSignatureAlgorithm; var Errors: TCertErrors): Boolean;
      virtual; abstract;
    function IsPublicKeyAcceptable(const Key: TEVP_PKEY; var Errors: TCertErrors): Boolean; virtual; abstract;
    { looks at a whole chain that has just been checked, and may add errors }
    procedure CheckPathAfterVerification(const Certs: TParsedCertificateList; var Errors: TCertPathErrors); virtual;
    { whether it has taken too long }
    function IsDeadlineExpired: Boolean; virtual;
  end;

  { the usual decisions: RSA not smaller than so many bits, and SHA-1 or not }
  TSimplePathBuilderDelegate = class(TVerifyCertificateChainDelegate)
  private
    FMinRsaBits: LongInt;
    FAllowSha1: Boolean;
  public
    constructor Create(MinRsaBits: LongInt; AllowSha1: Boolean = False);
    function IsSignatureAlgorithmAcceptable(Algorithm: TSignatureAlgorithm; var Errors: TCertErrors): Boolean;
      override;
    function IsPublicKeyAcceptable(const Key: TEVP_PKEY; var Errors: TCertErrors): Boolean; override;
  end;

  { What the caller knows of policies, which browsers do not. }
  TPolicyOptions = record
    InitialExplicitPolicy, InitialPolicyMappingInhibit, InitialAnyPolicyInhibit: Boolean;
    { sorted }
    UserInitialPolicySet: TOidList;
  end;

  { certificates with what is thought of them }
  TTrustStore = class
  private
    FCerts: TParsedCertificateList;
    FTrusts: array of TCertificateTrust;
    FCount: SizeInt;
    { where the certificates with one hash of the subject begin, and the next ones,
      counted from 1 }
    FHeads: array[0..255] of LongInt;
    FNexts: array of LongInt;
  public
    procedure AddCertificate(const Cert: IParsedCertificate; const Trust: TCertificateTrust);
    procedure AddTrustAnchor(const Cert: IParsedCertificate);
    { adds those whose subject is the issuer of Cert }
    procedure GetIssuersOf(Cert: TParsedCertificate; var Issuers: TParsedCertificateList);
    function GetTrust(Cert: TParsedCertificate): TCertificateTrust;
    property Count: SizeInt read FCount;
  end;

  { one way that was tried }
  TCertPath = record
    { the target first }
    Certs: TParsedCertificateList;
    LastCertTrust: TCertificateTrust;
    Errors: TCertPathErrors;
    UserConstrainedPolicySet: TOidList;
    function IsValid: Boolean;
    function ToDebugString: RawByteString;
  end;

  { Looks for a way from Target to a root of Store. Others may be in between: those
    the server sent. The options are fields that may be set before Run. }
  TCertPathBuilder = class
  private
    FTarget: IParsedCertificate;
    FStore: TTrustStore;
    FIntermediates: TTrustStore;
    FDelegate: TVerifyCertificateChainDelegate;
    procedure AddResultPath(const Path: TCertPath);
  public
    Time: TGeneralizedTime;
    KeyPurpose: TKeyPurpose;
    Policy: TPolicyOptions;
    { 0 is no limit }
    IterationLimit, DepthLimit, ValidPathLimit: LongInt;
    { after Run: all ways, and the best of them }
    Paths: array of TCertPath;
    BestResultIndex: SizeInt;
    ExceededIterationLimit, ExceededDeadline: Boolean;
    IterationCount: LongInt;
    { the store and the delegate stay the caller's }
    constructor Create(const Target: IParsedCertificate; Store: TTrustStore;
      Delegate: TVerifyCertificateChainDelegate; ATime: TGeneralizedTime; AKeyPurpose: TKeyPurpose);
    destructor Destroy; override;
    procedure AddIntermediate(const Cert: IParsedCertificate);
    procedure Run;
    function HasValidPath: Boolean;
  end;

{ any policy will do, and nothing is asked for }
function DefaultPolicyOptions: TPolicyOptions;

{ Checks one chain, the target first, whose last one is trusted as LastCertTrust says. }
procedure VerifyCertificateChain(const Certs: TParsedCertificateList; const LastCertTrust: TCertificateTrust;
  Delegate: TVerifyCertificateChainDelegate; Time: TGeneralizedTime; RequiredKeyPurpose: TKeyPurpose;
  const Policy: TPolicyOptions; out UserConstrainedPolicySet: TOidList; var Errors: TCertPathErrors);
function VerifyCertificateIsSelfSigned(Cert: TParsedCertificate; var Errors: TCertErrors): Boolean;

implementation

{ TCertificateTrust }

class function TCertificateTrust.Make(Kind: TCertificateTrustType): TCertificateTrust;
begin
  Result := System.Default(TCertificateTrust);
  Result.Kind := Kind;
end;

function DefaultPolicyOptions: TPolicyOptions;
begin
  Result := System.Default(TPolicyOptions);
  SetLength(Result.UserInitialPolicySet, 1);
  Result.UserInitialPolicySet[0] := kAnyPolicyOid;
end;

{ the delegates }

procedure TVerifyCertificateChainDelegate.CheckPathAfterVerification(const Certs: TParsedCertificateList;
  var Errors: TCertPathErrors);
begin
end;

function TVerifyCertificateChainDelegate.IsDeadlineExpired: Boolean;
begin
  Result := False;
end;

constructor TSimplePathBuilderDelegate.Create(MinRsaBits: LongInt; AllowSha1: Boolean);
begin
  inherited Create;
  FMinRsaBits := MinRsaBits;
  FAllowSha1 := AllowSha1;
end;

function TSimplePathBuilderDelegate.IsSignatureAlgorithmAcceptable(Algorithm: TSignatureAlgorithm;
  var Errors: TCertErrors): Boolean;
begin
  case Algorithm of
    kUnknown: Result := False;
    kRsaPkcs1Sha1, kEcdsaSha1: Result := FAllowSha1;
  else
    Result := True;
  end;
end;

function TSimplePathBuilderDelegate.IsPublicKeyAcceptable(const Key: TEVP_PKEY; var Errors: TCertErrors): Boolean;
begin
  Result := Key.Kind <> EVP_PKEY_NONE;
  if (Key.Kind = EVP_PKEY_RSA) and (EVP_PKEY_bits(Key) < FMinRsaBits) then
  begin
    Errors.AddWarning('RSA modulus too small', CertErrorNumber('actual', EVP_PKEY_bits(Key)) + #10 +
      CertErrorNumber('minimum', FMinRsaBits));
    Result := False;
  end;
end;

{ sorted lists of policies }

{ where S is, or where it would have to be put }
function FindOid(const List: TOidList; Count: SizeInt; const S: RawByteString; out Index: SizeInt): Boolean;
var
  L, H, M: SizeInt;
begin
  L := 0;
  H := Count;
  while L < H do
  begin
    M := (L + H) div 2;
    if List[M] < S then
      L := M + 1
    else
      H := M;
  end;
  Index := L;
  Result := (L < Count) and (List[L] = S);
end;

procedure IncludeOid(var List: TOidList; const S: RawByteString);
var
  I: SizeInt;
begin
  if not FindOid(List, System.Length(List), S, I) then System.Insert(S, List, I);
end;

type
  { The policies that are valid so far. RFC 5280 has a tree, which a malicious chain can
    make grow without end; as a graph, with one node for each policy of a certificate, it
    has the same meaning. A level belongs to a certificate, and a node of it knows those
    of the level above from which it comes. "Any policy" is not a node, but a flag. }
  TPolicyNode = record
    { none if it comes from "any policy" }
    ParentPolicies: TOidList;
    { whether the certificate maps it to another }
    Mapped: Boolean;
    { used while the result is gathered }
    Reachable: Boolean;
  end;
  TPolicyLevel = record
    { sorted, and the nodes in the same order }
    Policies: TOidList;
    Nodes: array of TPolicyNode;
  end;

  { which policies the next certificate may have, and from which of ours each comes }
  TPolicyLevelDetails = record
    Expected: TOidList;
    Parents: array of TOidList;
    HasAnyPolicy: Boolean;
    procedure Expect(const Policy, Parent: RawByteString);
  end;

  TValidPolicyGraph = record
    Levels: array of TPolicyLevel;
    Current: TPolicyLevelDetails;
    procedure Init;
    function IsNull: Boolean;
    procedure SetNull;
    function StartLevel: TPolicyLevelDetails;
    function GetUserConstrainedPolicySet(const UserInitial: TOidList): TOidList;
    function AddNode(const Policy: RawByteString; const Parents: TOidList): SizeInt;
    procedure AddPolicyMapping(const IssuerPolicy, SubjectPolicy: RawByteString);
    procedure DeleteNode(const Policy: RawByteString);
  end;

procedure TPolicyLevelDetails.Expect(const Policy, Parent: RawByteString);
var
  I, N: SizeInt;
begin
  if not FindOid(Expected, System.Length(Expected), Policy, I) then
  begin
    System.Insert(Policy, Expected, I);
    N := System.Length(Parents);
    SetLength(Parents, N + 1);
    while N > I do
    begin
      Parents[N] := Parents[N - 1];
      Dec(N);
    end;
    Parents[I] := nil;
  end;
  { the list may be shared with a copy of these details, so it is made anew }
  N := System.Length(Parents[I]);
  SetLength(Parents[I], N + 1);
  Parents[I][N] := Parent;
end;

{ before the first certificate everything is valid }
procedure TValidPolicyGraph.Init;
begin
  SetNull;
  StartLevel;
  Current.HasAnyPolicy := True;
end;

function TValidPolicyGraph.IsNull: Boolean;
begin
  Result := not Current.HasAnyPolicy and ((Levels = nil) or (Levels[High(Levels)].Policies = nil));
end;

procedure TValidPolicyGraph.SetNull;
begin
  Levels := nil;
  Current := System.Default(TPolicyLevelDetails);
end;

{ Begins the level of the next certificate, and gives back what the one before expects. }
function TValidPolicyGraph.StartLevel: TPolicyLevelDetails;
var
  I: SizeInt;
begin
  { what was not mapped is expected as it is }
  if Levels <> nil then
    with Levels[High(Levels)] do
      for I := 0 to High(Policies) do
        if not Nodes[I].Mapped then Current.Expect(Policies[I], Policies[I]);
  Result := Current;
  SetLength(Levels, System.Length(Levels) + 1);
  Current := System.Default(TPolicyLevelDetails);
end;

{ What the last certificate stands for, in terms of what the caller knows: the policies at
  the top of all ways that reach the bottom, if the caller has asked for them. }
function TValidPolicyGraph.GetUserConstrainedPolicySet(const UserInitial: TOidList): TOidList;
var
  I, J, K, Found: SizeInt;
  UserHasAny: Boolean;
begin
  Result := nil;
  if Levels = nil then Exit;
  UserHasAny := FindOid(UserInitial, System.Length(UserInitial), kAnyPolicyOid, Found);
  if Current.HasAnyPolicy then
  begin
    if not UserHasAny then Exit(UserInitial);
    SetLength(Result, 1);
    Result[0] := kAnyPolicyOid;
    Exit;
  end;
  with Levels[High(Levels)] do
    for J := 0 to High(Nodes) do Nodes[J].Reachable := True;
  for I := High(Levels) downto 0 do
    for J := 0 to High(Levels[I].Nodes) do
    begin
      if not Levels[I].Nodes[J].Reachable then Continue;
      if Levels[I].Nodes[J].ParentPolicies = nil then
      begin
        if UserHasAny or FindOid(UserInitial, System.Length(UserInitial), Levels[I].Policies[J], Found) then
          IncludeOid(Result, Levels[I].Policies[J]);
      end
      else if I > 0 then
        for K := 0 to High(Levels[I].Nodes[J].ParentPolicies) do
          if FindOid(Levels[I - 1].Policies, System.Length(Levels[I - 1].Policies),
            Levels[I].Nodes[J].ParentPolicies[K], Found) then
            Levels[I - 1].Nodes[Found].Reachable := True;
    end;
end;

{ adds a policy to the level of the last certificate, where it must not be yet }
function TValidPolicyGraph.AddNode(const Policy: RawByteString; const Parents: TOidList): SizeInt;
var
  N: SizeInt;
begin
  with Levels[High(Levels)] do
  begin
    if FindOid(Policies, System.Length(Policies), Policy, Result) then Exit;
    System.Insert(Policy, Policies, Result);
    N := System.Length(Nodes);
    SetLength(Nodes, N + 1);
    while N > Result do
    begin
      Nodes[N] := Nodes[N - 1];
      Dec(N);
    end;
    Nodes[Result].ParentPolicies := Parents;
    Nodes[Result].Mapped := False;
    Nodes[Result].Reachable := False;
  end;
end;

{ the certificate says that what is IssuerPolicy here is SubjectPolicy further down }
procedure TValidPolicyGraph.AddPolicyMapping(const IssuerPolicy, SubjectPolicy: RawByteString);
var
  I: SizeInt;
begin
  if Levels = nil then Exit;
  if not FindOid(Levels[High(Levels)].Policies, System.Length(Levels[High(Levels)].Policies), IssuerPolicy, I) then
  begin
    { one that is only there as a part of "any policy" must get a node of its own }
    if not Current.HasAnyPolicy then Exit;
    I := AddNode(IssuerPolicy, nil);
  end;
  Levels[High(Levels)].Nodes[I].Mapped := True;
  Current.Expect(SubjectPolicy, IssuerPolicy);
end;

procedure TValidPolicyGraph.DeleteNode(const Policy: RawByteString);
var
  I: SizeInt;
begin
  if Levels = nil then Exit;
  with Levels[High(Levels)] do
    if FindOid(Policies, System.Length(Policies), Policy, I) then
    begin
      System.Delete(Policies, I, 1);
      System.Delete(Nodes, I, 1);
    end;
end;

{ Checking one chain. }

type
  TPathVerifier = record
    PolicyGraph: TValidPolicyGraph;
    UserConstrainedPolicySet: TOidList;
    { the certificates whose limits of names apply to all further down }
    NameConstraintsList: array of TParsedCertificate;
    { After how many more certificates a policy must be there, "any policy" is no longer
      one, and policies may no longer be mapped }
    ExplicitPolicy, InhibitAnyPolicy, PolicyMapping: SizeInt;
    { of the one above: its key, and its name }
    WorkingPublicKey: TEVP_PKEY;
    WorkingNormalizedIssuerName: RawByteString;
    { how many more makers there may be }
    MaxPathLength: SizeInt;
    Delegate: TVerifyCertificateChainDelegate;
    Time: TGeneralizedTime;
    KeyPurpose: TKeyPurpose;
    procedure VerifyPolicies(Cert: TParsedCertificate; IsTarget: Boolean; var Errors: TCertErrors);
    procedure VerifyPolicyMappings(Cert: TParsedCertificate; var Errors: TCertErrors);
    procedure ApplyPolicyConstraints(Cert: TParsedCertificate);
    procedure ApplyNameConstraints(Cert: TParsedCertificate);
    function BasicCertificateProcessing(Cert: TParsedCertificate; IsTarget, IsTargetIssuer: Boolean;
      var Errors: TCertErrors): Boolean;
    procedure PrepareForNextCertificate(Cert: TParsedCertificate; var Errors: TCertErrors);
    procedure WrapUp(Cert: TParsedCertificate; const UserInitial: TOidList; var Errors: TCertErrors);
    procedure ApplyTrustAnchorConstraints(Cert: TParsedCertificate; var Errors: TCertErrors);
    function ProcessRootCertificate(Cert: TParsedCertificate; const Trust: TCertificateTrust;
      var Errors: TCertErrors): Boolean;
    procedure ProcessSingleCertChain(Cert: TParsedCertificate; const Trust: TCertificateTrust;
      var Errors: TCertErrors);
    procedure ParseAndCheckPublicKey(Cert: TParsedCertificate; out Key: TEVP_PKEY; var Errors: TCertErrors);
  end;

{ whether the maker has signed for itself, as with a new key }
function IsSelfIssued(Cert: TParsedCertificate): Boolean;
begin
  Result := Cert.NormalizedSubject = Cert.NormalizedIssuer;
end;

{ every critical extension must be one that is looked at somewhere }
procedure VerifyNoUnconsumedCriticalExtensions(Cert: TParsedCertificate; var Errors: TCertErrors);
var
  I: SizeInt;
  Handled: Boolean;
  Unused: TOidList;
  UnusedErrors: TCertErrors;
begin
  for I := 0 to High(Cert.Extensions) do
    with Cert.Extensions[I] do
    begin
      if not Critical then Continue;
      { Microsoft's own list of purposes says the same as the usual one }
      if CBS_mem_equal(Oid, kMSApplicationPoliciesOid) and Cert.HasExtendedKeyUsage then Continue;
      if CBS_mem_equal(Oid, kCertificatePoliciesOid) then
      begin
        UnusedErrors.Nodes := nil;
        Handled := ParseCertificatePolicies(Value, True, Unused, UnusedErrors);
      end
      else
        Handled := CBS_mem_equal(Oid, kBasicConstraintsOid) or CBS_mem_equal(Oid, kKeyUsageOid) or
          CBS_mem_equal(Oid, kExtKeyUsageOid) or CBS_mem_equal(Oid, kNameConstraintsOid) or
          CBS_mem_equal(Oid, kSubjectAltNameOid) or CBS_mem_equal(Oid, kPolicyMappingsOid) or
          CBS_mem_equal(Oid, kPolicyConstraintsOid) or CBS_mem_equal(Oid, kInhibitAnyPolicyOid);
      if not Handled then
        Errors.AddError(kUnconsumedCriticalExtension, CertErrorDer('oid', Oid) + #10 + CertErrorDer('value', Value));
    end;
end;

procedure VerifyTimeValidity(Cert: TParsedCertificate; Time: TGeneralizedTime; var Errors: TCertErrors);
begin
  if Time < Cert.NotBefore then Errors.AddError(kValidityFailedNotBefore);
  if Cert.NotAfter < Time then Errors.AddError(kValidityFailedNotAfter);
end;

{ The algorithm stands in two places, of which only one is signed: they must agree. }
function VerifySignatureAlgorithmsMatch(Cert: TParsedCertificate; var Errors: TCertErrors): Boolean;
var
  Inner: TSignatureAlgorithm;
  Params: RawByteString;
begin
  if CBS_equal(Cert.SignatureAlgorithmTlv, Cert.TbsSignatureAlgorithmTlv) then Exit(True);
  Inner := ParseSignatureAlgorithm(Cert.TbsSignatureAlgorithmTlv);
  if (Cert.SignatureAlgorithm = kUnknown) or (Inner = kUnknown) then
  begin
    Errors.AddError(kUnacceptableSignatureAlgorithm);
    Exit(False);
  end;
  Params := CertErrorDer('Certificate.algorithm', Cert.SignatureAlgorithmTlv) + #10 +
    CertErrorDer('TBSCertificate.signature', Cert.TbsSignatureAlgorithmTlv);
  Result := Cert.SignatureAlgorithm = Inner;
  if Result then
    Errors.AddWarning(kSignatureAlgorithmsDifferentEncoding, Params)
  else
    Errors.AddError(kSignatureAlgorithmMismatch, Params);
end;

{ Whether the certificate is meant for what it is wanted for. The list of purposes of a
  maker limits those further down. }
procedure VerifyExtendedKeyUsage(Cert: TParsedCertificate; Purpose: TKeyPurpose; IsTarget, IsTargetIssuer: Boolean;
  var Errors: TCertErrors);
var
  HasAny, HasWanted, IsServer, Strict: Boolean;

  function Has(const Oid: RawByteString): Boolean;
  var
    I: SizeInt;
  begin
    for I := 0 to High(Cert.ExtendedKeyUsage) do
      if CBS_mem_equal(Cert.ExtendedKeyUsage[I], Oid) then Exit(True);
    Result := False;
  end;

  { a purpose that must not be in the same certificate }
  procedure Prohibit(const Oid: RawByteString; const Id: TCertErrorId);
  begin
    if not Has(Oid) then Exit;
    if Strict then
      Errors.AddError(Id)
    else
      Errors.AddWarning(Id);
  end;

begin
  if Purpose = ANY_EKU then Exit;
  IsServer := Purpose in [SERVER_AUTH, SERVER_AUTH_STRICT, SERVER_AUTH_STRICT_LEAF];
  { some are strict with the target only }
  Strict := (Purpose in [SERVER_AUTH_STRICT, CLIENT_AUTH_STRICT]) or
    IsTarget and (Purpose in [SERVER_AUTH_STRICT_LEAF, CLIENT_AUTH_STRICT_LEAF]);
  if IsTarget then
  begin
    if not Cert.HasExtendedKeyUsage then Errors.AddWarning(kEkuNotPresent);
    Prohibit(kCodeSigning, kEkuHasProhibitedCodeSigning);
    Prohibit(kOCSPSigning, kEkuHasProhibitedOCSPSigning);
    Prohibit(kTimeStamping, kEkuHasProhibitedTimeStamping);
  end
  else if IsTargetIssuer then
  begin
    Prohibit(kCodeSigning, kEkuHasProhibitedCodeSigning);
    Prohibit(kTimeStamping, kEkuHasProhibitedTimeStamping);
  end;

  HasAny := Has(kAnyEKU);
  if IsServer then
    HasWanted := Has(kServerAuth)
  else
    HasWanted := Has(kClientAuth);
  if HasAny and not HasWanted then
    if IsTarget or IsTargetIssuer then
    begin
      if IsServer then
        Errors.AddWarning(kEkuLacksServerAuthButHasAnyEKU)
      else
        Errors.AddWarning(kEkuLacksClientAuthButHasAnyEKU);
    end
    else
      { makers further up may have any purpose instead }
      HasWanted := True;
  { and the last maker before a server need not have a list }
  if IsServer and IsTargetIssuer and not Cert.HasExtendedKeyUsage then HasWanted := True;
  if HasWanted then Exit;
  if not Strict and (not Cert.HasExtendedKeyUsage or HasAny) then Exit;
  if IsServer then
    Errors.AddError(kEkuLacksServerAuth)
  else
    Errors.AddError(kEkuLacksClientAuth);
end;

procedure TPathVerifier.VerifyPolicies(Cert: TParsedCertificate; IsTarget: Boolean; var Errors: TCertErrors);
var
  Previous: TPolicyLevelDetails;
  { which of the expected ones the certificate has }
  Taken: array of Boolean;
  HasAny: Boolean;
  I, J: SizeInt;
begin
  if not Cert.HasPolicyOids then
    PolicyGraph.SetNull
  else if not PolicyGraph.IsNull then
  begin
    Previous := PolicyGraph.StartLevel;
    SetLength(Taken, System.Length(Previous.Expected));
    HasAny := False;
    for I := 0 to High(Cert.PolicyOids) do
      if Cert.PolicyOids[I] = kAnyPolicyOid then
        HasAny := True
      else if FindOid(Previous.Expected, System.Length(Previous.Expected), Cert.PolicyOids[I], J) then
      begin
        PolicyGraph.AddNode(Cert.PolicyOids[I], Previous.Parents[J]);
        Taken[J] := True;
      end
      else if Previous.HasAnyPolicy then
        PolicyGraph.AddNode(Cert.PolicyOids[I], nil);
    { "any policy" stands for all that were expected and are not there }
    if HasAny and ((InhibitAnyPolicy > 0) or not IsTarget and IsSelfIssued(Cert)) then
    begin
      for J := 0 to High(Previous.Expected) do
        if not Taken[J] then PolicyGraph.AddNode(Previous.Expected[J], Previous.Parents[J]);
      if Previous.HasAnyPolicy then PolicyGraph.Current.HasAnyPolicy := True;
    end;
  end;
  if (ExplicitPolicy = 0) and PolicyGraph.IsNull then Errors.AddError(kNoValidPolicy);
end;

procedure TPathVerifier.VerifyPolicyMappings(Cert: TParsedCertificate; var Errors: TCertErrors);
var
  I: SizeInt;
begin
  for I := 0 to High(Cert.PolicyMappings) do
    with Cert.PolicyMappings[I] do
      if CBS_mem_equal(IssuerPolicy, kAnyPolicyOid) or CBS_mem_equal(SubjectPolicy, kAnyPolicyOid) then
      begin
        PolicyGraph.SetNull;
        Errors.AddError(kPolicyMappingAnyPolicy);
        Exit;
      end;
  for I := 0 to High(Cert.PolicyMappings) do
    with Cert.PolicyMappings[I] do
      if PolicyMapping > 0 then
        PolicyGraph.AddPolicyMapping(CBS_string(IssuerPolicy), CBS_string(SubjectPolicy))
      else
        PolicyGraph.DeleteNode(CBS_string(IssuerPolicy));
end;

{ limits can only become narrower }
procedure TPathVerifier.ApplyPolicyConstraints(Cert: TParsedCertificate);

  procedure Limit(var Value: SizeInt; NewValue: LongInt);
  begin
    if (NewValue >= 0) and (NewValue < Value) then Value := NewValue;
  end;

begin
  Limit(ExplicitPolicy, Cert.RequireExplicitPolicy);
  Limit(PolicyMapping, Cert.InhibitPolicyMapping);
  Limit(InhibitAnyPolicy, Cert.InhibitAnyPolicy);
end;

procedure TPathVerifier.ApplyNameConstraints(Cert: TParsedCertificate);
begin
  if not Cert.HasNameConstraints then Exit;
  SetLength(NameConstraintsList, System.Length(NameConstraintsList) + 1);
  NameConstraintsList[High(NameConstraintsList)] := Cert;
end;

procedure TPathVerifier.ParseAndCheckPublicKey(Cert: TParsedCertificate; out Key: TEVP_PKEY;
  var Errors: TCertErrors);
begin
  if not EVP_PKEY_from_subject_public_key_info(Key, Cert.SpkiTlv) then
  begin
    Key.Kind := EVP_PKEY_NONE;
    Errors.AddError(kFailedParsingSpki);
  end
  else if not Delegate.IsPublicKeyAcceptable(Key, Errors) then
    Errors.AddError(kUnacceptablePublicKey);
end;

{ What is done for every certificate but the root. False if there is no point in going on:
  what follows a wrong signature may have been written by anybody. }
function TPathVerifier.BasicCertificateProcessing(Cert: TParsedCertificate; IsTarget, IsTargetIssuer: Boolean;
  var Errors: TCertErrors): Boolean;
var
  I: SizeInt;
  Subject: TCBS;
begin
  Result := VerifySignatureAlgorithmsMatch(Cert, Errors);
  if (Cert.SignatureAlgorithm = kUnknown) or
    not Delegate.IsSignatureAlgorithmAcceptable(Cert.SignatureAlgorithm, Errors) then
  begin
    Errors.AddError(kUnacceptableSignatureAlgorithm);
    Exit(False);
  end;
  { without a key the error has been noted with the certificate it belongs to }
  if WorkingPublicKey.Kind = EVP_PKEY_NONE then Exit(False);
  if (Cert.SignatureValue.UnusedBits <> 0) or
    not VerifySignedData(Cert.SignatureAlgorithm, Cert.TbsTlv, Cert.SignatureValue.Bytes, WorkingPublicKey) then
  begin
    Errors.AddError(kVerifySignedDataFailed);
    Exit(False);
  end;
  if not Result then Exit;

  VerifyTimeValidity(Cert, Time, Errors);
  if Cert.NormalizedIssuer <> WorkingNormalizedIssuerName then Errors.AddError(kSubjectDoesNotMatchIssuer);
  if not IsSelfIssued(Cert) or IsTarget then
  begin
    Subject := CBS_of(Cert.NormalizedSubject);
    for I := 0 to High(NameConstraintsList) do
      IsPermittedCert(NameConstraintsList[I].NameConstraints, Subject, Cert.HasSubjectAltNames, Cert.SubjectAltNames,
        Errors);
  end;
  VerifyPolicies(Cert, IsTarget, Errors);
  VerifyExtendedKeyUsage(Cert, KeyPurpose, IsTarget, IsTargetIssuer, Errors);
end;

{ what a maker's certificate means for the next one down }
procedure TPathVerifier.PrepareForNextCertificate(Cert: TParsedCertificate; var Errors: TCertErrors);
begin
  VerifyPolicyMappings(Cert, Errors);
  WorkingNormalizedIssuerName := Cert.NormalizedSubject;
  ParseAndCheckPublicKey(Cert, WorkingPublicKey, Errors);
  ApplyNameConstraints(Cert);
  if not IsSelfIssued(Cert) then
  begin
    if ExplicitPolicy > 0 then Dec(ExplicitPolicy);
    if PolicyMapping > 0 then Dec(PolicyMapping);
    if InhibitAnyPolicy > 0 then Dec(InhibitAnyPolicy);
  end;
  ApplyPolicyConstraints(Cert);

  { only somebody who is said to be a maker may sign }
  if not Cert.HasBasicConstraints then
    Errors.AddError(kMissingBasicConstraints)
  else if not Cert.IsCa then
    Errors.AddError(kBasicConstraintsIndicatesNotCa);
  if not IsSelfIssued(Cert) then
    if MaxPathLength = 0 then
      Errors.AddError(kMaxPathLengthViolated)
    else
      Dec(MaxPathLength);
  if Cert.HasPathLen and (Cert.PathLen < MaxPathLength) then MaxPathLength := Cert.PathLen;
  if Cert.HasKeyUsage and not AssertsBit(Cert.KeyUsage, KEY_USAGE_BIT_KEY_CERT_SIGN) then
    Errors.AddError(kKeyCertSignBitNotSet);
  VerifyNoUnconsumedCriticalExtensions(Cert, Errors);
end;

{ what remains for the target }
procedure TPathVerifier.WrapUp(Cert: TParsedCertificate; const UserInitial: TOidList; var Errors: TCertErrors);
var
  Unused: TEVP_PKEY;
begin
  if ExplicitPolicy > 0 then Dec(ExplicitPolicy);
  if Cert.RequireExplicitPolicy = 0 then ExplicitPolicy := 0;
  VerifyNoUnconsumedCriticalExtensions(Cert, Errors);
  UserConstrainedPolicySet := PolicyGraph.GetUserConstrainedPolicySet(UserInitial);
  if (ExplicitPolicy = 0) and (UserConstrainedPolicySet = nil) then Errors.AddError(kNoValidPolicy);
  if Cert.IsCa then
    case KeyPurpose of
      ANY_EKU: ;
      SERVER_AUTH, CLIENT_AUTH: Errors.AddWarning(kTargetCertShouldNotBeCa);
    else
      Errors.AddError(kTargetCertShouldNotBeCa);
    end;
  ParseAndCheckPublicKey(Cert, Unused, Errors);
end;

{ the root's own limits, for those roots where they are to count }
procedure TPathVerifier.ApplyTrustAnchorConstraints(Cert: TParsedCertificate; var Errors: TCertErrors);
begin
  if Cert.HasPolicyOids then VerifyPolicies(Cert, False, Errors);
  VerifyPolicyMappings(Cert, Errors);
  ApplyPolicyConstraints(Cert);
  if Cert.HasKeyUsage and not AssertsBit(Cert.KeyUsage, KEY_USAGE_BIT_KEY_CERT_SIGN) then
    Errors.AddError(kKeyCertSignBitNotSet);
  VerifyExtendedKeyUsage(Cert, KeyPurpose, False, False, Errors);
  ApplyNameConstraints(Cert);
  if Cert.HasBasicConstraints then
  begin
    if not Cert.IsCa then Errors.AddError(kBasicConstraintsIndicatesNotCa);
    if Cert.HasPathLen then MaxPathLength := Cert.PathLen;
  end;
  VerifyNoUnconsumedCriticalExtensions(Cert, Errors);
end;

function TPathVerifier.ProcessRootCertificate(Cert: TParsedCertificate; const Trust: TCertificateTrust;
  var Errors: TCertErrors): Boolean;
begin
  case Trust.Kind of
    UNSPECIFIED, TRUSTED_LEAF:
      begin
        Errors.AddError(kCertIsNotTrustAnchor);
        Exit(False);
      end;
    DISTRUSTED:
      begin
        Errors.AddError(kDistrustedByTrustStore);
        Exit(False);
      end;
  end;
  if Trust.EnforceAnchorExpiry then VerifyTimeValidity(Cert, Time, Errors);
  if Trust.EnforceAnchorConstraints then
  begin
    if Trust.RequireAnchorBasicConstraints and not Cert.HasBasicConstraints and (Cert.Version = 3) then
      Errors.AddError(kMissingBasicConstraints);
    ApplyTrustAnchorConstraints(Cert, Errors);
  end;
  { its signature proves nothing: it is trusted because it is in the store }
  ParseAndCheckPublicKey(Cert, WorkingPublicKey, Errors);
  WorkingNormalizedIssuerName := Cert.NormalizedSubject;
  Result := True;
end;

{ a target that is trusted for itself }
procedure TPathVerifier.ProcessSingleCertChain(Cert: TParsedCertificate; const Trust: TCertificateTrust;
  var Errors: TCertErrors);
var
  Unused: TEVP_PKEY;
begin
  case Trust.Kind of
    UNSPECIFIED, TRUSTED_ANCHOR:
      begin
        Errors.AddError(kCertIsNotTrustAnchor);
        Exit;
      end;
    DISTRUSTED:
      begin
        Errors.AddError(kDistrustedByTrustStore);
        Exit;
      end;
  end;
  ParseAndCheckPublicKey(Cert, Unused, Errors);
  if Trust.RequireLeafSelfsigned and not VerifyCertificateIsSelfSigned(Cert, Errors) then Exit;
  VerifyTimeValidity(Cert, Time, Errors);
  VerifyExtendedKeyUsage(Cert, KeyPurpose, True, False, Errors);
  VerifyNoUnconsumedCriticalExtensions(Cert, Errors);
end;

procedure VerifyCertificateChain(const Certs: TParsedCertificateList; const LastCertTrust: TCertificateTrust;
  Delegate: TVerifyCertificateChainDelegate; Time: TGeneralizedTime; RequiredKeyPurpose: TKeyPurpose;
  const Policy: TPolicyOptions; out UserConstrainedPolicySet: TOidList; var Errors: TCertPathErrors);
var
  V: TPathVerifier;
  I, N: SizeInt;

  { how many certificates an option waits for: none, or more than there are }
  function Waits(Now: Boolean): SizeInt;
  begin
    if Now then
      Result := 0
    else
      Result := N + 1;
  end;

begin
  UserConstrainedPolicySet := nil;
  if Certs = nil then
  begin
    Errors.OtherErrors.AddError(kChainIsEmpty);
    Exit;
  end;
  V := System.Default(TPathVerifier);
  V.Delegate := Delegate;
  V.Time := Time;
  V.KeyPurpose := RequiredKeyPurpose;
  N := High(Certs);
  if N = 0 then
  begin
    V.ProcessSingleCertChain(Certs[0].Get, LastCertTrust, Errors.GetErrorsForCert(0)^);
    Exit;
  end;
  V.PolicyGraph.Init;
  V.ExplicitPolicy := Waits(Policy.InitialExplicitPolicy);
  V.InhibitAnyPolicy := Waits(Policy.InitialAnyPolicyInhibit);
  V.PolicyMapping := Waits(Policy.InitialPolicyMappingInhibit);
  V.MaxPathLength := N;

  { from the root down to the target }
  if not V.ProcessRootCertificate(Certs[N].Get, LastCertTrust, Errors.GetErrorsForCert(N)^) then Exit;
  for I := N - 1 downto 0 do
  begin
    if not V.BasicCertificateProcessing(Certs[I].Get, I = 0, I = 1, Errors.GetErrorsForCert(I)^) then Exit;
    if I > 0 then
      V.PrepareForNextCertificate(Certs[I].Get, Errors.GetErrorsForCert(I)^)
    else
      V.WrapUp(Certs[I].Get, Policy.UserInitialPolicySet, Errors.GetErrorsForCert(I)^);
  end;
  UserConstrainedPolicySet := V.UserConstrainedPolicySet;
end;

function VerifyCertificateIsSelfSigned(Cert: TParsedCertificate; var Errors: TCertErrors): Boolean;
var
  Key: TEVP_PKEY;
begin
  Result := False;
  if Cert.NormalizedSubject <> Cert.NormalizedIssuer then
    Errors.AddError(kSubjectDoesNotMatchIssuer)
  else if Cert.SignatureAlgorithm = kUnknown then
    Errors.AddError(kUnacceptableSignatureAlgorithm)
  else if not EVP_PKEY_from_subject_public_key_info(Key, Cert.SpkiTlv) or (Cert.SignatureValue.UnusedBits <> 0) or
    not VerifySignedData(Cert.SignatureAlgorithm, Cert.TbsTlv, Cert.SignatureValue.Bytes, Key) then
    Errors.AddError(kVerifySignedDataFailed)
  else
    Result := True;
end;

{ TTrustStore }

{ a number from 0 to 255 for a name }
function HashOf(const S: RawByteString): LongInt;
var
  I: SizeInt;
  H: LongWord;
begin
  H := 0;
  for I := 1 to System.Length(S) do H := H * 31 + Ord(S[I]);
  Result := (H xor H shr 8 xor H shr 16 xor H shr 24) and $FF;
end;

procedure TTrustStore.AddCertificate(const Cert: IParsedCertificate; const Trust: TCertificateTrust);
var
  H: LongInt;
  P: ^LongInt;
begin
  if FCount = System.Length(FCerts) then
  begin
    SetLength(FCerts, FCount * 2 + 8);
    SetLength(FTrusts, FCount * 2 + 8);
    SetLength(FNexts, FCount * 2 + 8);
  end;
  FCerts[FCount] := Cert;
  FTrusts[FCount] := Trust;
  FNexts[FCount] := 0;
  Inc(FCount);
  { at the end of its list: those that came first are tried first }
  H := HashOf(Cert.Get.NormalizedSubject);
  P := @FHeads[H];
  while P^ <> 0 do P := @FNexts[P^ - 1];
  P^ := FCount;
end;

procedure TTrustStore.AddTrustAnchor(const Cert: IParsedCertificate);
begin
  AddCertificate(Cert, TCertificateTrust.Make(TRUSTED_ANCHOR));
end;

procedure TTrustStore.GetIssuersOf(Cert: TParsedCertificate; var Issuers: TParsedCertificateList);
var
  I: LongInt;
begin
  I := FHeads[HashOf(Cert.NormalizedIssuer)];
  while I <> 0 do
  begin
    if FCerts[I - 1].Get.NormalizedSubject = Cert.NormalizedIssuer then
    begin
      SetLength(Issuers, System.Length(Issuers) + 1);
      Issuers[High(Issuers)] := FCerts[I - 1];
    end;
    I := FNexts[I - 1];
  end;
end;

function TTrustStore.GetTrust(Cert: TParsedCertificate): TCertificateTrust;
var
  I: LongInt;
begin
  I := FHeads[HashOf(Cert.NormalizedSubject)];
  while I <> 0 do
  begin
    if FCerts[I - 1].Get.Der = Cert.Der then Exit(FTrusts[I - 1]);
    I := FNexts[I - 1];
  end;
  Result := TCertificateTrust.Make(UNSPECIFIED);
end;

{ TCertPath }

function TCertPath.IsValid: Boolean;
begin
  Result := (Certs <> nil) and (LastCertTrust.Kind in [TRUSTED_ANCHOR, TRUSTED_LEAF, TRUSTED_ANCHOR_OR_LEAF]) and
    not Errors.ContainsHighSeverityErrors;
end;

function TCertPath.ToDebugString: RawByteString;
var
  Names: array of RawByteString;
  I: SizeInt;
begin
  SetLength(Names, System.Length(Certs));
  for I := 0 to High(Certs) do Names[I] := Certs[I].Get.SubjectName;
  Result := Errors.ToDebugString(Names);
end;

{ Looking for the way. }

type
  { somebody who may have made a certificate; the smaller Order, the likelier }
  TIssuerEntry = record
    Cert: IParsedCertificate;
    Trust: TCertificateTrust;
    Order: LongInt;
  end;
  { a certificate on the way, with those that may have made it }
  TCertIssuersIter = record
    Cert: IParsedCertificate;
    Issuers: array of TIssuerEntry;
    Asked: Boolean;
    Current: SizeInt;
    { those that were on the way already }
    Skipped: SizeInt;
  end;

{ How likely it is that Issuer has made Target: 0 to 8. It is best to be trusted, and to have
  the number of the key that Target gives. Being distrusted comes last. }
function TrustAndKeyIdentifierMatchToOrder(Target, Issuer: TParsedCertificate; Kind: TCertificateTrustType): LongInt;
var
  { 0 that is the key, 1 not known, 2 that is another one }
  Match: LongInt;
const
  kTrusted: array[0..2] of Byte = (0, 1, 4);
  kNotKnown: array[0..2] of Byte = (2, 3, 5);
begin
  Match := 1;
  if Target.HasAuthorityKeyIdentifier and Issuer.HasSubjectKeyIdentifier then
    Match := 2 * Ord(not CBS_equal(Target.AuthorityKeyIdentifier, Issuer.SubjectKeyIdentifier));
  case Kind of
    TRUSTED_ANCHOR, TRUSTED_ANCHOR_OR_LEAF: Result := kTrusted[Match];
    DISTRUSTED: Result := 6 + Match;
  else
    Result := kNotKnown[Match];
  end;
end;

{ whether A should be tried before B: of two that are as likely one that is signed by
  itself, or else the newer }
function TryBefore(const A, B: TIssuerEntry): Boolean;
var
  CertA, CertB: TParsedCertificate;
begin
  if A.Order <> B.Order then Exit(A.Order < B.Order);
  CertA := A.Cert.Get;
  CertB := B.Cert.Get;
  if IsSelfIssued(CertA) <> IsSelfIssued(CertB) then Exit(IsSelfIssued(CertA));
  if CertA.NotBefore <> CertB.NotBefore then Exit(CertA.NotBefore > CertB.NotBefore);
  Result := CertA.NotAfter > CertB.NotAfter;
end;

{ TCertPathBuilder }

constructor TCertPathBuilder.Create(const Target: IParsedCertificate; Store: TTrustStore;
  Delegate: TVerifyCertificateChainDelegate; ATime: TGeneralizedTime; AKeyPurpose: TKeyPurpose);
begin
  inherited Create;
  FTarget := Target;
  FStore := Store;
  FDelegate := Delegate;
  FIntermediates := TTrustStore.Create;
  Time := ATime;
  KeyPurpose := AKeyPurpose;
  Policy := DefaultPolicyOptions;
  ValidPathLimit := 1;
end;

destructor TCertPathBuilder.Destroy;
begin
  FIntermediates.Free;
  inherited Destroy;
end;

procedure TCertPathBuilder.AddIntermediate(const Cert: IParsedCertificate);
begin
  FIntermediates.AddCertificate(Cert, TCertificateTrust.Make(UNSPECIFIED));
end;

function TCertPathBuilder.HasValidPath: Boolean;
begin
  Result := (Paths <> nil) and Paths[BestResultIndex].IsValid;
end;

{ Keeps a way. The best is the first that is good, or else the first that at least ended
  with somebody known: its errors say more. }
procedure TCertPathBuilder.AddResultPath(const Path: TCertPath);
begin
  if not HasValidPath then
    if Path.IsValid or (Paths <> nil) and (Path.LastCertTrust.Kind <> UNSPECIFIED) and
      (Paths[BestResultIndex].LastCertTrust.Kind = UNSPECIFIED) then
      BestResultIndex := System.Length(Paths);
  SetLength(Paths, System.Length(Paths) + 1);
  Paths[High(Paths)] := Path;
end;

procedure TCertPathBuilder.Run;
var
  { the way so far }
  Way: array of TCertIssuersIter;
  Depth: SizeInt;
  { the next one to look at, or none }
  Next: TIssuerEntry;

  procedure CopyWay(out Path: TCertPath);
  var
    I: SizeInt;
  begin
    Path := System.Default(TCertPath);
    Path.LastCertTrust := TCertificateTrust.Make(UNSPECIFIED);
    SetLength(Path.Certs, Depth);
    for I := 0 to Depth - 1 do Path.Certs[I] := Way[I].Cert;
  end;

  { takes the last one off the way }
  procedure Pop;
  begin
    Dec(Depth);
    Way[Depth] := System.Default(TCertIssuersIter);
  end;

  { Two certificates are the same place on the way if name, other names and key are the
    same: going there twice would lead round in circles. }
  function IsPresent(Cert: TParsedCertificate): Boolean;
  var
    I: SizeInt;
  begin
    for I := 0 to Depth - 1 do
      with Way[I].Cert.Get do
        if (NormalizedSubject = Cert.NormalizedSubject) and CBS_equal(SpkiTlv, Cert.SpkiTlv) and
          CBS_equal(SubjectAltNamesValue, Cert.SubjectAltNamesValue) then
          Exit(True);
    Result := False;
  end;

  { gathers who may have made the last one on the way, the most promising first }
  procedure FindIssuers(var Iter: TCertIssuersIter);
  var
    Found: TParsedCertificateList;
    Entry: TIssuerEntry;
    I, J, K: SizeInt;
    Known: Boolean;
  begin
    Iter.Asked := True;
    Found := nil;
    FStore.GetIssuersOf(Iter.Cert.Get, Found);
    FIntermediates.GetIssuersOf(Iter.Cert.Get, Found);
    for I := 0 to High(Found) do
    begin
      Known := False;
      for J := 0 to High(Iter.Issuers) do
        if Iter.Issuers[J].Cert.Get.Der = Found[I].Get.Der then Known := True;
      if Known then Continue;
      Entry.Cert := Found[I];
      Entry.Trust := FStore.GetTrust(Found[I].Get);
      Entry.Order := TrustAndKeyIdentifierMatchToOrder(Iter.Cert.Get, Found[I].Get, Entry.Trust.Kind);
      K := System.Length(Iter.Issuers);
      SetLength(Iter.Issuers, K + 1);
      while (K > 0) and TryBefore(Entry, Iter.Issuers[K - 1]) do
      begin
        Iter.Issuers[K] := Iter.Issuers[K - 1];
        Dec(K);
      end;
      Iter.Issuers[K] := Entry;
    end;
  end;

  { Goes on until there is a way to be judged, good or not. False at the end of all ways,
    or if it takes too long; what was there then is in Path. }
  function GetNextPath(out Path: TCertPath): Boolean;
  var
    Unused: TCertErrors;
  begin
    Path := System.Default(TCertPath);
    Path.LastCertTrust := TCertificateTrust.Make(UNSPECIFIED);
    repeat
      if FDelegate.IsDeadlineExpired then
      begin
        CopyWay(Path);
        if (Depth = 0) and (Next.Cert <> nil) then
        begin
          SetLength(Path.Certs, 1);
          Path.Certs[0] := Next.Cert;
        end;
        Path.Errors.OtherErrors.AddError(kDeadlineExceeded);
        Exit(False);
      end;
      if (DepthLimit > 0) and (Depth >= DepthLimit) then
      begin
        CopyWay(Path);
        Path.Errors.OtherErrors.AddError(kDepthLimitExceeded);
        Pop;
        Exit(True);
      end;

      if Next.Cert = nil then
      begin
        if Depth = 0 then Exit(False);
        Inc(IterationCount);
        if (IterationLimit > 0) and (IterationCount > IterationLimit) then
        begin
          CopyWay(Path);
          Path.Errors.OtherErrors.AddError(kIterationLimitExceeded);
          Exit(False);
        end;
        with Way[Depth - 1] do
        begin
          if not Asked then FindIssuers(Way[Depth - 1]);
          if Current < System.Length(Issuers) then
          begin
            Next := Issuers[Current];
            Inc(Current);
          end
          else if Current > Skipped then
          begin
            { all have been tried }
            Pop;
            Continue;
          end
          else
          begin
            { nobody has made this one }
            CopyWay(Path);
            Path.Errors.GetErrorsForCert(Depth - 1).AddError(kNoIssuersFound);
            Pop;
            Exit(True);
          end;
        end;
      end;

      { trust may be only for the place at the end, or only for the beginning }
      if (Next.Trust.Kind = TRUSTED_ANCHOR) and (Depth = 0) or (Next.Trust.Kind = TRUSTED_LEAF) and (Depth > 0) then
        Next.Trust := TCertificateTrust.Make(UNSPECIFIED);
      Unused.Nodes := nil;
      if (Next.Trust.Kind in [TRUSTED_LEAF, TRUSTED_ANCHOR_OR_LEAF]) and (Depth = 0) and
        Next.Trust.RequireLeafSelfsigned and not VerifyCertificateIsSelfSigned(Next.Cert.Get, Unused) then
        Next.Trust := TCertificateTrust.Make(UNSPECIFIED);

      if Next.Trust.Kind <> UNSPECIFIED then
      begin
        { the end of a way: trusted, or distrusted }
        CopyWay(Path);
        SetLength(Path.Certs, Depth + 1);
        Path.Certs[Depth] := Next.Cert;
        Path.LastCertTrust := Next.Trust;
        Next := System.Default(TIssuerEntry);
        Exit(True);
      end;
      if IsPresent(Next.Cert.Get) then
        Inc(Way[Depth - 1].Skipped)
      else
      begin
        if Depth = System.Length(Way) then SetLength(Way, Depth * 2 + 4);
        Way[Depth].Cert := Next.Cert;
        Inc(Depth);
      end;
      Next := System.Default(TIssuerEntry);
    until False;
  end;

var
  Path: TCertPath;
  Good: LongInt;
begin
  Paths := nil;
  BestResultIndex := 0;
  IterationCount := 0;
  ExceededIterationLimit := False;
  ExceededDeadline := False;
  Depth := 0;
  Good := 0;
  Next := System.Default(TIssuerEntry);
  Next.Cert := FTarget;
  Next.Trust := FStore.GetTrust(FTarget.Get);
  while GetNextPath(Path) do
  begin
    if Path.LastCertTrust.Kind <> UNSPECIFIED then
      VerifyCertificateChain(Path.Certs, Path.LastCertTrust, FDelegate, Time, KeyPurpose, Policy,
        Path.UserConstrainedPolicySet, Path.Errors);
    FDelegate.CheckPathAfterVerification(Path.Certs, Path.Errors);
    AddResultPath(Path);
    if not Path.IsValid then Continue;
    Inc(Good);
    if Good = ValidPathLimit then Exit;
  end;
  if Path.Certs = nil then Exit;
  { it was given up }
  ExceededIterationLimit := Path.Errors.ContainsError(kIterationLimitExceeded);
  ExceededDeadline := Path.Errors.ContainsError(kDeadlineExceeded);
  FDelegate.CheckPathAfterVerification(Path.Certs, Path.Errors);
  AddResultPath(Path);
end;

end.
