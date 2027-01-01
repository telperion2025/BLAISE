{ boringssl.evp - public keys of any kind, and signatures made with them. After
  crypto/evp/evp_asn1.cc, p_rsa_asn1.cc, p_ec_asn1.cc, p_rsa.cc.inc and pki/
  signature_algorithm.cc, verify_signed_data.cc of BoringSSL at the commit in
  versions.sh. Copyright 1995-2016 The OpenSSL Project Authors, Copyright 2015-2024
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache
  License 2.0, see licences/apache-2.0.txt.

  A certificate holds a public key as a "SubjectPublicKeyInfo": the name of the
  algorithm with its parameters, and the bits of the key. A signature comes with an
  "AlgorithmIdentifier" that says which hash and which form it uses. Both are read
  here, so that the certificates and TLS need not know of RSA and curves.

  What is different here:
  - The kinds of keys are RSA and the curves P-256, P-384 and P-521. The curves of
    Edwards and ML-DSA are not used by any certificate that browsers trust, and
    are refused as something unknown.
  - Certificates out of Merkle trees, an experiment, are left out. }
unit boringssl.evp;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.digest, boringssl.bytestring, boringssl.rsa, boringssl.ec;

type
  TEVP_PKEY_Kind = (EVP_PKEY_NONE, EVP_PKEY_RSA, EVP_PKEY_EC);
  TEVP_PKEY = record
    Kind: TEVP_PKEY_Kind;
    Rsa: TRSA_PublicKey;
    Ec: TEC_PublicKey;
  end;

  TSignatureAlgorithm = (kUnknown, kRsaPkcs1Sha1, kRsaPkcs1Sha256, kRsaPkcs1Sha384, kRsaPkcs1Sha512, kEcdsaSha1,
    kEcdsaSha256, kEcdsaSha384, kEcdsaSha512, kRsaPssSha256, kRsaPssSha384, kRsaPssSha512);

{ from a whole SubjectPublicKeyInfo }
function EVP_PKEY_from_subject_public_key_info(out Key: TEVP_PKEY; Spki: TCBS): Boolean;
{ how large the key is: the bits of n, or of the order of the curve }
function EVP_PKEY_bits(const Key: TEVP_PKEY): LongInt;

{ reads a whole AlgorithmIdentifier: its name, and whatever comes with it }
function ParseAlgorithmIdentifier(Input: TCBS; out Algorithm, Parameters: TCBS): Boolean;
{ kUnknown if it is none of those that are supported }
function ParseSignatureAlgorithm(const AlgorithmIdentifier: TCBS): TSignatureAlgorithm;

{ Whether Signature is one of SignedData made with the private half of Key }
function VerifySignedData(Algorithm: TSignatureAlgorithm; const SignedData: TCBS; const Signature: TCBS;
  const Key: TEVP_PKEY): Boolean;

implementation

const
  kOidRsaEncryption = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$01);
  kOidEcPublicKey = RawByteString(#$2A#$86#$48#$CE#$3D#$02#$01);
  kOidP256 = RawByteString(#$2A#$86#$48#$CE#$3D#$03#$01#$07);
  kOidP384 = RawByteString(#$2B#$81#$04#$00#$22);
  kOidP521 = RawByteString(#$2B#$81#$04#$00#$23);

  kOidSha1WithRsaEncryption = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$05);
  { the same under an older name, still found in certificates }
  kOidSha1WithRsaSignature = RawByteString(#$2B#$0E#$03#$02#$1D);
  kOidSha256WithRsaEncryption = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$0B);
  kOidSha384WithRsaEncryption = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$0C);
  kOidSha512WithRsaEncryption = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$0D);
  kOidEcdsaWithSha1 = RawByteString(#$2A#$86#$48#$CE#$3D#$04#$01);
  kOidEcdsaWithSha256 = RawByteString(#$2A#$86#$48#$CE#$3D#$04#$03#$02);
  kOidEcdsaWithSha384 = RawByteString(#$2A#$86#$48#$CE#$3D#$04#$03#$03);
  kOidEcdsaWithSha512 = RawByteString(#$2A#$86#$48#$CE#$3D#$04#$03#$04);
  kOidRsaSsaPss = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$0A);
  kOidMgf1 = RawByteString(#$2A#$86#$48#$86#$F7#$0D#$01#$01#$08);
  kOidSha1 = RawByteString(#$2B#$0E#$03#$02#$1A);
  kOidSha256 = RawByteString(#$60#$86#$48#$01#$65#$03#$04#$02#$01);
  kOidSha384 = RawByteString(#$60#$86#$48#$01#$65#$03#$04#$02#$02);
  kOidSha512 = RawByteString(#$60#$86#$48#$01#$65#$03#$04#$02#$03);

{ an element of type NULL with nothing after it, which RSA's names have for historical
  reasons }
function IsNull(Input: TCBS): Boolean;
var
  Contents: TCBS;
begin
  Result := CBS_get_asn1(Input, Contents, CBS_ASN1_NULL) and (Contents.Len = 0) and (Input.Len = 0);
end;

function EVP_PKEY_from_subject_public_key_info(out Key: TEVP_PKEY; Spki: TCBS): Boolean;
var
  Contents, Algorithm, Oid, Bits, Name: TCBS;
  Unused: Byte;
  Curve: TEC_Curve;
begin
  Key.Kind := EVP_PKEY_NONE;
  if not (CBS_get_asn1(Spki, Contents, CBS_ASN1_SEQUENCE) and (Spki.Len = 0) and
    CBS_get_asn1(Contents, Algorithm, CBS_ASN1_SEQUENCE) and CBS_get_asn1(Contents, Bits, CBS_ASN1_BITSTRING) and
    (Contents.Len = 0) and CBS_get_u8(Bits, Unused) and (Unused = 0) and
    CBS_get_asn1(Algorithm, Oid, CBS_ASN1_OBJECT)) then
    Exit(False);
  if CBS_mem_equal(Oid, kOidRsaEncryption) then
  begin
    if not IsNull(Algorithm) or not RSA_parse_public_key(Key.Rsa, Bits) then Exit(False);
    Key.Kind := EVP_PKEY_RSA;
    Exit(True);
  end;
  if not CBS_mem_equal(Oid, kOidEcPublicKey) then Exit(False);
  { A curve must be given by its name. One that is written out could look like a known
    one and have another generator, for which anybody has the private key. }
  if not CBS_get_asn1(Algorithm, Name, CBS_ASN1_OBJECT) or (Algorithm.Len <> 0) then Exit(False);
  if CBS_mem_equal(Name, kOidP256) then
    Curve := TEC_Curve.P256
  else if CBS_mem_equal(Name, kOidP384) then
    Curve := TEC_Curve.P384
  else if CBS_mem_equal(Name, kOidP521) then
    Curve := TEC_Curve.P521
  else
    Exit(False);
  if not EC_POINT_oct2point(Key.Ec, Curve, Bits.Data, Bits.Len) then Exit(False);
  Key.Kind := EVP_PKEY_EC;
  Result := True;
end;

function EVP_PKEY_bits(const Key: TEVP_PKEY): LongInt;
begin
  case Key.Kind of
    EVP_PKEY_RSA: Result := Key.Rsa.Bits;
    EVP_PKEY_EC: Result := Key.Ec.Group.Bits;
  else
    Result := 0;
  end;
end;

function ParseAlgorithmIdentifier(Input: TCBS; out Algorithm, Parameters: TCBS): Boolean;
var
  Contents: TCBS;
  Tag: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
begin
  CBS_init(Parameters, nil, 0);
  Result := CBS_get_asn1(Input, Contents, CBS_ASN1_SEQUENCE) and (Input.Len = 0) and
    CBS_get_asn1(Contents, Algorithm, CBS_ASN1_OBJECT) and
    ((Contents.Len = 0) or CBS_get_any_asn1_element(Contents, Parameters, Tag, HeaderLen)) and (Contents.Len = 0);
end;

{ the name of a hash, as the parameters of PSS have it }
function ParseHashAlgorithm(const Input: TCBS; out Md: TEVP_MD): Boolean;
var
  Oid, Params: TCBS;
begin
  Md := TEVP_MD.sha256;
  if not ParseAlgorithmIdentifier(Input, Oid, Params) or not ((Params.Len = 0) or IsNull(Params)) then Exit(False);
  Result := True;
  if CBS_mem_equal(Oid, kOidSha1) then
    Md := TEVP_MD.sha1
  else if CBS_mem_equal(Oid, kOidSha256) then
    Md := TEVP_MD.sha256
  else if CBS_mem_equal(Oid, kOidSha384) then
    Md := TEVP_MD.sha384
  else if CBS_mem_equal(Oid, kOidSha512) then
    Md := TEVP_MD.sha512
  else
    Result := False;
end;

{ PSS carries its hash, a second hash for the mask, and the length of its salt. Only the
  three combinations are accepted that the rules for certificates of the web allow. }
function ParseRsaPss(Params: TCBS): TSignatureAlgorithm;
const
  Context = CBS_ASN1_CONTEXT_SPECIFIC or CBS_ASN1_CONSTRUCTED;
var
  Contents, Field, Oid, MaskParams, Salt: TCBS;
  Hash, MaskHash: TEVP_MD;
begin
  Result := kUnknown;
  if not (CBS_get_asn1(Params, Contents, CBS_ASN1_SEQUENCE) and (Params.Len = 0)) then Exit;
  if not (CBS_get_asn1(Contents, Field, Context or 0) and ParseHashAlgorithm(Field, Hash)) then Exit;
  if not (CBS_get_asn1(Contents, Field, Context or 1) and ParseAlgorithmIdentifier(Field, Oid, MaskParams) and
    CBS_mem_equal(Oid, kOidMgf1) and ParseHashAlgorithm(MaskParams, MaskHash)) then
    Exit;
  if not (CBS_get_asn1(Contents, Field, Context or 2) and CBS_get_asn1(Field, Salt, CBS_ASN1_INTEGER) and
    (Field.Len = 0) and (Contents.Len = 0)) then
    Exit;
  if (Hash <> MaskHash) or (Salt.Len <> 1) then Exit;
  if (Hash = TEVP_MD.sha256) and (Salt.Data[0] = 32) then
    Result := kRsaPssSha256
  else if (Hash = TEVP_MD.sha384) and (Salt.Data[0] = 48) then
    Result := kRsaPssSha384
  else if (Hash = TEVP_MD.sha512) and (Salt.Data[0] = 64) then
    Result := kRsaPssSha512;
end;

function ParseSignatureAlgorithm(const AlgorithmIdentifier: TCBS): TSignatureAlgorithm;
var
  Oid, Params: TCBS;
begin
  Result := kUnknown;
  if not ParseAlgorithmIdentifier(AlgorithmIdentifier, Oid, Params) then Exit;
  if CBS_mem_equal(Oid, kOidRsaSsaPss) then Exit(ParseRsaPss(Params));
  if CBS_mem_equal(Oid, kOidSha256WithRsaEncryption) then
    Result := kRsaPkcs1Sha256
  else if CBS_mem_equal(Oid, kOidSha384WithRsaEncryption) then
    Result := kRsaPkcs1Sha384
  else if CBS_mem_equal(Oid, kOidSha512WithRsaEncryption) then
    Result := kRsaPkcs1Sha512
  else if CBS_mem_equal(Oid, kOidSha1WithRsaEncryption) or CBS_mem_equal(Oid, kOidSha1WithRsaSignature) then
    Result := kRsaPkcs1Sha1;
  if Result <> kUnknown then
  begin
    if (Params.Len <> 0) and not IsNull(Params) then Result := kUnknown;
    Exit;
  end;
  { those of curves may not have anything there }
  if Params.Len <> 0 then Exit;
  if CBS_mem_equal(Oid, kOidEcdsaWithSha256) then
    Result := kEcdsaSha256
  else if CBS_mem_equal(Oid, kOidEcdsaWithSha384) then
    Result := kEcdsaSha384
  else if CBS_mem_equal(Oid, kOidEcdsaWithSha512) then
    Result := kEcdsaSha512
  else if CBS_mem_equal(Oid, kOidEcdsaWithSha1) then
    Result := kEcdsaSha1;
end;

function VerifySignedData(Algorithm: TSignatureAlgorithm; const SignedData: TCBS; const Signature: TCBS;
  const Key: TEVP_PKEY): Boolean;
var
  Md: TEVP_MD;
  Ctx: TEVP_MD_CTX;
  Digest: RawByteString;
begin
  case Algorithm of
    kRsaPkcs1Sha1, kEcdsaSha1: Md := TEVP_MD.sha1;
    kRsaPkcs1Sha256, kEcdsaSha256, kRsaPssSha256: Md := TEVP_MD.sha256;
    kRsaPkcs1Sha384, kEcdsaSha384, kRsaPssSha384: Md := TEVP_MD.sha384;
    kRsaPkcs1Sha512, kEcdsaSha512, kRsaPssSha512: Md := TEVP_MD.sha512;
  else
    Exit(False);
  end;
  { the kind of the key must be the one that the algorithm is made for }
  if Algorithm in [kEcdsaSha1..kEcdsaSha512] then
  begin
    if Key.Kind <> EVP_PKEY_EC then Exit(False);
  end
  else if Key.Kind <> EVP_PKEY_RSA then
    Exit(False);
  EVP_DigestInit(Ctx, Md);
  EVP_DigestUpdate(Ctx, SignedData.Data, SignedData.Len);
  Digest := EVP_DigestFinal(Ctx);
  case Algorithm of
    kEcdsaSha1..kEcdsaSha512: Result := ECDSA_verify(Digest, CBS_string(Signature), Key.Ec);
    kRsaPssSha256..kRsaPssSha512: Result := RSA_verify_pss_mgf1(Md, Digest, CBS_string(Signature), Key.Rsa);
  else
    Result := RSA_verify(Md, Digest, CBS_string(Signature), Key.Rsa);
  end;
end;

end.
