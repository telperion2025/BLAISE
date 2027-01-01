{ v8.sha_256 - the sums by which scripts are known. After Chromium 150's v8/src/utils/sha-256.*. Copyright 2013 the
  Android Open Source Project. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.sha_256;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { 256 bits }
  TSha256Digest = array[0..31] of Byte;

  TSha256 = record
  private
    { the sum so far, and the 64 bytes that are collected for the next step }
    FState: array[0..7] of LongWord;
    FBlock: array[0..63] of Byte;
    { how many bytes there were in all }
    FCount: QWord;
    procedure Transform;
  public
    procedure Init;
    procedure Update(Value: Byte); inline;
    function Finish: TSha256Digest;
  end;

implementation

const
  { the fractions of the square roots of the first primes }
  kStart: array[0..7] of LongWord = ($6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB,
    $5BE0CD19);

  { and of the cubic roots of the first 64 }
  kRounds: array[0..63] of LongWord = ($428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5, $3956C25B, $59F111F1, $923F82A4,
    $AB1C5ED5, $D807AA98, $12835B01, $243185BE, $550C7DC3, $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174, $E49B69C1,
    $EFBE4786, $0FC19DC6, $240CA1CC, $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA, $983E5152, $A831C66D, $B00327C8,
    $BF597FC7, $C6E00BF3, $D5A79147, $06CA6351, $14292967, $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13, $650A7354,
    $766A0ABB, $81C2C92E, $92722C85, $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3, $D192E819, $D6990624, $F40E3585,
    $106AA070, $19A4C116, $1E376C08, $2748774C, $34B0BCB5, $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3, $748F82EE,
    $78A5636F, $84C87814, $8CC70208, $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2);

procedure TSha256.Init;
begin
  Move(kStart, FState, SizeOf(FState));
  FCount := 0;
end;

{ mixes one block into the sum }
procedure TSha256.Transform;
var
  W: array[0..63] of LongWord;
  S: array[0..7] of LongWord;
  I, J: LongInt;
  A, B: LongWord;
begin
  { the numbers are written with the highest byte first }
  for I := 0 to 15 do
    W[I] := LongWord(FBlock[I * 4]) shl 24 or LongWord(FBlock[I * 4 + 1]) shl 16 or
      LongWord(FBlock[I * 4 + 2]) shl 8 or FBlock[I * 4 + 3];
  { the block is spread out over 64 words }
  for I := 16 to 63 do
  begin
    A := RorDWord(W[I - 15], 7) xor RorDWord(W[I - 15], 18) xor (W[I - 15] shr 3);
    B := RorDWord(W[I - 2], 17) xor RorDWord(W[I - 2], 19) xor (W[I - 2] shr 10);
    W[I] := LongWord(W[I - 16] + A + W[I - 7] + B);
  end;
  Move(FState, S, SizeOf(S));
  { 64 rounds. Each moves the eight words on, and two of them change }
  for I := 0 to 63 do
  begin
    A := RorDWord(S[4], 6) xor RorDWord(S[4], 11) xor RorDWord(S[4], 25);
    A := LongWord(S[7] + A + ((S[4] and S[5]) xor (not S[4] and S[6])) + kRounds[I] + W[I]);
    B := RorDWord(S[0], 2) xor RorDWord(S[0], 13) xor RorDWord(S[0], 22);
    B := LongWord(B + ((S[0] and S[1]) xor (S[0] and S[2]) xor (S[1] and S[2])));
    for J := 7 downto 1 do
      S[J] := S[J - 1];
    S[4] := LongWord(S[4] + A);
    S[0] := LongWord(A + B);
  end;
  { the old sum is added, so that nobody can go back }
  for I := 0 to 7 do
    FState[I] := LongWord(FState[I] + S[I]);
end;

procedure TSha256.Update(Value: Byte);
begin
  FBlock[FCount and 63] := Value;
  Inc(FCount);
  { a block is full }
  if FCount and 63 = 0 then
    Transform;
end;

{ the end is marked by a 1, zeros, and the length in bits }
function TSha256.Finish: TSha256Digest;
var
  Bits: QWord;
  I: LongInt;
begin
  Bits := FCount * 8;
  Update($80);
  { so that the length ends a block }
  while FCount and 63 <> 56 do
    Update(0);
  for I := 7 downto 0 do
    Update(Byte(Bits shr (I * 8)));
  for I := 0 to 31 do
    Result[I] := Byte(FState[I shr 2] shr (24 - (I and 3) * 8));
end;

end.
