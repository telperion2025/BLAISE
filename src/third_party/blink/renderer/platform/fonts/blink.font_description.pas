{ blink.font_description - everything that a style says about the font of a text.
  After Chromium 150's third_party/blink/renderer/platform/fonts/
  font_description.h and font_description.cc, font_family.h, font_size_adjust.h,
  font_variant_east_asian.h, font_variant_numeric.h, font_variant_emoji.h,
  font_orientation.h, font_width_variant.h, font_smoothing_mode.h,
  font_optical_sizing.h, text_rendering_mode.h, typesetting_features.h,
  resolved_font_features.h and .cc, opentype/font_settings.h, shaping/
  text_spacing_trim.h and shaping/font_features.h and .cc. Copyright 2000 Lars
  Knoll, 1999 Antti Koivisto, 2000 Dirk Mueller, Copyright 2003-2007 Apple
  Computer, Inc., Copyright 2007 Nicholas Shanks, Copyright 2008, 2013-2023 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later and BSD licence, see licences/lgpl-2.txt and LICENSE.

  What is different here:
  - It is a record of simple values, so a copy is one that can be changed.
  - font-variant-alternates is what its names have led to, not the names.
  - There are no palettes yet, nor text as whoever debugs it wants it. }
unit blink.font_description;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$Q-}{$R-}

interface

uses blink.heap, blink.atomic_string, blink.length, icu.uscript, blink.layout_locale, blink.font_selection_types,
  skia.typeface, harfbuzz.unicode, harfbuzz.shaper;

type
  TFontTag = LongWord;

  { one of the names that a style gives }
  TFontFamily = record
    Name: TAtomicString;
    { serif, for example }
    IsGeneric: Boolean;
    class function Create(const AName: TAtomicString; AnIsGeneric: Boolean): TFontFamily; static;
    class operator Equal(const A, B: TFontFamily): Boolean;
  end;
  TFontFamilyList = TArray<TFontFamily>;

  TGenericFamilyType = (kNoFamily, kStandardFamily, kWebkitBodyFamily, kSerifFamily, kSansSerifFamily,
    kMonospaceFamily, kCursiveFamily, kFantasyFamily);
  TLigaturesState = (kNormalLigaturesState, kDisabledLigaturesState, kEnabledLigaturesState);
  TFontKerning = (kAutoKerning, kNormalKerning, kNoneKerning);
  TFontVariantCaps = (kCapsNormal, kSmallCaps, kAllSmallCaps, kPetiteCaps, kAllPetiteCaps, kUnicase, kTitlingCaps);
  TFontVariantPosition = (kNormalVariantPosition, kSubVariantPosition, kSuperVariantPosition);
  TFontVariantEmoji = (kNormalVariantEmoji, kTextVariantEmoji, kEmojiVariantEmoji, kUnicodeVariantEmoji);
  TFontWidthVariant = (kRegularWidth, kHalfWidth, kThirdWidth, kQuarterWidth);
  TFontSmoothingMode = (kAutoSmoothing, kNoSmoothing, kAntialiased, kSubpixelAntialiased);
  TOpticalSizing = (kAutoOpticalSizing, kNoneOpticalSizing);
  TTextRenderingMode = (kAutoTextRendering, kOptimizeSpeed, kOptimizeLegibility, kGeometricPrecision);
  TTextSpacingTrim = (kTrimNormal, kSpaceAll, kSpaceFirst, kTrimStart);

  TFontOrientation = (kFontHorizontal,
    { all lie on their sides, or only those that are not upright in Chinese or Japanese, or none }
    kFontVerticalRotated, kFontVerticalMixed, kFontVerticalUpright);

  TTypesettingFeature = (kTypesettingKerning, kTypesettingLigatures, kTypesettingCaps);
  TTypesettingFeatures = set of TTypesettingFeature;

  TVariantLigatures = record
    Common, Discretionary, Historical, Contextual: TLigaturesState;
    class function Create(State: TLigaturesState): TVariantLigatures; static;
    class operator Equal(const A, B: TVariantLigatures): Boolean;
  end;

  TEastAsianForm = (kNormalForm, kJis78, kJis83, kJis90, kJis04, kSimplified, kTraditional);
  TEastAsianWidth = (kNormalEastAsianWidth, kFullEastAsianWidth, kProportionalEastAsianWidth);
  TFontVariantEastAsian = record
    Form: TEastAsianForm;
    Width: TEastAsianWidth;
    Ruby: Boolean;
    function IsAllNormal: Boolean;
    class operator Equal(const A, B: TFontVariantEastAsian): Boolean;
  end;

  TNumericFigure = (kNormalFigure, kLiningNums, kOldstyleNums);
  TNumericSpacing = (kNormalSpacing, kProportionalNums, kTabularNums);
  TNumericFraction = (kNormalFraction, kDiagonalFractions, kStackedFractions);
  TFontVariantNumeric = record
    Figure: TNumericFigure;
    Spacing: TNumericSpacing;
    Fraction: TNumericFraction;
    Ordinal, SlashedZero: Boolean;
    function IsAllNormal: Boolean;
    class operator Equal(const A, B: TFontVariantNumeric): Boolean;
  end;

  TFontSizeAdjustMetric = (kExHeight, kCapHeight, kChWidth, kIcWidth, kIcHeight);
  TFontSizeAdjust = record
    { less than 0: none }
    Value: Single;
    Metric: TFontSizeAdjustMetric;
    IsFromFont: Boolean;
    class function None: TFontSizeAdjust; static;
    class function Create(AValue: Single; AMetric: TFontSizeAdjustMetric = kExHeight;
      AnIsFromFont: Boolean = False): TFontSizeAdjust; static;
    function IsSet: Boolean; inline;
    class operator Equal(const A, B: TFontSizeAdjust): Boolean;
  end;

  TFontFeatureValue = record
    Tag: TFontTag;
    Value: LongWord;
    class function Create(ATag: TFontTag; AValue: LongWord): TFontFeatureValue; static;
  end;
  TResolvedFontFeatures = TArray<TFontFeatureValue>;
  TFontFeatureSettings = TArray<TFontFeatureValue>;

  TFontVariationAxis = record
    Tag: TFontTag;
    Value: Single;
    class function Create(ATag: TFontTag; AValue: Single): TFontVariationAxis; static;
  end;
  TFontVariationSettings = TArray<TFontVariationAxis>;

  { 0: it is none of the keywords. Otherwise from 1, xx-small, to 8, xxx-large }
  TFontKeywordSize = 0..8;

  TFontDescription = record
  private
    FOriginalSlope: TFontSelectionValue;
    FOrientation: TFontOrientation;
    FSelection: TFontSelectionRequest;
    FSyntheticOblique: Boolean;
    FHasSizeAdjustDescriptor: Boolean;
    procedure SetStyle(const Value: TFontSelectionValue);
    procedure SetOrientation(Value: TFontOrientation);
    procedure UpdateSyntheticOblique;
  public
    Family: TFontFamilyList;
    GenericFamily: TGenericFamilyType;
    { as the style says it; with zoom and limits; and after font-size-adjust }
    SpecifiedSize, ComputedSize, AdjustedSize: Single;
    KeywordSize: TFontKeywordSize;
    IsAbsoluteSize: Boolean;
    SizeAdjust: TFontSizeAdjust;
    { nil: none is given }
    Locale: TLayoutLocale;
    Kerning: TFontKerning;
    Ligatures: TVariantLigatures;
    VariantCaps: TFontVariantCaps;
    VariantNumeric: TFontVariantNumeric;
    VariantEastAsian: TFontVariantEastAsian;
    VariantPosition: TFontVariantPosition;
    VariantEmoji: TFontVariantEmoji;
    { from font-variant-alternates; and from the @font-face of the font in use }
    VariantAlternates, DescriptorFeatures: TResolvedFontFeatures;
    FeatureSettings: TFontFeatureSettings;
    VariationSettings: TFontVariationSettings;
    LanguageOverride: TAtomicString;
    LetterSpacingLength, WordSpacingLength: TLength;
    WidthVariant: TFontWidthVariant;
    TextRendering: TTextRenderingMode;
    TextSpacingTrim: TTextSpacingTrim;
    FontSmoothing: TFontSmoothingMode;
    OpticalSizing: TOpticalSizing;
    { whether the font may be made to look bold, slanted or like small capitals if it isn't }
    SyntheticBoldAllowed, SyntheticItalicAllowed, SyntheticSmallCapsAllowed: Boolean;
    { it is }
    SyntheticBold, SyntheticItalic: Boolean;
    { heights of lines keep their fractions }
    SubpixelAscentDescent: Boolean;

    { all as if nothing was said }
    class function Create: TFontDescription; static;
    class function LighterWeight(const W: TFontSelectionValue): TFontSelectionValue; static;
    class function BolderWeight(const W: TFontSelectionValue): TFontSelectionValue; static;
    procedure SetWeight(const Value: TFontSelectionValue); inline;
    procedure SetStretch(const Value: TFontSelectionValue); inline;
    procedure UpdateFromSkiaFontStyle(const Style_: TSkFontStyle);
    function SkiaFontStyle: TSkFontStyle;

    function HasSizeAdjust: Boolean; inline;
    { the size to use for it }
    function EffectiveFontSize: Single;
    function AdjustedSpecifiedSize: Single;
    function ComputedPixelSize: LongInt; inline;
    { for a font whose @font-face has size-adjust }
    function SizeAdjustedFontDescription(Factor: Single): TFontDescription;
    { in pixels }
    function LetterSpacing: Single;
    function WordSpacing: Single;
    function LocaleOrDefault: TLayoutLocale; inline;
    function GetScript: UScriptCode; inline;
    { the family is monospace and nothing else }
    function IsMonospace: Boolean;
    { with a V, or a U and also those that stand up only in such a text }
    function IsVerticalAnyUpright: Boolean; inline;
    function IsVerticalNonCJKUpright: Boolean; inline;
    function IsVerticalBaseline: Boolean; inline;
    function TypesettingFeatures: TTypesettingFeatures;
    { those of the first go before those of the second }
    function ResolveFontFeatures: TResolvedFontFeatures;
    procedure MergeFontFeatureSettingsWithDescriptor(const Descriptor: TFontFeatureSettings);
    procedure MergeFontVariationSettingsWithDescriptor(const Descriptor: TFontVariationSettings);

    procedure Trace(Visitor: TVisitor);
    { without the families }
    function StyleHash: LongWord;
    function GetHash: LongWord;
    class operator Equal(const A, B: TFontDescription): Boolean;

    property Weight: TFontSelectionValue read FSelection.Weight write FSelection.Weight;
    property Stretch: TFontSelectionValue read FSelection.Width write FSelection.Width;
    property Style: TFontSelectionValue read FSelection.Slope write SetStyle;
    property SelectionRequest: TFontSelectionRequest read FSelection;
    property SyntheticOblique: Boolean read FSyntheticOblique;
    property Orientation: TFontOrientation read FOrientation write SetOrientation;
  end;
  PFontDescription = ^TFontDescription;

function IsVerticalAnyUpright(Orientation: TFontOrientation): Boolean; inline;
function IsVerticalBaseline(Orientation: TFontOrientation): Boolean; inline;
function ShouldTrimAdjacent(Trim: TTextSpacingTrim): Boolean; inline;
function ShouldTrimStartOfParagraph(Trim: TTextSpacingTrim): Boolean; inline;
function ShouldTrimStartOfWrappedLine(Trim: TTextSpacingTrim): Boolean; inline;
function ShouldTrimEnd(Trim: TTextSpacingTrim): Boolean; inline;
{ whether Name, which a style has without quotes, is one of the general families }
function IsGenericFamilyName(const Name: TAtomicString): Boolean;
{ those that New has and Existing has not }
function ResolveFontFeatureSettingsDescriptor(const Existing, New: TFontFeatureSettings): TResolvedFontFeatures;
{ what HarfBuzz is asked for, for all of the text }
function FontFeaturesFromDescription(const Description: TFontDescription): THbFeatures;
{ only what every text has that says nothing about it }
function FontFeaturesAreInitial(const Features: THbFeatures): Boolean;

implementation

uses Math, blink.length_functions;

const
  { of sizes that are told apart }
  kPrecisionMultiplier = 100;

{ whether some letters stand upright in it, though the line goes down }
function IsVerticalAnyUpright(Orientation: TFontOrientation): Boolean;
begin
  Result := Orientation in [kFontVerticalMixed, kFontVerticalUpright];
end;

function IsVerticalBaseline(Orientation: TFontOrientation): Boolean;
begin
  Result := Orientation <> kFontHorizontal;
end;

{ brackets next to each other lose the room between them }
function ShouldTrimAdjacent(Trim: TTextSpacingTrim): Boolean;
begin
  Result := Trim <> kSpaceAll;
end;

function ShouldTrimStartOfParagraph(Trim: TTextSpacingTrim): Boolean;
begin
  Result := Trim = kTrimStart;
end;

{ whether a bracket at the very beginning loses its room }
function ShouldTrimStartOfWrappedLine(Trim: TTextSpacingTrim): Boolean;
begin
  Result := Trim in [kSpaceFirst, kTrimStart];
end;

{ the end of a line is trimmed only where it doesn't fit otherwise }
function ShouldTrimEnd(Trim: TTextSpacingTrim): Boolean;
begin
  Result := Trim <> kSpaceAll;
end;

{ the names that CSS knows without quotes }
function IsGenericFamilyName(const Name: TAtomicString): Boolean;
var S: UnicodeString;
begin
  S := Name.Text;
  Result := (S = 'cursive') or (S = 'fantasy') or (S = 'monospace') or (S = 'sans-serif') or (S = 'serif')
    or (S = 'system-ui') or (S = 'math');
end;

{ TFontFamily }

class function TFontFamily.Create(const AName: TAtomicString; AnIsGeneric: Boolean): TFontFamily;
begin
  Result.Name := AName;
  Result.IsGeneric := AnIsGeneric;
end;

class operator TFontFamily.Equal(const A, B: TFontFamily): Boolean;
begin
  Result := (A.Name = B.Name) and (A.IsGeneric = B.IsGeneric);
end;

{ TVariantLigatures }

class function TVariantLigatures.Create(State: TLigaturesState): TVariantLigatures;
begin
  Result.Common := State;
  Result.Discretionary := State;
  Result.Historical := State;
  Result.Contextual := State;
end;

class operator TVariantLigatures.Equal(const A, B: TVariantLigatures): Boolean;
begin
  Result := (A.Common = B.Common) and (A.Discretionary = B.Discretionary) and (A.Historical = B.Historical)
    and (A.Contextual = B.Contextual);
end;

{ TFontVariantEastAsian }

function TFontVariantEastAsian.IsAllNormal: Boolean;
begin
  Result := (Form = kNormalForm) and (Width = kNormalEastAsianWidth) and not Ruby;
end;

class operator TFontVariantEastAsian.Equal(const A, B: TFontVariantEastAsian): Boolean;
begin
  Result := (A.Form = B.Form) and (A.Width = B.Width) and (A.Ruby = B.Ruby);
end;

{ TFontVariantNumeric }

function TFontVariantNumeric.IsAllNormal: Boolean;
begin
  Result := (Figure = kNormalFigure) and (Spacing = kNormalSpacing) and (Fraction = kNormalFraction) and not Ordinal
    and not SlashedZero;
end;

class operator TFontVariantNumeric.Equal(const A, B: TFontVariantNumeric): Boolean;
begin
  Result := (A.Figure = B.Figure) and (A.Spacing = B.Spacing) and (A.Fraction = B.Fraction)
    and (A.Ordinal = B.Ordinal) and (A.SlashedZero = B.SlashedZero);
end;

{ TFontSizeAdjust }

class function TFontSizeAdjust.Create(AValue: Single; AMetric: TFontSizeAdjustMetric;
  AnIsFromFont: Boolean): TFontSizeAdjust;
begin
  Result.Value := AValue;
  Result.Metric := AMetric;
  Result.IsFromFont := AnIsFromFont;
end;

class function TFontSizeAdjust.None: TFontSizeAdjust;
begin
  Result := TFontSizeAdjust.Create(-1);
end;

function TFontSizeAdjust.IsSet: Boolean;
begin
  Result := (Value <> -1) or IsFromFont;
end;

class operator TFontSizeAdjust.Equal(const A, B: TFontSizeAdjust): Boolean;
begin
  Result := (A.Value = B.Value) and (A.Metric = B.Metric) and (A.IsFromFont = B.IsFromFont);
end;

{ features and variations }

class function TFontFeatureValue.Create(ATag: TFontTag; AValue: LongWord): TFontFeatureValue;
begin
  Result.Tag := ATag;
  Result.Value := AValue;
end;

class function TFontVariationAxis.Create(ATag: TFontTag; AValue: Single): TFontVariationAxis;
begin
  Result.Tag := ATag;
  Result.Value := AValue;
end;

{ the order counts too, as the same features in another order may do something
  else }
function SameFeatures(const A, B: TArray<TFontFeatureValue>): Boolean;
var I: LongInt;
begin
  if Length(A) <> Length(B) then Exit(False);
  for I := 0 to High(A) do
    if (A[I].Tag <> B[I].Tag) or (A[I].Value <> B[I].Value) then Exit(False);
  Result := True;
end;

{ only the name counts, not the value }
function HasFeature(const Features: TArray<TFontFeatureValue>; Tag: TFontTag): Boolean;
var Feature: TFontFeatureValue;
begin
  for Feature in Features do
    if Feature.Tag = Tag then Exit(True);
  Result := False;
end;

{ what the page says for an element is stronger than what it says for the font }
function ResolveFontFeatureSettingsDescriptor(const Existing, New: TFontFeatureSettings): TResolvedFontFeatures;
var Feature: TFontFeatureValue;
begin
  Result := nil;
  for Feature in New do
    if not HasFeature(Existing, Feature.Tag) then Insert(Feature, Result, Length(Result));
end;

{ the many properties of CSS become the four letters that a font knows }
function FontFeaturesFromDescription(const Description: TFontDescription): THbFeatures;
var List: THbFeatures;

  { the later ones win if a name is there twice }
  procedure Add(const Name: AnsiString; Value: LongWord);
  begin
    Insert(HbFeature(HbTag(Name), Value), List, Length(List));
  end;

const
  kForms: array[TEastAsianForm] of AnsiString = ('', 'jp78', 'jp83', 'jp90', 'jp04', 'smpl', 'trad');
var
  IsHorizontal, DefaultIsOff, HasLetterSpacing, EnableChws: Boolean; Chws, Halt, Palt: AnsiString;
  Setting: TFontFeatureValue;
begin
  List := nil;
  { vertical text has its own names for the same things }
  IsHorizontal := not Description.IsVerticalAnyUpright;
  { kerning is on in HarfBuzz, so it only has to be turned off }
  if Description.Kerning = kNoneKerning then
    if IsHorizontal then Add('kern', 0) else Add('vkrn', 0);

  { speed is more important there than ligatures }
  DefaultIsOff := Description.TextRendering = kOptimizeSpeed;
  HasLetterSpacing := Description.LetterSpacing <> 0;
  { a ligature can't be spread, so letter-spacing turns them all off }
  with Description.Ligatures do
  begin
    if HasLetterSpacing or (Common = kDisabledLigaturesState)
      or (Common = kNormalLigaturesState) and DefaultIsOff then
    begin
      Add('liga', 0);
      Add('clig', 0);
    end;
    if not HasLetterSpacing and (Discretionary = kEnabledLigaturesState) then Add('dlig', 1);
    if not HasLetterSpacing and (Historical = kEnabledLigaturesState) then Add('hlig', 1);
    if HasLetterSpacing or (Contextual = kDisabledLigaturesState)
      or (Contextual = kNormalLigaturesState) and DefaultIsOff then Add('calt', 0);
  end;

  { narrow forms, to put two or three letters into one square }
  case Description.WidthVariant of
    kHalfWidth: Add('hwid', 1);
    kThirdWidth: Add('twid', 1);
    kQuarterWidth: Add('qwid', 1);
  end;

  { the forms of old standards, for names that must be written so }
  with Description.VariantEastAsian do
  begin
    if Form <> kNormalForm then Add(kForms[Form], 1);
    case Width of
      kFullEastAsianWidth: Add('fwid', 1);
      kProportionalEastAsianWidth: Add('pwid', 1);
    end;
    if Ruby then Add('ruby', 1);
  end;

  { how digits look and whether they stand in columns }
  with Description.VariantNumeric do
  begin
    case Figure of
      kLiningNums: Add('lnum', 1);
      kOldstyleNums: Add('onum', 1);
    end;
    case Spacing of
      kProportionalNums: Add('pnum', 1);
      kTabularNums: Add('tnum', 1);
    end;
    case Fraction of
      kStackedFractions: Add('afrc', 1);
      kDiagonalFractions: Add('frac', 1);
    end;
    if Ordinal then Add('ordn', 1);
    if SlashedZero then Add('zero', 1);
  end;

  { contextual spacing of brackets and the like is on, unless there is something with which it doesn't go }
  if IsHorizontal then
  begin
    Chws := 'chws';
    Halt := 'halt';
    Palt := 'palt';
  end
  else begin
    Chws := 'vchw';
    Halt := 'vhal';
    Palt := 'vpal';
  end;
  { the space between brackets that follow each other }
  EnableChws := ShouldTrimAdjacent(Description.TextSpacingTrim);
  { what the page gives by name comes after all that CSS found out }
  for Setting in Description.FeatureSettings do
  begin
    Insert(HbFeature(Setting.Tag, Setting.Value), List, Length(List));
    if (Setting.Tag = HbTag(Chws))
      or (Setting.Value <> 0) and ((Setting.Tag = HbTag(Halt)) or (Setting.Tag = HbTag(Palt))) then EnableChws := False;
  end;
  if EnableChws then Add(Chws, 1);

  { small letters below or above the line }
  case Description.VariantPosition of
    kSubVariantPosition: Add('subs', 1);
    kSuperVariantPosition: Add('sups', 1);
  end;
  Result := List;
end;

{ lets short words be kept from one text to another without looking at the
  features }
function FontFeaturesAreInitial(const Features: THbFeatures): Boolean;
begin
  Result := (Length(Features) = 1) and (Features[0].Tag = HbTag('chws')) and (Features[0].Value = 1);
end;

{ TFontDescription }

{ the values that an element has if no style says anything }
class function TFontDescription.Create: TFontDescription;
begin
  Result := Default(TFontDescription);
  Result.SizeAdjust := TFontSizeAdjust.None;
  Result.LetterSpacingLength := TLength.FromPixels(0);
  Result.WordSpacingLength := TLength.FromPixels(0);
  Result.FSelection := TFontSelectionRequest.Create(kNormalWeightValue, kNormalWidthValue, kNormalSlopeValue);
  Result.SyntheticBoldAllowed := True;
  Result.SyntheticItalicAllowed := True;
  Result.SyntheticSmallCapsAllowed := True;
end;

{ the steps of the word lighter in CSS }
class function TFontDescription.LighterWeight(const W: TFontSelectionValue): TFontSelectionValue;
var V: Single;
begin
  V := W.ToFloat;
  if V < 100 then Exit(W);
  if V < 550 then Exit(TFontSelectionValue.Create(100));
  if V < 750 then Exit(TFontSelectionValue.Create(400));
  Result := TFontSelectionValue.Create(700);
end;

{ and of bolder }
class function TFontDescription.BolderWeight(const W: TFontSelectionValue): TFontSelectionValue;
var V: Single;
begin
  V := W.ToFloat;
  if V < 350 then Exit(TFontSelectionValue.Create(400));
  if V < 550 then Exit(TFontSelectionValue.Create(700));
  if V < 900 then Exit(TFontSelectionValue.Create(900));
  Result := W;
end;

procedure TFontDescription.SetWeight(const Value: TFontSelectionValue);
begin
  FSelection.Weight := Value;
end;

procedure TFontDescription.SetStretch(const Value: TFontSelectionValue);
begin
  FSelection.Width := Value;
end;

{ the slant as it was asked for is kept, as the direction of the text may change
  later }
procedure TFontDescription.SetStyle(const Value: TFontSelectionValue);
begin
  FSelection.Slope := Value;
  FOriginalSlope := Value;
  UpdateSyntheticOblique;
end;

{ which slant is possible depends on it }
procedure TFontDescription.SetOrientation(Value: TFontOrientation);
begin
  FOrientation := Value;
  UpdateSyntheticOblique;
end;

{ in vertical text whoever draws slants the letters the other way himself }
procedure TFontDescription.UpdateSyntheticOblique;
begin
  FSyntheticOblique := IsVerticalAnyUpright and (FOriginalSlope < kNormalSlopeValue);
  if FSyntheticOblique then FSelection.Slope := kNormalSlopeValue else FSelection.Slope := FOriginalSlope;
end;

{ what a font manager is asked for }
function TFontDescription.SkiaFontStyle: TSkFontStyle;
var Width: LongInt; Slant: TSkFontSlant;
begin
  Width := kSkNormalWidth;
  { Chromium asks for each narrower width on its own, so that all of them end as this one }
  if Stretch <= kSemiCondensedWidthValue then Width := 4;
  if Stretch >= kSemiExpandedWidthValue then Width := 6;
  if Stretch >= kExpandedWidthValue then Width := 7;
  if Stretch >= kExtraExpandedWidthValue then Width := 8;
  if Stretch >= kUltraExpandedWidthValue then Width := 9;
  if Style > kItalicSlopeValue then Slant := kObliqueSlant
  else if Style > kNormalSlopeValue then Slant := kItalicSlant
  else Slant := kUprightSlant;
  { a weight is always from 1 to 1000 }
  Result := TSkFontStyle.Create(Trunc(Weight.ToFloat), Width, Slant);
end;

{ the other way: from a font that was chosen to what a style would say }
procedure TFontDescription.UpdateFromSkiaFontStyle(const Style_: TSkFontStyle);
{ the widths of CSS in percent, by the numbers that font files use }
const kWidths: array[1..9] of Single = (50, 62.5, 75, 87.5, 100, 112.5, 125, 150, 200);
begin
  Weight := TFontSelectionValue.Create(Style_.Weight);
  Stretch := TFontSelectionValue.Create(kWidths[Style_.Width]);
  if Style_.Slant = kObliqueSlant then Style := kItalicSlopeValue else Style := kNormalSlopeValue;
end;

function TFontDescription.HasSizeAdjust: Boolean;
begin
  Result := SizeAdjust.IsSet;
end;

{ rounded to hundredths, so that tiny differences don't make new fonts }
function TFontDescription.EffectiveFontSize: Single;
var Size: Single;
begin
  { with font-size-adjust the size was worked out from the height of the
    letters }
  if HasSizeAdjust or FHasSizeAdjustDescriptor then Size := AdjustedSize else Size := ComputedSize;
  Size := Size * kPrecisionMultiplier;
  Result := Single(Floor(Size)) / kPrecisionMultiplier;
end;

{ the same proportion for the size without zoom }
function TFontDescription.AdjustedSpecifiedSize: Single;
begin
  Result := SpecifiedSize;
  if HasSizeAdjust or FHasSizeAdjustDescriptor then Result := Result * (AdjustedSize / ComputedSize);
end;

{ to the nearest whole pixel }
function TFontDescription.ComputedPixelSize: LongInt;
begin
  Result := Trunc(ComputedSize + Single(0.5));
end;

{ a value of the style itself is stronger than that of the font }
function TFontDescription.SizeAdjustedFontDescription(Factor: Single): TFontDescription;
begin
  Result := Self;
  if HasSizeAdjust then Exit;
  Result.AdjustedSize := ComputedSize * Factor;
  Result.FHasSizeAdjustDescriptor := True;
end;

{ a part in percent is one of the size of the font }
function SpacingOf(const Spacing: TLength; Size: Single): Single;
begin
  if Spacing.IsFixed then Result := Spacing.Pixels
  else if Spacing.IsPercent then Result := Spacing.Percent / 100 * Size
  else Result := FloatValueForLength(Spacing, Size);
end;

function TFontDescription.LetterSpacing: Single;
begin
  Result := SpacingOf(LetterSpacingLength, ComputedSize);
end;

function TFontDescription.WordSpacing: Single;
begin
  Result := SpacingOf(WordSpacingLength, ComputedSize);
end;

function TFontDescription.LocaleOrDefault: TLayoutLocale;
begin
  Result := TLayoutLocale.ValueOrDefault(Locale);
end;

function TFontDescription.GetScript: UScriptCode;
begin
  Result := LocaleOrDefault.GetScript;
end;

function TFontDescription.IsMonospace: Boolean;
begin
  Result := (Length(Family) = 1) and Family[0].IsGeneric and (Family[0].Name.Text = 'monospace');
end;

function TFontDescription.IsVerticalAnyUpright: Boolean;
begin
  Result := blink.font_description.IsVerticalAnyUpright(FOrientation);
end;

function TFontDescription.IsVerticalNonCJKUpright: Boolean;
begin
  Result := FOrientation = kFontVerticalUpright;
end;

function TFontDescription.IsVerticalBaseline: Boolean;
begin
  Result := FOrientation <> kFontHorizontal;
end;

{ what a shaper has to look at; some text needs none of it }
function TFontDescription.TypesettingFeatures: TTypesettingFeatures;
begin
  Result := [];
  if TextRendering in [kGeometricPrecision, kOptimizeLegibility] then
    Result := [kTypesettingKerning, kTypesettingLigatures];
  case Kerning of
    kNoneKerning: Exclude(Result, kTypesettingKerning);
    kNormalKerning: Include(Result, kTypesettingKerning);
  end;
  { with space between letters there are none }
  if LetterSpacingLength.IsZero then
  begin
    case Ligatures.Common of
      kDisabledLigaturesState: Exclude(Result, kTypesettingLigatures);
      kEnabledLigaturesState: Include(Result, kTypesettingLigatures);
    end;
    if (Ligatures.Discretionary = kEnabledLigaturesState) or (Ligatures.Historical = kEnabledLigaturesState)
      or (Ligatures.Contextual = kEnabledLigaturesState) then Include(Result, kTypesettingLigatures);
  end;
  if VariantCaps <> kCapsNormal then Include(Result, kTypesettingCaps);
end;

{ a feature that the style itself chooses is not taken from the font a second
  time }
function TFontDescription.ResolveFontFeatures: TResolvedFontFeatures;
var Feature: TFontFeatureValue;
begin
  Result := Copy(VariantAlternates);
  for Feature in DescriptorFeatures do
    if not HasFeature(VariantAlternates, Feature.Tag) then Insert(Feature, Result, Length(Result));
end;

procedure TFontDescription.MergeFontFeatureSettingsWithDescriptor(const Descriptor: TFontFeatureSettings);
begin
  DescriptorFeatures := ResolveFontFeatureSettingsDescriptor(FeatureSettings, Descriptor);
end;

{ the same for axes: only those that the style does not name }
procedure TFontDescription.MergeFontVariationSettingsWithDescriptor(const Descriptor: TFontVariationSettings);
var Merged: TFontVariationSettings; Axis, Known: TFontVariationAxis; IsNew: Boolean; I, J: LongInt;
begin
  Merged := Copy(VariationSettings);
  for Axis in Descriptor do
  begin
    IsNew := True;
    for Known in VariationSettings do IsNew := IsNew and (Known.Tag <> Axis.Tag);
    if IsNew then Insert(Axis, Merged, Length(Merged));
  end;
  { by their tags }
  for I := 1 to High(Merged) do
  begin
    Axis := Merged[I];
    J := I;
    while (J > 0) and (Merged[J - 1].Tag > Axis.Tag) do
    begin
      Merged[J] := Merged[J - 1];
      Dec(J);
    end;
    Merged[J] := Axis;
  end;
  VariationSettings := Merged;
end;

procedure TFontDescription.Trace(Visitor: TVisitor);
begin
  LetterSpacingLength.Trace(Visitor);
  WordSpacingLength.Trace(Visitor);
end;

{ the usual way to mix one more number into a hash }
procedure AddToHash(var Hash: LongWord; Key: LongWord); overload; inline;
begin
  Hash := ((Hash shl 5) + Hash) xor Key;
end;

{ a number with a fraction goes in by its bits }
procedure AddToHash(var Hash: LongWord; Value: Single); overload; inline;
begin
  { 0 and -0 are the same }
  if Value = 0 then AddToHash(Hash, LongWord(0)) else AddToHash(Hash, PLongWord(@Value)^);
end;

{ it need not tell all lengths apart, only most }
function HashOfLength(const L: TLength): LongWord;
begin
  if L.IsFixed then Exit(Trunc(L.Pixels * 64));
  if L.IsPercent then Exit(Trunc(L.Percent * 64) xor $40000000);
  Result := 1;
end;

{ equal styles must have equal hashes; other styles may }
function TFontDescription.StyleHash: LongWord;
var Feature: TFontFeatureValue; Axis: TFontVariationAxis;

  procedure AddFeatures(const Features: TArray<TFontFeatureValue>);
  begin
    for Feature in Features do
    begin
      AddToHash(Result, Feature.Tag);
      AddToHash(Result, Feature.Value);
    end;
  end;

begin
  Result := 0;
  AddFeatures(FeatureSettings);
  AddFeatures(VariantAlternates);
  for Axis in VariationSettings do
  begin
    AddToHash(Result, Axis.Tag);
    AddToHash(Result, Axis.Value);
  end;
  AddToHash(Result, LongWord(LanguageOverride.Hash));
  { an address; the lowest bits are always the same }
  AddToHash(Result, LongWord(PtrUInt(Locale) shr 4));
  AddToHash(Result, SpecifiedSize);
  AddToHash(Result, ComputedSize);
  AddToHash(Result, AdjustedSize);
  AddToHash(Result, HashOfLength(LetterSpacingLength));
  AddToHash(Result, HashOfLength(WordSpacingLength));
  { what has only a few values is packed, to have less to mix }
  AddToHash(Result, LongWord(Ord(FOrientation) or Ord(GenericFamily) shl 2 or Ord(IsAbsoluteSize) shl 5
    or Ord(Kerning) shl 6 or Ord(Ligatures.Common) shl 8 or Ord(Ligatures.Discretionary) shl 10
    or Ord(Ligatures.Historical) shl 12 or Ord(Ligatures.Contextual) shl 14 or Ord(KeywordSize) shl 16
    or Ord(VariantCaps) shl 20 or Ord(WidthVariant) shl 23 or Ord(TextRendering) shl 25 or Ord(FontSmoothing) shl 27));
  AddToHash(Result, LongWord(Ord(VariantNumeric.Figure) or Ord(VariantNumeric.Spacing) shl 2
    or Ord(VariantNumeric.Fraction) shl 4 or Ord(VariantNumeric.Ordinal) shl 6 or Ord(VariantNumeric.SlashedZero) shl 7
    or Ord(VariantEastAsian.Form) shl 8 or Ord(VariantEastAsian.Width) shl 11 or Ord(VariantEastAsian.Ruby) shl 13
    or Ord(VariantPosition) shl 14 or Ord(VariantEmoji) shl 16 or Ord(TextSpacingTrim) shl 18
    or Ord(OpticalSizing) shl 20 or Ord(SyntheticBoldAllowed) shl 21 or Ord(SyntheticItalicAllowed) shl 22
    or Ord(SyntheticSmallCapsAllowed) shl 23 or Ord(SyntheticBold) shl 24 or Ord(SyntheticItalic) shl 25
    or Ord(SubpixelAscentDescent) shl 26 or Ord(FHasSizeAdjustDescriptor) shl 27));
  AddToHash(Result,
    LongWord(LongInt(FSelection.Weight.RawValue)) shl 16 xor LongWord(LongInt(FSelection.Width.RawValue)));
  AddToHash(Result, LongWord(LongInt(FSelection.Slope.RawValue)));
  AddToHash(Result, SizeAdjust.Value);
  AddToHash(Result, LongWord(Ord(SizeAdjust.Metric) or Ord(SizeAdjust.IsFromFont) shl 4));
end;

{ the names count too, in their order }
function TFontDescription.GetHash: LongWord;
var Item: TFontFamily;
begin
  Result := StyleHash;
  for Item in Family do
  begin
    AddToHash(Result, LongWord(Ord(Item.IsGeneric)));
    AddToHash(Result, LongWord(Item.Name.Hash));
  end;
end;

{ the lengths first, as they are quick and decide most cases }
class operator TFontDescription.Equal(const A, B: TFontDescription): Boolean;
var I: LongInt;
begin
  Result := (Length(A.Family) = Length(B.Family)) and (Length(A.VariationSettings) = Length(B.VariationSettings))
    and (A.GenericFamily = B.GenericFamily) and (A.SpecifiedSize = B.SpecifiedSize)
    and (A.ComputedSize = B.ComputedSize)
    and (A.AdjustedSize = B.AdjustedSize) and (A.KeywordSize = B.KeywordSize) and (A.IsAbsoluteSize = B.IsAbsoluteSize)
    and (A.SizeAdjust = B.SizeAdjust) and (A.Locale = B.Locale) and (A.Kerning = B.Kerning)
    and (A.Ligatures = B.Ligatures) and (A.VariantCaps = B.VariantCaps) and (A.VariantNumeric = B.VariantNumeric)
    and (A.VariantEastAsian = B.VariantEastAsian) and (A.VariantPosition = B.VariantPosition)
    and (A.VariantEmoji = B.VariantEmoji) and (A.LanguageOverride = B.LanguageOverride)
    and (A.LetterSpacingLength = B.LetterSpacingLength) and (A.WordSpacingLength = B.WordSpacingLength)
    and (A.WidthVariant = B.WidthVariant) and (A.TextRendering = B.TextRendering)
    and (A.TextSpacingTrim = B.TextSpacingTrim) and (A.FontSmoothing = B.FontSmoothing)
    and (A.OpticalSizing = B.OpticalSizing) and (A.SyntheticBoldAllowed = B.SyntheticBoldAllowed)
    and (A.SyntheticItalicAllowed = B.SyntheticItalicAllowed)
    and (A.SyntheticSmallCapsAllowed = B.SyntheticSmallCapsAllowed) and (A.SyntheticBold = B.SyntheticBold)
    and (A.SyntheticItalic = B.SyntheticItalic) and (A.SubpixelAscentDescent = B.SubpixelAscentDescent)
    and (A.FOrientation = B.FOrientation) and (A.FSelection = B.FSelection)
    and (A.FSyntheticOblique = B.FSyntheticOblique) and (A.FHasSizeAdjustDescriptor = B.FHasSizeAdjustDescriptor)
    and SameFeatures(A.FeatureSettings, B.FeatureSettings) and SameFeatures(A.VariantAlternates, B.VariantAlternates);
  if not Result then Exit;
  for I := 0 to High(A.Family) do
    if not (A.Family[I] = B.Family[I]) then Exit(False);
  for I := 0 to High(A.VariationSettings) do
    if (A.VariationSettings[I].Tag <> B.VariationSettings[I].Tag)
      or (A.VariationSettings[I].Value <> B.VariationSettings[I].Value) then Exit(False);
end;

end.
