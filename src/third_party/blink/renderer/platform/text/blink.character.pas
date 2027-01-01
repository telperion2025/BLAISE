{ blink.character - what a character is to Blink. After Chromium 150's
  third_party/blink/renderer/platform/text/character.cc, character_emoji.cc,
  character_variation_sequences.cc, emoji_segmentation_category.h and what
  belongs to them. Copyright (C) 2013 Google Inc., 2014-2025 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. The table is made by tools/characters.sh.

  What is different here:
  - FullwidthVariant and FullSizeKanaVariant are missing: they are for values
    of text-transform that are off in Chromium 150. }
unit blink.character;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.strings.utf_string_conversion_utils, base.strings.string_view, icu.uscript;

const
  { names from wtf/text/character_names.h }
  kLineFeedCharacter = $0A;
  kFormFeedCharacter = $0C;
  kCarriageReturnCharacter = $0D;
  kTabCharacter = $09;
  kSpaceCharacter = $20;
  kNoBreakSpaceCharacter = $A0;
  kSoftHyphenCharacter = $AD;
  kCombiningAcuteAccentCharacter = $301;
  kZeroWidthSpaceCharacter = $200B;
  kZeroWidthNonJoinerCharacter = $200C;
  kZeroWidthJoinerCharacter = $200D;
  kHyphenCharacter = $2010;
  kHyphenMinusCharacter = $2D;
  kHorizontalEllipsisCharacter = $2026;
  kLineSeparatorCharacter = $2028;
  kParagraphSeparatorCharacter = $2029;
  kNarrowNoBreakSpaceCharacter = $202F;
  kWordJoinerCharacter = $2060;
  kCombiningEnclosingCircleBackslashCharacter = $20E0;
  kCombiningEnclosingKeycapCharacter = $20E3;
  kIdeographicSpaceCharacter = $3000;
  kVariationSelector15Character = $FE0E;
  kVariationSelector16Character = $FE0F;
  kZeroWidthNoBreakSpaceCharacter = $FEFF;
  kObjectReplacementCharacter = $FFFC;

type
  { kinds of punctuation in Chinese and Japanese, whose empty halves can be left
    out when two meet }
  THanKerningCharType = (kOther, kOpen, kClose, kMiddle, kOpenNarrow, kCloseNarrow, kDot, kColon, kSemicolon,
    kOpenQuote, kCloseQuote, kInvalid);

  { between letters of the West and those of the East some room is added }
  TEastAsianSpacingType = (kOther, kNarrow, kConditional, kWide);

  { what the scanner of blink.symbols_iterator sees }
  TEmojiSegmentationCategory = (EMOJI, EMOJI_TEXT_PRESENTATION, EMOJI_EMOJI_PRESENTATION, EMOJI_MODIFIER_BASE,
    EMOJI_MODIFIER, EMOJI_VS_BASE, REGIONAL_INDICATOR, KEYCAP_BASE, COMBINING_ENCLOSING_KEYCAP,
    COMBINING_ENCLOSING_CIRCLE_BACKSLASH, ZWJ, VS15, VS16, TAG_BASE, TAG_SEQUENCE, TAG_TERM, kMaxCategory,
    kInvalidCacheEntry);

function IsBlockCjkSymbolsAndPunctuation(C: UChar32): Boolean; inline;
function IsBlockHalfwidthAndFullwidthForms(C: UChar32): Boolean; inline;
{ a mark that is put on or around the character before it }
function IsGcMark(C: UChar32): Boolean;
function IsEastAsianWidthFullwidth(C: UChar32): Boolean;
function IsUnicodeVariationSelector(C: UChar32): Boolean; inline;
function IsUnicodeEmojiVariationSelector(C: UChar32): Boolean; inline;
{ what is spaced and lined up as Chinese and Japanese are }
function IsCjkIdeographOrSymbol(C: UChar32): Boolean;
{ and is no mark }
function IsCjkIdeographOrSymbolBase(C: UChar32): Boolean;
function IsIdeographic(C: UChar32): Boolean; inline;
function IsHangul(C: UChar32): Boolean;
function IsPotentialCustomElementNameChar(C: UChar32): Boolean;
{ it stands upright in vertical text with text-orientation: mixed }
function IsUprightInMixedVertical(C: UChar32): Boolean; inline;
function IsBidiControl(C: UChar32): Boolean;
{ whether it may be written from right to left, or make others so }
function MaybeBidiRtl(C: UChar32): Boolean; overload; inline;
function MaybeBidiRtl(const Text: TStringView16): Boolean; overload;

function GetHanKerningCharType(C: UChar32): THanKerningCharType; inline;
function GetEastAsianSpacingType(C: UChar32): TEastAsianSpacingType; inline;
function MaybeHanKerningOpenOrCloseFast(C: UChar32): Boolean; inline;
function MaybeHanKerningOpen(C: UChar32): Boolean;
function MaybeHanKerningClose(C: UChar32): Boolean;
function MaybeHanKerningMiddle(C: UChar32): Boolean;
function MayNeedEastAsianSpacing(C: UChar32): Boolean;

{ several in a row count as one, where white-space says so }
function IsCollapsibleSpace(C: WideChar): Boolean; inline;
function IsOtherSpaceSeparator(C: UChar32): Boolean; inline;
function TreatAsSpace(C: UChar32): Boolean; inline;
function TreatAsZeroWidthSpace(C: UChar32): Boolean;
function TreatAsZeroWidthSpaceInComplexScript(C: UChar32): Boolean;
function TreatAsZeroWidthSpaceInComplexScriptLegacy(C: UChar32): Boolean;
function IsDefaultIgnorable(C: UChar32): Boolean;
{ an underline leaves room for it }
function CanTextDecorationSkipInk(C: UChar32): Boolean;
function CanReceiveTextEmphasis(C: UChar32): Boolean;
function IsGraphemeExtended(C: UChar32): Boolean; inline;

function IsEmoji(C: UChar32): Boolean; inline;
function IsEmojiReserved(C: UChar32): Boolean;
function IsEmojiIncludingReserved(C: UChar32): Boolean;
function IsEmojiTextDefault(C: UChar32): Boolean;
function IsEmojiEmojiDefault(C: UChar32): Boolean; inline;
function IsEmojiModifierBase(C: UChar32): Boolean; inline;
function IsEmojiKeycapBase(C: UChar32): Boolean; inline;
function IsRegionalIndicator(C: UChar32): Boolean; inline;
function IsEmojiModifier(C: UChar32): Boolean; inline;
function IsEmojiTagSequence(C: UChar32): Boolean; inline;
function IsEmojiComponent(C: UChar32): Boolean; inline;
function IsExtendedPictographic(C: UChar32): Boolean; inline;
{ a quick test, True for some others too }
function MaybeEmojiPresentation(C: UChar32): Boolean;
function GetEmojiSegmentationCategory(C: UChar32): TEmojiSegmentationCategory;
function IsEmojiPresentationCategory(Category: TEmojiSegmentationCategory): Boolean;

{ the selector VS asks for a known form of C }
function IsStandardizedVariationSequence(C, VS: UChar32): Boolean;
function IsEmojiVariationSequence(C, VS: UChar32): Boolean;
function IsIdeographicVariationSequence(C, VS: UChar32): Boolean;
function IsVariationSequence(C, VS: UChar32): Boolean;

function IsNormalizedCanvasSpaceCharacter(C: UChar32): Boolean; inline;
function IsCommonOrInheritedScript(C: UChar32): Boolean;
function IsPrivateUse(C: UChar32): Boolean;
function IsNonCharacter(C: UChar32): Boolean; inline;
function HasLikelyScript(C: UChar32): Boolean;
function GetScriptBasedOnUnicodeBlock(C: UChar32): UScriptCode;
{ its letters hang together }
function IsCursiveScript(C: UChar32): Boolean;
function IsModernGeorgianUppercase(C: UChar32): Boolean; inline;
function LowercaseModernGeorgianUppercase(C: UChar32): UChar32; inline;
{ a sign of mathematics that is stretched upwards }
function IsVerticalMathCharacter(C: UChar32): Boolean;

const
  { for these pairs of characters blink.text_break_iterator has the answer in a
    table }
  kFastLineBreakMinChar = $21;
  kFastLineBreakMaxChar = $FF;

{ may a line end between them; both in that range }
function GetFastLineBreak(A, B: WideChar): Boolean; inline;

implementation

uses icu.uchar;

{$I blink.character_data.inc}

const
  { one property has one bit, and those with several values have some bits
    further up }
  kPropertyCjkIdeographOrSymbol = 1;
  kPropertyPotentialCustomElementNameChar = 2;
  kPropertyBidiControl = 4;
  kPropertyHangul = 8;

function GetProperty(C: UChar32): LongWord; inline;
begin
  { what is no character has no properties }
  if (C < 0) or (C > $10FFFF) then Exit(0);
  { a table in two steps: pages of 64 characters, and many pages are the same }
  Result := CharacterValues[CharacterIndex[C shr 6] * 64 + C and 63];
end;

function IsBlockCjkSymbolsAndPunctuation(C: UChar32): Boolean;
begin
  Result := (C >= $3000) and (C <= $303F);
end;

function IsBlockHalfwidthAndFullwidthForms(C: UChar32): Boolean;
begin
  Result := (C >= $FF00) and (C <= $FFEF);
end;

function IsGcMark(C: UChar32): Boolean;
begin
  Result := u_charType(C) in [TCharCategory.NonSpacingMark, TCharCategory.EnclosingMark,
    TCharCategory.CombiningSpacingMark];
end;

function IsEastAsianWidthFullwidth(C: UChar32): Boolean;
begin
  Result := (C = kIdeographicSpaceCharacter) or
    { the space of the East is as wide as its letters }
    (IsBlockHalfwidthAndFullwidthForms(C) and (u_eastAsianWidth(C) = TEastAsianWidth.Fullwidth));
end;

function IsUnicodeVariationSelector(C: UChar32): Boolean;
begin
  { those of Mongolian, the general ones, and those of ideographs }
  Result := ((C >= $180B) and (C <= $180D)) or ((C >= $FE00) and (C <= $FE0F)) or ((C >= $E0100) and (C <= $E01EF));
end;

function IsUnicodeEmojiVariationSelector(C: UChar32): Boolean;
begin
  Result := (C = kVariationSelector15Character) or (C = kVariationSelector16Character);
end;

function IsCjkIdeographOrSymbol(C: UChar32): Boolean;
begin
  { none are below, so most text needs no table }
  Result := (C >= $2C7) and (GetProperty(C) and kPropertyCjkIdeographOrSymbol <> 0);
end;

function IsCjkIdeographOrSymbolBase(C: UChar32): Boolean;
begin
  { marks and signs that belong to another letter are not }
  Result := IsCjkIdeographOrSymbol(C) and not (u_charType(C) in [TCharCategory.NonSpacingMark,
    TCharCategory.EnclosingMark, TCharCategory.CombiningSpacingMark, TCharCategory.ModifierLetter,
    TCharCategory.ModifierSymbol]);
end;

function IsIdeographic(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.Ideographic);
end;

function IsHangul(C: UChar32): Boolean;
begin
  Result := (C >= $1100) and (GetProperty(C) and kPropertyHangul <> 0);
end;

function IsPotentialCustomElementNameChar(C: UChar32): Boolean;
begin
  Result := GetProperty(C) and kPropertyPotentialCustomElementNameChar <> 0;
end;

function IsUprightInMixedVertical(C: UChar32): Boolean;
begin
  { those that are only sometimes turned count as upright }
  Result := u_verticalOrientation(C) <> TVerticalOrientation.Rotated;
end;

function IsBidiControl(C: UChar32): Boolean;
begin
  Result := GetProperty(C) and kPropertyBidiControl <> 0;
end;

function MaybeBidiRtl(C: UChar32): Boolean;
begin
  { not punctuation, the Chinese, Japanese and Korean scripts, and surrogates }
  Result := (C >= $590) and (C <> kZeroWidthSpaceCharacter) and not ((C >= $2010) and (C <= $2029)) and
    not ((C >= $206A) and (C <= $D7FF)) and not ((C >= $FF00) and (C <= $FFFF)) and
    not ((C >= $1AFF0) and (C <= $1B16F)) and not ((C >= $20000) and (C <= $323AF));
end;

function MaybeBidiRtl(const Text: TStringView16): Boolean;
var I: SizeInt;
begin
  { a surrogate counts as one that may be }
  for I := 0 to Text.Len - 1 do
    if MaybeBidiRtl(Ord(Text.Data[I])) then Exit(True);
  Result := False;
end;

function GetHanKerningCharType(C: UChar32): THanKerningCharType;
begin
  { four bits }
  Result := THanKerningCharType(GetProperty(C) shr 4 and 15);
end;

function GetEastAsianSpacingType(C: UChar32): TEastAsianSpacingType;
begin
  { two bits }
  Result := TEastAsianSpacingType(GetProperty(C) shr 8 and 3);
end;

function MaybeHanKerningOpenOrCloseFast(C: UChar32): Boolean;
begin
  { all of them are in these two blocks }
  Result := ((C >= $2018) and (C <= $301F)) or ((C >= $FF08) and (C <= $FF60));
end;

function MaybeHanKerningOpen(C: UChar32): Boolean;
begin
  Result := MaybeHanKerningOpenOrCloseFast(C) and
    (GetHanKerningCharType(C) in [THanKerningCharType.kOpen, THanKerningCharType.kOpenQuote]);
end;

function MaybeHanKerningClose(C: UChar32): Boolean;
begin
  Result := MaybeHanKerningOpenOrCloseFast(C) and
    (GetHanKerningCharType(C) in [THanKerningCharType.kClose, THanKerningCharType.kCloseQuote]);
end;

function MaybeHanKerningMiddle(C: UChar32): Boolean;
begin
  Result := GetHanKerningCharType(C) = THanKerningCharType.kMiddle;
end;

function MayNeedEastAsianSpacing(C: UChar32): Boolean;
begin
  { most text has none of them }
  Result := (C >= $2C7) and (C <> kObjectReplacementCharacter) and not ((C >= $1200) and (C <= $3004));
end;

function IsCollapsibleSpace(C: WideChar): Boolean;
begin
  Result := (C = ' ') or (C = #10) or (C = #9) or (C = #13);
end;

function IsOtherSpaceSeparator(C: UChar32): Boolean;
begin
  { white-space treats this one apart }
  Result := C = kIdeographicSpaceCharacter;
end;

function TreatAsSpace(C: UChar32): Boolean;
begin
  { a space that does not break is shown as a space too }
  Result := (C = kSpaceCharacter) or (C = kTabCharacter) or (C = kLineFeedCharacter) or (C = kNoBreakSpaceCharacter);
end;

function TreatAsZeroWidthSpace(C: UChar32): Boolean;
begin
  { the joiners are used up when shaping is done }
  Result := TreatAsZeroWidthSpaceInComplexScript(C) or (C = kZeroWidthNonJoinerCharacter) or
    (C = kZeroWidthJoinerCharacter);
end;

function TreatAsZeroWidthSpaceInComplexScript(C: UChar32): Boolean;
begin
  { what is not to be seen, and what is no text }
  Result := (C = kFormFeedCharacter) or (C = kCarriageReturnCharacter) or (C = kObjectReplacementCharacter) or
    IsDefaultIgnorable(C);
end;

function TreatAsZeroWidthSpaceInComplexScriptLegacy(C: UChar32): Boolean;
begin
  { as it was in older versions, for text without shaping }
  Result := (C = kFormFeedCharacter) or (C = kCarriageReturnCharacter) or (C = kSoftHyphenCharacter) or
    (C = kZeroWidthSpaceCharacter) or ((C >= $200E) and (C <= $200F)) or ((C >= $202A) and (C <= $202E)) or
    (C = kZeroWidthNoBreakSpaceCharacter) or (C = kObjectReplacementCharacter);
end;

function IsDefaultIgnorable(C: UChar32): Boolean;
begin
  { below U+0100 there is only one }
  if C < $100 then Result := C = kSoftHyphenCharacter
  else Result := u_hasBinaryProperty(C, TBinaryProperty.DefaultIgnorableCodePoint);
end;

function CanTextDecorationSkipInk(C: UChar32): Boolean;
begin
  { an underline goes through these, or it would be hard to see }
  if (C = Ord('/')) or (C = Ord('\')) or (C = Ord('_')) or IsCjkIdeographOrSymbol(C) then Exit(False);
  case ublock_getCode(C) of
    { Korean letters have ink everywhere }
    UBLOCK_HANGUL_JAMO, UBLOCK_HANGUL_COMPATIBILITY_JAMO, UBLOCK_HANGUL_SYLLABLES, UBLOCK_HANGUL_JAMO_EXTENDED_A,
      UBLOCK_HANGUL_JAMO_EXTENDED_B, UBLOCK_LINEAR_B_IDEOGRAMS: Result := False;
    else Result := True;
  end;
end;

function CanReceiveTextEmphasis(C: UChar32): Boolean;
var Category: TCharCategory;
begin
  { the marks beside letters that stress a word, in East Asian text }
  Category := u_charType(C);
  { what shows nothing }
  if Category in [TCharCategory.SpaceSeparator, TCharCategory.LineSeparator, TCharCategory.ParagraphSeparator,
    TCharCategory.Unassigned, TCharCategory.ControlChar, TCharCategory.FormatChar] then Exit(False);
  case C of
    { what divides words in Ethiopic, Aegean, Ugaritic and Tibetan }
    $1361, $10100, $10101, $1039F, $F0B, $F0C: Exit(False);
    { the punctuation that css-text-decor-4 makes exceptions of }
    $23, $25, $26, $40, $A7, $B6, $609, $60A, $66A, $2030, $2031, $204A, $204B, $2053, $303D, $FE5F, $FE60, $FE6A,
      $FE6B, $FF03, $FF05, $FF06, $FF20: Exit(True);
  end;
  { all other punctuation gets none }
  Result := not (Category in [TCharCategory.DashPunctuation, TCharCategory.StartPunctuation,
    TCharCategory.EndPunctuation, TCharCategory.ConnectorPunctuation, TCharCategory.OtherPunctuation,
    TCharCategory.InitialPunctuation, TCharCategory.FinalPunctuation]);
end;

function IsGraphemeExtended(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.GraphemeExtend);
end;

function IsEmoji(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.Emoji);
end;

function IsEmojiReserved(C: UChar32): Boolean;
begin
  { a place that Unicode keeps for later pictures }
  Result := (u_charType(C) = TCharCategory.Unassigned) and IsExtendedPictographic(C);
end;

function IsEmojiIncludingReserved(C: UChar32): Boolean;
begin
  Result := IsEmoji(C) or IsEmojiReserved(C);
end;

function IsEmojiTextDefault(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.Emoji) and
    { it is shown as text, unless a selector asks for a picture }
    not u_hasBinaryProperty(C, TBinaryProperty.EmojiPresentation);
end;

function IsEmojiEmojiDefault(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.EmojiPresentation);
end;

function IsEmojiModifierBase(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.EmojiModifierBase);
end;

function IsEmojiKeycapBase(C: UChar32): Boolean;
begin
  { 0 to 9, # and * become keys }
  Result := ((C >= Ord('0')) and (C <= Ord('9'))) or (C = Ord('#')) or (C = Ord('*'));
end;

function IsRegionalIndicator(C: UChar32): Boolean;
begin
  { two of them are the flag of a country }
  Result := (C >= $1F1E6) and (C <= $1F1FF);
end;

function IsEmojiModifier(C: UChar32): Boolean;
begin
  { the five colors of skin }
  Result := (C >= $1F3FB) and (C <= $1F3FF);
end;

function IsEmojiTagSequence(C: UChar32): Boolean;
begin
  { digits and small letters among the tags }
  Result := ((C >= $E0030) and (C <= $E0039)) or ((C >= $E0061) and (C <= $E007A));
end;

function IsEmojiComponent(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.EmojiComponent);
end;

function IsExtendedPictographic(C: UChar32): Boolean;
begin
  Result := u_hasBinaryProperty(C, TBinaryProperty.ExtendedPictographic);
end;

function MaybeEmojiPresentation(C: UChar32): Boolean;
begin
  { most text ends here }
  if C < $80 then Exit(IsEmojiKeycapBase(C));
  Result := (C = kZeroWidthJoinerCharacter) or ((C >= $203C) and (C <= $2B55)) or
    (C = kVariationSelector15Character) or (C = $3030) or (C = $303D) or (C = $3297) or (C = $3299) or
    (C = kVariationSelector16Character) or (C >= $10000);
end;

function GetEmojiSegmentationCategory(C: UChar32): TEmojiSegmentationCategory;
begin
  { for the scanner each character has one category, so the order of the
    questions matters }
  if C <= $7F then
    if IsEmojiKeycapBase(C) then Exit(TEmojiSegmentationCategory.KEYCAP_BASE)
    else Exit(TEmojiSegmentationCategory.kMaxCategory);
  case C of
    kCombiningEnclosingKeycapCharacter: Result := TEmojiSegmentationCategory.COMBINING_ENCLOSING_KEYCAP;
    kCombiningEnclosingCircleBackslashCharacter:
      Result := TEmojiSegmentationCategory.COMBINING_ENCLOSING_CIRCLE_BACKSLASH;
    kZeroWidthJoinerCharacter: Result := TEmojiSegmentationCategory.ZWJ;
    kVariationSelector15Character: Result := TEmojiSegmentationCategory.VS15;
    kVariationSelector16Character: Result := TEmojiSegmentationCategory.VS16;
    { a black flag }
    $1F3F4: Result := TEmojiSegmentationCategory.TAG_BASE;
    $E007F: Result := TEmojiSegmentationCategory.TAG_TERM;
    else
      { the regions of a flag, as that of Scotland }
      if IsEmojiTagSequence(C) then Result := TEmojiSegmentationCategory.TAG_SEQUENCE
      else if IsEmojiModifierBase(C) then Result := TEmojiSegmentationCategory.EMOJI_MODIFIER_BASE
      else if IsEmojiModifier(C) then Result := TEmojiSegmentationCategory.EMOJI_MODIFIER
      else if IsRegionalIndicator(C) then Result := TEmojiSegmentationCategory.REGIONAL_INDICATOR
      else if IsEmojiEmojiDefault(C) then Result := TEmojiSegmentationCategory.EMOJI_EMOJI_PRESENTATION
      else if IsEmojiTextDefault(C) then Result := TEmojiSegmentationCategory.EMOJI_TEXT_PRESENTATION
      else if IsEmojiIncludingReserved(C) then Result := TEmojiSegmentationCategory.EMOJI
      else Result := TEmojiSegmentationCategory.kMaxCategory;
  end;
end;

function IsEmojiPresentationCategory(Category: TEmojiSegmentationCategory): Boolean;
begin
  Result := not (Category in [TEmojiSegmentationCategory.kMaxCategory, TEmojiSegmentationCategory.KEYCAP_BASE,
    { all that begins or belongs to a picture }
    TEmojiSegmentationCategory.EMOJI_TEXT_PRESENTATION, TEmojiSegmentationCategory.VS15]);
end;

function IsStandardizedVariationSequence(C, VS: UChar32): Boolean;
var Low_, High_, Middle: SizeInt; Wanted: LongWord;
begin
  { both in the lowest plane, and no selector for emoji }
  if (VS <= 0) or (VS > $FFFF) or (C < 0) or (C > $FFFF) or IsUnicodeEmojiVariationSelector(VS) then Exit(False);
  { the table has both in one number, and is sorted }
  Wanted := LongWord(C) shl 16 or LongWord(VS);
  Low_ := 0;
  High_ := High(StandardizedVariationSequences);
  { a binary search }
  while Low_ <= High_ do
  begin
    Middle := (Low_ + High_) div 2;
    if StandardizedVariationSequences[Middle] = Wanted then Exit(True);
    if StandardizedVariationSequences[Middle] < Wanted then Low_ := Middle + 1 else High_ := Middle - 1;
  end;
  Result := False;
end;

function IsEmojiVariationSequence(C, VS: UChar32): Boolean;
begin
  Result := IsUnicodeEmojiVariationSelector(VS) and IsEmoji(C);
end;

function IsIdeographicVariationSequence(C, VS: UChar32): Boolean;
begin
  { those that can be taken apart are replaced by others when text is
    normalized }
  Result := (VS >= $E0100) and (VS <= $E01EF) and IsIdeographic(C) and
    not (u_decompositionType(C) in [TDecompositionType.Canonical, TDecompositionType.Compat]);
end;

function IsVariationSequence(C, VS: UChar32): Boolean;
begin
  Result := IsEmojiVariationSequence(C, VS) or IsStandardizedVariationSequence(C, VS) or
    IsIdeographicVariationSequence(C, VS);
end;

function IsNormalizedCanvasSpaceCharacter(C: UChar32): Boolean;
begin
  { all that canvas treats as a space }
  Result := (C >= 9) and (C <= 13);
end;

function IsCommonOrInheritedScript(C: UChar32): Boolean;
var Script: UScriptCode;
begin
  Script := uscript_getScript(C);
  Result := (Script = USCRIPT_COMMON) or (Script = USCRIPT_INHERITED);
end;

function IsPrivateUse(C: UChar32): Boolean;
begin
  Result := u_charType(C) = TCharCategory.PrivateUseChar;
end;

function IsNonCharacter(C: UChar32): Boolean;
begin
  { the last two of each plane, and a block of 32 }
  Result := (C >= $FDD0) and ((C <= $FDEF) or (C and $FFFE = $FFFE)) and (C <= $10FFFF);
end;

function HasLikelyScript(C: UChar32): Boolean;
var Script: UScriptCode;
begin
  Script := uscript_getScript(C);
  { signs that many scripts share may still lie in the block of one }
  if (Script = USCRIPT_INHERITED) or (Script = USCRIPT_COMMON) then Script := GetScriptBasedOnUnicodeBlock(C);
  Result := (Script <> USCRIPT_COMMON) and (Script <> USCRIPT_INHERITED);
end;

function GetScriptBasedOnUnicodeBlock(C: UChar32): UScriptCode;
begin
  { only for blocks with shared signs that belong to it all the same }
  case ublock_getCode(C) of
    UBLOCK_CJK_SYMBOLS_AND_PUNCTUATION: Result := USCRIPT_HAN;
    UBLOCK_HIRAGANA, UBLOCK_KATAKANA: Result := USCRIPT_KATAKANA_OR_HIRAGANA;
    UBLOCK_ARABIC: Result := USCRIPT_ARABIC;
    UBLOCK_THAI: Result := USCRIPT_THAI;
    UBLOCK_GREEK: Result := USCRIPT_GREEK;
    UBLOCK_DEVANAGARI: Result := USCRIPT_DEVANAGARI;
    UBLOCK_ARMENIAN: Result := USCRIPT_ARMENIAN;
    UBLOCK_GEORGIAN: Result := USCRIPT_GEORGIAN;
    UBLOCK_KANNADA: Result := USCRIPT_KANNADA;
    UBLOCK_GOTHIC: Result := USCRIPT_GOTHIC;
    else Result := USCRIPT_COMMON;
  end;
end;

function IsCursiveScript(C: UChar32): Boolean;
var Script: UScriptCode;
begin
  Script := uscript_getScript(C);
  { those that MathML and justification must not pull apart }
  Result := (Script = USCRIPT_ARABIC) or (Script = USCRIPT_HANIFI_ROHINGYA) or (Script = USCRIPT_MANDAIC) or
    (Script = USCRIPT_MONGOLIAN) or (Script = USCRIPT_NKO) or (Script = USCRIPT_PHAGS_PA) or
    (Script = USCRIPT_SYRIAC);
end;

function IsModernGeorgianUppercase(C: UChar32): Boolean;
begin
  { capitals that only headlines use }
  Result := (C >= $1C90) and (C <= $1CBF);
end;

function LowercaseModernGeorgianUppercase(C: UChar32): UChar32;
begin
  { the small ones are in another block }
  Result := C - ($1C90 - $10D0);
end;

function IsVerticalMathCharacter(C: UChar32): Boolean;
begin
  case C of
    { these are stretched sideways, as MathML Core says }
    $003D, $005E, $005F, $007E, $00AF, $02C6, $02C7, $02C9, $02CD, $02DC, $02F7, $0302, $0332, $203E, $20D0, $20D1,
      $20D6, $20D7, $20E1, $2190, $2192, $2194, $2198, $2199, $219C, $219D, $219E, $21A0, $21A2, $21A3, $21A4, $21A6,
      $21A9..$21AD, $21B4, $21B9, $21BC, $21BD, $21C0, $21C1, $21C4, $21C6, $21C7, $21C9, $21CB, $21CC, $21D0, $21D2,
      $21D4, $21DA..$21DD, $21E0, $21E2, $21E4..$21E6, $21E8, $21F0, $21F6, $21FD..$21FF, $23B4, $23B5, $23DC..$23E1,
      $2500, $27F5..$27FF, $290C..$2910, $294E, $2950, $2952, $2953, $2956, $2957, $295A, $295B, $295E, $295F, $2B45,
      $2B46, $FE35..$FE38,
      { two Arabic ones }
      $1EEF0, $1EEF1: Result := False;
    else Result := True;
  end;
end;

function GetFastLineBreak(A, B: WideChar): Boolean;
var I: LongWord;
begin
  { a table of bits, with a row for each A }
  I := LongWord(Ord(B)) - kFastLineBreakMinChar;
  Result := FastLineBreaks[(LongWord(Ord(A)) - kFastLineBreakMinChar) * 28 + I shr 3] shr (I and 7) and 1 <> 0;
end;

end.
