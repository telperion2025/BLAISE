{ boringssl.pki.names - who a certificate is for and who made it, and which names a
  maker may vouch for. After pki/parse_name.cc, verify_name_match.cc,
  general_names.cc and name_constraints.cc of BoringSSL at the commit in versions.sh.
  Copyright 2015-2017 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  The names of people and firms are "distinguished names": a sequence of sets, nearly
  always of one attribute each, such as the country, the organisation and the common
  name. A certificate names its maker in this way, and that is how the maker's own
  certificate is found. To compare two of them they are brought into one form, in
  which spaces and capital letters do not count.

  The servers themselves are in the "subject alternative names", a list of "general
  names" of nine kinds: names in the DNS, addresses, and others that browsers do not
  use. The certificate of a maker may be limited by "name constraints" to parts of
  these trees: only names under example.org, or anything but them.

  What is different here:
  - A general name is one record with its kind, in one list, rather than nine lists.
  - A name is written out for people only in the form of RFC 2253. }
unit boringssl.pki.names;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.bytestring, boringssl.pki.der, boringssl.pki.errors;

type
  { the kinds of general names, in the order of their tags }
  TGeneralNameType = (OTHER_NAME, RFC822_NAME, DNS_NAME, X400_ADDRESS, DIRECTORY_NAME, EDI_PARTY_NAME,
    UNIFORM_RESOURCE_IDENTIFIER, IP_ADDRESS, REGISTERED_ID);
  TGeneralNameTypes = set of TGeneralNameType;

  TGeneralName = record
    Kind: TGeneralNameType;
    { what is in the element; for a directory name what is in its sequence }
    Value: TCBS;
    { for an address in a constraint: Value is the address without it }
    Mask: TCBS;
  end;
  TGeneralNames = record
    Names: array of TGeneralName;
    Present: TGeneralNameTypes;
  end;

  TNameConstraints = record
    Permitted, Excluded: TGeneralNames;
    { the kinds that are limited at all }
    Constrained: TGeneralNameTypes;
  end;

{ These take what is in the sequence of a distinguished name, without its head. }

{ The form in which two names are the same if their bytes are. The errors say why
  not if it cannot be made. }
function NormalizeName(Name: TCBS; out Normalized: RawByteString; var Errors: TCertErrors): Boolean;
function VerifyNameMatch(const A, B: TCBS): Boolean;
{ whether Name begins with all of Parent }
function VerifyNameInSubtree(const Name, Parent: TCBS): Boolean;
{ 'CN=example.org,O=Example', the last part first }
function ConvertToRFC2253(Name: TCBS; out S: RawByteString): Boolean;

{ a whole element with a list of general names }
function ParseGeneralNames(Tlv: TCBS; out Names: TGeneralNames; var Errors: TCertErrors): Boolean;

{ the extension; one that is critical limits kinds that are not looked at as well }
function ParseNameConstraints(Value: TCBS; IsCritical: Boolean; out Constraints: TNameConstraints;
  var Errors: TCertErrors): Boolean;
{ Whether a certificate with this name (what is in its sequence) and these others is
  within the limits. HasAltNames is False if it has no list of others at all. }
procedure IsPermittedCert(const Constraints: TNameConstraints; const Subject: TCBS; HasAltNames: Boolean;
  const AltNames: TGeneralNames; var Errors: TCertErrors);

{ whether they are the same but for capital letters, and whether S ends with Tail }
function IsEqualNoCase(const A, B: TCBS): Boolean;
function EndsWithNoCase(const S, Tail: TCBS): Boolean;

implementation

const
  kFailedConvertingAttributeValue = 'Failed converting AttributeValue to string';
  kFailedNormalizingString = 'Failed normalizing string';
  kFailedParsingGeneralName = 'Failed parsing GeneralName';

type
  TX509NameAttribute = record
    Kind, Value: TCBS;
    ValueTag: TCBS_ASN1_TAG;
  end;
  TRelativeDistinguishedName = array of TX509NameAttribute;

function LowerByte(B: Byte): Byte; inline;
begin
  if (B >= Ord('A')) and (B <= Ord('Z')) then
    Result := B + 32
  else
    Result := B;
end;

function IsEqualNoCase(const A, B: TCBS): Boolean;
var
  I: SizeInt;
begin
  if A.Len <> B.Len then Exit(False);
  for I := 0 to A.Len - 1 do
    if LowerByte(A.Data[I]) <> LowerByte(B.Data[I]) then Exit(False);
  Result := True;
end;

function EndsWithNoCase(const S, Tail: TCBS): Boolean;
var
  End_: TCBS;
begin
  if S.Len < Tail.Len then Exit(False);
  CBS_init(End_, S.Data + (S.Len - Tail.Len), Tail.Len);
  Result := IsEqualNoCase(End_, Tail);
end;

{ Reads the next set of a name: attributes, each with its kind and its value. }
function ReadRdn(var Name: TCBS; out Rdn: TRelativeDistinguishedName): Boolean;
var
  Contents, Pair: TCBS;
  N: SizeInt;
begin
  Rdn := nil;
  N := 0;
  if not CBS_get_asn1(Name, Contents, CBS_ASN1_SET) then Exit(False);
  while Contents.Len > 0 do
  begin
    SetLength(Rdn, N + 1);
    if not (CBS_get_asn1(Contents, Pair, CBS_ASN1_SEQUENCE) and CBS_get_asn1(Pair, Rdn[N].Kind, CBS_ASN1_OBJECT) and
      CBS_get_any_asn1(Pair, Rdn[N].Value, Rdn[N].ValueTag) and (Pair.Len = 0)) then
      Exit(False);
    Inc(N);
  end;
  Result := N > 0;
end;

{ Takes spaces from both ends, makes several in a row one, and all letters small. Kinds of
  strings that are limited to some letters are held to that. }
function NormalizeDirectoryString(Tag: TCBS_ASN1_TAG; var S: RawByteString): Boolean;
var
  R, W, N: SizeInt;
  C: AnsiChar;
begin
  N := System.Length(S);
  UniqueString(S);
  W := 0;
  R := 1;
  while (R <= N) and (S[R] = ' ') do Inc(R);
  while R <= N do
  begin
    C := S[R];
    Inc(R);
    if C = ' ' then
    begin
      { only the last one before something else is kept }
      if (R > N) or (S[R] = ' ') then Continue;
    end
    else if C in ['A'..'Z'] then
      C := AnsiChar(Ord(C) + 32)
    else
      case Tag of
        CBS_ASN1_PRINTABLESTRING:
          if not (C in ['a'..'z', ''''..':', '=', '?']) then Exit(False);
        CBS_ASN1_IA5STRING:
          if C > #$7F then Exit(False);
      end;
    Inc(W);
    S[W] := C;
  end;
  SetLength(S, W);
  Result := True;
end;

function NormalizeValue(const Attribute: TX509NameAttribute; out S: RawByteString; var Errors: TCertErrors): Boolean;
begin
  if not ParseDirectoryString(Attribute.ValueTag, Attribute.Value, False, S) then
  begin
    Errors.AddError(kFailedConvertingAttributeValue, CertErrorNumber('tag', Attribute.ValueTag));
    Exit(False);
  end;
  Result := NormalizeDirectoryString(Attribute.ValueTag, S);
  if not Result then Errors.AddError(kFailedNormalizingString, CertErrorNumber('tag', Attribute.ValueTag));
end;

function IsNormalizableDirectoryString(Tag: TCBS_ASN1_TAG): Boolean;
begin
  Result := (Tag = CBS_ASN1_PRINTABLESTRING) or (Tag = CBS_ASN1_UTF8STRING) or (Tag = CBS_ASN1_IA5STRING) or
    (Tag = CBS_ASN1_UNIVERSALSTRING) or (Tag = CBS_ASN1_BMPSTRING);
end;

function VerifyValueMatch(const A, B: TX509NameAttribute): Boolean;
var
  NormalA, NormalB: RawByteString;
  Unused: TCertErrors;
begin
  if IsNormalizableDirectoryString(A.ValueTag) and IsNormalizableDirectoryString(B.ValueTag) then
    Exit(NormalizeValue(A, NormalA, Unused) and NormalizeValue(B, NormalB, Unused) and (NormalA = NormalB));
  Result := (A.ValueTag = B.ValueTag) and CBS_equal(A.Value, B.Value);
end;

{ Whether two sets have the same attributes, in any order. }
function VerifyRdnMatch(const A: TRelativeDistinguishedName; B: TRelativeDistinguishedName): Boolean;
var
  I, J, Left: SizeInt;
begin
  Left := System.Length(B);
  if System.Length(A) <> Left then Exit(False);
  B := System.Copy(B, 0, Left);
  for I := 0 to High(A) do
  begin
    J := 0;
    while (J < Left) and not (CBS_equal(A[I].Kind, B[J].Kind) and VerifyValueMatch(A[I], B[J])) do Inc(J);
    if J = Left then Exit(False);
    { one that has been matched cannot match another }
    Dec(Left);
    B[J] := B[Left];
  end;
  Result := True;
end;

function VerifyNameMatchInternal(A, B: TCBS; Exact: Boolean): Boolean;
var
  CountA, CountB, Unused: TCBS;
  RdnA, RdnB: TRelativeDistinguishedName;
begin
  { Whether the numbers of the sets fit is found out first, as that is cheap, and
    comparing what is in them is not. }
  CountA := A;
  CountB := B;
  while (CountA.Len > 0) and (CountB.Len > 0) do
    if not CBS_get_asn1(CountA, Unused, CBS_ASN1_SET) or not CBS_get_asn1(CountB, Unused, CBS_ASN1_SET) then
      Exit(False);
  if (CountB.Len > 0) or Exact and (CountA.Len > 0) then Exit(False);
  while (A.Len > 0) and (B.Len > 0) do
    if not ReadRdn(A, RdnA) or not ReadRdn(B, RdnB) or not VerifyRdnMatch(RdnA, RdnB) then Exit(False);
  Result := True;
end;

function VerifyNameMatch(const A, B: TCBS): Boolean;
begin
  Result := VerifyNameMatchInternal(A, B, True);
end;

function VerifyNameInSubtree(const Name, Parent: TCBS): Boolean;
begin
  Result := VerifyNameMatchInternal(Name, Parent, False);
end;

{ an element of DER with the shortest head that says its length }
function Element(Tag: TCBS_ASN1_TAG; const Contents: RawByteString): RawByteString;
var
  Head: RawByteString;
  Len: SizeInt;
begin
  Len := System.Length(Contents);
  if Len < $80 then
    Head := AnsiChar(Len)
  else
  begin
    Head := '';
    while Len > 0 do
    begin
      Head := AnsiChar(Len and $FF) + Head;
      Len := Len shr 8;
    end;
    Head := AnsiChar($80 or System.Length(Head)) + Head;
  end;
  { the class and the bit for "has elements in it" are the three highest of the first
    byte; the numbers of the tags that come here are all small }
  Result := AnsiChar(Tag shr 24 and $E0 or Tag and $1F) + Head + Contents;
end;

function NormalizeName(Name: TCBS; out Normalized: RawByteString; var Errors: TCertErrors): Boolean;
var
  Rdn: TRelativeDistinguishedName;
  Items: array of RawByteString;
  I, J: SizeInt;
  Value, Whole: RawByteString;
begin
  Normalized := '';
  while Name.Len > 0 do
  begin
    if not ReadRdn(Name, Rdn) then Exit(False);
    SetLength(Items, System.Length(Rdn));
    for I := 0 to High(Rdn) do
    begin
      if IsNormalizableDirectoryString(Rdn[I].ValueTag) then
      begin
        if not NormalizeValue(Rdn[I], Value, Errors) then Exit(False);
        Value := Element(CBS_ASN1_UTF8STRING, Value);
      end
      else
      begin
        { a tag with a number over 30 needs more bytes, and no attribute has one }
        if Rdn[I].ValueTag and $1FFFFFFF > 30 then Exit(False);
        Value := Element(Rdn[I].ValueTag, CBS_string(Rdn[I].Value));
      end;
      Whole := Element(CBS_ASN1_SEQUENCE, Element(CBS_ASN1_OBJECT, CBS_string(Rdn[I].Kind)) + Value);
      { DER wants the elements of a set in the order of their bytes }
      J := I;
      while (J > 0) and (Items[J - 1] > Whole) do
      begin
        Items[J] := Items[J - 1];
        Dec(J);
      end;
      Items[J] := Whole;
    end;
    Whole := '';
    for I := 0 to High(Items) do Whole := Whole + Items[I];
    Normalized := Normalized + Element(CBS_ASN1_SET, Whole);
  end;
  Result := True;
end;

{ One attribute as 'O=Example': letters that mean something here get a backslash, and
  what is no printable letter is written with its digits. }
function AsRFC2253String(const Attribute: TX509NameAttribute; out S: RawByteString): Boolean;
var
  Name, Plain, Value: RawByteString;
  I: SizeInt;
  Nonprintable: Boolean;
  One: TCBS;
begin
  S := '';
  with Attribute do
    if CBS_mem_equal(Kind, kTypeCommonNameOid) then Name := 'CN'
    else if CBS_mem_equal(Kind, kTypeSurnameOid) then Name := 'SN'
    else if CBS_mem_equal(Kind, kTypeCountryNameOid) then Name := 'C'
    else if CBS_mem_equal(Kind, kTypeLocalityNameOid) then Name := 'L'
    else if CBS_mem_equal(Kind, kTypeStateOrProvinceNameOid) then Name := 'ST'
    else if CBS_mem_equal(Kind, kTypeOrganizationNameOid) then Name := 'O'
    else if CBS_mem_equal(Kind, kTypeOrganizationUnitNameOid) then Name := 'OU'
    else if CBS_mem_equal(Kind, kTypeGivenNameOid) then Name := 'givenName'
    else if CBS_mem_equal(Kind, kTypeEmailAddressOid) then Name := 'emailAddress'
    else
    begin
      { a kind without a short name gets its number, and its value in digits }
      Name := OidToString(Kind);
      if Name = '' then Exit(False);
      S := Name + '=#' + CertHexEncode(Value);
      Exit(True);
    end;
  if not ParseDirectoryString(Attribute.ValueTag, Attribute.Value, False, Plain) then Exit(False);
  Value := '';
  Nonprintable := False;
  for I := 1 to System.Length(Plain) do
    if (I = 1) and (Plain[I] in ['#', ' ']) or (I = System.Length(Plain)) and (Plain[I] = ' ') or
      (Plain[I] in [',', '+', '"', '\', '<', '>', ';']) then
      Value := Value + '\' + Plain[I]
    else if (Plain[I] < ' ') or (Plain[I] > '~') then
    begin
      Nonprintable := True;
      CBS_init(One, @Plain[I], 1);
      Value := Value + '\' + CertHexEncode(One);
    end
    else
      Value := Value + Plain[I];
  if Nonprintable and (Attribute.ValueTag = CBS_ASN1_T61STRING) then Value := '#' + CertHexEncode(Attribute.Value);
  S := Name + '=' + Value;
  Result := True;
end;

function ConvertToRFC2253(Name: TCBS; out S: RawByteString): Boolean;
var
  Rdn: TRelativeDistinguishedName;
  I: SizeInt;
  Part, One: RawByteString;
begin
  S := '';
  while Name.Len > 0 do
  begin
    if not ReadRdn(Name, Rdn) then Exit(False);
    Part := '';
    for I := 0 to High(Rdn) do
    begin
      if not AsRFC2253String(Rdn[I], One) then Exit(False);
      if Part <> '' then Part := Part + '+';
      Part := Part + One;
    end;
    if S <> '' then Part := Part + ',';
    S := Part + S;
  end;
  Result := True;
end;

{ Reads one general name and adds it. In constraints an address has its mask after it. }
function ParseGeneralName(Input: TCBS; WithNetmask: Boolean; var Names: TGeneralNames;
  var Errors: TCertErrors): Boolean;
const
  { these hold elements, and so has their tag the bit for that }
  Constructed = [OTHER_NAME, X400_ADDRESS, DIRECTORY_NAME, EDI_PARTY_NAME];
var
  Name: TGeneralName;
  Contents: TCBS;
  Tag, Number: TCBS_ASN1_TAG;
begin
  if not CBS_get_any_asn1(Input, Contents, Tag) then Exit(False);
  Number := Tag and $1FFFFFFF;
  if (Number > Ord(High(TGeneralNameType))) or
    (Tag <> (CBS_ASN1_CONTEXT_SPECIFIC or Number or
    LongWord(Ord(TGeneralNameType(Number) in Constructed)) * CBS_ASN1_CONSTRUCTED)) then
  begin
    Errors.AddError('Unknown GeneralName type', CertErrorNumber('tag', Tag));
    Exit(False);
  end;
  Name.Kind := TGeneralNameType(Number);
  Name.Value := Contents;
  CBS_init(Name.Mask, nil, 0);
  case Name.Kind of
    RFC822_NAME, DNS_NAME, UNIFORM_RESOURCE_IDENTIFIER:
      if not IsAscii(Contents) then
      begin
        case Name.Kind of
          RFC822_NAME: Errors.AddError('rfc822Name is not ASCII');
          DNS_NAME: Errors.AddError('dNSName is not ASCII');
        else
          Errors.AddError('uniformResourceIdentifier is not ASCII');
        end;
        Exit(False);
      end;
    DIRECTORY_NAME:
      if not CBS_get_asn1(Contents, Name.Value, CBS_ASN1_SEQUENCE) or (Contents.Len > 0) then Exit(False);
    IP_ADDRESS:
      begin
        if WithNetmask then
        begin
          CBS_init(Name.Mask, Contents.Data + Contents.Len div 2, Contents.Len div 2);
          Name.Value.Len := Contents.Len div 2;
        end;
        if (Name.Value.Len <> 4) and (Name.Value.Len <> 16) or
          WithNetmask and (Odd(Contents.Len) or not IsValidNetmask(Name.Mask)) then
        begin
          Errors.AddError('Failed parsing iPAddress');
          Exit(False);
        end;
      end;
  end;
  SetLength(Names.Names, System.Length(Names.Names) + 1);
  Names.Names[High(Names.Names)] := Name;
  Include(Names.Present, Name.Kind);
  Result := True;
end;

function ParseGeneralNames(Tlv: TCBS; out Names: TGeneralNames; var Errors: TCertErrors): Boolean;
var
  Contents, One: TCBS;
  Tag: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
begin
  Names.Names := nil;
  Names.Present := [];
  Result := False;
  if not CBS_get_asn1(Tlv, Contents, CBS_ASN1_SEQUENCE) then
    Errors.AddError('Failed reading GeneralNames SEQUENCE')
  else if Tlv.Len > 0 then
    Errors.AddError('GeneralNames contains trailing data after the sequence')
  else if Contents.Len = 0 then
    Errors.AddError('GeneralNames is a sequence of 0 elements')
  else
  begin
    while Contents.Len > 0 do
    begin
      if not CBS_get_any_asn1_element(Contents, One, Tag, HeaderLen) then
      begin
        Errors.AddError('Failed reading GeneralName TLV');
        Exit;
      end;
      if not ParseGeneralName(One, False, Names, Errors) then
      begin
        Errors.AddError(kFailedParsingGeneralName);
        Exit;
      end;
    end;
    Result := True;
  end;
end;

{ the list of what is permitted, or of what is excluded }
function ParseGeneralSubtrees(Value: TCBS; var Names: TGeneralNames; var Errors: TCertErrors): Boolean;
var
  Subtree, One: TCBS;
  Tag: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
begin
  if Value.Len = 0 then Exit(False);
  while Value.Len > 0 do
  begin
    if not CBS_get_asn1(Value, Subtree, CBS_ASN1_SEQUENCE) or
      not CBS_get_any_asn1_element(Subtree, One, Tag, HeaderLen) then
      Exit(False);
    if not ParseGeneralName(One, True, Names, Errors) then
    begin
      Errors.AddError(kFailedParsingGeneralName);
      Exit(False);
    end;
    { a least and a greatest distance could follow, which RFC 5280 forbids }
    if Subtree.Len > 0 then Exit(False);
  end;
  Result := True;
end;

function ParseNameConstraints(Value: TCBS; IsCritical: Boolean; out Constraints: TNameConstraints;
  var Errors: TCertErrors): Boolean;
const
  kSupportedNameTypes = [RFC822_NAME, DNS_NAME, DIRECTORY_NAME, IP_ADDRESS];
var
  Contents, List: TCBS;
  HasPermitted, HasExcluded: Boolean;
begin
  Constraints.Permitted.Names := nil;
  Constraints.Permitted.Present := [];
  Constraints.Excluded := Constraints.Permitted;
  Constraints.Constrained := [];
  if not CBS_get_asn1(Value, Contents, CBS_ASN1_SEQUENCE) or (Value.Len > 0) then Exit(False);
  if not CBS_get_optional_asn1(Contents, List, HasPermitted, CBS_ASN1_CONTEXT_SPECIFIC or CBS_ASN1_CONSTRUCTED or 0) or
    HasPermitted and not ParseGeneralSubtrees(List, Constraints.Permitted, Errors) then
    Exit(False);
  if not CBS_get_optional_asn1(Contents, List, HasExcluded, CBS_ASN1_CONTEXT_SPECIFIC or CBS_ASN1_CONSTRUCTED or 1) or
    HasExcluded and not ParseGeneralSubtrees(List, Constraints.Excluded, Errors) then
    Exit(False);
  Constraints.Constrained := Constraints.Permitted.Present + Constraints.Excluded.Present;
  if not IsCritical then Constraints.Constrained := Constraints.Constrained * kSupportedNameTypes;
  Result := (HasPermitted or HasExcluded) and (Contents.Len = 0);
end;

{ Whether the name of a server is in the part of the tree. A name with an asterisk stands
  for many; Partial asks whether any of them is, and otherwise all of them must be. }
function DNSNameMatches(Name, Constraint: TCBS; Partial: Boolean): Boolean;
var
  Dot: SizeInt;
  Domain, Wild: TCBS;
begin
  { an empty one is the root of the tree }
  if Constraint.Len = 0 then Exit(True);
  { a dot at the end says nothing new }
  if (Name.Len > 0) and (Name.Data[Name.Len - 1] = Ord('.')) then Dec(Name.Len);
  if Constraint.Data[Constraint.Len - 1] = Ord('.') then Dec(Constraint.Len);
  if Partial and (Name.Len > 2) and (Name.Data[0] = Ord('*')) and (Name.Data[1] = Ord('.')) then
  begin
    Dot := 0;
    while (Dot < Constraint.Len) and (Constraint.Data[Dot] <> Ord('.')) do Inc(Dot);
    if Dot < Constraint.Len then
    begin
      CBS_init(Domain, Constraint.Data + Dot + 1, Constraint.Len - Dot - 1);
      CBS_init(Wild, Name.Data + 2, Name.Len - 2);
      if IsEqualNoCase(Wild, Domain) then Exit(True);
    end;
  end;
  if not EndsWithNoCase(Name, Constraint) then Exit(False);
  if Name.Len = Constraint.Len then Exit(True);
  if (Constraint.Len > 0) and (Constraint.Data[0] = Ord('.')) then CBS_skip(Constraint, 1);
  { the match must begin at a dot: badexample.org is not in example.org }
  Result := (Name.Len > Constraint.Len) and (Name.Data[Name.Len - Constraint.Len - 1] = Ord('.'));
end;

{ Cuts an address of mail at its @. How many parts there are: 1, 2, or 3 for more. }
function SplitAtSign(const S: TCBS; out Local, Domain: TCBS): LongInt;
var
  I, At: SizeInt;
begin
  At := -1;
  Result := 1;
  for I := 0 to S.Len - 1 do
    if S.Data[I] = Ord('@') then
    begin
      Inc(Result);
      if At < 0 then At := I;
    end;
  if Result > 3 then Result := 3;
  if At < 0 then
  begin
    CBS_init(Local, nil, 0);
    Domain := S;
  end
  else
  begin
    CBS_init(Local, S.Data, At);
    CBS_init(Domain, S.Data + At + 1, S.Len - At - 1);
  end;
end;

{ Only letters that need no quotes. Rules for those that do are full of traps. }
function IsAllowedRfc822LocalPart(const S: TCBS): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to S.Len - 1 do
    { also the braces, #123 and #125, and the bar between them }
    if not (AnsiChar(S.Data[I]) in ['0'..'9', 'a'..'z', 'A'..'Z', '!', '#', '$', '%', '&', '''', '*', '+', '-', '/',
      '=', '?', '^', '_', '`', #123..#125, '~', '.']) then
      Exit(False);
  Result := S.Len > 0;
end;

function IsAllowedRfc822Domain(const S: TCBS): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to S.Len - 1 do
    if not (AnsiChar(S.Data[I]) in ['0'..'9', 'a'..'z', 'A'..'Z', '-', '.']) then Exit(False);
  Result := S.Len > 0;
end;

{ Whether an address of mail is what a constraint means: one address, one host, or all
  hosts under a name if that begins with a dot. A constraint that makes no sense permits
  nothing, and excludes everything. }
function Rfc822NameMatches(const Local, Domain, Constraint: TCBS; Excluded, NoCase: Boolean): Boolean;
var
  ConstraintLocal, ConstraintDomain: TCBS;
  Parts: LongInt;
begin
  Parts := SplitAtSign(Constraint, ConstraintLocal, ConstraintDomain);
  if (Parts > 2) or (Parts = 2) and not IsAllowedRfc822LocalPart(ConstraintLocal) or
    not IsAllowedRfc822Domain(ConstraintDomain) then
    Exit(Excluded);
  if Parts = 2 then
  begin
    if NoCase then
      Result := IsEqualNoCase(Local, ConstraintLocal)
    else
      Result := CBS_equal(Local, ConstraintLocal);
    Exit(Result and IsEqualNoCase(Domain, ConstraintDomain));
  end;
  if ConstraintDomain.Data[0] = Ord('.') then Exit(EndsWithNoCase(Domain, ConstraintDomain));
  Result := IsEqualNoCase(Domain, ConstraintDomain);
end;

{ Whether one name is within the limits: nothing that is excluded fits it, and if its kind
  has anything permitted, one of those does. NoCase is for addresses out of the subject. }
function IsPermittedName(const Constraints: TNameConstraints; Kind: TGeneralNameType; const Value: TCBS;
  NoCase: Boolean): Boolean;
var
  Local, Domain: TCBS;

  function Matches(const One: TGeneralName; Excluded: Boolean): Boolean;
  begin
    case Kind of
      RFC822_NAME: Result := Rfc822NameMatches(Local, Domain, One.Value, Excluded, Excluded and NoCase);
      DNS_NAME: Result := DNSNameMatches(Value, One.Value, Excluded);
      DIRECTORY_NAME: Result := VerifyNameInSubtree(Value, One.Value);
    else
      Result := IPAddressMatchesWithNetmask(Value, One.Value, One.Mask);
    end;
  end;

var
  I: SizeInt;
begin
  if Kind = RFC822_NAME then
    if (SplitAtSign(Value, Local, Domain) <> 2) or not IsAllowedRfc822LocalPart(Local) or
      not IsAllowedRfc822Domain(Domain) then
      Exit(False);
  for I := 0 to High(Constraints.Excluded.Names) do
    if (Constraints.Excluded.Names[I].Kind = Kind) and Matches(Constraints.Excluded.Names[I], True) then Exit(False);
  if not (Kind in Constraints.Permitted.Present) then Exit(True);
  for I := 0 to High(Constraints.Permitted.Names) do
    if (Constraints.Permitted.Names[I].Kind = Kind) and Matches(Constraints.Permitted.Names[I], False) then
      Exit(True);
  Result := False;
end;

procedure IsPermittedCert(const Constraints: TNameConstraints; const Subject: TCBS; HasAltNames: Boolean;
  const AltNames: TGeneralNames; var Errors: TCertErrors);
const
  kSupportedNameTypes = [RFC822_NAME, DNS_NAME, DIRECTORY_NAME, IP_ADDRESS];
  { a certificate made to waste time could have very many of both }
  kMaxChecks = 1 shl 20;

  function Count(const Names: TGeneralNames; Kinds: TGeneralNameTypes): Int64;
  var
    I: SizeInt;
  begin
    Result := 0;
    for I := 0 to High(Names.Names) do
      if Names.Names[I].Kind in Kinds then Inc(Result);
  end;

var
  Names, Limits: Int64;
  I: SizeInt;
  Rest: TCBS;
  Rdn: TRelativeDistinguishedName;
  Kind: TGeneralNameType;
  Email: RawByteString;
begin
  if HasAltNames then
  begin
    Names := Count(AltNames, kSupportedNameTypes);
    Limits := Count(Constraints.Permitted, kSupportedNameTypes) + Count(Constraints.Excluded, kSupportedNameTypes);
  end
  else
  begin
    { the length of the name bounds the number of its parts }
    Names := Subject.Len;
    Limits := Count(Constraints.Permitted, [DIRECTORY_NAME]) + Count(Constraints.Excluded, [DIRECTORY_NAME]);
  end;
  if Names * Limits > kMaxChecks then
  begin
    Errors.AddError(kTooManyNameConstraintChecks);
    Exit;
  end;

  if HasAltNames then
  begin
    { a kind that is limited, but whose limits are not understood }
    if Constraints.Constrained * AltNames.Present - kSupportedNameTypes <> [] then
    begin
      Errors.AddError(kNotPermittedByNameConstraints);
      Exit;
    end;
    for Kind in kSupportedNameTypes do
    begin
      if (Kind = RFC822_NAME) and not (RFC822_NAME in Constraints.Constrained) then Continue;
      for I := 0 to High(AltNames.Names) do
        if (AltNames.Names[I].Kind = Kind) and not IsPermittedName(Constraints, Kind, AltNames.Names[I].Value, False)
        then
        begin
          Errors.AddError(kNotPermittedByNameConstraints);
          Exit;
        end;
    end;
  end
  else if RFC822_NAME in Constraints.Constrained then
  begin
    { old certificates have the address in the name itself }
    Rest := Subject;
    while Rest.Len > 0 do
    begin
      if not ReadRdn(Rest, Rdn) then
      begin
        Errors.AddError(kNotPermittedByNameConstraints);
        Exit;
      end;
      for I := 0 to High(Rdn) do
        if CBS_mem_equal(Rdn[I].Kind, kTypeEmailAddressOid) then
          if not ParseDirectoryString(Rdn[I].ValueTag, Rdn[I].Value, True, Email) or
            not IsPermittedName(Constraints, RFC822_NAME, CBS_of(Email), True) then
          begin
            Errors.AddError(kNotPermittedByNameConstraints);
            Exit;
          end;
    end;
  end;

  { without a name of its own the certificate has only the others }
  if HasAltNames and (Subject.Len = 0) then Exit;
  if not IsPermittedName(Constraints, DIRECTORY_NAME, Subject, False) then
    Errors.AddError(kNotPermittedByNameConstraints);
end;

end.
