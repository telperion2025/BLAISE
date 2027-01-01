{ character_unittest - tests of blink.character. After Chromium 150's
  third_party/blink/renderer/platform/text/character_test.cc. Copyright 2014 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE.

  Left out: CjkIdeographOrSymbolCollisions and
  CjkIdeographOrSymbolArrayOrRangeCollisions, which test a table that
  tools/characterdata.pas reads. }
unit character_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.utf_string_conversion_utils, base.strings.string_view, icu.uchar, icu.uscript,
  blink.character, blink.text_direction, blink.justification_opportunity, blaise.testing;

type
  TIsProc = function(C: UChar32): Boolean;

procedure All(Wanted: Boolean; Is_: TIsProc; const Characters: array of UChar32);
var C: UChar32;
begin
  for C in Characters do EXPECT_TRUE(Is_(C) = Wanted, 'U+' + IntToHex(C, 4));
end;

{ both ends and the middle are such, and unless it is said what is before and after them is not }
procedure CheckCjkRange(First, Last: UChar32; Before: Boolean = True; After: Boolean = True);
begin
  if Before then All(False, IsCjkIdeographOrSymbol, [First - 1]);
  All(True, IsCjkIdeographOrSymbol, [First, (First + Last) div 2, Last]);
  if After then All(False, IsCjkIdeographOrSymbol, [Last + 1]);
end;

{ one unit, or two for a character beyond the first 65536 }
function Utf16(C: UChar32): UnicodeString;
begin
  Result := '';
  WriteUnicodeCharacter(C, Result);
end;

{ what Is_ says of all characters. Tests of all count as one check }
procedure CheckEach(Is_: TIsProc);
var C, Wrong: UChar32;
begin
  Wrong := -1;
  for C := 0 to $10FFFE do
    if not Is_(C) then
      Wrong := C;
  EXPECT_TRUE(Wrong < 0, 'U+' + IntToHex(Wrong, 4));
end;

{ the quick questions must agree with the exact ones, and with the tables of
  ICU }
function IsConsistent(C: UChar32): Boolean;
begin
  Result := (not IsEmojiEmojiDefault(C) or IsCjkIdeographOrSymbol(C))
    and (IsBlockCjkSymbolsAndPunctuation(C) = (ublock_getCode(C) = UBLOCK_CJK_SYMBOLS_AND_PUNCTUATION))
    and (IsBlockHalfwidthAndFullwidthForms(C) = (ublock_getCode(C) = UBLOCK_HALFWIDTH_AND_FULLWIDTH_FORMS))
    and (IsEastAsianWidthFullwidth(C) = (u_eastAsianWidth(C) = TEastAsianWidth.Fullwidth))
    and (MayNeedEastAsianSpacing(C) or (GetEastAsianSpacingType(C) <> TEastAsianSpacingType.kWide))
    and (MaybeHanKerningOpenOrCloseFast(C) or not (MaybeHanKerningOpen(C) or MaybeHanKerningClose(C)));
  { the quick look may be wrong only on the safe side }
  if IsBidiControl(C) or (u_charDirection(C) in [TCharDirection.RightToLeft, TCharDirection.RightToLeftArabic]) then
    Result := Result and MaybeBidiRtl(SV(Utf16(C)));
end;

procedure CharacterTest_Derived;
begin
  CheckEach(IsConsistent);
end;

{ which quotation marks, dots and brackets can be moved together in Chinese and
  Japanese }
procedure CharacterTest_HanKerning;

  procedure Check(C: UChar32; Wanted: THanKerningCharType);
  begin
    EXPECT_TRUE(GetHanKerningCharType(C) = Wanted, 'U+' + IntToHex(C, 4));
  end;

begin
  Check($201C, THanKerningCharType.kOpenQuote);
  Check($201D, THanKerningCharType.kCloseQuote);
  Check($00B7, THanKerningCharType.kMiddle);
  Check($3000, THanKerningCharType.kMiddle);
  Check($FF0C, THanKerningCharType.kDot);
  Check($3008, THanKerningCharType.kOpen);
  Check($FF5F, THanKerningCharType.kOpen);
  Check($3009, THanKerningCharType.kClose);
  Check($FF60, THanKerningCharType.kClose);
  Check($0028, THanKerningCharType.kOpenNarrow);
  Check($FF62, THanKerningCharType.kOpenNarrow);
  Check($0029, THanKerningCharType.kCloseNarrow);
  Check($FF63, THanKerningCharType.kCloseNarrow);
end;

{ the upper bits must not be cut off }
procedure CharacterTest_Truncation;
const kBase = $90000;
begin
  { only the lower bits are those of a space }
  All(False, TreatAsSpace, [kBase + $20, kBase + $A0]);
  All(False, TreatAsZeroWidthSpace, [kBase + $200C, kBase + $200D]);
  All(False, TreatAsZeroWidthSpaceInComplexScript, [kBase + $12, kBase + $FFFC]);
  All(False, IsNormalizedCanvasSpaceCharacter, [kBase + $A, kBase + $9]);
end;

{ numbers that will never be characters: one block, and the last two of each
  plane }
procedure CharacterTest_IsNonCharacter;
var I: LongInt;
begin
  for I := $FDD0 to $FDEF do All(True, IsNonCharacter, [I]);
  All(False, IsNonCharacter, [$FDCF, $FDF0]);
  for I := 0 to 15 do
  begin
    All(True, IsNonCharacter, [I shl 16 + $FFFE, I shl 16 + $FFFF]);
    All(False, IsNonCharacter, [I shl 16 + $FFFD, I shl 16 + $10000]);
  end;
end;

{ some signs are turned in vertical text and some are not }
procedure CharacterTest_TransformedIsUprightInMixedVertical;
var C: UChar32;
begin
  for C := 0 to $10FFFF do
    if u_verticalOrientation(C) = TVerticalOrientation.TransformedUpright then
      All(True, IsUprightInMixedVertical, [C]);
end;

{ mathematical signs that stand upright, compared with a list }
function IsVerticalMathAsListed(C: UChar32): Boolean;
var Inline_: Boolean;
begin
  case C of
    { these are stretched sidewards }
    $3D, $5E..$5F, $7E, $AF, $2C6..$2C7, $2C9, $2CD, $2DC, $2F7, $302, $332, $203E, $20D0..$20D1, $20D6..$20D7,
    $20E1, $2190, $2192, $2194, $2198..$2199, $219C..$219E, $21A0, $21A2..$21A4, $21A6, $21A9..$21AD, $21B4,
    $21B9, $21BC..$21BD, $21C0..$21C1, $21C4, $21C6..$21C7, $21C9, $21CB..$21CC, $21D0, $21D2, $21D4,
    $21DA..$21DD, $21E0, $21E2, $21E4..$21E6, $21E8, $21F0, $21F6, $21FD..$21FF, $23B4..$23B5, $23DC..$23E1,
    $2500, $27F5..$27FF, $290C..$2910, $294E, $2950, $2952..$2953, $2956..$2957, $295A..$295B, $295E..$295F,
    $2B45..$2B46, $FE35..$FE38,
    { and these Arabic ones too }
    $1EEF0..$1EEF1: Inline_ := True;
  else
    Inline_ := False;
  end;
  Result := IsVerticalMathCharacter(C) <> Inline_;
end;

procedure CharacterTest_IsVerticalMathCharacter;
begin
  CheckEach(IsVerticalMathAsListed);
end;

{ parts of emoji, and their neighbours that are none }
procedure CharacterTest_EmojiComponents;
begin
  All(False, IsEmojiComponent, [$22, $2B, $29, $40, $200C, $200E, $20E2, $20E4, $FE0E, $FE1A, $1F1E5, $1F200, $1F3FA,
    $1F400, $1F9AF, $1F9B4, $E001F, $E0080]);
  All(True, IsEmojiComponent, [$23, $2A, $30, $39, $200D, $20E3, $FE0F, $1F1E6, $1F1FF, $1F3FB, $1F3FF, $1F9B0, $1F9B3,
    $E0020, $E007F]);
end;

{ the quick question may say yes too often, but never no }
function IsLegalShortcut(C: UChar32): Boolean;
begin
  Result := MaybeEmojiPresentation(C) or not IsEmojiPresentationCategory(GetEmojiSegmentationCategory(C));
end;

procedure CharacterTest_MaybeEmojiPresentationNoIllegalShortcut;
begin
  CheckEach(IsLegalShortcut);
end;

{ one character of each kind }
procedure CharacterTest_TestEastAsianSpacingPropertySampling;
begin
  EXPECT_TRUE(GetEastAsianSpacingType($00B5) = TEastAsianSpacingType.kNarrow);
  EXPECT_TRUE(GetEastAsianSpacingType($3030) = TEastAsianSpacingType.kOther);
  EXPECT_TRUE(GetEastAsianSpacingType($11F43) = TEastAsianSpacingType.kConditional);
  EXPECT_TRUE(GetEastAsianSpacingType($1B155) = TEastAsianSpacingType.kWide);
end;

{ by the rules of https://www.unicode.org/reports/tr59/#data }
function SpacingTypeByRule(C: UChar32): TEastAsianSpacingType;
const
  kScripts: array[0..8] of UScriptCode = (USCRIPT_BOPOMOFO, USCRIPT_HAN, USCRIPT_HANGUL, USCRIPT_HIRAGANA,
    USCRIPT_KATAKANA, USCRIPT_KHITAN_SMALL_SCRIPT, USCRIPT_NUSHU, USCRIPT_TANGUT, USCRIPT_YI);
  kLettersMarksDigits = [TCharCategory.UppercaseLetter, TCharCategory.LowercaseLetter, TCharCategory.TitlecaseLetter,
    TCharCategory.ModifierLetter, TCharCategory.OtherLetter, TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.CombiningSpacingMark, TCharCategory.DecimalDigitNumber];
  kNever = [TCharCategory.DashPunctuation, TCharCategory.StartPunctuation, TCharCategory.EndPunctuation,
    TCharCategory.ConnectorPunctuation, TCharCategory.OtherPunctuation, TCharCategory.InitialPunctuation,
    TCharCategory.FinalPunctuation, TCharCategory.OtherNumber, TCharCategory.MathSymbol, TCharCategory.CurrencySymbol,
    TCharCategory.OtherSymbol];
var Script: UScriptCode; IsOwn, IsExtended: Boolean; Width: TEastAsianWidth; Category: TCharCategory;
begin
  Category := u_charType(C);
  Width := u_eastAsianWidth(C);
  IsOwn := False;
  IsExtended := False;
  { does it belong to one of the scripts, alone or among others? }
  for Script in kScripts do
  begin
    IsOwn := IsOwn or (uscript_getScript(C) = Script);
    IsExtended := IsExtended or uscript_hasScript(C, Script);
  end;
  if (C = $3013) or ((Width <> TEastAsianWidth.Halfwidth) and not (Category in kNever)
    and (IsOwn or IsExtended and not (Width in [TEastAsianWidth.Neutral, TEastAsianWidth.Narrow]))) then
    Exit(TEastAsianSpacingType.kWide);
  if Width in [TEastAsianWidth.Fullwidth, TEastAsianWidth.Halfwidth, TEastAsianWidth.Wide] then
    Exit(TEastAsianSpacingType.kOther);
  if Category in kLettersMarksDigits then Exit(TEastAsianSpacingType.kNarrow);
  if Category = TCharCategory.OtherPunctuation then
    case C of
      { these are left out, and nothing is added next to them }
      $22, $27, $2A, $2F, $B7, $2020, $2021, $2026: ;
    else
      Exit(TEastAsianSpacingType.kConditional);
    end;
  Result := TEastAsianSpacingType.kOther;
end;

{ characters that do not exist yet do not matter }
function FollowsSpacingRule(C: UChar32): Boolean;
begin
  Result := (u_charType(C) = TCharCategory.Unassigned) or (GetEastAsianSpacingType(C) = SpacingTypeByRule(C));
end;

procedure CharacterTest_TestEastAsianSpacingPropertyRule;
begin
  CheckEach(FollowsSpacingRule);
end;

procedure CharacterTest_ExpansionOpportunityEmoji;
{ a, one picture made of two, z: there is room on both sides of it }
const kText: UnicodeString = 'a'#$D83D#$DE35#$200D#$D83D#$DCAB'z';
var Direction: TTextDirection; Context: TJustificationContext;
begin
  for Direction in TTextDirection do
  begin
    Context := TJustificationContext.Create;
    EXPECT_EQ(2, Context.CountOpportunities(kJustifyAuto, SV(kText), Direction));
    EXPECT_FALSE(Context.IsAfterOpportunity);
  end;
end;

{ which characters can have the marks for emphasis that are used in East Asia }
procedure CanReceiveTextEmphasisTest_ToLowerWithoutOffset;
begin
  All(True, CanReceiveTextEmphasis, [$30, $61, $4EBA, $D55C]);
  { what is between words, and punctuation }
  All(False, CanReceiveTextEmphasis, [$1361, $10100, $10101, $1039F, $0F0B, $0F0C, $28, $5D, $21, $20, $FF0C]);
  { but not all, nor what is the same in another width }
  All(True, CanReceiveTextEmphasis, [$23, $25, $26, $40, $A7, $B6, $0609, $060A, $066A, $2030, $2031, $204A, $204B,
    $2053, $303D, $FE5F, $FE60, $FE6A, $FE6B, $FF03, $FF05, $FF06, $FF20]);
end;

{ the blocks of Chinese characters, at their ends and in the middle }
procedure CharacterTest_TestIsCjkIdeograph;
begin
  CheckCjkRange($4E00, $9FFF, False);
  CheckCjkRange($3400, $4DBF, False, False);
  CheckCjkRange($2E80, $2FDF);
  CheckCjkRange($31C0, $31EF, False);
  CheckCjkRange($F900, $FAFF);
  CheckCjkRange($20000, $2A6DF, True, False);
  CheckCjkRange($2A700, $2B81F, False, False);
  CheckCjkRange($2F800, $2FA1F, False, False);
end;

{ signs that are as wide as a Chinese character }
procedure CharacterTest_TestIsCjkIdeographOrSymbol;
begin
  All(True, IsCjkIdeographOrSymbol, [$2C7, $2CA, $2CB, $2D9, $2020, $2021, $2030, $203B, $203C, $2042, $2047, $2048,
    $2049, $2051, $20DD, $20DE, $2100, $2103, $2105, $2109, $210A, $2113, $2116, $2121, $212B, $213B, $2150, $2151,
    $2152]);
  CheckCjkRange($2156, $215A);
  CheckCjkRange($2160, $216B);
  CheckCjkRange($2170, $217B);
  All(True, IsCjkIdeographOrSymbol, [$217F, $2189, $2307, $2312]);
  All(False, IsCjkIdeographOrSymbol, [$23BD]);
  All(True, IsCjkIdeographOrSymbol, [$23BE, $23C4, $23CC]);
  All(False, IsCjkIdeographOrSymbol, [$23CD]);
  All(True, IsCjkIdeographOrSymbol, [$23CE, $2423]);
  CheckCjkRange($2460, $2492);
  CheckCjkRange($249C, $24FF);
  All(True, IsCjkIdeographOrSymbol, [$25A0, $25A1, $25A2, $25AA, $25AB, $25B1, $25B2, $25B3, $25B6, $25B7, $25BC,
    $25BD, $25C0, $25C1, $25C6, $25C7, $25C9, $25CB, $25CC]);
  CheckCjkRange($25CE, $25D3);
  CheckCjkRange($25E2, $25E6);
  All(True, IsCjkIdeographOrSymbol, [$25EF]);
  CheckCjkRange($2600, $2603);
  All(True, IsCjkIdeographOrSymbol, [$2605, $2606, $260E, $2616, $2617, $2640, $2642]);
  CheckCjkRange($2660, $266F);
  CheckCjkRange($2672, $267D);
  All(True, IsCjkIdeographOrSymbol, [$26A0, $26BD, $26BE, $2713, $271A, $273F, $2740, $2756]);
  CheckCjkRange($2763, $2764);
  CheckCjkRange($2776, $277F);
  All(True, IsCjkIdeographOrSymbol, [$2B1A]);
  CheckCjkRange($2FF0, $302D);
  All(True, IsCjkIdeographOrSymbol, [$3031, $312F]);
  All(False, IsCjkIdeographOrSymbol, [$3130, $318F]);
  All(True, IsCjkIdeographOrSymbol, [$3190, $319F, $31BF]);
  All(False, IsCjkIdeographOrSymbol, [$31FF]);
  All(True, IsCjkIdeographOrSymbol, [$3200, $3300, $33FF]);
  CheckCjkRange($F860, $F862);
  CheckCjkRange($FE30, $FE6F);
  All(True, IsCjkIdeographOrSymbol, [$FE10, $FE11, $FE12, $FE19]);
  All(False, IsCjkIdeographOrSymbol, [$FF0D, $FF1B, $FF1C, $FF1E]);
  CheckCjkRange($FF00, $FFEF);
  All(True, IsCjkIdeographOrSymbol, [$1F100]);
  CheckCjkRange($1F110, $1F129);
  CheckCjkRange($1F130, $1F149);
  CheckCjkRange($1F150, $1F169);
  CheckCjkRange($1F170, $1F189);
  CheckCjkRange($1F1E6, $1F6FF);
end;

{ a line under the text has gaps for letters that reach below it, but not in
  East Asian scripts }
procedure CharacterTest_CanTextDecorationSkipInk;
begin
  All(True, CanTextDecorationSkipInk, [$61]);
  All(False, CanTextDecorationSkipInk, [$1100, $3041, $31A0, $4E01, $AC00, $20000]);
end;

{ signs that are pictures only if somebody asks for it }
procedure CharacterTest_TestEmojiTextDefault;
begin
  All(True, IsEmojiTextDefault, [$0023, $2744, $1F6F3]);
  All(False, IsEmojiTextDefault, [$41, $2713, $1F9C0, $26BD, $26BE]);
end;

{ signs that are pictures unless somebody asks for something else }
procedure CharacterTest_TestEmojiEmojiDefault;
begin
  All(True, IsEmojiEmojiDefault, [$231A, $1F191, $1F19A, $1F9C0, $1F48F, $1F491, $1F46A]);
  All(False, IsEmojiEmojiDefault, [$41, $1F202]);
end;

{ these came with a later version of Unicode }
procedure CharacterTest_EmojificationV11;
begin
  All(True, IsEmojiTextDefault, [$265F, $267E]);
end;

{ pictures of people, which can have a colour of the skin }
procedure CharacterTest_TestEmojiModifierBase;
begin
  All(True, IsEmojiModifierBase, [$261D, $1F470, $1F478, $1F918]);
  All(False, IsEmojiModifierBase, [$41, $1F47D]);
end;

procedure CharacterTest_TestEmoji40Data;
begin
  All(True, IsEmojiEmojiDefault, [$1F32F, $1F57A, $1F919, $1F926]);
  All(True, IsEmojiModifierBase, [$1F574, $1F6CC, $1F919, $1F926, $1F933]);
end;

{ numbers that are kept free for pictures to come }
procedure CharacterTest_EmojiReserved;
begin
  All(True, IsEmoji, [$1FAEF]);
  All(True, IsEmojiReserved, [$1FFFD]);
end;

procedure CharacterTest_LineBreakAndQuoteNotEmoji;
begin
  All(False, IsEmojiTextDefault, [$A, $22]);
end;

{ signs that say in which direction the text goes, and cannot be seen }
procedure CharacterTest_IsBidiControl;
begin
  All(True, IsBidiControl, [$202A, $202B, $202D, $202E, $202C, $2066, $2067, $2068, $2069, $200E, $200F, $061C]);
  All(False, IsBidiControl, [$41, $30, $05D0]);
end;

procedure CharacterTest_ExtendedPictographic;
begin
  All(False, IsExtendedPictographic, [$00A8]);
  All(True, IsExtendedPictographic, [$00A9]);
  All(False, IsExtendedPictographic, [$00AA, $3298]);
  All(True, IsExtendedPictographic, [$3299]);
  All(False, IsExtendedPictographic, [$329A]);
end;

{ a character with a selector behind it, that asks for a certain form }
procedure CharacterTest_TestIsStandardizedVariationSequence;
begin
  EXPECT_TRUE(IsStandardizedVariationSequence($2293, $FE00));
  EXPECT_TRUE(IsStandardizedVariationSequence($8279, $FE00));
  EXPECT_TRUE(IsStandardizedVariationSequence($8279, $FE01));
  EXPECT_FALSE(IsStandardizedVariationSequence($8279, $E0100));
  EXPECT_FALSE(IsStandardizedVariationSequence($8279, $FE03));
end;

{ FE0F asks for the picture and FE0E for the sign }
procedure CharacterTest_TestIsEmojiVariationSequence;
begin
  EXPECT_TRUE(IsEmojiVariationSequence($1FAE8, $FE0F));
  EXPECT_TRUE(IsEmojiVariationSequence($0030, $FE0E));
  EXPECT_FALSE(IsEmojiVariationSequence($1FAF0, $FE00));
  EXPECT_FALSE(IsEmojiVariationSequence($0041, $FE0F));
end;

{ forms of Chinese characters have selectors of their own }
procedure CharacterTest_TestIsIdeographicVariationSequence;
begin
  EXPECT_TRUE(IsIdeographicVariationSequence($8279, $E0100));
  EXPECT_TRUE(IsIdeographicVariationSequence($8279, $E01EF));
  EXPECT_TRUE(IsIdeographicVariationSequence($9038, $E0101));
  EXPECT_TRUE(IsIdeographicVariationSequence($9038, $E01EF));
  EXPECT_FALSE(IsIdeographicVariationSequence($9038, $FE00));
  EXPECT_FALSE(IsIdeographicVariationSequence($0041, $E0100));
end;

procedure RegisterTests;
begin
  TEST('CharacterTest', 'Derived', CharacterTest_Derived);
  TEST('CharacterTest', 'HanKerning', CharacterTest_HanKerning);
  TEST('CharacterTest', 'Truncation', CharacterTest_Truncation);
  TEST('CharacterTest', 'IsNonCharacter', CharacterTest_IsNonCharacter);
  TEST('CharacterTest', 'TransformedIsUprightInMixedVertical', CharacterTest_TransformedIsUprightInMixedVertical);
  TEST('CharacterTest', 'IsVerticalMathCharacter', CharacterTest_IsVerticalMathCharacter);
  TEST('CharacterTest', 'EmojiComponents', CharacterTest_EmojiComponents);
  TEST('CharacterTest', 'MaybeEmojiPresentationNoIllegalShortcut',
    CharacterTest_MaybeEmojiPresentationNoIllegalShortcut);
  TEST('CharacterTest', 'TestEastAsianSpacingPropertySampling', CharacterTest_TestEastAsianSpacingPropertySampling);
  TEST('CharacterTest', 'TestEastAsianSpacingPropertyRule', CharacterTest_TestEastAsianSpacingPropertyRule);
  TEST('CharacterTest', 'ExpansionOpportunityEmoji', CharacterTest_ExpansionOpportunityEmoji);
  TEST('CanReceiveTextEmphasisTest', 'ToLowerWithoutOffset', CanReceiveTextEmphasisTest_ToLowerWithoutOffset);
  TEST('CharacterTest', 'TestIsCjkIdeograph', CharacterTest_TestIsCjkIdeograph);
  TEST('CharacterTest', 'TestIsCjkIdeographOrSymbol', CharacterTest_TestIsCjkIdeographOrSymbol);
  TEST('CharacterTest', 'CanTextDecorationSkipInk', CharacterTest_CanTextDecorationSkipInk);
  TEST('CharacterTest', 'TestEmojiTextDefault', CharacterTest_TestEmojiTextDefault);
  TEST('CharacterTest', 'TestEmojiEmojiDefault', CharacterTest_TestEmojiEmojiDefault);
  TEST('CharacterTest', 'EmojificationV11', CharacterTest_EmojificationV11);
  TEST('CharacterTest', 'TestEmojiModifierBase', CharacterTest_TestEmojiModifierBase);
  TEST('CharacterTest', 'TestEmoji40Data', CharacterTest_TestEmoji40Data);
  TEST('CharacterTest', 'EmojiReserved', CharacterTest_EmojiReserved);
  TEST('CharacterTest', 'LineBreakAndQuoteNotEmoji', CharacterTest_LineBreakAndQuoteNotEmoji);
  TEST('CharacterTest', 'IsBidiControl', CharacterTest_IsBidiControl);
  TEST('CharacterTest', 'ExtendedPictographic', CharacterTest_ExtendedPictographic);
  TEST('CharacterTest', 'TestIsStandardizedVariationSequence', CharacterTest_TestIsStandardizedVariationSequence);
  TEST('CharacterTest', 'TestIsEmojiVariationSequence', CharacterTest_TestIsEmojiVariationSequence);
  TEST('CharacterTest', 'TestIsIdeographicVariationSequence', CharacterTest_TestIsIdeographicVariationSequence);
end;

end.
