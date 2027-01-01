{ blink.layout_locale - a language as far as text depends on it: which script it
  is written in, and which fonts suit it. After Chromium 150's
  third_party/blink/renderer/platform/text/layout_locale.h, layout_locale.cc,
  locale_to_script_mapping.h and locale_to_script_mapping.cc. Copyright 2006-2010
  Apple Inc., Copyright 2016-2023 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Hyphenation and the quotes of a language are not there yet.
  - Whoever wants a TBreakIterator gives the language and the strictness to
    LineBreakRules, instead of putting both in one name. }
unit blink.layout_locale;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses icu.uscript, blink.atomic_string;

type
  { there is only one for each name }
  TLayoutLocale = class
  private
    FString: TAtomicString;
    FHarfbuzzLanguage: RawByteString;
    { the script of the language, and which forms Chinese characters have in
      it }
    FScript, FScriptForHan: UScriptCode;
    FHasScriptForHan: Boolean;
    procedure ComputeScriptForHan;
  public
    { for Get }
    constructor Create(const Locale: TAtomicString);
    { nil for an empty name. Names that differ in capitals only are the same }
    class function Get(const Locale: TAtomicString): TLayoutLocale; static;
    { that of whoever uses the program, or English }
    class function GetDefault: TLayoutLocale; static;
    class function ValueOrDefault(Locale: TLayoutLocale): TLayoutLocale; static;
    { whose forms of Chinese characters are to be used; nil if that is not known }
    class function LocaleForHan(ContentLocale: TLayoutLocale): TLayoutLocale; static;
    { the name of the default, and the languages that pages may be in, with commas between }
    class procedure SetLanguages(const Default_, AcceptLanguages: UnicodeString); static;
    function GetScriptForHan: UScriptCode;
    { False: GetScriptForHan is only a guess }
    function HasScriptForHan: Boolean;
    { as the font manager wants it }
    function LocaleForSkFontMgr: RawByteString;
    function LocaleForHanForSkFontMgr: RawByteString;
    function IsMacrolanguageChinese: Boolean;
    property LocaleString: TAtomicString read FString;
    property HarfbuzzLanguage: RawByteString read FHarfbuzzLanguage;
    property GetScript: UScriptCode read FScript;
  end;

{ of a name with four letters. USCRIPT_INVALID_CODE if there is none }
function ScriptNameToCode(const Name: UnicodeString): UScriptCode;
{ USCRIPT_COMMON if it is not known }
function LocaleToScriptCodeForFontSelection(const Locale: UnicodeString): UScriptCode;
{ from all but the language itself }
function ScriptCodeForHanFromSubtags(const Locale: UnicodeString; Delimiter: WideChar = '-'): UScriptCode;
{ whether it says which forms of Chinese characters are meant }
function IsUnambiguousHanScript(Script: UScriptCode): Boolean; inline;

implementation

uses SysUtils, blink.hash_map, blink.string_functions, harfbuzz.unicode;

type
  { a part of a name such as zh-Hant-TW, and what it says about the script }
  TSubtagScript = record
    Subtag: UnicodeString;
    Script: UScriptCode;
  end;

const
  { ISO 15924, in small letters }
  kScriptNameCodeList: array[0..105] of TSubtagScript = (
    (Subtag: 'zyyy'; Script: USCRIPT_COMMON), (Subtag: 'qaai'; Script: USCRIPT_INHERITED),
    (Subtag: 'arab'; Script: USCRIPT_ARABIC), (Subtag: 'armn'; Script: USCRIPT_ARMENIAN),
    (Subtag: 'beng'; Script: USCRIPT_BENGALI), (Subtag: 'bopo'; Script: USCRIPT_BOPOMOFO),
    (Subtag: 'cher'; Script: USCRIPT_CHEROKEE), (Subtag: 'copt'; Script: USCRIPT_COPTIC),
    (Subtag: 'cyrl'; Script: USCRIPT_CYRILLIC), (Subtag: 'dsrt'; Script: USCRIPT_DESERET),
    (Subtag: 'deva'; Script: USCRIPT_DEVANAGARI), (Subtag: 'ethi'; Script: USCRIPT_ETHIOPIC),
    (Subtag: 'geor'; Script: USCRIPT_GEORGIAN), (Subtag: 'goth'; Script: USCRIPT_GOTHIC),
    (Subtag: 'grek'; Script: USCRIPT_GREEK), (Subtag: 'gujr'; Script: USCRIPT_GUJARATI),
    (Subtag: 'guru'; Script: USCRIPT_GURMUKHI), (Subtag: 'hani'; Script: USCRIPT_HAN),
    (Subtag: 'hang'; Script: USCRIPT_HANGUL), (Subtag: 'hebr'; Script: USCRIPT_HEBREW),
    (Subtag: 'hira'; Script: USCRIPT_KATAKANA_OR_HIRAGANA), (Subtag: 'knda'; Script: USCRIPT_KANNADA),
    (Subtag: 'kana'; Script: USCRIPT_KATAKANA_OR_HIRAGANA), (Subtag: 'khmr'; Script: USCRIPT_KHMER),
    (Subtag: 'laoo'; Script: USCRIPT_LAO), (Subtag: 'latn'; Script: USCRIPT_LATIN),
    (Subtag: 'mlym'; Script: USCRIPT_MALAYALAM), (Subtag: 'mong'; Script: USCRIPT_MONGOLIAN),
    (Subtag: 'mymr'; Script: USCRIPT_MYANMAR), (Subtag: 'ogam'; Script: USCRIPT_OGHAM),
    (Subtag: 'ital'; Script: USCRIPT_OLD_ITALIC), (Subtag: 'orya'; Script: USCRIPT_ORIYA),
    (Subtag: 'runr'; Script: USCRIPT_RUNIC), (Subtag: 'sinh'; Script: USCRIPT_SINHALA),
    (Subtag: 'syrc'; Script: USCRIPT_SYRIAC), (Subtag: 'taml'; Script: USCRIPT_TAMIL),
    (Subtag: 'telu'; Script: USCRIPT_TELUGU), (Subtag: 'thaa'; Script: USCRIPT_THAANA),
    (Subtag: 'thai'; Script: USCRIPT_THAI), (Subtag: 'tibt'; Script: USCRIPT_TIBETAN),
    (Subtag: 'cans'; Script: USCRIPT_CANADIAN_ABORIGINAL), (Subtag: 'yiii'; Script: USCRIPT_YI),
    (Subtag: 'tglg'; Script: USCRIPT_TAGALOG), (Subtag: 'hano'; Script: USCRIPT_HANUNOO),
    (Subtag: 'buhd'; Script: USCRIPT_BUHID), (Subtag: 'tagb'; Script: USCRIPT_TAGBANWA),
    (Subtag: 'brai'; Script: USCRIPT_BRAILLE), (Subtag: 'cprt'; Script: USCRIPT_CYPRIOT),
    (Subtag: 'limb'; Script: USCRIPT_LIMBU), (Subtag: 'linb'; Script: USCRIPT_LINEAR_B),
    (Subtag: 'osma'; Script: USCRIPT_OSMANYA), (Subtag: 'shaw'; Script: USCRIPT_SHAVIAN),
    (Subtag: 'tale'; Script: USCRIPT_TAI_LE), (Subtag: 'ugar'; Script: USCRIPT_UGARITIC),
    (Subtag: 'hrkt'; Script: USCRIPT_KATAKANA_OR_HIRAGANA), (Subtag: 'bugi'; Script: USCRIPT_BUGINESE),
    (Subtag: 'glag'; Script: USCRIPT_GLAGOLITIC), (Subtag: 'khar'; Script: USCRIPT_KHAROSHTHI),
    (Subtag: 'sylo'; Script: USCRIPT_SYLOTI_NAGRI), (Subtag: 'talu'; Script: USCRIPT_NEW_TAI_LUE),
    (Subtag: 'tfng'; Script: USCRIPT_TIFINAGH), (Subtag: 'xpeo'; Script: USCRIPT_OLD_PERSIAN),
    (Subtag: 'bali'; Script: USCRIPT_BALINESE), (Subtag: 'batk'; Script: USCRIPT_BATAK),
    (Subtag: 'blis'; Script: USCRIPT_BLISSYMBOLS), (Subtag: 'brah'; Script: USCRIPT_BRAHMI),
    (Subtag: 'cham'; Script: USCRIPT_CHAM), (Subtag: 'cirt'; Script: USCRIPT_CIRTH),
    (Subtag: 'cyrs'; Script: USCRIPT_OLD_CHURCH_SLAVONIC_CYRILLIC),
    (Subtag: 'egyd'; Script: USCRIPT_DEMOTIC_EGYPTIAN), (Subtag: 'egyh'; Script: USCRIPT_HIERATIC_EGYPTIAN),
    (Subtag: 'egyp'; Script: USCRIPT_EGYPTIAN_HIEROGLYPHS), (Subtag: 'geok'; Script: USCRIPT_KHUTSURI),
    (Subtag: 'hans'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'hant'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'hmng'; Script: USCRIPT_PAHAWH_HMONG), (Subtag: 'hung'; Script: USCRIPT_OLD_HUNGARIAN),
    (Subtag: 'inds'; Script: USCRIPT_HARAPPAN_INDUS), (Subtag: 'java'; Script: USCRIPT_JAVANESE),
    (Subtag: 'kali'; Script: USCRIPT_KAYAH_LI), (Subtag: 'latf'; Script: USCRIPT_LATIN_FRAKTUR),
    (Subtag: 'latg'; Script: USCRIPT_LATIN_GAELIC), (Subtag: 'lepc'; Script: USCRIPT_LEPCHA),
    (Subtag: 'lina'; Script: USCRIPT_LINEAR_A), (Subtag: 'mand'; Script: USCRIPT_MANDAIC),
    (Subtag: 'maya'; Script: USCRIPT_MAYAN_HIEROGLYPHS), (Subtag: 'mero'; Script: USCRIPT_MEROITIC_HIEROGLYPHS),
    (Subtag: 'nkoo'; Script: USCRIPT_NKO), (Subtag: 'orkh'; Script: USCRIPT_ORKHON),
    (Subtag: 'perm'; Script: USCRIPT_OLD_PERMIC), (Subtag: 'phag'; Script: USCRIPT_PHAGS_PA),
    (Subtag: 'phnx'; Script: USCRIPT_PHOENICIAN), (Subtag: 'plrd'; Script: USCRIPT_MIAO),
    (Subtag: 'roro'; Script: USCRIPT_RONGORONGO), (Subtag: 'sara'; Script: USCRIPT_SARATI),
    (Subtag: 'syre'; Script: USCRIPT_ESTRANGELO_SYRIAC), (Subtag: 'syrj'; Script: USCRIPT_WESTERN_SYRIAC),
    (Subtag: 'syrn'; Script: USCRIPT_EASTERN_SYRIAC), (Subtag: 'teng'; Script: USCRIPT_TENGWAR),
    (Subtag: 'vaii'; Script: USCRIPT_VAI), (Subtag: 'visp'; Script: USCRIPT_VISIBLE_SPEECH),
    (Subtag: 'xsux'; Script: USCRIPT_CUNEIFORM), (Subtag: 'jpan'; Script: USCRIPT_KATAKANA_OR_HIRAGANA),
    (Subtag: 'kore'; Script: USCRIPT_HANGUL), (Subtag: 'zxxx'; Script: USCRIPT_UNWRITTEN_LANGUAGES),
    (Subtag: 'zzzz'; Script: USCRIPT_UNKNOWN));

  { what each language is usually written in }
  kLocaleScriptList: array[0..269] of TSubtagScript = (
    (Subtag: 'aa'; Script: USCRIPT_LATIN), (Subtag: 'ab'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ady'; Script: USCRIPT_CYRILLIC), (Subtag: 'aeb'; Script: USCRIPT_ARABIC),
    (Subtag: 'af'; Script: USCRIPT_LATIN), (Subtag: 'ak'; Script: USCRIPT_LATIN),
    (Subtag: 'am'; Script: USCRIPT_ETHIOPIC), (Subtag: 'ar'; Script: USCRIPT_ARABIC),
    (Subtag: 'arq'; Script: USCRIPT_ARABIC), (Subtag: 'ary'; Script: USCRIPT_ARABIC),
    (Subtag: 'arz'; Script: USCRIPT_ARABIC), (Subtag: 'as'; Script: USCRIPT_BENGALI),
    (Subtag: 'ast'; Script: USCRIPT_LATIN), (Subtag: 'av'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ay'; Script: USCRIPT_LATIN), (Subtag: 'az'; Script: USCRIPT_LATIN),
    (Subtag: 'azb'; Script: USCRIPT_ARABIC), (Subtag: 'ba'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'bal'; Script: USCRIPT_ARABIC), (Subtag: 'be'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'bej'; Script: USCRIPT_ARABIC), (Subtag: 'bg'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'bi'; Script: USCRIPT_LATIN), (Subtag: 'bn'; Script: USCRIPT_BENGALI),
    (Subtag: 'bo'; Script: USCRIPT_TIBETAN), (Subtag: 'bqi'; Script: USCRIPT_ARABIC),
    (Subtag: 'brh'; Script: USCRIPT_ARABIC), (Subtag: 'bs'; Script: USCRIPT_LATIN),
    (Subtag: 'ca'; Script: USCRIPT_LATIN), (Subtag: 'ce'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ceb'; Script: USCRIPT_LATIN), (Subtag: 'ch'; Script: USCRIPT_LATIN),
    (Subtag: 'chk'; Script: USCRIPT_LATIN), (Subtag: 'cja'; Script: USCRIPT_ARABIC),
    (Subtag: 'cjm'; Script: USCRIPT_ARABIC), (Subtag: 'ckb'; Script: USCRIPT_ARABIC),
    (Subtag: 'cs'; Script: USCRIPT_LATIN), (Subtag: 'cy'; Script: USCRIPT_LATIN),
    (Subtag: 'da'; Script: USCRIPT_LATIN), (Subtag: 'dcc'; Script: USCRIPT_ARABIC),
    (Subtag: 'de'; Script: USCRIPT_LATIN), (Subtag: 'doi'; Script: USCRIPT_ARABIC),
    (Subtag: 'dv'; Script: USCRIPT_THAANA), (Subtag: 'dyo'; Script: USCRIPT_ARABIC),
    (Subtag: 'dz'; Script: USCRIPT_TIBETAN), (Subtag: 'ee'; Script: USCRIPT_LATIN),
    (Subtag: 'efi'; Script: USCRIPT_LATIN), (Subtag: 'el'; Script: USCRIPT_GREEK),
    (Subtag: 'en'; Script: USCRIPT_LATIN), (Subtag: 'es'; Script: USCRIPT_LATIN),
    (Subtag: 'et'; Script: USCRIPT_LATIN), (Subtag: 'eu'; Script: USCRIPT_LATIN),
    (Subtag: 'fa'; Script: USCRIPT_ARABIC), (Subtag: 'fi'; Script: USCRIPT_LATIN),
    (Subtag: 'fil'; Script: USCRIPT_LATIN), (Subtag: 'fj'; Script: USCRIPT_LATIN),
    (Subtag: 'fo'; Script: USCRIPT_LATIN), (Subtag: 'fr'; Script: USCRIPT_LATIN),
    (Subtag: 'fur'; Script: USCRIPT_LATIN), (Subtag: 'fy'; Script: USCRIPT_LATIN),
    (Subtag: 'ga'; Script: USCRIPT_LATIN), (Subtag: 'gaa'; Script: USCRIPT_LATIN),
    (Subtag: 'gba'; Script: USCRIPT_ARABIC), (Subtag: 'gbz'; Script: USCRIPT_ARABIC),
    (Subtag: 'gd'; Script: USCRIPT_LATIN), (Subtag: 'gil'; Script: USCRIPT_LATIN),
    (Subtag: 'gl'; Script: USCRIPT_LATIN), (Subtag: 'gjk'; Script: USCRIPT_ARABIC),
    (Subtag: 'gju'; Script: USCRIPT_ARABIC), (Subtag: 'glk'; Script: USCRIPT_ARABIC),
    (Subtag: 'gn'; Script: USCRIPT_LATIN), (Subtag: 'gsw'; Script: USCRIPT_LATIN),
    (Subtag: 'gu'; Script: USCRIPT_GUJARATI), (Subtag: 'ha'; Script: USCRIPT_LATIN),
    (Subtag: 'haw'; Script: USCRIPT_LATIN), (Subtag: 'haz'; Script: USCRIPT_ARABIC),
    (Subtag: 'he'; Script: USCRIPT_HEBREW), (Subtag: 'hi'; Script: USCRIPT_DEVANAGARI),
    (Subtag: 'hil'; Script: USCRIPT_LATIN), (Subtag: 'hnd'; Script: USCRIPT_ARABIC),
    (Subtag: 'hno'; Script: USCRIPT_ARABIC), (Subtag: 'ho'; Script: USCRIPT_LATIN),
    (Subtag: 'hr'; Script: USCRIPT_LATIN), (Subtag: 'ht'; Script: USCRIPT_LATIN),
    (Subtag: 'hu'; Script: USCRIPT_LATIN), (Subtag: 'hy'; Script: USCRIPT_ARMENIAN),
    (Subtag: 'id'; Script: USCRIPT_LATIN), (Subtag: 'ig'; Script: USCRIPT_LATIN), (Subtag: 'ii'; Script: USCRIPT_YI),
    (Subtag: 'ilo'; Script: USCRIPT_LATIN), (Subtag: 'inh'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'is'; Script: USCRIPT_LATIN), (Subtag: 'it'; Script: USCRIPT_LATIN),
    (Subtag: 'iu'; Script: USCRIPT_CANADIAN_ABORIGINAL), (Subtag: 'ja'; Script: USCRIPT_KATAKANA_OR_HIRAGANA),
    (Subtag: 'jv'; Script: USCRIPT_LATIN), (Subtag: 'ka'; Script: USCRIPT_GEORGIAN),
    (Subtag: 'kaj'; Script: USCRIPT_LATIN), (Subtag: 'kam'; Script: USCRIPT_LATIN),
    (Subtag: 'kbd'; Script: USCRIPT_CYRILLIC), (Subtag: 'kha'; Script: USCRIPT_LATIN),
    (Subtag: 'khw'; Script: USCRIPT_ARABIC), (Subtag: 'kk'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'kl'; Script: USCRIPT_LATIN), (Subtag: 'km'; Script: USCRIPT_KHMER),
    (Subtag: 'kn'; Script: USCRIPT_KANNADA), (Subtag: 'ko'; Script: USCRIPT_HANGUL),
    (Subtag: 'kok'; Script: USCRIPT_DEVANAGARI), (Subtag: 'kos'; Script: USCRIPT_LATIN),
    (Subtag: 'kpe'; Script: USCRIPT_LATIN), (Subtag: 'krc'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ks'; Script: USCRIPT_ARABIC), (Subtag: 'ku'; Script: USCRIPT_ARABIC),
    (Subtag: 'kum'; Script: USCRIPT_CYRILLIC), (Subtag: 'kvx'; Script: USCRIPT_ARABIC),
    (Subtag: 'kxp'; Script: USCRIPT_ARABIC), (Subtag: 'ky'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'la'; Script: USCRIPT_LATIN), (Subtag: 'lah'; Script: USCRIPT_ARABIC),
    (Subtag: 'lb'; Script: USCRIPT_LATIN), (Subtag: 'lez'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'lki'; Script: USCRIPT_ARABIC), (Subtag: 'ln'; Script: USCRIPT_LATIN),
    (Subtag: 'lo'; Script: USCRIPT_LAO), (Subtag: 'lrc'; Script: USCRIPT_ARABIC),
    (Subtag: 'lt'; Script: USCRIPT_LATIN), (Subtag: 'luz'; Script: USCRIPT_ARABIC),
    (Subtag: 'lv'; Script: USCRIPT_LATIN), (Subtag: 'mai'; Script: USCRIPT_DEVANAGARI),
    (Subtag: 'mdf'; Script: USCRIPT_CYRILLIC), (Subtag: 'mfa'; Script: USCRIPT_ARABIC),
    (Subtag: 'mg'; Script: USCRIPT_LATIN), (Subtag: 'mh'; Script: USCRIPT_LATIN),
    (Subtag: 'mi'; Script: USCRIPT_LATIN), (Subtag: 'mk'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ml'; Script: USCRIPT_MALAYALAM), (Subtag: 'mn'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'mr'; Script: USCRIPT_DEVANAGARI), (Subtag: 'ms'; Script: USCRIPT_LATIN),
    (Subtag: 'mt'; Script: USCRIPT_LATIN), (Subtag: 'mvy'; Script: USCRIPT_ARABIC),
    (Subtag: 'my'; Script: USCRIPT_MYANMAR), (Subtag: 'myv'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'mzn'; Script: USCRIPT_ARABIC), (Subtag: 'na'; Script: USCRIPT_LATIN),
    (Subtag: 'nb'; Script: USCRIPT_LATIN), (Subtag: 'ne'; Script: USCRIPT_DEVANAGARI),
    (Subtag: 'niu'; Script: USCRIPT_LATIN), (Subtag: 'nl'; Script: USCRIPT_LATIN),
    (Subtag: 'nn'; Script: USCRIPT_LATIN), (Subtag: 'nr'; Script: USCRIPT_LATIN),
    (Subtag: 'nso'; Script: USCRIPT_LATIN), (Subtag: 'ny'; Script: USCRIPT_LATIN),
    (Subtag: 'oc'; Script: USCRIPT_LATIN), (Subtag: 'om'; Script: USCRIPT_LATIN),
    (Subtag: 'or'; Script: USCRIPT_ORIYA), (Subtag: 'os'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'pa'; Script: USCRIPT_GURMUKHI), (Subtag: 'pag'; Script: USCRIPT_LATIN),
    (Subtag: 'pap'; Script: USCRIPT_LATIN), (Subtag: 'pau'; Script: USCRIPT_LATIN),
    (Subtag: 'pl'; Script: USCRIPT_LATIN), (Subtag: 'pon'; Script: USCRIPT_LATIN),
    (Subtag: 'prd'; Script: USCRIPT_ARABIC), (Subtag: 'prs'; Script: USCRIPT_ARABIC),
    (Subtag: 'ps'; Script: USCRIPT_ARABIC), (Subtag: 'pt'; Script: USCRIPT_LATIN),
    (Subtag: 'qu'; Script: USCRIPT_LATIN), (Subtag: 'rm'; Script: USCRIPT_LATIN),
    (Subtag: 'rmt'; Script: USCRIPT_ARABIC), (Subtag: 'rn'; Script: USCRIPT_LATIN),
    (Subtag: 'ro'; Script: USCRIPT_LATIN), (Subtag: 'ru'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'rw'; Script: USCRIPT_LATIN), (Subtag: 'sa'; Script: USCRIPT_DEVANAGARI),
    (Subtag: 'sah'; Script: USCRIPT_CYRILLIC), (Subtag: 'sat'; Script: USCRIPT_LATIN),
    (Subtag: 'sd'; Script: USCRIPT_ARABIC), (Subtag: 'sdh'; Script: USCRIPT_ARABIC),
    (Subtag: 'se'; Script: USCRIPT_LATIN), (Subtag: 'sg'; Script: USCRIPT_LATIN),
    (Subtag: 'shi'; Script: USCRIPT_ARABIC), (Subtag: 'si'; Script: USCRIPT_SINHALA),
    (Subtag: 'sid'; Script: USCRIPT_LATIN), (Subtag: 'sk'; Script: USCRIPT_LATIN),
    (Subtag: 'skr'; Script: USCRIPT_ARABIC), (Subtag: 'sl'; Script: USCRIPT_LATIN),
    (Subtag: 'sm'; Script: USCRIPT_LATIN), (Subtag: 'so'; Script: USCRIPT_LATIN),
    (Subtag: 'sq'; Script: USCRIPT_LATIN), (Subtag: 'sr'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'ss'; Script: USCRIPT_LATIN), (Subtag: 'st'; Script: USCRIPT_LATIN),
    (Subtag: 'su'; Script: USCRIPT_LATIN), (Subtag: 'sus'; Script: USCRIPT_ARABIC),
    (Subtag: 'sv'; Script: USCRIPT_LATIN), (Subtag: 'sw'; Script: USCRIPT_LATIN),
    (Subtag: 'swb'; Script: USCRIPT_ARABIC), (Subtag: 'syr'; Script: USCRIPT_ARABIC),
    (Subtag: 'ta'; Script: USCRIPT_TAMIL), (Subtag: 'te'; Script: USCRIPT_TELUGU),
    (Subtag: 'tet'; Script: USCRIPT_LATIN), (Subtag: 'tg'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'th'; Script: USCRIPT_THAI), (Subtag: 'ti'; Script: USCRIPT_ETHIOPIC),
    (Subtag: 'tig'; Script: USCRIPT_ETHIOPIC), (Subtag: 'tk'; Script: USCRIPT_LATIN),
    (Subtag: 'tkl'; Script: USCRIPT_LATIN), (Subtag: 'tl'; Script: USCRIPT_LATIN),
    (Subtag: 'tn'; Script: USCRIPT_LATIN), (Subtag: 'to'; Script: USCRIPT_LATIN),
    (Subtag: 'tpi'; Script: USCRIPT_LATIN), (Subtag: 'tr'; Script: USCRIPT_LATIN),
    (Subtag: 'trv'; Script: USCRIPT_LATIN), (Subtag: 'ts'; Script: USCRIPT_LATIN),
    (Subtag: 'tt'; Script: USCRIPT_CYRILLIC), (Subtag: 'ttt'; Script: USCRIPT_ARABIC),
    (Subtag: 'tvl'; Script: USCRIPT_LATIN), (Subtag: 'tw'; Script: USCRIPT_LATIN),
    (Subtag: 'ty'; Script: USCRIPT_LATIN), (Subtag: 'tyv'; Script: USCRIPT_CYRILLIC),
    (Subtag: 'udm'; Script: USCRIPT_CYRILLIC), (Subtag: 'ug'; Script: USCRIPT_ARABIC),
    (Subtag: 'uk'; Script: USCRIPT_CYRILLIC), (Subtag: 'und'; Script: USCRIPT_LATIN),
    (Subtag: 'ur'; Script: USCRIPT_ARABIC), (Subtag: 'uz'; Script: USCRIPT_CYRILLIC),
    (Subtag: 've'; Script: USCRIPT_LATIN), (Subtag: 'vi'; Script: USCRIPT_LATIN),
    (Subtag: 'wal'; Script: USCRIPT_ETHIOPIC), (Subtag: 'war'; Script: USCRIPT_LATIN),
    (Subtag: 'wo'; Script: USCRIPT_LATIN), (Subtag: 'xh'; Script: USCRIPT_LATIN),
    (Subtag: 'yap'; Script: USCRIPT_LATIN), (Subtag: 'yo'; Script: USCRIPT_LATIN),
    (Subtag: 'za'; Script: USCRIPT_LATIN), (Subtag: 'zdj'; Script: USCRIPT_ARABIC),
    (Subtag: 'zh'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zu'; Script: USCRIPT_LATIN),
    (Subtag: 'cdo'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'cjy'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'cmn'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'cpx'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'czh'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'czo'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'gan'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'hsn'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'mnp'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'wuu'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'hak'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'lzh'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'nan'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'yue'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'zh-cdo'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zh-cjy'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'zh-cmn'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zh-cpx'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'zh-czh'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zh-czo'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'zh-gan'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zh-hsn'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'zh-mnp'; Script: USCRIPT_SIMPLIFIED_HAN), (Subtag: 'zh-wuu'; Script: USCRIPT_SIMPLIFIED_HAN),
    (Subtag: 'zh-hak'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'zh-lzh'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'zh-nan'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'zh-yue'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'zh-hk'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'zh-mo'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'zh-tw'; Script: USCRIPT_TRADITIONAL_HAN));

  { countries that say which forms of Chinese characters are meant }
  kRegionScriptList: array[0..4] of TSubtagScript = (
    (Subtag: 'hk'; Script: USCRIPT_TRADITIONAL_HAN), (Subtag: 'jp'; Script: USCRIPT_KATAKANA_OR_HIRAGANA),
    (Subtag: 'kr'; Script: USCRIPT_HANGUL), (Subtag: 'mo'; Script: USCRIPT_TRADITIONAL_HAN),
    (Subtag: 'tw'; Script: USCRIPT_TRADITIONAL_HAN));

{ whether a and b are the same but for capitals. b has none }
function Same(const A, B: UnicodeString): Boolean;
var I: LongInt;
begin
  if Length(A) <> Length(B) then Exit(False);
  for I := 1 to Length(A) do
    { only ASCII has capitals here }
    if (A[I] <> B[I]) and not ((A[I] >= 'A') and (A[I] <= 'Z') and (Ord(A[I]) + 32 = Ord(B[I]))) then Exit(False);
  Result := True;
end;

{ names are taken apart from their end }
function LastDash(const S: UnicodeString): LongInt;
begin
  Result := Length(S);
  while (Result > 0) and (S[Result] <> '-') do Dec(Result);
end;

{ the four that have forms of their own }
function IsUnambiguousHanScript(Script: UScriptCode): Boolean;
begin
  Result := (Script = USCRIPT_KATAKANA_OR_HIRAGANA) or (Script = USCRIPT_SIMPLIFIED_HAN)
    or (Script = USCRIPT_TRADITIONAL_HAN) or (Script = USCRIPT_HANGUL);
end;

function ScriptNameToCode(const Name: UnicodeString): UScriptCode;
var I: LongInt;
begin
  { this is asked once for each name, so looking at all of them is fast enough }
  for I := 0 to High(kScriptNameCodeList) do
    if Same(Name, kScriptNameCodeList[I].Subtag) then Exit(kScriptNameCodeList[I].Script);
  Result := USCRIPT_INVALID_CODE;
end;

function LocaleToScriptCodeForFontSelection(const Locale: UnicodeString): UScriptCode;
var Tag: UnicodeString; I, P: LongInt; Code: UScriptCode;
begin
  { POSIX has underscores }
  Tag := UnicodeStringReplace(Locale, '_', '-', [rfReplaceAll]);
  while Tag <> '' do
  begin
    { the whole name first, and then shorter and shorter ones }
    for I := 0 to High(kLocaleScriptList) do
      if Same(Tag, kLocaleScriptList[I].Subtag) then Exit(kLocaleScriptList[I].Script);
    { zh-Hant: the script itself is there }
    P := LastDash(Tag);
    if P = 0 then Break;
    { four letters are a script }
    if Length(Tag) - P = 4 then
    begin
      Code := ScriptNameToCode(Copy(Tag, P + 1, 4));
      if (Code <> USCRIPT_INVALID_CODE) and (Code <> USCRIPT_UNKNOWN) then Exit(Code);
    end;
    { without the last part }
    SetLength(Tag, P - 1);
  end;
  Result := USCRIPT_COMMON;
end;

function ScriptCodeForHanFromRegion(const Region: UnicodeString): UScriptCode;
var I: LongInt;
begin
  for I := 0 to High(kRegionScriptList) do
    if Same(Region, kRegionScriptList[I].Subtag) then Exit(kRegionScriptList[I].Script);
  Result := USCRIPT_COMMON;
end;

function ScriptCodeForHanFromSubtags(const Locale: UnicodeString; Delimiter: WideChar): UScriptCode;
var I, P: LongInt;
begin
  { the first part is the language, which does not matter here }
  P := Pos(Delimiter, Locale);
  while P > 0 do
  begin
    I := P + 1;
    P := Pos(Delimiter, Locale, I);
    { the length of the part decides what it is }
    if P = 0 then Result := Length(Locale) + 1 - I else Result := P - I;
    case Result of
      { two letters are a country }
      2: begin
        Result := ScriptCodeForHanFromRegion(Copy(Locale, I, 2));
        if Result <> USCRIPT_COMMON then Exit;
      end;
      { four are a script }
      4: begin
        Result := ScriptNameToCode(Copy(Locale, I, 4));
        if IsUnambiguousHanScript(Result) then Exit;
      end;
    end;
  end;
  Result := USCRIPT_COMMON;
end;

{ TLayoutLocale }

{ all that were made. They stay until the program ends }
var
  { by the name in small letters }
  Locales: THashMap<UnicodeString, TLayoutLocale>;
  { what the user of the browser reads }
  DefaultLocale, DefaultLocaleForHan: TLayoutLocale;
  DefaultLocaleForHanComputed: Boolean;
  CurrentAcceptLanguages: UnicodeString;

{ all that can be known from the name is found out once }
constructor TLayoutLocale.Create(const Locale: TAtomicString);
begin
  FString := Locale;
  FHarfbuzzLanguage := HbLanguage(RawByteString(UTF8Encode(Locale.Text)));
  FScript := LocaleToScriptCodeForFontSelection(Locale);
  FScriptForHan := USCRIPT_COMMON;
end;

class function TLayoutLocale.Get(const Locale: TAtomicString): TLayoutLocale;
var Key: UnicodeString;
begin
  { a page without lang has none }
  if Locale.IsEmpty then Exit(nil);
  Key := ToAsciiLowerString(Locale.Text);
  Result := Locales.At(Key);
  if Result <> nil then Exit;
  Result := TLayoutLocale.Create(Locale);
  Locales.Set_(Key, Result);
end;

class function TLayoutLocale.GetDefault: TLayoutLocale;
begin
  { nobody has said anything yet }
  if DefaultLocale = nil then DefaultLocale := Get(TAtomicString.Create('en-US'));
  Result := DefaultLocale;
end;

class function TLayoutLocale.ValueOrDefault(Locale: TLayoutLocale): TLayoutLocale;
begin
  if Locale = nil then Result := GetDefault else Result := Locale;
end;

class procedure TLayoutLocale.SetLanguages(const Default_, AcceptLanguages: UnicodeString);
begin
  DefaultLocale := Get(TAtomicString.Create(Default_));
  CurrentAcceptLanguages := AcceptLanguages;
  { it depends on both, so it is found again when needed }
  DefaultLocaleForHanComputed := False;
end;

{ if the language does not say it, its parts may }
procedure TLayoutLocale.ComputeScriptForHan;
begin
  FHasScriptForHan := True;
  FScriptForHan := FScript;
  if IsUnambiguousHanScript(FScript) then Exit;
  FScriptForHan := ScriptCodeForHanFromSubtags(FString);
  if FScriptForHan <> USCRIPT_COMMON then Exit;
  { nothing says it, so this is a guess }
  FScriptForHan := USCRIPT_SIMPLIFIED_HAN;
  FHasScriptForHan := False;
end;

function TLayoutLocale.GetScriptForHan: UScriptCode;
begin
  { USCRIPT_COMMON stands for not known yet }
  if FScriptForHan = USCRIPT_COMMON then ComputeScriptForHan;
  Result := FScriptForHan;
end;

function TLayoutLocale.HasScriptForHan: Boolean;
begin
  if FScriptForHan = USCRIPT_COMMON then ComputeScriptForHan;
  Result := FHasScriptForHan;
end;

class function TLayoutLocale.LocaleForHan(ContentLocale: TLayoutLocale): TLayoutLocale;
var Token: UnicodeString; Locale: TLayoutLocale;
begin
  { the page says it }
  if (ContentLocale <> nil) and ContentLocale.HasScriptForHan then Exit(ContentLocale);
  { otherwise the languages of the user are asked, in their order }
  if not DefaultLocaleForHanComputed then
  begin
    DefaultLocaleForHanComputed := True;
    DefaultLocaleForHan := nil;
    for Token in CurrentAcceptLanguages.Split([',']) do
    begin
      Locale := Get(TAtomicString.Create(Token.Trim));
      if (Locale = nil) or not Locale.HasScriptForHan then Continue;
      DefaultLocaleForHan := Locale;
      Break;
    end;
    { and then the language of the browser itself }
    if (DefaultLocaleForHan = nil) and GetDefault.HasScriptForHan then DefaultLocaleForHan := GetDefault;
  end;
  Result := DefaultLocaleForHan;
end;

{ Skia only knows these four }
function SkFontMgrLocaleOf(Script: UScriptCode): RawByteString;
begin
  case Script of
    USCRIPT_KATAKANA_OR_HIRAGANA: Result := 'ja';
    USCRIPT_HANGUL: Result := 'ko';
    USCRIPT_SIMPLIFIED_HAN: Result := 'zh-Hans';
    USCRIPT_TRADITIONAL_HAN: Result := 'zh-Hant';
  else
    Result := '';
  end;
end;

function TLayoutLocale.LocaleForSkFontMgr: RawByteString;
var Parts: TArray<UnicodeString>; I: LongInt; Name: RawByteString;
begin
  Result := SkFontMgrLocaleOf(FScript);
  if Result <> '' then Exit;
  { en-US becomes en, but sr-Latn stays, as the script matters }
  Parts := UnicodeStringReplace(FString.Text, '_', '-', [rfReplaceAll]).Split(['-']);
  Result := LowerCase(RawByteString(UTF8Encode(Parts[0])));
  if Result = '' then Result := 'und';
  { the first part with four letters is the script }
  for I := 1 to High(Parts) do
    if Length(Parts[I]) = 4 then
    begin
      Name := LowerCase(RawByteString(UTF8Encode(Parts[I])));
      { Latn, not latn }
      Name[1] := UpCase(Name[1]);
      Exit(Result + '-' + Name);
    end;
end;

function TLayoutLocale.LocaleForHanForSkFontMgr: RawByteString;
begin
  Result := SkFontMgrLocaleOf(GetScriptForHan);
end;

function TLayoutLocale.IsMacrolanguageChinese: Boolean;
const kTags = ' cdo cjy cmn cnp cpx csp czh czo gan hak hnm hsn luh lzh mnp nan sjc wuu yue zh ';
{ zh and all languages that are Chinese }
var Language: UnicodeString; P: LongInt;
begin
  Language := ToAsciiLowerString(FString.Text);
  P := Pos('-', Language);
  if P > 0 then SetLength(Language, P - 1);
  Result := Pos(' ' + Language + ' ', kTags) > 0;
end;

{ the hash map does not own them }
procedure FreeLocales;
var Entry: THashMap<UnicodeString, TLayoutLocale>.PEntry;
begin
  for Entry in Locales do Entry.Value.Free;
end;

finalization
  FreeLocales;
end.
