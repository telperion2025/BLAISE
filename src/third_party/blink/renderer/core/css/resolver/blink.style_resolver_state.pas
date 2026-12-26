{ blink.style_resolver_state - what is known while the style of one element is
  worked out: the styles around it, how long an em is, and the font. After
  Chromium 150's third_party/blink/renderer/core/css/resolver/
  style_resolver_state.*, font_builder.*, css/font_size_functions.* and
  css/css_to_length_conversion_data.*. (C) 1999 Lars Knoll, (C) 2003-2011 Apple
  Inc., (C) 2013 Google Inc. Pascal version copyright (c) 2026 telperion2025.
  LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Chromium keeps the sizes that lengths depend on in an object which it renews when one of them changes. Here they
    are read from the style each time.
  - There are no fonts yet. An ex and a ch are half an em, and a line of normal height is 1.15 em. GetFontUnit is
    for the fonts to come. }
unit blink.style_resolver_state;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses
  blink.heap, blink.css_value_keywords, blink.css_value, blink.css_length_resolver, blink.dom,
  blink.computed_style_constants, blink.computed_style, blink.style_color, blink.computed_value,
  blink.property_registration, blink.css_parser_context, blink.media_query_evaluator;

const
  kMaximumAllowedFontSize = 10000;
  { medium, as a number of the words from xx-small to xxx-large }
  kInitialKeywordSize = 4;

type
  TStyleResolverState = class;

  { what is the same for all elements of a document }
  TStyleSettings = record
    Document: TDocument;
    { without the bars of the browser, and with them }
    LargeViewportWidth, LargeViewportHeight, SmallViewportWidth, SmallViewportHeight: Double;
    DefaultFontSize, DefaultFixedFontSize, MinimumFontSize, MinimumLogicalFontSize: LongInt;
    PrefersDark: Boolean;
    TextAreasAreResizable: Boolean;
    LinkColors: TTextLinkColors;
    { what the page may use of the names of its own. May be nil }
    Registry: TPropertyRegistry;
    { of a declaration that brings none }
    ParserContext: TCSSParserContext;
    { for media() in if(). May be nil, and then none matches }
    MediaEvaluator: TMediaQueryEvaluator;
    { every property as it is at first }
    InitialStyle: TComputedStyle;
    class function Create(ADocument: TDocument; Width, Height: Double): TStyleSettings; static;
  end;
  PStyleSettings = ^TStyleSettings;

  TStyleLengthResolver = class(TCSSLengthResolver)
  private
    FState: TStyleResolverState;
    function UnitOf(Which: TFontUnit; Style: TComputedStyle; Zoom: Single): Single;
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  public
    constructor Create(State: TStyleResolverState; Zoom: Single);
    function SiblingIndex: LongInt; override;
    function SiblingCount: LongInt; override;
  end;

  { of a font, as an element or its parent has it }
  TFontSize = record
    { 1 to 8, or 0 }
    Keyword: LongInt;
    Value: Single;
    IsAbsolute: Boolean;
  end;

  { while it lives, no garbage may be collected }
  TStyleResolverState = class
  private
    FSettings: PStyleSettings;
    FElement: TElement;
    FPseudoId: TPseudoId;
    FStyle, FParentStyle, FLayoutParentStyle, FRootStyle: TComputedStyle;
    FLengths, FUnzoomed: TStyleLengthResolver;
    FComputer: TValueComputer;
    FFontSize: TFontSize;
    FHasFontSize, FOwnLineHeight: Boolean;
    FHasAppliedFont: Boolean;
    function ParentFontSize: TFontSize;
    function IsMonospace(Style: TComputedStyle): Boolean;
    procedure SetStyle(Style: TComputedStyle);
    function GetColorContext: TColorContext;
  public
    { ParentStyle is nil for the root and for the document }
    constructor Create(Settings: PStyleSettings; Element: TElement; PseudoId: TPseudoId; ParentStyle, LayoutParentStyle,
      RootStyle: TComputedStyle);
    destructor Destroy; override;
    { sets the zoom, and that of the parent counts too }
    procedure SetZoom(Value: Single);
    procedure SetFontSize(const Size: TFontSize);
    { after all that a font is made of was set, and the zoom }
    procedure UpdateFont;
    { and after line-height: an lh is now the element's own }
    procedure UpdateLineHeight;
    function FontSizeForKeyword(Keyword: LongInt; IsMonospace: Boolean): Single;
    function IsRoot: Boolean;
    property Settings: PStyleSettings read FSettings;
    property Element: TElement read FElement;
    property PseudoId: TPseudoId read FPseudoId;
    { the one that is made }
    property Style: TComputedStyle read FStyle write SetStyle;
    { that from which it inherits }
    property ParentStyle: TComputedStyle read FParentStyle;
    { of the nearest element above that has a box }
    property LayoutParentStyle: TComputedStyle read FLayoutParentStyle;
    { nil for the root }
    property RootStyle: TComputedStyle read FRootStyle;
    property ParentSize: TFontSize read ParentFontSize;
    { in pixels of the screen, and in those of the page }
    property Lengths: TStyleLengthResolver read FLengths;
    property Unzoomed: TStyleLengthResolver read FUnzoomed;
    property ColorContext: TColorContext read GetColorContext;
    property Computer: TValueComputer read FComputer;
  end;

{ the size that text has on the screen }
function ComputedFontSize(const Settings: TStyleSettings; Zoom, SpecifiedSize: Single; IsAbsolute: Boolean): Single;
{ the word for size="..." of the element font, 1 to 7 }
function LegacyFontSize(const Settings: TStyleSettings; Pixels: LongInt; IsMonospace: Boolean): LongInt;

implementation

uses Math, blink.length, blink.css_values;

{ --- TStyleSettings }

class function TStyleSettings.Create(ADocument: TDocument; Width, Height: Double): TStyleSettings;
begin
  Result := Default(TStyleSettings);
  Result.Document := ADocument;
  Result.LargeViewportWidth := Width;
  Result.LargeViewportHeight := Height;
  Result.SmallViewportWidth := Width;
  Result.SmallViewportHeight := Height;
  Result.DefaultFontSize := 16;
  Result.DefaultFixedFontSize := 13;
  Result.MinimumLogicalFontSize := 6;
  Result.TextAreasAreResizable := True;
end;

{ --- sizes of fonts }

type
  TFontSizeTable = array[9..16, 1..8] of Byte;

const
  { from xx-small to xxx-large, for a medium of 9 to 16 }
  kQuirksFontSizeTable: TFontSizeTable = (
    (9, 9, 9, 9, 11, 14, 18, 28),
    (9, 9, 9, 10, 12, 15, 20, 31),
    (9, 9, 9, 11, 13, 17, 22, 34),
    (9, 9, 10, 12, 14, 18, 24, 37),
    (9, 9, 10, 13, 16, 20, 26, 40),
    (9, 9, 11, 14, 17, 21, 28, 42),
    (9, 10, 12, 15, 17, 23, 30, 45),
    (9, 10, 13, 16, 18, 24, 32, 48));
  kStrictFontSizeTable: TFontSizeTable = (
    (9, 9, 9, 9, 11, 14, 18, 27),
    (9, 9, 9, 10, 12, 15, 20, 30),
    (9, 9, 10, 11, 13, 17, 22, 33),
    (9, 9, 10, 12, 14, 18, 24, 36),
    (9, 10, 12, 13, 16, 20, 26, 39),
    (9, 10, 12, 14, 17, 21, 28, 42),
    (9, 10, 13, 15, 18, 23, 30, 45),
    (9, 10, 13, 16, 18, 24, 32, 48));
  { for other sizes of medium }
  kFontSizeFactors: array[1..8] of Single = (0.60, 0.75, 0.89, 1.0, 1.2, 1.5, 2.0, 3.0);

function MediumSize(const Settings: TStyleSettings; IsMonospace: Boolean): LongInt;
begin
  if IsMonospace then Result := Settings.DefaultFixedFontSize else Result := Settings.DefaultFontSize;
end;

function KeywordPixels(const Settings: TStyleSettings; Keyword: LongInt; IsMonospace: Boolean): Single;
var Medium: LongInt;
begin
  Assert((Keyword >= 1) and (Keyword <= 8));
  Medium := MediumSize(Settings, IsMonospace);
  if (Medium >= Low(TFontSizeTable)) and (Medium <= High(TFontSizeTable)) then
  begin
    if Settings.Document.InQuirksMode then Exit(kQuirksFontSizeTable[Medium, Keyword]);
    Exit(kStrictFontSizeTable[Medium, Keyword]);
  end;
  Result := Max(kFontSizeFactors[Keyword] * Medium, Single(Max(Settings.MinimumLogicalFontSize, 1)));
end;

function LegacyFontSize(const Settings: TStyleSettings; Pixels: LongInt; IsMonospace: Boolean): LongInt;
var
  Medium, I: LongInt;
  Sum: Single;
begin
  Medium := MediumSize(Settings, IsMonospace);
  for I := 2 to 7 do
  begin
    if (Medium < Low(TFontSizeTable)) or (Medium > High(TFontSizeTable)) then
      Sum := (kFontSizeFactors[I] + kFontSizeFactors[I + 1]) * Medium
    else if Settings.Document.InQuirksMode then
      Sum := kQuirksFontSizeTable[Medium, I] + kQuirksFontSizeTable[Medium, I + 1]
    else
      Sum := kStrictFontSizeTable[Medium, I] + kStrictFontSizeTable[Medium, I + 1];
    if Pixels * 2 < Sum then Exit(I - 1);
  end;
  Result := 7;
end;

function ComputedFontSize(const Settings: TStyleSettings; Zoom, SpecifiedSize: Single; IsAbsolute: Boolean): Single;
begin
  if Abs(SpecifiedSize) < 1.1920929e-7 then Exit(0);
  if SpecifiedSize < Settings.MinimumFontSize then SpecifiedSize := Settings.MinimumFontSize;
  if (SpecifiedSize < Settings.MinimumLogicalFontSize) and not IsAbsolute then
    SpecifiedSize := Settings.MinimumLogicalFontSize;
  Result := Min(Single(kMaximumAllowedFontSize), Single(SpecifiedSize * Zoom));
end;

{ --- TStyleLengthResolver }

constructor TStyleLengthResolver.Create(State: TStyleResolverState; Zoom: Single);
begin
  inherited Create(Zoom);
  FState := State;
end;

function TStyleLengthResolver.UnitOf(Which: TFontUnit; Style: TComputedStyle; Zoom: Single): Single;
var Height: TLength;
begin
  Result := Style.FontSpecifiedSize * Zoom;
  case Which of
    TFontUnit.kEx, TFontUnit.kCh: Result := Result / 2;
    TFontUnit.kCap: Result := Result * Single(0.7);
    TFontUnit.kLineHeight:
      begin
        Height := Style.LineHeight;
        if Height.IsAuto then Result := Result * Single(1.15)
        else if Height.IsPercent then
          Result := Style.FontSize * Height.Percent / 100 / Style.EffectiveZoom * Zoom
        else Result := Height.Pixels / Style.EffectiveZoom * Zoom;
      end;
  end;
end;

function TStyleLengthResolver.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
var Style: TComputedStyle;
begin
  if OfRoot and (FState.FRootStyle <> nil) then Style := FState.FRootStyle
  else if (Which = TFontUnit.kLineHeight) and not FState.FOwnLineHeight and (FState.FParentStyle <> nil) then
    Style := FState.FParentStyle
  else Style := FState.FStyle;
  Result := UnitOf(Which, Style, Zoom);
end;

function TStyleLengthResolver.ViewportWidth(Kind: TViewportKind): Double;
begin
  if Kind = TViewportKind.kSmall then Result := FState.FSettings.SmallViewportWidth
  else Result := FState.FSettings.LargeViewportWidth;
end;

function TStyleLengthResolver.ViewportHeight(Kind: TViewportKind): Double;
begin
  if Kind = TViewportKind.kSmall then Result := FState.FSettings.SmallViewportHeight
  else Result := FState.FSettings.LargeViewportHeight;
end;

{ without a container it is the window }
function TStyleLengthResolver.ContainerWidth: Double;
begin
  Result := FState.FSettings.SmallViewportWidth;
end;

function TStyleLengthResolver.ContainerHeight: Double;
begin
  Result := FState.FSettings.SmallViewportHeight;
end;

function TStyleLengthResolver.IsHorizontalWritingMode: Boolean;
begin
  Result := FState.FStyle.IsHorizontalWritingMode;
end;

function TStyleLengthResolver.SiblingIndex: LongInt;
var Sibling: TElement;
begin
  Result := 0;
  Sibling := FState.FElement;
  while Sibling <> nil do
  begin
    Inc(Result);
    Sibling := PreviousElementSibling(Sibling);
  end;
end;

function TStyleLengthResolver.SiblingCount: LongInt;
var Sibling: TElement;
begin
  Result := SiblingIndex;
  Sibling := FState.FElement;
  if Sibling <> nil then Sibling := NextElementSibling(Sibling);
  while Sibling <> nil do
  begin
    Inc(Result);
    Sibling := NextElementSibling(Sibling);
  end;
end;

{ --- TStyleResolverState }

constructor TStyleResolverState.Create(Settings: PStyleSettings; Element: TElement; PseudoId: TPseudoId; ParentStyle,
  LayoutParentStyle, RootStyle: TComputedStyle);
begin
  FSettings := Settings;
  FElement := Element;
  FPseudoId := PseudoId;
  FParentStyle := ParentStyle;
  FLayoutParentStyle := LayoutParentStyle;
  FRootStyle := RootStyle;
  FLengths := TStyleLengthResolver.Create(Self, 1);
  FUnzoomed := TStyleLengthResolver.Create(Self, 1);
  FComputer := TValueComputer.Create;
end;

destructor TStyleResolverState.Destroy;
begin
  FComputer.Free;
  FUnzoomed.Free;
  FLengths.Free;
  inherited Destroy;
end;

procedure TStyleResolverState.SetStyle(Style: TComputedStyle);
begin
  FStyle := Style;
  FLengths.Zoom := Style.EffectiveZoom;
  FHasFontSize := False;
  FHasAppliedFont := False;
  FOwnLineHeight := False;
  FComputer.Context := ColorContext;
end;

function TStyleResolverState.GetColorContext: TColorContext;
begin
  Result.Resolver := FUnzoomed;
  Result.LinkColors := @FSettings.LinkColors;
  Result.IsDark := FStyle.DarkColorScheme;
end;

function TStyleResolverState.IsRoot: Boolean;
begin
  Result := (FElement <> nil) and (FPseudoId = kPseudoIdNone) and (FElement.ParentNode = FSettings.Document);
end;

procedure TStyleResolverState.SetZoom(Value: Single);
var Zoom: Single;
begin
  Zoom := Value;
  if FParentStyle <> nil then Zoom := FParentStyle.EffectiveZoom * Value;
  { as Chromium: neither so small nor so large that it is no use }
  Zoom := EnsureRange(Zoom, Single(1e-6), Single(1e6));
  FStyle.SetZoom(Value);
  FStyle.SetEffectiveZoom(Zoom);
  FLengths.Zoom := Zoom;
end;

{ --- the font }

function TStyleResolverState.ParentFontSize: TFontSize;
begin
  Result := Default(TFontSize);
  if FParentStyle = nil then Exit;
  Result.Keyword := FParentStyle.FontKeywordSize;
  Result.Value := FParentStyle.FontSpecifiedSize;
  Result.IsAbsolute := FParentStyle.FontIsAbsoluteSize;
end;

function TStyleResolverState.FontSizeForKeyword(Keyword: LongInt; IsMonospace: Boolean): Single;
begin
  Result := KeywordPixels(FSettings^, Keyword, IsMonospace);
end;

{ only if there is no other family than that }
function TStyleResolverState.IsMonospace(Style: TComputedStyle): Boolean;
var
  Families: TCSSValueList;
begin
  if (Style = nil) or not (Style.FontFamily is TCSSValueList) then Exit(False);
  Families := TCSSValueList(Style.FontFamily);
  Result := (Families.Count = 1) and (Families[0] is TCSSIdentifierValue) and
    (TCSSIdentifierValue(Families[0]).ValueID = TCSSValueID.kMonospace);
end;

procedure TStyleResolverState.SetFontSize(const Size: TFontSize);
begin
  if Size.Value < 0 then Exit;
  FFontSize := Size;
  FFontSize.Value := Min(Single(kMaximumAllowedFontSize), Size.Value);
  FHasFontSize := True;
end;

procedure TStyleResolverState.UpdateFont;
var
  Size: TFontSize;
  Factor: Single;
  Monospace: Boolean;
begin
  if FHasFontSize then Size := FFontSize
  else
  begin
    Size.Keyword := FStyle.FontKeywordSize;
    Size.Value := FStyle.FontSpecifiedSize;
    Size.IsAbsolute := FStyle.FontIsAbsoluteSize;
  end;
  FHasFontSize := False;
  Monospace := IsMonospace(FStyle);
  if (Size.Value = 0) and (Size.Keyword <> 0) then Size.Value := FontSizeForKeyword(Size.Keyword, Monospace);
  { text of one width looks larger than other text }
  if not Size.IsAbsolute and not FHasAppliedFont and
    (Monospace <> IsMonospace(FParentStyle)) then
  begin
    if Size.Keyword <> 0 then Size.Value := FontSizeForKeyword(Size.Keyword, Monospace)
    else
    begin
      Factor := Single(FSettings.DefaultFixedFontSize) / FSettings.DefaultFontSize;
      if Monospace then Size.Value := Size.Value * Factor else Size.Value := Size.Value / Factor;
    end;
  end;
  FHasAppliedFont := True;
  FStyle.SetFontKeywordSize(Size.Keyword);
  FStyle.SetFontSpecifiedSize(Size.Value);
  FStyle.SetFontIsAbsoluteSize(Size.IsAbsolute);
  FStyle.SetFontSize(ComputedFontSize(FSettings^, FStyle.EffectiveZoom, Size.Value, Size.IsAbsolute));
end;

procedure TStyleResolverState.UpdateLineHeight;
begin
  FOwnLineHeight := True;
end;

end.
