{ blink.css_font_selector - finds the font for a name in a style: that of an
  @font-face, or one that the settings give. After Chromium 150's third_party/
  blink/renderer/core/css/css_font_selector.* and css_font_selector_base.*.
  Copyright (C) 2007, 2008, 2011 Apple Inc., 2007, 2008 Google Inc. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/blink-
  apple.txt and LICENSE.

  What is different here:
  - @font-palette-values and @font-feature-values do not count yet. }
unit blink.css_font_selector;

{$mode delphi}{$H+}

interface

uses
  blink.heap, blink.atomic_string, blink.css_length_resolver, blink.style_rule, blink.font_description,
  blink.simple_font_data, blink.font, blink.css_font_face, blink.font_face_cache;

type
  TCSSFontSelector = class(TFontSelector)
  private
    FCache: TFontFaceCache;
    FLoader: TFontLoader;
  public
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function GetFontData(const Description: TFontDescription; const Family: TFontFamily): TFontData; override;
    procedure WillUseFontData(const Description: TFontDescription; const Family: TFontFamily;
      const Text: UnicodeString); override;
    procedure WillUseRange(const Description: TFontDescription; const Family: TAtomicString;
      Range: TFontDataForRangeSet); override;
    { when the style sheets are read anew }
    procedure Clear;
    procedure AddRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Resolver: TCSSLengthResolver);
    property Cache: TFontFaceCache read FCache;
    property Loader: TFontLoader read FLoader;
  end;

implementation

uses blink.font_cache, blink.font_size_functions;

constructor TCSSFontSelector.Create;
begin
  inherited Create;
  FCache := TFontFaceCache.Create;
  FLoader := TFontLoader.Create;
  FLoader.Selector := Self;
end;

procedure TCSSFontSelector.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FCache);
  Visitor.Trace(FLoader);
  inherited;
end;

procedure TCSSFontSelector.Clear;
begin
  FCache.Clear;
  FallbackMap.InvalidateAll;
end;

procedure TCSSFontSelector.AddRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Resolver: TCSSLengthResolver);
var Face: TFontFace;
begin
  Face := TFontFace.FromRule(Rule, LayerOrder, FLoader, Resolver);
  if Face <> nil then FCache.Add(Face);
end;

function TCSSFontSelector.GetFontData(const Description: TFontDescription; const Family: TFontFamily): TFontData;
var Face: TCSSSegmentedFontFace; Name: TAtomicString; Found: TSimpleFontData; Adjusted: TFontDescription; Size: Single;
begin
  if not Family.IsGeneric then
  begin
    Face := FCache.Get(Description, Family.Name);
    if Face <> nil then Exit(Face.GetFontData(Description));
  end;
  Name := FamilyNameFromSettings(Description, Family);
  if Name.IsEmpty then Exit(nil);
  Found := FontCache.GetFontData(Description, Name);
  if (Found <> nil) and Description.HasSizeAdjust and MetricsMultiplierAdjustedFontSize(Found, Description, Size) then
  begin
    Adjusted := Description;
    Adjusted.AdjustedSize := Size;
    Found := FontCache.GetFontData(Adjusted, Name);
  end;
  Result := Found;
end;

procedure TCSSFontSelector.WillUseFontData(const Description: TFontDescription; const Family: TFontFamily;
  const Text: UnicodeString);
var Face: TCSSSegmentedFontFace;
begin
  if Family.IsGeneric then Exit;
  Face := FCache.Get(Description, Family.Name);
  if Face <> nil then Face.WillUseFontData(Text);
end;

procedure TCSSFontSelector.WillUseRange(const Description: TFontDescription; const Family: TAtomicString;
  Range: TFontDataForRangeSet);
var Face: TCSSSegmentedFontFace;
begin
  Face := FCache.Get(Description, Family);
  if Face <> nil then Face.WillUseRange(Range);
end;

end.
