{ utf_string_conversions_unittest - ported from
  base/strings/utf_string_conversions_unittest.cc and
  utf_string_conversion_utils_unittest.cc, Chromium 150.0.7871.323. The names
  are the original's. Copyright 2010 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The original tests most of this through std::wstring; here the same cases go
  through UTF-16, as they do in the original on Windows. The two cases of
  ConvertUTF32ToUTF8 that UTF-16 can hold and ConvertUTF16ToUTF8 has not are
  in the latter. }
unit utf_string_conversions_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, base.strings.utf_string_conversions, base.strings.utf_string_conversion_utils,
  blaise.testing;

type
  { a text in UTF-8 and in UTF-16, and whether it was right }
  TConvertCase = record
    Utf8: RawByteString;
    Utf16: UnicodeString;
    Success: Boolean;
  end;

const
  { many scripts, also with characters above 16 bits }
  ConvertRoundtripCases: array[0..6] of UnicodeString = (
    'Google Video',
    #$7F51#$9875#$0020#$56FE#$7247#$0020#$8D44#$8BAF#$66F4#$591A#$0020#$00BB,
    #$03A0#$03B1#$03B3#$03BA#$03CC#$03C3#$03BC#$03B9#$03BF#$03C2#$0020#$0399#$03C3#$03C4#$03CC#$03C2,
    #$041F#$043E#$0438#$0441#$043A#$0020#$0441#$0442#$0440#$0430#$043D#$0438#$0446#$0020#$043D#$0430#$0020 +
    #$0440#$0443#$0441#$0441#$043A#$043E#$043C,
    #$C804#$CCB4#$C11C#$BE44#$C2A4,
    #$D800#$DF00,
    #$D807#$DD40#$D807#$DD41#$D807#$DD42#$D807#$DD43#$D807#$DD44);

  { each byte that is wrong becomes one character for that }
  Utf8Cases: array[0..7] of TConvertCase = (
    (Utf8: #$E4#$BD#$A0#$E5#$A5#$BD; Utf16: #$4F60#$597D; Success: True),
    { U+FFFF is no character, but it is a code point }
    (Utf8: #$EF#$BF#$BF'Hello'; Utf16: #$FFFF'Hello'; Success: True),
    { half a character first, and last }
    (Utf8: #$E4#$A0#$E5#$A5#$BD; Utf16: #$FFFD#$597D; Success: False),
    (Utf8: #$E5#$A5#$BD#$E4#$A0; Utf16: #$597D#$FFFD; Success: False),
    { longer than it should be }
    (Utf8: #$F0#$84#$BD#$A0#$E5#$A5#$BD; Utf16: #$FFFD#$FFFD#$FFFD#$FFFD#$597D; Success: False),
    { a surrogate }
    (Utf8: #$ED#$B0#$80; Utf16: #$FFFD#$FFFD#$FFFD; Success: False),
    (Utf8: 'A'#$F0#$90#$8C#$80'z'; Utf16: 'A'#$D800#$DF00'z'; Success: True),
    (Utf8: 'A'#$F4#$8F#$BF#$BE'z'; Utf16: 'A'#$DBFF#$DFFE'z'; Success: True));

  { a half of a pair becomes such a character too }
  Utf16Cases: array[0..7] of TConvertCase = (
    (Utf8: #$E4#$BD#$A0#$E5#$A5#$BD; Utf16: #$4F60#$597D; Success: True),
    (Utf8: #$F0#$90#$8C#$80; Utf16: #$D800#$DF00; Success: True),
    (Utf8: #$EF#$BF#$BF'Hello'; Utf16: #$FFFF'Hello'; Success: True),
    (Utf8: #$F4#$8F#$BF#$BE'Hello'; Utf16: #$DBFF#$DFFE'Hello'; Success: True),
    { the first half of a pair alone, and at the end; the second half alone }
    (Utf8: #$EF#$BF#$BD#$E5#$A5#$BD; Utf16: #$D800#$597D; Success: False),
    (Utf8: #$E5#$A5#$BD#$EF#$BF#$BD; Utf16: #$597D#$D800; Success: False),
    (Utf8: #$EF#$BF#$BD'Hello'; Utf16: #$DC01'Hello'; Success: False),
    (Utf8: 'A'#$F0#$90#$8C#$80'z'; Utf16: 'A'#$D800#$DF00'z'; Success: True));

{ how many characters there are, counted only up to a limit, or npos if there is
  a mistake }
procedure TestCountUnicodeCharacters;
begin
  EXPECT_EQ(0, CountUnicodeCharacters(SV(''), 0));
  EXPECT_EQ(1, CountUnicodeCharacters(SV('abc'), 1));
  EXPECT_EQ(3, CountUnicodeCharacters(SV('abc'), 3));
  EXPECT_EQ(0, CountUnicodeCharacters(SV('abc'), 0));
  EXPECT_EQ(3, CountUnicodeCharacters(SV('abc'), 4));
  EXPECT_EQ(4, CountUnicodeCharacters(SV('abc'#$F0#$9F#$92#$A9), 4));
  EXPECT_EQ(1, CountUnicodeCharacters(SV(#$F0#$9F#$92#$A9), 1));
  EXPECT_EQ(npos, CountUnicodeCharacters(SV(#1#$FF), 5));
end;

{ there and back again }
procedure TestConvertUTF8AndWide;
var i: LongInt;
begin
  for i := 0 to High(ConvertRoundtripCases) do
    EXPECT_EQ(ConvertRoundtripCases[i], UTF8ToUTF16(UTF16ToUTF8(ConvertRoundtripCases[i])));
end;

procedure TestConvertUTF8AndWideEmptyString;
begin
  EXPECT_EQ(SV(''), UTF16ToUTF8(u('')));
  EXPECT_EQ(u(''), UTF8ToUTF16(SV('')));
end;

procedure TestConvertUTF8ToWide;
var i: LongInt; Converted: UnicodeString;
begin
  for i := 0 to High(Utf8Cases) do
  begin
    EXPECT_EQ(Ord(Utf8Cases[i].Success), Ord(UTF8ToUTF16(SV(Utf8Cases[i].Utf8), Converted)));
    EXPECT_EQ(Utf8Cases[i].Utf16, Converted);
  end;
  { with a zero in it }
  EXPECT_TRUE(UTF8ToUTF16(SV(#0'Z'#9), Converted));
  EXPECT_EQ(u(#0'Z'#9), Converted);
  EXPECT_TRUE(UTF8ToUTF16(SV('B'), Converted));
  EXPECT_EQ(u('B'), Converted);
end;

procedure TestConvertUTF16ToUTF8;
var i: LongInt; Converted: RawByteString;
begin
  for i := 0 to High(Utf16Cases) do
  begin
    EXPECT_EQ(Ord(Utf16Cases[i].Success), Ord(UTF16ToUTF8(SV(Utf16Cases[i].Utf16), Converted)));
    EXPECT_EQ(Utf16Cases[i].Utf8, Converted);
  end;
end;

{ a character 0 does not end a text }
procedure TestConvertMultiString;
var Multi16: UnicodeString; Expected: RawByteString;
begin
  Multi16 := 'foo'#0'bar'#0'baz'#0;
  Expected := 'foo'#0'bar'#0'baz'#0;
  EXPECT_EQ(12, Length(Multi16));
  EXPECT_EQ(12, Length(Expected));
  EXPECT_EQ(Expected, UTF16ToUTF8(Multi16));
end;

procedure RegisterTests;
begin
  TEST('UtfStringConversionUtilsTest', 'CountUnicodeCharacters', @TestCountUnicodeCharacters);
  TEST('UTFStringConversionsTest', 'ConvertUTF8AndWide', @TestConvertUTF8AndWide);
  TEST('UTFStringConversionsTest', 'ConvertUTF8AndWideEmptyString', @TestConvertUTF8AndWideEmptyString);
  TEST('UTFStringConversionsTest', 'ConvertUTF8ToWide', @TestConvertUTF8ToWide);
  TEST('UTFStringConversionsTest', 'ConvertUTF16ToUTF8', @TestConvertUTF16ToUTF8);
  TEST('UTFStringConversionsTest', 'ConvertMultiString', @TestConvertMultiString);
end;

end.
