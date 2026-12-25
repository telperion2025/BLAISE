{ icu_ucnv_unittest - tests of the way to Unicode in icu.ucnv. These are not
  ICU's own tests: the 256 bytes of each character set must give what
  TextDecoder gives in Chromium 150. The way from Unicode has its tests in
  url_canon_icu_unittest.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit icu_ucnv_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.containers.span, base.strings.string_view, zlib.zutil, icu.ucnv, blaise.testing;

const
  { with -, sets where some bytes stand for nothing }
  Names: array[0..27] of string = ('ibm866', 'iso-8859-2', '-iso-8859-3', 'iso-8859-4', 'iso-8859-5', '-iso-8859-6',
    '-iso-8859-7', '-iso-8859-8', '-iso-8859-8-i', 'iso-8859-10', 'iso-8859-13', 'iso-8859-14', 'iso-8859-15',
    'iso-8859-16', 'koi8-r', 'koi8-u', 'macintosh', '-windows-874', 'windows-1250', 'windows-1251', 'windows-1252',
    '-windows-1253', 'windows-1254', '-windows-1255', 'windows-1256', '-windows-1257', 'windows-1258',
    'x-mac-cyrillic');

function None(CodePoint: LongWord): RawByteString;
begin
  Result := '?';
end;

procedure SingleByte;
var
  Bytes, Back: RawByteString; Name, Expected: string; I: Integer; Crc: LongWord; S: UnicodeString; C: UConverter;
  HasAll: Boolean;
begin
  Bytes := '';
  SetLength(Bytes, 256);
  for I := 0 to 255 do Bytes[I + 1] := AnsiChar(I);
  Crc := 0;
  for Name in Names do
  begin
    HasAll := Name[1] <> '-';
    C := ucnv_open(Name.TrimLeft(['-']));
    S := 'x';
    EXPECT_TRUE(C.ToUnicode(AsByteSpan(Bytes), False, S) = HasAll, Name);
    EXPECT_EQ(257, Length(S), Name);
    Delete(S, 1, 1);
    for I := 1 to Length(S) do S[I] := WideChar(NtoLE(Ord(S[I])));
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

procedure RegisterTests;
begin
  TEST('IcuUcnvTest', 'SingleByte', SingleByte);
  TEST('IcuUcnvTest', 'StopOnError', StopOnError);
end;

end.
