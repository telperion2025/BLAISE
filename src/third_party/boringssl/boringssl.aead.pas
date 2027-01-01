{ boringssl.aead - the three ciphers of TLS 1.3 behind one interface. "AEAD" is
  authenticated encryption with associated data: a message is made unreadable,
  and it and some data that go along in the clear are protected against changes.
  After include/openssl/aead.h, crypto/fipsmodule/cipher/aead.cc.inc,
  e_aes.cc.inc and crypto/cipher/e_chacha20poly1305.cc of BoringSSL at the commit
  in versions.sh. Copyright 2014 The BoringSSL Authors; Pascal version copyright
  (c) 2026 Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  A nonce is a number that is used once. If two messages have the same key and
  the same nonce, both can be read: TLS counts its records for that.

  What is different here:
  - Only AES-128-GCM, AES-256-GCM and ChaCha20-Poly1305. The ciphers with CBC and
    SHA-1, which this Chromium still offers for TLS 1.2 to old servers, are not
    here.
  - A nonce has 12 bytes and a checksum 16. The tests give other nonces to GCM. }
unit boringssl.aead;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}{$implicitexceptions off}

interface

uses boringssl.aes;

const
  EVP_AEAD_TAG_LEN = 16;
  EVP_AEAD_NONCE_LEN = 12;

type
  TEVP_AEAD = (aes_128_gcm, aes_256_gcm, chacha20_poly1305);

  TEVP_AEAD_CTX = record
    Aead: TEVP_AEAD;
    case Boolean of
      False: (Gcm: TGCM128_KEY);
      True: (ChaChaKey: array[0..31] of Byte);
  end;

function EVP_AEAD_key_length(Aead: TEVP_AEAD): LongInt; inline;

{ False if the key does not have the right length. }
function EVP_AEAD_CTX_init(out Ctx: TEVP_AEAD_CTX; Aead: TEVP_AEAD; const Key: RawByteString): Boolean;
{ Writes Len bytes and the checksum, 16 more. Output and Input may be the same. }
procedure EVP_AEAD_CTX_seal(const Ctx: TEVP_AEAD_CTX; Output: PByte; Nonce: PByte; NonceLen: SizeInt; Input: PByte;
  Len: SizeInt; AD: PByte; ADLen: SizeInt);
{ Len counts the checksum at the end of the input as well. Writes Len - 16 bytes.
  False if the checksum is wrong, and then the output is zeros: nobody may read
  what somebody else has changed. }
function EVP_AEAD_CTX_open(const Ctx: TEVP_AEAD_CTX; Output: PByte; Nonce: PByte; NonceLen: SizeInt; Input: PByte;
  Len: SizeInt; AD: PByte; ADLen: SizeInt): Boolean;

implementation

uses boringssl.internal, boringssl.chacha;

function EVP_AEAD_key_length(Aead: TEVP_AEAD): LongInt;
begin
  if Aead = TEVP_AEAD.aes_128_gcm then Result := 16 else Result := 32;
end;

function EVP_AEAD_CTX_init(out Ctx: TEVP_AEAD_CTX; Aead: TEVP_AEAD; const Key: RawByteString): Boolean;
begin
  Ctx.Aead := Aead;
  Result := System.Length(Key) = EVP_AEAD_key_length(Aead);
  if not Result then Exit;
  if Aead = TEVP_AEAD.chacha20_poly1305 then
    Move(Pointer(Key)^, Ctx.ChaChaKey, 32)
  else
    CRYPTO_gcm128_init_key(Ctx.Gcm, Pointer(Key), 8 * System.Length(Key));
end;

{ After calc_tag of e_chacha20poly1305.cc. RFC 8439, 2.8: block 0 of the stream is
  the checksum's key, and the clear data, the encrypted data and both lengths go
  in, each filled up with zeros to 16 bytes. }
procedure calc_tag(Tag, Key, Nonce, AD: PByte; ADLen: SizeInt; Ciphertext: PByte; Len: SizeInt);
const
  Padding: array[0..15] of Byte = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
var
  PolyKey: array[0..31] of Byte;
  Lengths: array[0..15] of Byte;
  Ctx: Tpoly1305_state;
begin
  FillChar(PolyKey, SizeOf(PolyKey), 0);
  CRYPTO_chacha_20(@PolyKey, @PolyKey, SizeOf(PolyKey), Key, Nonce, 0);
  CRYPTO_poly1305_init(Ctx, @PolyKey);
  CRYPTO_poly1305_update(Ctx, AD, ADLen);
  CRYPTO_poly1305_update(Ctx, @Padding, -ADLen and 15);
  CRYPTO_poly1305_update(Ctx, Ciphertext, Len);
  CRYPTO_poly1305_update(Ctx, @Padding, -Len and 15);
  CRYPTO_store_u64_le(@Lengths[0], ADLen);
  CRYPTO_store_u64_le(@Lengths[8], Len);
  CRYPTO_poly1305_update(Ctx, @Lengths, SizeOf(Lengths));
  CRYPTO_poly1305_finish(Ctx, Tag);
  OPENSSL_cleanse(@PolyKey, SizeOf(PolyKey));
end;

procedure EVP_AEAD_CTX_seal(const Ctx: TEVP_AEAD_CTX; Output: PByte; Nonce: PByte; NonceLen: SizeInt; Input: PByte;
  Len: SizeInt; AD: PByte; ADLen: SizeInt);
begin
  if Ctx.Aead = TEVP_AEAD.chacha20_poly1305 then
  begin
    { the message starts with block 1 }
    CRYPTO_chacha_20(Output, Input, Len, @Ctx.ChaChaKey, Nonce, 1);
    calc_tag(Output + Len, @Ctx.ChaChaKey, Nonce, AD, ADLen, Output, Len);
  end
  else
    CRYPTO_gcm128_encrypt(Ctx.Gcm, Nonce, NonceLen, AD, ADLen, Input, Output, Len, Output + Len);
end;

function EVP_AEAD_CTX_open(const Ctx: TEVP_AEAD_CTX; Output: PByte; Nonce: PByte; NonceLen: SizeInt; Input: PByte;
  Len: SizeInt; AD: PByte; ADLen: SizeInt): Boolean;
var
  Tag, Given: array[0..EVP_AEAD_TAG_LEN - 1] of Byte;
begin
  Result := False;
  Dec(Len, EVP_AEAD_TAG_LEN);
  if Len < 0 then Exit;
  Move(Input[Len], Given, SizeOf(Given));
  if Ctx.Aead = TEVP_AEAD.chacha20_poly1305 then
  begin
    calc_tag(@Tag, @Ctx.ChaChaKey, Nonce, AD, ADLen, Input, Len);
    Result := CRYPTO_memcmp(@Tag, @Given, SizeOf(Tag)) = 0;
    if Result then CRYPTO_chacha_20(Output, Input, Len, @Ctx.ChaChaKey, Nonce, 1);
  end
  else
  begin
    CRYPTO_gcm128_decrypt(Ctx.Gcm, Nonce, NonceLen, AD, ADLen, Input, Output, Len, @Tag);
    Result := CRYPTO_memcmp(@Tag, @Given, SizeOf(Tag)) = 0;
  end;
  if not Result then FillChar(Output^, Len, 0);
end;

end.
