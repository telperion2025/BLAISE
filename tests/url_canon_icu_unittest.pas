{ url_canon_icu_unittest - ported from url/url_canon_icu_unittest.cc, Chromium
  150.0.7871.323. Copyright 2014 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  SameAsChromium and Labels are not the original's. SameAsChromium has what
  Chromium 150.0.7871.124 wrote for the same characters into the address of a
  link, on a page in each of the character sets. }
unit url_canon_icu_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.string_view, base.strings.utf_string_conversion_utils, url.url_parse, url.url_canon,
  url.url_canon_icu, icu.ucnv, zlib.zutil, blaise.testing;

{ a text, the set of characters, and the bytes that come out }
type
  TICUCase = record
    Input: PWideChar;
    Encoding, Expected: PAnsiChar;
  end;
  { what comes behind the question mark in an address }
  TQueryCase = record
    Input8: PAnsiChar;
    Input16: PWideChar;
    Encoding, Expected: PAnsiChar;
  end;
  TCharacterSet = record
    Name: string;
    { of all that is written }
    Size: Integer;
    Crc: LongWord;
  end;

const
  kICUCases: array[0..4] of TICUCase = (
    (Input: 'Hello, world'; Encoding: 'utf-8'; Expected: 'Hello, world'),
    (Input: #$4F60#$597D; Encoding: 'utf-8'; Expected: #$E4#$BD#$A0#$E5#$A5#$BD),
    (Input: '!'#$D800#$DF00'!'; Encoding: 'utf-8'; Expected: '!'#$F0#$90#$8C#$80'!'),
    (Input: #$4F60#$597D; Encoding: 'big5'; Expected: #$A7#$41#$A6#$6E),
    { not in the set }
    (Input: 'hello'#$4F60#$06DE#$597D'world'; Encoding: 'big5';
      Expected: 'hello'#$A7#$41'%26%231758%3B'#$A6#$6E'world'));

  kQueryCases: array[0..5] of TQueryCase = (
    (Input8: 'foo=bar'; Input16: 'foo=bar'; Encoding: 'utf-8'; Expected: '?foo=bar'),
    (Input8: 'foo=bar'; Input16: 'foo=bar'; Encoding: 'shift_jis'; Expected: '?foo=bar'),
    (Input8: 'foo=bar'; Input16: 'foo=bar'; Encoding: 'gb2312'; Expected: '?foo=bar'),
    (Input8: 'q='#$E4#$BD#$A0#$E5#$A5#$BD; Input16: 'q='#$4F60#$597D; Encoding: 'gb2312';
      Expected: '?q=%C4%E3%BA%C3'),
    (Input8: 'q='#$E4#$BD#$A0#$E5#$A5#$BD; Input16: 'q='#$4F60#$597D; Encoding: 'big5'; Expected: '?q=%A7A%A6n'),
    { not in the set: this stands for ?q=&#65319; }
    (Input8: 'q=Chinese'#$EF#$BC#$A7; Input16: 'q=Chinese'#$FF27; Encoding: 'iso-8859-1';
      Expected: '?q=Chinese%26%2365319%3B'));

  { these are given more characters than the others }
  kLargeSets: array[0..7] of string = ('UTF-8', 'GBK', 'gb18030', 'Big5', 'EUC-JP', 'ISO-2022-JP', 'Shift_JIS',
    'EUC-KR');

  kSets: array[0..39] of TCharacterSet = (
    (Name: 'UTF-8'; Size: 231404; Crc: $1AF20815),
    (Name: 'IBM866'; Size: 118540; Crc: $A62797D7),
    (Name: 'ISO-8859-2'; Size: 118664; Crc: $C06F5B34),
    (Name: 'ISO-8859-3'; Size: 118699; Crc: $C23E9F8A),
    (Name: 'ISO-8859-4'; Size: 118664; Crc: $146D7267),
    (Name: 'ISO-8859-5'; Size: 118571; Crc: $64A984FE),
    (Name: 'ISO-8859-6'; Size: 118841; Crc: $06DA5EC0),
    (Name: 'ISO-8859-7'; Size: 118674; Crc: $A6F3AE9D),
    (Name: 'ISO-8859-8'; Size: 118814; Crc: $C6B3359A),
    (Name: 'ISO-8859-8-I'; Size: 118814; Crc: $C6B3359A),
    (Name: 'ISO-8859-10'; Size: 118663; Crc: $BCD639F4),
    (Name: 'ISO-8859-13'; Size: 118660; Crc: $C0499792),
    (Name: 'ISO-8859-14'; Size: 118642; Crc: $C0F9EAAD),
    (Name: 'ISO-8859-15'; Size: 118663; Crc: $4A40FC2C),
    (Name: 'ISO-8859-16'; Size: 118661; Crc: $1003D4AA),
    (Name: 'KOI8-R'; Size: 118542; Crc: $7519FCCE),
    (Name: 'KOI8-U'; Size: 118542; Crc: $4938315B),
    (Name: 'macintosh'; Size: 118628; Crc: $EB487D49),
    (Name: 'windows-874'; Size: 118608; Crc: $D7BDB6D0),
    (Name: 'windows-1250'; Size: 118647; Crc: $0F9F03D5),
    (Name: 'windows-1251'; Size: 118552; Crc: $5CE7233B),
    (Name: 'windows-1252'; Size: 118647; Crc: $EB5DF4F4),
    (Name: 'windows-1253'; Size: 118661; Crc: $D0214606),
    (Name: 'windows-1254'; Size: 118647; Crc: $1D3E0E45),
    (Name: 'windows-1255'; Size: 118642; Crc: $D560249B),
    (Name: 'windows-1256'; Size: 118583; Crc: $D16B3C73),
    (Name: 'windows-1257'; Size: 118657; Crc: $33971B3E),
    (Name: 'windows-1258'; Size: 118646; Crc: $E788EF8B),
    (Name: 'x-mac-cyrillic'; Size: 118550; Crc: $71DBC218),
    (Name: 'GBK'; Size: 451054; Crc: $F1B0398D),
    (Name: 'gb18030'; Size: 248774; Crc: $52A6E0C9),
    (Name: 'Big5'; Size: 508497; Crc: $64BEC62A),
    (Name: 'EUC-JP'; Size: 550236; Crc: $C698BD3F),
    (Name: 'ISO-2022-JP'; Size: 575718; Crc: $BF773038),
    (Name: 'Shift_JIS'; Size: 550168; Crc: $E0911AAA),
    (Name: 'EUC-KR'; Size: 492543; Crc: $05A2AACD),
    (Name: 'replacement'; Size: 46848; Crc: $F2288D67),
    (Name: 'UTF-16BE'; Size: 46848; Crc: $F2288D67),
    (Name: 'UTF-16LE'; Size: 46848; Crc: $F2288D67),
    (Name: 'x-user-defined'; Size: 118408; Crc: $1906F0B0));

{ from 16 bits to other sets }
procedure ICUCharsetConverter;
const
  kStaticSize = 16;
var
  C: TICUCase;
  Conv: UConverter;
  Converter: TIcuCharsetConverter;
  Output, Sized: TCanonOutput;
  i: Integer;
begin
  for C in kICUCases do
  begin
    Conv := ucnv_open(C.Encoding);
    EXPECT_TRUE(Conv <> nil, C.Encoding);
    Converter := TIcuCharsetConverter.Create(Conv);
    Output.SetLength(0);
    Converter.ConvertFromUtf16(Z(C.Input), Output);
    EXPECT_EQ(Z(C.Expected), Output.View);
    Converter.Free;
    Conv.Free;
  end;

  { sizes around those where the output has to grow }
  Conv := ucnv_open('utf-8');
  Converter := TIcuCharsetConverter.Create(Conv);
  for i := kStaticSize - 2 to kStaticSize + 2 do
  begin
    Sized.SetLength(0);
    Converter.ConvertFromUtf16(SV(UnicodeString(StringOfChar('a', i))), Sized);
    EXPECT_EQ(i, Sized.Length);
  end;
  Converter.Free;
  Conv.Free;
end;

{ an address keeps only ASCII, and has all else as numbers }
procedure QueryWithConverter;
var
  C: TQueryCase;
  Conv: UConverter;
  Converter: TIcuCharsetConverter;
  Output: TCanonOutput;
  OutComp: TComponent;
begin
  for C in kQueryCases do
  begin
    Conv := ucnv_open(C.Encoding);
    EXPECT_TRUE(Conv <> nil, C.Encoding);
    Converter := TIcuCharsetConverter.Create(Conv);
    Output.SetLength(0);
    CanonicalizeQuery(Z(C.Input8), Converter, Output, OutComp);
    EXPECT_EQ(Z(C.Expected), Output.View, C.Encoding);
    Output.SetLength(0);
    CanonicalizeQuery(Z(C.Input16), Converter, Output, OutComp);
    EXPECT_EQ(Z(C.Expected), Output.View, C.Encoding);
    Converter.Free;
    Conv.Free;
  end;

  { with a NUL in it }
  Output.SetLength(0);
  CanonicalizeQuery(SV(RawByteString('a '#0'z'#1)), nil, Output, OutComp);
  EXPECT_EQ(Z('?a%20%00z%01'), Output.View);
end;

{ how HTML names a character that the set does not have }
function Reference(CodePoint: LongWord): RawByteString;
begin
  Result := '&#' + IntToStr(CodePoint) + ';';
end;

{ the sum over all that comes out must be the same }
procedure SameAsChromium;
var
  C: TCharacterSet;
  Conv: UConverter;
  Few, Many: UnicodeString;
  Code: LongWord;
  Converted: RawByteString;
  Name: string;
  Large: Boolean;
begin
  { the smaller sets need only the first characters, and a few from the end }
  Few := '';
  Many := '';
  for Code := $80 to $FFFF do
    { without the halves of pairs }
    if (Code < $D800) or (Code > $DFFF) then
    begin
      Many := Many + WideChar(Code);
      if (Code < $3000) or (Code >= $F000) then
        Few := Few + WideChar(Code);
    end;
  Code := $10000;
  { only some of those above 16 bits, as there are so many }
  while Code <= $10FFFF do
  begin
    WriteUnicodeCharacter(Code, Many);
    Inc(Code, 97);
  end;

  for C in kSets do
  begin
    Conv := ucnv_open(C.Name);
    EXPECT_TRUE(Conv <> nil, C.Name);
    Large := False;
    for Name in kLargeSets do
      Large := Large or (Name = C.Name);
    Converted := '';
    if Large then
      Conv.FromUnicode(SV(Many), @Reference, Converted)
    else
      Conv.FromUnicode(SV(Few), @Reference, Converted);
    EXPECT_EQ(C.Size, Length(Converted), C.Name);
    EXPECT_EQ(C.Crc, crc32(0, PByte(PAnsiChar(Converted)), Length(Converted)), C.Name);
    Conv.Free;
  end;

  { ASCII between the others, which only makes a difference to this one }
  Conv := ucnv_open('iso-2022-jp');
  Converted := '';
  Conv.FromUnicode(u('a'#$3042'b'#$00A5#$FF71#$203E#$4E00#$D83D#$DE00'z'#$3042), @Reference, Converted);
  EXPECT_EQ(Z('a'#27'$B$"'#27'(Bb'#27'(J\'#27'$B%"'#27'(J~'#27'$B0l'#27'(B&#128512;z'#27'$B$"'#27'(B'),
    SV(Converted));
  Conv.Free;
end;

{ other names for the same set, as pages may have them }
procedure Labels;

  procedure Expect(const Label_, Name: string);
  var
    Conv: UConverter;
  begin
    Conv := ucnv_open(Label_);
    if Conv = nil then
      EXPECT_EQ(Name, '', Label_)
    else
      EXPECT_EQ(Name, Conv.Name, Label_);
    Conv.Free;
  end;

begin
  { also with blanks around it }
  Expect('UTF8', 'UTF-8');
  Expect(' latin1 ', 'windows-1252');
  Expect('iso-8859-1', 'windows-1252');
  Expect('gb2312', 'GBK');
  Expect('x-sjis', 'Shift_JIS');
  Expect('ks_c_5601-1987', 'EUC-KR');
  Expect('logical', 'ISO-8859-8-I');
  { not allowed, as it could be used to smuggle in a script }
  Expect('utf-7', '');
  Expect('', '');
end;

procedure RegisterTests;
begin
  TEST('URLCanonIcuTest', 'ICUCharsetConverter', @ICUCharsetConverter);
  TEST('URLCanonIcuTest', 'QueryWithConverter', @QueryWithConverter);
  TEST('URLCanonIcuTest', 'SameAsChromium', @SameAsChromium);
  TEST('URLCanonIcuTest', 'Labels', @Labels);
end;

end.
