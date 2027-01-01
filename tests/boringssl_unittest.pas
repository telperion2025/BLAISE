{ boringssl_unittest - the ciphers, hashes and curves, against the test vectors of
  BoringSSL and Wycheproof, which tools/crypto_tests.py packs into
  crypto_data.inc. After crypto/digest/digest_test.cc, hmac/hmac_test.cc,
  cipher/aead_test.cc, poly1305/poly1305_test.cc, curve25519/x25519_test.cc,
  ecdh/ecdh_test.cc, evp/evp_test.cc, rsa/rsa_test.cc, fipsmodule/keccak/
  keccak_test.cc and mlkem/mlkem_test.cc of BoringSSL at the commit in versions.sh.
  Copyright 2014-2024 The BoringSSL Authors; Pascal version copyright (c) 2026
  Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  Wycheproof calls a test "acceptable" if a program may do either, and then the
  tests here ask for what BoringSSL does. }
unit boringssl_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.base64, compression_utils, boringssl.internal, boringssl.digest,
  boringssl.hmac, boringssl.aead, boringssl.chacha, boringssl.curve25519, boringssl.mlkem, boringssl.bytestring,
  boringssl.rsa, boringssl.ec, blaise.testing, file_test;

type
  TCryptoTests = record
    Name: AnsiString;
    Packed_: AnsiString;
  end;

{$I crypto_data.inc}

type
  TTestBody = procedure(T: TFileTest) is nested;

{ After FileTestGTest: every test of a file. Says how many there were, so that an
  empty file does not pass. }
procedure FileTestGTest(const Name: AnsiString; Body: TTestBody);
var
  Zipped, Text: RawByteString;
  T: TFileTest;
  I, Count: LongInt;
begin
  Text := '';
  for I := 0 to High(kCryptoTests) do
    if kCryptoTests[I].Name = Name then
      EXPECT_TRUE(Base64Decode(SV(kCryptoTests[I].Packed_), Zipped) and GzipUncompress(Zipped, Text), Name);
  T := TFileTest.Create(Text);
  Count := 0;
  while T.ReadNext do
  begin
    Inc(Count);
    Body(T);
  end;
  T.Free;
  EXPECT_TRUE(Count > 0, Name + ' has tests');
end;

function P(const S: RawByteString): PByte;
begin
  Result := Pointer(S);
end;

{ --- digests --- }

type
  TDigestTestVector = record
    Md: TEVP_MD;
    Input: AnsiString;
    Repeats: LongInt;
    Expected: AnsiString;
  end;

const
  kTwoBlocks = 'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq';
  kLong = 'abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmn' +
    'hijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu';
  kTestVectors: array[0..12] of TDigestTestVector = (
    { from RFC 3174 }
    (Md: TEVP_MD.sha1; Input: 'abc'; Repeats: 1; Expected: 'a9993e364706816aba3e25717850c26c9cd0d89d'),
    (Md: TEVP_MD.sha1; Input: kTwoBlocks; Repeats: 1; Expected: '84983e441c3bd26ebaae4aa1f95129e5e54670f1'),
    (Md: TEVP_MD.sha1; Input: 'a'; Repeats: 1000000; Expected: '34aa973cd4c4daa4f61eeb2bdbad27316534016f'),
    (Md: TEVP_MD.sha1; Input: '0123456701234567012345670123456701234567012345670123456701234567'; Repeats: 10;
      Expected: 'dea356a2cddd90c7a7ecedc5ebb563934f460452'),
    { from RFC 3874 }
    (Md: TEVP_MD.sha224; Input: 'abc'; Repeats: 1;
      Expected: '23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7'),
    (Md: TEVP_MD.sha224; Input: kTwoBlocks; Repeats: 1;
      Expected: '75388b16512776cc5dba5da1fd890150b0c6455cb4f58b1952522525'),
    (Md: TEVP_MD.sha224; Input: 'a'; Repeats: 1000000;
      Expected: '20794655980c91d8bbb4c1ea97618a4bf03f42581948b2ee4ee7ad67'),
    { from NIST }
    (Md: TEVP_MD.sha256; Input: 'abc'; Repeats: 1;
      Expected: 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'),
    (Md: TEVP_MD.sha256; Input: kTwoBlocks; Repeats: 1;
      Expected: '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1'),
    (Md: TEVP_MD.sha384; Input: 'abc'; Repeats: 1;
      Expected: 'cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed' +
        '8086072ba1e7cc2358baeca134c825a7'),
    (Md: TEVP_MD.sha384; Input: kLong; Repeats: 1;
      Expected: '09330c33f71147e83d192fc782cd1b4753111b173b3b05d22fa08086e3b0f712' +
        'fcc7c71a557e2db966c3e9fa91746039'),
    (Md: TEVP_MD.sha512; Input: 'abc'; Repeats: 1;
      Expected: 'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a' +
        '2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f'),
    (Md: TEVP_MD.sha512; Input: kLong; Repeats: 1;
      Expected: '8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018' +
        '501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909'));

procedure TestDigests;
var
  I, J: LongInt;
  C: TEVP_MD_CTX;
  Whole: RawByteString;
begin
  for I := 0 to High(kTestVectors) do
  begin
    { piece by piece, letter by letter, and at once }
    EVP_DigestInit(C, kTestVectors[I].Md);
    Whole := '';
    for J := 1 to kTestVectors[I].Repeats do EVP_DigestUpdate(C, kTestVectors[I].Input);
    EXPECT_EQ(kTestVectors[I].Expected, EncodeHex(EVP_DigestFinal(C)));
    if kTestVectors[I].Repeats > 10 then Continue;
    for J := 1 to kTestVectors[I].Repeats do Whole := Whole + kTestVectors[I].Input;
    EXPECT_EQ(kTestVectors[I].Expected, EncodeHex(EVP_Digest(kTestVectors[I].Md, Whole)));
    EVP_DigestInit(C, kTestVectors[I].Md);
    for J := 1 to System.Length(Whole) do EVP_DigestUpdate(C, @Whole[J], 1);
    EXPECT_EQ(kTestVectors[I].Expected, EncodeHex(EVP_DigestFinal(C)));
  end;
end;

{ --- HMAC and what is made from it --- }

procedure TestHMAC;

  procedure One(T: TFileTest);
  const
    kNames: array[TEVP_MD] of RawByteString = ('SHA1', 'SHA224', 'SHA256', 'SHA384', 'SHA512');
  var
    Md: TEVP_MD;
  begin
    for Md := Low(TEVP_MD) to High(TEVP_MD) do
      if T.GetAttribute('HMAC') = kNames[Md] then
        EXPECT_EQ(EncodeHex(T.GetBytes('Output')), EncodeHex(HMAC(Md, T.GetBytes('Key'), T.GetBytes('Input'))),
          T.Where);
  end;

  { a checksum may be cut off, and a wrong one is one that differs }
  procedure Wycheproof(T: TFileTest);
  var
    Tag: RawByteString;
  begin
    Tag := T.GetBytes('tag');
    EXPECT_EQ(T.GetAttribute('result') = 'valid',
      System.Copy(HMAC(TEVP_MD.sha384, T.GetBytes('key'), T.GetBytes('msg')), 1, System.Length(Tag)) = Tag, T.Where);
  end;

begin
  FileTestGTest('hmac', One);
  FileTestGTest('hmac_sha384', Wycheproof);
end;

procedure TestHKDF;

  procedure One(T: TFileTest);
  var
    Size, Code: LongInt;
  begin
    Val(T.GetAttribute('size'), Size, Code);
    if T.GetAttribute('result') = 'valid' then
      EXPECT_EQ(EncodeHex(T.GetBytes('okm')),
        EncodeHex(HKDF(TEVP_MD.sha256, T.GetBytes('ikm'), T.GetBytes('salt'), T.GetBytes('info'), Size)), T.Where)
    else
      { more than 255 hashes }
      EXPECT_EQ('', HKDF(TEVP_MD.sha256, T.GetBytes('ikm'), T.GetBytes('salt'), T.GetBytes('info'), Size), T.Where);
  end;

begin
  FileTestGTest('hkdf_sha256', One);
end;

{ --- ciphers --- }

{ after TestAEAD: there and back, in place too, and one changed bit must be found }
procedure CheckAEAD(Aead: TEVP_AEAD; const Key, Nonce, Input, AD, CT, Tag, Where: RawByteString; Valid: Boolean);
var
  Ctx: TEVP_AEAD_CTX;
  Output, Sealed_: RawByteString;
  Len: SizeInt;
begin
  EXPECT_TRUE(EVP_AEAD_CTX_init(Ctx, Aead, Key), Where);
  Len := System.Length(CT);
  Sealed_ := CT + Tag;
  SetLength(Output, Len + 1);
  EXPECT_EQ(Valid, EVP_AEAD_CTX_open(Ctx, P(Output), P(Nonce), System.Length(Nonce), P(Sealed_), Len + 16, P(AD),
    System.Length(AD)), Where);
  if not Valid then Exit;
  EXPECT_EQ(EncodeHex(Input), EncodeHex(System.Copy(Output, 1, Len)), Where);
  SetLength(Output, Len + 16);
  EVP_AEAD_CTX_seal(Ctx, P(Output), P(Nonce), System.Length(Nonce), P(Input), Len, P(AD), System.Length(AD));
  EXPECT_EQ(EncodeHex(Sealed_), EncodeHex(Output), Where);
  { in place }
  Output := Input;
  SetLength(Output, Len + 16);
  EVP_AEAD_CTX_seal(Ctx, P(Output), P(Nonce), System.Length(Nonce), P(Output), Len, P(AD), System.Length(AD));
  EXPECT_EQ(EncodeHex(Sealed_), EncodeHex(Output), Where);
  EXPECT_TRUE(EVP_AEAD_CTX_open(Ctx, P(Output), P(Nonce), System.Length(Nonce), P(Output), Len + 16, P(AD),
    System.Length(AD)), Where);
  EXPECT_EQ(EncodeHex(Input), EncodeHex(System.Copy(Output, 1, Len)), Where);
  { one bit of the last byte }
  UniqueString(Sealed_);
  Sealed_[Len + 16] := AnsiChar(Ord(Sealed_[Len + 16]) xor $80);
  EXPECT_FALSE(EVP_AEAD_CTX_open(Ctx, P(Output), P(Nonce), System.Length(Nonce), P(Sealed_), Len + 16, P(AD),
    System.Length(AD)), Where);
end;

procedure TestAEAD;
var
  Aead: TEVP_AEAD;

  procedure One(T: TFileTest);
  var
    Tag: RawByteString;
  begin
    Tag := T.GetBytes('TAG');
    { some tests cut the checksum off, which nothing here does }
    if System.Length(Tag) <> 16 then Exit;
    CheckAEAD(Aead, T.GetBytes('KEY'), T.GetBytes('NONCE'), T.GetBytes('IN'), T.GetBytes('AD'), T.GetBytes('CT'), Tag,
      T.Where, not T.HasAttribute('FAILS'));
  end;

  procedure Wycheproof(T: TFileTest);
  var
    Key, Nonce: RawByteString;
  begin
    Key := T.GetBytes('key');
    Nonce := T.GetBytes('iv');
    if Aead <> TEVP_AEAD.chacha20_poly1305 then
      case System.Length(Key) of
        16: Aead := TEVP_AEAD.aes_128_gcm;
        32: Aead := TEVP_AEAD.aes_256_gcm;
      else
        Exit;
      end;
    { a nonce of another length: GCM may have it, but not an empty one }
    if (Nonce = '') or ((Aead = TEVP_AEAD.chacha20_poly1305) and (System.Length(Nonce) <> 12)) then Exit;
    CheckAEAD(Aead, Key, Nonce, T.GetBytes('msg'), T.GetBytes('aad'), T.GetBytes('ct'), T.GetBytes('tag'), T.Where,
      T.GetAttribute('result') <> 'invalid');
  end;

begin
  Aead := TEVP_AEAD.aes_128_gcm;
  FileTestGTest('aes_128_gcm', One);
  FileTestGTest('wycheproof_aes_gcm', Wycheproof);
  Aead := TEVP_AEAD.aes_256_gcm;
  FileTestGTest('aes_256_gcm', One);
  Aead := TEVP_AEAD.chacha20_poly1305;
  FileTestGTest('chacha20_poly1305', One);
  FileTestGTest('wycheproof_chacha20_poly1305', Wycheproof);
end;

procedure TestPoly1305;

  procedure One(T: TFileTest);
  var
    Key, Input, Mac: RawByteString;
    State: Tpoly1305_state;
    I: LongInt;
  begin
    Key := T.GetBytes('Key');
    Input := T.GetBytes('Input');
    SetLength(Mac, 16);
    CRYPTO_poly1305_init(State, P(Key));
    CRYPTO_poly1305_update(State, P(Input), System.Length(Input));
    CRYPTO_poly1305_finish(State, P(Mac));
    EXPECT_EQ(T.GetAttribute('MAC'), EncodeHex(Mac), T.Where);
    { byte by byte }
    CRYPTO_poly1305_init(State, P(Key));
    for I := 1 to System.Length(Input) do CRYPTO_poly1305_update(State, @Input[I], 1);
    CRYPTO_poly1305_finish(State, P(Mac));
    EXPECT_EQ(T.GetAttribute('MAC'), EncodeHex(Mac), T.Where);
  end;

begin
  FileTestGTest('poly1305', One);
end;

{ --- agreeing on a secret --- }

procedure TestX25519;

  procedure One(T: TFileTest);
  var
    PrivateKey, PublicKey, Shared: TX25519Key;
    OK: Boolean;
  begin
    Move(P(T.GetBytes('private'))^, PrivateKey, 32);
    Move(P(T.GetBytes('public'))^, PublicKey, 32);
    OK := X25519(Shared, PrivateKey, PublicKey);
    EXPECT_EQ(T.GetAttribute('shared'), EncodeHex(BytesOf(@Shared, 32)), T.Where);
    { a secret of zeros is not one }
    EXPECT_EQ(T.GetBytes('shared') <> StringOfChar(AnsiChar(#0), 32), OK, T.Where);
  end;

var
  PublicA, PrivateA, PublicB, PrivateB, SharedA, SharedB: TX25519Key;
begin
  FileTestGTest('x25519', One);
  X25519_keypair(PublicA, PrivateA);
  X25519_keypair(PublicB, PrivateB);
  EXPECT_TRUE(X25519(SharedA, PrivateA, PublicB) and X25519(SharedB, PrivateB, PublicA));
  EXPECT_EQ(EncodeHex(BytesOf(@SharedA, 32)), EncodeHex(BytesOf(@SharedB, 32)));
end;

{ The key in a certificate's form: a sequence of what kind it is, and its bits. }
function KeyBits(const Der: RawByteString; out Curve: TEC_Curve; out Bits: TCBS): Boolean;
var
  Cbs, Spki, Algorithm, Oid, Params: TCBS;
  Unused: Byte;
begin
  Cbs := CBS_of(Der);
  Result := CBS_get_asn1(Cbs, Spki, CBS_ASN1_SEQUENCE) and (Cbs.Len = 0) and
    CBS_get_asn1(Spki, Algorithm, CBS_ASN1_SEQUENCE) and CBS_get_asn1(Algorithm, Oid, CBS_ASN1_OBJECT) and
    CBS_get_asn1(Spki, Bits, CBS_ASN1_BITSTRING) and CBS_get_u8(Bits, Unused) and (Unused = 0) and (Spki.Len = 0);
  if not Result then Exit;
  Curve := TEC_Curve.P256;
  { a key for a curve, which must have a name: a curve of one's own is refused }
  if CBS_mem_equal(Oid, #$2A#$86#$48#$CE#$3D#$02#$01) then
  begin
    if not CBS_get_asn1(Algorithm, Params, CBS_ASN1_OBJECT) then Exit(False);
    if CBS_mem_equal(Params, #$2A#$86#$48#$CE#$3D#$03#$01#$07) then
      Curve := TEC_Curve.P256
    else if CBS_mem_equal(Params, #$2B#$81#$04#$00#$22) then
      Curve := TEC_Curve.P384
    else if CBS_mem_equal(Params, #$2B#$81#$04#$00#$23) then
      Curve := TEC_Curve.P521
    else
      Exit(False);
  end;
end;

{ without the zeros in front }
function Trimmed(const S: RawByteString): RawByteString;
begin
  Result := S;
  while (Result <> '') and (Result[1] = #0) do System.Delete(Result, 1, 1);
end;

procedure TestECDH;

  procedure Nist(T: TFileTest);
  var
    Curve: TEC_Curve;
    Peer, Ours: TEC_PublicKey;
    PeerBytes: RawByteString;
  begin
    if T.GetAttribute('Curve') = 'P-256' then
      Curve := TEC_Curve.P256
    else if T.GetAttribute('Curve') = 'P-384' then
      Curve := TEC_Curve.P384
    else if T.GetAttribute('Curve') = 'P-521' then
      Curve := TEC_Curve.P521
    else
      Exit;
    PeerBytes := #4 + T.GetBytes('PeerX') + T.GetBytes('PeerY');
    EXPECT_TRUE(EC_POINT_oct2point(Peer, Curve, P(PeerBytes), System.Length(PeerBytes)), T.Where);
    EXPECT_TRUE(EC_KEY_public_from_private(Ours, Curve, T.GetBytes('Private')), T.Where);
    EXPECT_EQ(EncodeHex(#4 + T.GetBytes('X') + T.GetBytes('Y')), EncodeHex(EC_POINT_point2oct(Ours)), T.Where);
    EXPECT_EQ(T.GetAttribute('Z'), EncodeHex(ECDH_compute_key(T.GetBytes('Private'), Peer)), T.Where);
  end;

  procedure Wycheproof(T: TFileTest);
  var
    Curve: TEC_Curve;
    Peer: TEC_PublicKey;
    Bits: TCBS;
    Der, Shared: RawByteString;
  begin
    Der := T.GetBytes('public');
    Shared := '';
    { some of the invalid ones are on another curve than the private key }
    if KeyBits(Der, Curve, Bits) and (Curve = TEC_Curve.P256) and
      EC_POINT_oct2point(Peer, Curve, Bits.Data, Bits.Len) then
      Shared := ECDH_compute_key(T.GetBytes('private'), Peer);
    if T.GetAttribute('result') = 'valid' then
      EXPECT_EQ(T.GetAttribute('shared'), EncodeHex(Shared), T.Where)
    else if T.GetAttribute('result') = 'invalid' then
      EXPECT_EQ('', EncodeHex(Shared), T.Where);
  end;

var
  A, B: TEC_PublicKey;
  PrivateA, PrivateB: RawByteString;
  Curve: TEC_Curve;
begin
  FileTestGTest('ecdh', Nist);
  FileTestGTest('ecdh_p256', Wycheproof);
  for Curve := Low(TEC_Curve) to High(TEC_Curve) do
  begin
    EC_KEY_generate_key(A, PrivateA, Curve);
    EC_KEY_generate_key(B, PrivateB, Curve);
    EXPECT_EQ(EncodeHex(ECDH_compute_key(PrivateA, B)), EncodeHex(ECDH_compute_key(PrivateB, A)));
  end;
end;

procedure TestKeccak;
const
  kNames: array[Tboringssl_keccak_config] of RawByteString = ('SHA3-256', 'SHA3-512', 'SHAKE-128', 'SHAKE-256');

  procedure One(T: TFileTest);
  var
    Input, Output, Wanted: RawByteString;
    Config: Tboringssl_keccak_config;
    St: TBORINGSSL_keccak_st;
    I: LongInt;
  begin
    Input := T.GetBytes('Input');
    for Config := Low(Config) to High(Config) do
    begin
      Wanted := T.GetBytes(kNames[Config]);
      SetLength(Output, System.Length(Wanted));
      BORINGSSL_keccak(P(Output), System.Length(Output), P(Input), System.Length(Input), Config);
      EXPECT_EQ(EncodeHex(Wanted), EncodeHex(Output), T.Where);
      { in small pieces }
      BORINGSSL_keccak_init(St, Config);
      for I := 1 to System.Length(Input) do BORINGSSL_keccak_absorb(St, @Input[I], 1);
      for I := 1 to System.Length(Output) do BORINGSSL_keccak_squeeze(St, @Output[I], 1);
      EXPECT_EQ(EncodeHex(Wanted), EncodeHex(Output), T.Where);
    end;
  end;

begin
  FileTestGTest('keccak', One);
end;

procedure TestMLKEM768;

  procedure Keygen(T: TFileTest);
  var
    Priv: TMLKEM768_private_key;
    PublicKey: RawByteString;
  begin
    SetLength(PublicKey, MLKEM768_PUBLIC_KEY_BYTES);
    MLKEM768_generate_key_external_seed(P(PublicKey), Priv, P(T.GetBytes('seed')));
    EXPECT_EQ(T.GetAttribute('public_key'), EncodeHex(PublicKey), T.Where);
  end;

  procedure Encap(T: TFileTest);
  var
    Pub: TMLKEM768_public_key;
    PublicKey, Ciphertext, Secret: RawByteString;
    OK: Boolean;
  begin
    PublicKey := T.GetBytes('public_key');
    OK := MLKEM768_parse_public_key(Pub, P(PublicKey), System.Length(PublicKey));
    EXPECT_EQ(T.GetAttribute('result') = 'pass', OK, T.Where);
    if not OK then Exit;
    SetLength(Ciphertext, MLKEM768_CIPHERTEXT_BYTES);
    SetLength(Secret, 32);
    MLKEM768_encap_external_entropy(P(Ciphertext), P(Secret), Pub, P(T.GetBytes('entropy')));
    EXPECT_EQ(T.GetAttribute('ciphertext'), EncodeHex(Ciphertext), T.Where);
    EXPECT_EQ(T.GetAttribute('shared_secret'), EncodeHex(Secret), T.Where);
  end;

  { The private key is written as s, the public key, its hash, and the secret for
    failures, and is only read here. }
  procedure Decap(T: TFileTest);
  var
    Priv: TMLKEM768_private_key;
    Key, Ciphertext, Secret: RawByteString;
    I, J, At: LongInt;
    Two: LongWord;
    OK: Boolean;
  begin
    Key := T.GetBytes('private_key');
    if System.Length(Key) <> 1152 + 1184 + 64 then Exit;
    for I := 0 to RANK768 - 1 do
      for J := 0 to DEGREE div 2 - 1 do
      begin
        At := 1 + 384 * I + 3 * J;
        Two := Ord(Key[At]) or Ord(Key[At + 1]) shl 8 or Ord(Key[At + 2]) shl 16;
        Priv.S[I][2 * J] := Two and $FFF;
        Priv.S[I][2 * J + 1] := Two shr 12;
        { a key that is not one; reading such a key is the caller's affair }
        if (Priv.S[I][2 * J] >= 3329) or (Priv.S[I][2 * J + 1] >= 3329) then Exit;
      end;
    if not MLKEM768_parse_public_key(Priv.Pub, @Key[1153], 1184) then Exit;
    if CompareByte(Priv.Pub.PublicKeyHash, Key[1153 + 1184], 32) <> 0 then Exit;
    Move(Key[1153 + 1184 + 32], Priv.FoFailureSecret, 32);
    Ciphertext := T.GetBytes('ciphertext');
    SetLength(Secret, 32);
    OK := MLKEM768_decap(P(Secret), P(Ciphertext), System.Length(Ciphertext), Priv);
    EXPECT_EQ(T.GetAttribute('result') = 'pass', OK, T.Where);
    if OK then EXPECT_EQ(T.GetAttribute('shared_secret'), EncodeHex(Secret), T.Where);
  end;

var
  Priv: TMLKEM768_private_key;
  Pub: TMLKEM768_public_key;
  PublicKey, Ciphertext, SecretA, SecretB: RawByteString;
begin
  FileTestGTest('mlkem768_keygen', Keygen);
  FileTestGTest('mlkem768_encap', Encap);
  FileTestGTest('mlkem768_decap', Decap);
  SetLength(PublicKey, MLKEM768_PUBLIC_KEY_BYTES);
  SetLength(Ciphertext, MLKEM768_CIPHERTEXT_BYTES);
  SetLength(SecretA, 32);
  SetLength(SecretB, 32);
  MLKEM768_generate_key(P(PublicKey), Priv);
  EXPECT_TRUE(MLKEM768_parse_public_key(Pub, P(PublicKey), System.Length(PublicKey)));
  MLKEM768_encap_external_entropy(P(Ciphertext), P(SecretA), Pub, P(StringOfChar(AnsiChar('x'), 32)));
  EXPECT_TRUE(MLKEM768_decap(P(SecretB), P(Ciphertext), System.Length(Ciphertext), Priv));
  EXPECT_EQ(EncodeHex(SecretA), EncodeHex(SecretB));
end;

{ --- signatures --- }

procedure CheckECDSA(const Name: AnsiString; Md: TEVP_MD);

  procedure One(T: TFileTest);
  var
    Curve: TEC_Curve;
    Key: TEC_PublicKey;
    Bits: TCBS;
    Der: RawByteString;
  begin
    Der := T.GetBytes('publicKeyDer');
    EXPECT_TRUE(KeyBits(Der, Curve, Bits) and EC_POINT_oct2point(Key, Curve, Bits.Data, Bits.Len), T.Where);
    EXPECT_EQ(T.GetAttribute('result') = 'valid',
      ECDSA_verify(EVP_Digest(Md, T.GetBytes('msg')), T.GetBytes('sig'), Key), T.Where);
  end;

begin
  FileTestGTest(Name, One);
end;

procedure TestECDSA;
begin
  CheckECDSA('ecdsa_p256', TEVP_MD.sha256);
  CheckECDSA('ecdsa_p384', TEVP_MD.sha384);
  CheckECDSA('ecdsa_p521', TEVP_MD.sha512);
end;

procedure CheckRSA(const Name: AnsiString; Md: TEVP_MD; Pss: Boolean);

  procedure One(T: TFileTest);
  var
    Curve: TEC_Curve;
    Rsa: TRSA_PublicKey;
    Bits: TCBS;
    Der, Digest: RawByteString;
    OK: Boolean;
  begin
    { "acceptable" is a signature whose form leaves something out: BoringSSL refuses it }
    Der := T.GetBytes('publicKeyDer');
    EXPECT_TRUE(KeyBits(Der, Curve, Bits) and RSA_parse_public_key(Rsa, Bits), T.Where);
    Digest := EVP_Digest(Md, T.GetBytes('msg'));
    if Pss then OK := RSA_verify_pss_mgf1(Md, Digest, T.GetBytes('sig'), Rsa)
    else OK := RSA_verify(Md, Digest, T.GetBytes('sig'), Rsa);
    EXPECT_EQ(T.GetAttribute('result') = 'valid', OK, T.Where);
  end;

begin
  FileTestGTest(Name, One);
end;

procedure TestRSA;
begin
  CheckRSA('rsa_2048_sha256', TEVP_MD.sha256, False);
  CheckRSA('rsa_4096_sha512', TEVP_MD.sha512, False);
  CheckRSA('rsa_pss_2048_sha256', TEVP_MD.sha256, True);
  CheckRSA('rsa_pss_3072_sha256', TEVP_MD.sha256, True);
end;

procedure RegisterTests;
begin
  TEST('BoringSSL', 'Digests', @TestDigests);
  TEST('BoringSSL', 'HMAC', @TestHMAC);
  TEST('BoringSSL', 'HKDF', @TestHKDF);
  TEST('BoringSSL', 'AEAD', @TestAEAD);
  TEST('BoringSSL', 'Poly1305', @TestPoly1305);
  TEST('BoringSSL', 'X25519', @TestX25519);
  TEST('BoringSSL', 'ECDH', @TestECDH);
  TEST('BoringSSL', 'Keccak', @TestKeccak);
  TEST('BoringSSL', 'MLKEM768', @TestMLKEM768);
  TEST('BoringSSL', 'ECDSA', @TestECDSA);
  TEST('BoringSSL', 'RSA', @TestRSA);
end;

end.
