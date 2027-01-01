{ css_selector_parser_unittest - after Chromium 150's third_party/blink/
  renderer/core/css/parser/css_selector_parser_test.cc. Copyright 2015 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: UseCountShadowPseudo and IsWhereUseCount, since nothing is counted;
  UserActionPseudoClassValidAfterHoverablePseudoElements and PseudoChild_* but
  for PseudoChild_InPseudoList_FeatureDisabled, whose features are not turned on
  in this version of Chromium. ObservedSelectors and PseudoElement are new. }
unit css_selector_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.vector, blink.atomic_string, blink.qualified_name, blink.css_parser_mode,
  blink.css_parser_context, blink.css_tokenizer, blink.css_selector, blink.css_selector_parser,
  blink.computed_style_constants;

{ a formula like 2n+1, with its two numbers }
type
  TANPlusB = record
    Text: UnicodeString;
    A, B: LongInt;
  end;

  { stands for the rule outside, which & refers to }
  TTestParent = class(TNestingParent)
  public
    List: TCSSSelectorList;
    function FirstSelector: PCSSSelector; override;
  end;

const
  { every way to write such a formula; numbers that are too large become the
    largest there is }
  kValidANPlusB: array[0..47] of TANPlusB = (
    (Text: 'odd'; A: 2; B: 1), (Text: 'OdD'; A: 2; B: 1), (Text: 'even'; A: 2; B: 0), (Text: 'EveN'; A: 2; B: 0),
    (Text: '0'; A: 0; B: 0), (Text: '8'; A: 0; B: 8), (Text: '+12'; A: 0; B: 12), (Text: '-14'; A: 0; B: -14),
    (Text: '0n'; A: 0; B: 0), (Text: '16N'; A: 16; B: 0), (Text: '-19n'; A: -19; B: 0), (Text: '+23n'; A: 23; B: 0),
    (Text: 'n'; A: 1; B: 0), (Text: 'N'; A: 1; B: 0), (Text: '+n'; A: 1; B: 0), (Text: '-n'; A: -1; B: 0),
    (Text: '-N'; A: -1; B: 0), (Text: '6n-3'; A: 6; B: -3), (Text: '-26N-33'; A: -26; B: -33),
    (Text: 'n-18'; A: 1; B: -18), (Text: '+N-5'; A: 1; B: -5), (Text: '-n-7'; A: -1; B: -7),
    (Text: '0n+0'; A: 0; B: 0), (Text: '10n+5'; A: 10; B: 5), (Text: '10N +5'; A: 10; B: 5),
    (Text: '10n -5'; A: 10; B: -5), (Text: 'N+6'; A: 1; B: 6), (Text: 'n +6'; A: 1; B: 6),
    (Text: '+n -7'; A: 1; B: -7), (Text: '-N -8'; A: -1; B: -8), (Text: '-n+9'; A: -1; B: 9),
    (Text: '33N- 22'; A: 33; B: -22), (Text: '+n- 25'; A: 1; B: -25), (Text: 'N- 46'; A: 1; B: -46),
    (Text: 'n- 0'; A: 1; B: 0), (Text: '-N- 951'; A: -1; B: -951), (Text: '-n- 951'; A: -1; B: -951),
    (Text: '29N + 77'; A: 29; B: 77), (Text: '29n - 77'; A: 29; B: -77), (Text: '+n + 61'; A: 1; B: 61),
    (Text: '+N - 63'; A: 1; B: -63), (Text: '+n/**/- 48'; A: 1; B: -48), (Text: '-n + 81'; A: -1; B: 81),
    (Text: '-N - 88'; A: -1; B: -88), (Text: '3091970736n + 1'; A: High(LongInt); B: 1),
    (Text: '-3091970736n + 1'; A: Low(LongInt); B: 1), (Text: 'N- 3091970736'; A: 1; B: -High(LongInt)),
    (Text: 'N+ 3091970736'; A: 1; B: High(LongInt)));
  { a space or a sign at a wrong place }
  kInvalidANPlusB: array[0..9] of UnicodeString = (
    ' odd', '+ n', '3m+4', '12n--34', '12n- -34', '12n- +34', '23n-+43', '10n 5', '10n + +5', '10n + -5');
  { what is no element of its own cannot be in these lists }
  kPseudoElementsInCompoundLists: array[0..7] of UnicodeString = (
    ':not(::before)', ':not(::content)', ':host(::before)', ':host(::content)', ':host-context(::before)',
    ':host-context(::content)', ':-webkit-any(::after, ::before)', ':-webkit-any(::content, span)');
  { what may follow such a part, and what may not }
  kValidSimpleAfterPseudoElementInCompound: array[0..9] of UnicodeString = (
    '::-webkit-volume-slider:hover', '::selection:window-inactive', '::search-text:current',
    '::search-text:not(:current)', '::-webkit-scrollbar:disabled', '::-webkit-volume-slider:not(:hover)',
    '::-webkit-scrollbar:not(:horizontal)', '::slotted(span)::before', '::slotted(div)::after',
    '::slotted(div)::view-transition');
  kInvalidSimpleAfterPseudoElementInCompound: array[0..20] of UnicodeString = (
    '::before#id', '::after:hover', '.class::content::before', '::shadow.class',
    '::selection:window-inactive::before', '::search-text.class', '::search-text::before', '::search-text:hover',
    '::-webkit-volume-slider.class', '::before:not(.a)', '::shadow:not(::after)',
    '::-webkit-scrollbar:vertical:not(:first-child)', 'video::-webkit-media-text-track-region-container.scrolling',
    'div ::before.a', '::slotted(div):hover', '::slotted(div)::slotted(span)', '::slotted(div)::before:hover',
    '::slotted(div)::before::slotted(span)', '::slotted(*)::first-letter', '::slotted(.class)::first-line',
    '::slotted([attr])::-webkit-scrollbar');
  { wrong, but the browser's own sheet uses it }
  kWorkaroundForInvalidCustomPseudoInUAStyle: array[0..1] of UnicodeString = (
    'video::-webkit-media-text-track-region-container.scrolling',
    'input[type="range" i]::-webkit-media-slider-container > div');
  { nothing can be within them }
  kInvalidPseudoElementInNonRightmostCompound: array[0..4] of UnicodeString = (
    '::-webkit-volume-slider *', '::before *', '::-webkit-scrollbar *', '::cue *', '::selection *');
  { a namespace that was not declared, and signs that stand alone }
  kUnresolvedNamespacePrefix: array[0..2] of UnicodeString = (
    'ns|div', 'div ns|div', 'div ns|div ');
  kUnexpectedPipe: array[0..2] of UnicodeString = (
    'div | .c', '| div', ' | div');
  kAttributeSelectorUniversalInvalid: array[0..1] of UnicodeString = (
    '[*]', '[*|*]');
  { parts that an element shows to the outside }
  kShadowPartPseudoElementValid: array[0..2] of UnicodeString = (
    '::part(ident)', 'host::part(ident)', 'host::part(ident):hover');
  kShadowPartAndBeforeAfterPseudoElementValid: array[0..5] of UnicodeString = (
    '::part(ident)::before', '::part(ident)::after', '::part(ident)::placeholder', '::part(ident)::first-line',
    '::part(ident)::first-letter', '::part(ident)::selection');
  kInvalidPseudoIsArguments: array[0..43] of UnicodeString = ( { what is parsed, and what comes out }
    ':is(::-webkit-progress-bar)', ':is()', ':is(::-webkit-progress-value)', ':is()',
    ':is(::-webkit-slider-runnable-track)', ':is()', ':is(::-webkit-slider-thumb)', ':is()', ':is(::after)', ':is()',
    ':is(::backdrop)', ':is()', ':is(::before)', ':is()', ':is(::cue)', ':is()', ':is(::first-letter)', ':is()',
    ':is(::first-line)', ':is()', ':is(::grammar-error)', ':is()', ':is(::marker)', ':is()', ':is(::placeholder)',
    ':is()', ':is(::selection)', ':is()', ':is(::slotted)', ':is()', ':is(::spelling-error)', ':is()', ':is(:after)',
    ':is()', ':is(:before)', ':is()', ':is(:cue)', ':is()', ':is(:first-letter)', ':is()', ':is(:first-line)',
    ':is()', ':is(:unknown(&))', ':is(:unknown(&))');
  kNestedSelectorValidity: array[0..125] of UnicodeString = ( { what is parsed, and what comes out }
    '::slotted(:is(.a .b))', '::slotted(:is())', '::slotted(:is(.a + .b))', '::slotted(:is())',
    '::slotted(:is(.a, .b + .c))', '::slotted(:is(.a))', ':host(:is(.a .b))', ':host(:is())', ':host(:is(.a + .b))',
    ':host(:is())', ':host(:is(.a, .b + .c))', ':host(:is(.a))', ':host-context(:is(.a .b))', ':host-context(:is())',
    ':host-context(:is(.a + .b))', ':host-context(:is())', ':host-context(:is(.a, .b + .c))',
    ':host-context(:is(.a))', '::cue(:is(.a .b))', '::cue(:is())', '::cue(:is(.a + .b))', '::cue(:is())',
    '::cue(:is(.a, .b + .c))', '::cue(:is(.a))', '::part(foo):is(.a)', '::part(foo):is()',
    '::part(foo):is(.a:hover)', '::part(foo):is()', '::part(foo):is(:hover.a)', '::part(foo):is()',
    '::part(foo):is(:hover + .a)', '::part(foo):is()', '::part(foo):is(.a + :hover)', '::part(foo):is()',
    '::part(foo):is(:hover:first-child)', '::part(foo):is()', '::part(foo):is(:first-child:hover)',
    '::part(foo):is()', '::part(foo):is(:hover, :where(.a))', '::part(foo):is(:hover, :where())',
    '::part(foo):is(:hover, .a)', '::part(foo):is(:hover)', '::part(foo):is(:state(bar), .a)',
    '::part(foo):is(:state(bar))', '::part(foo):is(:first-child)', '::part(foo):is()',
    '::-webkit-scrollbar:is(:focus)', '::-webkit-scrollbar:is()', '::selection:is(:focus)', '::selection:is()',
    '::-webkit-input-placeholder:is(:enabled)', '::-webkit-input-placeholder:is()',
    '::-webkit-input-placeholder:is(:not(:enabled))', '::-webkit-input-placeholder:is()', ':is(.a, .b)',
    ':is(.a, .b)', ':is(.a'#10')', ':is(.a)', ':is(.a .b, .c)', ':is(.a .b, .c)', ':is(.a :is(.b .c), .d)',
    ':is(.a :is(.b .c), .d)', ':is(.a :where(.b .c), .d)', ':is(.a :where(.b .c), .d)', ':where(.a :is(.b .c), .d)',
    ':where(.a :is(.b .c), .d)', ':not(:is(.a))', ':not(:is(.a))', ':not(:is(.a, .b))', ':not(:is(.a, .b))',
    ':not(:is(.a + .b, .c .d))', ':not(:is(.a + .b, .c .d))', ':not(:where(:not(.a)))', ':not(:where(:not(.a)))',
    '::slotted(:is(.a))', '::slotted(:is(.a))', '::slotted(:is(div.a))', '::slotted(:is(div.a))',
    '::slotted(:is(.a, .b))', '::slotted(:is(.a, .b))', ':host(:is(.a))', ':host(:is(.a))', ':host(:is(div.a))',
    ':host(:is(div.a))', ':host(:is(.a, .b))', ':host(:is(.a, .b))', ':host(:is(.a'#10'))', ':host(:is(.a))',
    ':host-context(:is(.a))', ':host-context(:is(.a))', ':host-context(:is(div.a))', ':host-context(:is(div.a))',
    ':host-context(:is(.a, .b))', ':host-context(:is(.a, .b))', '::cue(:is(.a))', '::cue(:is(.a))',
    '::cue(:is(div.a))', '::cue(:is(div.a))', '::cue(:is(.a, .b))', '::cue(:is(.a, .b))', '::part(foo):is(:hover)',
    '::part(foo):is(:hover)', '::part(foo):is(:hover:focus)', '::part(foo):is(:hover:focus)',
    '::part(foo):is(:is(:hover))', '::part(foo):is(:is(:hover))', '::part(foo):is(:focus, :hover)',
    '::part(foo):is(:focus, :hover)', '::part(foo):is(:focus, :is(:hover))', '::part(foo):is(:focus, :is(:hover))',
    '::part(foo):is(:focus, :state(bar))', '::part(foo):is(:focus, :state(bar))', '::-webkit-scrollbar:is(:enabled)',
    '::-webkit-scrollbar:is(:enabled)', '::selection:is(:window-inactive)', '::selection:is(:window-inactive)',
    '::-webkit-input-placeholder:is(:hover)', '::-webkit-input-placeholder:is(:hover)',
    '::-webkit-input-placeholder:is(:not(:hover))', '::-webkit-input-placeholder:is(:not(:hover))',
    '::-webkit-input-placeholder:where(:hover)', '::-webkit-input-placeholder:where(:hover)',
    '::-webkit-input-placeholder:is()', '::-webkit-input-placeholder:is()',
    '::-webkit-input-placeholder:is(:where(:hover))', '::-webkit-input-placeholder:is(:where(:hover))');
  kIsWhereForgiving: array[0..37] of UnicodeString = ( { what is parsed, and what comes out }
    ':is():where()', ':is():where()', ':is(.a, .b):where(.c)', ':is(.a, .b):where(.c)', ':is(.a, :unknown, .b)',
    ':is(.a, .b)', ':where(.a, :unknown, .b)', ':where(.a, .b)', ':is(.a, :unknown)', ':is(.a)', ':is(:unknown, .a)',
    ':is(.a)', ':is(:unknown)', ':is()', ':is(:unknown, :where(.a))', ':is(:where(.a))',
    ':is(:unknown, :where(:unknown))', ':is(:where())', ':is(.a, :is(.b, :unknown), .c)', ':is(.a, :is(.b), .c)',
    ':host(:is(.a, .b + .c, .d))', ':host(:is(.a, .d))', ':is(,,  ,, )', ':is()', ':is(.a,,,,)', ':is(.a)',
    ':is(,,.a,,)', ':is(.a)', ':is(,,,,.a)', ':is(.a)', ':is(@x {,.b,}, .a)', ':is(.a)', ':is({,.b,} @x, .a)',
    ':is(.a)', ':is((@x), .a)', ':is(.a)', ':is((.b), .a)', ':is(.a)');
  kInvalidPseudoHasArguments: array[0..71] of UnicodeString = ( { what is parsed, and what comes out }
    ':has(:has(.a))', '', ':has(.a, :has(.b), .c)', '', ':has(.a, :has(.b))', '', ':has(:has(.a), .b)', '',
    ':has(:is(:has(.a)))', ':has(:is())', ':has(::-webkit-progress-bar)', '', ':has(::-webkit-progress-value)', '',
    ':has(::-webkit-slider-runnable-track)', '', ':has(::-webkit-slider-thumb)', '', ':has(::after)', '',
    ':has(::backdrop)', '', ':has(::before)', '', ':has(::cue)', '', ':has(::first-letter)', '',
    ':has(::first-line)', '', ':has(::grammar-error)', '', ':has(::marker)', '', ':has(::placeholder)', '',
    ':has(::selection)', '', ':has(::slotted(*))', '', ':has(::part(foo))', '', ':has(::spelling-error)', '',
    ':has(:after)', '', ':has(:before)', '', ':has(:cue)', '', ':has(:first-letter)', '', ':has(:first-line)', '',
    ':has()', '', ':has(,,  ,, )', '', ':has(.a,,,,)', '', ':has(,,.a,,)', '', ':has(,,,,.a)', '',
    ':has(@x {,.b,}, .a)', '', ':has({,.b,} @x, .a)', '', ':has((@x), .a)', '', ':has((.b), .a)', '');
  kNestedHasSelectorValidity: array[0..45] of UnicodeString = ( { what is parsed, and what comes out }
    '::slotted(:has(.a))', '', ':host(:has(.a))', '', ':host-context(:has(.a))', '', '::cue(:has(.a))', '',
    '::part(foo):has(:hover)', '', '::part(foo):has(:hover:focus)', '', '::part(foo):has(:focus, :hover)', '',
    '::part(foo):has(:focus)', '', '::part(foo):has(:focus, :state(bar))', '', '::part(foo):has(.a)', '',
    '::part(foo):has(.a:hover)', '', '::part(foo):has(:hover.a)', '', '::part(foo):has(:hover + .a)', '',
    '::part(foo):has(.a + :hover)', '', '::part(foo):has(:hover:enabled)', '', '::part(foo):has(:enabled:hover)', '',
    '::part(foo):has(:hover, :where(.a))', '', '::part(foo):has(:hover, .a)', '', '::part(foo):has(:state(bar), .a)',
    '', '::part(foo):has(:enabled)', '', '::-webkit-scrollbar:has(:enabled)', '',
    '::selection:has(:window-inactive)', '', '::-webkit-input-placeholder:has(:hover)', '');
  { the text, and how it is written back: a * that says nothing is left out }
  kSerializedUniversal: array[0..19] of UnicodeString = (
    '*::-webkit-volume-slider', '::-webkit-volume-slider', '*::cue(i)', '::cue(i)', '*:host-context(.x)',
    '*:host-context(.x)', '*:host', '*:host', '|*::-webkit-volume-slider', '|*::-webkit-volume-slider', '|*::cue(i)',
    '|*::cue(i)', '*|*::-webkit-volume-slider', '::-webkit-volume-slider', '*|*::cue(i)', '::cue(i)',
    'ns|*::-webkit-volume-slider', 'ns|*::-webkit-volume-slider', 'ns|*::cue(i)', 'ns|*::cue(i)');
  { only the browser's own sheet may use these }
  kInternalPseudo: array[0..8] of UnicodeString = (
    '::-internal-whatever', '::-internal-media-controls-text-track-list', ':-internal-is-html',
    ':-internal-list-box', ':-internal-multi-select-focus', ':-internal-shadow-host-has-non-auto-appearance',
    ':-internal-spatial-navigation-focus', ':-internal-video-persistent', ':-internal-video-persistent-ancestor');
  { a selector, and below it the marks for the test }
  kScopeContaining: array[0..39] of UnicodeString = (
    '.a', '  ', 'div > .a', '        ', 'div > :is(.b, main) ~ .a', '                        ', ':scope', '^     ',
    '.a :scope', '   ^     ', '.a > :scope > .b', '     ^          ', ':scope > :scope', '^        ^     ',
    ':scope > .a > :scope', '^             ^     ', '.a > :is(.b, :scope, .c) .d', '     ^       ^             ',
    '.a > :not(.b, :scope, .c) .d', '     ^        ^             ', '.a > :is(.b, :scope, .c):scope .d',
    '     ^       ^          ^        ', '.a > :is(.b, :scope, .c):scope .d:scope',
    '     ^       ^          ^        ^     ', '.a > :is(.b, :scope, :scope, .c):scope .d:scope',
    '     ^       ^       ^          ^        ^     ', '.a > :has(> :scope):scope > .b',
    '     ^      ^      ^          ', '.a > :is(.b, &, .c) .d', '     ^       ^        ', '.a > :not(.b, &, .c) .d',
    '     ^        ^        ', '.a > :is(.b, &, .c)& .d', '     ^       ^     ^   ', '.a > :is(.b, &, .c)& .d&',
    '     ^       ^     ^   ^', '.a > :is(.b, &, &, .c)& .d&', '     ^       ^  ^     ^   ^', '.a > :has(> &)& > .b',
    '     ^      ^ ^     ');
  { languages: empty, simple, with a star, wrong but allowed, and wrong }
  kLangEmpty: array[0..0] of UnicodeString = (
    ':lang()');
  kLangLanguageRangeIdent: array[0..6] of UnicodeString = (
    ':lang(en)', ':lang(pt-BR)', ':lang(zh-Hant)', ':lang(zh-cmn-Hans-CN)', ':lang( en)', ':lang(en )', ':lang( en )');
  kLangEscapedWildcardsLanguageRangeIdent: array[0..3] of UnicodeString = (
    ':lang(\*)', ':lang(\*-US)', ':lang(en-\*)', ':lang(\*-\*)');
  kLangMalformedLanguageRangeIdent: array[0..11] of UnicodeString = (
    ':lang(--)', ':lang(-en)', ':lang(en-)', ':lang(en--US)', ':lang(en--23)', ':lang(--2)', ':lang(en123)',
    ':lang(e123n)', ':lang(ninechars)', ':lang(en-123456789)', ':lang(en-ninechars)', ':lang(en-US-ninechars)');
  kLangInvalidCharsLanguageRangeIdent: array[0..7] of UnicodeString = (
    ':lang(caf'#$00E9')', ':lang(es-Espa'#$00F1'a)', ':lang('#$65E5''#$672C''#$8A9E')', ':lang(en_US)',
    ':lang( my\.thing )', ':lang( you\&me )', ':lang( j\ a )', ':lang(me\ \&\ you)');
  kLangNotIdent: array[0..38] of UnicodeString = (
    ':lang(-)', ':lang(-1)', ':lang(-*)', ':lang(3en)', ':lang(1-en)', ':lang(3.14)', ':lang(*)', ':lang(en-*)',
    ':lang(en*US)', ':lang(+)', ':lang(.)', ':lang(!)', ':lang(@)', ':lang( - en )', ':lang( en - )',
    ':lang( en -US )', ':lang( en- US )', ':lang( en - US )', ':lang(,)', ':lang(en,)', ':lang(,en)',
    ':lang(en,,fr)', ':lang(en, fr,)', ':lang(en fr, de)', ':lang(en fr)', ':lang("en" fr)', ':lang(en "fr")',
    ':lang("en" "fr")', ':lang(en'')', ':lang(en")', ':lang("en"- )', ':lang("en"-US)', ':lang(en-"US")',
    ':lang("en"-"US")', ':lang(123)', ':lang(1e2)', ':lang(50% )', ':lang(2em )', ':lang(#FFF )');
  kLangInvalidListValues: array[0..7] of UnicodeString = (
    ':lang(en,  *  )', ':lang(en,  -  )', ':lang(en, en-*)', ':lang(en, 123 )', ':lang(en, 1e2 )', ':lang(en, 50% )',
    ':lang(en, 2em )', ':lang(en, #FFF)');
  kLangExtendedLangRangesParsing: array[0..22] of UnicodeString = (
    ':lang(en, fr)', ':lang(en-US, fr-FR, ja-JP)', ':lang(en, fr, de)', ':lang(my\.thing, en)',
    ':lang(fr, en_US, ---)', ':lang( caf'#$00E9', en_US, j\ a )', ':lang("en")', ':lang("")', ':lang("  ")',
    ':lang("*")', ':lang("*-US")', ':lang("en-*")', ':lang("*-*-*")', ':lang(''en'')', ':lang(''*-US'')',
    ':lang("en US")', ':lang("en.US")', ':lang(en, "*-US")', ':lang("*", en)', ':lang(en, "fr-*", ja)',
    ':lang("en", fr)', ':lang(  en  ,  fr  ,  de  )', ':lang( "*" , en )');

{ what the observer has seen }
var Observed: UnicodeString;

function TTestParent.FirstSelector: PCSSSelector;
begin
  Result := List.First;
end;

{ a list of selectors, in a rule for div if it is nested }
function Parse(const Text: UnicodeString; Mode: TCSSParserMode = kHTMLStandardMode;
  NestingType: TCSSNestingType = TCSSNestingType.kNone): TCSSSelectorList;
var
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
  Parent: TTestParent;
begin
  Options.Context := TCSSParserContext.Create(Mode);
  Options.Namespaces := TCSSNamespaces.Create;
  Options.NestingType := NestingType;
  if NestingType <> TCSSNestingType.kNone then
  begin
    Parent := TTestParent.Create;
    Parent.List := Parse('div');
    Options.ParentRule := Parent;
  end;
  Stream.Init(Text);
  Result := TCSSSelectorList.Create(ParseSelector(Stream, Options));
end;

{ all of these must be understood }
procedure ExpectValid(const Texts: array of UnicodeString);
var I: LongInt;
begin
  for I := 0 to High(Texts) do EXPECT_TRUE(Parse(Texts[I]).IsValid, UTF8Encode(Texts[I]));
end;

{ the same as a part of the browser's own sheet }
procedure ExpectValidInUASheet(const Texts: array of UnicodeString);
var I: LongInt;
begin
  for I := 0 to High(Texts) do EXPECT_TRUE(Parse(Texts[I], kUASheetMode).IsValid, UTF8Encode(Texts[I]));
end;

{ none of these may be understood }
procedure ExpectInvalid(const Texts: array of UnicodeString);
var I: LongInt;
begin
  for I := 0 to High(Texts) do EXPECT_FALSE(Parse(Texts[I]).IsValid, UTF8Encode(Texts[I]));
end;

{ written again, it is the same }
procedure ExpectSame(const Texts: array of UnicodeString);
var I: LongInt;
begin
  for I := 0 to High(Texts) do EXPECT_EQ(Texts[I], Parse(Texts[I]).SelectorsText);
end;

{ two and two }
procedure ExpectTexts(const Texts: array of UnicodeString);
var I: LongInt;
begin
  for I := 0 to High(Texts) div 2 do
    EXPECT_EQ(Texts[I * 2 + 1], Parse(Texts[I * 2]).SelectorsText, UTF8Encode(Texts[I * 2]));
end;

{ both numbers must be right }
procedure ValidANPlusB;
var
  Stream: TCSSParserTokenStream;
  I, A, B: LongInt;
begin
  for I := 0 to High(kValidANPlusB) do
  begin
    Stream.Init(kValidANPlusB[I].Text);
    EXPECT_TRUE(ConsumeANPlusB(Stream, A, B), UTF8Encode(kValidANPlusB[I].Text));
    EXPECT_EQ(kValidANPlusB[I].A, A, UTF8Encode(kValidANPlusB[I].Text));
    EXPECT_EQ(kValidANPlusB[I].B, B, UTF8Encode(kValidANPlusB[I].Text));
  end;
end;

{ none of them is a formula }
procedure InvalidANPlusB;
var
  Stream: TCSSParserTokenStream;
  I, A, B: LongInt;
begin
  for I := 0 to High(kInvalidANPlusB) do
  begin
    Stream.Init(kInvalidANPlusB[I]);
    EXPECT_FALSE(ConsumeANPlusB(Stream, A, B), UTF8Encode(kInvalidANPlusB[I]));
  end;
end;

{ the tests with nothing but a list from above }
procedure PseudoElementsInCompoundLists;
begin
  ExpectInvalid(kPseudoElementsInCompoundLists);
end;

procedure ValidSimpleAfterPseudoElementInCompound;
begin
  ExpectValid(kValidSimpleAfterPseudoElementInCompound);
end;

procedure InvalidSimpleAfterPseudoElementInCompound;
begin
  ExpectInvalid(kInvalidSimpleAfterPseudoElementInCompound);
end;

procedure WorkaroundForInvalidCustomPseudoInUAStyle;
begin
  ExpectValidInUASheet(kWorkaroundForInvalidCustomPseudoInUAStyle);
end;

procedure InvalidPseudoElementInNonRightmostCompound;
begin
  ExpectInvalid(kInvalidPseudoElementInNonRightmostCompound);
end;

procedure UnresolvedNamespacePrefix;
begin
  ExpectInvalid(kUnresolvedNamespacePrefix);
end;

procedure UnexpectedPipe;
begin
  ExpectInvalid(kUnexpectedPipe);
end;

procedure AttributeSelectorUniversalInvalid;
begin
  ExpectInvalid(kAttributeSelectorUniversalInvalid);
end;

procedure ShadowPartPseudoElementValid;
begin
  ExpectSame(kShadowPartPseudoElementValid);
end;

procedure ShadowPartAndBeforeAfterPseudoElementValid;
begin
  ExpectSame(kShadowPartAndBeforeAfterPseudoElementValid);
end;

procedure InvalidPseudoIsArguments;
begin
  ExpectTexts(kInvalidPseudoIsArguments);
end;

procedure NestedSelectorValidity;
begin
  ExpectTexts(kNestedSelectorValidity);
end;

procedure IsWhereForgiving;
begin
  ExpectTexts(kIsWhereForgiving);
end;

procedure InvalidPseudoHasArguments;
begin
  ExpectTexts(kInvalidPseudoHasArguments);
end;

procedure NestedHasSelectorValidity;
begin
  ExpectTexts(kNestedHasSelectorValidity);
end;

procedure LangEmpty;
begin
  ExpectInvalid(kLangEmpty);
end;

procedure LangLanguageRangeIdent;
begin
  ExpectValid(kLangLanguageRangeIdent);
end;

procedure LangEscapedWildcardsLanguageRangeIdent;
begin
  ExpectValid(kLangEscapedWildcardsLanguageRangeIdent);
end;

procedure LangMalformedLanguageRangeIdent;
begin
  ExpectValid(kLangMalformedLanguageRangeIdent);
end;

procedure LangInvalidCharsLanguageRangeIdent;
begin
  ExpectValid(kLangInvalidCharsLanguageRangeIdent);
end;

procedure LangNotIdent;
begin
  ExpectInvalid(kLangNotIdent);
end;

procedure LangInvalidListValues;
begin
  ExpectInvalid(kLangInvalidListValues);
end;

procedure LangExtendedLangRangesParsing;
begin
  ExpectInvalid(kLangExtendedLangRangesParsing);
end;

{ here the namespace ns is known }
procedure SerializedUniversal;
var
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
  I: LongInt;
begin
  Options.Context := TCSSParserContext.Create(kHTMLStandardMode);
  Options.Namespaces := TCSSNamespaces.Create;
  Options.Namespaces.Add(TAtomicString.Create('ns'), TAtomicString.Create('http://ns.org'));
  for I := 0 to High(kSerializedUniversal) div 2 do
  begin
    Stream.Init(kSerializedUniversal[I * 2]);
    EXPECT_EQ(kSerializedUniversal[I * 2 + 1],
      TCSSSelectorList.Create(ParseSelector(Stream, Options)).SelectorsText);
  end;
end;

{ a page cannot use them, but the browser can }
procedure InternalPseudo;
begin
  ExpectInvalid(kInternalPseudo);
  ExpectValidInUASheet(kInternalPseudo);
end;

{ the leftmost part of the one selector }
function LastPart(List: TCSSSelectorList): PCSSSelector;
begin
  Result := List.First;
  if Result = nil then Exit;
  EXPECT_TRUE(List.IsSingleComplexSelector);
  while Result.NextSimpleSelector <> nil do Result := Result.NextSimpleSelector;
end;

{ the parts that are shown while one page changes into the next }
procedure TransitionPseudoStyles;

  procedure Expect(const Text, Argument: UnicodeString; PseudoType: TPseudoType);
  var Part: PCSSSelector;
  begin
    Part := LastPart(Parse(Text));
    EXPECT_TRUE(Part.PseudoType = PseudoType, UTF8Encode(Text));
    EXPECT_EQ(Argument, Part.IdentList[0].Text);
  end;

begin
  { the star is kept as an empty name }
  Expect('html::view-transition-group(*)', '', kPseudoViewTransitionGroup);
  Expect('html::view-transition-group(foo)', 'foo', kPseudoViewTransitionGroup);
  Expect('html::view-transition-image-pair(foo)', 'foo', kPseudoViewTransitionImagePair);
  Expect('html::view-transition-group-children(foo)', 'foo', kPseudoViewTransitionGroupChildren);
  Expect('html::view-transition-old(foo)', 'foo', kPseudoViewTransitionOld);
  Expect('html::view-transition-new(foo)', 'foo', kPseudoViewTransitionNew);
  Expect('::view-transition-group(foo)', 'foo', kPseudoViewTransitionGroup);
  Expect('div::view-transition-group(*)', '', kPseudoViewTransitionGroup);
  { nothing may follow it }
  EXPECT_FALSE(Parse('::view-transition-group(*)::before').IsValid);
  EXPECT_FALSE(Parse('::view-transition-group(*):hover').IsValid);
end;

{ the buttons and marks for scrolling }
procedure ScrollControlPseudos;
begin
  EXPECT_TRUE(LastPart(Parse('ul::scroll-marker-group')).PseudoType = kPseudoScrollMarkerGroup);
  EXPECT_TRUE(LastPart(Parse('li::scroll-marker')).PseudoType = kPseudoScrollMarker);
  EXPECT_TRUE(LastPart(Parse('div::scroll-button(up)')).PseudoType = kPseudoScrollButton);
  EXPECT_TRUE(LastPart(Parse('div::scroll-button(left)')).PseudoType = kPseudoScrollButton);
  EXPECT_TRUE(LastPart(Parse('div::scroll-button(*)')).PseudoType = kPseudoScrollButton);
end;

{ a column of a box that is scrolled }
procedure ColumnPseudo;
begin
  EXPECT_TRUE(LastPart(Parse('.scroller::column')).PseudoType = kPseudoColumn);
  EXPECT_TRUE(LastPart(Parse('#scroller::column')).PseudoType = kPseudoColumn);
  EXPECT_TRUE(LastPart(Parse('div::column')).PseudoType = kPseudoColumn);
  EXPECT_FALSE(Parse('div::before::column').IsValid);
  EXPECT_FALSE(Parse('div::after::column').IsValid);
end;

{ the list is empty, as what was in it is not allowed there }
procedure PseudoChild_InPseudoList_FeatureDisabled;
var List: TCSSSelectorList;
begin
  List := Parse(':is(div::after)', kUASheetMode);
  EXPECT_EQ(1, List.ComputeLength);
  EXPECT_FALSE(List.First.SelectorList.IsValid);
  List := Parse(':where(div::after)', kUASheetMode);
  EXPECT_EQ(1, List.ComputeLength);
  EXPECT_FALSE(List.First.SelectorList.IsValid);
  EXPECT_FALSE(Parse(':not(div::after)', kUASheetMode).IsValid);
end;

{ the sign of Kelvin is no capital of k }
procedure ASCIILowerHTMLStrict;
begin
  EXPECT_EQ(#$212A'bd', Parse('\212a bd').First.TagQName.LocalName.Text);
  EXPECT_EQ(#$212A'lass', Parse('[\212alass]').First.Attribute.LocalName.Text);
  EXPECT_EQ(#$212A'lass', Parse('.\212alass').First.Value.Text);
  EXPECT_EQ(#$212A'lass', Parse('#\212alass').First.Value.Text);
end;

{ for old pages upper and lower case are the same, but the text is kept }
procedure ASCIILowerHTMLQuirks;
begin
  EXPECT_EQ(#$212A'bd', Parse('\212a bd', kHTMLQuirksMode).First.TagQName.LocalName.Text);
  EXPECT_EQ(#$212A'lass', Parse('[\212alass]', kHTMLQuirksMode).First.Attribute.LocalName.Text);
  EXPECT_EQ(#$212A'lass', Parse('.\212aLASS', kHTMLQuirksMode).First.Value.Text);
  EXPECT_EQ(#$212A'lass', Parse('#\212aLASS', kHTMLQuirksMode).First.Value.Text);
  EXPECT_EQ('.'#$212A'LASS', Parse('.\212aLASS', kHTMLQuirksMode).SelectorsText);
end;

{ some parts lie in a tree of their own, so the way there is not a usual one }
procedure ImplicitShadowCrossingCombinators;

  procedure Expect(const Text: UnicodeString; const Names: array of UnicodeString;
    const Relations: array of TRelationType);
  var
    Part: PCSSSelector;
    I: LongInt;
  begin
    { from right to left, each part with the way to the next }
    Part := Parse(Text).First;
    for I := 0 to High(Names) do
    begin
      if Part.Match in [kTag, kUniversalTag] then EXPECT_EQ(Names[I], Part.TagQName.LocalName.Text)
      else EXPECT_EQ(Names[I], Part.Value.Text);
      EXPECT_TRUE(Part.Relation = Relations[I], UTF8Encode(Text));
      Part := Part.NextSimpleSelector;
    end;
    EXPECT_TRUE(Part = nil);
  end;

begin
  Expect('*::placeholder', ['placeholder', ''], [kUAShadow, kSubSelector]);
  Expect('div::slotted(*)', ['slotted', 'div'], [kShadowSlot, kSubSelector]);
  Expect('::slotted(*)::placeholder', ['placeholder', 'slotted', ''], [kUAShadow, kShadowSlot, kSubSelector]);
  Expect('span::part(my-part)', ['part', 'span'], [kShadowPart, kSubSelector]);
  Expect('video::-webkit-media-controls', ['-webkit-media-controls', 'video'], [kUAShadow, kSubSelector]);
end;

{ the part that the parser added by itself, or nil }
function ImplicitPart(const Text: UnicodeString; NestingType: TCSSNestingType): PCSSSelector;
begin
  Result := LastPart(Parse(Text, kHTMLStandardMode, NestingType));
  if (Result <> nil) and ((Result.Match <> kPseudoClass) or not Result.IsImplicit) then Result := nil;
end;

{ kPseudoUnknown if nothing was added }
function ImplicitPseudo(const Text: UnicodeString; NestingType: TCSSNestingType): TPseudoType;
var Part: PCSSSelector;
begin
  Part := ImplicitPart(Text, NestingType);
  if Part = nil then Result := kPseudoUnknown else Result := Part.PseudoType;
end;

{ & or :scope is added at the left, unless it is there already }
procedure NestingTypeImpliedDescendant;
begin
  EXPECT_TRUE(ImplicitPseudo('.foo', TCSSNestingType.kNesting) = kPseudoParent);
  EXPECT_TRUE(ImplicitPseudo('.foo:is(.bar)', TCSSNestingType.kNesting) = kPseudoParent);
  EXPECT_TRUE(ImplicitPseudo('> .foo', TCSSNestingType.kNesting) = kPseudoParent);
  EXPECT_TRUE(ImplicitPseudo('.foo > &', TCSSNestingType.kNesting) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, &)', TCSSNestingType.kNesting) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('& .foo', TCSSNestingType.kNesting) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo', TCSSNestingType.kScope) = kPseudoScope);
  EXPECT_TRUE(ImplicitPseudo('.foo:is(.bar)', TCSSNestingType.kScope) = kPseudoScope);
  EXPECT_TRUE(ImplicitPseudo('> .foo', TCSSNestingType.kScope) = kPseudoScope);
  EXPECT_TRUE(ImplicitPseudo('.foo > :scope', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, :scope)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo(':scope .foo', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > &', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, &)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, !&)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, :scope)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, :SCOPE)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, !:scope)', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('& .foo', TCSSNestingType.kScope) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo:is(.bar)', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('> .foo', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > &', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, &)', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('& .foo', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :scope', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo('.foo > :is(.b, :scope)', TCSSNestingType.kNone) = kPseudoUnknown);
  EXPECT_TRUE(ImplicitPseudo(':scope .foo', TCSSNestingType.kNone) = kPseudoUnknown);
end;

{ what was added counts like what is written }
procedure ImplicitSelectorIsScopeContaining;
begin
  EXPECT_TRUE(ImplicitPart('> .a', TCSSNestingType.kNesting).IsScopeContaining);
  EXPECT_TRUE(ImplicitPart('.a', TCSSNestingType.kNesting).IsScopeContaining);
  EXPECT_TRUE(ImplicitPart('> .a', TCSSNestingType.kScope).IsScopeContaining);
  EXPECT_TRUE(ImplicitPart('.a', TCSSNestingType.kScope).IsScopeContaining);
end;

{ with all that is in the arguments }
procedure Flatten(Part: PCSSSelector; var Parts: TVector<TCSSSelector>);
var Inner: PCSSSelector;
begin
  while Part <> nil do
  begin
    Parts.PushBack(Part^);
    if Part.SelectorList <> nil then
    begin
      Inner := Part.SelectorList.First;
      while Inner <> nil do
      begin
        Flatten(Inner, Parts);
        Inner := TCSSSelectorList.Next(Inner);
      end;
    end;
    Part := Part.NextSimpleSelector;
  end;
end;

{ In the second line of each case an ^ is under the parts that have the mark.
  The same selector with a :where() before each of them says which those are. }
procedure IsScopeContaining;
var
  I, J: LongInt;
  Text, Arrows, Marked: UnicodeString;
  Actual, Wanted: TVector<TCSSSelector>;
  AtArrow: Boolean;
begin
  for I := 0 to High(kScopeContaining) div 2 do
  begin
    Text := kScopeContaining[I * 2];
    Arrows := kScopeContaining[I * 2 + 1];
    EXPECT_EQ(Length(Text), Length(Arrows));
    Marked := '';
    for J := 1 to Length(Text) do
    begin
      if Arrows[J] = '^' then Marked := Marked + ':where()';
      Marked := Marked + Text[J];
    end;
    Actual.Clear;
    Wanted.Clear;
    Flatten(Parse(Text).First, Actual);
    Flatten(Parse(Marked).First, Wanted);
    for J := 0 to Actual.Size - 1 do
    begin
      AtArrow := (Wanted[0].PseudoType = kPseudoWhere) and not Wanted[0].SelectorList.IsValid;
      if AtArrow then Wanted.EraseAt(0);
      EXPECT_EQ(AtArrow, Actual[J].IsScopeContaining, UTF8Encode(Text));
      Wanted.EraseAt(0);
    end;
    EXPECT_TRUE(Wanted.IsEmpty);
  end;
end;

{ not turned on in this version }
procedure ToolFormSubmitActive_Disabled;
begin
  EXPECT_FALSE(Parse(':tool-form-active').IsValid);
  EXPECT_FALSE(Parse(':tool-submit-active').IsValid);
end;

{ is told where each selector begins and ends }
type
  TObserver = class
    procedure Selector(Start, Finish: LongInt);
  end;

procedure TObserver.Selector(Start, Finish: LongInt);
var A, B: UnicodeString;
begin
  Str(Start, A);
  Str(Finish, B);
  Observed := Observed + A + '-' + B + #32;
end;

{ for the inspector, which shows where they are }
procedure ObservedSelectors;
var
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
  Observer: TObserver;
begin
  Options.Context := TCSSParserContext.Create(kHTMLStandardMode);
  Observer := TObserver.Create;
  Observed := '';
  Stream.Init('.a , b > c{ }');
  { it returns how many parts there are, and stops at the bracket }
  EXPECT_EQ(4, Length(ConsumeSelector(Stream, Options, Observer.Selector)) + 1);
  EXPECT_EQ('0-3 5-10 ', Observed);
  EXPECT_TRUE(Stream.Peek.GetType = kLeftBraceToken);
  Observed := '';
  Stream.Init('.a, %, b { }');
  { one of them is wrong, so there is nothing }
  EXPECT_EQ(0, Length(ConsumeSelector(Stream, Options, Observer.Selector)));
  EXPECT_TRUE(Stream.Peek.GetType = kCommaToken);
  Observer.Free;
end;

{ the name of one part, as a script gives it }
procedure PseudoElement;
var Argument: TAtomicString;
begin
  EXPECT_TRUE(ParsePseudoElement('::before', Argument) = kPseudoIdBefore);
  { this one may be written with one colon, as in old pages }
  EXPECT_TRUE(ParsePseudoElement(':AFTER', Argument) = kPseudoIdAfter);
  EXPECT_TRUE(ParsePseudoElement('::marker', Argument) = kPseudoIdMarker);
  EXPECT_TRUE(ParsePseudoElement(':marker', Argument) = kPseudoIdInvalid);
  { without a colon it is the element itself }
  EXPECT_TRUE(ParsePseudoElement('marker', Argument) = kPseudoIdNone);
  EXPECT_TRUE(ParsePseudoElement('::nothing', Argument) = kPseudoIdInvalid);
  { unknown, but allowed, as pages use it }
  EXPECT_TRUE(ParsePseudoElement('::-webkit-nothing', Argument) = kPseudoIdNone);
  EXPECT_TRUE(ParsePseudoElement('::highlight(a)', Argument) = kPseudoIdHighlight);
  EXPECT_EQ('a', Argument.Text);
  EXPECT_TRUE(ParsePseudoElement('::view-transition-group(b)', Argument) = kPseudoIdViewTransitionGroup);
  EXPECT_EQ('b', Argument.Text);
  EXPECT_TRUE(ParsePseudoElement('::view-transition-group(*)', Argument) = kPseudoIdInvalid);
end;

procedure RegisterTests;
begin
  TEST('CSSSelectorParserTest', 'ValidANPlusB', ValidANPlusB);
  TEST('CSSSelectorParserTest', 'InvalidANPlusB', InvalidANPlusB);
  TEST('CSSSelectorParserTest', 'PseudoElementsInCompoundLists', PseudoElementsInCompoundLists);
  TEST('CSSSelectorParserTest', 'ValidSimpleAfterPseudoElementInCompound', ValidSimpleAfterPseudoElementInCompound);
  TEST('CSSSelectorParserTest', 'InvalidSimpleAfterPseudoElementInCompound', InvalidSimpleAfterPseudoElementInCompound);
  TEST('CSSSelectorParserTest', 'WorkaroundForInvalidCustomPseudoInUAStyle', WorkaroundForInvalidCustomPseudoInUAStyle);
  TEST('CSSSelectorParserTest', 'InvalidPseudoElementInNonRightmostCompound',
    InvalidPseudoElementInNonRightmostCompound);
  TEST('CSSSelectorParserTest', 'UnresolvedNamespacePrefix', UnresolvedNamespacePrefix);
  TEST('CSSSelectorParserTest', 'UnexpectedPipe', UnexpectedPipe);
  TEST('CSSSelectorParserTest', 'AttributeSelectorUniversalInvalid', AttributeSelectorUniversalInvalid);
  TEST('CSSSelectorParserTest', 'ShadowPartPseudoElementValid', ShadowPartPseudoElementValid);
  TEST('CSSSelectorParserTest', 'ShadowPartAndBeforeAfterPseudoElementValid',
    ShadowPartAndBeforeAfterPseudoElementValid);
  TEST('CSSSelectorParserTest', 'InvalidPseudoIsArguments', InvalidPseudoIsArguments);
  TEST('CSSSelectorParserTest', 'NestedSelectorValidity', NestedSelectorValidity);
  TEST('CSSSelectorParserTest', 'IsWhereForgiving', IsWhereForgiving);
  TEST('CSSSelectorParserTest', 'InvalidPseudoHasArguments', InvalidPseudoHasArguments);
  TEST('CSSSelectorParserTest', 'NestedHasSelectorValidity', NestedHasSelectorValidity);
  TEST('CSSSelectorParserTest', 'SerializedUniversal', SerializedUniversal);
  TEST('CSSSelectorParserTest', 'InternalPseudo', InternalPseudo);
  TEST('CSSSelectorParserTest', 'LangEmpty', LangEmpty);
  TEST('CSSSelectorParserTest', 'LangLanguageRangeIdent', LangLanguageRangeIdent);
  TEST('CSSSelectorParserTest', 'LangEscapedWildcardsLanguageRangeIdent', LangEscapedWildcardsLanguageRangeIdent);
  TEST('CSSSelectorParserTest', 'LangMalformedLanguageRangeIdent', LangMalformedLanguageRangeIdent);
  TEST('CSSSelectorParserTest', 'LangInvalidCharsLanguageRangeIdent', LangInvalidCharsLanguageRangeIdent);
  TEST('CSSSelectorParserTest', 'LangNotIdent', LangNotIdent);
  TEST('CSSSelectorParserTest', 'LangInvalidListValues', LangInvalidListValues);
  TEST('CSSSelectorParserTest', 'LangExtendedLangRangesParsing', LangExtendedLangRangesParsing);
  TEST('CSSSelectorParserTest', 'TransitionPseudoStyles', TransitionPseudoStyles);
  TEST('CSSSelectorParserTest', 'ScrollControlPseudos', ScrollControlPseudos);
  TEST('CSSSelectorParserTest', 'ColumnPseudo', ColumnPseudo);
  TEST('CSSSelectorParserTest', 'PseudoChild_InPseudoList_FeatureDisabled', PseudoChild_InPseudoList_FeatureDisabled);
  TEST('CSSSelectorParserTest', 'ASCIILowerHTMLStrict', ASCIILowerHTMLStrict);
  TEST('CSSSelectorParserTest', 'ASCIILowerHTMLQuirks', ASCIILowerHTMLQuirks);
  TEST('CSSSelectorParserTest', 'ImplicitShadowCrossingCombinators', ImplicitShadowCrossingCombinators);
  TEST('CSSSelectorParserTest', 'ImplicitSelectorIsScopeContaining', ImplicitSelectorIsScopeContaining);
  TEST('CSSSelectorParserTest', 'IsScopeContaining', IsScopeContaining);
  TEST('CSSSelectorParserTest', 'ToolFormSubmitActive_Disabled', ToolFormSubmitActive_Disabled);
  TEST('CSSSelectorParserTest', 'ObservedSelectors', ObservedSelectors);
  TEST('CSSSelectorParserTest', 'PseudoElement', PseudoElement);
  TEST('CSSSelectorParserTest', 'NestingTypeImpliedDescendant', NestingTypeImpliedDescendant);
end;

end.
