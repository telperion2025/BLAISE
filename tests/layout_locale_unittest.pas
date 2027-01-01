{ layout_locale_unittest - tests of blink.layout_locale. After Chromium 150's
  third_party/blink/renderer/platform/text/layout_locale_test.cc. Copyright 2015
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: BreakKeyword and ExistingKeywordName, as line breaking is not asked
  for by a name here (see blink.text_break_iterator), and GetQuotesData. }
unit layout_locale_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, icu.uscript, blink.atomic_string, blink.layout_locale, blaise.testing;

const
  kNone = USCRIPT_INVALID_CODE;
  kJapanese = USCRIPT_KATAKANA_OR_HIRAGANA;
  kSimplified = USCRIPT_SIMPLIFIED_HAN;
  kTraditional = USCRIPT_TRADITIONAL_HAN;

function Locale(const Name: UnicodeString): TLayoutLocale;
begin
  Result := TLayoutLocale.Get(TAtomicString.Create(Name));
end;

procedure LayoutLocaleTest_Get;
begin
  { without a name there is no language }
  EXPECT_TRUE(Locale('') = nil);
  EXPECT_EQ('en-us', LowerCase(string(Locale('en-us').LocaleString.Text)));
  EXPECT_EQ('ja-jp', LowerCase(string(Locale('ja-jp').LocaleString.Text)));
end;

{ each language is there only once, however it is written }
procedure LayoutLocaleTest_GetCaseInsensitive;
begin
  EXPECT_TRUE(Locale('en-us') = Locale('en-US'));
end;

{ ForHan is kNone if the name does not say it }
procedure CheckLocale(const Name: string; Script: UScriptCode; const ForFonts: string; ForHan: UScriptCode;
  IsChinese: Boolean = False);
var L: TLayoutLocale;
begin
  { which script the language is written in, and which one its Chinese
    characters are for }
  L := Locale(UnicodeString(Name));
  EXPECT_TRUE(L.GetScript = Script, Name);
  EXPECT_TRUE(L.HasScriptForHan = (ForHan <> kNone), Name);
  { this one is taken then }
  if ForHan = kNone then ForHan := kSimplified;
  EXPECT_TRUE(L.GetScriptForHan = ForHan, Name);
  EXPECT_TRUE(L.IsMacrolanguageChinese = IsChinese, Name);
  EXPECT_EQ(ForFonts, L.LocaleForSkFontMgr);
end;

procedure LocaleTestDataFixture_Script;
const
  { the many ways to say Chinese, for the two ways to write it }
  kChineseSimplified: array[0..11] of string = ('zh', 'zh-CN', 'zh-SG', 'wuu', 'zh-wuu', 'zh-Hans', 'zh-hans',
    'yue-Hans', 'zh-yue-Hans', 'wuu-TW', 'zh-wuu-TW', 'zh-cn');
  kChineseTraditional: array[0..12] of string = ('zh-HK', 'zh-MO', 'zh-TW', 'nan', 'yue', 'zh-nan', 'zh-yue', 'zh-Hant',
    'zh-hant', 'wuu-Hant', 'zh-wuu-Hant', 'yue-CN', 'zh-yue-CN');
var Name: string;
begin
  CheckLocale('en-US', USCRIPT_LATIN, 'en', kNone);
  CheckLocale('en-Latn-US', USCRIPT_LATIN, 'en-Latn', kNone);
  CheckLocale('en-Latn', USCRIPT_LATIN, 'en-Latn', kNone);
  CheckLocale('ar-Arab', USCRIPT_ARABIC, 'ar-Arab', kNone);
  CheckLocale('und-Arab', USCRIPT_ARABIC, 'und-Arab', kNone);
  CheckLocale('und-Thai', USCRIPT_THAI, 'und-Thai', kNone);
  for Name in ['ja-JP', 'ja', 'ja-US'] do CheckLocale(Name, kJapanese, 'ja', kJapanese);
  for Name in ['ko-KR', 'ko', 'ko-US'] do CheckLocale(Name, USCRIPT_HANGUL, 'ko', USCRIPT_HANGUL);
  for Name in kChineseSimplified do CheckLocale(Name, kSimplified, 'zh-Hans', kSimplified, True);
  for Name in kChineseTraditional do CheckLocale(Name, kTraditional, 'zh-Hant', kTraditional, True);
  { the script goes before the country }
  for Name in ['en-Hans', 'en-Hans-TW', 'en-TW-Hans'] do CheckLocale(Name, kSimplified, 'zh-Hans', kSimplified);
  for Name in ['en-Hant', 'en-Hant-CN', 'en-CN-Hant'] do CheckLocale(Name, kTraditional, 'zh-Hant', kTraditional);
  { a country alone does not change the script of the language }
  CheckLocale('en-CN', USCRIPT_LATIN, 'en', kNone);
  CheckLocale('en-SG', USCRIPT_LATIN, 'en', kNone);
  { but it says how Chinese characters are to look }
  for Name in ['en-HK', 'en-MO', 'en-TW'] do CheckLocale(Name, USCRIPT_LATIN, 'en', kTraditional);
  CheckLocale('en-JP', USCRIPT_LATIN, 'en', kJapanese);
  CheckLocale('en-US-JP', USCRIPT_LATIN, 'en', kJapanese);
  CheckLocale('en-KR', USCRIPT_LATIN, 'en', USCRIPT_HANGUL);
end;

procedure LayoutLocaleTest_AcceptLanguagesChanged;

  { Script is USCRIPT_COMMON if none of them says it }
  procedure Check(const Languages: string; Script: UScriptCode = USCRIPT_COMMON; const ForFonts: string = '');
  var L: TLayoutLocale;
  begin
    { the languages that the user reads, best first }
    TLayoutLocale.SetLanguages('en', UnicodeString(Languages));
    L := TLayoutLocale.LocaleForHan(nil);
    EXPECT_TRUE((L <> nil) = (Script <> USCRIPT_COMMON), Languages);
    if L = nil then Exit;
    EXPECT_TRUE(L.GetScriptForHan = Script, Languages);
    EXPECT_EQ(ForFonts, L.LocaleForHanForSkFontMgr);
  end;

begin
  { one that has such characters }
  Check('ja-JP', kJapanese, 'ja');
  Check('ko-KR', USCRIPT_HANGUL, 'ko');
  Check('zh-CN', kSimplified, 'zh-Hans');
  Check('zh-HK', kTraditional, 'zh-Hant');
  Check('zh-TW', kTraditional, 'zh-Hant');
  Check('ja', kJapanese, 'ja');
  Check('ko', USCRIPT_HANGUL, 'ko');
  Check('zh', kSimplified, 'zh-Hans');
  { one that only names such a country }
  Check('en-JP', kJapanese, 'ja');
  Check('en-US,ja-JP', kJapanese, 'ja');
  Check('en-US,en-JP', kJapanese, 'ja');
  { the first one }
  Check('ja-JP,zh-CN', kJapanese, 'ja');
  Check('zh-TW,ja-JP', kTraditional, 'zh-Hant');
  { none of them has any }
  Check(',en-US');
  Check('en-US');
  Check('');
end;

procedure RegisterTests;
begin
  TEST('LayoutLocaleTest', 'Get', LayoutLocaleTest_Get);
  TEST('LayoutLocaleTest', 'GetCaseInsensitive', LayoutLocaleTest_GetCaseInsensitive);
  TEST('LayoutLocaleTest', 'AcceptLanguagesChanged', LayoutLocaleTest_AcceptLanguagesChanged);
  TEST('LocaleTestDataFixture', 'Script', LocaleTestDataFixture_Script);
end;

end.
