{ blink.canvas_font_cache - what the texts mean that a canvas gets for its font and its filter. After Chromium 150's
  third_party/blink/renderer/core/html/canvas/canvas_font_cache.* and
  third_party/blink/renderer/modules/canvas/canvas2d/canvas_rendering_context_2d.cc (ResolveFont). Copyright 2015, 2017
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is different
  here:
  - Nothing is kept for the next time. }
unit blink.canvas_font_cache;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.compositor_filter_operations, blink.dom, blink.font, blink.font_description, blink.layout_locale;

{ Text is like the property font. Element, which may be nil, is the canvas from whose font it goes on. False if it is
  wrong }
function ResolveCanvasFont(Element: TElement; const Text: UnicodeString; out Description: TFontDescription;
  out Selector: TFontSelector): Boolean;
{ whether it is one at all }
function IsCanvasFilter(const Text: UnicodeString): Boolean;
{ Text is right. Font is that of the canvas; nil if it has none yet. nil if there is nothing to do }
function ResolveCanvasFilter(Element: TElement; const Text: UnicodeString; Font: PFontDescription; Width,
  Height: LongInt): ICompositorFilters;

implementation

uses
  gfx.geometry, url.gurl, blink.heap, blink.computed_style, blink.computed_style_constants, blink.css_parser,
  blink.css_parser_context, blink.css_parser_mode, blink.css_property_names, blink.css_property_value_set,
  blink.css_unparsed_values, blink.css_value, blink.css_value_text, blink.filter_effect_builder, blink.font_builder,
  blink.image_resource, blink.length, blink.local_frame, blink.media_values,
  blink.layout_object, blink.page_layout, blink.style_builder, blink.style_engine, blink.style_resolver_state,
  blink.v8_binding;

type
  P = TCSSPropertyID;

  { what a text is worked out with }
  TCanvasStyle = record
    Settings: TStyleSettings;
    { from which it inherits }
    Parent, Root: TComputedStyle;
    Images: TImageLoader;
  end;

var
  { for a canvas without a page }
  LoneEngine: TPersistent<TStyleEngine>;

{ A canvas follows the rules for new pages, whatever the page is. }
function ParserContext: TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
end;

{ Reads a text such as "italic 12px serif". nil if it is wrong. }
function ParseFont(const Text: UnicodeString): TCSSPropertyValueSet;
var
  I: SizeInt;
  C: WideChar;
  Quote: WideChar;
begin
  Result := nil;
  { Nothing may come behind the value: outside of quotation marks there must be none of the characters that end it. }
  Quote := #0;
  for C in Text do
    if Quote <> #0 then
    begin
      if C = Quote then
        Quote := #0;
    end
    else if (C = '"') or (C = '''') then
      Quote := C
    else if (C = ';') or (C = '!') or (C = '{') or (C = '}') then
      Exit;
  Result := ParseInlineStyle('font:' + Text, ParserContext);
  if (Result = nil) or (Result.Count = 0) then
    Exit(nil);
  { Words such as inherit, and variables, are not allowed. }
  for I := 0 to Result.Count - 1 do
    if (Result[I].Value is TCSSWideKeywordValue) or (Result[I].Value is TCSSUnparsedDeclarationValue) or
      (Result[I].Value is TCSSPendingSubstitutionValue) then
      Exit(nil);
end;

{ Puts all parts of a font into a style. The size counts from that of the parent. A canvas has only single lines, so the
  height of a line does not matter. }
procedure ApplyFont(State: TStyleResolverState; Properties: TCSSPropertyValueSet);
var
  I: SizeInt;
begin
  for I := 0 to Properties.Count - 1 do
    if Properties[I].ID <> P.kLineHeight then
      ApplyProperty(Properties[I].ID, State, Properties[I].Value);
  State.UpdateFont;
end;

{ What sizes such as 2em count from: the style of the canvas, or 10px sans-serif if it is not in a page. Fonts and
  pictures are those of its page. }
procedure FindStyle(Element: TElement; out R: TCanvasStyle);
var
  Page: TPageLayout;
  Engine: TStyleEngine;
  State: TStyleResolverState;
begin
  R := Default(TCanvasStyle);
  Page := nil;
  if (Element <> nil) and Element.IsConnected then
    Page := Styled(Element);
  { In a page: its own style. }
  if Page <> nil then
  begin
    Engine := Page.Engine;
    R.Parent := StyleOf(Element);
    R.Root := StyleOf(Element.GetDocument.DocumentElement);
  end
  else
  begin
    if (Element = nil) and (CurrentRealm <> nil) then
      Page := Styled(WindowOfRealm(CurrentRealm).Document)
    else if (Element <> nil) and (Element.GetDocument <> nil) then
      { it may still use the fonts of the page }
      Page := Styled(Element.GetDocument);
    if Page <> nil then
      Engine := Page.Engine
    { There is no page at all, as in a worker of its own. }
    else if LoneEngine.Obj = nil then
      LoneEngine.Obj := TStyleEngine.Create(TDocument.Create, GURL('about:blank'), TMediaValuesData.Create(800, 600));
    if Page = nil then
      Engine := LoneEngine.Obj;
  end;
  R.Settings := Engine.Settings;
  R.Images := Engine.Images;
  if R.Root = nil then
    R.Root := R.Settings.InitialStyle;
  { Nothing to inherit from, so this is what counts. }
  if R.Parent = nil then
  begin
    R.Parent := TComputedStyle.CreateInheriting(R.Settings.InitialStyle, R.Settings.InitialStyle);
    State := TStyleResolverState.Create(@R.Settings, nil, kPseudoIdNone, R.Settings.InitialStyle,
      R.Settings.InitialStyle, R.Root);
    State.Style := R.Parent;
    ApplyFont(State, ParseFont('10px sans-serif'));
    State.FinishFont;
    State.Free;
  end;
end;

{ The pixels of a canvas are its own: neither the zoom of the page nor the smallest size that somebody has set count
  here. }
procedure TakeSizes(var Description: TFontDescription);
begin
  { there is neither zoom nor a least size }
  Description.ComputedSize := Description.SpecifiedSize;
  Description.AdjustedSize := Description.SpecifiedSize;
  Description.SubpixelAscentDescent := True;
end;

{ Works out the font as if the text was the property font of an element within the canvas. }
function ResolveCanvasFont(Element: TElement; const Text: UnicodeString; out Description: TFontDescription;
  out Selector: TFontSelector): Boolean;
var
  Properties: TCSSPropertyValueSet;
  R: TCanvasStyle;
  Style: TComputedStyle;
  State: TStyleResolverState;
begin
  Description := TFontDescription.Create;
  Selector := nil;
  Properties := ParseFont(Text);
  if Properties = nil then
    Exit(False);
  FindStyle(Element, R);
  Style := TComputedStyle.CreateInheriting(R.Parent, R.Settings.InitialStyle);
  State := TStyleResolverState.Create(@R.Settings, Element, kPseudoIdNone, R.Parent, R.Parent, R.Root);
  State.Style := Style;
  ApplyFont(State, Properties);
  Description := FontDescriptionOf(Style, R.Settings.InitialStyle, State.Unzoomed);
  State.Free;
  { These are properties of the context, and do not come from the page. }
  Description.LetterSpacingLength := TLength.FromPixels(0);
  Description.WordSpacingLength := TLength.FromPixels(0);
  TakeSizes(Description);
  Selector := R.Settings.FontSelector;
  Result := True;
end;

{ nil if it is wrong, or a word such as inherit. }
function ParseFilter(const Text: UnicodeString): TCSSValue;
begin
  Result := ParseValueText(P.kFilter, Text, ParserContext);
  if (Result is TCSSWideKeywordValue) or (Result is TCSSUnparsedDeclarationValue) then
    Result := nil;
end;

function IsCanvasFilter(const Text: UnicodeString): Boolean;
begin
  Result := ParseFilter(Text) <> nil;
end;

{ The filters of a text such as "blur(2px)", in the same way. }
function ResolveCanvasFilter(Element: TElement; const Text: UnicodeString; Font: PFontDescription; Width,
  Height: LongInt): ICompositorFilters;
var
  R: TCanvasStyle;
  Style: TComputedStyle;
  State: TStyleResolverState;
  Size: TFontSize;
  Asker: TLayoutObject;
  Page: TPageLayout;
begin
  Asker := nil;
  { A filter may name an element of the page, for which that has to be laid out. }
  if (Element <> nil) and Element.IsConnected then
  begin
    Page := LaidOut(Element);
    if Page <> nil then
      Asker := LayoutObjectOf(Element);
  end;
  FindStyle(Element, R);
  Style := TComputedStyle.CreateInheriting(R.Parent, R.Settings.InitialStyle);
  State := TStyleResolverState.Create(@R.Settings, Element, kPseudoIdNone, R.Parent, R.Parent, R.Root);
  State.Style := Style;
  { Sizes such as 2em count from the font of the context. }
  Size := Default(TFontSize);
  Size.IsAbsolute := True;
  Size.Value := 10;
  if Font <> nil then
    Size.Value := Font.SpecifiedSize;
  State.SetFontSize(Size);
  State.UpdateFont;
  ApplyProperty(P.kFilter, State, ParseFilter(Text));
  State.FinishFont;
  State.Free;
  Result := BuildFiltersOfCanvas(Style, Asker, TSizeF.Create(Width, Height), R.Images);
end;

end.
