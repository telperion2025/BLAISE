{ boringssl.bytestring - reading and writing messages: numbers of some bytes,
  pieces with their length in front, and DER, the way that certificates are
  written. After include/openssl/bytestring.h, crypto/bytestring/cbs.cc and
  cbb.cc of BoringSSL at the commit in versions.sh. Copyright 2014 The BoringSSL
  Authors; Pascal version copyright (c) 2026 Andrew Christison. Apache License 2.0,
  see licences/apache-2.0.txt.

  A TCBS is some bytes that are still to be read; it does not own them. Whatever
  is read is taken from its front, and every function says whether there was
  enough. So a message is read by a chain of "and", and no length that a stranger
  sends is ever believed:

    Result := CBS_get_u16(S, Version) and CBS_get_u8_length_prefixed(S, Id) and
      (CBS_len(S) = 0);

  DER writes everything as a tag, a length, and that many bytes. There is only one
  way to write a thing in DER, and whatever is written in another way is refused:
  two programs that read the same bytes differently are how signatures have been
  tricked.

  What is different here:
  - A CBB collects into a string that grows. CBB_open begins a piece whose length
    comes in front, and CBB_close puts it there, where the original has a child
    CBB for that.
  - Without BER, UTF-8 and object identifiers as text. }
unit boringssl.bytestring;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

type
  TCBS = record
    Data: PByte;
    Len: SizeInt;
  end;

  { DER's tags: the class and whether there are more elements inside in the highest
    three bits, the number in the others }
  TCBS_ASN1_TAG = LongWord;

const
  CBS_ASN1_CONSTRUCTED = $20000000;
  CBS_ASN1_CONTEXT_SPECIFIC = $80000000;
  CBS_ASN1_BOOLEAN = 1;
  CBS_ASN1_INTEGER = 2;
  CBS_ASN1_BITSTRING = 3;
  CBS_ASN1_OCTETSTRING = 4;
  CBS_ASN1_NULL = 5;
  CBS_ASN1_OBJECT = 6;
  CBS_ASN1_ENUMERATED = 10;
  CBS_ASN1_UTF8STRING = 12;
  CBS_ASN1_PRINTABLESTRING = 19;
  CBS_ASN1_T61STRING = 20;
  CBS_ASN1_IA5STRING = 22;
  CBS_ASN1_UTCTIME = 23;
  CBS_ASN1_GENERALIZEDTIME = 24;
  CBS_ASN1_UNIVERSALSTRING = 28;
  CBS_ASN1_BMPSTRING = 30;
  CBS_ASN1_SEQUENCE = 16 or CBS_ASN1_CONSTRUCTED;
  CBS_ASN1_SET = 17 or CBS_ASN1_CONSTRUCTED;

procedure CBS_init(out Cbs: TCBS; Data: Pointer; Len: SizeInt); overload;
{ the string must live as long as the TCBS is used }
function CBS_of(const S: RawByteString): TCBS;
function CBS_len(const Cbs: TCBS): SizeInt; inline;
function CBS_skip(var Cbs: TCBS; Len: SizeInt): Boolean;
{ a copy of the bytes }
function CBS_string(const Cbs: TCBS): RawByteString;
function CBS_mem_equal(const Cbs: TCBS; const S: RawByteString): Boolean;
function CBS_equal(const A, B: TCBS): Boolean;

{ numbers, the highest byte first }
function CBS_get_u8(var Cbs: TCBS; out V: Byte): Boolean;
function CBS_get_u16(var Cbs: TCBS; out V: Word): Boolean;
function CBS_get_u24(var Cbs: TCBS; out V: LongWord): Boolean;
function CBS_get_u32(var Cbs: TCBS; out V: LongWord): Boolean;
{ so many bytes, and pieces with one, two or three bytes of length }
function CBS_get_bytes(var Cbs: TCBS; out Piece: TCBS; Len: SizeInt): Boolean;
function CBS_get_u8_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;
function CBS_get_u16_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;
function CBS_get_u24_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;

{ DER. The next element, whatever it is, with its head, and how long the head is. }
function CBS_get_any_asn1_element(var Cbs: TCBS; out Element: TCBS; out Tag: TCBS_ASN1_TAG;
  out HeaderLen: SizeInt): Boolean;
function CBS_get_any_asn1(var Cbs: TCBS; out Contents: TCBS; out Tag: TCBS_ASN1_TAG): Boolean;
{ the next element if it has this tag: without its head, or with it }
function CBS_get_asn1(var Cbs: TCBS; out Contents: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
function CBS_get_asn1_element(var Cbs: TCBS; out Element: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
function CBS_peek_asn1_tag(const Cbs: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
{ True and an empty Contents if the element is not there; Present says which }
function CBS_get_optional_asn1(var Cbs: TCBS; out Contents: TCBS; out Present: Boolean; Tag: TCBS_ASN1_TAG): Boolean;
{ whether the bytes are an integer as DER wants it, with no byte too many }
function CBS_is_valid_asn1_integer(const Cbs: TCBS; out IsNegative: Boolean): Boolean;

type
  TCBB = record
    Data: RawByteString;
    Used: SizeInt;
  end;

procedure CBB_init(out Cbb: TCBB);
procedure CBB_add_u8(var Cbb: TCBB; V: Byte);
procedure CBB_add_u16(var Cbb: TCBB; V: Word);
procedure CBB_add_u24(var Cbb: TCBB; V: LongWord);
procedure CBB_add_u32(var Cbb: TCBB; V: LongWord);
procedure CBB_add_bytes(var Cbb: TCBB; P: Pointer; Len: SizeInt); overload;
procedure CBB_add_bytes(var Cbb: TCBB; const S: RawByteString); overload;
{ Leaves room for a length of LenLen bytes, and says where the piece begins.
  CBB_close wants that back, once the piece is complete. }
function CBB_open(var Cbb: TCBB; LenLen: LongInt): SizeInt;
procedure CBB_close(var Cbb: TCBB; Start: SizeInt; LenLen: LongInt);
{ what was collected }
function CBB_string(const Cbb: TCBB): RawByteString;

implementation

procedure CBS_init(out Cbs: TCBS; Data: Pointer; Len: SizeInt);
begin
  Cbs.Data := Data;
  Cbs.Len := Len;
end;

function CBS_of(const S: RawByteString): TCBS;
begin
  Result.Data := Pointer(S);
  Result.Len := System.Length(S);
end;

function CBS_len(const Cbs: TCBS): SizeInt;
begin
  Result := Cbs.Len;
end;

{ takes Len bytes from the front: everything else goes through here }
function cbs_get(var Cbs: TCBS; out P: PByte; N: SizeInt): Boolean; inline;
begin
  Result := (N >= 0) and (Cbs.Len >= N);
  P := Cbs.Data;
  if not Result then Exit;
  Inc(Cbs.Data, N);
  Dec(Cbs.Len, N);
end;

function CBS_skip(var Cbs: TCBS; Len: SizeInt): Boolean;
var
  P: PByte;
begin
  Result := cbs_get(Cbs, P, Len);
end;

function CBS_string(const Cbs: TCBS): RawByteString;
begin
  SetLength(Result, Cbs.Len);
  if Cbs.Len > 0 then Move(Cbs.Data^, Pointer(Result)^, Cbs.Len);
end;

function CBS_mem_equal(const Cbs: TCBS; const S: RawByteString): Boolean;
begin
  Result := (Cbs.Len = System.Length(S)) and ((Cbs.Len = 0) or (CompareByte(Cbs.Data^, Pointer(S)^, Cbs.Len) = 0));
end;

function CBS_equal(const A, B: TCBS): Boolean;
begin
  Result := (A.Len = B.Len) and ((A.Len = 0) or (CompareByte(A.Data^, B.Data^, A.Len) = 0));
end;

function cbs_get_u(var Cbs: TCBS; out V: LongWord; Len: LongInt): Boolean;
var
  P: PByte;
  I: LongInt;
begin
  V := 0;
  Result := cbs_get(Cbs, P, Len);
  if Result then
    for I := 0 to Len - 1 do V := V shl 8 or P[I];
end;

function CBS_get_u8(var Cbs: TCBS; out V: Byte): Boolean;
var
  X: LongWord;
begin
  Result := cbs_get_u(Cbs, X, 1);
  V := X;
end;

function CBS_get_u16(var Cbs: TCBS; out V: Word): Boolean;
var
  X: LongWord;
begin
  Result := cbs_get_u(Cbs, X, 2);
  V := X;
end;

function CBS_get_u24(var Cbs: TCBS; out V: LongWord): Boolean;
begin
  Result := cbs_get_u(Cbs, V, 3);
end;

function CBS_get_u32(var Cbs: TCBS; out V: LongWord): Boolean;
begin
  Result := cbs_get_u(Cbs, V, 4);
end;

function CBS_get_bytes(var Cbs: TCBS; out Piece: TCBS; Len: SizeInt): Boolean;
var
  P: PByte;
begin
  Result := cbs_get(Cbs, P, Len);
  Piece.Data := P;
  if Result then Piece.Len := Len else Piece.Len := 0;
end;

function cbs_get_length_prefixed(var Cbs: TCBS; out Piece: TCBS; LenLen: LongInt): Boolean;
var
  Len: LongWord;
begin
  Piece.Data := nil;
  Piece.Len := 0;
  Result := cbs_get_u(Cbs, Len, LenLen) and CBS_get_bytes(Cbs, Piece, Len);
end;

function CBS_get_u8_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;
begin
  Result := cbs_get_length_prefixed(Cbs, Piece, 1);
end;

function CBS_get_u16_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;
begin
  Result := cbs_get_length_prefixed(Cbs, Piece, 2);
end;

function CBS_get_u24_length_prefixed(var Cbs: TCBS; out Piece: TCBS): Boolean;
begin
  Result := cbs_get_length_prefixed(Cbs, Piece, 3);
end;

{ A tag is one byte, unless its number is 31 or more: then the number follows, with
  seven bits in each byte. }
function parse_asn1_tag(var Cbs: TCBS; out Tag: TCBS_ASN1_TAG): Boolean;
var
  B: Byte;
  Number: LongWord;
begin
  Tag := 0;
  Result := False;
  if not CBS_get_u8(Cbs, B) then Exit;
  Tag := LongWord(B and $E0) shl 24;
  Number := B and $1F;
  if Number = $1F then
  begin
    Number := 0;
    repeat
      if not CBS_get_u8(Cbs, B) then Exit;
      { too large, or a zero at the beginning }
      if (Number shr 22 <> 0) or ((Number = 0) and (B = $80)) then Exit;
      Number := Number shl 7 or (B and $7F);
    until B and $80 = 0;
    { it should have been written in the short way, or does not fit }
    if (Number < $1F) or (Number > $1FFFFFFF) then Exit;
  end;
  { tag 0 of the universal class is for BER's use }
  if (Tag and $C0000000 = 0) and (Number = 0) then Exit;
  Tag := Tag or Number;
  Result := True;
end;

function CBS_get_any_asn1_element(var Cbs: TCBS; out Element: TCBS; out Tag: TCBS_ASN1_TAG;
  out HeaderLen: SizeInt): Boolean;
var
  Header: TCBS;
  LengthByte: Byte;
  NumBytes: LongInt;
  Len: LongWord;
begin
  Result := False;
  Element.Data := nil;
  Element.Len := 0;
  HeaderLen := 0;
  Header := Cbs;
  if not parse_asn1_tag(Header, Tag) then Exit;
  if not CBS_get_u8(Header, LengthByte) then Exit;
  if LengthByte < $80 then
    Len := LengthByte
  else
  begin
    { the lower bits say how many bytes the length has. $80 alone would be BER's
      "until further notice". }
    NumBytes := LengthByte and $7F;
    if (NumBytes = 0) or (NumBytes > 4) then Exit;
    if not cbs_get_u(Header, Len, NumBytes) then Exit;
    { DER: as short as possible }
    if Len < 128 then Exit;
    if Len shr ((NumBytes - 1) * 8) = 0 then Exit;
  end;
  HeaderLen := Cbs.Len - Header.Len;
  { no overflow on a system of 32 bits either }
  if Len > LongWord(High(LongInt)) - 64 then Exit;
  Result := CBS_get_bytes(Cbs, Element, HeaderLen + SizeInt(Len));
end;

function CBS_get_any_asn1(var Cbs: TCBS; out Contents: TCBS; out Tag: TCBS_ASN1_TAG): Boolean;
var
  HeaderLen: SizeInt;
begin
  Result := CBS_get_any_asn1_element(Cbs, Contents, Tag, HeaderLen) and CBS_skip(Contents, HeaderLen);
end;

function CBS_get_asn1(var Cbs: TCBS; out Contents: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
var
  Copied: TCBS;
  Found: TCBS_ASN1_TAG;
begin
  Copied := Cbs;
  Result := CBS_get_any_asn1(Copied, Contents, Found) and (Found = Tag);
  if Result then Cbs := Copied;
end;

function CBS_get_asn1_element(var Cbs: TCBS; out Element: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
var
  Copied: TCBS;
  Found: TCBS_ASN1_TAG;
  HeaderLen: SizeInt;
begin
  Copied := Cbs;
  Result := CBS_get_any_asn1_element(Copied, Element, Found, HeaderLen) and (Found = Tag);
  if Result then Cbs := Copied;
end;

function CBS_peek_asn1_tag(const Cbs: TCBS; Tag: TCBS_ASN1_TAG): Boolean;
var
  Copied: TCBS;
  Found: TCBS_ASN1_TAG;
begin
  Copied := Cbs;
  Result := parse_asn1_tag(Copied, Found) and (Found = Tag);
end;

function CBS_get_optional_asn1(var Cbs: TCBS; out Contents: TCBS; out Present: Boolean; Tag: TCBS_ASN1_TAG): Boolean;
begin
  Contents.Data := nil;
  Contents.Len := 0;
  Present := CBS_peek_asn1_tag(Cbs, Tag);
  Result := not Present or CBS_get_asn1(Cbs, Contents, Tag);
end;

function CBS_is_valid_asn1_integer(const Cbs: TCBS; out IsNegative: Boolean): Boolean;
begin
  Result := False;
  IsNegative := False;
  if Cbs.Len = 0 then Exit;
  IsNegative := Cbs.Data[0] and $80 <> 0;
  { a first byte of zeros or ones that only repeats the sign is too many }
  Result := (Cbs.Len = 1) or not (((Cbs.Data[0] = 0) and (Cbs.Data[1] and $80 = 0)) or
    ((Cbs.Data[0] = $FF) and (Cbs.Data[1] and $80 <> 0)));
end;

procedure CBB_init(out Cbb: TCBB);
begin
  SetLength(Cbb.Data, 256);
  Cbb.Used := 0;
end;

{ Len bytes more; the string doubles when it is full }
function cbb_add_space(var Cbb: TCBB; Len: SizeInt): PByte;
var
  Size: SizeInt;
begin
  if Cbb.Used + Len > System.Length(Cbb.Data) then
  begin
    Size := 2 * System.Length(Cbb.Data);
    if Size < Cbb.Used + Len then Size := Cbb.Used + Len;
    SetLength(Cbb.Data, Size);
  end;
  UniqueString(Cbb.Data);
  Result := PByte(Pointer(Cbb.Data)) + Cbb.Used;
  Inc(Cbb.Used, Len);
end;

procedure CBB_add_u8(var Cbb: TCBB; V: Byte);
begin
  cbb_add_space(Cbb, 1)^ := V;
end;

procedure CBB_add_u16(var Cbb: TCBB; V: Word);
begin
  CBB_add_u8(Cbb, V shr 8);
  CBB_add_u8(Cbb, Byte(V));
end;

procedure CBB_add_u24(var Cbb: TCBB; V: LongWord);
begin
  CBB_add_u8(Cbb, Byte(V shr 16));
  CBB_add_u16(Cbb, Word(V));
end;

procedure CBB_add_u32(var Cbb: TCBB; V: LongWord);
begin
  CBB_add_u16(Cbb, V shr 16);
  CBB_add_u16(Cbb, Word(V));
end;

procedure CBB_add_bytes(var Cbb: TCBB; P: Pointer; Len: SizeInt);
begin
  if Len > 0 then Move(P^, cbb_add_space(Cbb, Len)^, Len);
end;

procedure CBB_add_bytes(var Cbb: TCBB; const S: RawByteString);
begin
  CBB_add_bytes(Cbb, Pointer(S), System.Length(S));
end;

function CBB_open(var Cbb: TCBB; LenLen: LongInt): SizeInt;
begin
  cbb_add_space(Cbb, LenLen);
  Result := Cbb.Used;
end;

procedure CBB_close(var Cbb: TCBB; Start: SizeInt; LenLen: LongInt);
var
  Len: SizeInt;
  I: LongInt;
begin
  Len := Cbb.Used - Start;
  { a piece that is longer than its length can say is a mistake of the caller's }
  Assert((LenLen >= SizeOf(Len)) or (Len shr (8 * LenLen) = 0));
  for I := 1 to LenLen do
  begin
    PByte(Pointer(Cbb.Data))[Start - I] := Byte(Len);
    Len := Len shr 8;
  end;
end;

function CBB_string(const Cbb: TCBB): RawByteString;
begin
  Result := System.Copy(Cbb.Data, 1, Cbb.Used);
end;

end.
