{ blink.simple_font_data - one font in one size: its letters, their widths, and its measures. After Chromium 150's
  third_party/blink/renderer/platform/fonts/ simple_font_data.cc, font_platform_data.cc, font_metrics.cc, font_data.h,
  custom_font_data.h, shaping/harfbuzz_face.cc, shaping/harfbuzz_font_data.h, shaping/variation_selector_mode.cc,
  skia/skia_text_metrics.cc, opentype/open_type_vertical_data.cc, opentype/open_type_baseline_metrics.cc and
  opentype/color_table_lookup.cc. Copyright (C) 2005, 2008, 2010 Apple Inc., 2006 Alexey Proskuryakov, 2006-2013
  Google Inc., 2011-2025 The Chromium Authors, 2012 Koji Ishii; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - These classes know each other, so they share a unit.
  - Hinting is off, and letters are placed at fractions of pixels, as in Chromium on Linux when the settings of
    fontconfig say so. Only a font of nothing but pictures is placed at whole pixels, if a page names it. The table
    VDMX is not read.
  - HasSpaceInLigaturesOrKerning is missing; only a canvas asks for it. GlyphForMathCharacter will come with MathML.
  - How the Chinese and Japanese punctuation of a font looks is worked out by blink.han_kerning, which puts itself in
    OnHanKerningData. }
unit blink.simple_font_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$excessprecision off}{$Q-}{$R-}

interface

uses base.memory.scoped_refptr, gfx.geometry, blink.heap, blink.optional, blink.layout_unit, blink.layout_locale,
  blink.character, blink.unicode_range_set, blink.font_description, blink.font_metrics, skia.typeface, skia.font,
  harfbuzz.layout;

const
  { a font has the character, but not in the form that the selector behind it asks for }
  kUnmatchedVSGlyphId = $FFFFFFFF;

type
  TGlyph = TSkGlyphID;

  TVariationSelectorMode = (kUseSpecifiedVariationSelector, kIgnoreVariationSelector, kForceVariationSelector15,
    kForceVariationSelector16, kUseUnicodeDefaultPresentation);

  { widths and heights for vertical text }
  TOpenTypeVerticalData = class
  private
    FAdvanceWidths, FAdvanceHeights: TArray<Word>;
    FTopSideBearings: TArray<SmallInt>;
    FOriginGlyphs: TArray<Word>;
    FOrigins: TArray<SmallInt>;
    FDefaultOriginY: SmallInt;
    FSizePerUnit, FAscentFallback: Single;
    FHeightFallback: LongInt;
    procedure LoadMetrics(Typeface: TSkTypeface);
  public
    constructor Create(Typeface: TSkTypeface);
    procedure SetScaleAndFallbackMetrics(SizePerUnit, Ascent: Single; Height: LongInt);
    function AdvanceHeight(Glyph: TGlyph): Single;
    { from the origin for vertical text to that for horizontal text }
    procedure GetVerticalTranslation(const Font: TSkFont; Glyph: TGlyph; out X, Y: Single);
  end;

  { what HarfBuzz asks about the glyphs of a typeface. It serves all sizes, one after the other }
  THarfBuzzFont = class(THbFont)
  private
    FFont: TSkFont;
    FRangeSet: TUnicodeRangeSet;
    FSizePerUnit, FAscentFallback, FHeightFallback: Single;
    FVerticalData: TOpenTypeVerticalData;
    { 0: not known, 1: none, 2: it has pictures with colours }
    FColorTables: Byte;
    function Lookup(C, Selector: LongWord; out Glyph: LongWord): Boolean;
    function HasColorTable: Boolean;
    function VerticalData: TOpenTypeVerticalData;
  public
    destructor Destroy; override;
    function NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean; override;
    function VariationGlyph(C, Selector: LongWord; out Glyph: LongWord): Boolean; override;
    function GlyphHAdvance(Glyph: LongWord): LongInt; override;
    function GlyphVAdvance(Glyph: LongWord): LongInt; override;
    function GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean; override;
    function GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean; override;
  end;

  { one for each typeface }
  THarfBuzzFontData = class(TGarbageCollected)
  private
    FTypeface: scoped_refptr<TSkTypeface>;
    FFace: THbFace;
    FFont: THarfBuzzFont;
  public
    constructor Create(Typeface: TSkTypeface);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TFontPlatformData = class;

  THarfBuzzFace = class(TGarbageCollected)
  private
    FPlatformData: TFontPlatformData;
    FData: THarfBuzzFontData;
  public
    constructor Create(PlatformData: TFontPlatformData);
    procedure Trace(Visitor: TVisitor); override;
    { it is only good until the next one is asked for. RangeSet may be nil }
    function GetScaledFont(RangeSet: TUnicodeRangeSet; IsVertical: Boolean; SpecifiedSize: Single): THbFont; overload;
    function GetScaledFont: THbFont; overload;
    { 0 if there is none }
    function GlyphForCharacter(C: LongInt): TGlyph;
    function GlyphForVariation(C, Selector: LongInt): LongWord;
    { good until another size of the typeface is asked for }
    function VerticalData: TOpenTypeVerticalData;
    { of the plan with which to shape }
    function Face: THbFace;
  end;

  { a typeface in a size, and what is done to it }
  TFontPlatformData = class(TGarbageCollected)
  private
    FTypeface: scoped_refptr<TSkTypeface>;
    FFamily: UnicodeString;
    FSize: Single;
    FSyntheticBold, FSyntheticItalic: Boolean;
    FTextRendering: TTextRenderingMode;
    FOrientation: TFontOrientation;
    FResolvedFeatures: TResolvedFontFeatures;
    FHarfBuzzFace: THarfBuzzFace;
    function GetTypeface: TSkTypeface; inline;
  public
    constructor Create(ATypeface: TSkTypeface; const Family: UnicodeString; ASize: Single; ASyntheticBold,
      ASyntheticItalic: Boolean; ATextRendering: TTextRenderingMode; const Features: TResolvedFontFeatures;
      AnOrientation: TFontOrientation = kFontHorizontal);
    { the same in another size }
    constructor CreateScaled(Source: TFontPlatformData; ASize: Single);
    procedure Trace(Visitor: TVisitor); override;
    { as the font calls itself }
    function FontFamilyName: UnicodeString;
    function GetHarfBuzzFace: THarfBuzzFace;
    function IsVerticalAnyUpright: Boolean;
    function IsVerticalNonCJKUpright: Boolean;
    function FontContainsCharacter(C: LongInt): Boolean;
    function IsOnWholePixels: Boolean;
    function CreateSkFont: TSkFont;
    function IsEqual(Other: TFontPlatformData): Boolean;
    function GetHash: LongWord;
    property Typeface: TSkTypeface read GetTypeface;
    property Size: Single read FSize;
    { change it only in one that nobody else has yet }
    property SyntheticBold: Boolean read FSyntheticBold write FSyntheticBold;
    property SyntheticItalic: Boolean read FSyntheticItalic write FSyntheticItalic;
    property TextRendering: TTextRenderingMode read FTextRendering;
    property Orientation: TFontOrientation read FOrientation;
    property ResolvedFeatures: TResolvedFontFeatures read FResolvedFeatures;
  end;

  { where a font from an @font-face stands }
  TCustomFontData = class(TGarbageCollected)
  public
    procedure BeginLoadIfNeeded; virtual;
    function IsLoading: Boolean; virtual;
    function IsLoadingFallback: Boolean; virtual;
    function ShouldSkipDrawing: Boolean; virtual;
    function IsPendingDataUrl: Boolean; virtual;
  end;

  TSimpleFontData = class;

  { one font, or several for different characters }
  TFontData = class(TGarbageCollected)
  public
    function FontDataForCharacter(C: LongInt): TSimpleFontData; virtual; abstract;
    function IsCustomFont: Boolean; virtual; abstract;
    function IsLoading: Boolean; virtual; abstract;
    function IsLoadingFallback: Boolean; virtual; abstract;
    function IsSegmented: Boolean; virtual; abstract;
    function ShouldSkipDrawing: Boolean; virtual; abstract;
  end;

  { what an @font-face says instead of the font, as parts of the size }
  TFontMetricsOverride = record
    Ascent, Descent, LineGap: TOptional<Single>;
    class function None: TFontMetricsOverride; static;
    class operator Equal(const A, B: TFontMetricsOverride): Boolean;
  end;

  TFontVerticalPositionType = (kTextTop, kTextBottom, kTopOfEmHeight, kBottomOfEmHeight);

  { how the punctuation of a font sits in its square }
  THanKerningFontData = record
    HasAlternateSpacing, HasContextualSpacing, IsQuoteFullwidth: Boolean;
    TypeForDot, TypeForColon, TypeForSemicolon: THanKerningCharType;
  end;

  TSimpleFontData = class(TFontData)
  private type
    THanKerningCacheEntry = record
      Locale: TLayoutLocale;
      IsHorizontal: Boolean;
      Data: THanKerningFontData;
    end;
    { the bounds of 64 glyphs that follow each other, and one bit for each that is known }
    TGlyphBounds = record
      Known: QWord;
      { empty if none is }
      Bounds: array of TRectF;
    end;
  private
    { Of the glyphs that were asked for. For each the whole outline has to be read, and painting asks for all letters in
      the window each time. }
    FBounds: array of TGlyphBounds;
    FFontMetrics: TFontMetrics;
    FMaxCharWidth, FAvgCharWidth: Single;
    FPlatformData: TFontPlatformData;
    FFont: TSkFont;
    FSpaceGlyph, FZeroGlyph: TGlyph;
    FSpaceWidth: Single;
    FSmallCaps, FEmphasisMark: TSimpleFontData;
    FCustomFontData: TCustomFontData;
    FHasIdeographicWidth, FHasIdeographicHeight: Boolean;
    FIdeographicWidth, FIdeographicHeight: TOptional<Single>;
    FHanKerningCache: array[0..1] of THanKerningCacheEntry;
    FNormalizedTypo: TFontHeight;
    procedure PlatformInit(SubpixelAscentDescent: Boolean; const MetricsOverride: TFontMetricsOverride);
    procedure PlatformGlyphInit;
    function CreateScaledFontData(const Description: TFontDescription; Factor: Single): TSimpleFontData;
    procedure ComputeNormalizedTypoAscentAndDescent;
    function TrySetNormalizedTypoAscentAndDescent(Ascent, Descent: Single): Boolean;
    function ZeroInlineSize: Single;
  public
    { what has been shaped in it; only blink.shape_cache knows what it is }
    ShapeCache: TGarbageCollected;
    constructor Create(PlatformData: TFontPlatformData; CustomData: TCustomFontData = nil); overload;
    constructor Create(PlatformData: TFontPlatformData; CustomData: TCustomFontData; SubpixelAscentDescent: Boolean;
      const MetricsOverride: TFontMetricsOverride); overload;
    procedure Trace(Visitor: TVisitor); override;
    function FontDataForCharacter(C: LongInt): TSimpleFontData; override;
    function IsCustomFont: Boolean; override;
    function IsLoading: Boolean; override;
    function IsLoadingFallback: Boolean; override;
    function IsSegmented: Boolean; override;
    function ShouldSkipDrawing: Boolean; override;
    function IsPendingDataUrlCustomFont: Boolean;

    { smaller ones, for small capitals and for the marks of text-emphasis }
    function SmallCapsFontData(const Description: TFontDescription): TSimpleFontData;
    function EmphasisMarkFontData(const Description: TFontDescription): TSimpleFontData;
    function MetricsOverriddenFontData(const MetricsOverride: TFontMetricsOverride): TSimpleFontData;

    function GlyphForCharacter(C: LongInt): TGlyph;
    function WidthForGlyph(Glyph: TGlyph): Single;
    { in whole pixels around it, unless the font is very big }
    function BoundsForGlyph(Glyph: TGlyph): TRectF;
    function PreciseBoundsForGlyph(Glyph: TGlyph): TRectF;

    { a square letter such as U+6C34, along the line }
    function IdeographicInlineSize: TOptional<Single>;
    function IdeographicAdvanceWidth: TOptional<Single>;
    function IdeographicAdvanceHeight: TOptional<Single>;
    { what text-autospace adds }
    function TextAutoSpaceInlineSize: Single;
    { ascent and descent of the letters without what is around them: together they are the size }
    function NormalizedTypoAscentAndDescent(Baseline: TFontBaseline = kAlphabeticBaseline): TFontHeight;
    function NormalizedTypoAscent(Baseline: TFontBaseline = kAlphabeticBaseline): TLayoutUnit;
    function NormalizedTypoDescent(Baseline: TFontBaseline = kAlphabeticBaseline): TLayoutUnit;
    function VerticalPosition(Position: TFontVerticalPositionType; Baseline: TFontBaseline): TLayoutUnit;
    function InternalLeading: Single;
    function HanKerningData(Locale: TLayoutLocale; IsHorizontal: Boolean): THanKerningFontData;

    property PlatformData: TFontPlatformData read FPlatformData;
    property FontMetrics: TFontMetrics read FFontMetrics;
    property SkFont: TSkFont read FFont;
    property CustomFontData: TCustomFontData read FCustomFontData;
    property MaxCharWidth: Single read FMaxCharWidth;
    property AvgCharWidth: Single read FAvgCharWidth;
    property SpaceWidth: Single read FSpaceWidth;
    property SpaceGlyph: TGlyph read FSpaceGlyph;
    property ZeroGlyph: TGlyph read FZeroGlyph;
  end;

var
  { while text is shaped: what to make of the selectors for pictures }
  VariationSelectorMode: TVariationSelectorMode = kUseSpecifiedVariationSelector;
  OnHanKerningData: procedure(Font: TSimpleFontData; Locale: TLayoutLocale; IsHorizontal: Boolean;
    out Data: THanKerningFontData);

function GetVariationSelectorModeFromFontVariantEmoji(Emoji: TFontVariantEmoji): TVariationSelectorMode;
function IsLineOverSide(Position: TFontVerticalPositionType): Boolean; inline;
procedure AscentDescentWithHacks(const Font: TSkFont; SubpixelAscentDescent, AvoidsCutLetters: Boolean;
  const MetricsOverride: TFontMetricsOverride; out Ascent, Descent: Single);
function TypefaceHasAnySupportedColorTable(Typeface: TSkTypeface): Boolean;
{ with 16 bits after the point }
function SkiaScalarToHarfBuzzPosition(Value: Single): LongInt;

implementation

uses Math, skia.rect, base.numerics.safe_conversions, skrifa.font_data, harfbuzz.unicode, harfbuzz.base;

const
  kSmallCapsFontSizeMultiplier: Single = 0.7;
  { half as large as the text above which the marks stand }
  kEmphasisMarkFontSizeMultiplier: Single = 0.5;
  kCjkWaterCharacter = $6C34;

type
  { a table of a font file }
  TTable = skrifa.font_data.TFontData;

  { FontGlobalContext: what is kept as long as the program runs }
  TFontGlobalContext = class(TGarbageCollected)
    { by the numbers of the typefaces; nil where there is none any more }
    HarfBuzzFonts: array of THarfBuzzFontData;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  GlobalContext: TPersistent<TFontGlobalContext>;

{ weak, as the fonts themselves decide how long the data lives }
procedure TFontGlobalContext.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to High(HarfBuzzFonts) do Visitor.TraceWeak(HarfBuzzFonts[I]);
end;

{ opening a font takes long, so all sizes of a typeface share the data }
function GetHarfBuzzFontData(Typeface: TSkTypeface): THarfBuzzFontData;
var Context: TFontGlobalContext; ID: SizeInt;
begin
  if GlobalContext.Obj = nil then GlobalContext.Obj := TFontGlobalContext.Create;
  Context := GlobalContext.Obj;
  ID := Typeface.UniqueID;
  { grows by half, not by one at a time }
  if ID >= Length(Context.HarfBuzzFonts) then SetLength(Context.HarfBuzzFonts, ID + ID div 2 + 8);
  Result := Context.HarfBuzzFonts[ID];
  if Result <> nil then Exit;
  Result := THarfBuzzFontData.Create(Typeface);
  Context.HarfBuzzFonts[ID] := Result;
end;

{ turns the property of CSS into what the shaper has to do with characters that can be pictures }
function GetVariationSelectorModeFromFontVariantEmoji(Emoji: TFontVariantEmoji): TVariationSelectorMode;
begin
  case Emoji of
    kTextVariantEmoji: Result := kForceVariationSelector15;
    kEmojiVariantEmoji: Result := kForceVariationSelector16;
    kUnicodeVariantEmoji: Result := kUseUnicodeDefaultPresentation;
    else Result := kUseSpecifiedVariationSelector;
  end;
end;

{ whether it is above the text or below }
function IsLineOverSide(Position: TFontVerticalPositionType): Boolean;
begin
  Result := Position in [kTextTop, kTopOfEmHeight];
end;

{ HarfBuzz counts in whole numbers, so the fraction goes into the lower half }
function SkiaScalarToHarfBuzzPosition(Value: Single): LongInt;
begin
  Result := saturated_cast<LongInt>(Value * Single(65536));
end;

{ the three ways to put colours into a font: pictures, coloured outlines and coloured bitmaps }
function TypefaceHasAnySupportedColorTable(Typeface: TSkTypeface): Boolean;

  function Has(const Name: AnsiString): Boolean;
  begin
    Result := not Typeface.Table(Name).IsEmpty;
  end;

begin
  Result := (Typeface <> nil) and (Has('sbix') or (Has('CPAL') and Has('COLR')) or (Has('CBDT') and Has('CBLC')));
end;

{ fonts without outlines stand on whole pixels }
function UsedWidth(const Font: TSkFont; Glyph: TSkGlyphID): Single;
begin
  Result := Font.Width(Glyph);
  if Font.IsOnWholePixels then Result := SkRoundToInt(Result);
end;

function UsedBounds(const Font: TSkFont; Glyph: TSkGlyphID): TRectF;
begin
  Result := Font.Bounds(Glyph);
  if Font.IsOnWholePixels then Result := TRectF.Create(ToEnclosingRect(Result));
end;

{ as floor of the value and a half, in double, as the original computes it }
function RoundToWhole(Value: Single): Single;
begin
  Result := ClampFloor(Value + Double(0.5));
end;

{ the height of a line must be the same as in Chromium, down to the last rounding }
procedure AscentDescentWithHacks(const Font: TSkFont; SubpixelAscentDescent, AvoidsCutLetters: Boolean;
  const MetricsOverride: TFontMetricsOverride; out Ascent, Descent: Single);
var Metrics: TSkFontMetrics;
begin
  Metrics := Font.Metrics;
  { an @font-face may say other heights than the file }
  if MetricsOverride.Ascent.HasValue then Metrics.Ascent := -Font.Size * MetricsOverride.Ascent.Value;
  if MetricsOverride.Descent.HasValue then Metrics.Descent := Font.Size * MetricsOverride.Descent.Value;
  { for very small fonts, whose rounded heights would be too far off }
  if SubpixelAscentDescent and ((-Metrics.Ascent < 3) or (-Metrics.Ascent + Metrics.Descent < 2)) then
  { kept with fractions }
  begin
    Ascent := -Metrics.Ascent;
    Descent := Metrics.Descent;
    Exit;
  end;
  { most heights are whole pixels }
  Ascent := RoundToWhole(-Metrics.Ascent);
  Descent := RoundToWhole(Metrics.Descent);
  { rounding down cuts letters off at the bottom. If asked for, one pixel moves there from above }
  if AvoidsCutLetters and (Descent < Metrics.Descent) and (Ascent >= 1) then
  begin
    Descent := Descent + 1;
    Ascent := Ascent - 1;
  end;
end;

{ TOpenTypeVerticalData }

constructor TOpenTypeVerticalData.Create(Typeface: TSkTypeface);
begin
  inherited Create;
  LoadMetrics(Typeface);
end;

{ reads the tables of the file for vertical text; what is broken or missing is left empty }
procedure TOpenTypeVerticalData.LoadMetrics(Typeface: TSkTypeface);
var Header, Metrics, Origins: TTable; Count, I, Extra: LongInt;
begin
  { the header for horizontal text says how many widths there are }
  Header := Typeface.Table('hhea');
  { too short to have that number }
  if Header.Size < 36 then Exit;
  Count := Header.U16(34);
  Metrics := Typeface.Table('hmtx');
  if (Count = 0) or (Metrics.Size < Count * 4) then Exit;
  SetLength(FAdvanceWidths, Count);
  { four bytes for each: the width, and the space at its left }
  for I := 0 to Count - 1 do FAdvanceWidths[I] := Metrics.U16(4 * I);

  { the same for vertical text }
  Header := Typeface.Table('vhea');
  if Header.Size < 36 then Exit;
  Count := Header.U16(34);
  if Count = 0 then Exit;
  { in fonts with outlines as PostScript has them }
  Origins := Typeface.Table('VORG');
  { the table must be as long as it claims }
  if (Origins.Size >= 8) and (Origins.Size >= 8 + 4 * Origins.U16(6)) then
  begin
    FDefaultOriginY := Origins.I16(4);
    I := Origins.U16(6);
    { at least one, so that a filled list shows that the table was there }
    if I = 0 then
    begin
      FOriginGlyphs := [0];
      FOrigins := [FDefaultOriginY];
    end
    else
    begin
      SetLength(FOriginGlyphs, I);
      SetLength(FOrigins, I);
      for I := 0 to High(FOrigins) do
      begin
        FOriginGlyphs[I] := Origins.U16(8 + 4 * I);
        FOrigins[I] := Origins.I16(10 + 4 * I);
      end;
    end;
  end;

  { the heights }
  Metrics := Typeface.Table('vmtx');
  if Metrics.Size < Count * 4 then Exit;
  SetLength(FAdvanceHeights, Count);
  for I := 0 to Count - 1 do FAdvanceHeights[I] := Metrics.U16(4 * I);
  { with the table of origins the bearings are not needed }
  if FOrigins <> nil then Exit;
  { behind the pairs come bearings alone, for glyphs that all have the last height }
  Extra := Metrics.Size - 4 * Count;
  if Odd(Extra) then Exit;
  SetLength(FTopSideBearings, Count + Extra div 2);
  for I := 0 to Count - 1 do FTopSideBearings[I] := Metrics.I16(4 * I + 2);
  for I := 0 to Extra div 2 - 1 do FTopSideBearings[Count + I] := Metrics.I16(4 * Count + 2 * I);
end;

{ the numbers of the file count in units; these turn them into pixels }
procedure TOpenTypeVerticalData.SetScaleAndFallbackMetrics(SizePerUnit, Ascent: Single; Height: LongInt);
begin
  FSizePerUnit := SizePerUnit;
  FAscentFallback := Ascent;
  FHeightFallback := Height;
end;

{ glyphs behind the last one have its height }
function TOpenTypeVerticalData.AdvanceHeight(Glyph: TGlyph): Single;
begin
  if FAdvanceHeights = nil then Exit(FHeightFallback);
  Result := FAdvanceHeights[Min(Glyph, High(FAdvanceHeights))] * FSizePerUnit;
end;

{ how far a glyph must move to hang from the middle of its top }
procedure TOpenTypeVerticalData.GetVerticalTranslation(const Font: TSkFont; Glyph: TGlyph; out X, Y: Single);
var I: LongInt;
begin
  X := 0;
  { half of its width to the left, so that it is centred }
  if FAdvanceWidths <> nil then
    X := -Single(FAdvanceWidths[Min(Glyph, High(FAdvanceWidths))] * FSizePerUnit) / 2;
  { the font says it itself }
  if FOrigins <> nil then
  begin
    { glyph 0 is the box, which has no entry }
    if Glyph <> 0 then
      for I := 0 to High(FOriginGlyphs) do
        if FOriginGlyphs[I] = Glyph then
        begin
          Y := -FOrigins[I] * FSizePerUnit;
          Exit;
        end;
    { the value for all others }
    Y := -FDefaultOriginY * FSizePerUnit;
  end
  { the top of the glyph and the space above it }
  else if FTopSideBearings <> nil then
    Y := Font.Bounds(Glyph).Y - Single(FTopSideBearings[Min(Glyph, High(FTopSideBearings))] * FSizePerUnit)
  { nothing is known: the top of the line will do }
  else Y := -FAscentFallback;
end;

{ THarfBuzzFont }

destructor THarfBuzzFont.Destroy;
begin
  FVerticalData.Free;
  inherited Destroy;
end;

{ found out only when a selector for pictures comes up }
function THarfBuzzFont.HasColorTable: Boolean;
begin
  if FColorTables = 0 then
    if TypefaceHasAnySupportedColorTable(FFont.Typeface.Get) then FColorTables := 2 else FColorTables := 1;
  Result := FColorTables = 2;
end;

{ read on first use, as little text is vertical }
function THarfBuzzFont.VerticalData: TOpenTypeVerticalData;
begin
  if FVerticalData = nil then FVerticalData := TOpenTypeVerticalData.Create(FFont.Typeface.Get);
  FVerticalData.SetScaleAndFallbackMetrics(FSizePerUnit, FAscentFallback, Trunc(FHeightFallback));
  Result := FVerticalData;
end;

{ what HarfBuzz calls to turn a character into a glyph, with rules for pictures on top }
function THarfBuzzFont.Lookup(C, Selector: LongWord; out Glyph: LongWord): Boolean;
var IsSequence, Consider, WantsText, WantsEmoji: Boolean;
begin
  Glyph := 0;
  { the page wants this font only for some characters }
  if (FRangeSet <> nil) and not FRangeSet.Contains(C) then Exit(False);
  { HarfBuzz hides them as it does spaces }
  if (C = kLineSeparatorCharacter) or (C = kParagraphSeparatorCharacter) then C := kSpaceCharacter;

  { a selector counts only behind characters that know it }
  IsSequence := (VariationSelectorMode <> kIgnoreVariationSelector) and (Selector <> 0)
    and IsUnicodeVariationSelector(Selector) and IsVariationSequence(C, Selector);
  { other characters go the short way }
  Consider := IsSequence or (VariationSelectorMode >= kForceVariationSelector15) and IsEmoji(C);
  if not Consider then
    if Selector = 0 then Exit(inherited NominalGlyph(C, Glyph))
    else Exit(inherited VariationGlyph(C, Selector, Glyph));

  { no selector is written, but the style asks for one form }
  if not IsSequence then
    if (VariationSelectorMode = kForceVariationSelector15)
      or (VariationSelectorMode = kUseUnicodeDefaultPresentation) and IsEmojiTextDefault(C) then
      Selector := kVariationSelector15Character
    else if (VariationSelectorMode = kForceVariationSelector16)
      or (VariationSelectorMode = kUseUnicodeDefaultPresentation) and IsEmojiEmojiDefault(C) then
      Selector := kVariationSelector16Character;
  WantsText := Selector = kVariationSelector15Character;
  WantsEmoji := Selector = kVariationSelector16Character;
  { the font has a glyph for just this pair }
  if inherited VariationGlyph(C, Selector, Glyph) then Exit(True);

  Result := inherited NominalGlyph(C, Glyph);
  if not Result then Exit;
  { the character without the selector will do only where it looks as asked for }
  if WantsText or WantsEmoji then
  begin
    { found, but in the wrong form: the shaper must try another font }
    if HasColorTable = WantsText then Glyph := kUnmatchedVSGlyphId;
  end
  { a selector of another kind, which only this font could have honoured }
  else Glyph := kUnmatchedVSGlyphId;
end;

{ a character alone }
function THarfBuzzFont.NominalGlyph(C: LongWord; out Glyph: LongWord): Boolean;
begin
  Result := Lookup(C, 0, Glyph);
end;

function THarfBuzzFont.VariationGlyph(C, Selector: LongWord; out Glyph: LongWord): Boolean;
begin
  Result := Lookup(C, Selector, Glyph);
end;

{ a glyph that will be replaced takes no room }
function THarfBuzzFont.GlyphHAdvance(Glyph: LongWord): LongInt;
begin
  if Glyph = kUnmatchedVSGlyphId then Exit(0);
  Result := SkiaScalarToHarfBuzzPosition(UsedWidth(FFont, Glyph));
end;

{ HarfBuzz counts upwards, so going down is negative }
function THarfBuzzFont.GlyphVAdvance(Glyph: LongWord): LongInt;
begin
  Result := SkiaScalarToHarfBuzzPosition(-VerticalData.AdvanceHeight(Glyph));
end;

{ measured from the origin for horizontal text }
function THarfBuzzFont.GlyphVOrigin(Glyph: LongWord; out X, Y: LongInt): Boolean;
var DX, DY: Single;
begin
  VerticalData.GetVerticalTranslation(FFont, Glyph, DX, DY);
  X := SkiaScalarToHarfBuzzPosition(-DX);
  Y := SkiaScalarToHarfBuzzPosition(-DY);
  Result := True;
end;

{ the box around the drawn glyph, with y upwards }
function THarfBuzzFont.GlyphExtents(Glyph: LongWord; out Extents: THbGlyphExtents): Boolean;
var R: TRectF;
begin
  Extents := Default(THbGlyphExtents);
  Result := True;
  if Glyph = kUnmatchedVSGlyphId then Exit;
  R := UsedBounds(FFont, Glyph);
  Extents.XBearing := SkiaScalarToHarfBuzzPosition(R.X);
  Extents.YBearing := SkiaScalarToHarfBuzzPosition(-R.Y);
  Extents.Width := SkiaScalarToHarfBuzzPosition(R.Width);
  Extents.Height := SkiaScalarToHarfBuzzPosition(-R.Height);
end;

{ THarfBuzzFontData }

{ size 0 for now; every use sets its own }
constructor THarfBuzzFontData.Create(Typeface: TSkTypeface);
begin
  inherited Create;
  FTypeface.Assign(Typeface);
  FFace := THbFace.Create(Typeface.Font);
  FFont := THarfBuzzFont.Create(FFace);
  FFont.FFont := TSkFont.Create(Typeface, 0);
end;

{ the font refers to the face, so it goes first }
destructor THarfBuzzFontData.Destroy;
begin
  FFont.Free;
  FFace.Free;
  inherited Destroy;
end;

{ the ranges are the only thing here that the collector knows }
procedure THarfBuzzFontData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FFont.FRangeSet);
end;

{ THarfBuzzFace }

{ the typeface data is shared, the size is not }
constructor THarfBuzzFace.Create(PlatformData: TFontPlatformData);
begin
  inherited Create;
  FPlatformData := PlatformData;
  FData := GetHarfBuzzFontData(PlatformData.Typeface);
end;

procedure THarfBuzzFace.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FPlatformData);
  Visitor.Trace(FData);
end;

{ sets the shared font to this size and returns it }
function THarfBuzzFace.GetScaledFont(RangeSet: TUnicodeRangeSet; IsVertical: Boolean; SpecifiedSize: Single): THbFont;
var Font: THarfBuzzFont; Scale: LongInt; Ascent, Descent: Single;
begin
  Font := FData.FFont;
  Font.FRangeSet := RangeSet;
  Font.FFont := FPlatformData.CreateSkFont;
  { the measures are needed only if the font has none of its own for vertical text }
  if IsVertical then
  begin
    AscentDescentWithHacks(Font.FFont, False, FPlatformData.TextRendering = kGeometricPrecision,
      TFontMetricsOverride.None, Ascent, Descent);
    Font.FAscentFallback := Ascent;
    Font.FHeightFallback := LRoundF(Ascent) + LRoundF(Descent);
    Font.FSizePerUnit := FPlatformData.Size / Max(1, Font.Face.UnitsPerEm);
  end;
  { all positions come back in 65536ths of a pixel }
  Scale := SkiaScalarToHarfBuzzPosition(FPlatformData.Size);
  Font.SetScale(Scale, Scale);
  Result := Font;
end;

function THarfBuzzFace.GetScaledFont: THbFont;
begin
  Result := GetScaledFont(nil, False, FPlatformData.Size);
end;

{ through the same rules as the shaper, so that both agree }
function THarfBuzzFace.GlyphForCharacter(C: LongInt): TGlyph;
var Glyph: LongWord;
begin
  FData.FFont.NominalGlyph(C, Glyph);
  Result := TGlyph(Glyph);
end;

function THarfBuzzFace.GlyphForVariation(C, Selector: LongInt): LongWord;
begin
  FData.FFont.VariationGlyph(C, Selector, Result);
end;

{ the call sets the size and the measures first }
function THarfBuzzFace.VerticalData: TOpenTypeVerticalData;
begin
  GetScaledFont(FData.FFont.FRangeSet, True, FPlatformData.Size);
  Result := FData.FFont.VerticalData;
end;

function THarfBuzzFace.Face: THbFace;
begin
  Result := FData.FFace;
end;

{ TFontPlatformData }

constructor TFontPlatformData.Create(ATypeface: TSkTypeface; const Family: UnicodeString; ASize: Single;
  ASyntheticBold, ASyntheticItalic: Boolean; ATextRendering: TTextRenderingMode; const Features: TResolvedFontFeatures;
  AnOrientation: TFontOrientation);
begin
  inherited Create;
  FTypeface.Assign(ATypeface);
  FFamily := Family;
  FSize := ASize;
  FSyntheticBold := ASyntheticBold;
  FSyntheticItalic := ASyntheticItalic;
  FTextRendering := ATextRendering;
  FResolvedFeatures := Features;
  FOrientation := AnOrientation;
end;

{ everything but the size is the same }
constructor TFontPlatformData.CreateScaled(Source: TFontPlatformData; ASize: Single);
begin
  Create(Source.Typeface, Source.FFamily, ASize, Source.FSyntheticBold, Source.FSyntheticItalic,
    Source.FTextRendering, Source.FResolvedFeatures, Source.FOrientation);
end;

procedure TFontPlatformData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FHarfBuzzFace);
end;

function TFontPlatformData.GetTypeface: TSkTypeface;
begin
  Result := FTypeface.Get;
end;

{ a file can have the name in many languages; the first will do }
function TFontPlatformData.FontFamilyName: UnicodeString;
var Name: UnicodeString;
begin
  for Name in Typeface.FamilyNames do
    if Name <> '' then Exit(Name);
  Result := '';
end;

{ made on first use, as many fonts are only measured }
function TFontPlatformData.GetHarfBuzzFace: THarfBuzzFace;
begin
  if FHarfBuzzFace = nil then FHarfBuzzFace := THarfBuzzFace.Create(Self);
  Result := FHarfBuzzFace;
end;

function TFontPlatformData.IsVerticalAnyUpright: Boolean;
begin
  Result := blink.font_description.IsVerticalAnyUpright(FOrientation);
end;

function TFontPlatformData.IsVerticalNonCJKUpright: Boolean;
begin
  Result := FOrientation = kFontVerticalUpright;
end;

{ without any rule for selectors }
function TFontPlatformData.FontContainsCharacter(C: LongInt): Boolean;
begin
  Result := Typeface.UnicharToGlyph(C) <> 0;
end;

{ fontconfig says that a font without outlines is not to be smoothed. It is only asked about fonts with a name, and
  what is not smoothed goes to whole pixels }
function TFontPlatformData.IsOnWholePixels: Boolean;
begin
  Result := (FFamily <> '') and not Typeface.Font.HasOutlines;
end;

{ the font as the unit that draws wants it }
function TFontPlatformData.CreateSkFont: TSkFont;
var S: Single;
begin
  S := FSize;
  { a negative size means that none was set }
  if S < 0 then S := 12;
  Result := TSkFont.Create(Typeface, S);
  Result.Embolden := FSyntheticBold;
  { the usual slant, a quarter of the height }
  if FSyntheticItalic then Result.SkewX := -0.25;
  Result.IsOnWholePixels := IsOnWholePixels;
end;

{ two fonts that would draw everything alike }
function TFontPlatformData.IsEqual(Other: TFontPlatformData): Boolean;
var I: SizeInt;
begin
  Result := (Typeface = Other.Typeface) and (FSize = Other.FSize) and (FSyntheticBold = Other.FSyntheticBold)
    and (FSyntheticItalic = Other.FSyntheticItalic) and (FTextRendering = Other.FTextRendering)
    and (FOrientation = Other.FOrientation) and (IsOnWholePixels = Other.IsOnWholePixels)
    and (Length(FResolvedFeatures) = Length(Other.FResolvedFeatures));
  if not Result then Exit;
  for I := 0 to High(FResolvedFeatures) do
    if (FResolvedFeatures[I].Tag <> Other.FResolvedFeatures[I].Tag)
      or (FResolvedFeatures[I].Value <> Other.FResolvedFeatures[I].Value) then Exit(False);
end;

function TFontPlatformData.GetHash: LongWord;
begin
  Result := Typeface.UniqueID xor (LongWord($01010101) * LongWord(Ord(FOrientation) shl 2
    or Ord(FSyntheticBold) shl 1 or Ord(FSyntheticItalic))) xor PLongWord(@FSize)^;
end;

{ TCustomFontData }

{ a font of the computer is always there: these five say so }
procedure TCustomFontData.BeginLoadIfNeeded;
begin
end;

function TCustomFontData.IsLoading: Boolean;
begin
  Result := False;
end;

function TCustomFontData.IsLoadingFallback: Boolean;
begin
  Result := False;
end;

function TCustomFontData.ShouldSkipDrawing: Boolean;
begin
  Result := False;
end;

function TCustomFontData.IsPendingDataUrl: Boolean;
begin
  Result := False;
end;

{ TFontMetricsOverride }

class function TFontMetricsOverride.None: TFontMetricsOverride;
begin
  Result.Ascent.Reset;
  Result.Descent.Reset;
  Result.LineGap.Reset;
end;

class operator TFontMetricsOverride.Equal(const A, B: TFontMetricsOverride): Boolean;
begin
  Result := (A.Ascent = B.Ascent) and (A.Descent = B.Descent) and (A.LineGap = B.LineGap);
end;

{ TSimpleFontData }

constructor TSimpleFontData.Create(PlatformData: TFontPlatformData; CustomData: TCustomFontData);
begin
  Create(PlatformData, CustomData, False, TFontMetricsOverride.None);
end;

{ all measures are read at once, as every line needs them }
constructor TSimpleFontData.Create(PlatformData: TFontPlatformData; CustomData: TCustomFontData;
  SubpixelAscentDescent: Boolean; const MetricsOverride: TFontMetricsOverride);
begin
  inherited Create;
  FPlatformData := PlatformData;
  FCustomFontData := CustomData;
  FFont := PlatformData.CreateSkFont;
  PlatformInit(SubpixelAscentDescent, MetricsOverride);
  PlatformGlyphInit;
end;

procedure TSimpleFontData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FPlatformData);
  Visitor.Trace(ShapeCache);
  Visitor.Trace(FSmallCaps);
  Visitor.Trace(FEmphasisMark);
  Visitor.Trace(FCustomFontData);
end;

{ reads the heights and widths that layout asks for }
procedure TSimpleFontData.PlatformInit(SubpixelAscentDescent: Boolean; const MetricsOverride: TFontMetricsOverride);
var Metrics: TSkFontMetrics; Ascent, Descent, XHeight, LineGap: Single; Glyph: TGlyph;

  { where another baseline lies, if the table BASE says so }
  function Baseline(const Name: AnsiString): TOptional<Single>;
  var Position: LongInt;
  begin
    if HbOtLayoutGetBaseline(FPlatformData.GetHarfBuzzFace.GetScaledFont, HbTag(Name),
      IsVerticalBaseline(FPlatformData.Orientation), HbTag('DFLT'), Position) then
      Result := Single(Position) * Single(1 / 65536)
    else Result.Reset;
  end;

begin
  { text of size 0 has no measures }
  if FPlatformData.Size = 0 then Exit;
  Metrics := FFont.Metrics;
  AscentDescentWithHacks(FFont, SubpixelAscentDescent, FPlatformData.TextRendering = kGeometricPrecision,
    MetricsOverride, Ascent, Descent);
  FFontMetrics.FloatAscent := Ascent;
  FFontMetrics.FloatDescent := Descent;
  FFontMetrics.CapHeight := Metrics.CapHeight;
  { some files leave it out, and then the line is drawn at a usual place }
  if Metrics.HasUnderline then
  begin
    FFontMetrics.UnderlinePosition := Metrics.UnderlinePosition;
    FFontMetrics.UnderlineThickness := Metrics.UnderlineThickness;
  end;
  { the height of the small letters, for ex and vertical-align }
  if Metrics.XHeight <> 0 then
  begin
    XHeight := Metrics.XHeight;
    FFontMetrics.XHeight := XHeight;
  end
  else
  begin
    { as good a guess as any, from Times New Roman and Helvetica }
    XHeight := Ascent * Double(0.56);
    FFontMetrics.XHeight := XHeight;
    FFontMetrics.SetHasXHeight(False);
  end;
  if MetricsOverride.LineGap.HasValue then LineGap := MetricsOverride.LineGap.Value * FPlatformData.Size
  else LineGap := Metrics.Leading;
  { leading: what the font wants between two lines }
  FFontMetrics.SetLineGap(LineGap);
  { each part is rounded before they are added, as in Chromium }
  FFontMetrics.SetLineSpacing(LRoundF(Ascent) + LRoundF(Descent) + LRoundF(LineGap));

  { the widest that any glyph can be }
  FMaxCharWidth := RoundToWhole(Metrics.XMax - Metrics.XMin);
  FAvgCharWidth := Metrics.AvgCharWidth;
  { old files don't have the average: the letter x is close to it }
  if FAvgCharWidth = 0 then
  begin
    Glyph := GlyphForCharacter(Ord('x'));
    if Glyph <> 0 then FAvgCharWidth := WidthForGlyph(Glyph) else FAvgCharWidth := XHeight;
  end;
  FFontMetrics.IdeographicBaseline := Baseline('ideo');
  FFontMetrics.AlphabeticBaseline := Baseline('romn');
  FFontMetrics.HangingBaseline := Baseline('hang');
end;

{ the glyphs that are asked for all the time }
procedure TSimpleFontData.PlatformGlyphInit;
begin
  { a file without glyphs has nothing to measure }
  if FPlatformData.Typeface.GlyphCount = 0 then Exit;
  FSpaceGlyph := GlyphForCharacter(kSpaceCharacter);
  FSpaceWidth := WidthForGlyph(FSpaceGlyph);
  FZeroGlyph := GlyphForCharacter(Ord('0'));
  FFontMetrics.ZeroWidth := ZeroInlineSize;
end;

{ the width of the digit, which is the unit ch }
function TSimpleFontData.ZeroInlineSize: Single;
begin
  if FZeroGlyph <> 0 then
    if FPlatformData.Orientation <> kFontVerticalUpright then Result := WidthForGlyph(FZeroGlyph)
    else Result := FPlatformData.GetHarfBuzzFace.VerticalData.AdvanceHeight(FZeroGlyph)
  { no digit: a full square in upright vertical text, else half of one }
  else if FPlatformData.IsVerticalNonCJKUpright then Result := FFont.Size
  else Result := FFont.Size * Single(0.5);
end;

{ one font is for all characters; only a segmented one has to choose }
function TSimpleFontData.FontDataForCharacter(C: LongInt): TSimpleFontData;
begin
  Result := Self;
end;

function TSimpleFontData.IsCustomFont: Boolean;
begin
  Result := FCustomFontData <> nil;
end;

function TSimpleFontData.IsLoading: Boolean;
begin
  Result := (FCustomFontData <> nil) and FCustomFontData.IsLoading;
end;

function TSimpleFontData.IsLoadingFallback: Boolean;
begin
  Result := (FCustomFontData <> nil) and FCustomFontData.IsLoadingFallback;
end;

function TSimpleFontData.IsSegmented: Boolean;
begin
  Result := False;
end;

function TSimpleFontData.ShouldSkipDrawing: Boolean;
begin
  Result := (FCustomFontData <> nil) and FCustomFontData.ShouldSkipDrawing;
end;

function TSimpleFontData.IsPendingDataUrlCustomFont: Boolean;
begin
  Result := (FCustomFontData <> nil) and FCustomFontData.IsPendingDataUrl;
end;

{ in whole pixels, as the original rounds it }
function TSimpleFontData.CreateScaledFontData(const Description: TFontDescription; Factor: Single): TSimpleFontData;
var Custom: TCustomFontData;
begin
  { so that it still counts as a font of the page }
  if IsCustomFont then Custom := TCustomFontData.Create else Custom := nil;
  Result := TSimpleFontData.Create(TFontPlatformData.CreateScaled(FPlatformData,
    LRoundF(Description.ComputedSize * Factor)), Custom);
end;

{ made only when some text has small capitals }
function TSimpleFontData.SmallCapsFontData(const Description: TFontDescription): TSimpleFontData;
begin
  if FSmallCaps = nil then FSmallCaps := CreateScaledFontData(Description, kSmallCapsFontSizeMultiplier);
  Result := FSmallCaps;
end;

function TSimpleFontData.EmphasisMarkFontData(const Description: TFontDescription): TSimpleFontData;
begin
  if FEmphasisMark = nil then FEmphasisMark := CreateScaledFontData(Description, kEmphasisMarkFontSizeMultiplier);
  Result := FEmphasisMark;
end;

{ the same font with other heights, for an @font-face that gives them }
function TSimpleFontData.MetricsOverriddenFontData(const MetricsOverride: TFontMetricsOverride): TSimpleFontData;
begin
  Result := TSimpleFontData.Create(FPlatformData, FCustomFontData, False, MetricsOverride);
end;

function TSimpleFontData.GlyphForCharacter(C: LongInt): TGlyph;
begin
  Result := FPlatformData.GetHarfBuzzFace.GlyphForCharacter(C);
end;

function TSimpleFontData.WidthForGlyph(Glyph: TGlyph): Single;
begin
  if FPlatformData.Size = 0 then Result := 0 else Result := UsedWidth(FFont, Glyph);
end;

function TSimpleFontData.BoundsForGlyph(Glyph: TGlyph): TRectF;
var
  Page: SizeInt;
  Bit: QWord;
begin
  if FPlatformData.Size = 0 then Exit(Default(TRectF));
  Page := Glyph div 64;
  Bit := QWord(1) shl (Glyph mod 64);
  if Page >= Length(FBounds) then SetLength(FBounds, Page + 1);
  if FBounds[Page].Bounds = nil then SetLength(FBounds[Page].Bounds, 64);
  if FBounds[Page].Known and Bit = 0 then
  begin
    FBounds[Page].Bounds[Glyph mod 64] := UsedBounds(FFont, Glyph);
    FBounds[Page].Known := FBounds[Page].Known or Bit;
  end;
  Result := FBounds[Page].Bounds[Glyph mod 64];
end;

{ the outline itself, not rounded to pixels }
function TSimpleFontData.PreciseBoundsForGlyph(Glyph: TGlyph): TRectF;
begin
  if FPlatformData.Size = 0 then Result := Default(TRectF) else Result := FFont.PathBounds(Glyph);
end;

{ looked up once; no value means that the font has no such letter }
function TSimpleFontData.IdeographicAdvanceWidth: TOptional<Single>;
var Glyph: TGlyph;
begin
  if not FHasIdeographicWidth then
  begin
    FHasIdeographicWidth := True;
    Glyph := GlyphForCharacter(kCjkWaterCharacter);
    if Glyph <> 0 then FIdeographicWidth := WidthForGlyph(Glyph);
  end;
  Result := FIdeographicWidth;
end;

function TSimpleFontData.IdeographicAdvanceHeight: TOptional<Single>;
var Glyph: TGlyph;
begin
  if not FHasIdeographicHeight then
  begin
    FHasIdeographicHeight := True;
    Glyph := GlyphForCharacter(kCjkWaterCharacter);
    if Glyph <> 0 then FIdeographicHeight := FPlatformData.GetHarfBuzzFace.VerticalData.AdvanceHeight(Glyph);
  end;
  Result := FIdeographicHeight;
end;

{ the size in the direction in which the line goes }
function TSimpleFontData.IdeographicInlineSize: TOptional<Single>;
begin
  if FPlatformData.Orientation <> kFontVerticalUpright then Result := IdeographicAdvanceWidth
  else Result := IdeographicAdvanceHeight;
end;

{ an eighth of a square, as CSS Text says }
function TSimpleFontData.TextAutoSpaceInlineSize: Single;
begin
  Result := IdeographicInlineSize.ValueOr(FPlatformData.Size) / 8;
end;

{ False if the numbers make no sense }
function TSimpleFontData.TrySetNormalizedTypoAscentAndDescent(Ascent, Descent: Single): Boolean;
var Height, Em: Single; Normalized: TLayoutUnit;
begin
  Height := Ascent + Descent;
  if (Height <= 0) or (Ascent < 0) or (Ascent > Height) then Exit(False);
  Em := FPlatformData.Size;
  { scaled so that both together are exactly the size }
  Normalized := TLayoutUnit.FromFloatRound(Ascent * Em / Height);
  { the rest goes below, so that rounding can't change the sum }
  FNormalizedTypo := TFontHeight.Create(Normalized, TLayoutUnit.FromFloatRound(Em) - Normalized);
  Result := True;
end;

{ the numbers of the designer are best, those of the line will do }
procedure TSimpleFontData.ComputeNormalizedTypoAscentAndDescent;
var Table: TTable;
begin
  Table := FPlatformData.Typeface.Table('OS/2');
  { the place of the typographic ascender in that table }
  if Table.Has(68, 4) and (Table.I16(68) > 0)
    and TrySetNormalizedTypoAscentAndDescent(Table.I16(68), -Table.I16(70)) then Exit;
  TrySetNormalizedTypoAscentAndDescent(FFontMetrics.FloatAscent, FFontMetrics.FloatDescent);
end;

{ computed on first use; 0 above the baseline means not yet }
function TSimpleFontData.NormalizedTypoAscentAndDescent(Baseline: TFontBaseline): TFontHeight;
var Height: TLayoutUnit;
begin
  if Baseline = kAlphabeticBaseline then
  begin
    if FNormalizedTypo.Ascent.IsZero then ComputeNormalizedTypoAscentAndDescent;
    Exit(FNormalizedTypo);
  end;
  { for all other baselines the letter is centred }
  Height := TLayoutUnit.FromFloatRound(FPlatformData.Size);
  Result := TFontHeight.Create(Height - Height / 2, Height / 2);
end;

function TSimpleFontData.NormalizedTypoAscent(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := NormalizedTypoAscentAndDescent(Baseline).Ascent;
end;

function TSimpleFontData.NormalizedTypoDescent(Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := NormalizedTypoAscentAndDescent(Baseline).Descent;
end;

function TSimpleFontData.VerticalPosition(Position: TFontVerticalPositionType; Baseline: TFontBaseline): TLayoutUnit;
begin
  case Position of
    kTextTop: Result := LayoutUnit(FFontMetrics.AscentTo(Baseline));
    kTextBottom: Result := LayoutUnit(-FFontMetrics.DescentTo(Baseline));
    kTopOfEmHeight: Result := NormalizedTypoAscent(Baseline);
    else Result := -NormalizedTypoDescent(Baseline);
  end;
end;

{ what the lines of the font have above its size }
function TSimpleFontData.InternalLeading: Single;
begin
  Result := FFontMetrics.FloatHeight - FPlatformData.Size;
end;

{ found by shaping some punctuation, so the last two answers are kept }
function TSimpleFontData.HanKerningData(Locale: TLayoutLocale; IsHorizontal: Boolean): THanKerningFontData;
var I: LongInt; Entry: THanKerningCacheEntry;
begin
  for I := 0 to High(FHanKerningCache) do
    if (FHanKerningCache[I].Locale = Locale) and (FHanKerningCache[I].IsHorizontal = IsHorizontal) then
      Exit(FHanKerningCache[I].Data);
  { it is not there: ask, and put it in front }
  Entry.Locale := Locale;
  Entry.IsHorizontal := IsHorizontal;
  Entry.Data := Default(THanKerningFontData);
  if Assigned(OnHanKerningData) then OnHanKerningData(Self, Locale, IsHorizontal, Entry.Data);
  FHanKerningCache[1] := FHanKerningCache[0];
  FHanKerningCache[0] := Entry;
  Result := Entry.Data;
end;

end.
