{ blink.css_font_selector - finds the font for a name in a style: that of an
  @font-face, or one that the settings give. After Chromium 150's third_party/
  blink/renderer/core/css/css_font_selector.* and css_font_selector_base.*.
  Copyright (C) 2007, 2008, 2011 Apple Inc., 2007, 2008 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-
  apple.txt and LICENSE.

  What is different here:
  - @font-palette-values and @font-feature-values do not count yet. }
unit blink.css_font_selector;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.atomic_string, blink.css_length_resolver, blink.style_rule, blink.font_description,
  blink.simple_font_data, blink.font, blink.css_font_face, blink.font_face_cache;

type
  TCSSFontSelector = class(TFontSelector)
  private
    FCache: TFontFaceCache;
    FLoader: TFontLoader;
    { of the rules, now and before Clear; and of scripts }
    FFaces, FFacesBefore, FAdded: TArray<TFontFace>;
    procedure SetLoader(Value: TFontLoader);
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
    { those of scripts come after all of the rules }
    procedure AddAdded;
    procedure SetAdded(const Faces: TArray<TFontFace>);
    property Faces: TArray<TFontFace> read FFaces;
    property Added: TArray<TFontFace> read FAdded;
    property Cache: TFontFaceCache read FCache;
    { one that knows some fonts already may take its place }
    property Loader: TFontLoader read FLoader write SetLoader;
  end;

implementation

uses blink.font_cache, blink.font_size_functions;

{ The fonts that the page itself brings, by @font-face or new FontFace(). It is asked before those of the system. }
constructor TCSSFontSelector.Create;
begin
  inherited Create;
  FCache := TFontFaceCache.Create;
  FLoader := TFontLoader.Create;
  FLoader.Selector := Self;
end;

procedure TCSSFontSelector.Trace(Visitor: TVisitor);
var Face: TFontFace;
begin
  Visitor.Trace(FCache);
  Visitor.Trace(FLoader);
  for Face in FFaces do Visitor.Trace(Face);
  for Face in FFacesBefore do Visitor.Trace(Face);
  for Face in FAdded do Visitor.Trace(Face);
  inherited;
end;

{ The style sheets are about to be read again. The faces stay in FFacesBefore, so that fonts that are loaded need not be
  loaded once more, and so that scripts keep the objects that they have. }
procedure TCSSFontSelector.Clear;
var Face: TFontFace;
begin
  FCache.Clear;
  for Face in FFaces do Face.Forget;
  for Face in FAdded do Face.Forget;
  FFacesBefore := FFaces;
  FFaces := nil;
  FallbackMap.InvalidateAll;
end;

{  }
procedure TCSSFontSelector.AddRule(Rule: TStyleRuleFontFace; LayerOrder: Word; Resolver: TCSSLengthResolver);
var Face: TFontFace; Text: UnicodeString; I: LongInt;
begin
  Text := '';
  { Its properties as one text, by which it can be told whether a script has changed the rule. }
  for I := 0 to Rule.Properties.Count - 1 do
    Text := Text + WideChar(Ord(Rule.Properties[I].ID)) + Rule.Properties[I].Value.CssText + ';';
  { a script may have the one that there was }
  for I := 0 to High(FFacesBefore) do
    if (FFacesBefore[I].Rule = Rule) and (FFacesBefore[I].LayerOrder = LayerOrder) and
      (FFacesBefore[I].RuleText = Text) then
    begin
      Face := FFacesBefore[I];
      Insert(Face, FFaces, Length(FFaces));
      FCache.Add(Face);
      Exit;
    end;
  Face := TFontFace.FromRule(Rule, LayerOrder, FLoader, Resolver);
  if Face = nil then Exit;
  Face.RuleText := Text;
  Insert(Face, FFaces, Length(FFaces));
  FCache.Add(Face);
end;

{ Whoever loads tells this object when a font has come. }
procedure TCSSFontSelector.SetLoader(Value: TFontLoader);
begin
  FLoader := Value;
  FLoader.Selector := Self;
end;

procedure TCSSFontSelector.AddAdded;
var Face: TFontFace;
begin
  FFacesBefore := nil;
  for Face in FAdded do FCache.Add(Face);
end;

{ document.fonts.add() and delete(). All faces are put into the cache anew, in the order that counts. }
procedure TCSSFontSelector.SetAdded(const Faces: TArray<TFontFace>);
var Face: TFontFace;
begin
  FCache.Clear;
  for Face in FFaces do Face.Forget;
  for Face in FAdded do Face.Forget;
  FAdded := Faces;
  for Face in FFaces do FCache.Add(Face);
  AddAdded;
  FallbackMap.InvalidateAll;
end;

{ nil if there is no such font: then the next name in font-family is tried. }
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
  { font-size-adjust: another font may have small letters that are smaller, and is enlarged to match. }
  if (Found <> nil) and Description.HasSizeAdjust and MetricsMultiplierAdjustedFontSize(Found, Description, Size) then
  begin
    Adjusted := Description;
    Adjusted.AdjustedSize := Size;
    Found := FontCache.GetFontData(Adjusted, Name);
  end;
  Result := Found;
end;

{ Tells which letters are needed. A font is cut into files by unicode-range, and only those with these letters are
  loaded. }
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
