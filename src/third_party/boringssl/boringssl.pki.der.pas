{ boringssl.pki.der - the simple values in certificates: times, numbers, strings of
  bits and of letters, addresses, and the names of things. After pki/parse_values.cc
  and ip_util.cc, and the names in parse_certificate.h, certificate_policies.h and
  extended_key_usage.h of BoringSSL at the commit in versions.sh. Copyright 2015-2024
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache
  License 2.0, see licences/apache-2.0.txt.

  Certificates are written in DER, whose elements boringssl.bytestring takes apart.
  This unit reads what is in the smallest ones. Kinds of things have an "object
  identifier", a path of numbers in one tree that all the world shares; here they are
  the bytes that DER has for them.

  What is different here:
  - A time is one number with the digits of year, month, day, hour, minute and
    second, 20261231235959, so that times can be compared as they are.
  - What parses der::Input there works on the TCBS here. }
unit boringssl.pki.der;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.bytestring;

type
  { YYYYMMDDHHMMSS in Greenwich's time }
  TGeneralizedTime = Int64;

  TBitString = record
    Bytes: TCBS;
    { how many of the lowest bits of the last byte do not count }
    UnusedBits: Byte;
  end;

const
  { extensions of a certificate }
  kSubjectKeyIdentifierOid = RawByteString(#$55#$1D#$0E);
  kKeyUsageOid = RawByteString(#$55#$1D#$0F);
  kSubjectAltNameOid = RawByteString(#$55#$1D#$11);
  kBasicConstraintsOid = RawByteString(#$55#$1D#$13);
  kNameConstraintsOid = RawByteString(#$55#$1D#$1E);
  kCertificatePoliciesOid = RawByteString(#$55#$1D#$20);
  kPolicyMappingsOid = RawByteString(#$55#$1D#$21);
  kAuthorityKeyIdentifierOid = RawByteString(#$55#$1D#$23);
  kPolicyConstraintsOid = RawByteString(#$55#$1D#$24);
  kExtKeyUsageOid = RawByteString(#$55#$1D#$25);
  kInhibitAnyPolicyOid = RawByteString(#$55#$1D#$36);
  kAuthorityInfoAccessOid = RawByteString(#$2B#$06#$01#$05#$05#$07#$01#$01);
  kAdCaIssuersOid = RawByteString(#$2B#$06#$01#$05#$05#$07#$30#$02);
  kAdOcspOid = RawByteString(#$2B#$06#$01#$05#$05#$07#$30#$01);
  kMSApplicationPoliciesOid = RawByteString(#$2B#$06#$01#$04#$01#$82#$37#$15#$0A);
  { policies }
  kAnyPolicyOid = RawByteString(#$55#$1D#$20#$00);
  kCpsPointerId = RawByteString(#$2B#$06#$01#$05#$05#$07#$02#$01);
  kUserNoticeId = RawByteString(#$2B#$06#$01#$05#$05#$07#$02#$02);
  { what a key may be used for }
  kAnyEKU = RawByteString(#$55#$1D#$25#$00);
  kServerAuth = RawByteString(#$2B#$06#$01#$05#$05#$07#$03#$01);
  kClientAuth = RawByteString(#$2B#$06#$01#$05#$05#$07#$03#$02);
  kCodeSigning = RawByteString(#$2B#$06#$01#$05#$05#$07#$03#$03);
  kTimeStamping = RawByteString(#$2B#$06#$01#$05#$05#$07#$03#$08);
  kOCSPSigning = RawByteString(#$2B#$06#$01#$05#$05#$07#$03#$09);
  { parts of a name }
  kTypeCommonNameOid = RawByteString(#$55#$04#$03);
  kTypeSurnameOid = RawByteString(#$55#$04#$04);
  kTypeCountryNameOid = RawByteString(#$55#$04#$06);
  kTypeLocalityNameOid = RawByteString(#$55#$04#$07);
  kTypeStateOrProvinceNameOid = RawByteString(#$55#$04#$08);
  kTypeOrganizationNameOid = RawByteString(#$55#$04#$0A);
  kTypeOrganizationUnitNameOid = RawByteString(#$55#$04#$0B);
  kTypeGivenNameOid = RawByteString(#$55#$04#$2A);
  kTypeEmailAddressOid = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$09#$01);

{ These take the contents of an element, without its head. }
function ParseBool(const Cbs: TCBS; out Value: Boolean): Boolean;
{ a number that is not negative and fits }
function ParseUint64(const Cbs: TCBS; out Value: QWord): Boolean;
function ParseUint8(const Cbs: TCBS; out Value: Byte): Boolean;
function ParseBitString(Cbs: TCBS; out Value: TBitString): Boolean;
{ whether the bit is there and set; bit 0 is the highest of the first byte }
function AssertsBit(const Bits: TBitString; Index: LongInt): Boolean;
{ with two digits of the year, or with four }
function ParseUTCTime(const Cbs: TCBS; out Value: TGeneralizedTime): Boolean;
function ParseGeneralizedTime(const Cbs: TCBS; out Value: TGeneralizedTime): Boolean;
{ from the seconds since the beginning of 1970 }
function TimeFromPosix(Seconds: Int64): TGeneralizedTime;
{ and back }
function TimeToPosix(Time: TGeneralizedTime): Int64;

{ An element that holds letters, with its tag, as UTF-8. Strict refuses letters that
  the kind of string may not have; without it only the size of the letters counts. }
function ParseDirectoryString(Tag: TCBS_ASN1_TAG; const Cbs: TCBS; Strict: Boolean; out S: RawByteString): Boolean;
function IsAscii(const Cbs: TCBS): Boolean;
{ '2.5.4.3', or '' if the bytes are none }
function OidToString(Oid: TCBS): RawByteString;

{ a mask of 4 or 16 bytes that has ones and then only zeros }
function IsValidNetmask(const Mask: TCBS): Boolean;
function IPAddressMatchesWithNetmask(const Addr1, Addr2, Mask: TCBS): Boolean;

implementation

function ParseBool(const Cbs: TCBS; out Value: Boolean): Boolean;
begin
  Value := (Cbs.Len = 1) and (Cbs.Data[0] = $FF);
  Result := (Cbs.Len = 1) and ((Cbs.Data[0] = 0) or (Cbs.Data[0] = $FF));
end;

function ParseUint64(const Cbs: TCBS; out Value: QWord): Boolean;
var
  Negative: Boolean;
  I: SizeInt;
begin
  Value := 0;
  if not CBS_is_valid_asn1_integer(Cbs, Negative) or Negative then Exit(False);
  { nine bytes fit if the first is only there to keep the number positive }
  if (Cbs.Len > 9) or ((Cbs.Len = 9) and (Cbs.Data[0] <> 0)) then Exit(False);
  for I := 0 to Cbs.Len - 1 do Value := Value shl 8 or Cbs.Data[I];
  Result := True;
end;

function ParseUint8(const Cbs: TCBS; out Value: Byte): Boolean;
var
  V: QWord;
begin
  Result := ParseUint64(Cbs, V) and (V <= $FF);
  Value := Byte(V);
end;

function ParseBitString(Cbs: TCBS; out Value: TBitString): Boolean;
begin
  CBS_init(Value.Bytes, nil, 0);
  if not CBS_get_u8(Cbs, Value.UnusedBits) or (Value.UnusedBits > 7) then Exit(False);
  { the bits that do not count must be there, and be zeros }
  if Value.UnusedBits > 0 then
    if (Cbs.Len = 0) or (Cbs.Data[Cbs.Len - 1] and (1 shl Value.UnusedBits - 1) <> 0) then Exit(False);
  Value.Bytes := Cbs;
  Result := True;
end;

function AssertsBit(const Bits: TBitString; Index: LongInt): Boolean;
begin
  Result := (Index shr 3 < Bits.Bytes.Len) and (Bits.Bytes.Data[Index shr 3] and ($80 shr (Index and 7)) <> 0);
end;

const
  kDaysOfMonth: array[1..12] of Byte = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);

function IsLeapYear(Year: LongInt): Boolean;
begin
  Result := (Year mod 4 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0));
end;

{ the digits of a time, and a Z; YearDigits is 2 or 4 }
function ParseTime(const Cbs: TCBS; YearDigits: LongInt; out Value: TGeneralizedTime): Boolean;
var
  I, P: LongInt;
  Year, Month, Day: LongInt;
  Rest: array[0..2] of LongInt;

  function Number(Digits: LongInt): LongInt;
  begin
    Result := 0;
    while Digits > 0 do
    begin
      Result := Result * 10 + Cbs.Data[P] - Ord('0');
      Inc(P);
      Dec(Digits);
    end;
  end;

begin
  Value := 0;
  if (Cbs.Len <> YearDigits + 11) or (Cbs.Data[Cbs.Len - 1] <> Ord('Z')) then Exit(False);
  for I := 0 to Cbs.Len - 2 do
    if not (AnsiChar(Cbs.Data[I]) in ['0'..'9']) then Exit(False);
  P := 0;
  Year := Number(YearDigits);
  Month := Number(2);
  Day := Number(2);
  for I := 0 to 2 do Rest[I] := Number(2);
  { two digits mean the years from 1950 to 2049 }
  if YearDigits = 2 then
    if Year < 50 then
      Inc(Year, 2000)
    else
      Inc(Year, 1900);
  if (Month < 1) or (Month > 12) or (Day < 1) then Exit(False);
  if Day > kDaysOfMonth[Month] + Ord((Month = 2) and IsLeapYear(Year)) then Exit(False);
  { a second 60 is there when one is put in to keep up with the earth }
  if (Rest[0] > 23) or (Rest[1] > 59) or (Rest[2] > 60) then Exit(False);
  Value := ((Year * 100 + Month) * 100 + Day) * Int64(1000000) + (Rest[0] * 100 + Rest[1]) * 100 + Rest[2];
  Result := True;
end;

function ParseUTCTime(const Cbs: TCBS; out Value: TGeneralizedTime): Boolean;
begin
  Result := ParseTime(Cbs, 2, Value);
end;

function ParseGeneralizedTime(const Cbs: TCBS; out Value: TGeneralizedTime): Boolean;
begin
  Result := ParseTime(Cbs, 4, Value);
end;

function TimeFromPosix(Seconds: Int64): TGeneralizedTime;
var
  Days, Rest: Int64;
  Era, DayOfEra, YearOfEra, DayOfYear, Month, Day, Year: LongInt;
begin
  Days := Seconds div 86400;
  Rest := Seconds - Days * 86400;
  if Rest < 0 then
  begin
    Inc(Rest, 86400);
    Dec(Days);
  end;
  { Years are counted from March, so that the day of the leap year is the last one, and
    in eras of 400 years, which all have the same number of days. }
  Inc(Days, 719468);
  Era := Days div 146097;
  DayOfEra := Days - Int64(Era) * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  Month := (5 * DayOfYear + 2) div 153;
  Day := DayOfYear - (153 * Month + 2) div 5 + 1;
  Year := YearOfEra + Era * 400;
  if Month < 10 then
    Inc(Month, 3)
  else
  begin
    Dec(Month, 9);
    Inc(Year);
  end;
  Result := ((Year * 100 + Month) * 100 + Day) * Int64(1000000) +
    (Rest div 3600 * 100 + Rest div 60 mod 60) * 100 + Rest mod 60;
end;

function TimeToPosix(Time: TGeneralizedTime): Int64;
var
  Clock: LongInt;
  Era, Year, Month, Day, DayOfYear, DayOfEra: Int64;
begin
  Clock := Time mod 1000000;
  Time := Time div 1000000;
  Day := Time mod 100;
  Month := Time div 100 mod 100;
  Year := Time div 10000;
  { January and February belong to the year before }
  if Month > 2 then Dec(Month, 3)
  else
  begin
    Inc(Month, 9);
    Dec(Year);
  end;
  Era := Year div 400;
  Dec(Year, Era * 400);
  DayOfYear := (153 * Month + 2) div 5 + Day - 1;
  DayOfEra := Year * 365 + Year div 4 - Year div 100 + DayOfYear;
  Result := (Era * 146097 + DayOfEra - 719468) * 86400 + Clock div 10000 * 3600 + Clock div 100 mod 100 * 60 +
    Clock mod 100;
end;

function IsAscii(const Cbs: TCBS): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to Cbs.Len - 1 do
    if Cbs.Data[I] > 127 then Exit(False);
  Result := True;
end;

{ letters of two or four bytes as UTF-8 }
function ParseWideString(Cbs: TCBS; Size: LongInt; out S: RawByteString): Boolean;
var
  C: LongWord;
  W: Word;
begin
  S := '';
  if Cbs.Len mod Size <> 0 then Exit(False);
  while Cbs.Len > 0 do
  begin
    if Size = 2 then
    begin
      CBS_get_u16(Cbs, W);
      C := W;
    end
    else
      CBS_get_u32(Cbs, C);
    { no halves of pairs, and nothing that is not a letter for good }
    if (C > $10FFFF) or (C and $FFFFF800 = $D800) or (C and $FFFE = $FFFE) or (C >= $FDD0) and (C <= $FDEF) then
      Exit(False);
    if C < $80 then
      S := S + AnsiChar(C)
    else if C < $800 then
      S := S + AnsiChar($C0 or C shr 6) + AnsiChar($80 or C and $3F)
    else if C < $10000 then
      S := S + AnsiChar($E0 or C shr 12) + AnsiChar($80 or C shr 6 and $3F) + AnsiChar($80 or C and $3F)
    else
      S := S + AnsiChar($F0 or C shr 18) + AnsiChar($80 or C shr 12 and $3F) + AnsiChar($80 or C shr 6 and $3F) +
        AnsiChar($80 or C and $3F);
  end;
  Result := True;
end;

function ParseDirectoryString(Tag: TCBS_ASN1_TAG; const Cbs: TCBS; Strict: Boolean; out S: RawByteString): Boolean;
var
  I: SizeInt;
  Latin1: RawByteString;
begin
  S := '';
  case Tag of
    CBS_ASN1_UNIVERSALSTRING: Exit(ParseWideString(Cbs, 4, S));
    CBS_ASN1_BMPSTRING: Exit(ParseWideString(Cbs, 2, S));
    CBS_ASN1_UTF8STRING, CBS_ASN1_IA5STRING, CBS_ASN1_PRINTABLESTRING, CBS_ASN1_T61STRING: ;
  else
    Exit(False);
  end;
  if Strict then
    for I := 0 to Cbs.Len - 1 do
      case Tag of
        CBS_ASN1_IA5STRING:
          if Cbs.Data[I] > 127 then Exit(False);
        CBS_ASN1_PRINTABLESTRING:
          if not (AnsiChar(Cbs.Data[I]) in ['a'..'z', 'A'..'Z', ' ', ''''..':', '=', '?']) then Exit(False);
      end;
  S := CBS_string(Cbs);
  if Strict and (Tag = CBS_ASN1_T61STRING) then
  begin
    { nobody writes what this kind is made for; what is found is Latin-1 }
    Latin1 := S;
    S := '';
    for I := 1 to System.Length(Latin1) do
      if Latin1[I] < #$80 then
        S := S + Latin1[I]
      else
        S := S + AnsiChar($C0 or Ord(Latin1[I]) shr 6) + AnsiChar($80 or Ord(Latin1[I]) and $3F);
  end;
  Result := True;
end;

function OidToString(Oid: TCBS): RawByteString;
var
  V: QWord;
  B: Byte;
  S: ShortString;
  First: Boolean;
begin
  Result := '';
  if (Oid.Len = 0) or (Oid.Data[Oid.Len - 1] and $80 <> 0) then Exit;
  First := True;
  while Oid.Len > 0 do
  begin
    { seven bits to the byte, the highest first; no byte may be there for nothing }
    if Oid.Data[0] = $80 then Exit('');
    V := 0;
    repeat
      CBS_get_u8(Oid, B);
      if V shr 57 <> 0 then Exit('');
      V := V shl 7 or (B and $7F);
    until B and $80 = 0;
    { the first number has two in it }
    if First then
    begin
      if V >= 80 then
      begin
        Result := '2';
        Dec(V, 80);
      end
      else
      begin
        Result := AnsiChar(Ord('0') + V div 40);
        V := V mod 40;
      end;
      First := False;
    end;
    System.Str(V, S);
    Result := Result + '.' + S;
  end;
end;

function IsValidNetmask(const Mask: TCBS): Boolean;
var
  I: SizeInt;
  Inverse: Byte;
begin
  if (Mask.Len <> 4) and (Mask.Len <> 16) then Exit(False);
  I := 0;
  while (I < Mask.Len) and (Mask.Data[I] = $FF) do Inc(I);
  if I = Mask.Len then Exit(True);
  { ones and then zeros, turned round, is one less than a power of two }
  Inverse := not Mask.Data[I];
  if Inverse and Byte(Inverse + 1) <> 0 then Exit(False);
  for I := I + 1 to Mask.Len - 1 do
    if Mask.Data[I] <> 0 then Exit(False);
  Result := True;
end;

function IPAddressMatchesWithNetmask(const Addr1, Addr2, Mask: TCBS): Boolean;
var
  I: SizeInt;
begin
  if (Addr1.Len <> Addr2.Len) or (Addr1.Len <> Mask.Len) then Exit(False);
  for I := 0 to Addr1.Len - 1 do
    if Addr1.Data[I] and Mask.Data[I] <> Addr2.Data[I] and Mask.Data[I] then Exit(False);
  Result := True;
end;

end.
