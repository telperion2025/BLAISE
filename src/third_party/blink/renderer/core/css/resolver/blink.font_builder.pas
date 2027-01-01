{ blink.font_builder - makes the font of an element out of its style. After
  Chromium 150's third_party/blink/renderer/core/css/resolver/font_builder.*,
  parts of style_builder_converter.cc there and of
  ComputedStyleBuilder::ComputeFontOrientation. Copyright (C) 1999 Lars Knoll,
  2003-2013 Apple Inc., 2013 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and
  LICENSE.

  What is different here:
  - A style keeps the properties of fonts as they are, and the description is
    made of them when all are known.
  - The size is worked out in blink.style_resolver_state.
  - font-palette is not used yet, and @font-feature-values does not count. }
unit blink.font_builder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.css_value, blink.css_length_resolver, blink.computed_style, blink.font_description, blink.font;

{ in the order of their tags. Of those with the same tag only the last counts }
function ConvertFontFeatureSettings(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontFeatureSettings;
function ConvertFontVariationSettings(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontVariationSettings;
function ComputeFontOrientation(Style: TComputedStyle): TFontOrientation;
{ Initial is the style in which every property is as at first, or nil if Style is that }
function FontDescriptionOf(Style, Initial: TComputedStyle; Resolver: TCSSLengthResolver): TFontDescription;
{ with font-size-adjust, for which the font must be known }
function CreateFont(Style, Initial: TComputedStyle; Resolver: TCSSLengthResolver; Selector: TFontSelector): TFont;

implementation

uses blink.atomic_string, blink.string_functions, blink.css_value_keywords, blink.css_primitive_value,
  blink.css_values, blink.font_selection_types, blink.layout_locale, blink.simple_font_data,
  blink.font_size_functions, skrifa.font_data;

type
  Kw = TCSSValueID;

{ The word that a value is, or kInvalid for anything else. }
function WordOf(Value: TCSSValue): TCSSValueID; inline;
begin
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID else Result := Kw.kInvalid;
end;

{ The four letters of a feature or an axis as a number, as fonts hold them. }
function TagOf(Value: TCSSValue): TFontTag; inline;
begin
  Result := FontTag(AnsiString(TCSSFontFeatureValue(Value).Tag.Text));
end;

{ Sorted by tag and each only once, so that two descriptions with the same settings are equal and share their font. }
function ConvertFontFeatureSettings(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontFeatureSettings;
var List: TCSSValueList; Item: TFontFeatureValue; I: SizeInt; Place: LongInt;
begin
  Result := nil;
  if not (Value is TCSSValueList) then Exit;
  List := TCSSValueList(Value);
  for I := 0 to List.Count - 1 do
  begin
    Item := TFontFeatureValue.Create(TagOf(List[I]),
      LongWord(TCSSFontFeatureValue(List[I]).Value.ComputeInteger(Resolver)));
    Place := Length(Result);
    while (Place > 0) and (Result[Place - 1].Tag > Item.Tag) do Dec(Place);
    if (Place > 0) and (Result[Place - 1].Tag = Item.Tag) then Result[Place - 1] := Item
    else Insert(Item, Result, Place);
  end;
end;

{ The same for the axes of variable fonts. }
function ConvertFontVariationSettings(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontVariationSettings;
var List: TCSSValueList; Item: TFontVariationAxis; I: SizeInt; Place: LongInt;
begin
  Result := nil;
  if not (Value is TCSSValueList) then Exit;
  List := TCSSValueList(Value);
  for I := 0 to List.Count - 1 do
  begin
    Item := TFontVariationAxis.Create(TagOf(List[I]), TCSSFontFeatureValue(List[I]).Value.ComputeNumber(Resolver));
    Place := Length(Result);
    while (Place > 0) and (Result[Place - 1].Tag > Item.Tag) do Dec(Place);
    if (Place > 0) and (Result[Place - 1].Tag = Item.Tag) then Result[Place - 1] := Item
    else Insert(Item, Result, Place);
  end;
end;

{ How letters stand in vertical text: all upright, all lying, or each script as it is used to. }
function ComputeFontOrientation(Style: TComputedStyle): TFontOrientation;
begin
  if (Style.WritingMode <> Kw.kVerticalRl) and (Style.WritingMode <> Kw.kVerticalLr) then Exit(kFontHorizontal);
  case Style.TextOrientation of
    Kw.kUpright: Result := kFontVerticalUpright;
    Kw.kSideways: Result := kFontVerticalRotated;
    else Result := kFontVerticalMixed;
  end;
end;

{ --- families --- }

{ The names in their order. A generic family such as serif keeps its word as a name, and which font that is, is decided
  when the font is looked for. }
procedure ConvertFontFamily(Value: TCSSValue; IsInitial: Boolean; var Description: TFontDescription);
var
  List: TCSSValueList;
  I: SizeInt;
  Generic: TGenericFamilyType;
  Name: UnicodeString;
  Family: TFontFamilyList;
begin
  Family := nil;
  Description.GenericFamily := kNoFamily;
  if not (Value is TCSSValueList) then Exit;
  List := TCSSValueList(Value);
  for I := 0 to List.Count - 1 do
  begin
    Generic := kNoFamily;
    Name := '';
    if List[I] is TCSSFontFamilyValue then Name := TCSSFontFamilyValue(List[I]).Value.Text
    else
      case WordOf(List[I]) of
        Kw.kWebkitBody:
          begin
            Generic := kWebkitBodyFamily;
            Name := 'Times New Roman';
          end;
        Kw.kSerif: Generic := kSerifFamily;
        Kw.kSansSerif: Generic := kSansSerifFamily;
        Kw.kCursive: Generic := kCursiveFamily;
        Kw.kFantasy: Generic := kFantasyFamily;
        Kw.kMonospace: Generic := kMonospaceFamily;
        Kw.kSystemUi, Kw.kMath: ;
        else Continue;
      end;
    if Name = '' then Name := ToAsciiLowerString(kCSSValueNames[WordOf(List[I])]);
    Insert(TFontFamily.Create(TAtomicString.Create(Name), not (List[I] is TCSSFontFamilyValue)), Family,
      Length(Family));
    { of several the last counts }
    if Generic <> kNoFamily then Description.GenericFamily := Generic;
  end;
  if IsInitial then Description.GenericFamily := kStandardFamily;
  Description.Family := Family;
end;

{ --- the rest --- }

{ italic and oblique are the same slope here. oblique 10deg gives its own. }
function ConvertFontStyle(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontSelectionValue;
begin
  if (WordOf(Value) = Kw.kItalic) or (WordOf(Value) = Kw.kOblique) then Exit(kItalicSlopeValue);
  if (Value is TCSSFontStyleRangeValue) and (TCSSValueList(Value).Count > 1) then
    Exit(TFontSelectionValue.Create(TCSSPrimitiveValue(TCSSValueList(Value)[1]).ComputeDegrees(Resolver)));
  Result := kNormalSlopeValue;
end;

{ font-size-adjust makes fonts equally large to the eye, by the height of an x or another measure. The value -1 says
  that it is to be taken from the first font. }
function ConvertFontSizeAdjust(Value: TCSSValue; Resolver: TCSSLengthResolver): TFontSizeAdjust;
var Metric: TFontSizeAdjustMetric; Amount: TCSSValue;
begin
  Result := TFontSizeAdjust.None;
  if WordOf(Value) = Kw.kNone then Exit;
  Metric := kExHeight;
  Amount := Value;
  if Value is TCSSValuePair then
  begin
    Amount := TCSSValuePair(Value).Second;
    case WordOf(TCSSValuePair(Value).First) of
      Kw.kCapHeight: Metric := kCapHeight;
      Kw.kChWidth: Metric := kChWidth;
      Kw.kIcWidth: Metric := kIcWidth;
      Kw.kIcHeight: Metric := kIcHeight;
    end;
  end;
  if Amount is TCSSPrimitiveValue then
    Result := TFontSizeAdjust.Create(TCSSPrimitiveValue(Amount).ComputeNumber(Resolver), Metric)
  else if WordOf(Amount) = Kw.kFromFont then Result := TFontSizeAdjust.Create(-1, Metric, True);
end;

{ font-variant-ligatures, -numeric, -east-asian and -alternates: one word or some }
procedure ConvertVariants(Value: TCSSValue; var Description: TFontDescription);
var I: SizeInt;

  { One word sets one field. }
  procedure Use(ID: TCSSValueID);
  begin
    with Description do
      case ID of
        Kw.kNone: Ligatures := TVariantLigatures.Create(kDisabledLigaturesState);
        Kw.kCommonLigatures: Ligatures.Common := kEnabledLigaturesState;
        Kw.kNoCommonLigatures: Ligatures.Common := kDisabledLigaturesState;
        Kw.kDiscretionaryLigatures: Ligatures.Discretionary := kEnabledLigaturesState;
        Kw.kNoDiscretionaryLigatures: Ligatures.Discretionary := kDisabledLigaturesState;
        Kw.kHistoricalLigatures: Ligatures.Historical := kEnabledLigaturesState;
        Kw.kNoHistoricalLigatures: Ligatures.Historical := kDisabledLigaturesState;
        Kw.kContextual: Ligatures.Contextual := kEnabledLigaturesState;
        Kw.kNoContextual: Ligatures.Contextual := kDisabledLigaturesState;
        Kw.kLiningNums: VariantNumeric.Figure := kLiningNums;
        Kw.kOldstyleNums: VariantNumeric.Figure := kOldstyleNums;
        Kw.kProportionalNums: VariantNumeric.Spacing := kProportionalNums;
        Kw.kTabularNums: VariantNumeric.Spacing := kTabularNums;
        Kw.kDiagonalFractions: VariantNumeric.Fraction := kDiagonalFractions;
        Kw.kStackedFractions: VariantNumeric.Fraction := kStackedFractions;
        Kw.kOrdinal: VariantNumeric.Ordinal := True;
        Kw.kSlashedZero: VariantNumeric.SlashedZero := True;
        Kw.kJis78: VariantEastAsian.Form := kJis78;
        Kw.kJis83: VariantEastAsian.Form := kJis83;
        Kw.kJis90: VariantEastAsian.Form := kJis90;
        Kw.kJis04: VariantEastAsian.Form := kJis04;
        Kw.kSimplified: VariantEastAsian.Form := kSimplified;
        Kw.kTraditional: VariantEastAsian.Form := kTraditional;
        Kw.kFullWidth: VariantEastAsian.Width := kFullEastAsianWidth;
        Kw.kProportionalWidth: VariantEastAsian.Width := kProportionalEastAsianWidth;
        Kw.kRuby: VariantEastAsian.Ruby := True;
        Kw.kHistoricalForms:
          begin
            SetLength(VariantAlternates, 1);
            VariantAlternates[0] := TFontFeatureValue.Create(FontTag('hist'), 1);
          end;
      end;
  end;

begin
  if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do Use(WordOf(TCSSValueList(Value)[I]))
  else Use(WordOf(Value));
end;

{ the number of the word in Words, or 0 }
function IndexOf(ID: TCSSValueID; const Words: array of TCSSValueID): LongInt;
begin
  Result := High(Words);
  while (Result > 0) and (Words[Result] <> ID) do Dec(Result);
end;

{ Everything about a style that decides on its font, in one record. It is the key under which fonts are kept. }
function FontDescriptionOf(Style, Initial: TComputedStyle; Resolver: TCSSLengthResolver): TFontDescription;
begin
  Result := TFontDescription.Create;
  { who says nothing about the family has the very value of the first style }
  ConvertFontFamily(Style.FontFamily, (Initial = nil) or (Style.FontFamily = Initial.FontFamily), Result);
  Result.KeywordSize := Style.FontKeywordSize;
  Result.SpecifiedSize := Style.FontSpecifiedSize;
  Result.IsAbsoluteSize := Style.FontIsAbsoluteSize;
  Result.ComputedSize := Style.FontSize;
  Result.SizeAdjust := ConvertFontSizeAdjust(Style.FontSizeAdjust, Resolver);
  Result.SetWeight(TFontSelectionValue.Create(Style.FontWeight));
  Result.SetStretch(TFontSelectionValue.Create(Style.FontStretch));
  Result.Style := ConvertFontStyle(Style.FontStyle, Resolver);
  Result.Orientation := ComputeFontOrientation(Style);
  if Style.WebkitLocale is TCSSStringValue then
    Result.Locale := TLayoutLocale.Get(TAtomicString.Create(TCSSStringValue(Style.WebkitLocale).Value));
  if Style.FontLanguageOverride is TCSSStringValue then
    Result.LanguageOverride := TAtomicString.Create(TCSSStringValue(Style.FontLanguageOverride).Value);
  Result.FeatureSettings := ConvertFontFeatureSettings(Style.FontFeatureSettings, Resolver);
  Result.VariationSettings := ConvertFontVariationSettings(Style.FontVariationSettings, Resolver);
  ConvertVariants(Style.FontVariantLigatures, Result);
  ConvertVariants(Style.FontVariantNumeric, Result);
  ConvertVariants(Style.FontVariantEastAsian, Result);
  ConvertVariants(Style.FontVariantAlternates, Result);
  Result.VariantCaps := TFontVariantCaps(IndexOf(Style.FontVariantCaps, [Kw.kNormal, Kw.kSmallCaps,
    Kw.kAllSmallCaps, Kw.kPetiteCaps, Kw.kAllPetiteCaps, Kw.kUnicase, Kw.kTitlingCaps]));
  Result.VariantPosition := TFontVariantPosition(IndexOf(Style.FontVariantPosition, [Kw.kNormal, Kw.kSub,
    Kw.kSuper]));
  Result.VariantEmoji := TFontVariantEmoji(IndexOf(Style.FontVariantEmoji, [Kw.kNormal, Kw.kText, Kw.kEmoji,
    Kw.kUnicode]));
  Result.Kerning := TFontKerning(IndexOf(Style.FontKerning, [Kw.kAuto, Kw.kNormal, Kw.kNone]));
  Result.OpticalSizing := TOpticalSizing(IndexOf(Style.FontOpticalSizing, [Kw.kAuto, Kw.kNone]));
  Result.TextRendering := TTextRenderingMode(IndexOf(Style.TextRendering, [Kw.kAuto, Kw.kOptimizespeed,
    Kw.kOptimizelegibility, Kw.kGeometricprecision]));
  Result.TextSpacingTrim := TTextSpacingTrim(IndexOf(Style.TextSpacingTrim, [Kw.kNormal, Kw.kSpaceAll,
    Kw.kSpaceFirst, Kw.kTrimStart]));
  Result.FontSmoothing := TFontSmoothingMode(IndexOf(Style.WebkitFontSmoothing, [Kw.kAuto, Kw.kNone,
    Kw.kAntialiased, Kw.kSubpixelAntialiased]));
  Result.SyntheticBoldAllowed := Style.FontSynthesisWeight <> Kw.kNone;
  Result.SyntheticItalicAllowed := Style.FontSynthesisStyle <> Kw.kNone;
  Result.SyntheticSmallCapsAllowed := Style.FontSynthesisSmallCaps <> Kw.kNone;
  Result.LetterSpacingLength := Style.LetterSpacing;
  Result.WordSpacingLength := Style.WordSpacing;
end;

{ The font of a style. With font-size-adjust the font is needed twice: first to find out how large its x is, and then in
  the size that makes up for it. }
function CreateFont(Style, Initial: TComputedStyle; Resolver: TCSSLengthResolver; Selector: TFontSelector): TFont;
var Description: TFontDescription; FontData: TSimpleFontData; Aspect, Size: Single;
begin
  Description := FontDescriptionOf(Style, Initial, Resolver);
  if Description.HasSizeAdjust and (Description.ComputedSize <> 0) then
  begin
    Description.AdjustedSize := Description.ComputedSize;
    FontData := TFont.Create(Description, Selector).PrimaryFont;
    if FontData <> nil then
    begin
      if Description.SizeAdjust.IsFromFont and (Description.SizeAdjust.Value = -1) and
        FontAspectValue(FontData, Description.SizeAdjust.Metric, Aspect) then Description.SizeAdjust.Value := Aspect;
      if MetricsMultiplierAdjustedFontSize(FontData, Description, Size) then Description.AdjustedSize := Size;
    end;
  end;
  Result := TFont.Create(Description, Selector);
end;

end.
