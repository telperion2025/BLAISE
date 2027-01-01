{ boringssl.hmac - what is made of a hash and a key: HMAC, by which only who has
  the key can say that a message is genuine, and HKDF and TLS's own functions,
  which make many keys out of one secret. After crypto/fipsmodule/hmac/hmac.cc.inc,
  hkdf/hkdf.cc.inc and tls/kdf.cc.inc of BoringSSL at the commit in versions.sh.
  Copyright 1995-2016 The OpenSSL Project Authors, Copyright 2014 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0,
  see licences/apache-2.0.txt.

  What is different here:
  - Results are strings of bytes, which the caller wipes if it must.
  - CRYPTO_tls1_prf only for TLS 1.2. The older versions mixed two hashes, and
    this Chromium does not speak them any more. }
unit boringssl.hmac;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}{$implicitexceptions off}

interface

uses boringssl.digest;

type
  { The key is mixed into two hashes, an inner and an outer one. Both are kept as
    they are after the key, so the same key can be used again cheaply. }
  THMAC_CTX = record
    Md: TEVP_MD_CTX;
    I_ctx, O_ctx: TEVP_MD_CTX;
  end;

procedure HMAC_Init(out C: THMAC_CTX; Md: TEVP_MD; Key: Pointer; KeyLen: SizeInt);
{ starts again with the same key }
procedure HMAC_Reset(var C: THMAC_CTX);
procedure HMAC_Update(var C: THMAC_CTX; P: Pointer; Len: SizeInt);
procedure HMAC_Final(var C: THMAC_CTX; Mac: PByte);
function HMAC(Md: TEVP_MD; const Key, Data: RawByteString): RawByteString;

{ RFC 5869. Extract makes a good key of a secret whose bits may be uneven, and
  Expand makes as many bytes of it as are wanted, others for every Info. Expand
  gives an empty string if that is more than 255 hashes. }
function HKDF_extract(Md: TEVP_MD; const Secret, Salt: RawByteString): RawByteString;
function HKDF_expand(Md: TEVP_MD; const Prk, Info: RawByteString; Len: LongInt): RawByteString;
function HKDF(Md: TEVP_MD; const Secret, Salt, Info: RawByteString; Len: LongInt): RawByteString;

{ RFC 8446, 7.1: HKDF_expand with TLS 1.3's way to write the length, a label and
  a hash into the Info }
function CRYPTO_tls13_hkdf_expand_label(Md: TEVP_MD; const Secret, ALabel, Hash: RawByteString;
  Len: LongInt): RawByteString;
{ RFC 5246, 5: the same purpose in TLS 1.2 }
function CRYPTO_tls1_prf(Md: TEVP_MD; const Secret, ALabel, Seed1, Seed2: RawByteString;
  Len: LongInt): RawByteString;

implementation

uses boringssl.internal;

procedure HMAC_Init(out C: THMAC_CTX; Md: TEVP_MD; Key: Pointer; KeyLen: SizeInt);
var
  Pad: array[0..EVP_MAX_MD_BLOCK_SIZE - 1] of Byte;
  Block, I: LongInt;
begin
  Block := EVP_MD_block_size(Md);
  FillChar(Pad, SizeOf(Pad), 0);
  { a key that is longer than a block is hashed first }
  if KeyLen > Block then
  begin
    EVP_DigestInit(C.Md, Md);
    EVP_DigestUpdate(C.Md, Key, KeyLen);
    EVP_DigestFinal(C.Md, @Pad);
  end
  else if KeyLen > 0 then
    Move(Key^, Pad, KeyLen);
  for I := 0 to Block - 1 do Pad[I] := Pad[I] xor $36;
  EVP_DigestInit(C.I_ctx, Md);
  EVP_DigestUpdate(C.I_ctx, @Pad, Block);
  for I := 0 to Block - 1 do Pad[I] := Pad[I] xor ($36 xor $5C);
  EVP_DigestInit(C.O_ctx, Md);
  EVP_DigestUpdate(C.O_ctx, @Pad, Block);
  OPENSSL_cleanse(@Pad, SizeOf(Pad));
  C.Md := C.I_ctx;
end;

procedure HMAC_Reset(var C: THMAC_CTX);
begin
  C.Md := C.I_ctx;
end;

procedure HMAC_Update(var C: THMAC_CTX; P: Pointer; Len: SizeInt);
begin
  EVP_DigestUpdate(C.Md, P, Len);
end;

{ the outer hash over the inner one }
procedure HMAC_Final(var C: THMAC_CTX; Mac: PByte);
var
  Buf: array[0..EVP_MAX_MD_SIZE - 1] of Byte;
  Size: LongInt;
begin
  Size := EVP_MD_size(C.Md.Md);
  EVP_DigestFinal(C.Md, @Buf);
  C.Md := C.O_ctx;
  EVP_DigestUpdate(C.Md, @Buf, Size);
  EVP_DigestFinal(C.Md, Mac);
end;

function HMAC(Md: TEVP_MD; const Key, Data: RawByteString): RawByteString;
var
  C: THMAC_CTX;
  Mac: array[0..EVP_MAX_MD_SIZE - 1] of Byte;
begin
  HMAC_Init(C, Md, Pointer(Key), System.Length(Key));
  HMAC_Update(C, Pointer(Data), System.Length(Data));
  HMAC_Final(C, @Mac);
  Result := BytesOf(@Mac, EVP_MD_size(Md));
  OPENSSL_cleanse(@C, SizeOf(C));
end;

function HKDF_extract(Md: TEVP_MD; const Secret, Salt: RawByteString): RawByteString;
begin
  { yes, the salt is the key here }
  Result := HMAC(Md, Salt, Secret);
end;

{ Each hash is made of the one before it, the Info, and a number that counts. }
function HKDF_expand(Md: TEVP_MD; const Prk, Info: RawByteString; Len: LongInt): RawByteString;
var
  C: THMAC_CTX;
  Previous: array[0..EVP_MAX_MD_SIZE - 1] of Byte;
  Size, Done, Todo: LongInt;
  Counter: Byte;
begin
  Result := '';
  Size := EVP_MD_size(Md);
  if (Len + Size - 1) div Size > 255 then Exit;
  SetLength(Result, Len);
  HMAC_Init(C, Md, Pointer(Prk), System.Length(Prk));
  Done := 0;
  Counter := 0;
  while Done < Len do
  begin
    if Counter > 0 then
    begin
      HMAC_Reset(C);
      HMAC_Update(C, @Previous, Size);
    end;
    Inc(Counter);
    HMAC_Update(C, Pointer(Info), System.Length(Info));
    HMAC_Update(C, @Counter, 1);
    HMAC_Final(C, @Previous);
    Todo := Size;
    if Todo > Len - Done then Todo := Len - Done;
    Move(Previous, PByte(Pointer(Result))[Done], Todo);
    Inc(Done, Todo);
  end;
  OPENSSL_cleanse(@Previous, SizeOf(Previous));
  OPENSSL_cleanse(@C, SizeOf(C));
end;

function HKDF(Md: TEVP_MD; const Secret, Salt, Info: RawByteString; Len: LongInt): RawByteString;
begin
  Result := HKDF_expand(Md, HKDF_extract(Md, Secret, Salt), Info, Len);
end;

function CRYPTO_tls13_hkdf_expand_label(Md: TEVP_MD; const Secret, ALabel, Hash: RawByteString;
  Len: LongInt): RawByteString;
const
  kProtocolLabel = 'tls13 ';
var
  Info: RawByteString;
begin
  Info := AnsiChar(Byte(Len shr 8)) + AnsiChar(Byte(Len)) +
    AnsiChar(Byte(System.Length(kProtocolLabel) + System.Length(ALabel))) + kProtocolLabel + ALabel +
    AnsiChar(Byte(System.Length(Hash))) + Hash;
  Result := HKDF_expand(Md, Secret, Info, Len);
end;

{ P_hash of RFC 5246: a chain A(1), A(2) and so on, each the HMAC of the one
  before, and the output is the HMAC of each link followed by label and seed. }
function CRYPTO_tls1_prf(Md: TEVP_MD; const Secret, ALabel, Seed1, Seed2: RawByteString;
  Len: LongInt): RawByteString;
var
  C: THMAC_CTX;
  A, Hash: array[0..EVP_MAX_MD_SIZE - 1] of Byte;
  Seed: RawByteString;
  Size, Done, Todo: LongInt;
begin
  SetLength(Result, Len);
  Size := EVP_MD_size(Md);
  Seed := ALabel + Seed1 + Seed2;
  HMAC_Init(C, Md, Pointer(Secret), System.Length(Secret));
  HMAC_Update(C, Pointer(Seed), System.Length(Seed));
  HMAC_Final(C, @A);
  Done := 0;
  while Done < Len do
  begin
    HMAC_Reset(C);
    HMAC_Update(C, @A, Size);
    HMAC_Update(C, Pointer(Seed), System.Length(Seed));
    HMAC_Final(C, @Hash);
    Todo := Size;
    if Todo > Len - Done then Todo := Len - Done;
    Move(Hash, PByte(Pointer(Result))[Done], Todo);
    Inc(Done, Todo);
    { the next link of the chain }
    HMAC_Reset(C);
    HMAC_Update(C, @A, Size);
    HMAC_Final(C, @A);
  end;
  OPENSSL_cleanse(@A, SizeOf(A));
  OPENSSL_cleanse(@Hash, SizeOf(Hash));
  OPENSSL_cleanse(@C, SizeOf(C));
end;

end.
