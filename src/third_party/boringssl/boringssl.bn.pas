{ boringssl.bn - arithmetic with numbers of hundreds or thousands of bits, modulo
  an odd number: what RSA and the curves are made of. After
  crypto/fipsmodule/bn/generic.cc.inc, montgomery.cc.inc, montgomery_inv.cc.inc,
  bytes.cc.inc and add.cc.inc of BoringSSL at the commit in versions.sh.
  Copyright 1995-2016 The OpenSSL Project Authors, Copyright 2014-2017 The
  BoringSSL Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache
  License 2.0, see licences/apache-2.0.txt.

  A number is a row of words, the lowest first, whose length the caller knows.
  Nothing here looks at how large a number really is, so the time depends on the
  length only.

  Montgomery's way. To find a product modulo N one would divide by N, which is
  slow, and whose time tells things. If every number X is kept as X * R mod N,
  where R is 2 to the power of the row's bits, it can be done otherwise: a
  multiple of N is added to the product so that its lower half becomes 0, and
  the upper half is the result. That multiple is found with N0, the word that
  gives -1 when multiplied by N's lowest word. RR, which is R * R mod N, takes
  a number into this form, and multiplying by a plain 1 takes it out again.

  What is different here:
  - A word has 32 bits on every processor, since Pascal has no product of 128
    bits. The original has 64 where it can, and is about three times as fast
    without its assembly.
  - No BIGNUM that grows as it needs, and no signs. }
unit boringssl.bn;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

const
  { 8,192 bits, more than RSA may have here }
  BN_MONT_MAX_WORDS = 256;

{ R := R + A * W and R := A + B and R := A - B over Num words; the result is what
  is carried out of, or borrowed for, the highest word. }
function bn_mul_add_words(R, A: PLongWord; Num: SizeInt; W: LongWord): LongWord;
function bn_add_words(R, A, B: PLongWord; Num: SizeInt): LongWord;
function bn_sub_words(R, A, B: PLongWord; Num: SizeInt): LongWord;
{ A where Mask is ones, B where it is zeros }
procedure bn_select_words(R: PLongWord; Mask: LongWord; A, B: PLongWord; Num: SizeInt);
{ Subtracts M from Carry:A if that is not less than M. It must be less than 2 * M. }
procedure bn_reduce_once(R, A: PLongWord; Carry: LongWord; M: PLongWord; Num: SizeInt);
{ sums and differences modulo M of numbers below M }
procedure bn_mod_add_words(R, A, B, M: PLongWord; Num: SizeInt);
procedure bn_mod_sub_words(R, A, B, M: PLongWord; Num: SizeInt);
{ 0 if all words are, and something else otherwise }
function bn_or_words(A: PLongWord; Num: SizeInt): LongWord;
{ True if A < B, in the same time for all }
function bn_less_than_words(A, B: PLongWord; Num: SizeInt): Boolean;
{ bit Bit, and 0 beyond the end }
function bn_is_bit_set_words(A: PLongWord; Num: SizeInt; Bit: LongInt): LongWord; inline;
{ how many bits there are up to the highest one that is set. Not for secrets. }
function bn_num_bits_words(A: PLongWord; Num: SizeInt): LongInt;

{ from and to bytes, the highest first. What does not fit is lost. }
procedure bn_big_endian_to_words(R: PLongWord; Num: SizeInt; Input: PByte; Len: SizeInt);
procedure bn_words_to_big_endian(Output: PByte; Len: SizeInt; A: PLongWord; Num: SizeInt);

{ -1 / N modulo 2^32, for the lowest word of an odd N }
function bn_mont_n0(N: LongWord): LongWord;
{ R * R modulo N }
procedure bn_mont_rr(RR, N: PLongWord; N0: LongWord; Num: SizeInt);
{ R := A * B / R modulo N, for A and B below N. R may be A or B. }
procedure bn_mul_mont(R, A, B, N: PLongWord; N0: LongWord; Num: SizeInt);

implementation

uses boringssl.internal;

function bn_mul_add_words(R, A: PLongWord; Num: SizeInt; W: LongWord): LongWord;
var
  T: QWord;
  Carry: LongWord;
begin
  { the largest product and two words more just fit into 64 bits }
  Carry := 0;
  while Num > 0 do
  begin
    T := QWord(A^) * W + R^ + Carry;
    R^ := LongWord(T);
    Carry := T shr 32;
    Inc(A);
    Inc(R);
    Dec(Num);
  end;
  Result := Carry;
end;

function bn_add_words(R, A, B: PLongWord; Num: SizeInt): LongWord;
var
  T: QWord;
  I: SizeInt;
begin
  T := 0;
  for I := 0 to Num - 1 do
  begin
    T := QWord(A[I]) + B[I] + T;
    R[I] := LongWord(T);
    T := T shr 32;
  end;
  Result := LongWord(T);
end;

function bn_sub_words(R, A, B: PLongWord; Num: SizeInt): LongWord;
var
  T: QWord;
  I: SizeInt;
begin
  T := 0;
  for I := 0 to Num - 1 do
  begin
    T := QWord(A[I]) - B[I] - T;
    R[I] := LongWord(T);
    { a negative number has ones above, and one of them is the borrow }
    T := T shr 63;
  end;
  Result := LongWord(T);
end;

procedure bn_select_words(R: PLongWord; Mask: LongWord; A, B: PLongWord; Num: SizeInt);
var
  I: SizeInt;
begin
  for I := 0 to Num - 1 do R[I] := (A[I] and Mask) or (B[I] and not Mask);
end;

procedure bn_reduce_once(R, A: PLongWord; Carry: LongWord; M: PLongWord; Num: SizeInt);
var
  Tmp: array[0..BN_MONT_MAX_WORDS - 1] of LongWord;
begin
  { The subtraction is always made. Carry - borrow is 0 if it was right to, and all
    ones if A was less than M. }
  Carry := Carry - bn_sub_words(@Tmp, A, M, Num);
  bn_select_words(R, Carry, A, @Tmp, Num);
end;

procedure bn_mod_add_words(R, A, B, M: PLongWord; Num: SizeInt);
var
  Sum: array[0..BN_MONT_MAX_WORDS - 1] of LongWord;
  Carry: LongWord;
begin
  Carry := bn_add_words(@Sum, A, B, Num);
  bn_reduce_once(R, @Sum, Carry, M, Num);
end;

procedure bn_mod_sub_words(R, A, B, M: PLongWord; Num: SizeInt);
var
  T: QWord;
  Mask: LongWord;
  I: SizeInt;
begin
  { M comes back if the difference is negative }
  Mask := LongWord(0) - bn_sub_words(R, A, B, Num);
  T := 0;
  for I := 0 to Num - 1 do
  begin
    T := QWord(R[I]) + (M[I] and Mask) + T;
    R[I] := LongWord(T);
    T := T shr 32;
  end;
end;

function bn_or_words(A: PLongWord; Num: SizeInt): LongWord;
var
  I: SizeInt;
begin
  Result := 0;
  for I := 0 to Num - 1 do Result := Result or A[I];
end;

function bn_less_than_words(A, B: PLongWord; Num: SizeInt): Boolean;
var
  T: QWord;
  I: SizeInt;
begin
  T := 0;
  for I := 0 to Num - 1 do T := (QWord(A[I]) - B[I] - T) shr 63;
  Result := T <> 0;
end;

function bn_is_bit_set_words(A: PLongWord; Num: SizeInt; Bit: LongInt): LongWord;
begin
  if Bit shr 5 >= Num then Result := 0 else Result := (A[Bit shr 5] shr (Bit and 31)) and 1;
end;

function bn_num_bits_words(A: PLongWord; Num: SizeInt): LongInt;
begin
  while (Num > 0) and (A[Num - 1] = 0) do Dec(Num);
  if Num = 0 then Result := 0 else Result := 32 * (Num - 1) + LongInt(BsrDWord(A[Num - 1])) + 1;
end;

procedure bn_big_endian_to_words(R: PLongWord; Num: SizeInt; Input: PByte; Len: SizeInt);
var
  I: SizeInt;
begin
  for I := 0 to Num - 1 do R[I] := 0;
  I := 0;
  while (Len > 0) and (I < 4 * Num) do
  begin
    Dec(Len);
    R[I shr 2] := R[I shr 2] or LongWord(Input[Len]) shl (8 * (I and 3));
    Inc(I);
  end;
end;

procedure bn_words_to_big_endian(Output: PByte; Len: SizeInt; A: PLongWord; Num: SizeInt);
var
  I: SizeInt;
begin
  for I := 0 to Len - 1 do
    if I < 4 * Num then
      Output[Len - 1 - I] := Byte(A[I shr 2] shr (8 * (I and 3)))
    else
      Output[Len - 1 - I] := 0;
end;

{ If R is -1 / N modulo some power of 2, then R * (R * N + 2) is that modulo the
  square of it. -N is right modulo 8 for every odd N, so four steps are enough. }
function bn_mont_n0(N: LongWord): LongWord;
var
  I: LongInt;
begin
  Result := LongWord(0) - N;
  for I := 1 to 4 do Result := Result * (Result * N + 2);
end;

{ After bn_mont_ctx_set_RR_consttime. It starts with the highest power of 2 below N
  and doubles until it has R * 2^Num. Then each squaring in Montgomery's way
  doubles the Num: after five there are 32 * Num, which is R * R. }
procedure bn_mont_rr(RR, N: PLongWord; N0: LongWord; Num: SizeInt);
var
  Bits, I: LongInt;
begin
  for I := 0 to Num - 1 do RR[I] := 0;
  Bits := bn_num_bits_words(N, Num);
  RR[(Bits - 1) shr 5] := LongWord(1) shl ((Bits - 1) and 31);
  for I := Bits - 1 to 32 * Num + Num - 1 do bn_mod_add_words(RR, RR, RR, N, Num);
  for I := 1 to 5 do bn_mul_mont(RR, RR, RR, N, N0, Num);
end;

{ One word of B at a time: A times that word is added, and then the multiple of N
  that makes the lowest word 0, which is dropped by going on one word higher. }
procedure bn_mul_mont(R, A, B, N: PLongWord; N0: LongWord; Num: SizeInt);
var
  T: array[0..2 * BN_MONT_MAX_WORDS - 1] of LongWord;
  P: PLongWord;
  Product, Reduced: QWord;
  Sum: QWord;
  W, M: LongWord;
  I, J: SizeInt;
begin
  P := @T;
  for I := 0 to Num - 1 do P[I] := 0;
  { what is carried above the highest word }
  Sum := 0;
  for I := 0 to Num - 1 do
  begin
    { Both are done in one go, with a carry for each. M must be known first. }
    W := B[I];
    Product := QWord(A[0]) * W + P[0];
    M := LongWord(Product) * N0;
    Reduced := (QWord(N[0]) * M + LongWord(Product)) shr 32;
    Product := Product shr 32;
    for J := 1 to Num - 1 do
    begin
      Product := QWord(A[J]) * W + P[J] + Product;
      Reduced := QWord(N[J]) * M + LongWord(Product) + Reduced;
      P[J] := LongWord(Reduced);
      Product := Product shr 32;
      Reduced := Reduced shr 32;
    end;
    Sum := Sum + Product + Reduced;
    P[Num] := LongWord(Sum);
    Sum := Sum shr 32;
    Inc(P);
  end;
  bn_reduce_once(R, P, LongWord(Sum), N, Num);
end;

end.
