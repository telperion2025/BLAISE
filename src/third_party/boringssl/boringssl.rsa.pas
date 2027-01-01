{ boringssl.rsa - checking signatures made with RSA. After
  crypto/fipsmodule/rsa/rsa_impl.cc.inc, rsa.cc.inc and padding.cc.inc of
  BoringSSL at the commit in versions.sh. Copyright 1995-2016 The OpenSSL Project
  Authors, Copyright 2005-2016 The OpenSSL Project Authors; Pascal version
  copyright (c) 2026 Andrew Christison. Apache License 2.0, see
  licences/apache-2.0.txt.

  A public key is a number n, the product of two primes that only the owner knows,
  and a small number e, nearly always 65,537. The owner can find the number whose
  e-th power modulo n is a given one, and nobody else can: that number is the
  signature. What is signed is not the message, but its hash in one of two forms:
  "PKCS#1 version 1.5", which only fills up with ones, and "PSS", which mixes in
  random bytes. Everything here is public, so its time may vary.

  What is different here:
  - Only public keys: a browser signs nothing with RSA unless it has a certificate
    of its own, which is left out.
  - A key keeps what Montgomery's arithmetic needs from the start. }
unit boringssl.rsa;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses boringssl.digest, boringssl.bytestring, boringssl.bn;

const
  OPENSSL_RSA_MIN_MODULUS_BITS = 512;
  OPENSSL_RSA_MAX_MODULUS_BITS = 8192;

type
  TRSA_PublicKey = record
    N, RR: array[0..BN_MONT_MAX_WORDS - 1] of LongWord;
    N0: LongWord;
    { of N: words, and bits }
    Width, Bits: LongInt;
    E: QWord;
  end;

{ From the bytes of n and e, the highest first. False if the key is too small, too
  large, or not one at all. }
function RSA_new_public_key(out Rsa: TRSA_PublicKey; const N, E: TCBS): Boolean;
{ from DER: a sequence of two integers, as certificates have it }
function RSA_parse_public_key(out Rsa: TRSA_PublicKey; Cbs: TCBS): Boolean;
{ how many bytes a signature has }
function RSA_size(const Rsa: TRSA_PublicKey): LongInt;
{ whether Sig is a signature of this hash, in either form. The salt of PSS must be
  as long as the hash. }
function RSA_verify(Md: TEVP_MD; const Digest, Sig: RawByteString; const Rsa: TRSA_PublicKey): Boolean;
function RSA_verify_pss_mgf1(Md: TEVP_MD; const Digest, Sig: RawByteString; const Rsa: TRSA_PublicKey): Boolean;

implementation

uses boringssl.internal;

{ after rsa_check_public_key }
function RSA_new_public_key(out Rsa: TRSA_PublicKey; const N, E: TCBS): Boolean;
var
  I: LongInt;
begin
  Result := False;
  { larger ones would only keep us busy }
  if (N.Len > OPENSSL_RSA_MAX_MODULUS_BITS div 8 + 1) or (E.Len > 5) then Exit;
  bn_big_endian_to_words(@Rsa.N, BN_MONT_MAX_WORDS, N.Data, N.Len);
  if (N.Len > 4 * BN_MONT_MAX_WORDS) and (N.Data[0] <> 0) then Exit;
  Rsa.Bits := bn_num_bits_words(@Rsa.N, BN_MONT_MAX_WORDS);
  if (Rsa.Bits < OPENSSL_RSA_MIN_MODULUS_BITS) or not Odd(Rsa.N[0]) then Exit;
  Rsa.Width := (Rsa.Bits + 31) div 32;
  Rsa.E := 0;
  for I := 0 to E.Len - 1 do Rsa.E := Rsa.E shl 8 or E.Data[I];
  { e = 1 would make every number its own signature. No more than 33 bits, as in
    Windows, where such keys come from: a large e would only cost time. }
  if (Rsa.E < 3) or not Odd(Rsa.E) or (Rsa.E shr 33 <> 0) then Exit;
  Rsa.N0 := bn_mont_n0(Rsa.N[0]);
  bn_mont_rr(@Rsa.RR, @Rsa.N, Rsa.N0, Rsa.Width);
  Result := True;
end;

function RSA_parse_public_key(out Rsa: TRSA_PublicKey; Cbs: TCBS): Boolean;
var
  Child, N, E: TCBS;
  Negative, Negative2: Boolean;
begin
  Result := CBS_get_asn1(Cbs, Child, CBS_ASN1_SEQUENCE) and (Cbs.Len = 0) and
    CBS_get_asn1(Child, N, CBS_ASN1_INTEGER) and CBS_get_asn1(Child, E, CBS_ASN1_INTEGER) and (Child.Len = 0) and
    CBS_is_valid_asn1_integer(N, Negative) and CBS_is_valid_asn1_integer(E, Negative2) and
    not Negative and not Negative2 and RSA_new_public_key(Rsa, N, E);
end;

function RSA_size(const Rsa: TRSA_PublicKey): LongInt;
begin
  Result := (Rsa.Bits + 7) div 8;
end;

{ After rsa_verify_raw_no_self_test: the signature to the power of e, as bytes. An
  empty string if it is not a number below n of the right length. }
function VerifyRaw(const Sig: RawByteString; const Rsa: TRSA_PublicKey): RawByteString;
var
  Base, F, One: array[0..BN_MONT_MAX_WORDS - 1] of LongWord;
  Bit: LongInt;
begin
  Result := '';
  if System.Length(Sig) <> RSA_size(Rsa) then Exit;
  bn_big_endian_to_words(@F, Rsa.Width, Pointer(Sig), System.Length(Sig));
  if not bn_less_than_words(@F, @Rsa.N, Rsa.Width) then Exit;
  bn_mul_mont(@Base, @F, @Rsa.RR, @Rsa.N, Rsa.N0, Rsa.Width);
  F := Base;
  { a squaring for each bit of e, from the second highest, and a product for each one
    that is set: 17 altogether for 65,537 }
  for Bit := LongInt(BsrQWord(Rsa.E)) - 1 downto 0 do
  begin
    bn_mul_mont(@F, @F, @F, @Rsa.N, Rsa.N0, Rsa.Width);
    if (Rsa.E shr Bit) and 1 <> 0 then bn_mul_mont(@F, @F, @Base, @Rsa.N, Rsa.N0, Rsa.Width);
  end;
  FillChar(One, 4 * Rsa.Width, 0);
  One[0] := 1;
  bn_mul_mont(@F, @F, @One, @Rsa.N, Rsa.N0, Rsa.Width);
  SetLength(Result, System.Length(Sig));
  bn_words_to_big_endian(Pointer(Result), System.Length(Result), @F, Rsa.Width);
end;

{ The form is made here and compared as a whole, and not taken apart: programs that
  took it apart have been fooled by what was hidden in its corners. }
function RSA_verify(Md: TEVP_MD; const Digest, Sig: RawByteString; const Rsa: TRSA_PublicKey): Boolean;
const
  { DER for "a hash of this kind follows" }
  kPrefix: array[TEVP_MD] of RawByteString = (
    #$30#$21#$30#$09#$06#$05#$2B#$0E#$03#$02#$1A#$05#$00#$04#$14,
    #$30#$2D#$30#$0D#$06#$09#$60#$86#$48#$01#$65#$03#$04#$02#$04#$05#$00#$04#$1C,
    #$30#$31#$30#$0D#$06#$09#$60#$86#$48#$01#$65#$03#$04#$02#$01#$05#$00#$04#$20,
    #$30#$41#$30#$0D#$06#$09#$60#$86#$48#$01#$65#$03#$04#$02#$02#$05#$00#$04#$30,
    #$30#$51#$30#$0D#$06#$09#$60#$86#$48#$01#$65#$03#$04#$02#$03#$05#$00#$04#$40);
var
  Expected: RawByteString;
  Padding: LongInt;
begin
  Result := False;
  if System.Length(Digest) <> EVP_MD_size(Md) then Exit;
  Padding := RSA_size(Rsa) - 3 - System.Length(kPrefix[Md]) - System.Length(Digest);
  if Padding < 8 then Exit;
  Expected := #0#1 + StringOfChar(AnsiChar(#$FF), Padding) + #0 + kPrefix[Md] + Digest;
  Result := VerifyRaw(Sig, Rsa) = Expected;
end;

{ After PKCS1_MGF1: as many bytes as are wanted, from the hash of a seed and a
  number that counts }
function PKCS1_MGF1(Md: TEVP_MD; const Seed: RawByteString; Len: LongInt): RawByteString;
var
  Counter: LongWord;
  Number: array[0..3] of Byte;
begin
  Result := '';
  Counter := 0;
  while System.Length(Result) < Len do
  begin
    CRYPTO_store_u32_be(@Number, Counter);
    Result := Result + EVP_Digest(Md, Seed + BytesOf(@Number, 4));
    Inc(Counter);
  end;
  SetLength(Result, Len);
end;

{ After RSA_verify_PKCS1_PSS_mgf1. The message consists of a masked part, a hash H,
  and the byte $BC. The mask is made from H; under it are zeros, a 1 and the salt; and
  H must be the hash of eight zeros, the message's hash and that salt. }
function RSA_verify_pss_mgf1(Md: TEVP_MD; const Digest, Sig: RawByteString; const Rsa: TRSA_PublicKey): Boolean;
var
  Em, Db, H, Salt: RawByteString;
  MsBits, HashLen, DbLen, I: LongInt;
begin
  Result := False;
  HashLen := EVP_MD_size(Md);
  if System.Length(Digest) <> HashLen then Exit;
  Em := VerifyRaw(Sig, Rsa);
  if Em = '' then Exit;
  { the highest bits, which do not fit below n, must be 0 }
  MsBits := (Rsa.Bits - 1) and 7;
  if Ord(Em[1]) and ($FF shl MsBits) and $FF <> 0 then Exit;
  if MsBits = 0 then System.Delete(Em, 1, 1);
  if System.Length(Em) < 2 * HashLen + 2 then Exit;
  if Em[System.Length(Em)] <> #$BC then Exit;
  DbLen := System.Length(Em) - HashLen - 1;
  H := System.Copy(Em, DbLen + 1, HashLen);
  Db := PKCS1_MGF1(Md, H, DbLen);
  for I := 1 to DbLen do Db[I] := AnsiChar(Ord(Db[I]) xor Ord(Em[I]));
  if MsBits <> 0 then Db[1] := AnsiChar(Ord(Db[1]) and ($FF shr (8 - MsBits)));
  for I := 1 to DbLen - HashLen - 1 do
    if Db[I] <> #0 then Exit;
  if Db[DbLen - HashLen] <> #1 then Exit;
  Salt := System.Copy(Db, DbLen - HashLen + 1, HashLen);
  Result := EVP_Digest(Md, StringOfChar(AnsiChar(#0), 8) + Digest + Salt) = H;
end;

end.
