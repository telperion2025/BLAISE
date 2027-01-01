{ font_description_unittest - tests of what a style says about fonts:
  blink.font_description, blink.font_selection_types, blink.unicode_range_set and
  blink.length_functions. After Chromium 150's font_features_test.cc,
  font_size_adjust_test.cc, font_selection_types_test.cc, unicode_range_set_test.cc,
  han_kerning_test.cc and length_functions_test.cc in third_party/blink/renderer/
  platform. Copyright 2017-2024 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: what is about strings of FontSizeAdjust and FontSelectionValue, which
  there are none of here, and of the tests of han kerning those with a font whose
  outlines blaise can not read yet. }
unit font_description_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, Math, base.strings.string_view, base.strings.utf_string_conversion_utils, blink.atomic_string,
  blink.length, blink.length_functions, blink.layout_locale, blink.character, blink.font_selection_types,
  blink.unicode_range_set, blink.font_description, blink.simple_font_data, blink.font, blink.han_kerning,
  harfbuzz.unicode, harfbuzz.shaper, blaise.testing, shaping_fonts;

{ all others are written from top to bottom with upright letters }
function IsHorizontal(Orientation: TFontOrientation): Boolean;
begin
  Result := not IsVerticalAnyUpright(Orientation);
end;

{ the value of a feature, or -1. Settings are those of the style, all 1 but the last, which is Last }
function FindValue(const Tag: string; Orientation: TFontOrientation; const Settings: array of string;
  Last: LongInt = 1): LongInt;
var Description: TFontDescription; Features: THbFeatures; I: LongInt;
begin
  Description := TFontDescription.Create;
  Description.Orientation := Orientation;
  SetLength(Description.FeatureSettings, Length(Settings));
  for I := 0 to High(Settings) do Description.FeatureSettings[I] := TFontFeatureValue.Create(HbTag(Settings[I]), 1);
  if Length(Settings) > 0 then Description.FeatureSettings[High(Settings)].Value := Last;
  Features := FontFeaturesFromDescription(Description);
  for I := 0 to High(Features) do
    if Features[I].Tag = HbTag(Tag) then
      Exit(Features[I].Value);
  Result := -1;
end;

{ signs of East Asian writing move closer together by themselves, with one feature
  for rows and another for columns }
procedure FontFeaturesByOrientationTest_EastAsianContextualSpacingOnByDefault;
var Orientation: TFontOrientation;
begin
  for Orientation in TFontOrientation do
  begin
    EXPECT_EQ(IfThen(IsHorizontal(Orientation), 1, -1), FindValue('chws', Orientation, []));
    EXPECT_EQ(IfThen(IsHorizontal(Orientation), -1, 1), FindValue('vchw', Orientation, []));
  end;
end;

{ the page can turn it off, or on by hand }
procedure FontFeaturesByOrientationTest_EastAsianContextualSpacingHonorsFontFeatureSettings;
var Orientation: TFontOrientation; Value: LongInt;
begin
  for Orientation in TFontOrientation do
    for Value := 0 to 1 do
      if IsHorizontal(Orientation) then
      begin
        EXPECT_EQ(Value, FindValue('chws', Orientation, ['chws'], Value));
        EXPECT_EQ(-1, FindValue('vchw', Orientation, ['chws'], Value));
      end
      else
      begin
        EXPECT_EQ(-1, FindValue('chws', Orientation, ['vchw'], Value));
        EXPECT_EQ(Value, FindValue('vchw', Orientation, ['vchw'], Value));
      end;
end;

{ other features that change the widths would not go together with it }
procedure FontFeaturesByOrientationTest_EastAsianContextualSpacingOffByFeatureSettings;
const kTags: array[Boolean, 0..1] of string = (('vhal', 'vpal'), ('halt', 'palt'));
var Orientation: TFontOrientation; I: LongInt;
begin
  for Orientation in TFontOrientation do
    for I := 0 to 1 do
    begin
      EXPECT_EQ(-1, FindValue('chws', Orientation, [kTags[IsHorizontal(Orientation), I]]));
      EXPECT_EQ(-1, FindValue('vchw', Orientation, [kTags[IsHorizontal(Orientation), I]]));
    end;
end;

{ the page asks for all, so it gets all }
procedure FontFeaturesByOrientationTest_MultipleGlyphWidthGPOS;
const kTags: array[0..5] of string = ('chws', 'vchw', 'halt', 'vhal', 'palt', 'vpal');
var Orientation: TFontOrientation; Tag: string;
begin
  { all that the page asks for }
  for Orientation in TFontOrientation do
    for Tag in kTags do EXPECT_EQ(1, FindValue(Tag, Orientation, kTags));
end;

{ does the size of small letters follow another font? }
procedure FontSizeAdjustTest_HashingAndComparison;

  { what is the same must have the same hash, and what is not another one }
  procedure Check(Same: Boolean; const A, B: TFontSizeAdjust);
  var First, Second: TFontDescription;
  begin
    First := TFontDescription.Create;
    Second := First;
    First.SizeAdjust := A;
    Second.SizeAdjust := B;
    EXPECT_TRUE((A = B) = Same);
    EXPECT_TRUE((First.GetHash = Second.GetHash) = Same);
  end;

  function Adjust(Value: Single; Metric: TFontSizeAdjustMetric = kExHeight; FromFont: Boolean = False): TFontSizeAdjust;
  begin
    Result := TFontSizeAdjust.Create(Value, Metric, FromFont);
  end;

begin
  Check(True, TFontSizeAdjust.None, TFontSizeAdjust.None);
  Check(True, Adjust(0.5), Adjust(0.5));
  Check(False, TFontSizeAdjust.None, Adjust(0));
  Check(False, Adjust(0.5), Adjust(1.5));
  Check(False, Adjust(0.5), Adjust(0.5, kExHeight, True));
  Check(False, Adjust(0.5), Adjust(0.5, kCapHeight));
  Check(False, Adjust(0.5, kCapHeight), Adjust(1.5, kCapHeight));
  Check(False, Adjust(0.5, kCapHeight), Adjust(0.5, kCapHeight, True));
end;

{ hashes for all these weights, slopes and widths must be different }
procedure FontSelectionTypesTest_HashCollisions;
const
  kSlopes: array[0..10] of Single = (-90, -67.5, -30, -20, -10, 0, 10, 20, 30, 67.5, 90);
  kWidths: array[0..8] of Single = (50, 67.5, 75, 100, 125, 150, 167.5, 175, 200);
var Weight, I, J, Count: LongInt; Description: TFontDescription; Hashes: array[0..890] of LongWord;
  Slope, Width: Single;
begin
  { here it is the hash of all of the description }
  Count := 0;
  for Weight := 1 to 9 do
    for Slope in kSlopes do
      for Width in kWidths do
      begin
        Description := TFontDescription.Create;
        Description.Weight := TFontSelectionValue.Create(Weight * 100);
        Description.Style := TFontSelectionValue.Create(Slope);
        Description.Stretch := TFontSelectionValue.Create(Width);
        Hashes[Count] := Description.GetHash;
        Inc(Count);
      end;
  EXPECT_EQ(Length(Hashes), Count);
  Count := 0;
  for I := 1 to High(Hashes) do
    for J := 0 to I - 1 do
      if Hashes[I] = Hashes[J] then
        Inc(Count);
  EXPECT_EQ(0, Count);
end;

{ numbers for weight and width are kept in 16 bits }
procedure FontSelectionTypesTest_ValueToString;
begin
  { in quarters, and cut off }
  EXPECT_DOUBLE_EQ(42, TFontSelectionValue.Create(42).ToFloat);
  EXPECT_DOUBLE_EQ(42.75, TFontSelectionValue.Create(42.81).ToFloat);
  EXPECT_DOUBLE_EQ(42.75, TFontSelectionValue.Create(42.923456789).ToFloat);
end;

{ the largest number there is times 800 }
procedure LengthFunctionsTest_OutOfRangePercentage;
begin
  EXPECT_FALSE(IsInfinite(FloatValueForLength(TLength.FromPercent(MaxSingle), 800)));
end;

{ pairs of first and last }
function RangeSet(const Bounds: array of LongInt): TUnicodeRangeSet;
var Ranges: TArray<TUnicodeRange>; I: LongInt;
begin
  SetLength(Ranges, Length(Bounds) div 2);
  for I := 0 to High(Ranges) do Ranges[I] := TUnicodeRange.Create(Bounds[2 * I], Bounds[2 * I + 1]);
  Result := TUnicodeRangeSet.Create(Ranges);
end;

{ no range stands for all characters }
procedure UnicodeRangeSet_Empty;
begin
  EXPECT_TRUE(RangeSet([]).IsEntireRange);
  EXPECT_TRUE(RangeSet([]).IntersectsWith('a'));
  EXPECT_TRUE(RangeSet([]).IntersectsWith('あ'));
end;

{ of that it is made; what it is then; and characters that are in it, and not }
procedure CheckRanges(const Bounds, Wanted: array of LongInt; const Inside, Outside: UnicodeString);
var RangeSet_: TUnicodeRangeSet; I: LongInt; C: WideChar;
begin
  RangeSet_ := RangeSet(Bounds);
  EXPECT_FALSE(RangeSet_.IsEntireRange);
  EXPECT_FALSE(RangeSet_.IntersectsWith(''));
  EXPECT_EQ(Length(Wanted) div 2, RangeSet_.Size);
  for I := 0 to RangeSet_.Size - 1 do
  begin
    EXPECT_EQ(Wanted[2 * I], RangeSet_.RangeAt[I].From);
    EXPECT_EQ(Wanted[2 * I + 1], RangeSet_.RangeAt[I].To_);
  end;
  for C in Inside do EXPECT_TRUE(RangeSet_.IntersectsWith(C));
  for C in Outside do EXPECT_FALSE(RangeSet_.IntersectsWith(C));
end;

{ a range with one character in it }
procedure UnicodeRangeSet_SingleCharacter;
begin
  CheckRanges([$62, $62], [$62, $62], 'b', 'acあ');
  EXPECT_TRUE(RangeSet([$62, $62]).IntersectsWith('abc'));
end;

procedure UnicodeRangeSet_TwoRanges;
begin
  { they are put in order }
  CheckRanges([$36, $37, $32, $34], [$32, $34, $36, $37], '23467', '158');
end;

{ ranges that overlap become one }
procedure UnicodeRangeSet_Overlap;
begin
  { those without a gap are one too }
  CheckRanges([$30, $32, $31, $31, $33, $35, $34, $36], [$30, $36], '0123456', '7');
end;

{ beyond the first 256 characters }
procedure UnicodeRangeSet_Non8Bit;
begin
  CheckRanges([$3042, $3042], [$3042, $3042], 'あ', 'a');
end;

{ whoever could be kerned must pass the quick test }
procedure HanKerningTest_MayApply;
var FontData: THanKerningFontData; C, Wrong: LongInt; Text: UnicodeString; I: LongInt;
begin
  FontData := CreateTestFont('M+ 1p', 16).PrimaryFont.HanKerningData(
    TLayoutLocale.Get(TAtomicString.Create('ja')), True);
  Wrong := -1;
  { every character there is }
  for C := 0 to $10FFFE do
  begin
    Text := '';
    WriteUnicodeCharacter(C, Text);
    for I := 1 to Length(Text) do
      if GetHanKerningCharTypeOfFont(Text[I], FontData) in [THanKerningCharType.kOpen, THanKerningCharType.kOpenQuote,
        THanKerningCharType.kClose, THanKerningCharType.kCloseQuote] then
        if not MayApplyHanKerning(SV(Text)) then
          Wrong := C;
  end;
  EXPECT_EQ(-1, Wrong);
end;

procedure RegisterTests;
begin
  UseTestFonts;
  TEST('FontFeaturesByOrientationTest', 'EastAsianContextualSpacingOnByDefault',
    FontFeaturesByOrientationTest_EastAsianContextualSpacingOnByDefault);
  TEST('FontFeaturesByOrientationTest', 'EastAsianContextualSpacingHonorsFontFeatureSettings',
    FontFeaturesByOrientationTest_EastAsianContextualSpacingHonorsFontFeatureSettings);
  TEST('FontFeaturesByOrientationTest', 'EastAsianContextualSpacingOffByFeatureSettings',
    FontFeaturesByOrientationTest_EastAsianContextualSpacingOffByFeatureSettings);
  TEST('FontFeaturesByOrientationTest', 'MultipleGlyphWidthGPOS',
    FontFeaturesByOrientationTest_MultipleGlyphWidthGPOS);
  TEST('FontSelectionTypesTest', 'HashCollisions', FontSelectionTypesTest_HashCollisions);
  TEST('FontSelectionTypesTest', 'ValueToString', FontSelectionTypesTest_ValueToString);
  TEST('FontSizeAdjustTest', 'HashingAndComparison', FontSizeAdjustTest_HashingAndComparison);
  TEST('HanKerningTest', 'MayApply', HanKerningTest_MayApply);
  TEST('LengthFunctionsTest', 'OutOfRangePercentage', LengthFunctionsTest_OutOfRangePercentage);
  TEST('UnicodeRangeSet', 'Empty', UnicodeRangeSet_Empty);
  TEST('UnicodeRangeSet', 'SingleCharacter', UnicodeRangeSet_SingleCharacter);
  TEST('UnicodeRangeSet', 'TwoRanges', UnicodeRangeSet_TwoRanges);
  TEST('UnicodeRangeSet', 'Overlap', UnicodeRangeSet_Overlap);
  TEST('UnicodeRangeSet', 'Non8Bit', UnicodeRangeSet_Non8Bit);
end;

end.
