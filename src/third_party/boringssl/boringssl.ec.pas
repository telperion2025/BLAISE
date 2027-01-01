{ boringssl.ec - the curves P-256, P-384 and P-521 of the American standard: agreeing
  on a secret with them, and checking signatures. After
  crypto/fipsmodule/ec/ec.cc.inc, felem.cc.inc, scalar.cc.inc, simple.cc.inc,
  simple_mul.cc.inc, ec_montgomery.cc.inc, wnaf.cc.inc and oct.cc.inc,
  crypto/fipsmodule/ecdsa/ecdsa.cc.inc and crypto/ecdsa/ecdsa_asn1.cc of BoringSSL
  at the commit in versions.sh. Copyright 2001-2016 The OpenSSL Project Authors,
  Copyright (c) 2002 Oracle and/or its affiliates, Copyright 2015-2018 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0, see
  licences/apache-2.0.txt.

  A curve is all points x, y with y^2 = x^3 - 3x + b, modulo a prime p, and one more
  point that is "at infinity" and counts as zero. A line through two points meets
  the curve in a third; mirrored, that is their sum. The point G added to itself as
  many times as the order n says is zero again. Whoever takes a number k times G
  makes a public key of a private one.

  To add points one would have to divide. So a point is kept as X, Y, Z, which means
  x = X / Z^2 and y = Y / Z^3, and there is one division at the end. Zero has Z = 0.
  Coordinates are always in Montgomery's form: see boringssl.bn.

  What is different here:
  - One arithmetic for all three curves. The original has special ones for P-256,
    which it uses most, with tables in assembly: it is many times faster.
  - Neither P-224 nor curves of one's own, and no private key that lives longer than
    an exchange, so nothing is signed.
  - A public key must have both coordinates. The form with only x and a sign is
    allowed by the standards, but nobody has it in a certificate for the web. }
unit boringssl.ec;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}{$implicitexceptions off}

interface

const
  { P-521 has 17 words of 32 bits, and 66 bytes }
  EC_MAX_WORDS = 17;
  EC_MAX_BYTES = 66;

type
  TEC_Curve = (P256, P384, P521);

  { a number modulo p in Montgomery's form, and one modulo n that is not }
  TEC_FELEM = array[0..EC_MAX_WORDS - 1] of LongWord;
  TEC_SCALAR = TEC_FELEM;

  PEC_JACOBIAN = ^TEC_JACOBIAN;
  TEC_JACOBIAN = record
    X, Y, Z: TEC_FELEM;
  end;

  { an odd modulus with what Montgomery's arithmetic needs }
  TBN_MONT_CTX = record
    N, RR: TEC_FELEM;
    N0: LongWord;
  end;

  PEC_GROUP = ^TEC_GROUP;
  TEC_GROUP = record
    Curve: TEC_Curve;
    { p, and n }
    Field, Order: TBN_MONT_CTX;
    B: TEC_FELEM;
    Generator: TEC_JACOBIAN;
    { words of both, which are the same, and bits and bytes of both }
    Width, Bits, Bytes: LongInt;
  end;

  { a public key }
  TEC_PublicKey = record
    Group: PEC_GROUP;
    Point: TEC_JACOBIAN;
  end;

function EC_GROUP(Curve: TEC_Curve): PEC_GROUP;

{ The byte 4, x and y. False if that is not a point of the curve: a key that is on
  another curve would give away bits of the private one. }
function EC_POINT_oct2point(out Key: TEC_PublicKey; Curve: TEC_Curve; Data: PByte; Len: SizeInt): Boolean;
function EC_POINT_point2oct(const Key: TEC_PublicKey): RawByteString;

{ A private key is as many bytes as the order has. False if it is not between 1 and
  n - 1. }
function EC_KEY_public_from_private(out Key: TEC_PublicKey; Curve: TEC_Curve; const PrivateKey: RawByteString): Boolean;
{ a random one }
procedure EC_KEY_generate_key(out Key: TEC_PublicKey; out PrivateKey: RawByteString; Curve: TEC_Curve);
{ The secret of both sides: x of the peer's point times our number. '' if it is no use. }
function ECDH_compute_key(const PrivateKey: RawByteString; const Peer: TEC_PublicKey): RawByteString;

{ Whether Sig is a signature of Digest: DER, a sequence of the integers r and s }
function ECDSA_verify(const Digest, Sig: RawByteString; const Key: TEC_PublicKey): Boolean;

implementation

uses blaise.platform, boringssl.internal, boringssl.bn, boringssl.bytestring;

type
  TCurveText = record
    Bits: LongInt;
    P, Order, B, X, Y: AnsiString;
  end;

const
  kCurves: array[TEC_Curve] of TCurveText = (
    (Bits: 256;
      P: 'FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF';
      Order: 'FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551';
      B: '5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B';
      X: '6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296';
      Y: '4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5'),
    (Bits: 384;
      P: 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFFFF0000000000000000FFFFFFFF';
      Order: 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973';
      B: 'B3312FA7E23EE7E4988E056BE3F82D19181D9C6EFE8141120314088F5013875AC656398D8A2ED19D2A85C8EDD3EC2AEF';
      X: 'AA87CA22BE8B05378EB1C71EF320AD746E1D3B628BA79B9859F741E082542A385502F25DBF55296C3A545E3872760AB7';
      Y: '3617DE4A96262C6F5D9E98BF9292DC29F8F41DBD289A147CE9DA3113B5F0B8C00A60B1CE1D7E819D7A431D7C90EA0E5F'),
    (Bits: 521;
      P: '01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF' +
        'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF';
      Order: '01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA51868783BF2F966B7FCC0148F709' +
        'A5D03BB5C9B8899C47AEBB6FB71E91386409';
      B: '0051953EB9618E1C9A1F929A21A0B68540EEA2DA725B99B315F3B8B489918EF109E156193951EC7E937B1652C0BD3BB1' +
        'BF073573DF883D2C34F1EF451FD46B503F00';
      X: '00C6858E06B70404E9CD9E3ECB662395B4429C648139053FB521F828AF606B4D3DBAA14B5E77EFE75928FE1DC127A2FF' +
        'A8DE3348B3C1856A429BF97E7E31C2E5BD66';
      Y: '011839296A789A3BC0045C8A5FB42C7D1BD998F54449579B446817AFBD17273E662C97EE72995EF42640C550B9013FAD' +
        '0761353C7086A272C24088BE94769FD16650'));

var
  Groups: array[TEC_Curve] of TEC_GROUP;
  { which of them are ready }
  Built: set of TEC_Curve;

{ --- numbers modulo p --- }

procedure ec_felem_mul(const Group: TEC_GROUP; out R: TEC_FELEM; const A, B: TEC_FELEM); inline;
begin
  bn_mul_mont(@R, @A, @B, @Group.Field.N, Group.Field.N0, Group.Width);
end;

procedure ec_felem_sqr(const Group: TEC_GROUP; out R: TEC_FELEM; const A: TEC_FELEM); inline;
begin
  bn_mul_mont(@R, @A, @A, @Group.Field.N, Group.Field.N0, Group.Width);
end;

procedure ec_felem_add(const Group: TEC_GROUP; out R: TEC_FELEM; const A, B: TEC_FELEM); inline;
begin
  bn_mod_add_words(@R, @A, @B, @Group.Field.N, Group.Width);
end;

procedure ec_felem_sub(const Group: TEC_GROUP; out R: TEC_FELEM; const A, B: TEC_FELEM); inline;
begin
  bn_mod_sub_words(@R, @A, @B, @Group.Field.N, Group.Width);
end;

{ ones if A is not 0 }
function ec_felem_non_zero_mask(const Group: TEC_GROUP; const A: TEC_FELEM): LongWord; inline;
begin
  Result := not constant_time_is_zero_w(bn_or_words(@A, Group.Width));
end;

procedure ec_felem_select(const Group: TEC_GROUP; out R: TEC_FELEM; Mask: LongWord; const A, B: TEC_FELEM); inline;
begin
  bn_select_words(@R, Mask, @A, @B, Group.Width);
end;

{ into Montgomery's form, and out of it }
procedure ToMontgomery(const Ctx: TBN_MONT_CTX; Width: LongInt; out R: TEC_FELEM; const A: TEC_FELEM);
begin
  bn_mul_mont(@R, @A, @Ctx.RR, @Ctx.N, Ctx.N0, Width);
end;

procedure FromMontgomery(const Ctx: TBN_MONT_CTX; Width: LongInt; out R: TEC_FELEM; const A: TEC_FELEM);
var
  One: TEC_FELEM;
begin
  FillChar(One, SizeOf(One), 0);
  One[0] := 1;
  bn_mul_mont(@R, @A, @One, @Ctx.N, Ctx.N0, Width);
end;

{ After bn_mod_inverse0_prime_mont_small: 1 / A modulo a prime N is A to the power of
  N - 2, and 0 for 0. Which bits N has is no secret, so only its ones multiply. }
procedure Inverse0(const Ctx: TBN_MONT_CTX; Width: LongInt; out R: TEC_FELEM; const A: TEC_FELEM);
var
  Exponent, Two, Base: TEC_FELEM;
  Bit: LongInt;
begin
  Base := A;
  FillChar(Two, SizeOf(Two), 0);
  Two[0] := 2;
  bn_sub_words(@Exponent, @Ctx.N, @Two, Width);
  R := Base;
  for Bit := bn_num_bits_words(@Exponent, Width) - 2 downto 0 do
  begin
    bn_mul_mont(@R, @R, @R, @Ctx.N, Ctx.N0, Width);
    if bn_is_bit_set_words(@Exponent, Width, Bit) <> 0 then bn_mul_mont(@R, @R, @Base, @Ctx.N, Ctx.N0, Width);
  end;
end;

{ --- points --- }

{ After ec_GFp_mont_dbl, for a = -3: eight products, by the formula "dbl-2001-b" of
  the Explicit-Formulas Database. It is right for zero too. R may be A. }
procedure ec_GFp_mont_dbl(const Group: TEC_GROUP; out R: TEC_JACOBIAN; const A: TEC_JACOBIAN);
var
  Delta, Gamma, Beta, T, T2, Tmp, Alpha, FourBeta, X, Z: TEC_FELEM;
begin
  { delta = Z^2, gamma = Y^2, beta = X * gamma }
  ec_felem_sqr(Group, Delta, A.Z);
  ec_felem_sqr(Group, Gamma, A.Y);
  ec_felem_mul(Group, Beta, A.X, Gamma);
  { alpha = 3 * (X - delta) * (X + delta) }
  ec_felem_sub(Group, T, A.X, Delta);
  ec_felem_add(Group, T2, A.X, Delta);
  ec_felem_add(Group, Tmp, T2, T2);
  ec_felem_add(Group, T2, T2, Tmp);
  ec_felem_mul(Group, Alpha, T, T2);
  { X' = alpha^2 - 8 * beta }
  ec_felem_sqr(Group, X, Alpha);
  ec_felem_add(Group, FourBeta, Beta, Beta);
  ec_felem_add(Group, FourBeta, FourBeta, FourBeta);
  ec_felem_add(Group, Tmp, FourBeta, FourBeta);
  ec_felem_sub(Group, X, X, Tmp);
  { Z' = (Y + Z)^2 - gamma - delta }
  ec_felem_add(Group, Delta, Gamma, Delta);
  ec_felem_add(Group, T, A.Y, A.Z);
  ec_felem_sqr(Group, Z, T);
  ec_felem_sub(Group, Z, Z, Delta);
  { Y' = alpha * (4 * beta - X') - 8 * gamma^2 }
  ec_felem_sub(Group, T, FourBeta, X);
  ec_felem_add(Group, Gamma, Gamma, Gamma);
  ec_felem_sqr(Group, Gamma, Gamma);
  ec_felem_mul(Group, T, Alpha, T);
  ec_felem_add(Group, Gamma, Gamma, Gamma);
  ec_felem_sub(Group, R.Y, T, Gamma);
  R.X := X;
  R.Z := Z;
end;

{ After ec_GFp_mont_add: "add-2007-bl". The formula is wrong if one of the points is
  zero, which is put right by masks at the end, and if both are the same. The latter
  is a branch, but can happen only when nothing is secret. R may be A or B. }
procedure ec_GFp_mont_add(const Group: TEC_GROUP; out R: TEC_JACOBIAN; const A, B: TEC_JACOBIAN);
var
  X, Y, Z, Z1Z1, Z2Z2, U1, U2, S1, S2, TwoZ1Z2, H, Rr, I, J, V, T: TEC_FELEM;
  Z1Nz, Z2Nz: LongWord;
begin
  Z1Nz := ec_felem_non_zero_mask(Group, A.Z);
  Z2Nz := ec_felem_non_zero_mask(Group, B.Z);
  { u1 = x1 * z2^2 and u2 = x2 * z1^2: both x over the same Z }
  ec_felem_sqr(Group, Z1Z1, A.Z);
  ec_felem_sqr(Group, Z2Z2, B.Z);
  ec_felem_mul(Group, U1, A.X, Z2Z2);
  ec_felem_add(Group, TwoZ1Z2, A.Z, B.Z);
  ec_felem_sqr(Group, TwoZ1Z2, TwoZ1Z2);
  ec_felem_sub(Group, TwoZ1Z2, TwoZ1Z2, Z1Z1);
  ec_felem_sub(Group, TwoZ1Z2, TwoZ1Z2, Z2Z2);
  { s1 = y1 * z2^3 and s2 = y2 * z1^3: the same for y }
  ec_felem_mul(Group, S1, B.Z, Z2Z2);
  ec_felem_mul(Group, S1, S1, A.Y);
  ec_felem_mul(Group, U2, B.X, Z1Z1);
  ec_felem_sub(Group, H, U2, U1);
  ec_felem_mul(Group, Z, H, TwoZ1Z2);
  ec_felem_mul(Group, S2, A.Z, Z1Z1);
  ec_felem_mul(Group, S2, S2, B.Y);
  ec_felem_sub(Group, Rr, S2, S1);
  ec_felem_add(Group, Rr, Rr, Rr);
  if not ec_felem_non_zero_mask(Group, H) and not ec_felem_non_zero_mask(Group, Rr) and Z1Nz and Z2Nz <> 0 then
  begin
    ec_GFp_mont_dbl(Group, R, A);
    Exit;
  end;
  { I = (2h)^2, J = h * I, V = u1 * I }
  ec_felem_add(Group, I, H, H);
  ec_felem_sqr(Group, I, I);
  ec_felem_mul(Group, J, H, I);
  ec_felem_mul(Group, V, U1, I);
  { X = r^2 - J - 2 * V }
  ec_felem_sqr(Group, X, Rr);
  ec_felem_sub(Group, X, X, J);
  ec_felem_sub(Group, X, X, V);
  ec_felem_sub(Group, X, X, V);
  { Y = r * (V - X) - 2 * s1 * J }
  ec_felem_sub(Group, Y, V, X);
  ec_felem_mul(Group, Y, Y, Rr);
  ec_felem_mul(Group, T, S1, J);
  ec_felem_sub(Group, Y, Y, T);
  ec_felem_sub(Group, Y, Y, T);
  { if A is zero, B; if B is zero, A }
  ec_felem_select(Group, X, Z1Nz, X, B.X);
  ec_felem_select(Group, Y, Z1Nz, Y, B.Y);
  ec_felem_select(Group, Z, Z1Nz, Z, B.Z);
  ec_felem_select(Group, X, Z2Nz, X, A.X);
  ec_felem_select(Group, Y, Z2Nz, Y, A.Y);
  ec_felem_select(Group, Z, Z2Nz, Z, A.Z);
  R.X := X;
  R.Y := Y;
  R.Z := Z;
end;

{ After ec_GFp_mont_mul: P times a secret number. A table has 0 to 31 times P, and for
  every five bits of the number one entry is added. All entries are read each time, and
  a mask keeps the right one. }
procedure ec_GFp_mont_mul(const Group: TEC_GROUP; out R: TEC_JACOBIAN; const P: TEC_JACOBIAN;
  const Scalar: TEC_SCALAR);
var
  Precomp: array[0..31] of TEC_JACOBIAN;
  Sum, Tmp: TEC_JACOBIAN;
  I, J: LongInt;
  Window, Mask: LongWord;
begin
  FillChar(Precomp[0], SizeOf(TEC_JACOBIAN), 0);
  Precomp[1] := P;
  for J := 2 to 31 do
    if Odd(J) then
      ec_GFp_mont_add(Group, Precomp[J], Precomp[1], Precomp[J - 1])
    else
      ec_GFp_mont_dbl(Group, Precomp[J], Precomp[J div 2]);
  FillChar(Sum, SizeOf(Sum), 0);
  I := (Group.Bits - 1) div 5 * 5;
  while I >= 0 do
  begin
    { five more bits: 32 times what there is }
    if I < (Group.Bits - 1) div 5 * 5 then
      for J := 1 to 5 do ec_GFp_mont_dbl(Group, Sum, Sum);
    Window := 0;
    for J := 4 downto 0 do Window := Window shl 1 or bn_is_bit_set_words(@Scalar, Group.Width, I + J);
    FillChar(Tmp, SizeOf(Tmp), 0);
    for J := 0 to 31 do
    begin
      Mask := constant_time_eq_w(J, Window);
      ec_felem_select(Group, Tmp.X, Mask, Precomp[J].X, Tmp.X);
      ec_felem_select(Group, Tmp.Y, Mask, Precomp[J].Y, Tmp.Y);
      ec_felem_select(Group, Tmp.Z, Mask, Precomp[J].Z, Tmp.Z);
    end;
    ec_GFp_mont_add(Group, Sum, Sum, Tmp);
    Dec(I, 5);
  end;
  R := Sum;
  OPENSSL_cleanse(@Tmp, SizeOf(Tmp));
end;

{ --- the same faster, for numbers that everybody knows --- }

type
  TwNAF = array[0..EC_MAX_BYTES * 8] of ShortInt;
  { 1, 3, 5 and so on to 15 times a point }
  TOdds = array[0..7] of TEC_JACOBIAN;

{ After ec_compute_wNAF: writes a number with the digits 0 and odd ones from -15 to 15,
  so that after each digit that is not 0 there are at least four that are. Few digits
  are few additions. }
procedure ec_compute_wNAF(const Group: TEC_GROUP; out Digits: TwNAF; const Scalar: TEC_SCALAR; Bits: LongInt);
const
  W = 4;
  Bit = 1 shl W;
  NextBit = Bit shl 1;
  Mask = NextBit - 1;
var
  Window, Digit, J: LongInt;
begin
  Window := Scalar[0] and Mask;
  for J := 0 to Bits do
  begin
    Digit := 0;
    if Odd(Window) then
    begin
      Digit := Window;
      if Window and Bit <> 0 then
      begin
        { a negative digit, and one more in the next place }
        Digit := Window - NextBit;
        { but not at the end, where that would make the number longer }
        if J + W + 1 >= Bits then Digit := Window and (Mask shr 1);
      end;
      Dec(Window, Digit);
    end;
    Digits[J] := Digit;
    Window := Window shr 1 + Bit * LongInt(bn_is_bit_set_words(@Scalar, Group.Width, J + W + 1));
  end;
end;

procedure compute_precomp(const Group: TEC_GROUP; out Odds: TOdds; const P: TEC_JACOBIAN);
var
  TwoP: TEC_JACOBIAN;
  I: LongInt;
begin
  Odds[0] := P;
  ec_GFp_mont_dbl(Group, TwoP, P);
  for I := 1 to 7 do ec_GFp_mont_add(Group, Odds[I], Odds[I - 1], TwoP);
end;

{ After ec_GFp_mont_mul_public_batch: GScalar * G + PScalar * P. Both sums are made at
  the same time, so that the doublings are only needed once. }
procedure ec_GFp_mont_mul_public(const Group: TEC_GROUP; out R: TEC_JACOBIAN; const GScalar: TEC_SCALAR;
  const P: TEC_JACOBIAN; const PScalar: TEC_SCALAR);
var
  GDigits, PDigits: TwNAF;
  GOdds, POdds: TOdds;
  Sum: TEC_JACOBIAN;
  K: LongInt;

  procedure AddDigit(const Odds: TOdds; Digit: LongInt);
  var
    T: TEC_JACOBIAN;
    Zero: TEC_FELEM;
  begin
    if Digit = 0 then Exit;
    T := Odds[Abs(Digit) shr 1];
    if Digit < 0 then
    begin
      { minus a point is its mirror image }
      FillChar(Zero, SizeOf(Zero), 0);
      ec_felem_sub(Group, T.Y, Zero, T.Y);
    end;
    ec_GFp_mont_add(Group, Sum, Sum, T);
  end;

begin
  ec_compute_wNAF(Group, GDigits, GScalar, Group.Bits);
  compute_precomp(Group, GOdds, Group.Generator);
  ec_compute_wNAF(Group, PDigits, PScalar, Group.Bits);
  compute_precomp(Group, POdds, P);
  FillChar(Sum, SizeOf(Sum), 0);
  for K := Group.Bits downto 0 do
  begin
    ec_GFp_mont_dbl(Group, Sum, Sum);
    AddDigit(GOdds, GDigits[K]);
    AddDigit(POdds, PDigits[K]);
  end;
  R := Sum;
end;

{ x and y without Z, no longer in Montgomery's form. False for zero, which has none. }
function GetAffine(const Group: TEC_GROUP; const P: TEC_JACOBIAN; out X, Y: TEC_FELEM): Boolean;
var
  Z1, Z2: TEC_FELEM;
begin
  Result := ec_felem_non_zero_mask(Group, P.Z) <> 0;
  if not Result then Exit;
  Inverse0(Group.Field, Group.Width, Z2, P.Z);
  ec_felem_sqr(Group, Z1, Z2);
  ec_felem_mul(Group, X, P.X, Z1);
  ec_felem_mul(Group, Z1, Z1, Z2);
  ec_felem_mul(Group, Y, P.Y, Z1);
  FromMontgomery(Group.Field, Group.Width, X, X);
  FromMontgomery(Group.Field, Group.Width, Y, Y);
end;

{ --- the curves --- }

procedure FromHex(out R: TEC_FELEM; const S: AnsiString);
var
  I, Digit: LongInt;
begin
  FillChar(R, SizeOf(R), 0);
  for I := 0 to System.Length(S) - 1 do
  begin
    Digit := Ord(S[System.Length(S) - I]) - 48;
    if Digit > 9 then Dec(Digit, 7);
    R[I shr 3] := R[I shr 3] or LongWord(Digit) shl (4 * (I and 7));
  end;
end;

{ made when it is wanted for the first time }
function EC_GROUP(Curve: TEC_Curve): PEC_GROUP;

  procedure Prepare(out Ctx: TBN_MONT_CTX; const N: AnsiString);
  begin
    FromHex(Ctx.N, N);
    Ctx.N0 := bn_mont_n0(Ctx.N[0]);
    bn_mont_rr(@Ctx.RR, @Ctx.N, Ctx.N0, Result.Width);
  end;

  procedure Element(out R: TEC_FELEM; const S: AnsiString);
  begin
    FromHex(R, S);
    ToMontgomery(Result.Field, Result.Width, R, R);
  end;

begin
  Result := @Groups[Curve];
  if Curve in Built then Exit;
  Result.Curve := Curve;
  Result.Bits := kCurves[Curve].Bits;
  Result.Bytes := (Result.Bits + 7) div 8;
  Result.Width := (Result.Bits + 31) div 32;
  Prepare(Result.Field, kCurves[Curve].P);
  Prepare(Result.Order, kCurves[Curve].Order);
  Element(Result.B, kCurves[Curve].B);
  Element(Result.Generator.X, kCurves[Curve].X);
  Element(Result.Generator.Y, kCurves[Curve].Y);
  Element(Result.Generator.Z, '1');
  Include(Built, Curve);
end;

{ --- public keys --- }

function EC_POINT_oct2point(out Key: TEC_PublicKey; Curve: TEC_Curve; Data: PByte; Len: SizeInt): Boolean;
var
  Group: PEC_GROUP;
  Lhs, Rhs, T: TEC_FELEM;
begin
  Group := EC_GROUP(Curve);
  Result := False;
  Key.Group := Group;
  if (Len <> 1 + 2 * Group.Bytes) or (Data[0] <> 4) then Exit;
  bn_big_endian_to_words(@Key.Point.X, EC_MAX_WORDS, Data + 1, Group.Bytes);
  bn_big_endian_to_words(@Key.Point.Y, EC_MAX_WORDS, Data + 1 + Group.Bytes, Group.Bytes);
  if not bn_less_than_words(@Key.Point.X, @Group.Field.N, Group.Width) or
    not bn_less_than_words(@Key.Point.Y, @Group.Field.N, Group.Width) then Exit;
  ToMontgomery(Group.Field, Group.Width, Key.Point.X, Key.Point.X);
  ToMontgomery(Group.Field, Group.Width, Key.Point.Y, Key.Point.Y);
  Key.Point.Z := Group.Generator.Z;
  { y^2 = (x^2 - 3) * x + b }
  ec_felem_sqr(Group^, Lhs, Key.Point.Y);
  ec_felem_sqr(Group^, Rhs, Key.Point.X);
  ec_felem_add(Group^, T, Group.Generator.Z, Group.Generator.Z);
  ec_felem_add(Group^, T, T, Group.Generator.Z);
  ec_felem_sub(Group^, Rhs, Rhs, T);
  ec_felem_mul(Group^, Rhs, Rhs, Key.Point.X);
  ec_felem_add(Group^, Rhs, Rhs, Group.B);
  ec_felem_sub(Group^, Lhs, Lhs, Rhs);
  Result := ec_felem_non_zero_mask(Group^, Lhs) = 0;
end;

function EC_POINT_point2oct(const Key: TEC_PublicKey): RawByteString;
var
  X, Y: TEC_FELEM;
  Bytes: LongInt;
begin
  Result := '';
  if not GetAffine(Key.Group^, Key.Point, X, Y) then Exit;
  Bytes := Key.Group.Bytes;
  SetLength(Result, 1 + 2 * Bytes);
  Result[1] := #4;
  bn_words_to_big_endian(@Result[2], Bytes, @X, Key.Group.Width);
  bn_words_to_big_endian(@Result[2 + Bytes], Bytes, @Y, Key.Group.Width);
end;

{ after ec_scalar_from_bytes; it must be below the order, and not 0 }
function ScalarFromBytes(const Group: TEC_GROUP; out R: TEC_SCALAR; Data: PByte; Len: SizeInt): Boolean;
var
  I: SizeInt;
  High: Byte;
begin
  { more bytes than there is room for must be zeros }
  High := 0;
  for I := 0 to Len - 4 * EC_MAX_WORDS - 1 do High := High or Data[I];
  bn_big_endian_to_words(@R, EC_MAX_WORDS, Data, Len);
  Result := (High = 0) and (bn_or_words(@R[Group.Width], EC_MAX_WORDS - Group.Width) = 0) and
    bn_less_than_words(@R, @Group.Order.N, Group.Width) and (bn_or_words(@R, Group.Width) <> 0);
end;

function EC_KEY_public_from_private(out Key: TEC_PublicKey; Curve: TEC_Curve; const PrivateKey: RawByteString): Boolean;
var
  Scalar: TEC_SCALAR;
begin
  Key.Group := EC_GROUP(Curve);
  Result := ScalarFromBytes(Key.Group^, Scalar, Pointer(PrivateKey), System.Length(PrivateKey));
  if Result then ec_GFp_mont_mul(Key.Group^, Key.Point, Key.Group.Generator, Scalar);
  OPENSSL_cleanse(@Scalar, SizeOf(Scalar));
end;

{ Random bytes until they are a number in range. Bits above the order's highest are
  cleared, so that every second try or better will do. }
procedure EC_KEY_generate_key(out Key: TEC_PublicKey; out PrivateKey: RawByteString; Curve: TEC_Curve);
var
  Group: PEC_GROUP;
begin
  Group := EC_GROUP(Curve);
  repeat
    SetLength(PrivateKey, Group.Bytes);
    if not PlatformRandom(Pointer(PrivateKey), Group.Bytes) then RunError(217);
    PrivateKey[1] := AnsiChar(Ord(PrivateKey[1]) and ($FF shr (8 * Group.Bytes - Group.Bits)));
  until EC_KEY_public_from_private(Key, Curve, PrivateKey);
end;

function ECDH_compute_key(const PrivateKey: RawByteString; const Peer: TEC_PublicKey): RawByteString;
var
  Scalar: TEC_SCALAR;
  Shared: TEC_JACOBIAN;
  X, Y: TEC_FELEM;
begin
  Result := '';
  if not ScalarFromBytes(Peer.Group^, Scalar, Pointer(PrivateKey), System.Length(PrivateKey)) then Exit;
  ec_GFp_mont_mul(Peer.Group^, Shared, Peer.Point, Scalar);
  OPENSSL_cleanse(@Scalar, SizeOf(Scalar));
  if not GetAffine(Peer.Group^, Shared, X, Y) then Exit;
  SetLength(Result, Peer.Group.Bytes);
  bn_words_to_big_endian(Pointer(Result), Peer.Group.Bytes, @X, Peer.Group.Width);
end;

{ --- signatures --- }

{ After digest_to_scalar: the first bits of the hash, as many as the order has. }
procedure digest_to_scalar(const Group: TEC_GROUP; out R: TEC_SCALAR; const Digest: RawByteString);
var
  Len: LongInt;
begin
  { The order of P-521 is longer than any hash, and those of the others are whole
    bytes, so there are never bits to shift out. }
  Len := System.Length(Digest);
  if Len > Group.Bytes then Len := Group.Bytes;
  bn_big_endian_to_words(@R, EC_MAX_WORDS, Pointer(Digest), Len);
  bn_reduce_once(@R, @R, 0, @Group.Order.N, Group.Width);
end;

{ After ecdsa_verify_fixed_no_self_test. With u1 = hash / s and u2 = r / s, the point
  u1 * G + u2 * Key must have r as its x, modulo the order. }
function ECDSA_verify(const Digest, Sig: RawByteString; const Key: TEC_PublicKey): Boolean;
var
  Group: PEC_GROUP;
  Cbs, Child, RBytes, SBytes: TCBS;
  Negative, Negative2: Boolean;
  R, S, U1, U2, SInv, M, X, Y: TEC_SCALAR;
  Point: TEC_JACOBIAN;
begin
  Result := False;
  Group := Key.Group;
  Cbs := CBS_of(Sig);
  if not (CBS_get_asn1(Cbs, Child, CBS_ASN1_SEQUENCE) and (Cbs.Len = 0) and
    CBS_get_asn1(Child, RBytes, CBS_ASN1_INTEGER) and CBS_get_asn1(Child, SBytes, CBS_ASN1_INTEGER) and
    (Child.Len = 0) and CBS_is_valid_asn1_integer(RBytes, Negative) and not Negative and
    CBS_is_valid_asn1_integer(SBytes, Negative2) and not Negative2) then Exit;
  if not ScalarFromBytes(Group^, R, RBytes.Data, RBytes.Len) or
    not ScalarFromBytes(Group^, S, SBytes.Data, SBytes.Len) then Exit;
  { 1 / s in Montgomery's form. Inverse0 wants and gives that form, so what it gives for
    a plain s is 1 / s times R twice, and one of them is taken off. }
  Inverse0(Group.Order, Group.Width, SInv, S);
  FromMontgomery(Group.Order, Group.Width, SInv, SInv);
  digest_to_scalar(Group^, M, Digest);
  { a plain number times one in Montgomery's form is a plain number }
  bn_mul_mont(@U1, @M, @SInv, @Group.Order.N, Group.Order.N0, Group.Width);
  bn_mul_mont(@U2, @R, @SInv, @Group.Order.N, Group.Order.N0, Group.Width);
  ec_GFp_mont_mul_public(Group^, Point, U1, Key.Point, U2);
  if not GetAffine(Group^, Point, X, Y) then Exit;
  { x is below p, which for these curves is less than twice the order }
  bn_reduce_once(@X, @X, 0, @Group.Order.N, Group.Width);
  Result := CompareByte(X, R, 4 * Group.Width) = 0;
end;

end.
