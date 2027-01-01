{ boringssl.mlkem - ML-KEM-768, an exchange of secrets that is also safe from the
  quantum computers that may come one day, and SHA-3, of which it is made. After
  crypto/fipsmodule/mlkem/mlkem.cc.inc and crypto/fipsmodule/keccak/keccak.cc.inc
  of BoringSSL at the commit in versions.sh. Copyright 2024 and 2022 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0,
  see licences/apache-2.0.txt.

  How it works. One side has a square A of polynomials that all may know, and two
  secret columns of polynomials with tiny coefficients, s and e, and publishes A
  and t = A s + e. Without the tiny error e, s could be calculated from that; with
  it, nobody knows how. The other side does the same with A turned over and adds
  its message to the product with t, each bit as "about 0" or "about half of the
  prime"; whoever knows s can take almost everything away again and see which. A
  polynomial has 256 coefficients modulo 3329.

  Polynomials are multiplied by way of a Fourier transform with whole numbers, the
  "NTT", under which a product of polynomials becomes 128 small products.

  Chrome sends such a key together with one of X25519, since the new one has not
  been tried for as long: see boringssl.ssl_key_share.

  What is different here:
  - Only the size 768, which TLS uses, so its constants are written in.
  - What it says about a public key is kept as numbers, but no private key is ever
    written or read: a key lives for one connection.
  - SHA-3 and SHAKE are here, since nobody else needs them. }
unit boringssl.mlkem;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}{$implicitexceptions off}

interface

const
  MLKEM768_PUBLIC_KEY_BYTES = 1184;
  MLKEM768_CIPHERTEXT_BYTES = 1088;
  MLKEM_SHARED_SECRET_BYTES = 32;
  MLKEM_SEED_BYTES = 64;
  MLKEM_ENCAP_ENTROPY = 32;
  RANK768 = 3;
  DEGREE = 256;

type
  Tboringssl_keccak_config = (sha3_256, sha3_512, shake128, shake256);

  { SHA-3 as it is being made: 25 words, of which the first rate bytes meet the
    message }
  TBORINGSSL_keccak_st = record
    Config: Tboringssl_keccak_config;
    State: array[0..24] of QWord;
    RateBytes, AbsorbOffset, SqueezeOffset: LongInt;
    Squeezing: Boolean;
  end;

  { a polynomial, a column of three, and a square of three by three }
  TMlkemScalar = array[0..DEGREE - 1] of Word;
  TMlkemVector = array[0..RANK768 - 1] of TMlkemScalar;
  TMlkemMatrix = array[0..RANK768 - 1] of TMlkemVector;

  TMLKEM768_public_key = record
    T: TMlkemVector;
    { what A is made from, and the hash of the whole key }
    Rho, PublicKeyHash: array[0..31] of Byte;
    M: TMlkemMatrix;
  end;

  TMLKEM768_private_key = record
    Pub: TMLKEM768_public_key;
    S: TMlkemVector;
    { what comes out if somebody sends nonsense }
    FoFailureSecret: array[0..31] of Byte;
  end;

{ a pair of keys from the system's random numbers, or from 64 given bytes }
procedure MLKEM768_generate_key(OutEncodedPublicKey: PByte; out Priv: TMLKEM768_private_key);
procedure MLKEM768_generate_key_external_seed(OutEncodedPublicKey: PByte; out Priv: TMLKEM768_private_key; Seed: PByte);
{ False if a coefficient is 3329 or more }
function MLKEM768_parse_public_key(out Pub: TMLKEM768_public_key; Input: PByte; Len: SizeInt): Boolean;
{ A new secret, and the 1,088 bytes from which the owner of the key gets it. This is
  the server's part, and the tests'. }
procedure MLKEM768_encap_external_entropy(OutCiphertext, OutSharedSecret: PByte; const Pub: TMLKEM768_public_key;
  Entropy: PByte);
{ The secret from the other side's bytes. False only if there are not 1,088 of them.
  Bytes that nobody made properly give a secret that nobody has, and no hint. }
function MLKEM768_decap(OutSharedSecret, Ciphertext: PByte; CiphertextLen: SizeInt;
  const Priv: TMLKEM768_private_key): Boolean;

{ SHA-3: everything goes in with absorb, then everything comes out with squeeze }
procedure BORINGSSL_keccak_init(out Ctx: TBORINGSSL_keccak_st; Config: Tboringssl_keccak_config);
procedure BORINGSSL_keccak_absorb(var Ctx: TBORINGSSL_keccak_st; Input: PByte; Len: SizeInt);
procedure BORINGSSL_keccak_squeeze(var Ctx: TBORINGSSL_keccak_st; Output: PByte; Len: SizeInt);
procedure BORINGSSL_keccak(Output: PByte; OutLen: SizeInt; Input: PByte; Len: SizeInt;
  Config: Tboringssl_keccak_config);

implementation

uses blaise.platform, boringssl.internal;

{ --- SHA-3 --- }

{ 24 rounds over a square of 5 by 5 words of 64 bits. The steps have Greek names:
  theta adds two columns to each, rho rotates each word and pi moves it elsewhere,
  chi is the only one that is not linear, and iota breaks the symmetry. }
procedure keccak_f(var State: array of QWord);
const
  kRoundConstants: array[0..23] of QWord = (
    QWord($0000000000000001), QWord($0000000000008082), QWord($800000000000808A), QWord($8000000080008000),
    QWord($000000000000808B), QWord($0000000080000001), QWord($8000000080008081), QWord($8000000000008009),
    QWord($000000000000008A), QWord($0000000000000088), QWord($0000000080008009), QWord($000000008000000A),
    QWord($000000008000808B), QWord($800000000000008B), QWord($8000000000008089), QWord($8000000000008003),
    QWord($8000000000008002), QWord($8000000000000080), QWord($000000000000800A), QWord($800000008000000A),
    QWord($8000000080008081), QWord($8000000000008080), QWord($0000000080000001), QWord($8000000080008008));
  { the way of the 24 words that pi moves in one circle, and how far rho turns
    each }
  kIndexes: array[0..23] of Byte = (10, 7, 11, 17, 18, 3, 5, 16, 8, 21, 24, 4, 15, 23, 19, 13, 12, 2, 20, 14, 22,
    9, 6, 1);
  kRotations: array[0..23] of Byte = (1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 2, 14, 27, 41, 56, 8, 25, 43, 62, 18, 39, 61,
    20, 44);
var
  C0, C1, C2, C3, C4, D, Prev, Next: QWord;
  P: PQWord;
  Round, I: LongInt;
begin
  P := @State[0];
  for Round := 0 to 23 do
  begin
    { theta }
    C0 := P[0] xor P[5] xor P[10] xor P[15] xor P[20];
    C1 := P[1] xor P[6] xor P[11] xor P[16] xor P[21];
    C2 := P[2] xor P[7] xor P[12] xor P[17] xor P[22];
    C3 := P[3] xor P[8] xor P[13] xor P[18] xor P[23];
    C4 := P[4] xor P[9] xor P[14] xor P[19] xor P[24];
    D := C4 xor RolQWord(C1, 1);
    for I := 0 to 4 do P[5 * I] := P[5 * I] xor D;
    D := C0 xor RolQWord(C2, 1);
    for I := 0 to 4 do P[5 * I + 1] := P[5 * I + 1] xor D;
    D := C1 xor RolQWord(C3, 1);
    for I := 0 to 4 do P[5 * I + 2] := P[5 * I + 2] xor D;
    D := C2 xor RolQWord(C4, 1);
    for I := 0 to 4 do P[5 * I + 3] := P[5 * I + 3] xor D;
    D := C3 xor RolQWord(C0, 1);
    for I := 0 to 4 do P[5 * I + 4] := P[5 * I + 4] xor D;
    { rho and pi }
    Prev := P[1];
    for I := 0 to 23 do
    begin
      Next := P[kIndexes[I]];
      P[kIndexes[I]] := RolQWord(Prev, kRotations[I]);
      Prev := Next;
    end;
    { chi, along the rows }
    I := 0;
    while I < 25 do
    begin
      C0 := P[I]; C1 := P[I + 1]; C2 := P[I + 2]; C3 := P[I + 3]; C4 := P[I + 4];
      P[I] := C0 xor (not C1 and C2);
      P[I + 1] := C1 xor (not C2 and C3);
      P[I + 2] := C2 xor (not C3 and C4);
      P[I + 3] := C3 xor (not C4 and C0);
      P[I + 4] := C4 xor (not C0 and C1);
      Inc(I, 5);
    end;
    { iota }
    P[0] := P[0] xor kRoundConstants[Round];
  end;
end;

{ The more bytes meet the message in each round, the faster and the weaker it is. }
procedure BORINGSSL_keccak_init(out Ctx: TBORINGSSL_keccak_st; Config: Tboringssl_keccak_config);
const
  kRate: array[Tboringssl_keccak_config] of LongInt = (136, 72, 168, 136);
begin
  FillChar(Ctx, SizeOf(Ctx), 0);
  Ctx.Config := Config;
  Ctx.RateBytes := kRate[Config];
end;

{ a byte of the state, counted from the lowest of each word }
procedure XorByte(var Ctx: TBORINGSSL_keccak_st; At: LongInt; B: Byte); inline;
begin
  Ctx.State[At shr 3] := Ctx.State[At shr 3] xor (QWord(B) shl (8 * (At and 7)));
end;

procedure BORINGSSL_keccak_absorb(var Ctx: TBORINGSSL_keccak_st; Input: PByte; Len: SizeInt);
begin
  while Len > 0 do
  begin
    if (Ctx.AbsorbOffset and 7 = 0) and (Len >= 8) then
    begin
      Ctx.State[Ctx.AbsorbOffset shr 3] := Ctx.State[Ctx.AbsorbOffset shr 3] xor CRYPTO_load_u64_le(Input);
      Inc(Ctx.AbsorbOffset, 8);
      Inc(Input, 8);
      Dec(Len, 8);
    end
    else
    begin
      XorByte(Ctx, Ctx.AbsorbOffset, Input^);
      Inc(Ctx.AbsorbOffset);
      Inc(Input);
      Dec(Len);
    end;
    if Ctx.AbsorbOffset = Ctx.RateBytes then
    begin
      keccak_f(Ctx.State);
      Ctx.AbsorbOffset := 0;
    end;
  end;
end;

{ The end of the message: some bits that tell SHA-3 and SHAKE apart, and a one in
  the last place. }
procedure keccak_finalize(var Ctx: TBORINGSSL_keccak_st);
begin
  if Ctx.Config in [Tboringssl_keccak_config.shake128, Tboringssl_keccak_config.shake256] then
    XorByte(Ctx, Ctx.AbsorbOffset, $1F)
  else
    XorByte(Ctx, Ctx.AbsorbOffset, $06);
  XorByte(Ctx, Ctx.RateBytes - 1, $80);
  keccak_f(Ctx.State);
end;

procedure BORINGSSL_keccak_squeeze(var Ctx: TBORINGSSL_keccak_st; Output: PByte; Len: SizeInt);
begin
  if not Ctx.Squeezing then
  begin
    keccak_finalize(Ctx);
    Ctx.Squeezing := True;
  end;
  while Len > 0 do
  begin
    { The next bytes are only made once they are wanted. }
    if Ctx.SqueezeOffset = Ctx.RateBytes then
    begin
      keccak_f(Ctx.State);
      Ctx.SqueezeOffset := 0;
    end;
    Output^ := Byte(Ctx.State[Ctx.SqueezeOffset shr 3] shr (8 * (Ctx.SqueezeOffset and 7)));
    Inc(Ctx.SqueezeOffset);
    Inc(Output);
    Dec(Len);
  end;
end;

procedure BORINGSSL_keccak(Output: PByte; OutLen: SizeInt; Input: PByte; Len: SizeInt;
  Config: Tboringssl_keccak_config);
var
  St: TBORINGSSL_keccak_st;
begin
  BORINGSSL_keccak_init(St, Config);
  BORINGSSL_keccak_absorb(St, Input, Len);
  BORINGSSL_keccak_squeeze(St, Output, OutLen);
end;

{ --- the names that the standard, FIPS 203, has for them --- }

procedure hash_h(Output, Input: PByte; Len: SizeInt);
begin
  BORINGSSL_keccak(Output, 32, Input, Len, Tboringssl_keccak_config.sha3_256);
end;

procedure hash_g(Output, Input: PByte; Len: SizeInt);
begin
  BORINGSSL_keccak(Output, 64, Input, Len, Tboringssl_keccak_config.sha3_512);
end;

{ --- numbers modulo 3329 --- }

const
  { 2^24 / 3329, to divide by multiplying }
  kBarrettMultiplier = 5039;
  kBarrettShift = 24;
  kPrime = 3329;
  kHalfPrime = (kPrime - 1) div 2;
  { 1 / 128 modulo the prime }
  kInverseDegree = 3303;
  { how many bits a coefficient keeps of the two parts of a message }
  kDU768 = 10;
  kDV768 = 4;
  kEncodedVectorSize = 12 * DEGREE div 8 * RANK768;
  kCompressedVectorSize = kDU768 * RANK768 * DEGREE div 8;

var
  { Powers of 17, a number whose first power that is 1 is the 256th: 17 to the
    power of I with its seven bits turned round, 1 / that, and 17 to the power of
    2 * that + 1. Made when the program starts. }
  kNTTRoots, kInverseNTTRoots, kModRoots: array[0..127] of Word;

{ X modulo the prime, if X is less than twice the prime }
function reduce_once(X: Word): Word; inline;
var
  Subtracted, Mask: Word;
begin
  Subtracted := X - kPrime;
  { ones if that was too much }
  Mask := Word(0) - (Subtracted shr 15);
  Result := (Mask and X) or (not Mask and Subtracted);
end;

{ X modulo the prime, for X up to the prime's square twice. A division would take
  another time for other numbers, so this multiplies. }
function reduce(X: LongWord): Word; inline;
begin
  Result := reduce_once(X - LongWord((QWord(X) * kBarrettMultiplier) shr kBarrettShift) * kPrime);
end;

{ The transform. In step S there are S groups, each of which is halved: a pair of
  coefficients becomes even + root * odd and even - root * odd. }
procedure scalar_ntt(var S: TMlkemScalar);
var
  Step, Offset, K, I, J: LongInt;
  StepRoot: LongWord;
  Odd, Even: Word;
begin
  Step := 1;
  Offset := 128;
  while Offset >= 2 do
  begin
    K := 0;
    for I := 0 to Step - 1 do
    begin
      StepRoot := kNTTRoots[I + Step];
      for J := K to K + Offset - 1 do
      begin
        Odd := reduce(StepRoot * S[J + Offset]);
        Even := S[J];
        S[J] := reduce_once(Odd + Even);
        S[J + Offset] := reduce_once(Even - Odd + kPrime);
      end;
      Inc(K, 2 * Offset);
    end;
    Step := Step * 2;
    Offset := Offset div 2;
  end;
end;

{ and back }
procedure scalar_inverse_ntt(var S: TMlkemScalar);
var
  Step, Offset, K, I, J: LongInt;
  StepRoot: LongWord;
  Odd, Even: Word;
begin
  Step := 64;
  Offset := 2;
  while Step >= 1 do
  begin
    K := 0;
    for I := 0 to Step - 1 do
    begin
      StepRoot := kInverseNTTRoots[I + Step];
      for J := K to K + Offset - 1 do
      begin
        Odd := S[J + Offset];
        Even := S[J];
        S[J] := reduce_once(Odd + Even);
        S[J + Offset] := reduce(StepRoot * LongWord(Even - Odd + kPrime));
      end;
      Inc(K, 2 * Offset);
    end;
    Step := Step div 2;
    Offset := Offset * 2;
  end;
  for I := 0 to DEGREE - 1 do S[I] := reduce(LongWord(S[I]) * kInverseDegree);
end;

procedure vector_ntt(var A: TMlkemVector);
var
  I: LongInt;
begin
  for I := 0 to RANK768 - 1 do scalar_ntt(A[I]);
end;

procedure scalar_add(var Lhs: TMlkemScalar; const Rhs: TMlkemScalar);
var
  I: LongInt;
begin
  for I := 0 to DEGREE - 1 do Lhs[I] := reduce_once(Lhs[I] + Rhs[I]);
end;

procedure scalar_sub(var Lhs: TMlkemScalar; const Rhs: TMlkemScalar);
var
  I: LongInt;
begin
  for I := 0 to DEGREE - 1 do Lhs[I] := reduce_once(Lhs[I] - Rhs[I] + kPrime);
end;

{ The product under the transform: 128 products of two polynomials a + b x, each
  modulo x^2 minus a root of its own. It works like complex numbers, and that is
  what the names are from. }
procedure scalar_mult(out Output: TMlkemScalar; const Lhs, Rhs: TMlkemScalar);
var
  I: LongInt;
  RealReal, ImgImg, RealImg, ImgReal: LongWord;
begin
  for I := 0 to DEGREE div 2 - 1 do
  begin
    RealReal := LongWord(Lhs[2 * I]) * Rhs[2 * I];
    ImgImg := LongWord(Lhs[2 * I + 1]) * Rhs[2 * I + 1];
    RealImg := LongWord(Lhs[2 * I]) * Rhs[2 * I + 1];
    ImgReal := LongWord(Lhs[2 * I + 1]) * Rhs[2 * I];
    Output[2 * I] := reduce(RealReal + LongWord(reduce(ImgImg)) * kModRoots[I]);
    Output[2 * I + 1] := reduce(ImgReal + RealImg);
  end;
end;

procedure vector_add(var Lhs: TMlkemVector; const Rhs: TMlkemVector);
var
  I: LongInt;
begin
  for I := 0 to RANK768 - 1 do scalar_add(Lhs[I], Rhs[I]);
end;

{ the square times the column; Transpose: the square turned over }
procedure matrix_mult(out Output: TMlkemVector; const M: TMlkemMatrix; const A: TMlkemVector; Transpose: Boolean);
var
  I, J: LongInt;
  Product: TMlkemScalar;
begin
  FillChar(Output, SizeOf(Output), 0);
  for I := 0 to RANK768 - 1 do
    for J := 0 to RANK768 - 1 do
    begin
      if Transpose then scalar_mult(Product, M[J][I], A[J]) else scalar_mult(Product, M[I][J], A[J]);
      scalar_add(Output[I], Product);
    end;
end;

procedure scalar_inner_product(out Output: TMlkemScalar; const Lhs, Rhs: TMlkemVector);
var
  I: LongInt;
  Product: TMlkemScalar;
begin
  FillChar(Output, SizeOf(Output), 0);
  for I := 0 to RANK768 - 1 do
  begin
    scalar_mult(Product, Lhs[I], Rhs[I]);
    scalar_add(Output, Product);
  end;
end;

{ Even random coefficients: twelve bits at a time, and those that are 3329 or more
  are thrown away. How long that takes tells nothing, as everybody knows A. }
procedure scalar_from_keccak_vartime(out Output: TMlkemScalar; var Ctx: TBORINGSSL_keccak_st);
var
  Block: array[0..167] of Byte;
  Done, I, D1, D2: LongInt;
begin
  Done := 0;
  while Done < DEGREE do
  begin
    BORINGSSL_keccak_squeeze(Ctx, @Block, SizeOf(Block));
    I := 0;
    while (I < 168) and (Done < DEGREE) do
    begin
      D1 := Block[I] + 256 * (Block[I + 1] and 15);
      D2 := Block[I + 1] shr 4 + 16 * Block[I + 2];
      if D1 < kPrime then
      begin
        Output[Done] := D1;
        Inc(Done);
      end;
      if (D2 < kPrime) and (Done < DEGREE) then
      begin
        Output[Done] := D2;
        Inc(Done);
      end;
      Inc(I, 3);
    end;
  end;
end;

{ Tiny random coefficients: two bits minus two bits, so from -2 to 2, and 0 most
  often. These are the secrets. }
procedure scalar_centered_binomial_distribution_eta_2_with_prf(out Output: TMlkemScalar; Input: PByte);
var
  Entropy: array[0..127] of Byte;
  I: LongInt;
  Bits: LongWord;
  Value, Mask: Word;
begin
  BORINGSSL_keccak(@Entropy, SizeOf(Entropy), Input, 33, Tboringssl_keccak_config.shake256);
  for I := 0 to DEGREE - 1 do
  begin
    Bits := Entropy[I shr 1] shr (4 * (I and 1));
    Value := (Bits and 1) + ((Bits shr 1) and 1) - ((Bits shr 2) and 1) - ((Bits shr 3) and 1);
    { a negative one gets the prime added }
    Mask := Word(0) - (Value shr 15);
    Output[I] := Value + (kPrime and Mask);
  end;
  OPENSSL_cleanse(@Entropy, SizeOf(Entropy));
end;

{ a column of them; each polynomial has a number of its own, which Counter gives }
procedure vector_generate_secret_eta_2(out Output: TMlkemVector; var Counter: Byte; Seed: PByte);
var
  Input: array[0..32] of Byte;
  I: LongInt;
begin
  Move(Seed^, Input, 32);
  for I := 0 to RANK768 - 1 do
  begin
    Input[32] := Counter;
    Inc(Counter);
    scalar_centered_binomial_distribution_eta_2_with_prf(Output[I], @Input);
  end;
  OPENSSL_cleanse(@Input, SizeOf(Input));
end;

{ the square A, from 32 bytes that everybody knows }
procedure matrix_expand(out Output: TMlkemMatrix; Rho: PByte);
var
  Input: array[0..33] of Byte;
  Ctx: TBORINGSSL_keccak_st;
  I, J: LongInt;
begin
  Move(Rho^, Input, 32);
  for I := 0 to RANK768 - 1 do
    for J := 0 to RANK768 - 1 do
    begin
      Input[32] := I;
      Input[33] := J;
      BORINGSSL_keccak_init(Ctx, Tboringssl_keccak_config.shake128);
      BORINGSSL_keccak_absorb(Ctx, @Input, SizeOf(Input));
      scalar_from_keccak_vartime(Output[I][J], Ctx);
    end;
end;

{ --- to and from bytes --- }

{ Coefficients of Bits bits each, end to end, the lowest bit first. One loop, where
  the original has the pattern written out for each number of bits. }
procedure scalar_encode(Output: PByte; const S: TMlkemScalar; Bits: LongInt);
var
  Buffer: LongWord;
  Have, I: LongInt;
begin
  Buffer := 0;
  Have := 0;
  for I := 0 to DEGREE - 1 do
  begin
    Buffer := Buffer or LongWord(S[I]) shl Have;
    Inc(Have, Bits);
    while Have >= 8 do
    begin
      Output^ := Byte(Buffer);
      Inc(Output);
      Buffer := Buffer shr 8;
      Dec(Have, 8);
    end;
  end;
end;

{ False if a coefficient of twelve bits is not below the prime }
function scalar_decode(out S: TMlkemScalar; Input: PByte; Bits: LongInt): Boolean;
var
  Buffer: LongWord;
  Have, I: LongInt;
begin
  Result := True;
  Buffer := 0;
  Have := 0;
  for I := 0 to DEGREE - 1 do
  begin
    while Have < Bits do
    begin
      Buffer := Buffer or LongWord(Input^) shl Have;
      Inc(Input);
      Inc(Have, 8);
    end;
    S[I] := Buffer and (LongWord(1) shl Bits - 1);
    Buffer := Buffer shr Bits;
    Dec(Have, Bits);
    if (Bits = 12) and (S[I] >= kPrime) then Result := False;
  end;
end;

procedure vector_encode(Output: PByte; const A: TMlkemVector; Bits: LongInt);
var
  I: LongInt;
begin
  for I := 0 to RANK768 - 1 do scalar_encode(Output + I * Bits * DEGREE div 8, A[I], Bits);
end;

function vector_decode(out A: TMlkemVector; Input: PByte; Bits: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := True;
  for I := 0 to RANK768 - 1 do
    if not scalar_decode(A[I], Input + I * Bits * DEGREE div 8, Bits) then Result := False;
end;

{ X * 2^Bits / 3329, rounded, modulo 2^Bits: the highest bits of a coefficient, which
  is all that is sent. Again without a division, whose time once gave keys away. }
function compress(X: Word; Bits: LongInt): Word;
var
  Shifted, Quotient, Remainder: LongWord;
begin
  Shifted := LongWord(X) shl Bits;
  Quotient := LongWord((QWord(Shifted) * kBarrettMultiplier) shr kBarrettShift);
  Remainder := Shifted - Quotient * kPrime;
  { the quotient may be one too small, and is to be rounded }
  Inc(Quotient, 1 and constant_time_lt_w(kHalfPrime, Remainder));
  Inc(Quotient, 1 and constant_time_lt_w(kPrime + kHalfPrime, Remainder));
  Result := Quotient and (LongWord(1) shl Bits - 1);
end;

{ and roughly back: X * 3329 / 2^Bits, rounded }
function decompress(X: Word; Bits: LongInt): Word; inline;
var
  Product: LongWord;
begin
  Product := LongWord(X) * kPrime;
  Result := Product shr Bits + (Product and (LongWord(1) shl Bits - 1)) shr (Bits - 1);
end;

procedure scalar_compress(var S: TMlkemScalar; Bits: LongInt);
var
  I: LongInt;
begin
  for I := 0 to DEGREE - 1 do S[I] := compress(S[I], Bits);
end;

procedure scalar_decompress(var S: TMlkemScalar; Bits: LongInt);
var
  I: LongInt;
begin
  for I := 0 to DEGREE - 1 do S[I] := decompress(S[I], Bits);
end;

{ --- the scheme --- }

{ Takes s * u from v. What is left is the message and small errors, and rounding to
  one bit takes those away. }
procedure decrypt_cpa(Output: PByte; const Priv: TMLKEM768_private_key; Ciphertext: PByte);
var
  U: TMlkemVector;
  V, Mask: TMlkemScalar;
  I: LongInt;
begin
  vector_decode(U, Ciphertext, kDU768);
  for I := 0 to RANK768 - 1 do scalar_decompress(U[I], kDU768);
  vector_ntt(U);
  scalar_decode(V, Ciphertext + kCompressedVectorSize, kDV768);
  scalar_decompress(V, kDV768);
  scalar_inner_product(Mask, Priv.S, U);
  scalar_inverse_ntt(Mask);
  scalar_sub(V, Mask);
  scalar_compress(V, 1);
  scalar_encode(Output, V, 1);
end;

{ u = A r + e1, and v = t r + e2 + the message, where all randomness comes from 32
  given bytes: so whoever knows the message can do the same again. }
procedure encrypt_cpa(Output: PByte; const Pub: TMLKEM768_public_key; Message, Randomness: PByte);
var
  Secret, Error, U: TMlkemVector;
  ScalarError, V, ExpandedMessage: TMlkemScalar;
  Input: array[0..32] of Byte;
  Counter: Byte;
  I: LongInt;
begin
  Counter := 0;
  vector_generate_secret_eta_2(Secret, Counter, Randomness);
  vector_ntt(Secret);
  vector_generate_secret_eta_2(Error, Counter, Randomness);
  Move(Randomness^, Input, 32);
  Input[32] := Counter;
  scalar_centered_binomial_distribution_eta_2_with_prf(ScalarError, @Input);
  matrix_mult(U, Pub.M, Secret, False);
  for I := 0 to RANK768 - 1 do scalar_inverse_ntt(U[I]);
  vector_add(U, Error);
  scalar_inner_product(V, Pub.T, Secret);
  scalar_inverse_ntt(V);
  scalar_add(V, ScalarError);
  { a bit becomes 0 or half of the prime }
  scalar_decode(ExpandedMessage, Message, 1);
  scalar_decompress(ExpandedMessage, 1);
  scalar_add(V, ExpandedMessage);
  for I := 0 to RANK768 - 1 do scalar_compress(U[I], kDU768);
  vector_encode(Output, U, kDU768);
  scalar_compress(V, kDV768);
  scalar_encode(Output + kCompressedVectorSize, V, kDV768);
  OPENSSL_cleanse(@Secret, SizeOf(Secret));
end;

procedure MLKEM768_generate_key_external_seed(OutEncodedPublicKey: PByte; out Priv: TMLKEM768_private_key; Seed: PByte);
var
  AugmentedSeed: array[0..32] of Byte;
  Hashed: array[0..63] of Byte;
  Error: TMlkemVector;
  Counter: Byte;
begin
  Move(Seed^, AugmentedSeed, 32);
  AugmentedSeed[32] := RANK768;
  { half of the hash is for A, which is public, and half for the secrets }
  hash_g(@Hashed, @AugmentedSeed, SizeOf(AugmentedSeed));
  Move(Hashed, Priv.Pub.Rho, 32);
  matrix_expand(Priv.Pub.M, @Hashed);
  Counter := 0;
  vector_generate_secret_eta_2(Priv.S, Counter, @Hashed[32]);
  vector_ntt(Priv.S);
  vector_generate_secret_eta_2(Error, Counter, @Hashed[32]);
  vector_ntt(Error);
  matrix_mult(Priv.Pub.T, Priv.Pub.M, Priv.S, True);
  vector_add(Priv.Pub.T, Error);
  vector_encode(OutEncodedPublicKey, Priv.Pub.T, 12);
  Move(Priv.Pub.Rho, OutEncodedPublicKey[kEncodedVectorSize], 32);
  hash_h(@Priv.Pub.PublicKeyHash, OutEncodedPublicKey, MLKEM768_PUBLIC_KEY_BYTES);
  Move(Seed[32], Priv.FoFailureSecret, 32);
  OPENSSL_cleanse(@AugmentedSeed, SizeOf(AugmentedSeed));
  OPENSSL_cleanse(@Hashed, SizeOf(Hashed));
  OPENSSL_cleanse(@Error, SizeOf(Error));
end;

procedure MLKEM768_generate_key(OutEncodedPublicKey: PByte; out Priv: TMLKEM768_private_key);
var
  Seed: array[0..MLKEM_SEED_BYTES - 1] of Byte;
begin
  if not PlatformRandom(@Seed, SizeOf(Seed)) then RunError(217);
  MLKEM768_generate_key_external_seed(OutEncodedPublicKey, Priv, @Seed);
  OPENSSL_cleanse(@Seed, SizeOf(Seed));
end;

function MLKEM768_parse_public_key(out Pub: TMLKEM768_public_key; Input: PByte; Len: SizeInt): Boolean;
begin
  Result := (Len = MLKEM768_PUBLIC_KEY_BYTES) and vector_decode(Pub.T, Input, 12);
  if not Result then Exit;
  Move(Input[kEncodedVectorSize], Pub.Rho, 32);
  matrix_expand(Pub.M, @Pub.Rho);
  hash_h(@Pub.PublicKeyHash, Input, Len);
end;

procedure MLKEM768_encap_external_entropy(OutCiphertext, OutSharedSecret: PByte; const Pub: TMLKEM768_public_key;
  Entropy: PByte);
var
  Input, KeyAndRandomness: array[0..63] of Byte;
begin
  Move(Entropy^, Input, 32);
  Move(Pub.PublicKeyHash, Input[32], 32);
  hash_g(@KeyAndRandomness, @Input, SizeOf(Input));
  encrypt_cpa(OutCiphertext, Pub, Entropy, @KeyAndRandomness[32]);
  Move(KeyAndRandomness, OutSharedSecret^, 32);
end;

{ The message is decrypted and encrypted again. If that does not give the very bytes
  that came, somebody is asking questions with bytes of their own making, and gets a
  hash of them instead of an answer. Both cases take the same time. }
function MLKEM768_decap(OutSharedSecret, Ciphertext: PByte; CiphertextLen: SizeInt;
  const Priv: TMLKEM768_private_key): Boolean;
var
  Decrypted, KeyAndRandomness: array[0..63] of Byte;
  ExpectedCiphertext: array[0..MLKEM768_CIPHERTEXT_BYTES - 1] of Byte;
  FailureKey: array[0..31] of Byte;
  St: TBORINGSSL_keccak_st;
  Mask: Byte;
  I: LongInt;
begin
  Result := CiphertextLen = MLKEM768_CIPHERTEXT_BYTES;
  if not Result then Exit;
  decrypt_cpa(@Decrypted, Priv, Ciphertext);
  Move(Priv.Pub.PublicKeyHash, Decrypted[32], 32);
  hash_g(@KeyAndRandomness, @Decrypted, SizeOf(Decrypted));
  encrypt_cpa(@ExpectedCiphertext, Priv.Pub, @Decrypted, @KeyAndRandomness[32]);
  BORINGSSL_keccak_init(St, Tboringssl_keccak_config.shake256);
  BORINGSSL_keccak_absorb(St, @Priv.FoFailureSecret, 32);
  BORINGSSL_keccak_absorb(St, Ciphertext, CiphertextLen);
  BORINGSSL_keccak_squeeze(St, @FailureKey, SizeOf(FailureKey));
  Mask := Byte(constant_time_is_zero_w(CRYPTO_memcmp(Ciphertext, @ExpectedCiphertext, CiphertextLen)));
  for I := 0 to MLKEM_SHARED_SECRET_BYTES - 1 do
    OutSharedSecret[I] := constant_time_select_8(Mask, KeyAndRandomness[I], FailureKey[I]);
  OPENSSL_cleanse(@Decrypted, SizeOf(Decrypted));
  OPENSSL_cleanse(@KeyAndRandomness, SizeOf(KeyAndRandomness));
end;

{ the original has these as tables, with the Python that made them beside }
procedure MakeRoots;
var
  Powers: array[0..255] of Word;
  I, J, Turned: LongInt;
begin
  Powers[0] := 1;
  for I := 1 to 255 do Powers[I] := LongWord(Powers[I - 1]) * 17 mod kPrime;
  for I := 0 to 127 do
  begin
    Turned := 0;
    for J := 0 to 6 do
      if I and (1 shl J) <> 0 then Turned := Turned or (64 shr J);
    kNTTRoots[I] := Powers[Turned];
    kInverseNTTRoots[I] := Powers[(256 - Turned) and 255];
    kModRoots[I] := Powers[(2 * Turned + 1) and 255];
  end;
end;

initialization
  MakeRoots;
end.
