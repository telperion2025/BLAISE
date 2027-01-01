{ boringssl.digest - SHA-1 and SHA-2: a short number that stands for a message of
  any length, so that nobody can find another message with the same number.
  After crypto/fipsmodule/sha/sha1.cc.inc, sha256.cc.inc, sha512.cc.inc and
  crypto/fipsmodule/digest/ of BoringSSL at the commit in versions.sh. Copyright
  1995-2016 The OpenSSL Project Authors; Pascal version copyright (c) 2026
  Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

    EVP_DigestInit(C, TEVP_MD.sha256);
    EVP_DigestUpdate(C, P, Len);       as often as there is more
    EVP_DigestFinal(C, @Hash);         EVP_MD_size(...) bytes

  or in one go: Hash := EVP_Digest(TEVP_MD.sha256, Message).

  TLS hashes everything that was said while two sides greeted each other, and
  signs that. A state is a plain record, so a copy of it is a hash that can go
  on in two ways: TLS wants the hash "so far" several times.

  What is different here:
  - One state for all, where the original has one for each and a table of
    functions.
  - No MD4 and MD5: nothing that this Chromium still accepts is signed with
    them. SHA-1 is there since the WebSocket protocol greets with it, but no
    signature may use it.
  - Without the variants in assembly for each processor. }
unit boringssl.digest;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}{$implicitexceptions off}

interface

const
  { the longest hash, and the longest block that one of them works on }
  EVP_MAX_MD_SIZE = 64;
  EVP_MAX_MD_BLOCK_SIZE = 128;

type
  TEVP_MD = (sha1, sha224, sha256, sha384, sha512);

  { a hash that is being made }
  TEVP_MD_CTX = record
    Md: TEVP_MD;
    { how many bytes went in, and how many of them wait in Data for a full block }
    Total: QWord;
    Num: LongInt;
    Data: array[0..EVP_MAX_MD_BLOCK_SIZE - 1] of Byte;
    { the state: words of 32 bits for SHA-1 and SHA-256, of 64 for SHA-512 }
    case Boolean of
      False: (H32: array[0..7] of LongWord);
      True: (H64: array[0..7] of QWord);
  end;

{ how long the hash is, in bytes }
function EVP_MD_size(Md: TEVP_MD): LongInt; inline;
{ how many bytes are worked on at a time, which HMAC needs to know }
function EVP_MD_block_size(Md: TEVP_MD): LongInt; inline;

procedure EVP_DigestInit(out C: TEVP_MD_CTX; Md: TEVP_MD);
procedure EVP_DigestUpdate(var C: TEVP_MD_CTX; P: Pointer; Len: SizeInt); overload;
procedure EVP_DigestUpdate(var C: TEVP_MD_CTX; const S: RawByteString); overload;
{ Ends it: the state cannot be used afterwards. }
procedure EVP_DigestFinal(var C: TEVP_MD_CTX; Hash: PByte); overload;
function EVP_DigestFinal(var C: TEVP_MD_CTX): RawByteString; overload;

function EVP_Digest(Md: TEVP_MD; const S: RawByteString): RawByteString;

implementation

uses boringssl.internal;

const
  kSize: array[TEVP_MD] of LongInt = (20, 28, 32, 48, 64);

  { Where each one starts: the first bits of the square roots of small primes,
    chosen so that everybody can see there is no trick in them. }
  kInit32: array[TEVP_MD.sha1..TEVP_MD.sha256, 0..7] of LongWord = (
    ($67452301, $EFCDAB89, $98BADCFE, $10325476, $C3D2E1F0, 0, 0, 0),
    ($C1059ED8, $367CD507, $3070DD17, $F70E5939, $FFC00B31, $68581511, $64F98FA7, $BEFA4FA4),
    ($6A09E667, $BB67AE85, $3C6EF372, $A54FF53A, $510E527F, $9B05688C, $1F83D9AB, $5BE0CD19));
  kInit64: array[TEVP_MD.sha384..TEVP_MD.sha512, 0..7] of QWord = (
    (QWord($CBBB9D5DC1059ED8), QWord($629A292A367CD507), QWord($9159015A3070DD17), QWord($152FECD8F70E5939),
     QWord($67332667FFC00B31), QWord($8EB44A8768581511), QWord($DB0C2E0D64F98FA7), QWord($47B5481DBEFA4FA4)),
    (QWord($6A09E667F3BCC908), QWord($BB67AE8584CAA73B), QWord($3C6EF372FE94F82B), QWord($A54FF53A5F1D36F1),
     QWord($510E527FADE682D1), QWord($9B05688C2B3E6C1F), QWord($1F83D9ABFB41BD6B), QWord($5BE0CD19137E2179)));

  { one constant for each round: the first bits of the cube roots of the primes }
  K256: array[0..63] of LongWord = (
    $428A2F98, $71374491, $B5C0FBCF, $E9B5DBA5, $3956C25B, $59F111F1, $923F82A4, $AB1C5ED5,
    $D807AA98, $12835B01, $243185BE, $550C7DC3, $72BE5D74, $80DEB1FE, $9BDC06A7, $C19BF174,
    $E49B69C1, $EFBE4786, $0FC19DC6, $240CA1CC, $2DE92C6F, $4A7484AA, $5CB0A9DC, $76F988DA,
    $983E5152, $A831C66D, $B00327C8, $BF597FC7, $C6E00BF3, $D5A79147, $06CA6351, $14292967,
    $27B70A85, $2E1B2138, $4D2C6DFC, $53380D13, $650A7354, $766A0ABB, $81C2C92E, $92722C85,
    $A2BFE8A1, $A81A664B, $C24B8B70, $C76C51A3, $D192E819, $D6990624, $F40E3585, $106AA070,
    $19A4C116, $1E376C08, $2748774C, $34B0BCB5, $391C0CB3, $4ED8AA4A, $5B9CCA4F, $682E6FF3,
    $748F82EE, $78A5636F, $84C87814, $8CC70208, $90BEFFFA, $A4506CEB, $BEF9A3F7, $C67178F2);
  K512: array[0..79] of QWord = (
    QWord($428A2F98D728AE22), QWord($7137449123EF65CD), QWord($B5C0FBCFEC4D3B2F), QWord($E9B5DBA58189DBBC),
    QWord($3956C25BF348B538), QWord($59F111F1B605D019), QWord($923F82A4AF194F9B), QWord($AB1C5ED5DA6D8118),
    QWord($D807AA98A3030242), QWord($12835B0145706FBE), QWord($243185BE4EE4B28C), QWord($550C7DC3D5FFB4E2),
    QWord($72BE5D74F27B896F), QWord($80DEB1FE3B1696B1), QWord($9BDC06A725C71235), QWord($C19BF174CF692694),
    QWord($E49B69C19EF14AD2), QWord($EFBE4786384F25E3), QWord($0FC19DC68B8CD5B5), QWord($240CA1CC77AC9C65),
    QWord($2DE92C6F592B0275), QWord($4A7484AA6EA6E483), QWord($5CB0A9DCBD41FBD4), QWord($76F988DA831153B5),
    QWord($983E5152EE66DFAB), QWord($A831C66D2DB43210), QWord($B00327C898FB213F), QWord($BF597FC7BEEF0EE4),
    QWord($C6E00BF33DA88FC2), QWord($D5A79147930AA725), QWord($06CA6351E003826F), QWord($142929670A0E6E70),
    QWord($27B70A8546D22FFC), QWord($2E1B21385C26C926), QWord($4D2C6DFC5AC42AED), QWord($53380D139D95B3DF),
    QWord($650A73548BAF63DE), QWord($766A0ABB3C77B2A8), QWord($81C2C92E47EDAEE6), QWord($92722C851482353B),
    QWord($A2BFE8A14CF10364), QWord($A81A664BBC423001), QWord($C24B8B70D0F89791), QWord($C76C51A30654BE30),
    QWord($D192E819D6EF5218), QWord($D69906245565A910), QWord($F40E35855771202A), QWord($106AA07032BBD1B8),
    QWord($19A4C116B8D2D0C8), QWord($1E376C085141AB53), QWord($2748774CDF8EEB99), QWord($34B0BCB5E19B48A8),
    QWord($391C0CB3C5C95A63), QWord($4ED8AA4AE3418ACB), QWord($5B9CCA4F7763E373), QWord($682E6FF3D6B2B8A3),
    QWord($748F82EE5DEFB2FC), QWord($78A5636F43172F60), QWord($84C87814A1F0AB72), QWord($8CC702081A6439EC),
    QWord($90BEFFFA23631E28), QWord($A4506CEBDE82BDE9), QWord($BEF9A3F7B2C67915), QWord($C67178F2E372532B),
    QWord($CA273ECEEA26619C), QWord($D186B8C721C0C207), QWord($EADA7DD6CDE0EB1E), QWord($F57D4F7FEE6ED178),
    QWord($06F067AA72176FBA), QWord($0A637DC5A2C898A6), QWord($113F9804BEF90DAE), QWord($1B710B35131C471B),
    QWord($28DB77F523047D84), QWord($32CAAB7B40C72493), QWord($3C9EBE0A15C9BEBC), QWord($431D67C49C100D4C),
    QWord($4CC5D4BECB3E42B6), QWord($597F299CFC657E2A), QWord($5FCB6FAB3AD6FAEC), QWord($6C44198C4A475817));

function EVP_MD_size(Md: TEVP_MD): LongInt;
begin
  Result := kSize[Md];
end;

function EVP_MD_block_size(Md: TEVP_MD): LongInt;
begin
  if Md >= TEVP_MD.sha384 then Result := 128 else Result := 64;
end;

{ SHA-1: 80 rounds over 16 words of the message and 64 more that are mixed from
  them. The four kinds of rounds differ in how B, C and D are combined. }
procedure sha1_block_data_order(H: PLongWord; Data: PByte; NumBlocks: SizeInt);
var
  W: array[0..79] of LongWord;
  A, B, C, D, E, T: LongWord;
  I: LongInt;
begin
  while NumBlocks > 0 do
  begin
    for I := 0 to 15 do W[I] := CRYPTO_load_u32_be(Data + 4 * I);
    for I := 16 to 79 do W[I] := RolDWord(W[I - 3] xor W[I - 8] xor W[I - 14] xor W[I - 16], 1);
    A := H[0]; B := H[1]; C := H[2]; D := H[3]; E := H[4];
    for I := 0 to 79 do
    begin
      T := RolDWord(A, 5) + E + W[I];
      case I of
        { B chooses between C and D }
        0..19: T := T + $5A827999 + (((C xor D) and B) xor D);
        20..39: T := T + $6ED9EBA1 + (B xor C xor D);
        { what most of the three say }
        40..59: T := T + $8F1BBCDC + ((B and C) or ((B or C) and D));
      else
        T := T + $CA62C1D6 + (B xor C xor D);
      end;
      E := D; D := C; C := RolDWord(B, 30); B := A; A := T;
    end;
    Inc(H[0], A); Inc(H[1], B); Inc(H[2], C); Inc(H[3], D); Inc(H[4], E);
    Inc(Data, 64);
    Dec(NumBlocks);
  end;
end;

{ SHA-256: the message is spread over 64 words, and each is stirred into eight
  words of state by one round. }
procedure sha256_block_data_order(H: PLongWord; Data: PByte; NumBlocks: SizeInt);
var
  W: array[0..63] of LongWord;
  A, B, C, D, E, F, G, HH, T1, T2, X: LongWord;
  I: LongInt;
begin
  while NumBlocks > 0 do
  begin
    for I := 0 to 15 do W[I] := CRYPTO_load_u32_be(Data + 4 * I);
    for I := 16 to 63 do
    begin
      X := W[I - 15];
      T1 := RorDWord(X, 7) xor RorDWord(X, 18) xor (X shr 3);
      X := W[I - 2];
      T2 := RorDWord(X, 17) xor RorDWord(X, 19) xor (X shr 10);
      W[I] := W[I - 16] + T1 + W[I - 7] + T2;
    end;
    A := H[0]; B := H[1]; C := H[2]; D := H[3]; E := H[4]; F := H[5]; G := H[6]; HH := H[7];
    for I := 0 to 63 do
    begin
      T1 := HH + (RorDWord(E, 6) xor RorDWord(E, 11) xor RorDWord(E, 25)) + (((F xor G) and E) xor G) + K256[I] + W[I];
      T2 := (RorDWord(A, 2) xor RorDWord(A, 13) xor RorDWord(A, 22)) + ((A and B) or ((A or B) and C));
      HH := G; G := F; F := E; E := D + T1;
      D := C; C := B; B := A; A := T1 + T2;
    end;
    Inc(H[0], A); Inc(H[1], B); Inc(H[2], C); Inc(H[3], D);
    Inc(H[4], E); Inc(H[5], F); Inc(H[6], G); Inc(H[7], HH);
    Inc(Data, 64);
    Dec(NumBlocks);
  end;
end;

{ SHA-512 is the same with words of 64 bits, other rotations and 80 rounds. }
procedure sha512_block_data_order(H: PQWord; Data: PByte; NumBlocks: SizeInt);
var
  W: array[0..79] of QWord;
  A, B, C, D, E, F, G, HH, T1, T2, X: QWord;
  I: LongInt;
begin
  while NumBlocks > 0 do
  begin
    for I := 0 to 15 do W[I] := CRYPTO_load_u64_be(Data + 8 * I);
    for I := 16 to 79 do
    begin
      X := W[I - 15];
      T1 := RorQWord(X, 1) xor RorQWord(X, 8) xor (X shr 7);
      X := W[I - 2];
      T2 := RorQWord(X, 19) xor RorQWord(X, 61) xor (X shr 6);
      W[I] := W[I - 16] + T1 + W[I - 7] + T2;
    end;
    A := H[0]; B := H[1]; C := H[2]; D := H[3]; E := H[4]; F := H[5]; G := H[6]; HH := H[7];
    for I := 0 to 79 do
    begin
      T1 := HH + (RorQWord(E, 14) xor RorQWord(E, 18) xor RorQWord(E, 41)) + (((F xor G) and E) xor G) + K512[I] + W[I];
      T2 := (RorQWord(A, 28) xor RorQWord(A, 34) xor RorQWord(A, 39)) + ((A and B) or ((A or B) and C));
      HH := G; G := F; F := E; E := D + T1;
      D := C; C := B; B := A; A := T1 + T2;
    end;
    Inc(H[0], A); Inc(H[1], B); Inc(H[2], C); Inc(H[3], D);
    Inc(H[4], E); Inc(H[5], F); Inc(H[6], G); Inc(H[7], HH);
    Inc(Data, 128);
    Dec(NumBlocks);
  end;
end;

{ full blocks go to the right one }
procedure Blocks(var C: TEVP_MD_CTX; P: PByte; NumBlocks: SizeInt);
begin
  case C.Md of
    TEVP_MD.sha1: sha1_block_data_order(@C.H32, P, NumBlocks);
    TEVP_MD.sha224, TEVP_MD.sha256: sha256_block_data_order(@C.H32, P, NumBlocks);
  else
    sha512_block_data_order(@C.H64, P, NumBlocks);
  end;
end;

procedure EVP_DigestInit(out C: TEVP_MD_CTX; Md: TEVP_MD);
begin
  C.Md := Md;
  C.Total := 0;
  C.Num := 0;
  if Md >= TEVP_MD.sha384 then Move(kInit64[Md], C.H64, SizeOf(C.H64)) else Move(kInit32[Md], C.H32, SizeOf(C.H32));
end;

{ After crypto_md32_update: what is left from last time is filled up first, then
  full blocks are taken from where they are, and the rest is kept. }
procedure EVP_DigestUpdate(var C: TEVP_MD_CTX; P: Pointer; Len: SizeInt);
var
  Block, N: SizeInt;
  Data: PByte;
begin
  if Len <= 0 then Exit;
  Data := P;
  Block := EVP_MD_block_size(C.Md);
  Inc(C.Total, Len);
  if C.Num > 0 then
  begin
    N := Block - C.Num;
    if N > Len then N := Len;
    Move(Data^, C.Data[C.Num], N);
    Inc(C.Num, N);
    Inc(Data, N);
    Dec(Len, N);
    if C.Num < Block then Exit;
    Blocks(C, @C.Data, 1);
    C.Num := 0;
  end;
  N := Len div Block;
  if N > 0 then
  begin
    Blocks(C, Data, N);
    Inc(Data, N * Block);
    Dec(Len, N * Block);
  end;
  if Len > 0 then
  begin
    Move(Data^, C.Data, Len);
    C.Num := Len;
  end;
end;

procedure EVP_DigestUpdate(var C: TEVP_MD_CTX; const S: RawByteString);
begin
  EVP_DigestUpdate(C, Pointer(S), System.Length(S));
end;

{ After crypto_md32_final: a one bit, zeros, and the length of the message in
  bits fill the last block. So no message is the beginning of another. }
procedure EVP_DigestFinal(var C: TEVP_MD_CTX; Hash: PByte);
var
  Block, LengthSize, I: LongInt;
begin
  Block := EVP_MD_block_size(C.Md);
  { the length has 8 bytes, or 16 for SHA-512, of which the upper 8 stay 0 }
  LengthSize := Block div 8;
  C.Data[C.Num] := $80;
  Inc(C.Num);
  if C.Num > Block - LengthSize then
  begin
    { no room for the length: one more block }
    FillChar(C.Data[C.Num], Block - C.Num, 0);
    Blocks(C, @C.Data, 1);
    C.Num := 0;
  end;
  FillChar(C.Data[C.Num], Block - C.Num, 0);
  CRYPTO_store_u64_be(@C.Data[Block - 8], C.Total shl 3);
  Blocks(C, @C.Data, 1);
  if Block = 128 then
    for I := 0 to EVP_MD_size(C.Md) div 8 - 1 do CRYPTO_store_u64_be(Hash + 8 * I, C.H64[I])
  else
    for I := 0 to EVP_MD_size(C.Md) div 4 - 1 do CRYPTO_store_u32_be(Hash + 4 * I, C.H32[I]);
end;

function EVP_DigestFinal(var C: TEVP_MD_CTX): RawByteString;
begin
  SetLength(Result, EVP_MD_size(C.Md));
  EVP_DigestFinal(C, Pointer(Result));
end;

function EVP_Digest(Md: TEVP_MD; const S: RawByteString): RawByteString;
var
  C: TEVP_MD_CTX;
begin
  EVP_DigestInit(C, Md);
  EVP_DigestUpdate(C, S);
  Result := EVP_DigestFinal(C);
end;

end.
