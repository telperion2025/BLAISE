{ run_segmenter_unittest - tests of blink.run_segmenter. After Chromium
  150's script_run_iterator_test.cc, orientation_iterator_test.cc,
  symbols_iterator_test.cc, small_caps_iterator_test.cc and shaping/
  run_segmenter_test.cc in third_party/blink/renderer/platform/fonts. Copyright
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Left out: utf16_ragel_iterator_test.cc, whose class is not a separate one here. }
unit run_segmenter_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, StrUtils, base.strings.string_view, blink.string_view, icu.uscript, blink.font_description,
  blink.run_segmenter,
  blaise.testing;

const
  kNothing: UnicodeString = '';

{ a piece of text, and what the iterator should say about it }
type
  TTestRun = record
    Text: UnicodeString;
    Code: LongInt;
    Orientation: TRenderOrientation;
    Priority: TFontFallbackPriority;
  end;

function R(const Text: UnicodeString; Code: UScriptCode; Orientation: TRenderOrientation = kOrientationInvalid;
  Priority: TFontFallbackPriority = kPriorityInvalid): TTestRun; overload;
begin
  Result.Text := Text;
  Result.Code := Code;
  Result.Orientation := Orientation;
  Result.Priority := Priority;
end;

function R(const Text: UnicodeString; Orientation: TRenderOrientation): TTestRun; overload;
begin
  Result := R(Text, Ord(Orientation));
end;

function R(const Text: UnicodeString; Priority: TFontFallbackPriority): TTestRun; overload;
begin
  Result := R(Text, Ord(Priority));
end;

function R(const Text: UnicodeString; Behavior: TSmallCapsBehavior): TTestRun; overload;
begin
  Result := R(Text, Ord(Behavior));
end;

{ of the numbers of its characters }
function U(const Codes: AnsiString): UnicodeString;
var Code: AnsiString; C: LongInt;
begin
  Result := '';
  for Code in SplitString(Codes, ' ') do
  begin
    C := StrToInt('$' + Code);
    if C >= $10000 then Result := Result + WideChar($D7C0 + C shr 10) + WideChar($DC00 + C and $3FF)
    else Result := Result + WideChar(C);
  end;
end;

{ the pieces joined to the text that is to be divided }
function AllOf(const Runs: array of TTestRun): UnicodeString;
var Run: TTestRun;
begin
  Result := '';
  for Run in Runs do Result := Result + Run.Text;
end;

{ numbers for characters that do not exist, so that each can have any scripts }
const
  kMockCharMin = $E000;
  kLatin = 1;
  kHan = 2;
  kGreek = 3;
  kCodeListIndexMask = $F;
  kCodeSpecialMask = $30;
  kCodeSpecialCommon = $10;
  kCodeSpecialInherited = $20;
  kCodeBracketCloseBit = $40;
  kCodeBracketBit = $80;
  kCodeSquareBracketBit = $100;
  { for each number up to three scripts, two bits each, the first one in the
    lowest bits }
  kMockTable: array[0..15] of LongInt = (0, kLatin, kHan, kGreek, kLatin shl 2 + kHan, kLatin shl 2 + kGreek,
    kHan shl 2 + kLatin, kHan shl 2 + kGreek, kGreek shl 2 + kLatin, kGreek shl 2 + kHan,
    kLatin shl 4 + kHan shl 2 + kGreek, kLatin shl 4 + kGreek shl 2 + kHan, kHan shl 4 + kLatin shl 2 + kGreek,
    kHan shl 4 + kGreek shl 2 + kLatin, kGreek shl 4 + kLatin shl 2 + kHan, kGreek shl 4 + kHan shl 2 + kLatin);

type
  { characters from U+E000 whose number says what they are: bits 0 to 3 the list of scripts, 4 and 5 whether common
    or inherited, 6 to 8 which bracket }
  TMockScriptData = class(TScriptData)
  public
    { which scripts a character can belong to }
    procedure GetScripts(C: LongInt; out List: TScriptList); override;
    function GetPairedBracket(C: LongInt): LongInt; override;
    function GetPairedBracketType(C: LongInt): TPairedBracketType; override;
  end;

procedure TMockScriptData.GetScripts(C: LongInt; out List: TScriptList);
var Bits: LongInt;
begin
  List.Clear;
  Dec(C, kMockCharMin);
  case C and kCodeSpecialMask of
    kCodeSpecialCommon: List.Add(USCRIPT_COMMON);
    kCodeSpecialInherited: List.Add(USCRIPT_INHERITED);
  end;
  Bits := kMockTable[C and kCodeListIndexMask];
  { neither a script nor anything special }
  if (List.Count = 0) and (Bits = 0) then List.Add(USCRIPT_UNKNOWN);
  while Bits <> 0 do
  begin
    case Bits and 3 of
      kLatin: List.Add(USCRIPT_LATIN);
      kHan: List.Add(USCRIPT_HAN);
      kGreek: List.Add(USCRIPT_GREEK);
    end;
    Bits := Bits shr 2;
  end;
end;

{ the other one of the pair is as far away as the bit says }
function TMockScriptData.GetPairedBracket(C: LongInt): LongInt;
begin
  case GetPairedBracketType(C) of
    kBracketTypeClose: Result := C - kCodeBracketCloseBit;
    kBracketTypeOpen: Result := C + kCodeBracketCloseBit;
    else Result := C;
  end;
end;

function TMockScriptData.GetPairedBracketType(C: LongInt): TPairedBracketType;
begin
  Dec(C, kMockCharMin);
  if C and kCodeBracketBit = 0 then Result := kBracketTypeNone
  else if C and kCodeBracketCloseBit <> 0 then Result := kBracketTypeClose
  else Result := kBracketTypeOpen;
end;

{ l, h, g are letters, c is common, i inherited; between < and > are several for one character }
function MockText(const Input: UnicodeString): UnicodeString;
var C: WideChar; Code, List, Shift, I, Script: LongInt; InSet: Boolean;
begin
  Result := '';
  InSet := False;
  Code := 0;
  List := 0;
  Shift := 0;
  for C in Input do
  begin
    if not InSet then
    begin
      Code := 0;
      List := 0;
      Shift := 0;
    end;
    { what this letter adds to the character }
    Script := 0;
    case C of
      '<': InSet := True;
      '>': InSet := False;
      '(': Code := Code or kCodeBracketBit;
      '[': Code := Code or kCodeBracketBit or kCodeSquareBracketBit;
      ')': Code := Code or kCodeBracketBit or kCodeBracketCloseBit;
      ']': Code := Code or kCodeBracketBit or kCodeSquareBracketBit or kCodeBracketCloseBit;
      'i': Code := Code or kCodeSpecialInherited;
      'c': Code := Code or kCodeSpecialCommon;
      'l': Script := kLatin;
      'h': Script := kHan;
      'g': Script := kGreek;
    end;
    { the first one named comes first }
    if Script <> 0 then
    begin
      List := List or Script shl Shift;
      Inc(Shift, 2);
    end;
    { the character is not finished yet }
    if InSet then Continue;
    { brackets are common to all scripts }
    if (C <> '>') and (Code and kCodeBracketBit <> 0) then Code := Code or kCodeSpecialCommon;
    { the place in the table that has exactly these scripts }
    for I := 0 to High(kMockTable) do
      if kMockTable[I] = List then Code := Code or I;
    Result := Result + WideChar(kMockCharMin + Code);
  end;
end;

{ the pieces must follow each other without gaps, each with the right script }
procedure VerifyScripts(const Text: UnicodeString; Data: TScriptData; const Runs: array of TTestRun);
var Scripts: TScriptRunIterator; Limit, I, Expected: LongInt; Script: UScriptCode;
begin
  Scripts := TScriptRunIterator.Create(SV(Text), Data);
  I := 0;
  Expected := 0;
  while Scripts.Consume(Limit, Script) do
  begin
    EXPECT_TRUE(I < Length(Runs));
    if I = Length(Runs) then Exit;
    Inc(Expected, Length(Runs[I].Text));
    EXPECT_EQ(Expected, Limit);
    EXPECT_EQ(Runs[I].Code, Script);
    Inc(I);
  end;
  EXPECT_EQ(Length(Runs), I);
end;

{ with real characters }
procedure CheckScript(const Runs: array of TTestRun);
begin
  VerifyScripts(AllOf(Runs), nil, Runs);
end;

{ with characters that do not exist }
procedure CheckMockScript(Runs: array of TTestRun);
var Data: TMockScriptData; I: LongInt;
begin
  for I := 0 to High(Runs) do Runs[I].Text := MockText(Runs[I].Text);
  Data := TMockScriptData.Create;
  VerifyScripts(AllOf(Runs), Data, Runs);
  Data.Free;
end;

{ upright or lying, when the lines go from top to bottom }
procedure CheckOrientation(const Runs: array of TTestRun);
var Pieces: TOrientationIterator; Limit, I, Expected: LongInt; Found: TRenderOrientation; Text: UnicodeString;
begin
  Text := AllOf(Runs);
  Pieces := TOrientationIterator.Create(SV(Text));
  I := 0;
  Expected := 0;
  while Pieces.Consume(Limit, Found) do
  begin
    EXPECT_TRUE(I < Length(Runs));
    if I = Length(Runs) then Exit;
    Inc(Expected, Length(Runs[I].Text));
    EXPECT_EQ(Expected, Limit);
    EXPECT_EQ(Runs[I].Code, Ord(Found));
    Inc(I);
  end;
  EXPECT_EQ(Length(Runs), I);
end;

{ as an emoji or as plain text }
procedure CheckSymbols(const Runs: array of TTestRun);
var Pieces: TSymbolsIterator; Limit, I, Expected: LongInt; Found: TFontFallbackPriority; Text: UnicodeString;
begin
  Text := AllOf(Runs);
  Pieces := TSymbolsIterator.Create(SV(Text));
  I := 0;
  Expected := 0;
  while Pieces.Consume(Limit, Found) do
  begin
    EXPECT_TRUE(I < Length(Runs));
    if I = Length(Runs) then Exit;
    Inc(Expected, Length(Runs[I].Text));
    EXPECT_EQ(Expected, Limit);
    EXPECT_EQ(Runs[I].Code, Ord(Found));
    Inc(I);
  end;
  EXPECT_EQ(Length(Runs), I);
end;

{ which letters need small capitals made for them }
procedure CheckSmallCaps(const Runs: array of TTestRun);
var Pieces: TSmallCapsIterator; Limit, I, Expected: LongInt; Found: TSmallCapsBehavior; Text: UnicodeString;
begin
  Text := AllOf(Runs);
  Pieces := TSmallCapsIterator.Create(SV(Text));
  I := 0;
  Expected := 0;
  while Pieces.Consume(Limit, Found) do
  begin
    EXPECT_TRUE(I < Length(Runs));
    if I = Length(Runs) then Exit;
    Inc(Expected, Length(Runs[I].Text));
    EXPECT_EQ(Expected, Limit);
    EXPECT_EQ(Runs[I].Code, Ord(Found));
    Inc(I);
  end;
  EXPECT_EQ(Length(Runs), I);
end;

{ all of it at once: a new piece begins when anything changes }
procedure CheckSegments(const Runs: array of TTestRun; Orientation: TFontOrientation);
var Pieces: TRunSegmenter; Range: TRunSegmenterRange; I, Expected: LongInt; Text: UnicodeString;
begin
  Text := AllOf(Runs);
  Pieces := TRunSegmenter.Create(SV(Text), Orientation);
  I := 0;
  Expected := 0;
  while Pieces.Consume(Range) do
  begin
    EXPECT_TRUE(I < Length(Runs));
    if I = Length(Runs) then Exit;
    EXPECT_EQ(Expected, Range.Start);
    Inc(Expected, Length(Runs[I].Text));
    EXPECT_EQ(Expected, Range.End_);
    EXPECT_EQ(Runs[I].Code, Range.Script);
    EXPECT_EQ(Ord(Runs[I].Orientation), Ord(Range.RenderOrientation));
    EXPECT_EQ(Ord(Runs[I].Priority), Ord(Range.Priority));
    Inc(I);
  end;
  EXPECT_EQ(Length(Runs), I);
end;

{ lines from top to bottom, in which some letters lie on their side }
procedure CheckMixed(const Runs: array of TTestRun);
begin
  CheckSegments(Runs, kFontVerticalMixed);
end;

{ usual lines }
procedure CheckHorizontal(const Runs: array of TTestRun);
begin
  CheckSegments(Runs, kFontHorizontal);
end;

{ --- the tests --- }

{ spaces belong to no script }
procedure ScriptRunIteratorTest_Whitespace;
begin
  CheckScript([R(' '#$0009' ', USCRIPT_COMMON)]);
end;

{ nor do dots and marks }
procedure ScriptRunIteratorTest_Common;
begin
  CheckScript([R(' ... !?', USCRIPT_COMMON)]);
end;

procedure ScriptRunIteratorTest_Latin;
begin
  CheckScript([R('latin', USCRIPT_LATIN)]);
end;

procedure ScriptRunIteratorTest_Chinese;
begin
  CheckScript([R('萬國碼', USCRIPT_HAN)]);
end;

{ the last bracket belongs to the one that opened, the one before to none }
procedure ScriptRunIteratorTest_UnbalancedParens1;
begin
  CheckScript([R('(萬', USCRIPT_HAN), R('a]', USCRIPT_LATIN), R(')', USCRIPT_HAN)]);
end;

{ the same with another one that is never closed }
procedure ScriptRunIteratorTest_UnbalancedParens2;
begin
  CheckScript([R('(萬', USCRIPT_HAN), R('a[', USCRIPT_LATIN), R(')]', USCRIPT_HAN)]);
end;

{ the space belongs to what is before it }
procedure ScriptRunIteratorTest_LatinHan;
begin
  CheckScript([R('Unicode ', USCRIPT_LATIN), R('萬國碼', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_HanLatin;
begin
  CheckScript([R('萬國碼 ', USCRIPT_HAN), R('Unicode', USCRIPT_LATIN)]);
end;

{ brackets around nothing }
procedure ScriptRunIteratorTest_ParenEmptyParen;
begin
  CheckScript([R('()', USCRIPT_COMMON)]);
end;

{ brackets take the script of what is in them }
procedure ScriptRunIteratorTest_ParenChineseParen;
begin
  CheckScript([R('(萬國碼)', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_ParenLatinParen;
begin
  CheckScript([R('(Unicode)', USCRIPT_LATIN)]);
end;

{ the bracket opens in Latin, so it also closes in Latin }
procedure ScriptRunIteratorTest_LatinParenChineseParen;
begin
  CheckScript([R('Unicode (', USCRIPT_LATIN), R('萬國碼', USCRIPT_HAN), R(')', USCRIPT_LATIN)]);
end;

procedure ScriptRunIteratorTest_ParenChineseParenLatin;
begin
  CheckScript([R('(萬國碼) ', USCRIPT_HAN), R('Unicode', USCRIPT_LATIN)]);
end;

{ what stands at the beginning takes the script that comes first }
procedure ScriptRunIteratorTest_QuoteParenChineseParenLatinQuote;
begin
  CheckScript([R('"(萬國碼) ', USCRIPT_HAN), R('Unicode"', USCRIPT_LATIN)]);
end;

{ brackets of Chinese and Japanese texts, which belong to several scripts }
procedure ScriptRunIteratorTest_CJKConsecutiveParens1;
begin
  CheckScript([R('「あ', USCRIPT_HIRAGANA), R('国。」', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens2;
begin
  CheckScript([R('あ「あ', USCRIPT_HIRAGANA), R('国（国）」', USCRIPT_HAN)]);
end;

{ a bracket inside another, with a third script in it }
procedure ScriptRunIteratorTest_CJKConsecutiveParens3;
begin
  CheckScript([R('国「国', USCRIPT_HAN), R('ア（', USCRIPT_HIRAGANA), R('A', USCRIPT_LATIN), R('）」', USCRIPT_HIRAGANA)]);
end;

{ nothing around it says which one, so it is the first of its scripts }
procedure ScriptRunIteratorTest_CJKConsecutiveParens4;
begin
  CheckScript([R('A', USCRIPT_LATIN), R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('あ（', USCRIPT_HIRAGANA),
    R('国）」', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens5;
begin
  CheckScript([R('「あ', USCRIPT_HIRAGANA), R('国', USCRIPT_HAN), R('A', USCRIPT_LATIN), R('」', USCRIPT_HIRAGANA)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens6;
begin
  CheckScript([R('A', USCRIPT_LATIN), R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('あ（', USCRIPT_HIRAGANA),
    R('国）', USCRIPT_HAN), R('A', USCRIPT_LATIN), R('」', USCRIPT_BOPOMOFO)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens7;
begin
  CheckScript([R('「あ', USCRIPT_HIRAGANA), R('国1」', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens8;
begin
  CheckScript([R('A', USCRIPT_LATIN), R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('あ（', USCRIPT_HIRAGANA),
    R('国）1」', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens9;
begin
  CheckScript([R('「あ', USCRIPT_HIRAGANA), R('国', USCRIPT_HAN), R('A1', USCRIPT_LATIN), R('」', USCRIPT_HIRAGANA)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParens10;
begin
  CheckScript([R('A', USCRIPT_LATIN), R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('あ（', USCRIPT_HIRAGANA),
    R('国）', USCRIPT_HAN), R('A1', USCRIPT_LATIN), R('」', USCRIPT_BOPOMOFO)]);
end;

{ between Latin letters it is still a bracket for Chinese }
procedure ScriptRunIteratorTest_CJKConsecutiveParensLatin1;
begin
  CheckScript([R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN),
    R('」」', USCRIPT_BOPOMOFO)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParensLatin2;
begin
  CheckScript([R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('（', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN),
    R('）」', USCRIPT_BOPOMOFO)]);
end;

procedure ScriptRunIteratorTest_CJKConsecutiveParensLatin3;
begin
  CheckScript([R('「', USCRIPT_BOPOMOFO), R('A', USCRIPT_LATIN), R('（国）」', USCRIPT_HAN)]);
end;

{ pictures belong to what is before them }
procedure ScriptRunIteratorTest_EmojiCommon;
begin
  CheckScript([R(U('767E 5BB6 59D3 1F331 1F332 1F333 1F334'), USCRIPT_HAN)]);
end;

{ a bracket that nothing has opened }
procedure ScriptRunIteratorTest_UnmatchedClose;
begin
  CheckScript([R('Unicode (', USCRIPT_LATIN), R('萬國碼] ', USCRIPT_HAN), R(') Unicode"', USCRIPT_LATIN)]);
end;

{ so many brackets are remembered, and one more }
procedure ScriptRunIteratorTest_Match32Brackets;
begin
  CheckScript([R('[萬國碼 ', USCRIPT_HAN),
    R('Unicode (((((((((((((((((((((((((((((((!)))))))))))))))))))))))))))))))', USCRIPT_LATIN), R(']', USCRIPT_HAN)]);
end;

{ of more than that only the last ones are remembered }
procedure ScriptRunIteratorTest_Match32MostRecentBrackets;
begin
  CheckScript([R('((([萬國碼 ', USCRIPT_HAN), R('Unicode (((((((((((((((((((((((((((((((', USCRIPT_LATIN),
    R('萬國碼!', USCRIPT_HAN), R(')))))))))))))))))))))))))))))))', USCRIPT_LATIN), R(']', USCRIPT_HAN),
    R('But )))', USCRIPT_LATIN)]);
end;

{ a character for two scripts takes the one that came before }
procedure ScriptRunIteratorTest_ExtensionsPreferLeadingContext;
begin
  CheckMockScript([R('h<lh>', USCRIPT_HAN), R('l', USCRIPT_LATIN)]);
end;

{ or else the one that comes after }
procedure ScriptRunIteratorTest_ExtensionsMatchTrailingContext;
begin
  CheckMockScript([R('h', USCRIPT_HAN), R('<gl>l', USCRIPT_LATIN)]);
end;

{ of those that fit all of them, the first one counts }
procedure ScriptRunIteratorTest_ExtensionsRetainFirstPriorityScript;
begin
  CheckMockScript([R('<lhg><gh><hgl>', USCRIPT_GREEK)]);
end;

{ brackets that belong to several scripts }
procedure ScriptRunIteratorTest_ExtensionsParens;
begin
  CheckMockScript([R('<gl><(lg>', USCRIPT_GREEK), R('h<[hl>', USCRIPT_HAN), R('l', USCRIPT_LATIN),
    R('<]hl>', USCRIPT_HAN), R('<)lg>', USCRIPT_GREEK)]);
end;

procedure ScriptRunIteratorTest_ExtensionsParens2;
begin
  CheckMockScript([R('<(lhg><gh><)lhg>', USCRIPT_GREEK)]);
end;

{ common, but better for one script }
procedure ScriptRunIteratorTest_CommonWithPriority;
begin
  CheckMockScript([R('<ch>', USCRIPT_HAN)]);
end;

{ the next character decides }
procedure ScriptRunIteratorTest_CommonWithPriority2;
begin
  CheckMockScript([R('<ch><lh>', USCRIPT_LATIN)]);
end;

{ nothing fits all, so the first one is taken }
procedure ScriptRunIteratorTest_CommonWithPriority3;
begin
  CheckMockScript([R('<ch><cl><cg>', USCRIPT_HAN)]);
end;

{ a mark that is used in India, on a circle that shows where a letter would be }
procedure ScriptRunIteratorTest_LatinDottedCircleUdatta;
begin
  CheckScript([R('Latin '#$25CC#$0951, USCRIPT_LATIN)]);
end;

procedure ScriptRunIteratorTest_HanDottedCircleUdatta;
begin
  CheckScript([R('萬國碼 ', USCRIPT_HAN), R(#$25CC#$0951, USCRIPT_BENGALI)]);
end;

{ marks of Arabic on a line that makes words longer }
procedure ScriptRunIteratorTest_LatinTatweelFathatan;
begin
  CheckScript([R('Latin ', USCRIPT_LATIN), R(#$0640#$064B, USCRIPT_ARABIC)]);
end;

{ the same after Syriac, which uses them too }
procedure ScriptRunIteratorTest_SyriacTatweelFathatan;
begin
  CheckScript([R(#$0722#$0640#$064B, USCRIPT_SYRIAC)]);
end;

{ a mark takes the script of its letter }
procedure ScriptRunIteratorTest_HanUdatta;
begin
  CheckScript([R('萬國'#$78BC#$0951, USCRIPT_HAN)]);
end;

{ a space is no letter, so the mark decides }
procedure ScriptRunIteratorTest_HanSpaceUdatta;
begin
  CheckScript([R('萬國碼', USCRIPT_HAN), R(' '#$0951, USCRIPT_BENGALI)]);
end;

{ Korean }
procedure ScriptRunIteratorTest_Hangul;
begin
  CheckScript([R('키스의 고유조건은', USCRIPT_HANGUL)]);
end;

{ marks in the middle do not divide the text }
procedure ScriptRunIteratorTest_HiraganaMixedPunctuation;
begin
  CheckScript([R('いろはに.…¡ほへと', USCRIPT_HIRAGANA)]);
end;

{ what is inherited takes the script before it, whatever else it says }
procedure ScriptRunIteratorTest_MockHanInheritedGL;
begin
  CheckMockScript([R('h<igl>', USCRIPT_HAN)]);
end;

{ a common character before it does not count }
procedure ScriptRunIteratorTest_MockHanCommonInheritedGL;
begin
  CheckMockScript([R('h', USCRIPT_HAN), R('c<igl>', USCRIPT_GREEK)]);
end;

{ nothing before it from which it could inherit }
procedure ScriptRunIteratorTest_MockLeadingInherited;
begin
  CheckMockScript([R('<igl>', USCRIPT_COMMON)]);
end;

procedure ScriptRunIteratorTest_MockLeadingInherited2;
begin
  CheckMockScript([R('<igl><ih>', USCRIPT_COMMON)]);
end;

{ marks at the beginning take the script of the first letter }
procedure ScriptRunIteratorTest_LeadingInheritedHan;
begin
  CheckScript([R(#$0951'萬國碼', USCRIPT_HAN)]);
end;

procedure ScriptRunIteratorTest_LeadingInheritedHan2;
begin
  CheckScript([R(#$0951#$064B'萬國碼', USCRIPT_HAN)]);
end;

{ a letter with one mark below and one above }
procedure ScriptRunIteratorTest_OddLatinString;
begin
  CheckScript([R('c'#$0327#$0308, USCRIPT_LATIN)]);
end;

{ digits and a line are common, so the signs of the vowels decide }
procedure ScriptRunIteratorTest_CommonMalayalam;
begin
  CheckScript([R('100-'#$0D3E#$0D02, USCRIPT_MALAYALAM)]);
end;

{ a Latin letter lies on its side in lines from top to bottom }
procedure OrientationIteratorTest_OneCharLatin;
begin
  CheckOrientation([R('A', kOrientationRotateSideways)]);
end;

{ a playing card stands upright }
procedure OrientationIteratorTest_OneAceOfSpades;
begin
  CheckOrientation([R(#$D83C#$DCA1, kOrientationKeep)]);
end;

{ marks follow the circle that they stand on }
procedure OrientationIteratorTest_CombiningCircle;
begin
  CheckOrientation([R(U('25CC 301 25CC 300 25CC 308 25CC 302 25CC 304 25CC 30A'), kOrientationKeep)]);
end;

{ Ethiopic lies too }
procedure OrientationIteratorTest_OneEthiopicSyllable;
begin
  CheckOrientation([R('ጀ', kOrientationRotateSideways)]);
end;

{ signs that look like letters lie, and Japanese stands }
procedure OrientationIteratorTest_JapaneseLetterlikeEnd;
begin
  CheckOrientation([R('いろは', kOrientationKeep), R('ℐℒℐℒℐℒℐℒℐℒℐℒℐℒ', kOrientationRotateSideways)]);
end;

procedure OrientationIteratorTest_LetterlikeJapaneseEnd;
begin
  CheckOrientation([R('ℐ', kOrientationRotateSideways), R('いろは', kOrientationKeep)]);
end;

procedure OrientationIteratorTest_OneCharJapanese;
begin
  CheckOrientation([R('い', kOrientationKeep)]);
end;

procedure OrientationIteratorTest_Japanese;
begin
  CheckOrientation([R('いろはにほへと', kOrientationKeep)]);
end;

{ a character with a choice of its shape is still one character }
procedure OrientationIteratorTest_IVS;
begin
  CheckOrientation([R('愉'#$DB40#$DD01, kOrientationKeep)]);
end;

{ a mark alone at the beginning says itself how it wants to stand }
procedure OrientationIteratorTest_MarkAtFirstCharRotated;
begin
  CheckOrientation([R(#$0300, kOrientationRotateSideways)]);
end;

procedure OrientationIteratorTest_MarkAtFirstCharUpright;
begin
  CheckOrientation([R(#$20DD, kOrientationKeep)]);
end;

procedure OrientationIteratorTest_MarksAtFirstCharUpright;
begin
  CheckOrientation([R(#$20DD#$0300, kOrientationKeep)]);
end;

{ the mark in front stands, and the letters behind it lie }
procedure OrientationIteratorTest_MarksAtFirstCharUprightThenBase;
begin
  CheckOrientation([R(#$20DD#$0300, kOrientationKeep), R('ABC'#$20DD, kOrientationRotateSideways)]);
end;

{ each change begins a new piece }
procedure OrientationIteratorTest_JapaneseLatinMixedInside;
begin
  CheckOrientation([R('いろはに', kOrientationKeep), R('Abc', kOrientationRotateSideways), R('ほへと', kOrientationKeep)]);
end;

procedure OrientationIteratorTest_PunctuationJapanese;
begin
  CheckOrientation([R('.…¡', kOrientationRotateSideways), R('ほへと', kOrientationKeep)]);
end;

procedure OrientationIteratorTest_JapaneseLatinMixedOutside;
begin
  CheckOrientation([R('Abc', kOrientationRotateSideways), R('ほへと', kOrientationKeep),
    R('Xyz', kOrientationRotateSideways)]);
end;

{ a tile of a Chinese game stands like the Japanese letters around it }
procedure OrientationIteratorTest_JapaneseMahjonggMixed;
begin
  CheckOrientation([R('いろはに'#$D83C#$DC24'ほへと', kOrientationKeep)]);
end;

procedure SymbolsIteratorTest_Space;
begin
  CheckSymbols([R(' ', kPriorityText)]);
end;

procedure SymbolsIteratorTest_Latin;
begin
  CheckSymbols([R('Aa', kPriorityText)]);
end;

{ pictures that have been in Unicode for long, and are shown in color }
procedure SymbolsIteratorTest_BMPEmoji;
begin
  CheckSymbols([R('⌚⌛⌚⌛⌚⌛⌚⌛', kPriorityEmojiEmoji)]);
end;

{ a watch is in color by itself, and a telephone is not }
procedure SymbolsIteratorTest_LatinColorEmojiTextEmoji;
begin
  CheckSymbols([R('a', kPriorityText), R('⌚', kPriorityEmojiEmoji), R('☎', kPriorityText)]);
end;

{ a character that asks for plain text changes nothing here }
procedure SymbolsIteratorTest_IgnoreVSInMath;
begin
  CheckSymbols([R('⊆⊇⊈'#$FE0E'⊙⊚⊚', kPriorityText)]);
end;

{ nor does it behind letters }
procedure SymbolsIteratorTest_IgnoreVS15InText;
begin
  CheckSymbols([R('abcdef'#$FE0E'ghji', kPriorityText)]);
end;

procedure SymbolsIteratorTest_IgnoreVS16InText;
begin
  CheckSymbols([R('abcdef'#$FE0F'ghji', kPriorityText)]);
end;

procedure SymbolsIteratorTest_AllHexValuesText;
begin
  CheckSymbols([R('abcdef0123456789ABCDEF', kPriorityText)]);
end;

{ a digit becomes a picture of a key only with two more characters behind it }
procedure SymbolsIteratorTest_NumbersAndHashNormalAndEmoji;
begin
  CheckSymbols([R('0123456789#*', kPriorityText),
    R(U('30 FE0F 20E3 31 FE0F 20E3 32 FE0F 20E3 33 FE0F 20E3 34 FE0F 20E3 35 FE0F ' +
      '20E3 36 FE0F 20E3 37 FE0F 20E3 38 FE0F 20E3 39 FE0F 20E3 2A FE0F 20E3'), kPriorityEmojiEmojiWithVS),
    R('0123456789#*', kPriorityText)]);
end;

{ with the character that asks for color }
procedure SymbolsIteratorTest_VS16onDigits;
begin
  CheckSymbols([R('#', kPriorityText), R('#'#$FE0F#$20E3, kPriorityEmojiEmojiWithVS), R('#', kPriorityText)]);
end;

{ with the one that asks for plain text }
procedure SymbolsIteratorTest_VS15onDigits;
begin
  CheckSymbols([R('#', kPriorityText), R('#'#$FE0E#$20E3, kPriorityEmojiTextWithVS), R('#', kPriorityText)]);
end;

{ the same face, once as it is, once as text, and once in color }
procedure SymbolsIteratorTest_EmojiVS15AndVS16;
begin
  CheckSymbols([R(#$D83D#$DE42, kPriorityEmojiEmoji), R(#$D83D#$DE42#$FE0E, kPriorityEmojiTextWithVS),
    R(#$D83D#$DE42#$FE0F, kPriorityEmojiEmojiWithVS)]);
end;

{ each way to show the pictures is a piece of its own }
procedure SymbolsIteratorTest_EmojiVSSplitStartsWithText;
begin
  CheckSymbols([R('abc', kPriorityText), R('☔', kPriorityEmojiEmoji), R('☃', kPriorityText),
    R('☔'#$FE0E, kPriorityEmojiTextWithVS)]);
end;

procedure SymbolsIteratorTest_EmojiVSSplitStartsWithEmoji;
begin
  CheckSymbols([R('☔'#$FE0E, kPriorityEmojiTextWithVS), R('abc', kPriorityText),
    R('☔'#$FE0E, kPriorityEmojiTextWithVS), R('☔', kPriorityEmojiEmoji), R('☔'#$FE0F, kPriorityEmojiEmojiWithVS)]);
end;

procedure SymbolsIteratorTest_EmojiVSSplitWithExcessiveVS;
begin
  CheckSymbols([R('☃', kPriorityText), R('☃'#$FE0E, kPriorityEmojiTextWithVS),
    R('☔'#$FE0F, kPriorityEmojiEmojiWithVS), R('☔', kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_EmojiAndTextVSSplit;
begin
  CheckSymbols([R('☃', kPriorityText), R('☃'#$FE0F, kPriorityEmojiEmojiWithVS),
    R('☔'#$FE0E, kPriorityEmojiTextWithVS), R('☔', kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_EmojiTextVSSplit;
begin
  CheckSymbols([R('☔'#$FE0F, kPriorityEmojiEmojiWithVS), R('a☃bc', kPriorityText),
    R('☃'#$FE0E'☔'#$FE0E, kPriorityEmojiTextWithVS)]);
end;

{ pictures that are joined to one by a character without width }
procedure SymbolsIteratorTest_ZWJWithVS;
begin
  CheckSymbols([R('abc', kPriorityText),
    R(U('26D3 FE0F 200D 1F4A5 FE0F 1F469 200D 2764 FE0F 200D 1F48B 200D 1F468 26D3 FE0F 200D 1F4A5'),
      kPriorityEmojiEmoji),
    R(#$FE0E, kPriorityText)]);
end;

{ those that ask for nothing that is before them count as text }
procedure SymbolsIteratorTest_MultipleMisplacedVS;
begin
  CheckSymbols([R(#$FE0E#$FE0F, kPriorityText), R(#$D83D#$DE42#$FE0F, kPriorityEmojiEmojiWithVS),
    R(#$D83D#$DE42#$FE0E, kPriorityEmojiTextWithVS), R(#$D83D#$DE42#$FE0F, kPriorityEmojiEmojiWithVS),
    R(#$FE0E#$FE0F, kPriorityText), R(#$D83D#$DE42#$FE0F, kPriorityEmojiEmojiWithVS),
    R(#$D83D#$DE42#$FE0E, kPriorityEmojiTextWithVS), R(#$FE0E#$FE0F, kPriorityText)]);
end;

{ half of a flag is no picture }
procedure SymbolsIteratorTest_SingleFlag;
begin
  CheckSymbols([R(#$D83C#$DDFA, kPriorityText)]);
end;

procedure SymbolsIteratorTest_CombiningCircle;
begin
  CheckSymbols([R(U('25CC 301 25CC 300 25CC 308 25CC 302 25CC 304 25CC 30A'), kPriorityText)]);
end;

{ the sign that something is forbidden, on letters and on pictures }
procedure SymbolsIteratorTest_CombiningEnclosingCircleBackslash;
begin
  CheckSymbols([R('A'#$20E0'B'#$20E0'C'#$20E0, kPriorityText),
    R(U('1F6B7 1F6AF 1F6B1 1F51E 1F4F5 1F6AD 1F6AB 1F399 20E0 1F4F8 20E0 1F52B 20E0'), kPriorityEmojiEmoji),
    R('a'#$20E0'b'#$20E0'c'#$20E0, kPriorityText)]);
end;

{ two letters make a flag, one alone does not }
procedure SymbolsIteratorTest_FlagsVsNonFlags;
begin
  CheckSymbols([R(U('1F1FA 1F1F8'), kPriorityEmojiEmoji), R(#$D83C#$DDF8'abc', kPriorityText),
    R(U('1F1FA 1F1F8'), kPriorityEmojiEmoji), R('a'#$D83C#$DDFF, kPriorityText)]);
end;

procedure SymbolsIteratorTest_EmojiVS15;
begin
  CheckSymbols([R('⚓'#$FE0E, kPriorityEmojiTextWithVS), R('⛵', kPriorityEmojiEmoji)]);
end;

{ the character that joins must have a picture on both sides }
procedure SymbolsIteratorTest_EmojiZWSSequences;
begin
  CheckSymbols([
    R(U('1F469 200D 1F469 200D 1F467 200D 1F466 1F469 200D 2764 FE0F 200D 1F48B 200D 1F468'), kPriorityEmojiEmoji),
    R('abcd', kPriorityText), R(U('1F469 200D 1F469'), kPriorityEmojiEmoji), R(#$200D'efgh', kPriorityText)]);
end;

{ families and couples, all as one piece }
procedure SymbolsIteratorTest_AllEmojiZWSSequences;
begin
  CheckSymbols([
    R(U('1F48F 1F469 200D 2764 FE0F 200D 1F48B 200D 1F468 1F468 200D 2764 FE0F 200D 1F48B 200D 1F468 ' +
      '1F469 200D 2764 FE0F 200D 1F48B 200D 1F469 1F491 1F469 200D 2764 FE0F 200D 1F468 1F468 200D ' +
      '2764 FE0F 200D 1F468 1F469 200D 2764 FE0F 200D 1F469 1F46A 1F468 200D 1F469 200D 1F466 1F468 ' +
      '200D 1F469 200D 1F467 1F468 200D 1F469 200D 1F467 200D 1F466 1F468 200D 1F469 200D 1F466 200D ' +
      '1F466 1F468 200D 1F469 200D 1F467 200D 1F467 1F468 200D 1F468 200D 1F466 1F468 200D 1F468 200D ' +
      '1F467 1F468 200D 1F468 200D 1F467 200D 1F466 1F468 200D 1F468 200D 1F466 200D 1F466 1F468 200D ' +
      '1F468 200D 1F467 200D 1F467 1F469 200D 1F469 200D 1F466 1F469 200D 1F469 200D 1F467 1F469 200D ' +
      '1F469 200D 1F467 200D 1F466 1F469 200D 1F469 200D 1F466 200D 1F466 1F469 200D 1F469 200D 1F467 ' +
      '200D 1F467 1F441 200D 1F5E8'), kPriorityEmojiEmoji)]);
end;

{ a color of the skin and then a sex }
procedure SymbolsIteratorTest_ModifierPlusGender;
begin
  CheckSymbols([R('⛹'#$D83C#$DFFB#$200D'♂', kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_TextMemberZwjSequence;
begin
  CheckSymbols([R(U('1F468 200D 2695 FE0F'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_FacepalmCartwheelShrugModifierFemale;
begin
  CheckSymbols([R(U('1F926 200D 2640 1F938 200D 2640 1F937 200D 2640 1F937 1F3FE 200D 2640'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_AesculapiusMaleFemalEmoji;
begin
  CheckSymbols([R('a⚕♀♂', kPriorityText)]);
end;

procedure SymbolsIteratorTest_EyeSpeechBubble;
begin
  CheckSymbols([R(U('1F441 200D 1F5E8'), kPriorityEmojiEmoji)]);
end;

{ a baby with a color of the skin }
procedure SymbolsIteratorTest_Modifier;
begin
  CheckSymbols([R(U('1F476 1F3FF'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_DingbatsMiscSymbolsModifier;
begin
  CheckSymbols([R(U('26F9 1F3FB 270D 1F3FB 270A 1F3FC'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_ExtraZWJPrefix;
begin
  CheckSymbols([R(#$200D, kPriorityText), R(U('1F469 200D 2764 FE0F 200D 1F48B 200D 1F468'), kPriorityEmojiEmoji)]);
end;

{ those that join or choose, without anything that they could join }
procedure SymbolsIteratorTest_StrayZWJAndVS;
begin
  CheckSymbols([R(U('200D FE0E FE0E FE0E 200D 200D'), kPriorityText),
    R(U('1F469 200D 2764 FE0F 200D 1F48B 200D 1F468'), kPriorityEmojiEmoji),
    R(U('200D FE0E FE0E FE0E 200D 200D'), kPriorityText)]);
end;

{ arrows are text }
procedure SymbolsIteratorTest_Arrows;
begin
  CheckSymbols([R('x→←x←↑↓→', kPriorityText)]);
end;

procedure SymbolsIteratorTest_JudgePilot;
begin
  CheckSymbols([
    R(U('1F468 200D 2696 FE0F 1F469 200D 2696 FE0F 1F468 1F3FC 200D 2696 FE0F 1F469 1F3FC 200D 2696 ' +
      'FE0F'), kPriorityEmojiEmoji)]);
end;

{ question marks and exclamation marks are text }
procedure SymbolsIteratorTest_EmojiPunctuationText;
begin
  CheckSymbols([R('⁉⁉⁉⁈⁈⁈', kPriorityText)]);
end;

{ all that Unicode's version 5 of the pictures has added }
procedure SymbolsIteratorTest_Emoji5AdditionsExceptFlags;
begin
  CheckSymbols([
    R(U('1F9D4 1F3FB 1F9D4 1F3FC 1F9D4 1F3FD 1F9D4 1F3FE 1F9D4 1F3FF 1F931 1F931 1F3FB 1F931 1F3FC 1F931 1F3FD ' +
      '1F931 1F3FE 1F931 1F3FF 1F9D9 1F9D9 1F3FB 1F9D9 1F3FC 1F9D9 1F3FD 1F9D9 1F3FE 1F9D9 1F3FF 1F9D9 200D ' +
      '2640 FE0F 1F9D9 1F3FB 200D 2640 FE0F 1F9D9 1F3FC 200D 2640 FE0F 1F9D9 1F3FD 200D 2640 FE0F ' +
      '1F9D9 1F3FE 200D 2640 FE0F 1F9D9 1F3FF 200D 2640 FE0F 1F9D9 200D 2642 FE0F 1F9D9 1F3FB 200D ' +
      '2642 FE0F 1F9D9 1F3FC 200D 2642 FE0F 1F9D9 1F3FD 200D 2642 FE0F 1F9D9 1F3FE 200D 2642 FE0F ' +
      '1F9D9 1F3FF 200D 2642 FE0F 1F9DA 1F9DA 1F3FB 1F9DA 1F3FC 1F9DA 1F3FD 1F9DA 1F3FE 1F9DA 1F3FF 1F9DA ' +
      '200D 2640 FE0F 1F9DA 1F3FB 200D 2640 FE0F 1F9DA 1F3FC 200D 2640 FE0F 1F9DA 1F3FD 200D 2640 ' +
      'FE0F 1F9DA 1F3FE 200D 2640 FE0F 1F9DA 1F3FF 200D 2640 FE0F 1F9DA 200D 2642 FE0F 1F9DA 1F3FB ' +
      '200D 2642 FE0F 1F9DA 1F3FC 200D 2642 FE0F 1F9DA 1F3FD 200D 2642 FE0F 1F9DA 1F3FE 200D 2642 ' +
      'FE0F 1F9DA 1F3FF 200D 2642 FE0F 1F9DB 1F9DB 1F3FB 1F9DB 1F3FC 1F9DB 1F3FD 1F9DB 1F3FE 1F9DB 1F3FF ' +
      '1F9DB 200D 2640 FE0F 1F9DB 1F3FB 200D 2640 FE0F 1F9DB 1F3FC 200D 2640 FE0F 1F9DB 1F3FD 200D ' +
      '2640 FE0F 1F9DB 1F3FE 200D 2640 FE0F 1F9DB 1F3FF 200D 2640 FE0F 1F9DB 200D 2642 FE0F 1F9DB ' +
      '1F3FB 200D 2642 FE0F 1F9DB 1F3FC 200D 2642 FE0F 1F9DB 1F3FD 200D 2642 FE0F 1F9DB 1F3FE 200D ' +
      '2642 FE0F 1F9DB 1F3FF 200D 2642 FE0F 1F9DC 1F9DC 1F3FB 1F9DC 1F3FC 1F9DC 1F3FD 1F9DC 1F3FE 1F9DC ' +
      '1F3FF 1F9DC 200D 2640 FE0F 1F9DC 1F3FB 200D 2640 FE0F 1F9DC 1F3FC 200D 2640 FE0F 1F9DC 1F3FD ' +
      '200D 2640 FE0F 1F9DC 1F3FE 200D 2640 FE0F 1F9DC 1F3FF 200D 2640 FE0F 1F9DC 200D 2642 FE0F ' +
      '1F9DC 1F3FB 200D 2642 FE0F 1F9DC 1F3FC 200D 2642 FE0F 1F9DC 1F3FD 200D 2642 FE0F 1F9DC 1F3FE ' +
      '200D 2642 FE0F 1F9DC 1F3FF 200D 2642 FE0F 1F9DD 1F9DD 1F3FB 1F9DD 1F3FC 1F9DD 1F3FD 1F9DD 1F3FE ' +
      '1F9DD 1F3FF 1F9DD 200D 2640 FE0F 1F9DD 1F3FB 200D 2640 FE0F 1F9DD 1F3FC 200D 2640 FE0F 1F9DD ' +
      '1F3FD 200D 2640 FE0F 1F9DD 1F3FE 200D 2640 FE0F 1F9DD 1F3FF 200D 2640 FE0F 1F9DD 200D 2642 ' +
      'FE0F 1F9DD 1F3FB 200D 2642 FE0F 1F9DD 1F3FC 200D 2642 FE0F 1F9DD 1F3FD 200D 2642 FE0F 1F9DD ' +
      '1F3FE 200D 2642 FE0F 1F9DD 1F3FF 200D 2642 FE0F 1F9DE 1F9DE 200D 2640 FE0F 1F9DE 200D 2642 ' +
      'FE0F 1F9DF 1F9DF 200D 2640 FE0F 1F9DF 200D 2642 FE0F 1F9D6 1F9D6 1F3FB 1F9D6 1F3FC 1F9D6 1F3FD ' +
      '1F9D6 1F3FE 1F9D6 1F3FF 1F9D6 200D 2640 FE0F 1F9D6 1F3FB 200D 2640 FE0F 1F9D6 1F3FC 200D 2640 ' +
      'FE0F 1F9D6 1F3FD 200D 2640 FE0F 1F9D6 1F3FE 200D 2640 FE0F 1F9D6 1F3FF 200D 2640 FE0F 1F9D6 ' +
      '200D 2642 FE0F 1F9D6 1F3FB 200D 2642 FE0F 1F9D6 1F3FC 200D 2642 FE0F 1F9D6 1F3FD 200D 2642 ' +
      'FE0F 1F9D6 1F3FE 200D 2642 FE0F 1F9D6 1F3FF 200D 2642 FE0F 1F9D7 1F9D7 1F3FB 1F9D7 1F3FC 1F9D7 ' +
      '1F3FD 1F9D7 1F3FE 1F9D7 1F3FF 1F9D7 200D 2640 FE0F 1F9D7 1F3FB 200D 2640 FE0F 1F9D7 1F3FC 200D ' +
      '2640 FE0F 1F9D7 1F3FD 200D 2640 FE0F 1F9D7 1F3FE 200D 2640 FE0F 1F9D7 1F3FF 200D 2640 FE0F ' +
      '1F9D7 200D 2642 FE0F 1F9D7 1F3FB 200D 2642 FE0F 1F9D7 1F3FC 200D 2642 FE0F 1F9D7 1F3FD 200D ' +
      '2642 FE0F 1F9D7 1F3FE 200D 2642 FE0F 1F9D7 1F3FF 200D 2642 FE0F 1F9D8 1F9D8 1F3FB 1F9D8 1F3FC ' +
      '1F9D8 1F3FD 1F9D8 1F3FE 1F9D8 1F3FF 1F9D8 200D 2640 FE0F 1F9D8 1F3FB 200D 2640 FE0F 1F9D8 1F3FC ' +
      '200D 2640 FE0F 1F9D8 1F3FD 200D 2640 FE0F 1F9D8 1F3FE 200D 2640 FE0F 1F9D8 1F3FF 200D 2640 ' +
      'FE0F 1F9D8 200D 2642 FE0F 1F9D8 1F3FB 200D 2642 FE0F 1F9D8 1F3FC 200D 2642 FE0F 1F9D8 1F3FD ' +
      '200D 2642 FE0F 1F9D8 1F3FE 200D 2642 FE0F 1F9D8 1F3FF 200D 2642 FE0F 1F91F 1F91F 1F3FB 1F91F ' +
      '1F3FC 1F91F 1F3FD 1F91F 1F3FE 1F91F 1F3FF 1F932 1F932 1F3FB 1F932 1F3FC 1F932 1F3FD 1F932 1F3FE 1F932 ' +
      '1F3FF 1F9E0 1F9E1 1F9E3 1F9E4 1F9E5 1F9E6 1F9E2 1F993 1F992 1F994 1F995 1F996 1F997 1F965 1F966 1F968 ' +
      '1F969 1F96A 1F963 1F96B 1F95F 1F960 1F961 1F967 1F964 1F962 1F6F8 1F6F7 1F94C'), kPriorityEmojiEmoji)]);
end;

{ flags of parts of a country are written with letters that nobody sees }
procedure SymbolsIteratorTest_EmojiSubdivisionFlags;
begin
  CheckSymbols([
    R(U('1F3F4 E0067 E0062 E0077 E006C E0073 E007F 1F3F4 E0067 E0062 E0073 E0063 E0074 E007F 1F3F4'),
      kPriorityEmojiEmoji),
    R(U('E0067 E0062'), kPriorityText)]);
end;

{ the same for version 11 }
procedure SymbolsIteratorTest_Emoji11Additions;
begin
  CheckSymbols([
    R(U('1F970 1F975 1F976 1F973 1F974 1F97A 1F468 200D 1F9B0 1F468 1F3FB 200D 1F9B0 1F468 1F3FC 200D 1F9B0 ' +
      '1F468 1F3FD 200D 1F9B0 1F468 1F3FE 200D 1F9B0 1F468 1F3FF 200D 1F9B0 1F468 200D 1F9B1 1F468 1F3FB ' +
      '200D 1F9B1 1F468 1F3FC 200D 1F9B1 1F468 1F3FD 200D 1F9B1 1F468 1F3FE 200D 1F9B1 1F468 1F3FF 200D ' +
      '1F9B1 1F468 200D 1F9B3 1F468 1F3FB 200D 1F9B3 1F468 1F3FC 200D 1F9B3 1F468 1F3FD 200D 1F9B3 1F468 ' +
      '1F3FE 200D 1F9B3 1F468 1F3FF 200D 1F9B3 1F468 200D 1F9B2 1F468 1F3FB 200D 1F9B2 1F468 1F3FC 200D ' +
      '1F9B2 1F468 1F3FD 200D 1F9B2 1F468 1F3FE 200D 1F9B2 1F468 1F3FF 200D 1F9B2 1F469 200D 1F9B0 1F469 ' +
      '1F3FB 200D 1F9B0 1F469 1F3FC 200D 1F9B0 1F469 1F3FD 200D 1F9B0 1F469 1F3FE 200D 1F9B0 1F469 1F3FF ' +
      '200D 1F9B0 1F469 200D 1F9B1 1F469 1F3FB 200D 1F9B1 1F469 1F3FC 200D 1F9B1 1F469 1F3FD 200D 1F9B1 ' +
      '1F469 1F3FE 200D 1F9B1 1F469 1F3FF 200D 1F9B1 1F469 200D 1F9B3 1F469 1F3FB 200D 1F9B3 1F469 1F3FC ' +
      '200D 1F9B3 1F469 1F3FD 200D 1F9B3 1F469 1F3FE 200D 1F9B3 1F469 1F3FF 200D 1F9B3 1F469 200D 1F9B2 ' +
      '1F469 1F3FB 200D 1F9B2 1F469 1F3FC 200D 1F9B2 1F469 1F3FD 200D 1F9B2 1F469 1F3FE 200D 1F9B2 1F469 ' +
      '1F3FF 200D 1F9B2 1F9B8 1F9B8 1F3FB 1F9B8 1F3FC 1F9B8 1F3FD 1F9B8 1F3FE 1F9B8 1F3FF 1F9B8 200D 2640 ' +
      'FE0F 1F9B8 1F3FB 200D 2640 FE0F 1F9B8 1F3FC 200D 2640 FE0F 1F9B8 1F3FD 200D 2640 FE0F 1F9B8 ' +
      '1F3FE 200D 2640 FE0F 1F9B8 1F3FF 200D 2640 FE0F 1F9B8 200D 2642 FE0F 1F9B8 1F3FB 200D 2642 ' +
      'FE0F 1F9B8 1F3FC 200D 2642 FE0F 1F9B8 1F3FD 200D 2642 FE0F 1F9B8 1F3FE 200D 2642 FE0F 1F9B8 ' +
      '1F3FF 200D 2642 FE0F 1F9B9 1F9B9 1F3FB 1F9B9 1F3FC 1F9B9 1F3FD 1F9B9 1F3FE 1F9B9 1F3FF 1F9B9 200D ' +
      '2640 FE0F 1F9B9 1F3FB 200D 2640 FE0F 1F9B9 1F3FC 200D 2640 FE0F 1F9B9 1F3FD 200D 2640 FE0F ' +
      '1F9B9 1F3FE 200D 2640 FE0F 1F9B9 1F3FF 200D 2640 FE0F 1F9B9 200D 2642 FE0F 1F9B9 1F3FB 200D ' +
      '2642 FE0F 1F9B9 1F3FC 200D 2642 FE0F 1F9B9 1F3FD 200D 2642 FE0F 1F9B9 1F3FE 200D 2642 FE0F ' +
      '1F9B9 1F3FF 200D 2642 FE0F 1F9B5 1F9B5 1F3FB 1F9B5 1F3FC 1F9B5 1F3FD 1F9B5 1F3FE 1F9B5 1F3FF 1F9B6 ' +
      '1F9B6 1F3FB 1F9B6 1F3FC 1F9B6 1F3FD 1F9B6 1F3FE 1F9B6 1F3FF 1F9B4 1F9B7 1F9B0 1F9B1 1F9B3 1F9B2 1F97D ' +
      '1F97C 1F97E 1F97F 1F99D 1F999 1F99B 1F998 1F9A1 1F9A2 1F99A 1F99C 1F99E 1F99F 1F9A0 1F96D 1F96C 1F96F ' +
      '1F9C2 1F96E 1F9C1 1F9ED 1F9F1 1F6F9 1F9F3 1F9E8 1F9E7 1F94E 1F94F 1F94D 1F9FF 1F9E9 1F9F8 1F9F5 1F9F6 ' +
      '1F9EE 1F9FE 1F9F0 1F9F2 1F9EA 1F9EB 1F9EC 1F9F4 1F9F7 1F9F9 1F9FA 1F9FB 1F9FC 1F9FD 1F9EF 1F3F4 200D ' +
      '2620 FE0F'), kPriorityEmojiEmoji)]);
end;

{ and for version 17 }
procedure SymbolsIteratorTest_Emoji17Additions;
begin
  CheckSymbols([R(U('1FAEA 1FAEF 1FAC8 1F9D1 200D 1FA70 1F46F 1F93C 1FACD 1F6D8 1FA8A 1FA8E'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_Emoji17BunnyEars;
begin
  CheckSymbols([R(U('1F468 1F3FB 200D 1F430 200D 1F468 1F3FF'), kPriorityEmojiEmoji)]);
end;

procedure SymbolsIteratorTest_Emoji17Wrestling;
begin
  CheckSymbols([R(U('1F469 1F3FF 200D 1FAEF 200D 1F469 1F3FB'), kPriorityEmojiEmoji)]);
end;

{ a capital stays as it is, and a small letter becomes a small capital }
procedure SmallCapsIteratorTest_UppercaseA;
begin
  CheckSmallCaps([R('A', kSmallCapsSameCase)]);
end;

procedure SmallCapsIteratorTest_LowercaseA;
begin
  CheckSmallCaps([R('a', kSmallCapsUppercaseNeeded)]);
end;

procedure SmallCapsIteratorTest_UppercaseLowercaseA;
begin
  CheckSmallCaps([R('A', kSmallCapsSameCase), R('a', kSmallCapsUppercaseNeeded)]);
end;

{ marks do not divide the capitals }
procedure SmallCapsIteratorTest_UppercasePunctuationMixed;
begin
  CheckSmallCaps([R('AAA??', kSmallCapsSameCase)]);
end;

{ but they do divide the small letters, as they need no change }
procedure SmallCapsIteratorTest_LowercasePunctuationMixed;
begin
  CheckSmallCaps([R('aaa', kSmallCapsUppercaseNeeded), R('===', kSmallCapsSameCase)]);
end;

procedure SmallCapsIteratorTest_LowercasePunctuationInterleaved;
begin
  CheckSmallCaps([R('aaa', kSmallCapsUppercaseNeeded), R('===', kSmallCapsSameCase),
    R('bbb', kSmallCapsUppercaseNeeded)]);
end;

{ a script without capitals needs no change }
procedure SmallCapsIteratorTest_Japanese;
begin
  CheckSmallCaps([R('ほへと', kSmallCapsSameCase)]);
end;

{ Armenian has both }
procedure SmallCapsIteratorTest_Armenian;
begin
  CheckSmallCaps([R('աբգդ', kSmallCapsUppercaseNeeded), R('ԵԶԷԸ', kSmallCapsSameCase)]);
end;

{ the marks belong to their letters }
procedure SmallCapsIteratorTest_CombiningCharacterSequence;
begin
  CheckSmallCaps([R('e'#$0300'u'#$0308, kSmallCapsUppercaseNeeded)]);
end;

{ all of these are Latin and lie on their side }
procedure RunSegmenterTest_LatinPunctuationSideways;
begin
  CheckMixed([R('Abc.;?Xyz', USCRIPT_LATIN, kOrientationRotateSideways, kPriorityText)]);
end;

{ a space alone }
procedure RunSegmenterTest_OneSpace;
begin
  CheckMixed([R(' ', USCRIPT_COMMON, kOrientationRotateSideways, kPriorityText)]);
end;

{ one lies, the other stands }
procedure RunSegmenterTest_ArabicHangul;
begin
  CheckMixed([R(#$0646#$0635, USCRIPT_ARABIC, kOrientationRotateSideways, kPriorityText),
    R('키스의', USCRIPT_HANGUL, kOrientationKeep, kPriorityText)]);
end;

{ pictures take the script of what is before them }
procedure RunSegmenterTest_JapaneseHindiEmojiMix;
begin
  CheckMixed([R('百家姓', USCRIPT_HAN, kOrientationKeep, kPriorityText),
    R('ऋष'#$093F'य'#$094B#$0902, USCRIPT_DEVANAGARI, kOrientationRotateSideways, kPriorityText),
    R(U('1F331 1F332 1F333 1F334'), USCRIPT_DEVANAGARI, kOrientationKeep, kPriorityEmojiEmoji),
    R('百家姓', USCRIPT_HAN, kOrientationKeep, kPriorityText),
    R(U('1F331 1F332'), USCRIPT_HAN, kOrientationKeep, kPriorityEmojiEmoji)]);
end;

procedure RunSegmenterTest_CombiningCircle;
begin
  CheckHorizontal([
    R(U('25CC 301 25CC 300 25CC 308 25CC 302 25CC 304 25CC 30A'), USCRIPT_LATIN, kOrientationKeep, kPriorityText)]);
end;

{ a space lies, though the letters around it stand }
procedure RunSegmenterTest_HangulSpace;
begin
  CheckMixed([R('키스의', USCRIPT_HANGUL, kOrientationKeep, kPriorityText),
    R(' ', USCRIPT_HANGUL, kOrientationRotateSideways, kPriorityText),
    R('고유조건은', USCRIPT_HANGUL, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_TechnicalCommonUpright;
begin
  CheckMixed([R('⌀⌁⌂', USCRIPT_COMMON, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_PunctuationCommonSideways;
begin
  CheckMixed([R('.…¡', USCRIPT_COMMON, kOrientationRotateSideways, kPriorityText)]);
end;

procedure RunSegmenterTest_JapanesePunctuationMixedInside;
begin
  CheckMixed([R('いろはに', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText),
    R('.…¡', USCRIPT_HIRAGANA, kOrientationRotateSideways, kPriorityText),
    R('ほへと', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText)]);
end;

{ in usual lines the marks do not divide anything }
procedure RunSegmenterTest_JapanesePunctuationMixedInsideHorizontal;
begin
  CheckHorizontal([R('いろはに.…¡ほへと', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_PunctuationDevanagariCombining;
begin
  CheckHorizontal([R('क+'#$0947, USCRIPT_DEVANAGARI, kOrientationKeep, kPriorityText)]);
end;

{ pictures and letters take turns }
procedure RunSegmenterTest_EmojiZWJSequences;
begin
  CheckHorizontal([
    R(U('1F469 200D 1F469 200D 1F467 200D 1F466 1F469 200D 2764 FE0F 200D 1F48B 200D 1F468'), USCRIPT_LATIN,
      kOrientationKeep, kPriorityEmojiEmoji),
    R('abcd', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R(U('1F469 200D 1F469'), USCRIPT_LATIN, kOrientationKeep, kPriorityEmojiEmoji),
    R(#$200D#$200D'efg', USCRIPT_LATIN, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_JapaneseLetterlikeEnd;
begin
  CheckMixed([R('いろは', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText),
    R('ℐℒℐℒℐℒℐℒℐℒℐℒℐℒ', USCRIPT_HIRAGANA, kOrientationRotateSideways, kPriorityText)]);
end;

{ capitals and small letters are no reason to divide here }
procedure RunSegmenterTest_JapaneseCase;
begin
  CheckMixed([R('いろは', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText),
    R('aaAA', USCRIPT_LATIN, kOrientationRotateSideways, kPriorityText),
    R('いろは', USCRIPT_HIRAGANA, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_DingbatsMiscSymbolsModifier;
begin
  CheckHorizontal([R(U('26F9 1F3FB 270D 1F3FB 270A 1F3FC'), USCRIPT_COMMON, kOrientationKeep, kPriorityEmojiEmoji)]);
end;

{ three pieces, as the scripts differ }
procedure RunSegmenterTest_ArmenianCyrillicCase;
begin
  CheckHorizontal([R('աբգ', USCRIPT_ARMENIAN, kOrientationKeep, kPriorityText),
    R('αβγ', USCRIPT_GREEK, kOrientationKeep, kPriorityText),
    R('ԱԲԳ', USCRIPT_ARMENIAN, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_EmojiSubdivisionFlags;
begin
  CheckHorizontal([
    R(U('1F3F4 E0067 E0062 E0077 E006C E0073 E007F 1F3F4 E0067 E0062 E0073 E0063 E0074 E007F 1F3F4 E0067 E0062 ' +
      'E0065 E006E E0067 E007F'), USCRIPT_COMMON, kOrientationKeep, kPriorityEmojiEmoji)]);
end;

{ crosses and other signs are text, though some could be pictures }
procedure RunSegmenterTest_NonEmojiPresentationSymbols;
begin
  CheckHorizontal([R('☦☪☸✝✡☧☨☩☫☬♰♱✟✠', USCRIPT_COMMON, kOrientationKeep, kPriorityText)]);
end;

{ the brackets belong to the Chinese text in them }
procedure RunSegmenterTest_CJKBracketsAfterLatinLetter;
begin
  CheckHorizontal([R('A', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R('「国」', USCRIPT_HAN, kOrientationKeep, kPriorityText)]);
end;

{ one kind of bracket within the other }
procedure RunSegmenterTest_CJKBracketsAfterLatinParenthesis;
begin
  CheckHorizontal([R('A(', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R('「国」', USCRIPT_HAN, kOrientationKeep, kPriorityText), R(')', USCRIPT_LATIN, kOrientationKeep, kPriorityText)]);
end;

procedure RunSegmenterTest_CJKBracketsWithLatinParenthesisInside;
begin
  CheckHorizontal([R('A', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R('「国(', USCRIPT_HAN, kOrientationKeep, kPriorityText), R('A', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R(')」', USCRIPT_HAN, kOrientationKeep, kPriorityText)]);
end;

{ one bracket more than are closed }
procedure RunSegmenterTest_CJKBracketsAfterUnmatchingLatinParenthesis;
begin
  CheckHorizontal([R('A((', USCRIPT_LATIN, kOrientationKeep, kPriorityText),
    R('「国」', USCRIPT_HAN, kOrientationKeep, kPriorityText), R(')', USCRIPT_LATIN, kOrientationKeep, kPriorityText)]);
end;

{ nothing at all }
procedure ScriptRunIteratorTest_Empty;
var Scripts: TScriptRunIterator; Limit: LongInt; Script: UScriptCode;
begin
  Scripts := TScriptRunIterator.Create(SV(kNothing));
  EXPECT_FALSE(Scripts.Consume(Limit, Script));
end;

{ the marks can be Latin, so all of it is }
procedure ScriptRunIteratorTest_CombiningCircle;
begin
  CheckScript([R(U('25CC 301 25CC 300 25CC 308 25CC 302 25CC 304 25CC 30A'), USCRIPT_LATIN)]);
end;

{ next to Hiragana or Katakana all of these become Hiragana }
procedure JapaneseMixedScriptTest_Data;
const
  kHiragana = 'か';
  kKatakana = 'カ';
  kMixed: array[0..5] of WideChar = ('あ', 'ア', #$30FC, #$303C, #$3003, #$3001);
  kScripts: array[0..5] of UScriptCode = (USCRIPT_HIRAGANA, USCRIPT_HIRAGANA, USCRIPT_HIRAGANA, USCRIPT_HAN,
    USCRIPT_BOPOMOFO, USCRIPT_BOPOMOFO);
var I: LongInt; S: UnicodeString;
begin
  { each of these alone, and then before and behind both kinds of letters }
  for I := 0 to High(kMixed) do
  begin
    S := kMixed[I];
    CheckScript([R(S, kScripts[I])]);
    CheckScript([R(kHiragana + S, USCRIPT_HIRAGANA)]);
    CheckScript([R(S + kHiragana, USCRIPT_HIRAGANA)]);
    CheckScript([R(kKatakana + S, USCRIPT_HIRAGANA)]);
    CheckScript([R(S + kKatakana, USCRIPT_HIRAGANA)]);
    CheckScript([R(kHiragana + S + kKatakana, USCRIPT_HIRAGANA)]);
    CheckScript([R(kKatakana + S + kHiragana, USCRIPT_HIRAGANA)]);
  end;
end;

{ the character that is used by the most scripts, and how many they are }
function MaximumScriptExtensions(out Character: LongInt): LongInt;
var C, Count: LongInt;
begin
  Result := 0;
  Character := 0;
  for C := 0 to $10FFFF do
  begin
    Count := Length(uscript_getScriptExtensions(C));
    if Count <= Result then Continue;
    Result := Count;
    Character := C;
  end;
end;

{ the list must have room for all of them, and one more }
procedure ScriptRunIteratorTest_MaxUnicodeScriptExtensions;
var C: LongInt;
begin
  EXPECT_TRUE(MaximumScriptExtensions(C) <= kMaxScriptCount - 1);
end;

procedure ScriptRunIteratorICUDataTest_ICUDataGetScriptsReturnsAllExtensions;
var C, Most: LongInt; Data: TScriptData; List: TScriptList;
begin
  Data := TScriptData.Create;
  Most := MaximumScriptExtensions(C);
  Data.GetScripts(C, List);
  EXPECT_TRUE(List.Count >= Most);
  Data.Free;
end;

{ what is common names at most one more script }
procedure ScriptRunIteratorICUDataTest_CommonHaveNoMoreThanOneExtension;
var C, Wrong: LongInt; Data: TScriptData; List: TScriptList;
begin
  Data := TScriptData.Create;
  Wrong := 0;
  for C := 0 to $10FFFF do
  begin
    Data.GetScripts(C, List);
    { the first is common itself }
    if (List.Items[0] = USCRIPT_COMMON) and (List.Count > 2) then Inc(Wrong);
  end;
  EXPECT_EQ(0, Wrong);
  Data.Free;
end;

{ none of them finds anything in an empty text }
procedure RunSegmenterTest_Empty;
var Pieces: TRunSegmenter; Orientations: TOrientationIterator; Symbols: TSymbolsIterator; Caps: TSmallCapsIterator;
  Range: TRunSegmenterRange; Limit: LongInt; Orientation: TRenderOrientation; Priority: TFontFallbackPriority;
  Behavior: TSmallCapsBehavior;
begin
  Pieces := TRunSegmenter.Create(SV(kNothing), kFontVerticalMixed);
  EXPECT_FALSE(Pieces.Consume(Range));
  Orientations := TOrientationIterator.Create(SV(kNothing));
  EXPECT_FALSE(Orientations.Consume(Limit, Orientation));
  Symbols := TSymbolsIterator.Create(SV(kNothing));
  EXPECT_FALSE(Symbols.Consume(Limit, Priority));
  Caps := TSmallCapsIterator.Create(SV(kNothing));
  EXPECT_FALSE(Caps.Consume(Limit, Behavior));
end;

procedure RegisterTests;
begin
  TEST('ScriptRunIteratorTest', 'Whitespace', ScriptRunIteratorTest_Whitespace);
  TEST('ScriptRunIteratorTest', 'Common', ScriptRunIteratorTest_Common);
  TEST('ScriptRunIteratorTest', 'Latin', ScriptRunIteratorTest_Latin);
  TEST('ScriptRunIteratorTest', 'Chinese', ScriptRunIteratorTest_Chinese);
  TEST('ScriptRunIteratorTest', 'UnbalancedParens1', ScriptRunIteratorTest_UnbalancedParens1);
  TEST('ScriptRunIteratorTest', 'UnbalancedParens2', ScriptRunIteratorTest_UnbalancedParens2);
  TEST('ScriptRunIteratorTest', 'LatinHan', ScriptRunIteratorTest_LatinHan);
  TEST('ScriptRunIteratorTest', 'HanLatin', ScriptRunIteratorTest_HanLatin);
  TEST('ScriptRunIteratorTest', 'ParenEmptyParen', ScriptRunIteratorTest_ParenEmptyParen);
  TEST('ScriptRunIteratorTest', 'ParenChineseParen', ScriptRunIteratorTest_ParenChineseParen);
  TEST('ScriptRunIteratorTest', 'ParenLatinParen', ScriptRunIteratorTest_ParenLatinParen);
  TEST('ScriptRunIteratorTest', 'LatinParenChineseParen', ScriptRunIteratorTest_LatinParenChineseParen);
  TEST('ScriptRunIteratorTest', 'ParenChineseParenLatin', ScriptRunIteratorTest_ParenChineseParenLatin);
  TEST('ScriptRunIteratorTest', 'QuoteParenChineseParenLatinQuote',
    ScriptRunIteratorTest_QuoteParenChineseParenLatinQuote);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens1', ScriptRunIteratorTest_CJKConsecutiveParens1);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens2', ScriptRunIteratorTest_CJKConsecutiveParens2);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens3', ScriptRunIteratorTest_CJKConsecutiveParens3);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens4', ScriptRunIteratorTest_CJKConsecutiveParens4);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens5', ScriptRunIteratorTest_CJKConsecutiveParens5);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens6', ScriptRunIteratorTest_CJKConsecutiveParens6);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens7', ScriptRunIteratorTest_CJKConsecutiveParens7);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens8', ScriptRunIteratorTest_CJKConsecutiveParens8);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens9', ScriptRunIteratorTest_CJKConsecutiveParens9);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParens10', ScriptRunIteratorTest_CJKConsecutiveParens10);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParensLatin1', ScriptRunIteratorTest_CJKConsecutiveParensLatin1);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParensLatin2', ScriptRunIteratorTest_CJKConsecutiveParensLatin2);
  TEST('ScriptRunIteratorTest', 'CJKConsecutiveParensLatin3', ScriptRunIteratorTest_CJKConsecutiveParensLatin3);
  TEST('ScriptRunIteratorTest', 'EmojiCommon', ScriptRunIteratorTest_EmojiCommon);
  TEST('ScriptRunIteratorTest', 'UnmatchedClose', ScriptRunIteratorTest_UnmatchedClose);
  TEST('ScriptRunIteratorTest', 'Match32Brackets', ScriptRunIteratorTest_Match32Brackets);
  TEST('ScriptRunIteratorTest', 'Match32MostRecentBrackets', ScriptRunIteratorTest_Match32MostRecentBrackets);
  TEST('ScriptRunIteratorTest', 'ExtensionsPreferLeadingContext', ScriptRunIteratorTest_ExtensionsPreferLeadingContext);
  TEST('ScriptRunIteratorTest', 'ExtensionsMatchTrailingContext', ScriptRunIteratorTest_ExtensionsMatchTrailingContext);
  TEST('ScriptRunIteratorTest', 'ExtensionsRetainFirstPriorityScript',
    ScriptRunIteratorTest_ExtensionsRetainFirstPriorityScript);
  TEST('ScriptRunIteratorTest', 'ExtensionsParens', ScriptRunIteratorTest_ExtensionsParens);
  TEST('ScriptRunIteratorTest', 'ExtensionsParens2', ScriptRunIteratorTest_ExtensionsParens2);
  TEST('ScriptRunIteratorTest', 'CommonWithPriority', ScriptRunIteratorTest_CommonWithPriority);
  TEST('ScriptRunIteratorTest', 'CommonWithPriority2', ScriptRunIteratorTest_CommonWithPriority2);
  TEST('ScriptRunIteratorTest', 'CommonWithPriority3', ScriptRunIteratorTest_CommonWithPriority3);
  TEST('ScriptRunIteratorTest', 'LatinDottedCircleUdatta', ScriptRunIteratorTest_LatinDottedCircleUdatta);
  TEST('ScriptRunIteratorTest', 'HanDottedCircleUdatta', ScriptRunIteratorTest_HanDottedCircleUdatta);
  TEST('ScriptRunIteratorTest', 'LatinTatweelFathatan', ScriptRunIteratorTest_LatinTatweelFathatan);
  TEST('ScriptRunIteratorTest', 'SyriacTatweelFathatan', ScriptRunIteratorTest_SyriacTatweelFathatan);
  TEST('ScriptRunIteratorTest', 'HanUdatta', ScriptRunIteratorTest_HanUdatta);
  TEST('ScriptRunIteratorTest', 'HanSpaceUdatta', ScriptRunIteratorTest_HanSpaceUdatta);
  TEST('ScriptRunIteratorTest', 'Hangul', ScriptRunIteratorTest_Hangul);
  TEST('ScriptRunIteratorTest', 'HiraganaMixedPunctuation', ScriptRunIteratorTest_HiraganaMixedPunctuation);
  TEST('ScriptRunIteratorTest', 'MockHanInheritedGL', ScriptRunIteratorTest_MockHanInheritedGL);
  TEST('ScriptRunIteratorTest', 'MockHanCommonInheritedGL', ScriptRunIteratorTest_MockHanCommonInheritedGL);
  TEST('ScriptRunIteratorTest', 'MockLeadingInherited', ScriptRunIteratorTest_MockLeadingInherited);
  TEST('ScriptRunIteratorTest', 'MockLeadingInherited2', ScriptRunIteratorTest_MockLeadingInherited2);
  TEST('ScriptRunIteratorTest', 'LeadingInheritedHan', ScriptRunIteratorTest_LeadingInheritedHan);
  TEST('ScriptRunIteratorTest', 'LeadingInheritedHan2', ScriptRunIteratorTest_LeadingInheritedHan2);
  TEST('ScriptRunIteratorTest', 'OddLatinString', ScriptRunIteratorTest_OddLatinString);
  TEST('ScriptRunIteratorTest', 'CommonMalayalam', ScriptRunIteratorTest_CommonMalayalam);
  TEST('OrientationIteratorTest', 'OneCharLatin', OrientationIteratorTest_OneCharLatin);
  TEST('OrientationIteratorTest', 'OneAceOfSpades', OrientationIteratorTest_OneAceOfSpades);
  TEST('OrientationIteratorTest', 'CombiningCircle', OrientationIteratorTest_CombiningCircle);
  TEST('OrientationIteratorTest', 'OneEthiopicSyllable', OrientationIteratorTest_OneEthiopicSyllable);
  TEST('OrientationIteratorTest', 'JapaneseLetterlikeEnd', OrientationIteratorTest_JapaneseLetterlikeEnd);
  TEST('OrientationIteratorTest', 'LetterlikeJapaneseEnd', OrientationIteratorTest_LetterlikeJapaneseEnd);
  TEST('OrientationIteratorTest', 'OneCharJapanese', OrientationIteratorTest_OneCharJapanese);
  TEST('OrientationIteratorTest', 'Japanese', OrientationIteratorTest_Japanese);
  TEST('OrientationIteratorTest', 'IVS', OrientationIteratorTest_IVS);
  TEST('OrientationIteratorTest', 'MarkAtFirstCharRotated', OrientationIteratorTest_MarkAtFirstCharRotated);
  TEST('OrientationIteratorTest', 'MarkAtFirstCharUpright', OrientationIteratorTest_MarkAtFirstCharUpright);
  TEST('OrientationIteratorTest', 'MarksAtFirstCharUpright', OrientationIteratorTest_MarksAtFirstCharUpright);
  TEST('OrientationIteratorTest', 'MarksAtFirstCharUprightThenBase',
    OrientationIteratorTest_MarksAtFirstCharUprightThenBase);
  TEST('OrientationIteratorTest', 'JapaneseLatinMixedInside', OrientationIteratorTest_JapaneseLatinMixedInside);
  TEST('OrientationIteratorTest', 'PunctuationJapanese', OrientationIteratorTest_PunctuationJapanese);
  TEST('OrientationIteratorTest', 'JapaneseLatinMixedOutside', OrientationIteratorTest_JapaneseLatinMixedOutside);
  TEST('OrientationIteratorTest', 'JapaneseMahjonggMixed', OrientationIteratorTest_JapaneseMahjonggMixed);
  TEST('SymbolsIteratorTest', 'Space', SymbolsIteratorTest_Space);
  TEST('SymbolsIteratorTest', 'Latin', SymbolsIteratorTest_Latin);
  TEST('SymbolsIteratorTest', 'BMPEmoji', SymbolsIteratorTest_BMPEmoji);
  TEST('SymbolsIteratorTest', 'LatinColorEmojiTextEmoji', SymbolsIteratorTest_LatinColorEmojiTextEmoji);
  TEST('SymbolsIteratorTest', 'IgnoreVSInMath', SymbolsIteratorTest_IgnoreVSInMath);
  TEST('SymbolsIteratorTest', 'IgnoreVS15InText', SymbolsIteratorTest_IgnoreVS15InText);
  TEST('SymbolsIteratorTest', 'IgnoreVS16InText', SymbolsIteratorTest_IgnoreVS16InText);
  TEST('SymbolsIteratorTest', 'AllHexValuesText', SymbolsIteratorTest_AllHexValuesText);
  TEST('SymbolsIteratorTest', 'NumbersAndHashNormalAndEmoji', SymbolsIteratorTest_NumbersAndHashNormalAndEmoji);
  TEST('SymbolsIteratorTest', 'VS16onDigits', SymbolsIteratorTest_VS16onDigits);
  TEST('SymbolsIteratorTest', 'VS15onDigits', SymbolsIteratorTest_VS15onDigits);
  TEST('SymbolsIteratorTest', 'EmojiVS15AndVS16', SymbolsIteratorTest_EmojiVS15AndVS16);
  TEST('SymbolsIteratorTest', 'EmojiVSSplitStartsWithText', SymbolsIteratorTest_EmojiVSSplitStartsWithText);
  TEST('SymbolsIteratorTest', 'EmojiVSSplitStartsWithEmoji', SymbolsIteratorTest_EmojiVSSplitStartsWithEmoji);
  TEST('SymbolsIteratorTest', 'EmojiVSSplitWithExcessiveVS', SymbolsIteratorTest_EmojiVSSplitWithExcessiveVS);
  TEST('SymbolsIteratorTest', 'EmojiAndTextVSSplit', SymbolsIteratorTest_EmojiAndTextVSSplit);
  TEST('SymbolsIteratorTest', 'EmojiTextVSSplit', SymbolsIteratorTest_EmojiTextVSSplit);
  TEST('SymbolsIteratorTest', 'ZWJWithVS', SymbolsIteratorTest_ZWJWithVS);
  TEST('SymbolsIteratorTest', 'MultipleMisplacedVS', SymbolsIteratorTest_MultipleMisplacedVS);
  TEST('SymbolsIteratorTest', 'SingleFlag', SymbolsIteratorTest_SingleFlag);
  TEST('SymbolsIteratorTest', 'CombiningCircle', SymbolsIteratorTest_CombiningCircle);
  TEST('SymbolsIteratorTest', 'CombiningEnclosingCircleBackslash',
    SymbolsIteratorTest_CombiningEnclosingCircleBackslash);
  TEST('SymbolsIteratorTest', 'FlagsVsNonFlags', SymbolsIteratorTest_FlagsVsNonFlags);
  TEST('SymbolsIteratorTest', 'EmojiVS15', SymbolsIteratorTest_EmojiVS15);
  TEST('SymbolsIteratorTest', 'EmojiZWSSequences', SymbolsIteratorTest_EmojiZWSSequences);
  TEST('SymbolsIteratorTest', 'AllEmojiZWSSequences', SymbolsIteratorTest_AllEmojiZWSSequences);
  TEST('SymbolsIteratorTest', 'ModifierPlusGender', SymbolsIteratorTest_ModifierPlusGender);
  TEST('SymbolsIteratorTest', 'TextMemberZwjSequence', SymbolsIteratorTest_TextMemberZwjSequence);
  TEST('SymbolsIteratorTest', 'FacepalmCartwheelShrugModifierFemale',
    SymbolsIteratorTest_FacepalmCartwheelShrugModifierFemale);
  TEST('SymbolsIteratorTest', 'AesculapiusMaleFemalEmoji', SymbolsIteratorTest_AesculapiusMaleFemalEmoji);
  TEST('SymbolsIteratorTest', 'EyeSpeechBubble', SymbolsIteratorTest_EyeSpeechBubble);
  TEST('SymbolsIteratorTest', 'Modifier', SymbolsIteratorTest_Modifier);
  TEST('SymbolsIteratorTest', 'DingbatsMiscSymbolsModifier', SymbolsIteratorTest_DingbatsMiscSymbolsModifier);
  TEST('SymbolsIteratorTest', 'ExtraZWJPrefix', SymbolsIteratorTest_ExtraZWJPrefix);
  TEST('SymbolsIteratorTest', 'StrayZWJAndVS', SymbolsIteratorTest_StrayZWJAndVS);
  TEST('SymbolsIteratorTest', 'Arrows', SymbolsIteratorTest_Arrows);
  TEST('SymbolsIteratorTest', 'JudgePilot', SymbolsIteratorTest_JudgePilot);
  TEST('SymbolsIteratorTest', 'EmojiPunctuationText', SymbolsIteratorTest_EmojiPunctuationText);
  TEST('SymbolsIteratorTest', 'Emoji5AdditionsExceptFlags', SymbolsIteratorTest_Emoji5AdditionsExceptFlags);
  TEST('SymbolsIteratorTest', 'EmojiSubdivisionFlags', SymbolsIteratorTest_EmojiSubdivisionFlags);
  TEST('SymbolsIteratorTest', 'Emoji11Additions', SymbolsIteratorTest_Emoji11Additions);
  TEST('SymbolsIteratorTest', 'Emoji17Additions', SymbolsIteratorTest_Emoji17Additions);
  TEST('SymbolsIteratorTest', 'Emoji17BunnyEars', SymbolsIteratorTest_Emoji17BunnyEars);
  TEST('SymbolsIteratorTest', 'Emoji17Wrestling', SymbolsIteratorTest_Emoji17Wrestling);
  TEST('SmallCapsIteratorTest', 'UppercaseA', SmallCapsIteratorTest_UppercaseA);
  TEST('SmallCapsIteratorTest', 'LowercaseA', SmallCapsIteratorTest_LowercaseA);
  TEST('SmallCapsIteratorTest', 'UppercaseLowercaseA', SmallCapsIteratorTest_UppercaseLowercaseA);
  TEST('SmallCapsIteratorTest', 'UppercasePunctuationMixed', SmallCapsIteratorTest_UppercasePunctuationMixed);
  TEST('SmallCapsIteratorTest', 'LowercasePunctuationMixed', SmallCapsIteratorTest_LowercasePunctuationMixed);
  TEST('SmallCapsIteratorTest', 'LowercasePunctuationInterleaved',
    SmallCapsIteratorTest_LowercasePunctuationInterleaved);
  TEST('SmallCapsIteratorTest', 'Japanese', SmallCapsIteratorTest_Japanese);
  TEST('SmallCapsIteratorTest', 'Armenian', SmallCapsIteratorTest_Armenian);
  TEST('SmallCapsIteratorTest', 'CombiningCharacterSequence', SmallCapsIteratorTest_CombiningCharacterSequence);
  TEST('RunSegmenterTest', 'LatinPunctuationSideways', RunSegmenterTest_LatinPunctuationSideways);
  TEST('RunSegmenterTest', 'OneSpace', RunSegmenterTest_OneSpace);
  TEST('RunSegmenterTest', 'ArabicHangul', RunSegmenterTest_ArabicHangul);
  TEST('RunSegmenterTest', 'JapaneseHindiEmojiMix', RunSegmenterTest_JapaneseHindiEmojiMix);
  TEST('RunSegmenterTest', 'CombiningCircle', RunSegmenterTest_CombiningCircle);
  TEST('RunSegmenterTest', 'HangulSpace', RunSegmenterTest_HangulSpace);
  TEST('RunSegmenterTest', 'TechnicalCommonUpright', RunSegmenterTest_TechnicalCommonUpright);
  TEST('RunSegmenterTest', 'PunctuationCommonSideways', RunSegmenterTest_PunctuationCommonSideways);
  TEST('RunSegmenterTest', 'JapanesePunctuationMixedInside', RunSegmenterTest_JapanesePunctuationMixedInside);
  TEST('RunSegmenterTest', 'JapanesePunctuationMixedInsideHorizontal',
    RunSegmenterTest_JapanesePunctuationMixedInsideHorizontal);
  TEST('RunSegmenterTest', 'PunctuationDevanagariCombining', RunSegmenterTest_PunctuationDevanagariCombining);
  TEST('RunSegmenterTest', 'EmojiZWJSequences', RunSegmenterTest_EmojiZWJSequences);
  TEST('RunSegmenterTest', 'JapaneseLetterlikeEnd', RunSegmenterTest_JapaneseLetterlikeEnd);
  TEST('RunSegmenterTest', 'JapaneseCase', RunSegmenterTest_JapaneseCase);
  TEST('RunSegmenterTest', 'DingbatsMiscSymbolsModifier', RunSegmenterTest_DingbatsMiscSymbolsModifier);
  TEST('RunSegmenterTest', 'ArmenianCyrillicCase', RunSegmenterTest_ArmenianCyrillicCase);
  TEST('RunSegmenterTest', 'EmojiSubdivisionFlags', RunSegmenterTest_EmojiSubdivisionFlags);
  TEST('RunSegmenterTest', 'NonEmojiPresentationSymbols', RunSegmenterTest_NonEmojiPresentationSymbols);
  TEST('RunSegmenterTest', 'CJKBracketsAfterLatinLetter', RunSegmenterTest_CJKBracketsAfterLatinLetter);
  TEST('RunSegmenterTest', 'CJKBracketsAfterLatinParenthesis', RunSegmenterTest_CJKBracketsAfterLatinParenthesis);
  TEST('RunSegmenterTest', 'CJKBracketsWithLatinParenthesisInside',
    RunSegmenterTest_CJKBracketsWithLatinParenthesisInside);
  TEST('RunSegmenterTest', 'CJKBracketsAfterUnmatchingLatinParenthesis',
    RunSegmenterTest_CJKBracketsAfterUnmatchingLatinParenthesis);
  TEST('ScriptRunIteratorTest', 'Empty', ScriptRunIteratorTest_Empty);
  TEST('ScriptRunIteratorTest', 'CombiningCircle', ScriptRunIteratorTest_CombiningCircle);
  TEST('JapaneseMixedScriptTest', 'Data', JapaneseMixedScriptTest_Data);
  TEST('ScriptRunIteratorTest', 'MaxUnicodeScriptExtensions', ScriptRunIteratorTest_MaxUnicodeScriptExtensions);
  TEST('ScriptRunIteratorICUDataTest', 'ICUDataGetScriptsReturnsAllExtensions',
    ScriptRunIteratorICUDataTest_ICUDataGetScriptsReturnsAllExtensions);
  TEST('ScriptRunIteratorICUDataTest', 'CommonHaveNoMoreThanOneExtension',
    ScriptRunIteratorICUDataTest_CommonHaveNoMoreThanOneExtension);
  TEST('RunSegmenterTest', 'Empty', RunSegmenterTest_Empty);
end;

end.
