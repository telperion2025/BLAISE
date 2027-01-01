{ icu_ucnv_unittest - tests of the way to Unicode in icu.ucnv. These are not
  ICU's own tests: the 256 bytes of each character set must give what
  TextDecoder gives in Chromium 150. The way from Unicode has its tests in
  url_canon_icu_unittest.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit icu_ucnv_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.containers.span, base.strings.string_view, zlib.zutil, icu.ucnv, blaise.testing;

{ character sets with one byte for each character }
const
  { with -, sets where some bytes stand for nothing }
  Names: array[0..27] of string = ('ibm866', 'iso-8859-2', '-iso-8859-3', 'iso-8859-4', 'iso-8859-5', '-iso-8859-6',
    '-iso-8859-7', '-iso-8859-8', '-iso-8859-8-i', 'iso-8859-10', 'iso-8859-13', 'iso-8859-14', 'iso-8859-15',
    'iso-8859-16', 'koi8-r', 'koi8-u', 'macintosh', '-windows-874', 'windows-1250', 'windows-1251', 'windows-1252',
    '-windows-1253', 'windows-1254', '-windows-1255', 'windows-1256', '-windows-1257', 'windows-1258',
    'x-mac-cyrillic');

{ what is written for a character that the set does not have }
function None(CodePoint: LongWord): RawByteString;
begin
  Result := '?';
end;

{ there and back again }
procedure SingleByte;
var
  Bytes, Back: RawByteString; Name, Expected: string; I: Integer; Crc: LongWord; S: UnicodeString; C: UConverter;
  HasAll: Boolean;
begin
  Bytes := '';
  SetLength(Bytes, 256);
  { all bytes there are }
  for I := 0 to 255 do Bytes[I + 1] := AnsiChar(I);
  Crc := 0;
  for Name in Names do
  begin
    HasAll := Name[1] <> '-';
    C := ucnv_open(Name.TrimLeft(['-']));
    { what was there before must stay }
    S := 'x';
    { False if some bytes stand for nothing }
    EXPECT_TRUE(C.ToUnicode(AsByteSpan(Bytes), False, S) = HasAll, Name);
    EXPECT_EQ(257, Length(S), Name);
    Delete(S, 1, 1);
    for I := 1 to Length(S) do S[I] := WideChar(NtoLE(Ord(S[I])));
    { one checksum for all sets together }
    Crc := crc32(Crc, PByte(S), 512);

    { and back; what is nothing becomes a question mark }
    for I := 1 to Length(S) do S[I] := WideChar(LEtoN(Ord(S[I])));
    Back := '';
    C.FromUnicode(SV(S), None, Back);
    Expected := Bytes;
    for I := 1 to 256 do
      if S[I] = #$FFFD then Expected[I] := '?';
    EXPECT_TRUE(Expected = Back, Name);
    C.Free;
  end;
  EXPECT_EQ('C302031F', IntToHex(Crc, 8));
end;

{ the text is read up to the first wrong byte }
procedure StopOnError;
var S: UnicodeString; C: UConverter;
begin
  C := ucnv_open('windows-1253');
  S := '';
  EXPECT_TRUE(C.ToUnicode(AsByteSpan(RawByteString('ab'#$E1)), True, S));
  EXPECT_EQ(UnicodeString('ab'#$03B1), S);
  EXPECT_FALSE(C.ToUnicode(AsByteSpan(RawByteString('c'#$AA'd')), True, S));
  EXPECT_EQ(UnicodeString('ab'#$03B1'c'), S);
  EXPECT_TRUE(C.ToUnicode(AsByteSpan(RawByteString('')), True, S));
  C.Free;
end;

{ what Chromium's TextDecoder makes of the same bytes }
procedure SeveralBytes;
const
  { bytes that mean something special in one of the sets }
  kSome: array[0..31] of Byte = ($1B, $28, $42, $4A, $49, $24, $40, $21, $30, $7E, $0E, $0F, $5C, $80, $A1, $8E, $8F,
    $81, $FE, $39, $35, $E3, $FF, $A0, $C3, $F0, $90, $1B, $28, $42, $24, $7F);
  kNames: array[0..9] of string = ('utf-8', 'gbk', 'gb18030', 'big5', 'euc-kr', 'euc-jp', 'shift_jis',
    'iso-2022-jp', 'x-user-defined', 'windows-1252');
  kLengths: array[0..9] of LongInt = (309194, 269065, 269065, 274055, 278155, 292014, 291838, 307415, 316608, 316608);
  kSums: array[0..9] of string = ('B5FE3C19', 'B10EAD86', 'B10EAD86', '0B6EF719', '1AEE034A', 'A3C98100', '2DA64FB9',
    'ABF29125', 'CE54A9EC', '7E39EEA7');
var
  Parts: array[0..2] of RawByteString;
  Last: LongWord;

  { the same random numbers as in the browser }
  function Next: Byte;
  begin
    Last := (Last * 4005 + 12345) and $FFFF;
    Result := Last shr 8;
  end;

var
  I, J, Count: LongInt;
  C: UConverter;
  Text: UnicodeString;
  Crc: LongWord;
begin
  SetLength(Parts[0], 3 * 65536);
  { every pair, each with a line end behind it, so that a mistake does not
    spread }
  for I := 0 to 255 do
    for J := 0 to 255 do
    begin
      Parts[0][3 * (256 * I + J) + 1] := AnsiChar(I);
      Parts[0][3 * (256 * I + J) + 2] := AnsiChar(J);
      Parts[0][3 * (256 * I + J) + 3] := #10;
    end;
  Last := 1;
  SetLength(Parts[1], 60000);
  { any bytes }
  for I := 1 to 60000 do Parts[1][I] := AnsiChar(Next);
  SetLength(Parts[2], 60000);
  { only special ones }
  for I := 1 to 60000 do Parts[2][I] := AnsiChar(kSome[Next shr 3]);
  for I := 0 to High(kNames) do
  begin
    C := ucnv_open(kNames[I]);
    Crc := 0;
    Count := 0;
    for J := 0 to 2 do
    begin
      Text := '';
      C.ToUnicode(AsByteSpan(Parts[J]), False, Text);
      { these four Chromium takes for halves of one character }
      if kNames[I] = 'big5' then
      begin
        Text := UnicodeStringReplace(Text, #$CA#$304, #$93#$DF04, [rfReplaceAll]);
        Text := UnicodeStringReplace(Text, #$CA#$30C, #$93#$DF0C, [rfReplaceAll]);
        Text := UnicodeStringReplace(Text, #$EA#$304, #$B3#$DF04, [rfReplaceAll]);
        Text := UnicodeStringReplace(Text, #$EA#$30C, #$B3#$DF0C, [rfReplaceAll]);
      end;
      Crc := crc32(Crc, PByte(Text), 2 * Length(Text));
      Inc(Count, Length(Text));
    end;
    EXPECT_EQ(kLengths[I], Count, kNames[I]);
    EXPECT_EQ(kSums[I], IntToHex(Crc, 8), kNames[I]);
    C.Free;
  end;
end;

procedure RegisterTests;
begin
  TEST('IcuUcnvTest', 'SingleByte', SingleByte);
  TEST('IcuUcnvTest', 'SeveralBytes', SeveralBytes);
  TEST('IcuUcnvTest', 'StopOnError', StopOnError);
end;

end.
