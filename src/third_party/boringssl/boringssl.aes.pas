{ boringssl.aes - the cipher AES, and with it GCM, which encrypts and at the same
  time makes a checksum that only the key's owner can make. After
  crypto/fipsmodule/aes/aes_nohw.cc.inc, gcm_nohw.cc.inc and gcm.cc.inc of
  BoringSSL at the commit in versions.sh. Copyright 2019 The BoringSSL Authors,
  Copyright 2008-2016 The OpenSSL Project Authors; Pascal version copyright (c)
  2026 Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

  How it stays secret. AES is defined with a table of 256 bytes, the S-box, and
  most programs look things up there, which leaves traces in the processor's
  cache that tell the key. This one has no table. It is "bitsliced": the first
  bits of all bytes of four blocks stand in one word, all second bits in another,
  and so on through eight words, and the S-box is a circuit of 115 "and", "xor"
  and "not" on these words. So it does the same for every key, and does it for
  four blocks at a time.

  In a word of 64 bits, every group of four bits is one byte's place in the four
  blocks. The 16 groups go through the block column by column, so moving a row
  or a column is a rotation with a mask.

  What is different here:
  - The variant of 64 bits on every processor. None in assembly, and none for the
    instructions that newer processors have for AES. That costs speed: see
    docs/milestone-5.md.
  - The round keys are kept in their bitsliced form, and not made again for
    every message.
  - Only encryption, since GCM decrypts with it as well, and no keys of 192 bits,
    which TLS does not have. So no CBC either: see boringssl.aead. }
unit boringssl.aes;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

type
  { eight words: bit 0 of all bytes of four blocks, bit 1, and so on }
  TAES_NOHW_BATCH = array[0..7] of QWord;

  { a key, spread over the rounds: 10 for a key of 128 bits and 14 for 256 }
  TAES_KEY = record
    Rounds: LongInt;
    Keys: array[0..14] of TAES_NOHW_BATCH;
  end;

  { GCM's checksum is a polynomial whose variable is H, the cipher of a block of
    zeros. These two words are H as gcm_init_nohw prepares it. }
  TGCM128_KEY = record
    Aes: TAES_KEY;
    HLo, HHi: QWord;
  end;

  { one message on its way: Yi counts blocks, EK0 is what the checksum is hidden
    with at the end, and Xi is the checksum so far }
  TGCM128_CONTEXT = record
    Yi, EK0, Xi: array[0..15] of Byte;
  end;

{ Bits is 128 or 256. }
procedure AES_set_encrypt_key(Key: PByte; Bits: LongInt; out AesKey: TAES_KEY);
{ one block of 16 bytes: only for QUIC, for tests, and for making H }
procedure AES_encrypt(Input, Output: PByte; const Key: TAES_KEY);

procedure CRYPTO_gcm128_init_key(out GcmKey: TGCM128_KEY; Key: PByte; Bits: LongInt);
{ The whole of a message. Input and Output may be the same. Tag gets 16 bytes. }
procedure CRYPTO_gcm128_encrypt(const Key: TGCM128_KEY; IV: PByte; IVLen: SizeInt; AAD: PByte; AADLen: SizeInt;
  Input, Output: PByte; Len: SizeInt; Tag: PByte);
{ Tag gets what the checksum ought to be. The caller compares it with the one that
  came, and throws the output away if they differ. }
procedure CRYPTO_gcm128_decrypt(const Key: TGCM128_KEY; IV: PByte; IVLen: SizeInt; AAD: PByte; AADLen: SizeInt;
  Input, Output: PByte; Len: SizeInt; Tag: PByte);

implementation

uses boringssl.internal;

const
  AES_NOHW_BATCH_SIZE = 4;
  { the groups of bits of each row }
  AES_NOHW_ROW0_MASK = QWord($000F000F000F000F);
  AES_NOHW_ROW1_MASK = QWord($00F000F000F000F0);
  AES_NOHW_ROW2_MASK = QWord($0F000F000F000F00);
  AES_NOHW_ROW3_MASK = QWord($F000F000F000F000);

type
  { a block between its bytes and the batch }
  TBlock = array[0..1] of QWord;

{ Bits of A under Mask change places with those Shift above them. }
function aes_nohw_delta_swap(A, Mask: QWord; Shift: LongInt): QWord; inline;
var
  B: QWord;
begin
  B := (A xor (A shr Shift)) and Mask;
  Result := A xor B xor (B shl Shift);
end;

{ In: the 16 halves of 8 bytes, two for each byte. Out: all low halves in the
  lower 32 bits and all high halves in the upper, each in the order of rows. }
function aes_nohw_compact_word(A: QWord): QWord;
begin
  A := aes_nohw_delta_swap(A, QWord($00F000F000F000F0), 4);
  A := aes_nohw_delta_swap(A, QWord($0000FF000000FF00), 8);
  Result := aes_nohw_delta_swap(A, QWord($00000000FFFF0000), 16);
end;

{ the same backwards }
function aes_nohw_uncompact_word(A: QWord): QWord;
begin
  A := aes_nohw_delta_swap(A, QWord($00000000FFFF0000), 16);
  A := aes_nohw_delta_swap(A, QWord($0000FF000000FF00), 8);
  Result := aes_nohw_delta_swap(A, QWord($00F000F000F000F0), 4);
end;

{ All low halves of a block's bytes go to the first word, all high halves to the
  second. }
procedure aes_nohw_compact_block(out Output: TBlock; Input: PByte);
var
  A0, A1: QWord;
begin
  A0 := aes_nohw_compact_word(CRYPTO_load_u64_le(Input));
  A1 := aes_nohw_compact_word(CRYPTO_load_u64_le(Input + 8));
  Output[0] := (A0 and QWord($00000000FFFFFFFF)) or (A1 shl 32);
  Output[1] := (A1 and QWord($FFFFFFFF00000000)) or (A0 shr 32);
end;

procedure aes_nohw_uncompact_block(Output: PByte; const Input: TBlock);
begin
  CRYPTO_store_u64_le(Output,
    aes_nohw_uncompact_word((Input[0] and QWord($00000000FFFFFFFF)) or (Input[1] shl 32)));
  CRYPTO_store_u64_le(Output + 8,
    aes_nohw_uncompact_word((Input[1] and QWord($FFFFFFFF00000000)) or (Input[0] shr 32)));
end;

{ Bits of A, Shift above the mask, change places with those of B under it. }
procedure aes_nohw_swap_bits(var A, B: QWord; Mask: QWord; Shift: LongInt); inline;
var
  Swap: QWord;
begin
  Swap := ((A shr Shift) xor B) and Mask;
  A := A xor (Swap shl Shift);
  B := B xor Swap;
end;

{ Four blocks, two words each, become eight words with one bit of each byte; the
  same again undoes it. Every group of four words and four bits is a square that
  is mirrored along its diagonal. }
procedure aes_nohw_transpose(var Batch: TAES_NOHW_BATCH);
begin
  aes_nohw_swap_bits(Batch[0], Batch[1], QWord($5555555555555555), 1);
  aes_nohw_swap_bits(Batch[2], Batch[3], QWord($5555555555555555), 1);
  aes_nohw_swap_bits(Batch[4], Batch[5], QWord($5555555555555555), 1);
  aes_nohw_swap_bits(Batch[6], Batch[7], QWord($5555555555555555), 1);
  aes_nohw_swap_bits(Batch[0], Batch[2], QWord($3333333333333333), 2);
  aes_nohw_swap_bits(Batch[1], Batch[3], QWord($3333333333333333), 2);
  aes_nohw_swap_bits(Batch[4], Batch[6], QWord($3333333333333333), 2);
  aes_nohw_swap_bits(Batch[5], Batch[7], QWord($3333333333333333), 2);
end;

{ up to four blocks into a batch }
procedure aes_nohw_to_batch(out Output: TAES_NOHW_BATCH; Input: PByte; NumBlocks: LongInt);
var
  Block: TBlock;
  I: LongInt;
begin
  FillChar(Output, SizeOf(Output), 0);
  for I := 0 to NumBlocks - 1 do
  begin
    aes_nohw_compact_block(Block, Input + 16 * I);
    Output[I] := Block[0];
    Output[I + 4] := Block[1];
  end;
  aes_nohw_transpose(Output);
end;

procedure aes_nohw_from_batch(Output: PByte; NumBlocks: LongInt; const Batch: TAES_NOHW_BATCH);
var
  Copied: TAES_NOHW_BATCH;
  Block: TBlock;
  I: LongInt;
begin
  Copied := Batch;
  aes_nohw_transpose(Copied);
  for I := 0 to NumBlocks - 1 do
  begin
    Block[0] := Copied[I];
    Block[1] := Copied[I + 4];
    aes_nohw_uncompact_block(Output + 16 * I, Block);
  end;
end;

{ The steps of a round. First: the round's key is added. }
procedure aes_nohw_add_round_key(var Batch: TAES_NOHW_BATCH; const Key: TAES_NOHW_BATCH);
var
  I: LongInt;
begin
  for I := 0 to 7 do Batch[I] := Batch[I] xor Key[I];
end;

{ The S-box, for all 64 bytes at once. The circuit is Boyar and Peralta's, "A
  depth-16 circuit for the AES S-box", section 4; the names are theirs. The first
  part prepares sums of the input, the middle one finds the inverse of a number
  in the field of 256 elements by way of smaller fields, and the last part adds
  up the output. They count bits from the highest, so X0 is word 7. }
procedure aes_nohw_sub_bytes(var Batch: TAES_NOHW_BATCH);
var
  X0, X1, X2, X3, X4, X5, X6, X7, Y14, Y13, Y9, Y8, T0, Y1, Y4, Y12, Y2, Y5, Y3, T1, Y15, Y20, Y6, Y10, Y11, Y7,
  Y17, Y19, Y16, Y21, Y18, T2, T3, T4, T5, T6, T7, T8, T9, T10, T11, T12, T13, T14, T15, T16, T17, T18, T19, T20,
  T21, T22, T23, T24, T25, T26, T27, T28, T29, T30, T31, T32, T33, T34, T35, T36, T37, T38, T39, T40, T41, T42, T43,
  T44, T45, Z0, Z1, Z2, Z3, Z4, Z5, Z6, Z7, Z8, Z9, Z10, Z11, Z12, Z13, Z14, Z15, Z16, Z17, T46, T47, T48, T49, T50,
  T51, T52, T53, T54, T55, T56, T57, T58, T59, T60, T61, T62, T63, T64, T65, T66, S0, S6, S7, T67, S3, S4, S5, S1,
  S2: QWord;
begin
  { the first, linear part }
  X0 := Batch[7]; X1 := Batch[6]; X2 := Batch[5]; X3 := Batch[4]; X4 := Batch[3]; X5 := Batch[2]; X6 := Batch[1]; X7
  := Batch[0]; Y14 := X3 xor X5; Y13 := X0 xor X6; Y9 := X0 xor X3; Y8 := X0 xor X5; T0 := X1 xor X2; Y1 := T0 xor
  X7; Y4 := Y1 xor X3; Y12 := Y13 xor Y14; Y2 := Y1 xor X0; Y5 := Y1 xor X6; Y3 := Y5 xor Y8; T1 := X4 xor Y12; Y15
  := T1 xor X5; Y20 := T1 xor X1; Y6 := Y15 xor X7; Y10 := Y15 xor T0; Y11 := Y20 xor Y9; Y7 := X7 xor Y11; Y17 :=
  Y10 xor Y11; Y19 := Y10 xor Y8; Y16 := T0 xor Y11; Y21 := Y13 xor Y16; Y18 := X0 xor Y16;
  { the middle part, which is not linear }
  T2 := Y12 and Y15; T3 := Y3 and Y6; T4 := T3 xor T2; T5 := Y4 and X7; T6 := T5 xor T2; T7 := Y13 and Y16; T8 := Y5
  and Y1; T9 := T8 xor T7; T10 := Y2 and Y7; T11 := T10 xor T7; T12 := Y9 and Y11; T13 := Y14 and Y17; T14 := T13
  xor T12; T15 := Y8 and Y10; T16 := T15 xor T12; T17 := T4 xor T14; T18 := T6 xor T16; T19 := T9 xor T14; T20 :=
  T11 xor T16; T21 := T17 xor Y20; T22 := T18 xor Y19; T23 := T19 xor Y21; T24 := T20 xor Y18; T25 := T21 xor T22;
  T26 := T21 and T23; T27 := T24 xor T26; T28 := T25 and T27; T29 := T28 xor T22; T30 := T23 xor T24; T31 := T22 xor
  T26; T32 := T31 and T30; T33 := T32 xor T24; T34 := T23 xor T33; T35 := T27 xor T33; T36 := T24 and T35; T37 :=
  T36 xor T34; T38 := T27 xor T36; T39 := T29 and T38; T40 := T25 xor T39; T41 := T40 xor T37; T42 := T29 xor T33;
  T43 := T29 xor T40; T44 := T33 xor T37; T45 := T42 xor T41; Z0 := T44 and Y15; Z1 := T37 and Y6; Z2 := T33 and X7;
  Z3 := T43 and Y16; Z4 := T40 and Y1; Z5 := T29 and Y7; Z6 := T42 and Y11; Z7 := T45 and Y17; Z8 := T41 and Y10; Z9
  := T44 and Y12; Z10 := T37 and Y3; Z11 := T33 and Y4; Z12 := T43 and Y13; Z13 := T40 and Y5; Z14 := T29 and Y2;
  Z15 := T42 and Y9; Z16 := T45 and Y14; Z17 := T41 and Y8;
  { the last, linear part }
  T46 := Z15 xor Z16; T47 := Z10 xor Z11; T48 := Z5 xor Z13; T49 := Z9 xor Z10; T50 := Z2 xor Z12; T51 := Z2 xor Z5;
  T52 := Z7 xor Z8; T53 := Z0 xor Z3; T54 := Z6 xor Z7; T55 := Z16 xor Z17; T56 := Z12 xor T48; T57 := T50 xor T53;
  T58 := Z4 xor T46; T59 := Z3 xor T54; T60 := T46 xor T57; T61 := Z14 xor T57; T62 := T52 xor T58; T63 := T49 xor
  T58; T64 := Z4 xor T59; T65 := T61 xor T62; T66 := Z1 xor T63; S0 := T59 xor T63; S6 := T56 xor not T62; S7 := T48
  xor not T60; T67 := T64 xor T65; S3 := T53 xor T66; S4 := T51 xor T66; S5 := T47 xor T65; S1 := T64 xor not S3; S2
  := T55 xor not T67;
  { back into the batch }
  Batch[0] := S7; Batch[1] := S6; Batch[2] := S5; Batch[3] := S4; Batch[4] := S3; Batch[5] := S2; Batch[6] := S1;
  Batch[7] := S0;
end;

{ The second step: row 1 of each block moves on by one column, row 2 by two, and
  row 3 by three. }
procedure aes_nohw_shift_rows(var Batch: TAES_NOHW_BATCH);
var
  I: LongInt;
  W, Row1, Row2, Row3: QWord;
begin
  for I := 0 to 7 do
  begin
    W := Batch[I];
    Row1 := W and AES_NOHW_ROW1_MASK;
    Row2 := W and AES_NOHW_ROW2_MASK;
    Row3 := W and AES_NOHW_ROW3_MASK;
    { a column has 16 bits }
    Batch[I] := (W and AES_NOHW_ROW0_MASK) or RorQWord(Row1, 16) or RorQWord(Row2, 32) or RorQWord(Row3, 48);
  end;
end;

{ within each column, one row down, and two }
function aes_nohw_rotate_rows_down(V: QWord): QWord; inline;
begin
  Result := ((V shr 4) and QWord($0FFF0FFF0FFF0FFF)) or ((V shl 12) and QWord($F000F000F000F000));
end;

function aes_nohw_rotate_rows_twice(V: QWord): QWord; inline;
begin
  Result := ((V shr 8) and QWord($00FF00FF00FF00FF)) or ((V shl 8) and QWord($FF00FF00FF00FF00));
end;

{ The third step mixes the four bytes of each column: each becomes twice itself,
  three times the next, and the other two, in the field where doubling moves the
  bits up by one and adds $1B if one falls out. That is why word 7 turns up in
  words 0, 1, 3 and 4. }
procedure aes_nohw_mix_columns(var Batch: TAES_NOHW_BATCH);
var
  { each word turned by one row, and that added to the word }
  R, S: array[0..7] of QWord;
  I: LongInt;
begin
  for I := 0 to 7 do
  begin
    R[I] := aes_nohw_rotate_rows_down(Batch[I]);
    S[I] := Batch[I] xor R[I];
  end;
  Batch[0] := S[7] xor R[0] xor aes_nohw_rotate_rows_twice(S[0]);
  Batch[1] := S[0] xor S[7] xor R[1] xor aes_nohw_rotate_rows_twice(S[1]);
  Batch[2] := S[1] xor R[2] xor aes_nohw_rotate_rows_twice(S[2]);
  Batch[3] := S[2] xor S[7] xor R[3] xor aes_nohw_rotate_rows_twice(S[3]);
  Batch[4] := S[3] xor S[7] xor R[4] xor aes_nohw_rotate_rows_twice(S[4]);
  Batch[5] := S[4] xor R[5] xor aes_nohw_rotate_rows_twice(S[5]);
  Batch[6] := S[5] xor R[6] xor aes_nohw_rotate_rows_twice(S[6]);
  Batch[7] := S[6] xor R[7] xor aes_nohw_rotate_rows_twice(S[7]);
end;

{ all rounds; the last one does not mix columns }
procedure aes_nohw_encrypt_batch(const Key: TAES_KEY; var Batch: TAES_NOHW_BATCH);
var
  I: LongInt;
begin
  aes_nohw_add_round_key(Batch, Key.Keys[0]);
  for I := 1 to Key.Rounds - 1 do
  begin
    aes_nohw_sub_bytes(Batch);
    aes_nohw_shift_rows(Batch);
    aes_nohw_mix_columns(Batch);
    aes_nohw_add_round_key(Batch, Key.Keys[I]);
  end;
  aes_nohw_sub_bytes(Batch);
  aes_nohw_shift_rows(Batch);
  aes_nohw_add_round_key(Batch, Key.Keys[Key.Rounds]);
end;

{ --- the key's schedule --- }

const
  aes_nohw_rcon: array[0..9] of Byte = ($01, $02, $04, $08, $10, $20, $40, $80, $1B, $36);

{ the S-box on one block, still compacted }
procedure aes_nohw_sub_block(out Output: TBlock; const Input: TBlock);
var
  Batch: TAES_NOHW_BATCH;
begin
  FillChar(Batch, SizeOf(Batch), 0);
  Batch[0] := Input[0];
  Batch[4] := Input[1];
  aes_nohw_transpose(Batch);
  aes_nohw_sub_bytes(Batch);
  aes_nohw_transpose(Batch);
  Output[0] := Batch[0];
  Output[1] := Batch[4];
end;

{ The next round's key: the last column of From, already through the S-box as Sub,
  is added to the first column of Block, the sum of these to the second, and so
  on. The shifts are by whole columns, so 12 groups of 4 bits are 3 columns. }
procedure NextRoundKey(var Block: TBlock; const Sub: TBlock; Rcon: Byte; Rotate: Boolean);
var
  J: LongInt;
  V: QWord;
begin
  for J := 0 to 1 do
  begin
    if Rotate then
    begin
      { the low half of the round's constant is in word 0, the high one in 1 }
      Block[J] := Block[J] xor ((Rcon shr (4 * J)) and 15);
      Block[J] := Block[J] xor (aes_nohw_rotate_rows_down(Sub[J]) shr 48);
    end
    else
      Block[J] := Block[J] xor (Sub[J] shr 48);
    V := Block[J];
    Block[J] := V xor (V shl 16) xor (V shl 32) xor (V shl 48);
  end;
end;

{ After aes_nohw_setup_key_128 and _256, and aes_nohw_expand_round_keys: each
  round's key is copied for all four blocks of a batch. }
procedure AES_set_encrypt_key(Key: PByte; Bits: LongInt; out AesKey: TAES_KEY);
var
  Block, Block2, Sub: TBlock;

  procedure Store(I: LongInt; const B: TBlock);
  var
    J: LongInt;
  begin
    for J := 0 to AES_NOHW_BATCH_SIZE - 1 do
    begin
      AesKey.Keys[I][J] := B[0];
      AesKey.Keys[I][J + 4] := B[1];
    end;
    aes_nohw_transpose(AesKey.Keys[I]);
  end;

var
  I: LongInt;
begin
  aes_nohw_compact_block(Block, Key);
  Store(0, Block);
  if Bits = 128 then
  begin
    AesKey.Rounds := 10;
    for I := 1 to 10 do
    begin
      aes_nohw_sub_block(Sub, Block);
      NextRoundKey(Block, Sub, aes_nohw_rcon[I - 1], True);
      Store(I, Block);
    end;
  end
  else
  begin
    { a key of two blocks, which take turns }
    AesKey.Rounds := 14;
    aes_nohw_compact_block(Block2, Key + 16);
    Store(1, Block2);
    I := 2;
    while True do
    begin
      aes_nohw_sub_block(Sub, Block2);
      NextRoundKey(Block, Sub, aes_nohw_rcon[I div 2 - 1], True);
      Store(I, Block);
      if I = 14 then Break;
      aes_nohw_sub_block(Sub, Block);
      NextRoundKey(Block2, Sub, 0, False);
      Store(I + 1, Block2);
      Inc(I, 2);
    end;
  end;
  OPENSSL_cleanse(@Block, SizeOf(Block));
  OPENSSL_cleanse(@Block2, SizeOf(Block2));
  OPENSSL_cleanse(@Sub, SizeOf(Sub));
end;

procedure AES_encrypt(Input, Output: PByte; const Key: TAES_KEY);
var
  Batch: TAES_NOHW_BATCH;
begin
  aes_nohw_to_batch(Batch, Input, 1);
  aes_nohw_encrypt_batch(Key, Batch);
  aes_nohw_from_batch(Output, 1, Batch);
end;

{ Counter mode: a number that counts up is encrypted, and the message is added to
  that. The same again decrypts. The last block may be short. Ivec's last four
  bytes are the counter, and afterwards it says where to go on. }
procedure aes_nohw_ctr32_encrypt(Input, Output: PByte; Len: SizeInt; const Key: TAES_KEY; Ivec: PByte);
var
  Ivs, EncIvs: array[0..16 * AES_NOHW_BATCH_SIZE - 1] of Byte;
  Batch: TAES_NOHW_BATCH;
  Ctr: LongWord;
  Todo, I: SizeInt;
begin
  for I := 0 to AES_NOHW_BATCH_SIZE - 1 do Move(Ivec^, Ivs[16 * I], 16);
  Ctr := CRYPTO_load_u32_be(Ivec + 12);
  while Len > 0 do
  begin
    for I := 0 to AES_NOHW_BATCH_SIZE - 1 do CRYPTO_store_u32_be(@Ivs[16 * I + 12], Ctr + LongWord(I));
    Todo := SizeOf(EncIvs);
    if Todo > Len then Todo := Len;
    aes_nohw_to_batch(Batch, @Ivs, (Todo + 15) div 16);
    aes_nohw_encrypt_batch(Key, Batch);
    aes_nohw_from_batch(@EncIvs, (Todo + 15) div 16, Batch);
    if Todo = SizeOf(EncIvs) then
      for I := 0 to SizeOf(EncIvs) div 8 - 1 do
        CRYPTO_store_u64_le(Output + 8 * I, CRYPTO_load_u64_le(Input + 8 * I) xor PQWord(@EncIvs)[I])
    else
      for I := 0 to Todo - 1 do Output[I] := Input[I] xor EncIvs[I];
    Inc(Input, Todo);
    Inc(Output, Todo);
    Dec(Len, Todo);
    Inc(Ctr, (Todo + 15) div 16);
  end;
  CRYPTO_store_u32_be(Ivec + 12, Ctr);
end;

{ --- GCM's checksum --- }

{ A times B where adding does not carry, so that the bits are coefficients of
  polynomials. An ordinary multiplication carries; but if only every fourth bit
  is there, at most 8 ones meet in one place, the carries end in the three free
  bits above it, and a mask takes them away. }
function gcm_mul32_nohw(A, B: LongWord): QWord;
var
  A0, A1, A2, A3, B0, B1, B2, B3: LongWord;
begin
  A0 := A and $11111111;
  A1 := A and $22222222;
  A2 := A and $44444444;
  A3 := A and $88888888;
  B0 := B and $11111111;
  B1 := B and $22222222;
  B2 := B and $44444444;
  B3 := B and $88888888;
  Result :=
    ((QWord(A0) * B0 xor QWord(A1) * B3 xor QWord(A2) * B2 xor QWord(A3) * B1) and QWord($1111111111111111)) or
    ((QWord(A0) * B1 xor QWord(A1) * B0 xor QWord(A2) * B3 xor QWord(A3) * B2) and QWord($2222222222222222)) or
    ((QWord(A0) * B2 xor QWord(A1) * B1 xor QWord(A2) * B0 xor QWord(A3) * B3) and QWord($4444444444444444)) or
    ((QWord(A0) * B3 xor QWord(A1) * B2 xor QWord(A2) * B1 xor QWord(A3) * B0) and QWord($8888888888888888));
end;

{ 64 by 64 bits, with Karatsuba's trick: three multiplications of halves do the
  work of four. }
procedure gcm_mul64_nohw(out OutLo, OutHi: QWord; A, B: QWord);
var
  Lo, Hi, Mid: QWord;
begin
  Lo := gcm_mul32_nohw(LongWord(A), LongWord(B));
  Hi := gcm_mul32_nohw(A shr 32, B shr 32);
  Mid := gcm_mul32_nohw(LongWord(A) xor LongWord(A shr 32), LongWord(B) xor LongWord(B shr 32)) xor Lo xor Hi;
  OutLo := Lo xor (Mid shl 32);
  OutHi := Hi xor (Mid shr 32);
end;

{ H, which was read as two big-endian words, times x in the field of POLYVAL. RFC
  8452, appendix A, says why that turns GCM's own checksum, whose bits run
  backwards, into this one, which needs no turning round of bits. }
procedure gcm_init_nohw(var Key: TGCM128_KEY; Hi, Lo: QWord);
var
  Carry: QWord;
begin
  Carry := QWord(0) - (Hi shr 63);
  Key.HHi := (Hi shl 1) or (Lo shr 63);
  Key.HLo := Lo shl 1;
  { the field's polynomial is 1 + x^121 + x^126 + x^127 + x^128 }
  Key.HLo := Key.HLo xor (Carry and 1);
  Key.HHi := Key.HHi xor (Carry and QWord($C200000000000000));
end;

{ X times H, in the field }
procedure gcm_polyval_nohw(var XLo, XHi: QWord; HLo, HHi: QWord);
var
  R0, R1, R2, R3, Mid0, Mid1: QWord;
begin
  { the product, of 256 bits: Karatsuba's trick again }
  gcm_mul64_nohw(R0, R1, XLo, HLo);
  gcm_mul64_nohw(R2, R3, XHi, HHi);
  gcm_mul64_nohw(Mid0, Mid1, XLo xor XHi, HHi xor HLo);
  Mid0 := Mid0 xor R0 xor R2;
  Mid1 := Mid1 xor R1 xor R3;
  R2 := R2 xor Mid1;
  R1 := R1 xor Mid0;
  { Then times x^-128, which is x^-7 + x^-2 + x^-1 + 1 in this field, so that 128
    bits are left. What the shifts push out below is put into R1 before. }
  R1 := R1 xor (R0 shl 63) xor (R0 shl 62) xor (R0 shl 57);
  XLo := R2 xor R0 xor (R0 shr 1) xor (R1 shl 63) xor (R0 shr 2) xor (R1 shl 62) xor (R0 shr 7) xor (R1 shl 57);
  XHi := R3 xor R1 xor (R1 shr 1) xor (R1 shr 2) xor (R1 shr 7);
end;

{ Puts bytes into the checksum. A last block that is short is filled with zeros:
  the lengths, which come at the very end, tell such messages apart. }
procedure gcm_ghash_nohw(var Xi: array of Byte; const Key: TGCM128_KEY; Input: PByte; Len: SizeInt);
var
  Lo, Hi: QWord;
  Last: array[0..15] of Byte;
begin
  Lo := CRYPTO_load_u64_be(@Xi[8]);
  Hi := CRYPTO_load_u64_be(@Xi[0]);
  while Len > 0 do
  begin
    if Len < 16 then
    begin
      FillChar(Last, 16, 0);
      Move(Input^, Last, Len);
      Input := @Last;
      Len := 16;
    end;
    Lo := Lo xor CRYPTO_load_u64_be(Input + 8);
    Hi := Hi xor CRYPTO_load_u64_be(Input);
    gcm_polyval_nohw(Lo, Hi, Key.HLo, Key.HHi);
    Inc(Input, 16);
    Dec(Len, 16);
  end;
  CRYPTO_store_u64_be(@Xi[0], Hi);
  CRYPTO_store_u64_be(@Xi[8], Lo);
end;

procedure CRYPTO_gcm128_init_key(out GcmKey: TGCM128_KEY; Key: PByte; Bits: LongInt);
var
  Zero, H: array[0..15] of Byte;
begin
  AES_set_encrypt_key(Key, Bits, GcmKey.Aes);
  FillChar(Zero, SizeOf(Zero), 0);
  AES_encrypt(@Zero, @H, GcmKey.Aes);
  gcm_init_nohw(GcmKey, CRYPTO_load_u64_be(@H[0]), CRYPTO_load_u64_be(@H[8]));
  OPENSSL_cleanse(@H, SizeOf(H));
end;

{ The start of a message. A nonce of 12 bytes and a 1 are the first counter; of
  any other length, its checksum is. What goes with the message in the clear, the
  AAD, is the first to go into the checksum. }
procedure Start(out Ctx: TGCM128_CONTEXT; const Key: TGCM128_KEY; IV: PByte; IVLen: SizeInt; AAD: PByte;
  AADLen: SizeInt);
var
  Lengths: array[0..15] of Byte;
begin
  FillChar(Ctx, SizeOf(Ctx), 0);
  if IVLen = 12 then
  begin
    Move(IV^, Ctx.Yi, 12);
    Ctx.Yi[15] := 1;
  end
  else
  begin
    gcm_ghash_nohw(Ctx.Yi, Key, IV, IVLen);
    CRYPTO_store_u64_be(@Lengths[0], 0);
    CRYPTO_store_u64_be(@Lengths[8], QWord(IVLen) shl 3);
    gcm_ghash_nohw(Ctx.Yi, Key, @Lengths, 16);
  end;
  { the first counter hides the checksum, the next ones the message }
  AES_encrypt(@Ctx.Yi, @Ctx.EK0, Key.Aes);
  CRYPTO_store_u32_be(@Ctx.Yi[12], CRYPTO_load_u32_be(@Ctx.Yi[12]) + 1);
  gcm_ghash_nohw(Ctx.Xi, Key, AAD, AADLen);
end;

{ The end: both lengths go in, and the result is hidden. }
procedure Finish(var Ctx: TGCM128_CONTEXT; const Key: TGCM128_KEY; AADLen, Len: SizeInt; Tag: PByte);
var
  Lengths: array[0..15] of Byte;
  I: LongInt;
begin
  CRYPTO_store_u64_be(@Lengths[0], QWord(AADLen) shl 3);
  CRYPTO_store_u64_be(@Lengths[8], QWord(Len) shl 3);
  gcm_ghash_nohw(Ctx.Xi, Key, @Lengths, 16);
  for I := 0 to 15 do Tag[I] := Ctx.Xi[I] xor Ctx.EK0[I];
  OPENSSL_cleanse(@Ctx, SizeOf(Ctx));
end;

procedure CRYPTO_gcm128_encrypt(const Key: TGCM128_KEY; IV: PByte; IVLen: SizeInt; AAD: PByte; AADLen: SizeInt;
  Input, Output: PByte; Len: SizeInt; Tag: PByte);
var
  Ctx: TGCM128_CONTEXT;
begin
  Start(Ctx, Key, IV, IVLen, AAD, AADLen);
  aes_nohw_ctr32_encrypt(Input, Output, Len, Key.Aes, @Ctx.Yi);
  { the checksum is over what is sent, not over what is meant }
  gcm_ghash_nohw(Ctx.Xi, Key, Output, Len);
  Finish(Ctx, Key, AADLen, Len, Tag);
end;

procedure CRYPTO_gcm128_decrypt(const Key: TGCM128_KEY; IV: PByte; IVLen: SizeInt; AAD: PByte; AADLen: SizeInt;
  Input, Output: PByte; Len: SizeInt; Tag: PByte);
var
  Ctx: TGCM128_CONTEXT;
begin
  Start(Ctx, Key, IV, IVLen, AAD, AADLen);
  { before the input is overwritten, if both are the same }
  gcm_ghash_nohw(Ctx.Xi, Key, Input, Len);
  aes_nohw_ctr32_encrypt(Input, Output, Len, Key.Aes, @Ctx.Yi);
  Finish(Ctx, Key, AADLen, Len, Tag);
end;

end.
