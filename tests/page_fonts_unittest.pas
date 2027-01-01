{ page_fonts_unittest - tests of the fonts that a page brings along and of the
  font that a style asks for: blink.css_font_face, blink.font_face_cache,
  blink.css_font_selector, blink.font_builder, blink.font_custom_platform_data,
  blink.style_resolver_state, woff2.woff2_dec and ots.ots. After Chromium 150's
  font_face_cache_test.cc and font_size_functions_test.cc in third_party/blink/
  renderer/core/css, with tests of its own. Copyright 2016-2026 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Left out: GetComputedSizeFromSpecifiedSize_NoMinFontSize, as nothing here asks
  for a size without the least size; MatchCombinations, which Chromium does not
  run either; and css_font_face_source_test.cc, as fonts are kept by all that
  they depend on, and not by a hash. }
unit page_fonts_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.string_view, base.base64, url.gurl, blink.heap, blink.atomic_string, blink.dom,
  blink.qualified_name, blink.html_document_parser, blink.css_parser_mode, blink.css_parser_context,
  blink.css_parser, blink.css_property_names, blink.style_rule, blink.media_values, blink.computed_style,
  blink.computed_style_constants, blink.style_engine, blink.style_resolver_state, blink.font_selection_types,
  blink.font_description, blink.simple_font_data, blink.font_custom_platform_data, blink.font, blink.font_cache,
  blink.css_font_face, blink.font_face_cache, blink.run_segmenter, ots.ots, blaise.testing, shaping_fonts;

{ an em of 1000 is not quite as many pixels as it should be, in Chromium too }
procedure EXPECT_ABOUT(Expected, Got: Single; const Message: string = '');
begin
  EXPECT_TRUE(Abs(Got - Expected) < 0.01, Message + ' ' + FloatToStr(Got) + ' for ' + FloatToStr(Expected));
end;

{ --- FontFaceCacheTest --- }

{ a font as a page describes it, put into the list }
procedure AddFace(Cache: TFontFaceCache; const Descriptors: UnicodeString; const Family: UnicodeString = 'Arial');
var Sheet: TStyleSheetContents; Media: TMediaValues; Face: TFontFace;
begin
  Sheet := TStyleSheetContents.Create(TCSSParserContext.Create(kHTMLStandardMode));
  ParseStyleSheet('@font-face { font-family: "' + Family + '"; src: local(Arial); ' + Descriptors + '}', Sheet);
  EXPECT_EQ(1, Sheet.RuleCount);
  Media := TMediaValues.Create(TMediaValuesData.Create(800, 600));
  Face := TFontFace.FromRule(TStyleRuleFontFace(Sheet[0]), 0, TFontLoader.Create, Media);
  Media.Free;
  EXPECT_TRUE(Face <> nil);
  Cache.Add(Face);
end;

{ the font for that, as "width slope weight" }
function Found(Cache: TFontFaceCache; const Width, Slope, Weight: TFontSelectionValue): string;
var Description: TFontDescription; Face: TCSSSegmentedFontFace;

  function Text(const Range: TFontSelectionRange): string;
  begin
    { one number, or two if the font can be anything between them }
    Result := FloatToStr(Range.Minimum.ToFloat);
    if Range.IsRange then Result := Result + '-' + FloatToStr(Range.Maximum.ToFloat);
  end;

begin
  Description := TestDescription('Arial', 16);
  Description.SetStretch(Width);
  Description.Style := Slope;
  Description.SetWeight(Weight);
  Face := Cache.Get(Description, TAtomicString.Create('Arial'));
  { there is none with this name }
  if Face = nil then Exit('none');
  Result := Text(Face.Capabilities.Width) + ' ' + Text(Face.Capabilities.Slope) + ' ' + Text(Face.Capabilities.Weight);
end;

{ two that differ in one thing are two fonts }
procedure FontFaceCacheTest_Instantiate;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: ultra-expanded; font-style: italic; font-weight: 700');
  AddFace(Cache, 'font-stretch: condensed; font-style: italic; font-weight: 700');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
end;

{ only one of them is narrow }
procedure FontFaceCacheTest_SimpleWidthMatch;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: ultra-expanded; font-style: normal; font-weight: 400');
  AddFace(Cache, 'font-stretch: condensed; font-style: normal; font-weight: 400');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
  { 75% wide }
  EXPECT_EQ('75 0 400', Found(Cache, kCondensedWidthValue, kNormalSlopeValue, kNormalWeightValue));
end;

{ 700 is asked for, so the heavier one is nearer }
procedure FontFaceCacheTest_SimpleWeightMatch;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 900');
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 100');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
  EXPECT_EQ('100 0 900', Found(Cache, kNormalWidthValue, kNormalSlopeValue, kBoldWeightValue));
end;

{ fonts that can have any weight between two }
procedure FontFaceCacheTest_WidthRangeMatching;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 700 800');
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 100 200');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
  EXPECT_EQ('100 0 700-800', Found(Cache, kNormalWidthValue, kNormalSlopeValue, kBoldWeightValue));
end;

{ around 450 there is a rule of its own for what is near }
procedure FontFaceCacheTest_WidthRangeMatchingBetween400500;
var Cache: TFontFaceCache; Weight: TFontSelectionValue;
begin
  Cache := TFontFaceCache.Create;
  Weight := TFontSelectionValue.Create(450);
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 600 610');
  EXPECT_EQ('100 0 600-610', Found(Cache, kNormalWidthValue, kNormalSlopeValue, Weight));
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 415 425');
  EXPECT_EQ('100 0 415-425', Found(Cache, kNormalWidthValue, kNormalSlopeValue, Weight));
  AddFace(Cache, 'font-stretch: normal; font-style: normal; font-weight: 475 485');
  EXPECT_EQ(3, Cache.SegmentedFaceCount);
  EXPECT_EQ('100 0 475-485', Found(Cache, kNormalWidthValue, kNormalSlopeValue, Weight));
end;

{ fonts that can be more or less wide }
procedure FontFaceCacheTest_StretchRangeMatching;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: 65% 70%; font-style: normal; font-weight: 400');
  AddFace(Cache, 'font-stretch: 110% 120%; font-style: normal; font-weight: 400');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
  EXPECT_EQ('110-120 0 400', Found(Cache, TFontSelectionValue.Create(105), kNormalSlopeValue, kNormalWeightValue));
end;

{ fonts that can lean more or less }
procedure FontFaceCacheTest_ObliqueRangeMatching;
var Cache: TFontFaceCache;
begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, 'font-stretch: normal; font-style: oblique 30deg 35deg; font-weight: 400');
  AddFace(Cache, 'font-stretch: normal; font-style: oblique 5deg 10deg; font-weight: 400');
  EXPECT_EQ(2, Cache.SegmentedFaceCount);
  EXPECT_EQ('100 30-35 400', Found(Cache, kNormalWidthValue, kItalicSlopeValue, kNormalWeightValue));
end;

{ names that would have the same number in a table, as they hold broken pairs of
  code units }
procedure FontFaceCacheTest_CaseInsensitiveFamilySurrogateCollision;
const
  kFamilyA = UnicodeString(#$D801#$D801#$DC01#$D801#$DC01#$DC02#$EFE1#$E001);
  kFamilyB = UnicodeString(#$D801#$DC01#$D801#$DC01#$D801#$DC02#$E223#$E001);
  kSigmaUpper = UnicodeString(#$03A3#$D801#$DC29);
  kSigmaLower = UnicodeString(#$03C3#$D801#$DC29);
var Cache: TFontFaceCache;

  function Get(const Family: UnicodeString): TCSSSegmentedFontFace;
  begin
    Result := Cache.Get(TestDescription(Family, 16), TAtomicString.Create(Family));
  end;

begin
  Cache := TFontFaceCache.Create;
  AddFace(Cache, '', kFamilyA);
  AddFace(Cache, '', kFamilyB);
  EXPECT_TRUE(Get(kFamilyA) <> nil);
  EXPECT_TRUE(Get(kFamilyB) <> nil);
  EXPECT_TRUE(Get(kFamilyA) <> Get(kFamilyB));
  { capital and small letters are the same, also those that need two code
    units }
  AddFace(Cache, '', kSigmaUpper);
  EXPECT_TRUE(Get(kSigmaUpper) <> nil);
  EXPECT_TRUE(Get(kSigmaUpper) = Get(kSigmaLower));
end;

{ --- FontSizeFunctionsTest --- }

{ the user can say how small letters may get }
procedure FontSizeFunctionsTest_GetComputedSizeFromSpecifiedSize_MinFontSize;
var Settings: TStyleSettings;
begin
  Settings := TStyleSettings.Create(ParseHTMLDocument('<!DOCTYPE html>'), 800, 600);
  Settings.MinimumFontSize := 100;
  Settings.MinimumLogicalFontSize := 0;
  { twice the size, for a page at a zoom of 2 }
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 1, True));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 1, False));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 40, True));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 40, False));
  EXPECT_DOUBLE_EQ(240, ComputedFontSize(Settings, 2, 120, True));
  EXPECT_DOUBLE_EQ(240, ComputedFontSize(Settings, 2, 120, False));
end;

{ a limit only for sizes that the page has not written itself }
procedure FontSizeFunctionsTest_GetComputedSizeFromSpecifiedSize_MinLogicalFontSize;
var Settings: TStyleSettings; Size: LongInt;
begin
  Settings := TStyleSettings.Create(ParseHTMLDocument('<!DOCTYPE html>'), 800, 600);
  Settings.MinimumFontSize := 0;
  Settings.MinimumLogicalFontSize := 100;
  for Size in TArray<LongInt>.Create(1, 10, 40, 120) do
    { the page has written it, so the limit does not count }
    EXPECT_DOUBLE_EQ(Size * 2, ComputedFontSize(Settings, 2, Size, True));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 1, False));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 10, False));
  EXPECT_DOUBLE_EQ(200, ComputedFontSize(Settings, 2, 40, False));
  EXPECT_DOUBLE_EQ(240, ComputedFontSize(Settings, 2, 120, False));
end;

{ sizes such as small and large, which depend on what the user has chosen }
procedure FontSizeFunctionsTest_TestFontSizeForKeyword;

  procedure Check(const Html: UnicodeString; Size, FixedSize: LongInt; IsMonospace: Boolean; Keyword: LongInt;
    Expected: Single);
  var Settings: TStyleSettings; State: TStyleResolverState;
  begin
    Settings := TStyleSettings.Create(ParseHTMLDocument(Html), 800, 600);
    Settings.DefaultFontSize := Size;
    Settings.DefaultFixedFontSize := FixedSize;
    State := TStyleResolverState.Create(@Settings, nil, Low(TPseudoId), nil, nil, nil);
    EXPECT_DOUBLE_EQ(Expected, State.FontSizeForKeyword(Keyword, IsMonospace));
    State.Free;
  end;

const
  kSmall = 3;
  kMedium = 4;
  kLarge = 5;
begin
  { a table for pages of today }
  Check('<!DOCTYPE html>', 14, 11, False, kMedium, 14);
  Check('<!DOCTYPE html>', 14, 11, True, kSmall, 10);
  Check('<!DOCTYPE html>', 14, 11, False, kLarge, 17);
  { another table for old pages }
  Check('<p>', 14, 11, False, kMedium, 14);
  Check('<p>', 14, 11, True, kSmall, 9);
  Check('<p>', 14, 11, False, kLarge, 17);
end;

{ --- the fonts themselves --- }

{ the same font, packed in two ways, must come out the same }
procedure PageFontsTest_Woff;
var Plain, Woff, Woff2: TSimpleFontData; Letter: AnsiChar;

  function Load(const Name: RawByteString): TSimpleFontData;
  var Data: TFontCustomPlatformData;
  begin
    Data := TFontCustomPlatformData.FromBytes(ReadTestFont(Name));
    if Data = nil then raise Exception.Create('no font: ' + Name);
    Result := TSimpleFontData.Create(Data.GetFontPlatformData(TestDescription('', 100),
      Default(TFontSelectionCapabilities)));
  end;

begin
  UseTestFonts;
  Plain := Load('ArimoBold');
  Woff := Load('BoldWoff');
  Woff2 := Load('BoldWoff2');
  { letters, a space, and pairs that move together }
  for Letter in RawByteString('AVabc ') do
  begin
    EXPECT_TRUE(Plain.GlyphForCharacter(Ord(Letter)) <> 0, Letter);
    EXPECT_DOUBLE_EQ(Plain.WidthForGlyph(Plain.GlyphForCharacter(Ord(Letter))),
      Woff.WidthForGlyph(Woff.GlyphForCharacter(Ord(Letter))), Letter);
    EXPECT_DOUBLE_EQ(Plain.WidthForGlyph(Plain.GlyphForCharacter(Ord(Letter))),
      Woff2.WidthForGlyph(Woff2.GlyphForCharacter(Ord(Letter))), Letter);
    EXPECT_TRUE(Plain.PreciseBoundsForGlyph(Plain.GlyphForCharacter(Ord(Letter))) =
      Woff2.PreciseBoundsForGlyph(Woff2.GlyphForCharacter(Ord(Letter))), Letter);
  end;
  { the lines are as far apart }
  EXPECT_EQ(Plain.FontMetrics.LineSpacing, Woff2.FontMetrics.LineSpacing);
end;

{ whatever is wrong with a file, it is refused and does no harm }
procedure PageFontsTest_BrokenFiles;
var Name: string; Data, Broken, Font: TBytes; I, Taken: LongInt;
begin
  Taken := 0;
  for Name in TArray<string>.Create('ArimoBold', 'BoldWoff', 'BoldWoff2') do
  begin
    Data := ReadTestFont(Name);
    EXPECT_TRUE(ProcessFont(Data, Font), Name);
    { cut off somewhere }
    for I := 0 to 99 do EXPECT_FALSE(ProcessFont(Copy(Data, 0, I * Length(Data) div 200), Font), Name);
    for I := 0 to Length(Data) div 7 - 1 do
    begin
      Broken := Copy(Data);
      { one byte is wrong }
      Broken[I * 7] := Broken[I * 7] xor $5A;
      if ProcessFont(Broken, Font) then
      begin
        Inc(Taken);
        { it was good enough, so it must be possible to use it }
        TFontCustomPlatformData.FromBytes(Broken);
      end;
    end;
  end;
  { some mistakes do not matter }
  EXPECT_TRUE(Taken > 0);
end;

{ --- a page with fonts --- }

{ a page, and the fonts that it asks for }
type
  TPage = class
  private
    FEngine: TPersistent<TStyleEngine>;
    FDocument: TPersistent<TDocument>;
    { all that was asked for }
    FLoaded: string;
    function LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
  public
    constructor Create(const Css, Body: UnicodeString);
    procedure Restyle;
    procedure Load;
    function StyleOfId(const Id: UnicodeString): TComputedStyle;
    { of a letter in an element, in its size }
    function Width(const Id: UnicodeString; Letter: WideChar): Single;
  end;

constructor TPage.Create(const Css, Body: UnicodeString);
begin
  UseTestFonts;
  { the page itself }
  FDocument.Obj := ParseHTMLDocument('<!DOCTYPE html><style>' + Css + '</style><body>' + Body);
  FEngine.Obj := TStyleEngine.Create(FDocument.Obj, TGURL.Create(SV('http://a.test/')),
    TMediaValuesData.Create(800, 600));
  FEngine.Obj.FontSelector.Loader.OnLoadFont := LoadFont;
  FEngine.Obj.UpdateActiveStyle;
  Restyle;
end;

function TPage.LoadFont(const Url: TGURL; out Data: TBytes): Boolean;
var Name: RawByteString;
begin
  { the name without the slash before it }
  Name := Copy(Url.Path, 2, Length(Url.Path));
  FLoaded := FLoaded + Name + ' ';
  Data := ReadTestFont(Name);
  Result := Data <> nil;
end;

procedure TPage.Restyle;
begin
  FEngine.Obj.RecalcStyle;
end;

{ only now what was asked for is read }
procedure TPage.Load;
begin
  FEngine.Obj.FontSelector.Loader.LoadWaiting;
  Restyle;
end;

{ goes through the page until it is found }
function TPage.StyleOfId(const Id: UnicodeString): TComputedStyle;
var Element: TElement;
begin
  Element := NextElement(FDocument.Obj);
  while (Element <> nil) and (UnicodeString(Element.GetAttribute(TQualifiedName(kIdAttr))) <> Id) do
    Element := NextElement(Element);
  if Element = nil then raise Exception.Create('no such element');
  Result := StyleOf(Element);
end;

function TPage.Width(const Id: UnicodeString; Letter: WideChar): Single;
var Font: TFont; Iterator: TFontFallbackIterator; Range: TFontDataForRangeSet; Data: TSimpleFontData;
begin
  Font := StyleOfId(Id).Font;
  { a letter must be needed before its font is loaded }
  Font.WillUseFontData(Letter);
  Iterator := Font.CreateFallbackIterator(kPriorityText);
  while Iterator.HasNext do
  begin
    Range := Iterator.Next([Ord(Letter)]);
    { no font has this letter }
    if (Range = nil) or (Range.FontData = nil) then Break;
    Data := Range.FontData;
    if ((Range.Ranges = nil) or Range.Ranges.Contains(Ord(Letter))) and
      (Data.GlyphForCharacter(Ord(Letter)) <> 0) then
      Exit(Data.WidthForGlyph(Data.GlyphForCharacter(Ord(Letter))));
  end;
  Result := -1;
end;

{ how wide the letters of the right font are }
const
  { of A and a in Arimo Bold with 100 pixels }
  kBoldA = 72.216796875;
  kBoldSmallA = 55.615234375;

procedure PageFontsTest_LoadsOnlyWhatIsUsed;
var Page: TPage;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: url(BoldWoff2) format("woff2") }' +
    '@font-face { font-family: Other; src: url(BoldWoff) }' +
    '#a { font: 100px Web, Ahem } #b { font: 100px Other, Ahem }', '<p id=a>A<p id=b>A');
  EXPECT_FALSE(Page.FEngine.Obj.FontSelector.Loader.HasWaiting);
  { it is as wide as another font, and is not drawn }
  Page.Width('a', 'A');
  EXPECT_TRUE(Page.FEngine.Obj.FontSelector.Loader.HasWaiting);
  EXPECT_TRUE(Page.StyleOfId('a').Font.ShouldSkipDrawing);
  { until then the size of a line is that of the next font }
  EXPECT_FALSE(Page.StyleOfId('a').Font.PrimaryFont.IsLoadingFallback);
  Page.Load;
  EXPECT_EQ('BoldWoff2 ', Page.FLoaded);
  { the font has arrived }
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  EXPECT_FALSE(Page.StyleOfId('a').Font.ShouldSkipDrawing);
  { once is enough }
  Page.FEngine.Obj.UpdateActiveStyle;
  Page.Restyle;
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  Page.Load;
  EXPECT_EQ('BoldWoff2 ', Page.FLoaded);
  Page.Free;
end;

{ the sources are tried one after the other }
procedure PageFontsTest_NextSource;
var Page: TPage;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: local(No such font), url(missing), ' +
    { this kind of font nobody reads any more, so it is not even asked for }
    'url(x) format("embedded-opentype"), url(BoldWoff) } #a { font: 100px Web, Ahem }' +
    '@font-face { font-family: Gone; src: url(missing) } #b { font: 100px Gone, Ahem }', '<p id=a>A<p id=b>A');
  Page.Width('a', 'A');
  Page.Width('b', 'A');
  Page.Load;
  { only two of them were asked for }
  EXPECT_EQ('missing BoldWoff ', Page.FLoaded);
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  { Ahem }
  EXPECT_ABOUT(100, Page.Width('b', 'A'));
  Page.Free;
end;

{ the whole font is written in the style sheet }
procedure PageFontsTest_DataUrl;
var Page: TPage; Data: TBytes; Text: RawByteString;
begin
  Data := ReadTestFont('BoldWoff2');
  SetString(Text, PAnsiChar(@Data[0]), Length(Data));
  Page := TPage.Create('@font-face { font-family: Web; src: url("data:font/woff2;base64,' +
    UnicodeString(Base64Encode(SV(Text))) + '") } #a { font: 100px Web, Ahem }', '<p id=a>A');
  Page.Width('a', 'A');
  Page.Load;
  { nothing else had to be read }
  EXPECT_EQ('', Page.FLoaded);
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  Page.Free;
end;

{ a font of the system, by its own name }
procedure PageFontsTest_LocalByUniqueName;
var Page: TPage;
begin
  { the full name, or that for PostScript, and in small letters too }
  Page := TPage.Create('@font-face { font-family: Web; src: local("arimo bold") }' +
    '@font-face { font-family: Web2; src: local(Arimo-Bold) }' +
    '#a { font: 100px Web, Ahem } #b { font: 100px Web2, Ahem }', '<p id=a>A<p id=b>A');
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('b', 'A'));
  Page.Free;
end;

{ a font that is only for some letters }
procedure PageFontsTest_UnicodeRange;
var Page: TPage;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: url(BoldWoff); unicode-range: U+41-5A }' +
    '#a { font: 100px Web, Ahem }', '<p id=a>Aa');
  { a small letter is not in it, and so nothing is loaded }
  EXPECT_ABOUT(100, Page.Width('a', 'a'));
  EXPECT_FALSE(Page.FEngine.Obj.FontSelector.Loader.HasWaiting);
  Page.Width('a', 'A');
  Page.Load;
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  EXPECT_ABOUT(100, Page.Width('a', 'a'));
  Page.Free;
end;

{ of two fonts with the same name the later one wins, and with layers the later
  layer }
procedure PageFontsTest_LastRuleAndHighestLayerWin;
var Page: TPage;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: local(Ahem) }' +
    '@font-face { font-family: Web; src: local(Arimo-Bold) }' +
    '@layer one, two;' +
    '@layer two { @font-face { font-family: Deep; src: local(Arimo-Bold) } }' +
    '@layer one { @font-face { font-family: Deep; src: local(Ahem) } }' +
    '#a { font: 100px Web } #b { font: 100px Deep }', '<p id=a>A<p id=b>A');
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('a', 'A'));
  EXPECT_DOUBLE_EQ(Single(kBoldA), Page.Width('b', 'A'));
  Page.Free;
end;

{ the page can say that a font is smaller or higher than it is }
procedure PageFontsTest_Overrides;
var Page: TPage; Font: TSimpleFontData;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: local(Ahem); size-adjust: 50%; ascent-override: 120%;' +
    'descent-override: 40%; line-gap-override: 20% } #a { font: 100px Web }', '<p id=a>A');
  EXPECT_ABOUT(50, Page.Width('a', 'A'));
  Font := Page.StyleOfId('a').Font.PrimaryFont;
  { 120% of half of 100 pixels }
  EXPECT_EQ(60, Font.FontMetrics.Ascent);
  EXPECT_EQ(20, Font.FontMetrics.Descent);
  { with 10 pixels between the lines }
  EXPECT_EQ(90, Font.FontMetrics.LineSpacing);
  Page.Free;
end;

{ a font that has no bold letters gets some that are made up }
procedure PageFontsTest_SyntheticBold;
var Page: TPage;
begin
  Page := TPage.Create('@font-face { font-family: Web; src: local(Ahem) }' +
    '@font-face { font-family: Heavy; src: local(Arimo-Bold); font-weight: 700 }' +
    '#a { font: bold italic 100px Web } #b { font: bold 100px Heavy }' +
    { the page does not want any }
    '#c { font: bold 100px Web; font-synthesis: none }', '<p id=a>A<p id=b>A<p id=c>A');
  EXPECT_TRUE(Page.StyleOfId('a').Font.PrimaryFont.PlatformData.SyntheticBold);
  EXPECT_TRUE(Page.StyleOfId('a').Font.PrimaryFont.PlatformData.SyntheticItalic);
  EXPECT_FALSE(Page.StyleOfId('b').Font.PrimaryFont.PlatformData.SyntheticBold);
  EXPECT_FALSE(Page.StyleOfId('c').Font.PrimaryFont.PlatformData.SyntheticBold);
  Page.Free;
end;

{ --- what a style asks for --- }

{ lengths that are measured with letters }
procedure PageFontsTest_Units;
var Page: TPage; Style: TComputedStyle;

  procedure Check(ID: TCSSPropertyID; Expected: Single);
  begin
    EXPECT_ABOUT(Expected, Style.Length(ID).Pixels, GetCSSPropertyName(ID));
  end;

begin
  { Ahem: every letter is as wide as high, 0.8 of it above the line }
  Page := TPage.Create('html { font: 20px Ahem } p { font: 50px Ahem; width: 1ex; height: 1ch; ' +
    'padding-left: 1ic; padding-right: 1cap; padding-top: 1lh; margin-top: 1rch; margin-left: 1rlh; ' +
    'margin-bottom: 1rex } #a { line-height: 1.5 } #b { zoom: 2 } #c { font-size: 1ch }' +
    '#d { font: 100px Arimo; width: 1ch }', '<p id=a>A<p id=b>A<p id=c>A<p id=d>A');
  Style := Page.StyleOfId('a');
  { ex, ch, ic, cap and lh, and then the same for the root }
  Check(TCSSPropertyID.kWidth, 40);
  Check(TCSSPropertyID.kHeight, 50);
  Check(TCSSPropertyID.kPaddingLeft, 50);
  Check(TCSSPropertyID.kPaddingRight, 40);
  Check(TCSSPropertyID.kPaddingTop, 75);
  Check(TCSSPropertyID.kMarginTop, 20);
  Check(TCSSPropertyID.kMarginLeft, 20);
  Check(TCSSPropertyID.kMarginBottom, 16);
  { twice as large on a page part with a zoom }
  Style := Page.StyleOfId('b');
  Check(TCSSPropertyID.kWidth, 80);
  Check(TCSSPropertyID.kPaddingTop, 100);
  Check(TCSSPropertyID.kMarginTop, 40);
  { in font-size the ch is that of the parent }
  Style := Page.StyleOfId('c');
  Check(TCSSPropertyID.kWidth, 16);
  EXPECT_ABOUT(20, Style.FontSize);
  Style := Page.StyleOfId('d');
  Check(TCSSPropertyID.kWidth, 55.615234375);
  Page.Free;
end;

{ all that a style can say about its font }
procedure PageFontsTest_Description;
var Page: TPage; Font: PFontDescription;
begin
  Page := TPage.Create('#a { font: small-caps 600 condensed 40px/2 Web, sans-serif; letter-spacing: 3px;' +
    'word-spacing: 1em; font-feature-settings: "ss01" 2, "kern" off, "ss01" 3; font-kerning: none;' +
    'font-variant-numeric: tabular-nums slashed-zero; font-variant-ligatures: no-common-ligatures;' +
    'writing-mode: vertical-rl } #b { font-size: 41px } #c { font-family: initial }',
    '<div id=a lang=ja><p id=b>A</div><p id=c>A');
  Font := Page.StyleOfId('a').Font.Description;
  EXPECT_EQ(2, Length(Font.Family));
  EXPECT_EQ('Web', Font.Family[0].Name.Text);
  { a name that the page gives, and one for a whole kind of fonts }
  EXPECT_FALSE(Font.Family[0].IsGeneric);
  EXPECT_EQ('sans-serif', Font.Family[1].Name.Text);
  EXPECT_TRUE(Font.Family[1].IsGeneric);
  EXPECT_TRUE(Font.GenericFamily = kSansSerifFamily);
  EXPECT_DOUBLE_EQ(40, Font.ComputedSize);
  EXPECT_TRUE(Font.Weight = TFontSelectionValue.Create(600));
  EXPECT_TRUE(Font.Stretch = kCondensedWidthValue);
  EXPECT_TRUE(Font.VariantCaps = kSmallCaps);
  EXPECT_DOUBLE_EQ(3, Font.LetterSpacing);
  EXPECT_DOUBLE_EQ(40, Font.WordSpacing);
  { the same one twice counts only once, and the last value wins }
  EXPECT_EQ(2, Length(Font.FeatureSettings));
  EXPECT_EQ(3, Font.FeatureSettings[1].Value);
  EXPECT_TRUE(Font.Kerning = kNoneKerning);
  EXPECT_TRUE(Font.VariantNumeric.Spacing = kTabularNums);
  EXPECT_TRUE(Font.VariantNumeric.SlashedZero);
  EXPECT_TRUE(Font.Ligatures.Common = kDisabledLigaturesState);
  EXPECT_TRUE(Font.Orientation = kFontVerticalMixed);
  EXPECT_EQ('ja', Font.Locale.LocaleString.Text);
  { the child takes over all but the size }
  EXPECT_DOUBLE_EQ(41, Page.StyleOfId('b').Font.Description.ComputedSize);
  EXPECT_TRUE(Page.StyleOfId('c').Font.Description.GenericFamily = kStandardFamily);
  Page.Free;
end;

{ a style that changes nothing about the font uses the same one }
procedure PageFontsTest_SharedWithTheParent;
var Page: TPage;
begin
  Page := TPage.Create('#a { font: 20px Ahem } #b { color: red; font-size: 1em } #c { letter-spacing: 1px }',
    '<div id=a><p id=b>A<p id=c>A</div>');
  EXPECT_TRUE(Page.StyleOfId('a').Font = Page.StyleOfId('b').Font);
  EXPECT_TRUE(Page.StyleOfId('a').Font <> Page.StyleOfId('c').Font);
  Page.Free;
end;

{ makes fonts look alike in size, measured by their small letters }
procedure PageFontsTest_SizeAdjust;
var Page: TPage;
begin
  { the ex of Ahem is 0.8, and 100 pixels are to look like a font whose ex is 0.4 }
  Page := TPage.Create('#a { font: 100px Ahem; font-size-adjust: 0.4 } #b { font: 100px Ahem; ' +
    'font-size-adjust: from-font }', '<p id=a>A<p id=b>A');
  EXPECT_ABOUT(50, Page.Width('a', 'A'));
  EXPECT_ABOUT(100, Page.Width('b', 'A'));
  Page.Free;
end;

procedure RegisterTests;
begin
  TEST('FontFaceCacheTest', 'Instantiate', FontFaceCacheTest_Instantiate);
  TEST('FontFaceCacheTest', 'SimpleWidthMatch', FontFaceCacheTest_SimpleWidthMatch);
  TEST('FontFaceCacheTest', 'SimpleWeightMatch', FontFaceCacheTest_SimpleWeightMatch);
  TEST('FontFaceCacheTest', 'WidthRangeMatching', FontFaceCacheTest_WidthRangeMatching);
  TEST('FontFaceCacheTest', 'WidthRangeMatchingBetween400500', FontFaceCacheTest_WidthRangeMatchingBetween400500);
  TEST('FontFaceCacheTest', 'StretchRangeMatching', FontFaceCacheTest_StretchRangeMatching);
  TEST('FontFaceCacheTest', 'ObliqueRangeMatching', FontFaceCacheTest_ObliqueRangeMatching);
  TEST('FontFaceCacheTest', 'CaseInsensitiveFamilySurrogateCollision',
    FontFaceCacheTest_CaseInsensitiveFamilySurrogateCollision);
  TEST('FontSizeFunctionsTest', 'GetComputedSizeFromSpecifiedSize_MinFontSize',
    FontSizeFunctionsTest_GetComputedSizeFromSpecifiedSize_MinFontSize);
  TEST('FontSizeFunctionsTest', 'GetComputedSizeFromSpecifiedSize_MinLogicalFontSize',
    FontSizeFunctionsTest_GetComputedSizeFromSpecifiedSize_MinLogicalFontSize);
  TEST('FontSizeFunctionsTest', 'TestFontSizeForKeyword', FontSizeFunctionsTest_TestFontSizeForKeyword);
  TEST('PageFontsTest', 'Woff', PageFontsTest_Woff);
  TEST('PageFontsTest', 'BrokenFiles', PageFontsTest_BrokenFiles);
  TEST('PageFontsTest', 'LoadsOnlyWhatIsUsed', PageFontsTest_LoadsOnlyWhatIsUsed);
  TEST('PageFontsTest', 'NextSource', PageFontsTest_NextSource);
  TEST('PageFontsTest', 'DataUrl', PageFontsTest_DataUrl);
  TEST('PageFontsTest', 'LocalByUniqueName', PageFontsTest_LocalByUniqueName);
  TEST('PageFontsTest', 'UnicodeRange', PageFontsTest_UnicodeRange);
  TEST('PageFontsTest', 'LastRuleAndHighestLayerWin', PageFontsTest_LastRuleAndHighestLayerWin);
  TEST('PageFontsTest', 'Overrides', PageFontsTest_Overrides);
  TEST('PageFontsTest', 'SyntheticBold', PageFontsTest_SyntheticBold);
  TEST('PageFontsTest', 'Units', PageFontsTest_Units);
  TEST('PageFontsTest', 'Description', PageFontsTest_Description);
  TEST('PageFontsTest', 'SharedWithTheParent', PageFontsTest_SharedWithTheParent);
  TEST('PageFontsTest', 'SizeAdjust', PageFontsTest_SizeAdjust);
end;

end.
