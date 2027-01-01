{ blink.style_adjuster - what is changed in a style after its declarations were
  applied: an element that floats becomes a block, a cell of a grid too, a
  control gets its look, and so on. After Chromium 150's
  third_party/blink/renderer/core/css/resolver/style_adjuster.*,
  core/layout/layout_theme.*, core/layout/layout_theme_default.*,
  core/layout/list/list_marker.* (InlineMarginsForInside) and
  core/style/fill_layer.*. Copyright (C) 1999 Lars Knoll, 1999, 2001 Antti
  Koivisto, 2000 Dirk Mueller, 2004-2008 Apple Inc., 2008 Google Inc., 2013
  The Chromium Authors and others. LGPL 2 or later, see licences/lgpl-2.txt.
  Pascal version copyright (c) 2026 Andrew Christison.

  What is different here:
  - There is no top layer, no forced colours, no touch and no view transitions.
  - What controls do with their own styles is in blink.shadow_part_styles.
  - The backdrop filter of the root is not taken away.
  - A group of scroll markers does not get its containment yet. }
unit blink.style_adjuster;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.dom, blink.computed_style, blink.style_resolver_state;

{ LayoutParent is the nearest element around it that is not display: contents,
  or nil. State.LayoutParentStyle may not be nil. For a pseudo-element
  State.Element is the one that it belongs to }
procedure AdjustComputedStyle(State: TStyleResolverState; LayoutParent: TElement);

{ inline-block becomes block, and so on }
function EquivalentBlockDisplay(Display: TDisplay): TDisplay;
function EquivalentInlineDisplay(Display: TDisplay): TDisplay;
{ does all that is in it become a block, or inline? }
function BlockifiesChildren(Style: TComputedStyle): Boolean;
function InlinifiesChildren(Style: TComputedStyle): Boolean;
{ contenteditable="plaintext-only" keeps its spaces }
procedure AdjustForEditing(Style: TComputedStyle);
{ an svg element that is not in another }
function IsOutermostSVG(Element: TElement): Boolean;

implementation

uses
  blink.vector, blink.length, blink.layout_unit, blink.qualified_name, blink.css_value_keywords,
  blink.css_property_names, blink.css_value, blink.css_primitive_value, blink.css_unit_type,
  blink.computed_style_constants, blink.style_color, blink.form_state,
  blink.shadow_elements;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

{ --- display }

{ What an element becomes when it cannot stand in a line, because it floats, say, or is in a flex container. }
function EquivalentBlockDisplay(Display: TDisplay): TDisplay;
begin
  case Display of
    TDisplay.kInlineTable: Result := TDisplay.kTable;
    TDisplay.kWebkitInlineBox: Result := TDisplay.kWebkitBox;
    TDisplay.kInlineFlex: Result := TDisplay.kFlex;
    TDisplay.kInlineGrid: Result := TDisplay.kGrid;
    TDisplay.kMath: Result := TDisplay.kBlockMath;
    TDisplay.kRuby: Result := TDisplay.kBlockRuby;
    TDisplay.kInlineListItem: Result := TDisplay.kListItem;
    TDisplay.kInlineFlowRootListItem: Result := TDisplay.kFlowRootListItem;
    TDisplay.kContents, TDisplay.kInline, TDisplay.kInlineBlock, TDisplay.kTableRowGroup..TDisplay.kTableCaption,
    TDisplay.kRubyText: Result := TDisplay.kBlock;
    else Result := Display;
  end;
end;

{ The other way round, for what stands in a ruby. }
function EquivalentInlineDisplay(Display: TDisplay): TDisplay;
begin
  case Display of
    TDisplay.kFlowRootListItem: Result := TDisplay.kInlineFlowRootListItem;
    TDisplay.kBlock, TDisplay.kFlowRoot: Result := TDisplay.kInlineBlock;
    TDisplay.kTable: Result := TDisplay.kInlineTable;
    TDisplay.kWebkitBox: Result := TDisplay.kWebkitInlineBox;
    TDisplay.kFlex: Result := TDisplay.kInlineFlex;
    TDisplay.kGrid: Result := TDisplay.kInlineGrid;
    TDisplay.kBlockMath: Result := TDisplay.kMath;
    TDisplay.kBlockRuby: Result := TDisplay.kRuby;
    TDisplay.kListItem: Result := TDisplay.kInlineListItem;
    else Result := Display;
  end;
end;

{ Do all children become blocks? }
function BlockifiesChildren(Style: TComputedStyle): Boolean;
begin
  Result := IsDisplayFlexibleBox(Style.Display) and not (Style.Display in [TDisplay.kWebkitBox,
    TDisplay.kWebkitInlineBox]) or IsDisplayGridBox(Style.Display) or
    (Style.Display in [TDisplay.kMath, TDisplay.kBlockMath]) or
    (Style.Display = TDisplay.kContents) and Style.IsInBlockifyingDisplay;
end;

{ Do all children stand in lines? }
function InlinifiesChildren(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Display in [TDisplay.kRuby, TDisplay.kBlockRuby, TDisplay.kRubyText]) or
    Style.IsInInlinifyingDisplay and (Style.Display in [TDisplay.kContents, TDisplay.kInline,
    TDisplay.kInlineListItem]);
end;

{ An <svg> that lies in HTML, and not within another <svg>. }
function IsOutermostSVG(Element: TElement): Boolean;
var Parent: TElement;
begin
  if (Element = nil) or not Element.IsSVGElement or (Element.TagQName.Impl.SVGTag <> kSVGSvgTag) then Exit(False);
  Parent := Element.ParentElement;
  Result := (Parent = nil) or not Parent.IsSVGElement or (Parent.TagQName.Impl.SVGTag = kSVGForeignObjectTag);
end;

{ a cell of a table in MathML, as a table in MathML has it }
function IsMathMLCell(Element: TElement; Style: TComputedStyle): Boolean;
begin
  Result := (Element <> nil) and Element.IsMathMLElement and (Element.TagQName.Impl.MathMLTag = kMathMLMtdTag) and
    (Style.Display = TDisplay.kTableCell);
end;

{ What "display" becomes because of the element around it. }
procedure AdjustForDisplay(State: TStyleResolverState; Element, LayoutParent: TElement);
var Style, Around: TComputedStyle;
begin
  Style := State.Style;
  Around := State.LayoutParentStyle;
  if BlockifiesChildren(Around) or IsMathMLCell(LayoutParent, Around) then
  begin
    Style.SetIsInBlockifyingDisplay(True);
    if Style.Display <> TDisplay.kContents then
    begin
      Style.SetDisplay(EquivalentBlockDisplay(Style.Display));
      if not Style.HasOutOfFlowPosition then Style.SetIsFlexOrGridItem(True);
    end;
  end;

  if InlinifiesChildren(Around) and not Style.HasOutOfFlowPosition and ((Element = nil) or (LayoutParent = nil) or
    not (LayoutParent.HTMLTag in [kFieldsetTag, kAudioTag, kVideoTag])) then
  begin
    if Style.IsFloating then Style.SetFloating(Kw.kNone);
    Style.SetIsInInlinifyingDisplay(True);
    Style.SetDisplay(EquivalentInlineDisplay(Style.Display));
  end;
  if Style.StyleType = kPseudoIdScrollMarkerGroup then Style.SetDisplay(EquivalentBlockDisplay(Style.Display));

  if (Style.Display = TDisplay.kInline) and (Style.StyleType = kPseudoIdNone) and
    (Style.WritingMode <> Around.WritingMode) then Style.SetDisplay(TDisplay.kInlineBlock);
  if Style.Display in [TDisplay.kTableRowGroup..TDisplay.kTableColumn] then
  begin
    Style.SetWritingMode(Around.WritingMode);
    Style.SetTextOrientation(Around.TextOrientation);
  end;
  { -webkit-line-clamp needs a box that lays out lines }
  if (Style.WebkitBoxOrient = Kw.kVertical) and (Style.WebkitLineClamp <> 0) then
    case Style.Display of
      TDisplay.kWebkitBox: Style.SetDisplay(TDisplay.kFlowRoot);
      TDisplay.kWebkitInlineBox: Style.SetDisplay(TDisplay.kInlineBlock);
    end;
end;

{ --- single elements }

{ A few elements have rules that no style sheet can express. }
procedure AdjustForHTMLElement(Style: TComputedStyle; Element: TElement);

  { display: contents would leave nothing of a picture or a control, so they are not shown at all. }
  procedure HideContents;
  begin
    if Style.Display = TDisplay.kContents then Style.SetDisplay(TDisplay.kNone);
  end;

begin
  case Element.HTMLTag of
    kTableTag:
      case Style.TextAlign of
        Kw.kWebkitLeft, Kw.kWebkitCenter, Kw.kWebkitRight: Style.SetTextAlign(Kw.kStart);
      end;
    kFrameTag, kFramesetTag:
      begin
        Style.SetPosition(Kw.kStatic);
        Style.SetDisplay(TDisplay.kBlock);
        Style.SetFloating(Kw.kNone);
      end;
    kLegendTag:
      if Style.Display <> TDisplay.kContents then Style.SetDisplay(EquivalentBlockDisplay(Style.Display));
    kMarqueeTag:
      begin
        Style.SetOverflowX(Kw.kHidden);
        Style.SetOverflowY(Kw.kHidden);
      end;
    kTextareaTag:
      begin
        if Style.OverflowX = Kw.kVisible then Style.SetOverflowX(Kw.kAuto);
        if Style.OverflowY = Kw.kVisible then Style.SetOverflowY(Kw.kAuto);
        HideContents;
      end;
    kImgTag, kEmbedTag, kObjectTag, kBrTag, kWbrTag, kMeterTag, kProgressTag, kCanvasTag, kAudioTag, kVideoTag,
    kInputTag, kSelectTag, kIframeTag: HideContents;
  end;
end;

{ Properties that have no meaning in SVG go back to what they are at the beginning. }
procedure AdjustForSVGElement(State: TStyleResolverState; Element: TElement);
const
  { a text has no columns }
  kColumnProperties: array[0..8] of TCSSPropertyID = (P.kColumnGap, P.kColumnWidth, P.kColumnHeight,
    P.kColumnRuleStyle, P.kColumnRuleWidth, P.kColumnRuleColor, P.kColumnCount, P.kColumnFill, P.kColumnWrap);
var
  Style: TComputedStyle;
  Tag: TSVGTag;
  IsRoot: Boolean;
  ID: TCSSPropertyID;
begin
  Style := State.Style;
  Tag := Element.TagQName.Impl.SVGTag;
  if Style.Display <> TDisplay.kNone then
  begin
    Style.SetTextDecorationSkipInk(Kw.kAuto);
    Style.SetTextDecorationThickness(TCSSIdentifierValue.Create(Kw.kAuto));
    Style.SetTextEmphasisStyle(TCSSIdentifierValue.Create(Kw.kNone));
    Style.SetTextUnderlineOffset(TLength.Create(TLengthType.kAuto));
    Style.SetTextUnderlinePosition(TCSSIdentifierValue.Create(Kw.kAuto));
  end;
  IsRoot := IsOutermostSVG(Element);
  if not IsRoot then Style.SetPosition(Kw.kStatic);
  if (Style.Display = TDisplay.kContents) and (IsRoot or not (Tag in [kSVGSvgTag, kSVGGTag, kSVGUseTag,
    kSVGTspanTag])) then Style.SetDisplay(TDisplay.kNone);
  if (Tag in [kSVGForeignObjectTag, kSVGTextTag]) and IsDisplayInlineType(Style.Display) then
    Style.SetDisplay(TDisplay.kBlock);
  if Tag = kSVGTextTag then
  begin
    for ID in kColumnProperties do Style.CopyField(ID, State.Settings.InitialStyle);
    Style.CopyField(P.kColumnSpan, State.Settings.InitialStyle);
  end;
  { In CSS dominant-baseline is another thing than in SVG, where it can depend on the parent. }
  case Style.DominantBaseline of
    Kw.kUseScript: Style.SetCssDominantBaseline(Kw.kAlphabetic);
    Kw.kNoChange, Kw.kResetSize: Style.SetCssDominantBaseline(State.LayoutParentStyle.CssDominantBaseline);
  else
    Style.SetCssDominantBaseline(Style.DominantBaseline);
  end;
end;

function IsKeyword(Value: TCSSValue; Word: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = Word);
end;

{ the space around a marker that stands in the first line of its item }
procedure SetMarkerMargins(Marker, Item: TComputedStyle);
const
  { behind a picture }
  kMarkerPadding = 7;
  kClosureMarkerMargin: Single = 0.4;
var
  Name: UnicodeString;
  Start, Finish: TLayoutUnit;

  procedure SetMargin(IsStart: Boolean; const Value: TLength);
  begin
    if Marker.IsHorizontalWritingMode then
      if IsStart = Marker.IsLeftToRight then Marker.SetMarginLeft(Value) else Marker.SetMarginRight(Value)
    else if IsStart = (Marker.IsLeftToRight xor (Marker.WritingMode = Kw.kSidewaysLr)) then
      Marker.SetMarginTop(Value)
    else Marker.SetMarginBottom(Value);
  end;

begin
  Start := TLayoutUnit.Clamp(0);
  Finish := Start;
  if IsKeyword(Marker.Content, Kw.kNormal) then
    if not IsKeyword(Item.ListStyleImage, Kw.kNone) then Finish := TLayoutUnit.Clamp(kMarkerPadding)
    else
    begin
      Name := Item.ListStyleType.CssText;
      if (Name = 'disclosure-open') or (Name = 'disclosure-closed') then
        Finish := TLayoutUnit.Clamp(Single(kClosureMarkerMargin * Marker.FontSpecifiedSize))
      else if (Name = 'disc') or (Name = 'circle') or (Name = 'square') then
      begin
        Start := TLayoutUnit.Clamp(-1);
        Finish := TLayoutUnit.Clamp(Marker.FontSize);
      end;
    end;
  SetMargin(True, TLength.Create(Start.ToFloat, TLengthType.kFixed));
  SetMargin(False, TLength.Create(Finish.ToFloat, TLengthType.kFixed));
end;

{ The bullet or number of a list item. If it stands outside, layout gives it its place, and it must not break into
  lines. }
procedure AdjustForMarker(Marker, Item: TComputedStyle);
begin
  if (Item.Display = TDisplay.kInlineListItem) or (Item.ListStylePosition = Kw.kInside) then
    SetMarkerMargins(Marker, Item)
  else
  begin
    Marker.SetDisplay(TDisplay.kInlineBlock);
    Marker.SetWhiteSpaceCollapse(Kw.kPreserve);
    Marker.SetTextWrapMode(Kw.kNowrap);
  end;
end;

{ --- groups of properties }

{ Nothing can be scrolled with this value. }
function ScrollsNot(Overflow: TCSSValueID): Boolean;
begin
  Result := (Overflow = Kw.kClip) or (Overflow = Kw.kVisible);
end;

{ of two axes, either none scrolls or both }
procedure AdjustOverflow(Style: TComputedStyle);

  { of the axis that does not scroll while the other does }
  function Matching(Overflow: TCSSValueID): TCSSValueID;
  begin
    if Overflow = Kw.kVisible then Result := Kw.kAuto
    else if Overflow = Kw.kClip then Result := Kw.kHidden
    else Result := Overflow;
  end;

begin
  if not (ScrollsNot(Style.OverflowX) and ScrollsNot(Style.OverflowY)) and (Style.Display in [TDisplay.kTable,
    TDisplay.kInlineTable]) then
  begin
    if (Style.OverflowX <> Kw.kHidden) or (Style.OverflowY <> Kw.kHidden) then
    begin
      Style.SetOverflowX(Kw.kVisible);
      Style.SetOverflowY(Kw.kVisible);
    end;
  end
  else if not ScrollsNot(Style.OverflowY) then Style.SetOverflowX(Matching(Style.OverflowX))
  else if not ScrollsNot(Style.OverflowX) then Style.SetOverflowY(Matching(Style.OverflowY));
  if Style.OverflowX = Kw.kOverlay then Style.SetOverflowX(Kw.kAuto);
  if Style.OverflowY = Kw.kOverlay then Style.SetOverflowY(Kw.kAuto);
end;

{ the lines of the elements around it go through it too, but not through a box that is on its own }
procedure AdjustTextDecorations(State: TStyleResolverState; Element: TElement);
var
  Style: TComputedStyle;
  Base, Lines: TAppliedTextDecorations;
  Own: TAppliedTextDecoration;
begin
  Style := State.Style;
  Base := State.LayoutParentStyle.TextDecorations;
  if (Style.Display in [TDisplay.kInlineBlock, TDisplay.kInlineTable, TDisplay.kWebkitInlineBox,
    TDisplay.kInlineFlex, TDisplay.kInlineGrid, TDisplay.kInlineFlowRootListItem, TDisplay.kMath,
    TDisplay.kRubyText]) or
    Style.IsFloating or Style.HasOutOfFlowPosition or IsOutermostSVG(Element) then Base := nil;
  if not IsKeyword(Style.TextDecorationLine, Kw.kNone) then
  begin
    Lines := TAppliedTextDecorations.Create;
    if Base <> nil then Lines.Items := Base.Items;
    Own := Default(TAppliedTextDecoration);
    Own.Line := Style.TextDecorationLine;
    Own.Style := Style.TextDecorationStyle;
    Own.Color := ResolveColor(Style.TextDecorationColor, Style.CurrentColor);
    Own.Thickness := Style.TextDecorationThickness;
    Own.Zoom := Style.EffectiveZoom;
    Own.UnderlineOffset := Style.TextUnderlineOffset;
    Lines.Items.PushBack(Own);
    Base := Lines;
  end;
  Style.SetTextDecorations(Base);
end;

{ As many of each as there are pictures: the rest is cut off, or it begins
  again from the first }
procedure AdjustLayers(Style: TComputedStyle; Images: TCSSPropertyID; const Others: array of TCSSPropertyID);
var
  ID: TCSSPropertyID;
  Count, Given, I: SizeInt;
  Value: TCSSValue;
  Items: TCSSValueList;

  function CountOf(AValue: TCSSValue): SizeInt;
  begin
    if (AValue is TCSSValueList) and (TCSSValueList(AValue).Separator = TCSSValueListSeparator.kComma) then
      Result := TCSSValueList(AValue).Count
    else Result := 1;
  end;

begin
  Count := CountOf(Style.Value(Images));
  for ID in Others do
  begin
    Value := Style.Value(ID);
    Given := CountOf(Value);
    if (Given = Count) or (Value is TCSSIdentifierValue) and (Count = 1) then Continue;
    Items := TCSSValueList.CreateCommaSeparated;
    for I := 0 to Count - 1 do
      if (Value is TCSSValueList) and (TCSSValueList(Value).Separator = TCSSValueListSeparator.kComma) then
        Items.Append(TCSSValueList(Value)[I mod Given])
      else Items.Append(Value);
    Style.SetValue(ID, Items);
  end;
end;

{ Text that is being typed keeps its spaces. }
procedure AdjustForEditing(Style: TComputedStyle);
begin
  if (Style.WebkitUserModify = Kw.kReadWritePlaintextOnly) and ((Style.WhiteSpaceCollapse = Kw.kCollapse) or
    (Style.WhiteSpaceCollapse = Kw.kPreserveBreaks)) then Style.SetWhiteSpaceCollapse(Kw.kPreserve);
end;

{ contain-intrinsic-size as if it had auto }
function WithAuto(Value: TCSSValue): TCSSValue;
begin
  if (Value is TCSSValueList) and (TCSSValueList(Value).Count > 0) and IsKeyword(TCSSValueList(Value)[0], Kw.kAuto)
  then Result := Value
  else Result := TCSSValueList.SpaceSeparatedOf([TCSSIdentifierValue.Create(Kw.kAuto), Value]);
end;

{ --- controls }

{ As what an element is drawn when the style sheet says auto: which control of the system it is. }
function AutoAppearanceFor(Element: TElement): TAppearance;
begin
  case ShadowPartOf(Element) of
    TShadowPart.kSpinButton: Exit(TAppearance.kInnerSpinButton);
    TShadowPart.kSearchCancelButton: Exit(TAppearance.kSearchFieldCancelButton);
    TShadowPart.kSliderThumb: Exit(TAppearance.kSliderThumbHorizontal);
    TShadowPart.kSliderContainer: Exit(TAppearance.kSliderHorizontal);
  end;
  if Element.IsInShadowTree and (Element.ShadowPseudoId.Text = '-webkit-meter-inner-element') then
    Exit(TAppearance.kMeter);
  case Element.HTMLTag of
    kButtonTag: Result := TAppearance.kButton;
    kMeterTag: Result := TAppearance.kMeter;
    kProgressTag: Result := TAppearance.kProgressBar;
    kTextareaTag: Result := TAppearance.kTextArea;
    kSelectTag: if IsMenuList(Element) then Result := TAppearance.kMenulist else Result := TAppearance.kListbox;
    kInputTag:
      case GetInputType(Element) of
        TInputType.kHidden, TInputType.kFile, TInputType.kImage: Result := TAppearance.kNoAppearance;
        TInputType.kSearch: Result := TAppearance.kSearchField;
        TInputType.kRange: Result := TAppearance.kSliderHorizontal;
        TInputType.kColor: Result := TAppearance.kSquareButton;
        TInputType.kCheckbox: Result := TAppearance.kCheckbox;
        TInputType.kRadio: Result := TAppearance.kRadio;
        TInputType.kSubmit, TInputType.kReset, TInputType.kButton: Result := TAppearance.kPushButton;
        else Result := TAppearance.kTextField;
      end;
    else Result := TAppearance.kNoAppearance;
  end;
end;

{ The word of the property appearance may take the look away or choose a similar one. It can never turn an element into
  a control that it is not, so that button on a <div> does nothing. }
function AppearanceFor(Element: TElement; Word: TCSSValueID): TAppearance;
var Wanted: TAppearance;
begin
  Result := AutoAppearanceFor(Element);
  case Word of
    Kw.kNone: Exit(TAppearance.kNoAppearance);
    Kw.kInternalMediaControl: Exit(TAppearance.kMediaControl);
    Kw.kBaseSelect: if SupportsBaseSelect(Element) then Exit(TAppearance.kBaseSelect);
    Kw.kButton: if Result in [TAppearance.kPushButton, TAppearance.kSquareButton] then Exit(TAppearance.kButton);
    Kw.kMenulistButton: if Result = TAppearance.kMenulist then Exit(TAppearance.kMenulistButton);
    Kw.kSliderVertical: if Result = TAppearance.kSliderHorizontal then Exit(TAppearance.kSliderVertical);
    Kw.kTextfield: if Result = TAppearance.kSearchField then Exit(TAppearance.kTextField);
  end;
end;

{ did the page change so much that it cannot look as usual? }
function IsControlStyled(Appearance: TAppearance; Style: TComputedStyle): Boolean;
begin
  case Appearance of
    TAppearance.kPushButton, TAppearance.kSquareButton, TAppearance.kButton, TAppearance.kProgressBar,
    TAppearance.kMeter: Result := Style.HasAuthorBackground or Style.HasAuthorBorder;
    TAppearance.kMenulist, TAppearance.kSearchField, TAppearance.kTextArea, TAppearance.kTextField:
      Result := Style.HasAuthorBackground or Style.HasAuthorBorder or not IsKeyword(Style.BoxShadow, Kw.kNone);
    else Result := False;
  end;
end;

{ Decides at the end of a style whether the element is drawn as a control, and takes away what does not go with that. }
procedure AdjustAppearance(State: TStyleResolverState; Element: TElement);
const
  { what a checkbox does not have }
  kEdgeProperties: array[0..24] of TCSSPropertyID = (P.kPaddingTop, P.kPaddingRight, P.kPaddingBottom,
    P.kPaddingLeft, P.kBorderImageSource, P.kBorderImageSlice, P.kBorderImageWidth, P.kBorderImageOutset,
    P.kBorderImageRepeat, P.kBorderTopStyle, P.kBorderTopWidth, P.kBorderTopColor, P.kBorderRightStyle,
    P.kBorderRightWidth, P.kBorderRightColor, P.kBorderBottomStyle, P.kBorderBottomWidth, P.kBorderBottomColor,
    P.kBorderLeftStyle, P.kBorderLeftWidth, P.kBorderLeftColor, P.kBorderTopLeftRadius, P.kBorderTopRightRadius,
    P.kBorderBottomLeftRadius, P.kBorderBottomRightRadius);
var
  Style: TComputedStyle;
  Appearance: TAppearance;
  ID: TCSSPropertyID;
begin
  Style := State.Style;
  Style.SetEffectiveAppearance(TAppearance.kNoAppearance);
  if (State.PseudoId = kPseudoIdNone) and SupportsBaseSelect(State.Element) then
    Style.SetInBaseAppearance(Style.Appearance = Kw.kBaseSelect);
  if (Element = nil) or (Style.Appearance = Kw.kNone) then Exit;
  Appearance := AppearanceFor(Element, Style.Appearance);
  if IsControlStyled(Appearance, Style) then
    if Appearance = TAppearance.kMenulist then Appearance := TAppearance.kMenulistButton
    else Appearance := TAppearance.kNoAppearance;
  Style.SetEffectiveAppearance(Appearance);

  { A control is a box of its own, even if the page calls it inline or a part of a table. }
  case Style.Display of
    TDisplay.kInline, TDisplay.kInlineTable, TDisplay.kTableRowGroup..TDisplay.kTableCaption:
      Style.SetDisplay(TDisplay.kInlineBlock);
    TDisplay.kListItem, TDisplay.kTable: Style.SetDisplay(TDisplay.kBlock);
  end;
  case Appearance of
    TAppearance.kCheckbox, TAppearance.kRadio:
      for ID in kEdgeProperties do Style.CopyField(ID, State.Settings.InitialStyle);
    { The text in a button that looks as usual is always one line of normal height. }
    TAppearance.kPushButton: Style.CopyField(P.kLineHeight, State.Settings.InitialStyle);
    TAppearance.kMenulist, TAppearance.kMenulistButton:
      begin
        Style.SetOverflowX(Kw.kVisible);
        Style.SetOverflowY(Kw.kVisible);
        Style.CopyField(P.kLineHeight, State.Settings.InitialStyle);
      end;
  end;
end;

{ --- all of it }

{ What the standards ask for after all properties are known, because it concerns several at once. The order of the steps
  is the original's: display first, since much else depends on it. }
procedure AdjustComputedStyle(State: TStyleResolverState; LayoutParent: TElement);
var
  Style, Around: TComputedStyle;
  Element: TElement;
begin
  Style := State.Style;
  Around := State.LayoutParentStyle;
  if State.PseudoId = kPseudoIdNone then Element := State.Element else Element := nil;

  { Some elements of HTML ask for a display of their own, whatever the sheets say. }
  { What floats, is positioned or is the root is a block, whatever it says itself. }
  if Style.Display <> TDisplay.kNone then
  begin
    if (Element <> nil) and Element.IsHTMLElement then AdjustForHTMLElement(Style, Element);
    if (Style.StyleType = kPseudoIdBackdrop) and (Style.Display <> TDisplay.kNone) then
    begin
      if not Style.HasOutOfFlowPosition then Style.SetPosition(Kw.kAbsolute);
      if Style.Display = TDisplay.kContents then Style.SetDisplay(TDisplay.kBlock);
    end;
  end;
  if Style.Display <> TDisplay.kNone then
  begin
    if (Element <> nil) and State.IsRoot or (Style.Display <> TDisplay.kContents) and (Style.HasOutOfFlowPosition or
      Style.IsFloating) then Style.SetDisplay(EquivalentBlockDisplay(Style.Display));
    if (Element = nil) or not Element.IsMathMLElement then
      case Style.Display of
        TDisplay.kBlockMath: Style.SetDisplay(TDisplay.kBlock);
        TDisplay.kMath: Style.SetDisplay(TDisplay.kInline);
      end;
    if Style.StyleType = kPseudoIdMarker then AdjustForMarker(Style, State.ParentStyle);
    if Style.StyleType <> kPseudoIdScrollMarker then AdjustForDisplay(State, Element, LayoutParent);
  end;
  { A first letter is only ever a piece of text or a float. }
  if Style.StyleType = kPseudoIdFirstLetter then
    if Style.IsFloating then Style.SetDisplay(TDisplay.kBlock) else Style.SetDisplay(TDisplay.kInline);

  { Who gets a layer of their own, within which the z-index of the children counts? That needs a position, or a parent
    that is a flexible box or a grid. }
  Style.SetForcesStackingContext(False);
  if (Style.Position <> Kw.kStatic) or IsDisplayFlexibleBox(Around.Display) or IsDisplayGridBox(Around.Display) then
  begin
    Style.SetAllowsZIndex(True);
    if not Style.HasAutoZIndex then Style.SetForcesStackingContext(True);
  end;
  if (Element <> nil) and (State.IsRoot or Element.IsSVGElement and
    (Element.TagQName.Impl.SVGTag = kSVGForeignObjectTag) or (Element.HTMLTag = kVideoTag) and
    (Style.Position = Kw.kStatic) and Element.HasAttribute(TQualifiedName(kControlsAttr))) or
    (Style.StyleType in [kPseudoIdBackdrop, kPseudoIdViewTransition]) then Style.SetForcesStackingContext(True);

  if (Style.OverflowX <> Kw.kVisible) or (Style.OverflowY <> Kw.kVisible) then AdjustOverflow(Style);
  AdjustLayers(Style, P.kBackgroundImage, [P.kBackgroundAttachment, P.kBackgroundBlendMode, P.kBackgroundClip,
    P.kBackgroundOrigin, P.kBackgroundPositionX, P.kBackgroundPositionY, P.kBackgroundRepeat, P.kBackgroundSize]);
  AdjustLayers(Style, P.kMaskImage, [P.kMaskClip, P.kMaskComposite, P.kMaskMode, P.kMaskOrigin,
    P.kWebkitMaskPositionX, P.kWebkitMaskPositionY, P.kMaskRepeat, P.kMaskSize]);
  AdjustForEditing(Style);

  if Element <> nil then
    if Element.IsSVGElement then AdjustForSVGElement(State, Element)
    else if Element.IsMathMLElement and (Style.Display = TDisplay.kContents) then Style.SetDisplay(TDisplay.kNone);
  AdjustTextDecorations(State, Element);

  { legacy right is inherited where only legacy is written }
  if (State.ParentStyle <> nil) and IsKeyword(Style.JustifyItems, Kw.kLegacy) and
    (State.ParentStyle.JustifyItems is TCSSValuePair) and
    IsKeyword(TCSSValuePair(State.ParentStyle.JustifyItems).First, Kw.kLegacy) then
    Style.SetJustifyItems(State.ParentStyle.JustifyItems);
  { What is not laid out while it is far away remembers its last size. }
  if Style.ContentVisibility = Kw.kAuto then
  begin
    Style.SetContainIntrinsicWidth(WithAuto(Style.ContainIntrinsicWidth));
    Style.SetContainIntrinsicHeight(WithAuto(Style.ContainIntrinsicHeight));
  end;
  AdjustAppearance(State, Element);
end;

end.
