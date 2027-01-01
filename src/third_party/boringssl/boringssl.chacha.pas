{ boringssl.chacha - the cipher ChaCha20 and the checksum Poly1305, which do
  together what AES-GCM does and are faster than it on a processor without
  instructions for AES. After crypto/chacha/chacha.cc and
  crypto/poly1305/poly1305.cc of BoringSSL at the commit in versions.sh, the
  latter after Andrew Moon's poly1305-donna. Copyright 2014 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0,
  see licences/apache-2.0.txt.

  Both only add, multiply and rotate, which takes the same time for all numbers,
  so there is nothing to hide.

  What is different here:
  - The input and output of CRYPTO_chacha_20 may be the same, or must not touch.
  - No CRYPTO_hchacha20, and nothing in assembly. }
unit boringssl.chacha;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

{ Adds to Input the stream that belongs to the key of 32 bytes, the nonce of 12,
  and the number of the first block of 64 bytes. }
procedure CRYPTO_chacha_20(Output, Input: PByte; Len: SizeInt; Key, Nonce: PByte; Counter: LongWord);

type
  { A number of 130 bits stands in five words of 26 bits each, which leaves room
    for sums. R is the first half of the key, S is R times 5, and H the checksum
    so far. }
  Tpoly1305_state = record
    R, S, H: array[0..4] of LongWord;
    Buf: array[0..15] of Byte;
    BufUsed: LongInt;
    Key: array[0..15] of Byte;
  end;

{ The key has 32 bytes, and must never be used for two messages. }
procedure CRYPTO_poly1305_init(out State: Tpoly1305_state; Key: PByte);
procedure CRYPTO_poly1305_update(var State: Tpoly1305_state; Input: PByte; Len: SizeInt);
procedure CRYPTO_poly1305_finish(var State: Tpoly1305_state; Mac: PByte);

implementation

uses boringssl.internal;

{ 20 rounds over 16 words, and the input added again at the end, so that it cannot
  be calculated backwards. Four words are "expand 32-byte k", eight are the key,
  one counts and three are the nonce. }
procedure chacha_core(Output: PByte; const Input: array of LongWord);

  { a "quarter round": each of four words is changed twice by the others }
  procedure QuarterRound(var A, B, C, D: LongWord); inline;
  begin
    A := A + B; D := RolDWord(D xor A, 16);
    C := C + D; B := RolDWord(B xor C, 12);
    A := A + B; D := RolDWord(D xor A, 8);
    C := C + D; B := RolDWord(B xor C, 7);
  end;

var
  X: array[0..15] of LongWord;
  I: LongInt;
begin
  for I := 0 to 15 do X[I] := Input[I];
  for I := 1 to 10 do
  begin
    { down the columns of the square of 4 by 4 words }
    QuarterRound(X[0], X[4], X[8], X[12]);
    QuarterRound(X[1], X[5], X[9], X[13]);
    QuarterRound(X[2], X[6], X[10], X[14]);
    QuarterRound(X[3], X[7], X[11], X[15]);
    { and along its diagonals }
    QuarterRound(X[0], X[5], X[10], X[15]);
    QuarterRound(X[1], X[6], X[11], X[12]);
    QuarterRound(X[2], X[7], X[8], X[13]);
    QuarterRound(X[3], X[4], X[9], X[14]);
  end;
  for I := 0 to 15 do CRYPTO_store_u32_le(Output + 4 * I, X[I] + Input[I]);
end;

procedure CRYPTO_chacha_20(Output, Input: PByte; Len: SizeInt; Key, Nonce: PByte; Counter: LongWord);
const
  Sigma: array[0..15] of AnsiChar = 'expand 32-byte k';
var
  State: array[0..15] of LongWord;
  Buf: array[0..63] of Byte;
  Todo, I: SizeInt;
begin
  for I := 0 to 3 do State[I] := CRYPTO_load_u32_le(@Sigma[4 * I]);
  for I := 0 to 7 do State[4 + I] := CRYPTO_load_u32_le(Key + 4 * I);
  State[12] := Counter;
  for I := 0 to 2 do State[13 + I] := CRYPTO_load_u32_le(Nonce + 4 * I);
  while Len > 0 do
  begin
    chacha_core(@Buf, State);
    if Len >= 64 then
    begin
      Todo := 64;
      for I := 0 to 7 do
        CRYPTO_store_u64_le(Output + 8 * I, CRYPTO_load_u64_le(Input + 8 * I) xor CRYPTO_load_u64_le(@Buf[8 * I]));
    end
    else
    begin
      Todo := Len;
      for I := 0 to Todo - 1 do Output[I] := Input[I] xor Buf[I];
    end;
    Inc(Output, Todo);
    Inc(Input, Todo);
    Dec(Len, Todo);
    Inc(State[12]);
  end;
  OPENSSL_cleanse(@State, SizeOf(State));
  OPENSSL_cleanse(@Buf, SizeOf(Buf));
end;

{ H := (H + block) * R for each block of 16 bytes, modulo 2^130 - 5. Each block has
  a one bit above it; a last block that is short has it right after its end. }
procedure poly1305_update(var State: Tpoly1305_state; Input: PByte; Len: SizeInt);
var
  H0, H1, H2, H3, H4, R0, R1, R2, R3, R4, S1, S2, S3, S4, T0, T1, T2, T3, High: LongWord;
  D0, D1, D2, D3, D4: QWord;
  Mp: array[0..15] of Byte;
begin
  R0 := State.R[0]; R1 := State.R[1]; R2 := State.R[2]; R3 := State.R[3]; R4 := State.R[4];
  S1 := State.S[1]; S2 := State.S[2]; S3 := State.S[3]; S4 := State.S[4];
  H0 := State.H[0]; H1 := State.H[1]; H2 := State.H[2]; H3 := State.H[3]; H4 := State.H[4];
  while Len > 0 do
  begin
    High := 1 shl 24;
    if Len < 16 then
    begin
      FillChar(Mp, SizeOf(Mp), 0);
      Move(Input^, Mp, Len);
      Mp[Len] := 1;
      Input := @Mp;
      Len := 16;
      High := 0;
    end;
    { 128 bits into pieces of 26 }
    T0 := CRYPTO_load_u32_le(Input);
    T1 := CRYPTO_load_u32_le(Input + 4);
    T2 := CRYPTO_load_u32_le(Input + 8);
    T3 := CRYPTO_load_u32_le(Input + 12);
    H0 := H0 + (T0 and $3FFFFFF);
    H1 := H1 + (LongWord((QWord(T1) shl 32 or T0) shr 26) and $3FFFFFF);
    H2 := H2 + (LongWord((QWord(T2) shl 32 or T1) shr 20) and $3FFFFFF);
    H3 := H3 + (LongWord((QWord(T3) shl 32 or T2) shr 14) and $3FFFFFF);
    H4 := H4 + (T3 shr 8 or High);
    { The product. What goes over 2^130 comes back times 5, and that is what S is
      for. }
    D0 := QWord(H0) * R0 + QWord(H1) * S4 + QWord(H2) * S3 + QWord(H3) * S2 + QWord(H4) * S1;
    D1 := QWord(H0) * R1 + QWord(H1) * R0 + QWord(H2) * S4 + QWord(H3) * S3 + QWord(H4) * S2;
    D2 := QWord(H0) * R2 + QWord(H1) * R1 + QWord(H2) * R0 + QWord(H3) * S4 + QWord(H4) * S3;
    D3 := QWord(H0) * R3 + QWord(H1) * R2 + QWord(H2) * R1 + QWord(H3) * R0 + QWord(H4) * S4;
    D4 := QWord(H0) * R4 + QWord(H1) * R3 + QWord(H2) * R2 + QWord(H3) * R1 + QWord(H4) * R0;
    { carries; H1 may keep one bit too many until the next time }
    H0 := LongWord(D0) and $3FFFFFF;
    D1 := D1 + D0 shr 26;
    H1 := LongWord(D1) and $3FFFFFF;
    D2 := D2 + D1 shr 26;
    H2 := LongWord(D2) and $3FFFFFF;
    D3 := D3 + D2 shr 26;
    H3 := LongWord(D3) and $3FFFFFF;
    D4 := D4 + D3 shr 26;
    H4 := LongWord(D4) and $3FFFFFF;
    H0 := H0 + LongWord(D4 shr 26) * 5;
    Inc(Input, 16);
    Dec(Len, 16);
  end;
  State.H[0] := H0; State.H[1] := H1; State.H[2] := H2; State.H[3] := H3; State.H[4] := H4;
end;

{ Some bits of R must be 0, so that the sums above cannot overflow: the masks see
  to it. }
procedure CRYPTO_poly1305_init(out State: Tpoly1305_state; Key: PByte);
var
  T0, T1, T2, T3: LongWord;
  I: LongInt;
begin
  T0 := CRYPTO_load_u32_le(Key);
  T1 := CRYPTO_load_u32_le(Key + 4);
  T2 := CRYPTO_load_u32_le(Key + 8);
  T3 := CRYPTO_load_u32_le(Key + 12);
  State.R[0] := T0 and $3FFFFFF;
  State.R[1] := (T0 shr 26 or T1 shl 6) and $3FFFF03;
  State.R[2] := (T1 shr 20 or T2 shl 12) and $3FFC0FF;
  State.R[3] := (T2 shr 14 or T3 shl 18) and $3F03FFF;
  State.R[4] := (T3 shr 8) and $00FFFFF;
  for I := 0 to 4 do
  begin
    State.S[I] := State.R[I] * 5;
    State.H[I] := 0;
  end;
  State.BufUsed := 0;
  { the second half of the key is added at the end }
  Move(Key[16], State.Key, 16);
end;

procedure CRYPTO_poly1305_update(var State: Tpoly1305_state; Input: PByte; Len: SizeInt);
var
  Todo: SizeInt;
begin
  if Len <= 0 then Exit;
  if State.BufUsed > 0 then
  begin
    Todo := 16 - State.BufUsed;
    if Todo > Len then Todo := Len;
    Move(Input^, State.Buf[State.BufUsed], Todo);
    Inc(State.BufUsed, Todo);
    Dec(Len, Todo);
    Inc(Input, Todo);
    if State.BufUsed < 16 then Exit;
    poly1305_update(State, @State.Buf, 16);
    State.BufUsed := 0;
  end;
  Todo := Len and not SizeInt(15);
  if Todo > 0 then
  begin
    poly1305_update(State, Input, Todo);
    Inc(Input, Todo);
    Dec(Len, Todo);
  end;
  if Len > 0 then
  begin
    Move(Input^, State.Buf, Len);
    State.BufUsed := Len;
  end;
end;

procedure CRYPTO_poly1305_finish(var State: Tpoly1305_state; Mac: PByte);
var
  G: array[0..4] of LongWord;
  B, Nb: LongWord;
  F: QWord;
  I: LongInt;
begin
  if State.BufUsed > 0 then poly1305_update(State, @State.Buf, State.BufUsed);
  { all carries }
  B := 0;
  for I := 0 to 4 do
  begin
    State.H[I] := State.H[I] + B;
    B := State.H[I] shr 26;
    State.H[I] := State.H[I] and $3FFFFFF;
  end;
  State.H[0] := State.H[0] + B * 5;
  { G is H - (2^130 - 5), and is taken instead of H if it is not negative }
  B := 5;
  for I := 0 to 3 do
  begin
    G[I] := State.H[I] + B;
    B := G[I] shr 26;
    G[I] := G[I] and $3FFFFFF;
  end;
  G[4] := State.H[4] + B - (1 shl 26);
  B := (G[4] shr 31) - 1;
  Nb := not B;
  for I := 0 to 4 do State.H[I] := (State.H[I] and Nb) or (G[I] and B);
  { 26 bits back into 32, and the second half of the key added, modulo 2^128 }
  F := QWord(State.H[0] or State.H[1] shl 26) + CRYPTO_load_u32_le(@State.Key[0]);
  CRYPTO_store_u32_le(Mac, LongWord(F));
  F := F shr 32 + LongWord(State.H[1] shr 6 or State.H[2] shl 20) + CRYPTO_load_u32_le(@State.Key[4]);
  CRYPTO_store_u32_le(Mac + 4, LongWord(F));
  F := F shr 32 + LongWord(State.H[2] shr 12 or State.H[3] shl 14) + CRYPTO_load_u32_le(@State.Key[8]);
  CRYPTO_store_u32_le(Mac + 8, LongWord(F));
  F := F shr 32 + LongWord(State.H[3] shr 18 or State.H[4] shl 8) + CRYPTO_load_u32_le(@State.Key[12]);
  CRYPTO_store_u32_le(Mac + 12, LongWord(F));
  OPENSSL_cleanse(@State, SizeOf(State));
end;

end.
