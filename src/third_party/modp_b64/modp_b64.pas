{ modp_b64 - bytes written with 64 characters that everything lets through.
  Ported from third_party/modp_b64/modp_b64.h and .cc, Chromium
  150.0.7871.323. Copyright (c) 2005, 2006 Nick Galbreath; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/modp_b64.txt.

  What is different here: the tables are one for each direction instead of
  three and four, as the order of the bytes in a number is not relied on. }
unit modp_b64;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  TModpDecodePolicy = (
    { as RFC 4648 has it: padded, a multiple of 4 }
    kStrict,
    { as https://infra.spec.whatwg.org/#forgiving-base64-decode has it, but
      for spaces: padding may be left out, but not be wrong }
    kForgiving,
    { any = at the end are padding }
    kNoPaddingValidation);

const
  MODP_B64_ERROR = SizeInt(-1);
  { more would not have a length when it is encoded }
  MODP_B64_MAX_INPUT_LEN = (High(SizeInt) - 1) div 4 * 3;

{ how much room the result needs }
function ModpB64EncodeDataLen(Len: SizeInt): SizeInt; inline;
{ enough for any text of that length }
function ModpB64DecodeLen(Len: SizeInt): SizeInt; inline;
{ They return how much they have written }
function ModpB64EncodeData(Dest, Src: PByte; Len: SizeInt): SizeInt;
{ or MODP_B64_ERROR. Dest may be Src }
function ModpB64Decode(Dest, Src: PByte; Len: SizeInt; Policy: TModpDecodePolicy): SizeInt;

implementation

const
  kChars: array[0..63] of AnsiChar = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  kPad = Ord('=');
  kBad = $FF;

var
  { what each character stands for }
  Values: array[Byte] of Byte;

function ModpB64EncodeDataLen(Len: SizeInt): SizeInt;
begin
  { four characters for three bytes, also if some are missing }
  Result := (Len + 2) div 3 * 4;
end;

function ModpB64DecodeLen(Len: SizeInt): SizeInt;
begin
  Result := Len div 4 * 3 + 2;
end;

function ModpB64EncodeData(Dest, Src: PByte; Len: SizeInt): SizeInt;
var
  P: PByte;
  X: LongWord;
begin
  P := Dest;
  { three bytes make four numbers of 6 bits }
  while Len > 2 do
  begin
    X := (LongWord(Src[0]) shl 16) or (LongWord(Src[1]) shl 8) or Src[2];
    P[0] := Ord(kChars[X shr 18]);
    P[1] := Ord(kChars[(X shr 12) and 63]);
    P[2] := Ord(kChars[(X shr 6) and 63]);
    P[3] := Ord(kChars[X and 63]);
    Inc(P, 4);
    Inc(Src, 3);
    Dec(Len, 3);
  end;
  { one or two bytes are left, and = fills up the rest }
  if Len > 0 then
  begin
    X := LongWord(Src[0]) shl 16;
    if Len = 2 then X := X or (LongWord(Src[1]) shl 8);
    P[0] := Ord(kChars[X shr 18]);
    P[1] := Ord(kChars[(X shr 12) and 63]);
    if Len = 2 then P[2] := Ord(kChars[(X shr 6) and 63]) else P[2] := kPad;
    P[3] := kPad;
    Inc(P, 4);
  end;
  Result := P - Dest;
end;

{ how much there is without the padding }
function DecodePadding(Src: PByte; Len: SizeInt; Policy: TModpDecodePolicy): SizeInt;
begin
  if Policy = TModpDecodePolicy.kNoPaddingValidation then
    while (Len > 0) and (Src[Len - 1] = kPad) do Dec(Len)
  else
  begin
    { strict: always groups of four }
    if (Policy = TModpDecodePolicy.kStrict) and ((Len and 3 <> 0) or (Len < 4)) then Exit(MODP_B64_ERROR);
    { one or two = at the end }
    if (Len and 3 = 0) and (Src[Len - 1] = kPad) then
    begin
      Dec(Len);
      if Src[Len - 1] = kPad then Dec(Len);
    end;
  end;
  { one character alone has too few bits for a byte }
  if Len and 3 = 1 then Result := MODP_B64_ERROR else Result := Len;
end;

function ModpB64Decode(Dest, Src: PByte; Len: SizeInt; Policy: TModpDecodePolicy): SizeInt;
var
  P: PByte;
  A, B, C, D: LongWord;
begin
  if Len = 0 then Exit(0);
  Len := DecodePadding(Src, Len, Policy);
  if Len <= 0 then Exit(Len);
  P := Dest;
  while Len >= 4 do
  begin
    { four numbers of 6 bits }
    A := Values[Src[0]];
    B := Values[Src[1]];
    C := Values[Src[2]];
    D := Values[Src[3]];
    { a character that is none of the 64 has more than 6 bits }
    if (A or B or C or D) > 63 then Exit(MODP_B64_ERROR);
    { together they are three bytes }
    A := (A shl 18) or (B shl 12) or (C shl 6) or D;
    P[0] := A shr 16;
    P[1] := Byte(A shr 8);
    P[2] := Byte(A);
    Inc(P, 3);
    Inc(Src, 4);
    Dec(Len, 4);
  end;
  if Len > 0 then
  begin
    { two characters for one byte, or three for two; the bits left over are
      not looked at }
    A := Values[Src[0]];
    B := Values[Src[1]];
    if Len = 3 then C := Values[Src[2]] else C := 0;
    if (A or B or C) > 63 then Exit(MODP_B64_ERROR);
    P[0] := Byte((A shl 2) or (B shr 4));
    Inc(P);
    if Len = 3 then
    begin
      P[0] := Byte((B shl 4) or (C shr 2));
      Inc(P);
    end;
  end;
  Result := P - Dest;
end;

var
  I: LongInt;

initialization
  { all others are wrong }
  FillChar(Values, SizeOf(Values), kBad);
  for I := 0 to 63 do Values[Ord(kChars[I])] := I;
end.
