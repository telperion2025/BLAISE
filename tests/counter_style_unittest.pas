{ counter_style_unittest - tests of blink.counter_style. After Chromium 150's
  third_party/blink/renderer/core/css/counter_style_test.cc and
  counter_style_map_test.cc. Copyright 2020 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: GenerateTextAlternativeSpeakAsDisabled and SpeakAs*, for speak-as is
  not there; ExtendsParentScopeStyle and UpdateReferencesInChildScope, which are
  about shadow trees. }
unit counter_style_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses base.strings.string_view, blaise.testing, url.gurl, blink.heap, blink.atomic_string, blink.dom,
  blink.html_document_parser,
  blink.media_values, blink.counter_style, blink.style_engine;

var
  Engine: TPersistent<TStyleEngine>;

{ a page with this style sheet }
procedure Load(const Css: UnicodeString);
begin
  Engine.Obj := TStyleEngine.Create(ParseHTMLDocument('<!DOCTYPE html><style>' + Css + '</style>'),
    TGURL.Create(SV('about:blank')), TMediaValuesData.Create(800, 600));
  Engine.Obj.UpdateActiveStyle;
end;

function Style(const Name: UnicodeString): TCounterStyle;
begin
  Result := Engine.Obj.CounterStyles.Find(TAtomicString.Create(Name));
end;

{ every number in the range must be written the same by both }
procedure ExpectTheSame(const Name, Other: UnicodeString; First, Last: LongInt);
var
  A, B: TCounterStyle;
  I: LongInt;
begin
  A := Style(Name);
  B := Style(Other);
  for I := First to Last do
    if A.GenerateRepresentation(I) <> B.GenerateRepresentation(I) then
      EXPECT_EQ(A.GenerateRepresentation(I), B.GenerateRepresentation(I));
  { but they must be two styles, or nothing was compared }
  EXPECT_FALSE(A = B);
end;

{ a digit for each place, as people write numbers }
procedure CounterStyleTest_NumericAlgorithm;
begin
  Load('');
  EXPECT_EQ('-123', Style('decimal').GenerateRepresentation(-123));
  EXPECT_EQ('0', Style('decimal').GenerateRepresentation(0));
  EXPECT_EQ('456', Style('decimal').GenerateRepresentation(456));
end;

{ values that are added up, as in Roman numbers }
procedure CounterStyleTest_AdditiveAlgorithm;
begin
  Load('');
  EXPECT_EQ('I', Style('upper-roman').GenerateRepresentation(1));
  EXPECT_EQ('CDXLIV', Style('upper-roman').GenerateRepresentation(444));
  EXPECT_EQ('MMMCMXCIX', Style('upper-roman').GenerateRepresentation(3999));
  { there is no Roman 0, so the usual digits are taken }
  EXPECT_EQ('0', Style('upper-roman').GenerateRepresentation(0));
end;

{ a style that takes over the way of another one }
procedure CounterStyleTest_ExtendsAdditive;
begin
  Load('@counter-style foo { system: extends upper-roman; }');
  EXPECT_EQ('I', Style('foo').GenerateRepresentation(1));
  EXPECT_EQ('CDXLIV', Style('foo').GenerateRepresentation(444));
  EXPECT_EQ('MMMCMXCIX', Style('foo').GenerateRepresentation(3999));
  EXPECT_EQ('0', Style('foo').GenerateRepresentation(0));
end;

{ what would get too long is written with the usual digits }
procedure CounterStyleTest_AdditiveLengthLimit;
begin
  Load('@counter-style foo { system: additive; additive-symbols: 1 I; }');
  EXPECT_EQ('I', Style('foo').GenerateRepresentation(1));
  EXPECT_EQ('II', Style('foo').GenerateRepresentation(2));
  EXPECT_EQ('III', Style('foo').GenerateRepresentation(3));
  EXPECT_EQ('1000000', Style('foo').GenerateRepresentation(1000000));
end;

{ 0 can be written if there is a sign for it }
procedure CounterStyleTest_AdditiveWithZero;
begin
  Load('@counter-style foo { system: additive; additive-symbols: 1 I, 0 O; }');
  EXPECT_EQ('O', Style('foo').GenerateRepresentation(0));
  EXPECT_EQ('I', Style('foo').GenerateRepresentation(1));
  EXPECT_EQ('II', Style('foo').GenerateRepresentation(2));
  EXPECT_EQ('III', Style('foo').GenerateRepresentation(3));
end;

{ letters like digits, but without a zero: after z comes aa }
procedure CounterStyleTest_AlphabeticAlgorithm;
begin
  Load('');
  EXPECT_EQ('a', Style('lower-alpha').GenerateRepresentation(1));
  EXPECT_EQ('ab', Style('lower-alpha').GenerateRepresentation(28));
  EXPECT_EQ('cab', Style('lower-alpha').GenerateRepresentation(26 + 26 * 26 * 3 + 2));
end;

{ the signs again and again, also for numbers below 1 }
procedure CounterStyleTest_CyclicAlgorithm;
begin
  Load('@counter-style foo { system: cyclic; symbols: A B C; }');
  EXPECT_EQ('B', Style('foo').GenerateRepresentation(-100));
  EXPECT_EQ('B', Style('foo').GenerateRepresentation(-1));
  EXPECT_EQ('C', Style('foo').GenerateRepresentation(0));
  EXPECT_EQ('A', Style('foo').GenerateRepresentation(1));
  EXPECT_EQ('B', Style('foo').GenerateRepresentation(2));
  EXPECT_EQ('C', Style('foo').GenerateRepresentation(3));
  EXPECT_EQ('A', Style('foo').GenerateRepresentation(4));
  EXPECT_EQ('A', Style('foo').GenerateRepresentation(100));
end;

{ as many signs as there are, and then another style }
procedure CounterStyleTest_FixedAlgorithm;
begin
  Load('');
  EXPECT_EQ(#$5B50, Style('cjk-earthly-branch').GenerateRepresentation(1));
  EXPECT_EQ(#$4EA5, Style('cjk-earthly-branch').GenerateRepresentation(12));
  EXPECT_EQ('-1', Style('cjk-earthly-branch').GenerateRepresentation(-1));
  EXPECT_EQ(#$3007, Style('cjk-earthly-branch').GenerateRepresentation(0));
end;

{ the sign is doubled, then tripled, and so on }
procedure CounterStyleTest_SymbolicAlgorithm;
begin
  Load('@counter-style upper-alpha-legal { system: symbolic; symbols: A B C D E F G H I J K L M N O P Q R S ' +
    'T U V W X Y Z; }');
  EXPECT_EQ('A', Style('upper-alpha-legal').GenerateRepresentation(1));
  EXPECT_EQ('BB', Style('upper-alpha-legal').GenerateRepresentation(28));
  EXPECT_EQ('CCC', Style('upper-alpha-legal').GenerateRepresentation(55));
  EXPECT_EQ('1000000', Style('upper-alpha-legal').GenerateRepresentation(1000000));
end;

{ each style falls back on the next in a circle, which must end somewhere }
procedure CounterStyleTest_CyclicFallback;
begin
  Load('@counter-style foo { system: fixed; symbols: A B; fallback: bar; } @counter-style bar { system: fixe' +
    'd; symbols: C D E F; fallback: baz; } @counter-style baz { system: additive; additive-symbols: 5 V; ' +
    'fallback: foo; }');
  EXPECT_EQ('E', Style('foo').GenerateRepresentation(3));
  EXPECT_EQ('V', Style('bar').GenerateRepresentation(5));
  EXPECT_EQ('A', Style('baz').GenerateRepresentation(1));
  EXPECT_EQ('F', Style('baz').GenerateRepresentation(4));
  { none of the three can write 6 }
  EXPECT_EQ('6', Style('foo').GenerateRepresentation(6));
end;

{ brackets instead of a minus sign, also for a style that is made from this
  one }
procedure CounterStyleTest_CustomNegative;
begin
  Load('@counter-style financial-decimal { system: extends decimal; negative: ''('' '')''; } @counter-style ' +
    'extended { system: extends financial-decimal; }');
  EXPECT_EQ('(999)', Style('financial-decimal').GenerateRepresentation(-999));
  EXPECT_EQ('(1)', Style('financial-decimal').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('financial-decimal').GenerateRepresentation(0));
  EXPECT_EQ('1', Style('financial-decimal').GenerateRepresentation(1));
  EXPECT_EQ('99', Style('financial-decimal').GenerateRepresentation(99));
  EXPECT_EQ('(999)', Style('extended').GenerateRepresentation(-999));
  EXPECT_EQ('(1)', Style('extended').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('extended').GenerateRepresentation(0));
  EXPECT_EQ('1', Style('extended').GenerateRepresentation(1));
  EXPECT_EQ('99', Style('extended').GenerateRepresentation(99));
end;

{ filled up with zeros; the brackets count as part of the length }
procedure CounterStyleTest_CustomPad;
begin
  Load('@counter-style financial-decimal-pad { system: extends decimal; negative: ''('' '')''; pad: 4 ''0'';' +
    ' } @counter-style extended { system: extends financial-decimal-pad; }');
  EXPECT_EQ('(99)', Style('financial-decimal-pad').GenerateRepresentation(-99));
  EXPECT_EQ('(01)', Style('financial-decimal-pad').GenerateRepresentation(-1));
  EXPECT_EQ('0000', Style('financial-decimal-pad').GenerateRepresentation(0));
  EXPECT_EQ('0001', Style('financial-decimal-pad').GenerateRepresentation(1));
  EXPECT_EQ('0099', Style('financial-decimal-pad').GenerateRepresentation(99));
  EXPECT_EQ('(99)', Style('extended').GenerateRepresentation(-99));
  EXPECT_EQ('(01)', Style('extended').GenerateRepresentation(-1));
  EXPECT_EQ('0000', Style('extended').GenerateRepresentation(0));
  EXPECT_EQ('0001', Style('extended').GenerateRepresentation(1));
  EXPECT_EQ('0099', Style('extended').GenerateRepresentation(99));
end;

{ so many zeros would be too long }
procedure CounterStyleTest_PadLengthLimit;
begin
  Load('@counter-style foo { system: extends decimal; pad: 1000 ''0''; }');
  EXPECT_EQ('0', Style('foo').GenerateRepresentation(0));
end;

{ a wider range does not help if the way itself cannot write the number }
procedure CounterStyleTest_SymbolicWithExtendedRange;
begin
  Load('@counter-style base { system: symbolic; symbols: A B; } @counter-style custom { system: extends base' +
    '; range: infinite -2, 0 infinite; } @counter-style extended { system: extends custom; }');
  EXPECT_EQ('-AA', Style('custom').GenerateRepresentation(-3));
  EXPECT_EQ('-B', Style('custom').GenerateRepresentation(-2));
  EXPECT_EQ('-1', Style('custom').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('custom').GenerateRepresentation(0));
  EXPECT_EQ('A', Style('custom').GenerateRepresentation(1));
  EXPECT_EQ('-AA', Style('extended').GenerateRepresentation(-3));
  EXPECT_EQ('-B', Style('extended').GenerateRepresentation(-2));
  EXPECT_EQ('-1', Style('extended').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('extended').GenerateRepresentation(0));
  EXPECT_EQ('A', Style('extended').GenerateRepresentation(1));
end;

{ the same for values that are added up }
procedure CounterStyleTest_AdditiveWithExtendedRange;
begin
  Load('@counter-style base { system: additive; additive-symbols: 2 B, 1 A; } @counter-style custom { system' +
    ': extends base; range: infinite -2, 0 infinite; } @counter-style extended { system: extends custom; ' +
    '}');
  EXPECT_EQ('-BA', Style('custom').GenerateRepresentation(-3));
  EXPECT_EQ('-B', Style('custom').GenerateRepresentation(-2));
  EXPECT_EQ('-1', Style('custom').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('custom').GenerateRepresentation(0));
  EXPECT_EQ('A', Style('custom').GenerateRepresentation(1));
  EXPECT_EQ('-BA', Style('extended').GenerateRepresentation(-3));
  EXPECT_EQ('-B', Style('extended').GenerateRepresentation(-2));
  EXPECT_EQ('-1', Style('extended').GenerateRepresentation(-1));
  EXPECT_EQ('0', Style('extended').GenerateRepresentation(0));
  EXPECT_EQ('A', Style('extended').GenerateRepresentation(1));
end;

{ the first sign need not be for 1 }
procedure CounterStyleTest_CustomFirstSymbolValue;
begin
  Load('@counter-style base { system: fixed 2; symbols: A B C; } @counter-style extended { system: extends b' +
    'ase; }');
  EXPECT_EQ('1', Style('base').GenerateRepresentation(1));
  EXPECT_EQ('A', Style('base').GenerateRepresentation(2));
  EXPECT_EQ('B', Style('base').GenerateRepresentation(3));
  EXPECT_EQ('C', Style('base').GenerateRepresentation(4));
  EXPECT_EQ('5', Style('base').GenerateRepresentation(5));
  EXPECT_EQ('1', Style('extended').GenerateRepresentation(1));
  EXPECT_EQ('A', Style('extended').GenerateRepresentation(2));
  EXPECT_EQ('B', Style('extended').GenerateRepresentation(3));
  EXPECT_EQ('C', Style('extended').GenerateRepresentation(4));
  EXPECT_EQ('5', Style('extended').GenerateRepresentation(5));
end;

{ the largest and the smallest number there is, in each of the ways }
procedure CounterStyleTest_ExtremeValuesCyclic;
begin
  Load('@counter-style cyclic {system: cyclic; symbols: A B C;}');
  EXPECT_EQ('A', Style('cyclic').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('A', Style('cyclic').GenerateRepresentation(High(LongInt)));
end;

procedure CounterStyleTest_ExtremeValuesNumeric;
begin
  Load('@counter-style numeric {system: numeric; symbols: ''0'' ''1'' ''2'' ''3'' ''4'' ''5'' ''6'' ''7'' ''' +
    '8'' ''9'' A B C D E F}');
  EXPECT_EQ('-80000000', Style('numeric').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('7FFFFFFF', Style('numeric').GenerateRepresentation(High(LongInt)));
end;

procedure CounterStyleTest_ExtremeValuesAlphabetic;
begin
  Load('@counter-style alphabetic {system: alphabetic; symbols: A B C; range: infinite infinite;}');
  EXPECT_EQ('-ABAABABBBAACCCACACCB', Style('alphabetic').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('ABAABABBBAACCCACACCA', Style('alphabetic').GenerateRepresentation(High(LongInt)));
end;

procedure CounterStyleTest_ExtremeValuesAdditive;
begin
  Load('@counter-style additive {system: additive; range: infinite infinite;additive-symbols: 2000000000 ''2' +
    'B'', 100000000 ''1CM'', 40000000 ''4DM'', 7000000 ''7M'', 400000 ''4CK'', 80000 ''8DK'', 3000 ''3K''' +
    ', 600 ''6C'', 40 ''4D'', 8 ''8I'', 7 ''7I'';}');
  EXPECT_EQ('-2B1CM4DM7M4CK8DK3K6C4D8I', Style('additive').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('2B1CM4DM7M4CK8DK3K6C4D7I', Style('additive').GenerateRepresentation(High(LongInt)));
end;

{ this would be much too long }
procedure CounterStyleTest_ExtremeValuesSymbolic;
begin
  Load('@counter-style symbolic {system: symbolic; symbols: A B C; range: infinite infinite;}');
  EXPECT_EQ('-2147483648', Style('symbolic').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('2147483647', Style('symbolic').GenerateRepresentation(High(LongInt)));
end;

procedure CounterStyleTest_ExtremeValuesFixed;
begin
  Load('@counter-style fixed {system: fixed 2147483646; symbols: A B C D;}');
  EXPECT_EQ('-2147483648', Style('fixed').GenerateRepresentation(Low(LongInt)));
  EXPECT_EQ('B', Style('fixed').GenerateRepresentation(High(LongInt)));
end;

{ what comes before and after the number, as in a list }
procedure CounterStyleTest_PrefixAndSuffix;
begin
  Load('@counter-style base {system: symbolic; symbols: A; prefix: X; suffix: Y;} @counter-style extended {s' +
    'ystem: extends base}');
  EXPECT_EQ('XAAAY', Style('base').GenerateRepresentationWithPrefixAndSuffix(3));
  EXPECT_EQ('XAAAY', Style('extended').GenerateRepresentationWithPrefixAndSuffix(3));
end;

{ the style as the specification writes it, against the quicker one that is
  built in }
procedure CounterStyleTest_Hebrew;
begin
  Load('@counter-style hebrew-as-specced { system: additive; range: 1 10999; additive-symbols: 10000 \5D9\5F' +
    '3, 9000 \5D8\5F3, 8000 \5D7\5F3, 7000 \5D6\5F3, 6000 \5D5\5F3, 5000 \5D4\5F3, 4000 \5D3\5F3, 3000 \5' +
    'D2\5F3, 2000 \5D1\5F3, 1000 \5D0\5F3, 400 \5EA, 300 \5E9, 200 \5E8, 100 \5E7, 90 \5E6, 80 \5E4, 70 \' +
    '5E2, 60 \5E1, 50 \5E0, 40 \5DE, 30 \5DC, 20 \5DB, 19 \5D9\5D8, 18 \5D9\5D7, 17 \5D9\5D6, 16 \5D8\5D6' +
    ', 15 \5D8\5D5, 10 \5D9, 9 \5D8, 8 \5D7, 7 \5D6, 6 \5D5, 5 \5D4, 4 \5D3, 3 \5D2, 2 \5D1, 1 \5D0; }');
  ExpectTheSame('hebrew-as-specced', 'hebrew', 1, 10999);
end;

procedure CounterStyleTest_LowerArmenian;
begin
  Load('@counter-style lower-armenian-as-specced { system: additive; range: 1 9999; additive-symbols: 9000 "' +
    '\584", 8000 "\583", 7000 "\582", 6000 "\581", 5000 "\580", 4000 "\57F", 3000 "\57E", 2000 "\57D", 10' +
    '00 "\57C", 900 "\57B", 800 "\57A", 700 "\579", 600 "\578", 500 "\577", 400 "\576", 300 "\575", 200 "' +
    '\574", 100 "\573", 90 "\572", 80 "\571", 70 "\570", 60 "\56F", 50 "\56E", 40 "\56D", 30 "\56C", 20 "' +
    '\56B", 10 "\56A", 9 "\569", 8 "\568", 7 "\567", 6 "\566", 5 "\565", 4 "\564", 3 "\563", 2 "\562", 1 ' +
    '"\561"; }');
  ExpectTheSame('lower-armenian-as-specced', 'lower-armenian', 1, 9999);
end;

procedure CounterStyleTest_UpperArmenian;
begin
  Load('@counter-style upper-armenian-as-specced { system: additive; range: 1 9999; additive-symbols: 9000 \' +
    '554, 8000 \553, 7000 \552, 6000 \551, 5000 \550, 4000 \54F, 3000 \54E, 2000 \54D, 1000 \54C, 900 \54' +
    'B, 800 \54A, 700 \549, 600 \548, 500 \547, 400 \546, 300 \545, 200 \544, 100 \543, 90 \542, 80 \541,' +
    ' 70 \540, 60 \53F, 50 \53E, 40 \53D, 30 \53C, 20 \53B, 10 \53A, 9 \539, 8 \538, 7 \537, 6 \536, 5 \5' +
    '35, 4 \534, 3 \533, 2 \532, 1 \531; }');
  ExpectTheSame('upper-armenian-as-specced', 'upper-armenian', 1, 9999);
end;

{ the range now has 0, but there is no sign for it }
procedure CounterStyleTest_ExtendArmenianRangeToIncludeZero;
begin
  Load('@counter-style extends-lower-armenian { system: extends lower-armenian; range: 0 infinity; } @counte' +
    'r-style extends-upper-armenian { system: extends upper-armenian; range: 0 infinity; }');
  EXPECT_EQ('0', Style('extends-lower-armenian').GenerateRepresentation(0));
  EXPECT_EQ('0', Style('extends-upper-armenian').GenerateRepresentation(0));
end;

{ the same if the range follows from the way }
procedure CounterStyleTest_ExtendArmenianRangeToAuto;
begin
  Load('@counter-style extends-lower-armenian { system: extends lower-armenian; range: auto; } @counter-styl' +
    'e extends-upper-armenian { system: extends upper-armenian; range: 0 auto; }');
  EXPECT_EQ('0', Style('extends-lower-armenian').GenerateRepresentation(0));
  EXPECT_EQ('0', Style('extends-upper-armenian').GenerateRepresentation(0));
end;

{ thousands, hundreds and tens each with their own sign }
procedure CounterStyleTest_KoreanHangulFormal;
begin
  Load('@counter-style korean-hangul-formal-as-specced { system: additive; range: -9999 9999; additive-symbo' +
    'ls: 9000 \AD6C\CC9C, 8000 \D314\CC9C, 7000 \CE60\CC9C, 6000 \C721\CC9C, 5000 \C624\CC9C, 4000 \C0AC\' +
    'CC9C, 3000 \C0BC\CC9C, 2000 \C774\CC9C, 1000 \C77C\CC9C, 900 \AD6C\BC31, 800 \D314\BC31, 700 \CE60\B' +
    'C31, 600 \C721\BC31, 500 \C624\BC31, 400 \C0AC\BC31, 300 \C0BC\BC31, 200 \C774\BC31, 100 \C77C\BC31,' +
    ' 90 \AD6C\C2ED, 80 \D314\C2ED, 70 \CE60\C2ED, 60 \C721\C2ED, 50 \C624\C2ED, 40 \C0AC\C2ED, 30 \C0BC\' +
    'C2ED, 20 \C774\C2ED, 10 \C77C\C2ED, 9 \AD6C, 8 \D314, 7 \CE60, 6 \C721, 5 \C624, 4 \C0AC, 3 \C0BC, 2' +
    ' \C774, 1 \C77C, 0 \C601; negative: "\B9C8\C774\B108\C2A4 "; }');
  ExpectTheSame('korean-hangul-formal-as-specced', 'korean-hangul-formal', -9999, 9999);
end;

procedure CounterStyleTest_KoreanHanjaFormal;
begin
  Load('@counter-style korean-hanja-formal-as-specced { system: additive; range: -9999 9999; additive-symbol' +
    's: 9000 \4E5D\4EDF, 8000 \516B\4EDF, 7000 \4E03\4EDF, 6000 \516D\4EDF, 5000 \4E94\4EDF, 4000 \56DB\4' +
    'EDF, 3000 \53C3\4EDF, 2000 \8CB3\4EDF, 1000 \58F9\4EDF, 900 \4E5D\767E, 800 \516B\767E, 700 \4E03\76' +
    '7E, 600 \516D\767E, 500 \4E94\767E, 400 \56DB\767E, 300 \53C3\767E, 200 \8CB3\767E, 100 \58F9\767E, ' +
    '90 \4E5D\62FE, 80 \516B\62FE, 70 \4E03\62FE, 60 \516D\62FE, 50 \4E94\62FE, 40 \56DB\62FE, 30 \53C3\6' +
    '2FE, 20 \8CB3\62FE, 10 \58F9\62FE, 9 \4E5D, 8 \516B, 7 \4E03, 6 \516D, 5 \4E94, 4 \56DB, 3 \53C3, 2 ' +
    '\8CB3, 1 \58F9, 0 \96F6; negative: "\B9C8\C774\B108\C2A4 "; }');
  ExpectTheSame('korean-hanja-formal-as-specced', 'korean-hanja-formal', -9999, 9999);
end;

procedure CounterStyleTest_KoreanHanjaInformal;
begin
  Load('@counter-style korean-hanja-informal-as-specced { system: additive; range: -9999 9999; additive-symb' +
    'ols: 9000 \4E5D\5343, 8000 \516B\5343, 7000 \4E03\5343, 6000 \516D\5343, 5000 \4E94\5343, 4000 \56DB' +
    '\5343, 3000 \4E09\5343, 2000 \4E8C\5343, 1000 \5343, 900 \4E5D\767E, 800 \516B\767E, 700 \4E03\767E,' +
    ' 600 \516D\767E, 500 \4E94\767E, 400 \56DB\767E, 300 \4E09\767E, 200 \4E8C\767E, 100 \767E, 90 \4E5D' +
    '\5341, 80 \516B\5341, 70 \4E03\5341, 60 \516D\5341, 50 \4E94\5341, 40 \56DB\5341, 30 \4E09\5341, 20 ' +
    '\4E8C\5341, 10 \5341, 9 \4E5D, 8 \516B, 7 \4E03, 6 \516D, 5 \4E94, 4 \56DB, 3 \4E09, 2 \4E8C, 1 \4E0' +
    '0, 0 \96F6; negative: "\B9C8\C774\B108\C2A4 "; }');
  ExpectTheSame('korean-hanja-informal-as-specced', 'korean-hanja-informal', -9999, 9999);
end;

{ pairs of digits with signs between them, which no other way can do }
procedure CounterStyleTest_EthiopicNumeric;
begin
  Load('');
  EXPECT_EQ(#$1369, Style('ethiopic-numeric').GenerateRepresentation(1));
  EXPECT_EQ(#$136A, Style('ethiopic-numeric').GenerateRepresentation(2));
  EXPECT_EQ(#$136B, Style('ethiopic-numeric').GenerateRepresentation(3));
  EXPECT_EQ(#$136C, Style('ethiopic-numeric').GenerateRepresentation(4));
  EXPECT_EQ(#$136D, Style('ethiopic-numeric').GenerateRepresentation(5));
  EXPECT_EQ(#$136E, Style('ethiopic-numeric').GenerateRepresentation(6));
  EXPECT_EQ(#$136F, Style('ethiopic-numeric').GenerateRepresentation(7));
  EXPECT_EQ(#$1370, Style('ethiopic-numeric').GenerateRepresentation(8));
  EXPECT_EQ(#$1371, Style('ethiopic-numeric').GenerateRepresentation(9));
  EXPECT_EQ(#$1372, Style('ethiopic-numeric').GenerateRepresentation(10));
  EXPECT_EQ(#$1372#$1369, Style('ethiopic-numeric').GenerateRepresentation(11));
  EXPECT_EQ(#$1372#$136A, Style('ethiopic-numeric').GenerateRepresentation(12));
  EXPECT_EQ(#$1375#$136B, Style('ethiopic-numeric').GenerateRepresentation(43));
  EXPECT_EQ(#$1378#$136F, Style('ethiopic-numeric').GenerateRepresentation(77));
  EXPECT_EQ(#$1379, Style('ethiopic-numeric').GenerateRepresentation(80));
  EXPECT_EQ(#$137A#$1371, Style('ethiopic-numeric').GenerateRepresentation(99));
  EXPECT_EQ(#$137B, Style('ethiopic-numeric').GenerateRepresentation(100));
  EXPECT_EQ(#$137B#$1369, Style('ethiopic-numeric').GenerateRepresentation(101));
  EXPECT_EQ(#$136A#$137B#$1373#$136A, Style('ethiopic-numeric').GenerateRepresentation(222));
  EXPECT_EQ(#$136D#$137B#$1375, Style('ethiopic-numeric').GenerateRepresentation(540));
  EXPECT_EQ(#$1371#$137B#$137A#$1371, Style('ethiopic-numeric').GenerateRepresentation(999));
  EXPECT_EQ(#$1372#$137B, Style('ethiopic-numeric').GenerateRepresentation(1000));
  EXPECT_EQ(#$1372#$137B#$136D, Style('ethiopic-numeric').GenerateRepresentation(1005));
  EXPECT_EQ(#$1372#$137B#$1377, Style('ethiopic-numeric').GenerateRepresentation(1060));
  EXPECT_EQ(#$1372#$137B#$1377#$136D, Style('ethiopic-numeric').GenerateRepresentation(1065));
  EXPECT_EQ(#$1372#$1370#$137B, Style('ethiopic-numeric').GenerateRepresentation(1800));
  EXPECT_EQ(#$1372#$1370#$137B#$1377, Style('ethiopic-numeric').GenerateRepresentation(1860));
  EXPECT_EQ(#$1372#$1370#$137B#$1377#$136D, Style('ethiopic-numeric').GenerateRepresentation(1865));
  EXPECT_EQ(#$1376#$1370#$137B#$1377#$136D, Style('ethiopic-numeric').GenerateRepresentation(5865));
  EXPECT_EQ(#$1378#$137B#$136D, Style('ethiopic-numeric').GenerateRepresentation(7005));
  EXPECT_EQ(#$1378#$1370#$137B, Style('ethiopic-numeric').GenerateRepresentation(7800));
  EXPECT_EQ(#$1378#$1370#$137B#$1377#$136C, Style('ethiopic-numeric').GenerateRepresentation(7864));
  EXPECT_EQ(#$137A#$1371#$137B#$137A#$1371, Style('ethiopic-numeric').GenerateRepresentation(9999));
  EXPECT_EQ(#$137C, Style('ethiopic-numeric').GenerateRepresentation(10000));
  EXPECT_EQ(#$1378#$1370#$137B#$1369#$137C#$137A#$136A, Style('ethiopic-numeric').GenerateRepresentation(78010092));
  EXPECT_EQ(#$137B#$137C#$1369, Style('ethiopic-numeric').GenerateRepresentation(1000001));
end;

{ a style can be made from one of the browser's }
procedure CounterStyleMapTest_ExtendsUAStyle;
begin
  Load('@counter-style foo { system: extends disc; }');
  EXPECT_EQ('disc', Style('foo').ExtendedStyle.Name.Text);
end;

procedure CounterStyleMapTest_ExtendsAuthorStyle;
begin
  Load('@counter-style foo { symbols: ''X''; } @counter-style bar { system: extends foo; }');
  EXPECT_EQ('foo', Style('bar').ExtendedStyle.Name.Text);
end;

{ styles that are made from each other in a circle are taken as decimal }
procedure CounterStyleMapTest_ExtendsCyclic;
begin
  Load('@counter-style foo { system: extends bar; } ' +
    '@counter-style bar { system: extends baz; } @counter-style baz { system: extends bar; }');
  EXPECT_EQ('bar', Style('foo').ExtendedStyle.Name.Text);
  EXPECT_EQ('decimal', Style('bar').ExtendedStyle.Name.Text);
  EXPECT_EQ('decimal', Style('baz').ExtendedStyle.Name.Text);
end;

{ a style that is not there is taken as decimal }
procedure CounterStyleMapTest_ExtendsNonexistentStyle;
begin
  Load('@counter-style foo { system: extends bar; } @counter-style bar { system: extends baz; }');
  EXPECT_EQ('bar', Style('foo').ExtendedStyle.Name.Text);
  EXPECT_EQ('decimal', Style('bar').ExtendedStyle.Name.Text);
end;

{ another style for the numbers that this one cannot write }
procedure CounterStyleMapTest_FallbackToUAStyle;
begin
  Load('@counter-style foo { symbols: ''X''; fallback: disc; }');
  EXPECT_EQ('disc', Style('foo').FallbackStyle.Name.Text);
end;

procedure CounterStyleMapTest_FallbackToAuthorStyle;
begin
  Load('@counter-style foo { symbols: ''X''; } @counter-style bar { symbols: ''Y''; fallback: foo; }');
  EXPECT_EQ('foo', Style('bar').FallbackStyle.Name.Text);
end;

{ it is taken over together with the way }
procedure CounterStyleMapTest_FallbackOnExtends;
begin
  Load('@counter-style foo { symbols: ''X''; fallback: disc; } ' +
    '@counter-style bar { system: extends foo; }');
  EXPECT_EQ('disc', Style('bar').FallbackStyle.Name.Text);
end;

{ a circle is allowed here, as it is only looked at when it is needed }
procedure CounterStyleMapTest_FallbackCyclic;
begin
  Load('@counter-style foo { symbols: ''X''; fallback: bar; } ' +
    '@counter-style bar { symbols: ''X''; fallback: foo; }');
  EXPECT_EQ('bar', Style('foo').FallbackStyle.Name.Text);
  EXPECT_EQ('foo', Style('bar').FallbackStyle.Name.Text);
end;

{ a style that is not there is taken as decimal }
procedure CounterStyleMapTest_FallbackToNonexistentStyle;
begin
  Load('@counter-style foo { symbols: ''X''; fallback: bar; } ' +
    '@counter-style bar { symbols: ''X''; fallback: baz; }');
  EXPECT_EQ('bar', Style('foo').FallbackStyle.Name.Text);
  EXPECT_EQ('decimal', Style('bar').FallbackStyle.Name.Text);
end;

procedure RegisterTests;
begin
  TEST('CounterStyleTest', 'NumericAlgorithm', CounterStyleTest_NumericAlgorithm);
  TEST('CounterStyleTest', 'AdditiveAlgorithm', CounterStyleTest_AdditiveAlgorithm);
  TEST('CounterStyleTest', 'ExtendsAdditive', CounterStyleTest_ExtendsAdditive);
  TEST('CounterStyleTest', 'AdditiveLengthLimit', CounterStyleTest_AdditiveLengthLimit);
  TEST('CounterStyleTest', 'AdditiveWithZero', CounterStyleTest_AdditiveWithZero);
  TEST('CounterStyleTest', 'AlphabeticAlgorithm', CounterStyleTest_AlphabeticAlgorithm);
  TEST('CounterStyleTest', 'CyclicAlgorithm', CounterStyleTest_CyclicAlgorithm);
  TEST('CounterStyleTest', 'FixedAlgorithm', CounterStyleTest_FixedAlgorithm);
  TEST('CounterStyleTest', 'SymbolicAlgorithm', CounterStyleTest_SymbolicAlgorithm);
  TEST('CounterStyleTest', 'CyclicFallback', CounterStyleTest_CyclicFallback);
  TEST('CounterStyleTest', 'CustomNegative', CounterStyleTest_CustomNegative);
  TEST('CounterStyleTest', 'CustomPad', CounterStyleTest_CustomPad);
  TEST('CounterStyleTest', 'PadLengthLimit', CounterStyleTest_PadLengthLimit);
  TEST('CounterStyleTest', 'SymbolicWithExtendedRange', CounterStyleTest_SymbolicWithExtendedRange);
  TEST('CounterStyleTest', 'AdditiveWithExtendedRange', CounterStyleTest_AdditiveWithExtendedRange);
  TEST('CounterStyleTest', 'CustomFirstSymbolValue', CounterStyleTest_CustomFirstSymbolValue);
  TEST('CounterStyleTest', 'ExtremeValuesCyclic', CounterStyleTest_ExtremeValuesCyclic);
  TEST('CounterStyleTest', 'ExtremeValuesNumeric', CounterStyleTest_ExtremeValuesNumeric);
  TEST('CounterStyleTest', 'ExtremeValuesAlphabetic', CounterStyleTest_ExtremeValuesAlphabetic);
  TEST('CounterStyleTest', 'ExtremeValuesAdditive', CounterStyleTest_ExtremeValuesAdditive);
  TEST('CounterStyleTest', 'ExtremeValuesSymbolic', CounterStyleTest_ExtremeValuesSymbolic);
  TEST('CounterStyleTest', 'ExtremeValuesFixed', CounterStyleTest_ExtremeValuesFixed);
  TEST('CounterStyleTest', 'PrefixAndSuffix', CounterStyleTest_PrefixAndSuffix);
  TEST('CounterStyleTest', 'Hebrew', CounterStyleTest_Hebrew);
  TEST('CounterStyleTest', 'LowerArmenian', CounterStyleTest_LowerArmenian);
  TEST('CounterStyleTest', 'UpperArmenian', CounterStyleTest_UpperArmenian);
  TEST('CounterStyleTest', 'ExtendArmenianRangeToIncludeZero', CounterStyleTest_ExtendArmenianRangeToIncludeZero);
  TEST('CounterStyleTest', 'ExtendArmenianRangeToAuto', CounterStyleTest_ExtendArmenianRangeToAuto);
  TEST('CounterStyleTest', 'KoreanHangulFormal', CounterStyleTest_KoreanHangulFormal);
  TEST('CounterStyleTest', 'KoreanHanjaFormal', CounterStyleTest_KoreanHanjaFormal);
  TEST('CounterStyleTest', 'KoreanHanjaInformal', CounterStyleTest_KoreanHanjaInformal);
  TEST('CounterStyleTest', 'EthiopicNumeric', CounterStyleTest_EthiopicNumeric);
  TEST('CounterStyleMapTest', 'ExtendsUAStyle', CounterStyleMapTest_ExtendsUAStyle);
  TEST('CounterStyleMapTest', 'ExtendsAuthorStyle', CounterStyleMapTest_ExtendsAuthorStyle);
  TEST('CounterStyleMapTest', 'ExtendsCyclic', CounterStyleMapTest_ExtendsCyclic);
  TEST('CounterStyleMapTest', 'ExtendsNonexistentStyle', CounterStyleMapTest_ExtendsNonexistentStyle);
  TEST('CounterStyleMapTest', 'FallbackToUAStyle', CounterStyleMapTest_FallbackToUAStyle);
  TEST('CounterStyleMapTest', 'FallbackToAuthorStyle', CounterStyleMapTest_FallbackToAuthorStyle);
  TEST('CounterStyleMapTest', 'FallbackOnExtends', CounterStyleMapTest_FallbackOnExtends);
  TEST('CounterStyleMapTest', 'FallbackCyclic', CounterStyleMapTest_FallbackCyclic);
  TEST('CounterStyleMapTest', 'FallbackToNonexistentStyle', CounterStyleMapTest_FallbackToNonexistentStyle);
end;

end.
