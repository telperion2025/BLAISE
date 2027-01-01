{ boringssl.internal - small things that every cipher here needs: numbers in and
  out of bytes, and comparing without telling by the time it takes what was
  compared. After crypto/internal.h, crypto/mem.cc and include/openssl/mem.h of
  BoringSSL at the commit in versions.sh. Copyright 1995-2016 The OpenSSL Project
  Authors, Copyright 2014 The BoringSSL Authors; Pascal version copyright (c)
  2026 Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  About time that tells secrets. Whoever watches how long a program takes, or
  which lines of the processor's cache it touches, can learn a key if the
  program branches on the key's bits or uses them as an index into a table. So
  code that handles secrets here does neither: it makes a mask, all ones or all
  zeros, out of the condition, and takes one value or the other with "and" and
  "or". Free Pascal does not turn such masks back into branches.

  What is different here:
  - A size is a SizeInt, and bytes are PByte, or a RawByteString where a caller
    puts messages together.
  - Of the many functions for masks, only the ones for 32 and 8 bits. }
unit boringssl.internal;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

{ numbers that stand in bytes, the lowest byte first (_le) or the highest (_be) }
function CRYPTO_load_u16_be(P: PByte): Word; inline;
function CRYPTO_load_u32_le(P: PByte): LongWord; inline;
function CRYPTO_load_u32_be(P: PByte): LongWord; inline;
function CRYPTO_load_u64_le(P: PByte): QWord; inline;
function CRYPTO_load_u64_be(P: PByte): QWord; inline;
procedure CRYPTO_store_u16_be(P: PByte; V: Word); inline;
procedure CRYPTO_store_u32_le(P: PByte; V: LongWord); inline;
procedure CRYPTO_store_u32_be(P: PByte; V: LongWord); inline;
procedure CRYPTO_store_u64_le(P: PByte; V: QWord); inline;
procedure CRYPTO_store_u64_be(P: PByte; V: QWord); inline;

{ Conditions as masks: $FFFFFFFF for true and 0 for false, without a branch. }
function constant_time_msb_w(A: LongWord): LongWord; inline;
function constant_time_is_zero_w(A: LongWord): LongWord; inline;
function constant_time_eq_w(A, B: LongWord): LongWord; inline;
function constant_time_lt_w(A, B: LongWord): LongWord; inline;
function constant_time_ge_w(A, B: LongWord): LongWord; inline;
{ A where the mask is ones, B where it is zeros }
function constant_time_select_w(Mask, A, B: LongWord): LongWord; inline;
function constant_time_select_8(Mask, A, B: Byte): Byte; inline;

{ 0 if the bytes are the same. It always looks at all of them, so the time does
  not say where the first difference is: a forged checksum could otherwise be
  found byte by byte. }
function CRYPTO_memcmp(A, B: Pointer; Len: SizeInt): LongInt;

{ Wipes a secret that is no longer needed. It is not inlined, so the compiler
  cannot see that nobody reads the memory afterwards and leave it out. }
procedure OPENSSL_cleanse(P: Pointer; Len: SizeInt);

{ A string of bytes with its address: nil would do for an empty one, but every
  function here also takes the address of nothing. }
function BytesOf(P: Pointer; Len: SizeInt): RawByteString;

implementation

function CRYPTO_load_u16_be(P: PByte): Word;
begin
  Result := P[0] shl 8 or P[1];
end;

function CRYPTO_load_u32_le(P: PByte): LongWord;
begin
  Result := LEtoN(unaligned(PLongWord(P)^));
end;

function CRYPTO_load_u32_be(P: PByte): LongWord;
begin
  Result := BEtoN(unaligned(PLongWord(P)^));
end;

function CRYPTO_load_u64_le(P: PByte): QWord;
begin
  Result := LEtoN(unaligned(PQWord(P)^));
end;

function CRYPTO_load_u64_be(P: PByte): QWord;
begin
  Result := BEtoN(unaligned(PQWord(P)^));
end;

procedure CRYPTO_store_u16_be(P: PByte; V: Word);
begin
  P[0] := V shr 8;
  P[1] := Byte(V);
end;

procedure CRYPTO_store_u32_le(P: PByte; V: LongWord);
begin
  unaligned(PLongWord(P)^) := NtoLE(V);
end;

procedure CRYPTO_store_u32_be(P: PByte; V: LongWord);
begin
  unaligned(PLongWord(P)^) := NtoBE(V);
end;

procedure CRYPTO_store_u64_le(P: PByte; V: QWord);
begin
  unaligned(PQWord(P)^) := NtoLE(V);
end;

procedure CRYPTO_store_u64_be(P: PByte; V: QWord);
begin
  unaligned(PQWord(P)^) := NtoBE(V);
end;

{ the highest bit of A, copied into all bits }
function constant_time_msb_w(A: LongWord): LongWord;
begin
  Result := LongWord(0) - (A shr 31);
end;

{ A - 1 has the highest bit where A has not only if A is 0 }
function constant_time_is_zero_w(A: LongWord): LongWord;
begin
  Result := constant_time_msb_w(not A and (A - 1));
end;

function constant_time_eq_w(A, B: LongWord): LongWord;
begin
  Result := constant_time_is_zero_w(A xor B);
end;

{ The highest bit of A - B says whether A is less, unless the subtraction went
  over the end of the range. The original proves this formula for all cases. }
function constant_time_lt_w(A, B: LongWord): LongWord;
begin
  Result := constant_time_msb_w(A xor ((A xor B) or ((A - B) xor A)));
end;

function constant_time_ge_w(A, B: LongWord): LongWord;
begin
  Result := not constant_time_lt_w(A, B);
end;

function constant_time_select_w(Mask, A, B: LongWord): LongWord;
begin
  Result := (Mask and A) or (not Mask and B);
end;

function constant_time_select_8(Mask, A, B: Byte): Byte;
begin
  Result := (Mask and A) or (not Mask and B);
end;

function CRYPTO_memcmp(A, B: Pointer; Len: SizeInt): LongInt;
var
  I: SizeInt;
  X: Byte;
begin
  { every bit in which any two bytes differ is gathered in X }
  X := 0;
  for I := 0 to Len - 1 do X := X or (PByte(A)[I] xor PByte(B)[I]);
  Result := X;
end;

procedure OPENSSL_cleanse(P: Pointer; Len: SizeInt);
begin
  if Len > 0 then FillChar(P^, Len, 0);
end;

function BytesOf(P: Pointer; Len: SizeInt): RawByteString;
begin
  SetLength(Result, Len);
  if Len > 0 then Move(P^, Pointer(Result)^, Len);
end;

end.
