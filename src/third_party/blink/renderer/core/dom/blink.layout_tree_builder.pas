{ blink.layout_tree_builder - makes the boxes and texts of a page from its elements and their styles. After
  core/dom/layout_tree_builder.*, layout_tree_builder_traversal.*, the AttachLayoutTree functions of element.cc,
  text.cc, pseudo_element.cc and first_letter_pseudo_element.cc, core/layout/list/list_marker.*,
  core/style/content_data.* and parts of core/css/resolver/style_resolver.cc and html/html_html_element.cc of Blink,
  Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2001 Peter Kelly, 2001 Dirk Mueller,
  2003-2011 Apple Inc., 2007 David Smith, 2007 Eric Seidel, 2008, 2009 Torch Mobile Inc., 2013, 2014 Google Inc.
  and others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - The whole tree is made at once, from the first element to the last. After a change, though, boxes are taken over
    from the tree before with all that is in them, if none of that has changed. They still have their layout, and so
    blink.block_node need not do that again either.
  - Pseudo-elements are no elements: they get their style when their box is made.
  - Quotation marks are the usual ones of English unless the style names others.
  - The top layer, ::backdrop and scroll markers are not there. }
unit blink.layout_tree_builder;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.computed_style_constants, blink.css_value_keywords, blink.css_value, blink.dom, blink.computed_style,
  blink.layout_object, blink.style_engine, blink.style_resolver, blink.counters_attachment_context;

type
  TLayoutTreeBuilder = class
  private type
    { where the next box goes }
    TContext = record
      Parent: TLayoutObject;
      { to know whether spaces after it count }
      PreviousInFlow: TLayoutObject;
      { goes before it. nil for the end }
      Next: TLayoutObject;
    end;
    { in how far the first letter may still come }
    TPunctuation = (kNotSeen, kSeen, kDisallow);
  private
    FEngine: TStyleEngine;
    FResolver: TStyleResolver;
    FView: TLayoutView;
    FCounters: TCountersAttachmentContext;
    FQuoteDepth: LongInt;
    FRootStyle: TComputedStyle;
    { what the boxes so far are going to take, and see IsCut }
    FBytes: Int64;
    FIsCut: Boolean;
    { Boxes of the tree before may be used; and how many elements there are around the one that is being attached whose
      first line or first letter looks different. Those change what is in them, so nothing in there is kept. }
    FMayKeep: Boolean;
    FNoKeeping: LongInt;
    { nothing so far in the element that is being attached depends on what is outside of it }
    FCanBeKept: Boolean;
    { a box needs to know what is in others that were kept, so all has to be made after all }
    FNeedsAll: Boolean;
    { those whose content is being put in just now, from outside to inside. They get copies, which style sheets see as
      if there were nothing around them }
    FUses: TArray<TElement>;
    { each use that is within a copy, and the one that it is a copy of }
    FCopiedUses: array of record
      Copied, Original: TElement;
    end;
    { other files that are asked for: of SVG }
    FFiles: array of record
      Url: TGURL;
      Engine: TStyleEngine;
      Builder: TLayoutTreeBuilder;
      { nil if there is none }
      View: TLayoutView;
    end;
    { where the styles of what is put in just now come from }
    FResolverOfUse: TStyleResolver;
    { nil for the page itself }
    FEngineOfUse: TStyleEngine;
    FUseNow: TElement;
    function ViewOfFile(const Url: TGURL): TLayoutView;
    function CopyForUse(Element: TElement): TElement;
    function Surroundings(Parent: TComputedStyle; Element: TElement): TStyleSurroundings;
    function CreateBox(Element: TElement; PseudoId: TPseudoId; Style: TComputedStyle; Item: TLayoutObject):
      TLayoutObject;
    procedure SetNaturalSize(Box: TLayoutReplaced; Element: TElement);
    function InsertBox(Element: TElement; PseudoId: TPseudoId; Style: TComputedStyle; const Context: TContext;
      Item: TLayoutObject = nil): TLayoutObject;
    { those that a style names, whether they are painted or not }
    procedure LoadImages(Value: TCSSValue);
    procedure LoadImagesOf(Style: TComputedStyle);
    function KeepBox(Element: TElement; Style: TComputedStyle; var Context: TContext): Boolean;
    procedure AttachElement(Element: TElement; var Context: TContext);
    procedure ForgetOldBoxes(Root: TNode);
    { those that <use> has asked for }
    procedure ForgetFiles;
    function BuildTree: Boolean;
    procedure AttachSVGChildren(Element: TElement; Style: TComputedStyle; Parent: TLayoutObject);
    function StyleOfSVG(Element: TElement; ParentStyle: TComputedStyle): TComputedStyle;
    procedure AttachTextOfSVG(Element: TElement; Style: TComputedStyle; var Context: TContext);
    procedure AttachInlineOfSVG(Element: TElement; ParentStyle: TComputedStyle; var Context: TContext);
    procedure AttachSVG(Element: TElement; ParentStyle: TComputedStyle; Parent: TLayoutObject);
    function CreateSVG(Element: TElement; Parent: TLayoutObject): TLayoutObject;
    procedure AttachUse(Use: TElement; Style: TComputedStyle; Box: TLayoutObject);
    procedure AttachText(Text: TText; var Context: TContext);
    procedure AttachPseudo(Element: TElement; PseudoId: TPseudoId; Parent: TComputedStyle; Item: TLayoutObject;
      var Context: TContext);
    procedure AttachContent(Box: TLayoutObject);
    procedure AttachMarkerContent(Box: TLayoutObject);
    procedure AttachFirstLetter(Element: TElement);
    function FirstLetterLength(const Text: UnicodeString; PreserveBreaks: Boolean; var Punctuation: TPunctuation):
      SizeInt;
    function FirstLetterText(Box: TLayoutObject): TLayoutText;
    function QuoteText(Style: TComputedStyle; Word: TCSSValueID): UnicodeString;
    function InheritingStyle(Element: TElement; PseudoId: TPseudoId; Parent: TComputedStyle): TComputedStyle;
    function ViewportElement: TElement;
    procedure PropagateStyles;
    function IsTooMuch(Bytes: Int64): Boolean;
    procedure AttachEnd(const Context: TContext; Style: TComputedStyle);
  public
    { do scripts run in this page? }
    Scripting: Boolean;
    { shall there be boxes also of what content-visibility: hidden hides? A script that asks for the place of
      something in there gets one }
    IncludingHiddenContent: Boolean;
    { How much memory the boxes and their layout may take, in bytes, as far as one can tell from their number. What
      would go beyond that gets no box, and a line at the end of the page says so. 0 if it does not matter }
    MostBytes: Int64;
    { the styles are there already }
    constructor Create(Engine: TStyleEngine);
    destructor Destroy; override;
    { It asks this builder for the styles of first lines, so that must stay until the page is laid out.
      Before is nil, or the tree that the page had until now. Then that is the one that comes back, with those boxes
      still in it in which nothing has changed. The elements know what has: see kNeedsBoxFlag }
    function Build(Document: TDocument; Before: TLayoutView = nil): TLayoutView;
    { some of the page is left out, as it would take more than MostBytes }
    property IsCut: Boolean read FIsCut;
  end;

var
  { where scripts run: how large the pictures of a film are. False as long as that is not known }
  SizeOfFilm: function(Element: TElement; out Width, Height: LongInt): Boolean;

implementation

uses
  SysUtils, gfx.geometry, base.strings.string_view, blink.text_encoding, icu.uchar, blink.atomic_string,
  blink.qualified_name,
  blink.string_functions,
  blink.css_property_names, blink.css_values, blink.css_image_values, blink.layout_style, blink.counter_style,
  blink.character_break_iterator, blink.html_parser_idioms, blink.image_resource, blink.form_state,
  blink.shadow_elements, blink.embedded_content, blink.embedded_page, blink.svg_length, blink.svg_layout,
  blink.svg_layout_data, blink.svg_image, blink.block_node, blink.media_values;

type
  Kw = TCSSValueID;

const
  { What the layout takes at its highest point for an element with a box, for a text, and for each character of it. From
    measurements with pages of 40000 elements: blocks, inlines, tables, flexible boxes and long texts }
  kBytesOfElement = 10 * 1024;
  kBytesOfText = 3 * 1024;
  kBytesOfCharacter = 56;
  kTextOfEnd = 'The rest of this page is not shown, as this computer does not have enough memory for it.';

function StyleOf(Element: TElement): TComputedStyle; inline;
begin
  Result := TComputedStyle(Element.Style);
end;

{ --- the property content --- }

{ "normal" means: the children, or for ::before and ::after nothing at all. }
function ContentIsNormal(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Content = nil) or IsWordValue(Style.Content, Kw.kNormal);
end;

function ContentIsNone(Style: TComputedStyle): Boolean;
begin
  Result := IsWordValue(Style.Content, Kw.kNone);
end;

{ without the text that replaces it for those who cannot see it. nil if there is nothing }
function ContentItems(Style: TComputedStyle): TCSSValueList;
var Value: TCSSValue;
begin
  Value := Style.Content;
  if not (Value is TCSSValueList) then Exit(nil);
  if (TCSSValueList(Value).Separator = TCSSValueListSeparator.kSlash) and (TCSSValueList(Value).Count > 0) then
    Value := TCSSValueList(Value)[0];
  if Value is TCSSValueList then Result := TCSSValueList(Value) else Result := nil;
end;

{ Whatever is no text, no counter and no quotation mark: url(), a gradient, image-set() and so on. }
function IsImageValue(Value: TCSSValue): Boolean;
begin
  Result := not (Value is TCSSStringValue) and not (Value is TCSSCounterContentValue) and
    not (Value is TCSSIdentifierValue);
end;

{ content: url(...) takes the place of what is in an element }
function ReplacesElement(Style: TComputedStyle): Boolean;
var Items: TCSSValueList;
begin
  Items := ContentItems(Style);
  Result := (Items <> nil) and (Items.Count = 1) and IsImageValue(Items[0]);
end;

{ --- containment, as asked for by a style alone --- }

{ contain: ... keeps things within an element. Then what the body says about its overflow does not go out to the window.
  }
function AppliesAnyContainment(Style: TComputedStyle): Boolean;
var IsTablePart: Boolean;
begin
  if Style.ContainsStyle then Exit(True);
  if Style.Display in [TDisplay.kNone, TDisplay.kContents, TDisplay.kInline] then Exit(False);
  IsTablePart := IsDisplayTableType(Style.Display) and (Style.Display <> TDisplay.kTableCaption);
  if (Style.ContainsInlineSize or Style.ContainsBlockSize) and not IsTablePart then Exit(True);
  Result := (Style.ContainsLayout or Style.ContainsPaint) and
    (not IsTablePart or Style.IsDisplayTable or (Style.Display = TDisplay.kTableCell));
end;

{ TLayoutTreeBuilder }

constructor TLayoutTreeBuilder.Create(Engine: TStyleEngine);
begin
  FEngine := Engine;
  FResolver := Engine.NewResolver;
  FCounters := TCountersAttachmentContext.Create;
end;

procedure TLayoutTreeBuilder.ForgetFiles;
var
  I: SizeInt;
begin
  for I := 0 to High(FFiles) do FFiles[I].Builder.Free;
  FFiles := nil;
end;

destructor TLayoutTreeBuilder.Destroy;
begin
  ForgetFiles;
  FCounters.Free;
  FResolver.Free;
  inherited;
end;

{ An element with display: contents has no box, so for the layout the next one outside takes its place, though the style
  is still inherited from it. }
function TLayoutTreeBuilder.Surroundings(Parent: TComputedStyle; Element: TElement): TStyleSurroundings;
begin
  while (Element <> nil) and (StyleOf(Element).Display = TDisplay.kContents) do
    Element := FlatParentElement(Element);
  Result.ParentStyle := Parent;
  Result.LayoutParent := Element;
  Result.LayoutParentStyle := nil;
  if Element <> nil then Result.LayoutParentStyle := StyleOf(Element);
  Result.RootStyle := FRootStyle;
end;

{ For ::first-line: an element in the first line is asked for its style again, with another parent. }
function TLayoutTreeBuilder.InheritingStyle(Element: TElement; PseudoId: TPseudoId; Parent: TComputedStyle):
  TComputedStyle;
begin
  if PseudoId = kPseudoIdNone then
    Result := FResolver.StyleForElement(Element, Surroundings(Parent, FlatParentElement(Element)))
  else Result := FResolver.StyleForPseudoElement(Element, PseudoId, Surroundings(Parent, Element));
end;

{ --- boxes }

{ How large a picture, a film, a canvas or an svg is by itself, and in which proportion. CSS can overrule each of them.
  }
procedure TLayoutTreeBuilder.SetNaturalSize(Box: TLayoutReplaced; Element: TElement);
const
  kDefaultWidth = 300;
  kDefaultHeight = 150;
var
  Image: TImageResource;
  Sizing: TNaturalSizing;
  Scale: Double;
  Density: Single;
  Width, Height: LongInt;

  function CanvasSide(const Name: TQualifiedName; Default_: LongWord): LongWord;
  begin
    if not ParseHTMLNonNegativeInteger(Element.GetAttribute(Name).Text, Result) then Result := Default_;
  end;

begin
  Scale := 1;
  if Box is TLayoutSVGRoot then Sizing := NaturalSizingOfSVG(Element, StyleOf(Element),
    TComputedStyle(FView.Document.DocumentElement.Style), TSizeF.Create(FView.WindowWidth, FView.WindowHeight))
  else if Box is TLayoutImage then
  begin
    if TLayoutImage(Box).Source <> nil then
    begin
      Image := FEngine.Images.ImageOf(TLayoutImage(Box).Source, Scale);
      if Image = nil then Exit;
    end
    else if ShadowPartOf(Element) = TShadowPart.kAltTextImage then
      Image := FEngine.Images.BrokenImage
    else
    begin
      if (Element.HTMLTag = kVideoTag) and Assigned(SizeOfFilm) and SizeOfFilm(Element, Width, Height) then
      begin
        Box.HasNaturalWidth := True;
        Box.HasNaturalHeight := True;
        Box.NaturalWidth := Width;
        Box.NaturalHeight := Height;
        Box.NaturalRatioWidth := Width;
        Box.NaturalRatioHeight := Height;
        Exit;
      end;
      if (Box is TLayoutMedia) and ((Element.HTMLTag = kAudioTag) or (EmbeddedUrl(Element) = '')) then Exit;
      Image := FEngine.ImageOf(Element, Density);
      { A picture from srcset may have twice as many pixels as it is meant to take up. }
      Scale := Density;
      { a video is not as large as a picture that cannot be shown }
      if Image.IsBroken and (Element.HTMLTag = kVideoTag) then Exit;
    end;
    TLayoutImage(Box).Image := Image;
    Sizing := Image.Sizing;
    { A picture that failed takes no room. }
    if Image.IsBroken then Sizing := TNaturalSizing.Create(0, 0);
  end
  else if Element.HTMLTag = kCanvasTag then
    Sizing := TNaturalSizing.Create(CanvasSide(TQualifiedName(kWidthAttr), kDefaultWidth),
      CanvasSide(TQualifiedName(kHeightAttr), kDefaultHeight))
  else Exit;
  Box.HasNaturalWidth := Sizing.HasWidth;
  Box.HasNaturalHeight := Sizing.HasHeight;
  Box.NaturalWidth := Sizing.Width / Scale;
  Box.NaturalHeight := Sizing.Height / Scale;
  Box.NaturalRatioWidth := Sizing.RatioWidth;
  Box.NaturalRatioHeight := Sizing.RatioHeight;
end;

{ Controls are laid out as Chromium does it, and display only decides whether they stand in a line. }
function ClassOfControl(Element: TElement; Style: TComputedStyle): TLayoutObjectClass;
var IsPlainInline: Boolean;
begin
  Result := nil;
  IsPlainInline := Style.Display in [TDisplay.kInline, TDisplay.kInlineListItem, TDisplay.kRuby, TDisplay.kRubyText];
  case ShadowPartOf(Element) of
    TShadowPart.kInnerEditor: Exit(TLayoutTextControlInnerEditor);
    TShadowPart.kSliderContainer: Exit(TLayoutFlexibleBox);
    TShadowPart.kSliderThumb, TShadowPart.kSliderTrack: Exit(TLayoutBlockFlow);
    TShadowPart.kAltTextImage: Exit(TLayoutImage);
  end;
  case Element.HTMLTag of
    kButtonTag:
      if not (Style.Display in [TDisplay.kGrid, TDisplay.kInlineGrid, TDisplay.kFlex, TDisplay.kInlineFlex]) then
        Result := TLayoutBlockFlow;
    kFieldsetTag: Result := TLayoutFieldset;
    kSelectTag:
      { what the page itself gives the looks is laid out as display says }
      if Style.EffectiveAppearance = TAppearance.kBaseSelect then Exit
      else if IsMenuList(Element) then Result := TLayoutFlexibleBox else Result := TLayoutBlockFlow;
    kTextareaTag: Result := TLayoutTextControlMultiLine;
    kProgressTag: if Style.EffectiveAppearance <> TAppearance.kNoAppearance then Result := TLayoutBlockFlow;
    kInputTag:
      case GetInputType(Element) of
        TInputType.kText, TInputType.kSearch, TInputType.kTel, TInputType.kUrl, TInputType.kEmail,
          TInputType.kPassword, TInputType.kNumber: Result := TLayoutTextControlSingleLine;
        TInputType.kSubmit, TInputType.kReset, TInputType.kButton, TInputType.kFile: Result := TLayoutBlockFlow;
        TInputType.kRange: Result := TLayoutFlexibleBox;
        TInputType.kImage: if Element.ShadowRoot = nil then Result := TLayoutImage;
        TInputType.kCheckbox, TInputType.kRadio:
          if Style.Display = TDisplay.kInlineListItem then Result := TLayoutBlockFlow;
      else if IsPlainInline then Result := TLayoutBlockFlow;
      end;
    { with a description, since it cannot be shown }
    kImgTag: if Element.ShadowRoot <> nil then Result := TLayoutBlockFlow else Result := TLayoutImage;
  end;
end;

{ in a list that the page itself gives the looks }
function IsOptionWithCheckMark(Element: TElement): Boolean;
var Select: TNode;
begin
  if Element.HTMLTag <> kOptionTag then Exit(False);
  Select := Element.ParentNode;
  while (Select <> nil) and not (Select.IsElementNode and (TElement(Select).HTMLTag = kSelectTag)) do
    Select := Select.ParentNode;
  Result := (Select <> nil) and (StyleOf(TElement(Select)).EffectiveAppearance = TAppearance.kBaseSelect);
end;

{  }
function TLayoutTreeBuilder.CreateBox(Element: TElement; PseudoId: TPseudoId; Style: TComputedStyle;
  Item: TLayoutObject): TLayoutObject;
var
  Kind: TLayoutObjectClass;
  Replaced: Boolean;
begin
  { First what the element is by itself, and only then what display asks for. }
  Kind := nil;
  Replaced := False;
  if PseudoId = kPseudoIdNone then
  begin
    if ReplacesElement(Style) then
    begin
      Kind := TLayoutImage;
      Replaced := True;
    end
    else
    if Element.IsSVGElement then
    begin
      if Element.TagQName.Impl.SVGTag = kSVGSvgTag then Kind := TLayoutSVGRoot;
    end
    else
      case Element.HTMLTag of
        kBrTag: Kind := TLayoutBR;
        kWbrTag: Kind := TLayoutWordBreak;
        kIframeTag: Kind := TLayoutReplaced;
        kAudioTag, kVideoTag: Kind := TLayoutMedia;
        kObjectTag, kEmbedTag:
          case KindOfEmbedded(Element, not FEngine.ImageOf(Element).IsMissing) of
            TEmbeddedKind.kFrame: Kind := TLayoutReplaced;
            TEmbeddedKind.kImage:
              if (Element.HTMLTag = kEmbedTag) or (EmbeddedUrl(Element) = '') or
                not FEngine.ImageOf(Element).IsBroken then Kind := TLayoutImage;
          end;
        { without scripts what is inside a canvas is shown }
        kCanvasTag: if Scripting then Kind := TLayoutReplaced;
      else Kind := ClassOfControl(Element, Style);
      end;
  end
  else if PseudoId = kPseudoIdMarker then
    if (StyleOf(Element).Display = TDisplay.kInlineListItem) or (Item <> nil) and
      (Item.Style.ListStylePosition = Kw.kInside) then Kind := TLayoutInline
    else Kind := TLayoutBlockFlow;
  if (PseudoId = kPseudoIdFirstLetter) and not Style.IsWord(TCSSPropertyID.kInitialLetter, Kw.kNormal) then
    Kind := TLayoutBlockFlow;
  if Kind = nil then
    case Style.Display of
      TDisplay.kInline, TDisplay.kInlineListItem, TDisplay.kRuby, TDisplay.kRubyText: Kind := TLayoutInline;
      TDisplay.kTable, TDisplay.kInlineTable: Kind := TLayoutTable;
      TDisplay.kTableRowGroup, TDisplay.kTableHeaderGroup, TDisplay.kTableFooterGroup: Kind := TLayoutTableSection;
      TDisplay.kTableRow: Kind := TLayoutTableRow;
      TDisplay.kTableColumnGroup, TDisplay.kTableColumn: Kind := TLayoutTableColumn;
      TDisplay.kTableCell: Kind := TLayoutTableCell;
      TDisplay.kTableCaption: Kind := TLayoutTableCaption;
      TDisplay.kWebkitBox, TDisplay.kWebkitInlineBox, TDisplay.kFlex, TDisplay.kInlineFlex:
        Kind := TLayoutFlexibleBox;
      TDisplay.kGrid, TDisplay.kInlineGrid: Kind := TLayoutGrid;
    else Kind := TLayoutBlockFlow;
    end;
  Result := Kind.Create(FView, Element, PseudoId);
  if Result is TLayoutSVGRoot then Result.SVG := TSVGLayoutData.Create(TSVGKind.kRoot);
  if Replaced then TLayoutImage(Result).Source := ContentItems(Style)[0];
  if Result is TLayoutReplaced then
  begin
    SetNaturalSize(TLayoutReplaced(Result), Element);
    if (Kind = TLayoutReplaced) and (Element.HTMLTag in [kIframeTag, kObjectTag, kEmbedTag]) then
      TLayoutReplaced(Result).Page := TEmbeddedPage.Create(Element, FEngine);
  end;
  { a fieldset or button is none, whatever display says }
  if IsDisplayListItem(Style.Display) and (Kind.InheritsFrom(TLayoutBlockFlow) or Kind.InheritsFrom(TLayoutInline)) and
    ((PseudoId <> kPseudoIdNone) or (ClassOfControl(Element, Style) = nil)) then
    Result.ListItem := TListItemData.Create;
  if PseudoId = kPseudoIdMarker then
  begin
    Result.Marker := TMarkerData.Create;
    Result.Marker.ListItem := Item;
  end;
end;

{ Pictures and frames have no children of their own; a film has, for its buttons. }
function TLayoutTreeBuilder.InsertBox(Element: TElement; PseudoId: TPseudoId; Style: TComputedStyle;
  const Context: TContext; Item: TLayoutObject): TLayoutObject;
begin
  if Context.Parent.IsReplaced and not (Context.Parent is TLayoutMedia)
    or (Style.Display in [TDisplay.kNone, TDisplay.kContents]) then Exit(nil);
  Result := CreateBox(Element, PseudoId, Style, Item);
  if not Context.Parent.IsChildAllowed(Result, Style) then Exit(nil);
  if PseudoId = kPseudoIdNone then Element.LayoutObject := Result;
  Result.SetStyle(Style);
  Context.Parent.AddChild(Result, Context.Next);
  if Result.ListItem <> nil then Result.ListItem.Value := FCounters.NextOrdinal(Result);
end;

{ do spaces that come after it depend on it? }
function AffectsWhitespaceSiblings(Box: TLayoutObject): Boolean;
begin
  Result := not Box.IsFloatingOrOutOfFlow and not Box.IsOutsideListMarker;
end;

{ elements that show nothing, whatever their style says }
function IsNeverRendered(Element: TElement; Scripting: Boolean): Boolean;
begin
  Result := Element.IsSVGElement and (Element.TagQName.Impl.SVGTag <> kSVGSvgTag) or
    (Element.HTMLTag in [kNoembedTag, kNoframesTag]) or (Element.HTMLTag = kNoscriptTag) and Scripting or
    (Element.HTMLTag = kInputTag) and
    (ToAsciiLowerString(UnicodeString(Element.GetAttribute(TQualifiedName(kTypeAttr)))) = 'hidden') or
    (Element.HTMLTag = kEmbedTag) and (KindOfEmbedded(Element, True) = TEmbeddedKind.kNothing);
end;

{ Asks for them early, so that they are there when the page is painted. }
procedure TLayoutTreeBuilder.LoadImages(Value: TCSSValue);
var
  I: LongInt;
  Scale: Double;
begin
  if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      LoadImages(TCSSValueList(Value)[I])
  else if Value is TCSSCursorImageValue then
    LoadImages(TCSSCursorImageValue(Value).Image)
  else if (Value is TCSSImageValue) or (Value is TCSSImageSetValue) then
    FEngine.Images.ImageOf(Value, Scale);
end;

procedure TLayoutTreeBuilder.LoadImagesOf(Style: TComputedStyle);
begin
  LoadImages(Style.BackgroundImage);
  LoadImages(Style.BorderImageSource);
  LoadImages(Style.MaskImage);
  LoadImages(Style.WebkitMaskBoxImageSource);
  LoadImages(Style.Cursor);
end;

{ Is there no room for one more that takes so much? Nothing comes after the first one that did not fit, or the page
  would have a hole in the middle. }
function TLayoutTreeBuilder.IsTooMuch(Bytes: Int64): Boolean;
begin
  if (MostBytes > 0) and (FBytes + Bytes > MostBytes) then FIsCut := True;
  Result := FIsCut;
  if not Result then Inc(FBytes, Bytes);
end;

{ The line that says that this is not all. It is no element, so scripts do not see it. }
procedure TLayoutTreeBuilder.AttachEnd(const Context: TContext; Style: TComputedStyle);
var
  Box: TLayoutObject;
  Text: TLayoutTextFragment;
begin
  Box := TLayoutBlockFlow.Create(FView, nil);
  Box.SetStyle(FView.AnonymousStyle(Style, TDisplay.kBlock));
  if not Context.Parent.IsChildAllowed(Box, Box.Style) then Exit;
  Context.Parent.AddChild(Box, Context.Next);
  Text := TLayoutTextFragment.Create(FView, nil);
  Text.SetFragment(kTextOfEnd, 0, Length(kTextOfEnd));
  Text.SetStyle(Box.Style);
  Box.AddChild(Text);
end;

{ The heart of it: makes the box of the element, and goes on with all that is in it. Context says where the box goes,
  and is told what came last. }
{ Takes the box that the element had in the tree before, with all that is in it. False if that is not possible. }
function TLayoutTreeBuilder.KeepBox(Element: TElement; Style: TComputedStyle; var Context: TContext): Boolean;
var
  Box: TLayoutObject;
begin
  Result := False;
  if not FMayKeep or (FNoKeeping > 0) or (Element.LayoutObject = nil) or Element.GetFlag(kNeedsBoxFlag) or
    Element.GetFlag(kNeedsBoxWithinFlag) then Exit;
  Box := LayoutObjectOf(Element);
  { An inline is laid out by the block around it, and the parts of a table by the table. }
  if not Box.CanBeKept or (Box.Style <> Style) or not Box.IsBox or Box.IsTableSection or Box.IsTableRow or
    Box.IsTableColumn or not Context.Parent.IsChildAllowed(Box, Style) then Exit;
  { an item of a list that has another number now has another marker }
  if (Box.ListItem <> nil) and (FCounters.OrdinalOf(Box) <> Box.ListItem.Value) then Exit;
  if IsTooMuch(Box.CountedBytes) then Exit;
  Result := True;
  Box.KeepForNextTree;
  Context.Parent.AddChild(Box, Context.Next);
  if Box.ListItem <> nil then FCounters.NextOrdinal(Box);
  if AffectsWhitespaceSiblings(Box) then Context.PreviousInFlow := Box;
end;

procedure TLayoutTreeBuilder.AttachElement(Element: TElement; var Context: TContext);
var
  Style: TComputedStyle;
  Box: TLayoutObject;
  Inner: TContext;
  Child: TNode;
  Depth: LongInt;
  Bytes: Int64;
  CouldBeKept, ChangesOthers: Boolean;
begin
  Style := StyleOf(Element);
  if KeepBox(Element, Style, Context) then Exit;
  Element.LayoutObject := nil;
  Element.SetFlag(kNeedsBoxFlag, False);
  Element.SetFlag(kNeedsBoxWithinFlag, False);
  if (Style = nil) or (Style.Display = TDisplay.kNone) or IsNeverRendered(Element, Scripting) then Exit;
  if IsTooMuch(kBytesOfElement) then Exit;
  LoadImagesOf(Style);
  Inner := Context;
  Bytes := FBytes - kBytesOfElement;
  CouldBeKept := FCanBeKept;
  FCanBeKept := not TCountersAttachmentContext.ChangesCounters(Style);
  Box := InsertBox(Element, kPseudoIdNone, Style, Context);
  if Box <> nil then
  begin
    Inner.Parent := Box;
    Inner.PreviousInFlow := nil;
    Inner.Next := nil;
  end
  { Without a box nothing inside is shown either, except with display: contents, whose children go right into the box
    outside. }
  else if Style.Display <> TDisplay.kContents then
  begin
    FCanBeKept := CouldBeKept;
    Exit;
  end;
  { With contain: style, quotation marks opened in here do not count outside. }
  Depth := FQuoteDepth;
  if Box <> nil then
  begin
    if Box.IsText or Box.IsReplaced and not (Box is TLayoutMedia) then
    begin
      if Box is TLayoutSVGRoot then AttachSVGChildren(Element, Style, Box);
      if AffectsWhitespaceSiblings(Box) then Context.PreviousInFlow := Box;
      Box.CanBeKept := FCanBeKept;
      Box.CountedBytes := FBytes - Bytes;
      FCanBeKept := FCanBeKept and CouldBeKept;
      Exit;
    end;
    FCounters.EnterObject(Box);
    { It counts for a list that is further out than its parent. So whoever is between must not be kept without that. }
    if (Box.ListItem <> nil) and (EnclosingList(Box) <> ParentOf(Box)) then CouldBeKept := False;
  end;
  ChangesOthers := Style.PseudoElementStyles * [kPseudoIdFirstLetter, kPseudoIdFirstLine] <> [];
  if ChangesOthers then Inc(FNoKeeping);
  { The order is that of the page: the marker of a list, ::before, the children, ::after. }
  if (Box = nil) or IncludingHiddenContent or (Style.ContentVisibility <> Kw.kHidden) then
  begin
    if (Box <> nil) and (Box.ListItem <> nil) then
      AttachPseudo(Element, kPseudoIdMarker, Style, Box, Inner);
    if (kPseudoIdCheckMark in Style.PseudoElementStyles) and IsOptionWithCheckMark(Element) then
      AttachPseudo(Element, kPseudoIdCheckMark, Style, nil, Inner);
    if kPseudoIdBefore in Style.PseudoElementStyles then AttachPseudo(Element, kPseudoIdBefore, Style, nil, Inner);
    Child := FlatFirstChild(Element);
    while Child <> nil do
    begin
      if Child.IsElementNode then AttachElement(TElement(Child), Inner)
      else if Child.IsTextNode then AttachText(TText(Child), Inner);
      Child := FlatNextSibling(Child);
    end;
    if FIsCut and (Element = FView.Document.Body) then AttachEnd(Inner, Style);
    if kPseudoIdAfter in Style.PseudoElementStyles then AttachPseudo(Element, kPseudoIdAfter, Style, nil, Inner);
    if (kPseudoIdPickerIcon in Style.PseudoElementStyles) and (Element.HTMLTag = kSelectTag) then
      AttachPseudo(Element, kPseudoIdPickerIcon, Style, nil, Inner);
    { Only now are all texts there that the first letter could be in. }
    if (kPseudoIdFirstLetter in Style.PseudoElementStyles) and (Box <> nil) then AttachFirstLetter(Element);
  end;
  if ChangesOthers then Dec(FNoKeeping);
  if Box <> nil then
  begin
    Box.CanBeKept := FCanBeKept;
    Box.CountedBytes := FBytes - Bytes;
    FCounters.LeaveObject(Box);
    if Style.ContainsStyle then FQuoteDepth := Depth;
    if AffectsWhitespaceSiblings(Box) then Context.PreviousInFlow := Box;
  end
  else Context.PreviousInFlow := Inner.PreviousInFlow;
  FCanBeKept := FCanBeKept and CouldBeKept;
end;

{ --- svg }

{  }
function KindOfSVG(Element: TElement; Parent: TLayoutObject; IsUsed: Boolean; out Kind: TSVGKind): Boolean;
begin
  Result := True;
  case Element.TagQName.Impl.SVGTag of
    kSVGGTag, kSVGSwitchTag, kSVGUseTag: Kind := TSVGKind.kContainer;
    kSVGATag:
      begin
        Kind := TSVGKind.kContainer;
        Result := (Parent.Element = nil) or (Parent.Element.TagQName.Impl.SVGTag <> kSVGATag);
      end;
    kSVGSvgTag: Kind := TSVGKind.kViewportContainer;
    kSVGSymbolTag: if IsUsed then Kind := TSVGKind.kViewportContainer else Kind := TSVGKind.kHiddenContainer;
    kSVGDefsTag: Kind := TSVGKind.kHiddenContainer;
    kSVGClipPathTag: Kind := TSVGKind.kClipper;
    kSVGMaskTag: Kind := TSVGKind.kMasker;
    kSVGMarkerTag: Kind := TSVGKind.kMarker;
    kSVGPatternTag: Kind := TSVGKind.kPattern;
    kSVGLinearGradientTag, kSVGRadialGradientTag: Kind := TSVGKind.kGradient;
    kSVGFilterTag: Kind := TSVGKind.kFilter;
    kSVGCircleTag, kSVGEllipseTag, kSVGLineTag, kSVGPathTag, kSVGPolygonTag, kSVGPolylineTag, kSVGRectTag:
      Kind := TSVGKind.kShape;
    kSVGImageTag: Kind := TSVGKind.kImage;
    kSVGForeignObjectTag: Kind := TSVGKind.kForeignObject;
    kSVGTextTag: Kind := TSVGKind.kText;
  else
    Result := False;
  end;
  { shapes that nobody sees there may be named by a feImage. A page in a pattern,
    a mask and such is not drawn. One that a use put there is }
  { Goes outwards, and looks for something hidden around it. }
  if Result and (Kind = TSVGKind.kForeignObject) then
    while Result and (Parent <> nil) and (Parent.SVG <> nil) and (Parent.Element <> nil) do
    begin
      Result := not Parent.SVG.IsHidden;
      if Parent.Element.TagQName.Impl.SVGTag = kSVGUseTag then
        Break;
      Parent := Parent.Parent;
    end;
end;

{ For <switch>, which shows the first of its children that this browser understands and whose language the user reads.
  An attribute that is there but empty never fits. }
function IsForUs(Element: TElement): Boolean;

  function NextPart(var Rest: UnicodeString; Separator: WideChar): UnicodeString;
  var I: SizeInt;
  begin
    I := Pos(Separator, Rest);
    if I = 0 then I := Length(Rest) + 1;
    Result := StripLeadingAndTrailingHTMLSpaces(Copy(Rest, 1, I - 1));
    Delete(Rest, 1, I);
  end;

  function IsOurLanguage(const Name: UnicodeString): Boolean;
  begin
    { en is asked for, and we have en-US }
    Result := (Name = 'en') or (Name = 'en-us');
  end;

var
  Rest, Part: UnicodeString;
  Found: Boolean;
begin
  if Element.HasAttribute(TQualifiedName(kSVGRequiredExtensionsAttr)) then
  begin
    Rest := StripLeadingAndTrailingHTMLSpaces(
      UnicodeString(Element.GetAttribute(TQualifiedName(kSVGRequiredExtensionsAttr))));
    if Rest = '' then Exit(False);
    while Rest <> '' do
    begin
      Part := NextPart(Rest, ' ');
      if (Part <> '') and (Part <> 'http://www.w3.org/1999/xhtml') and
        (Part <> 'http://www.w3.org/1998/Math/MathML') then Exit(False);
    end;
  end;
  if not Element.HasAttribute(TQualifiedName(kSVGSystemLanguageAttr)) then Exit(True);
  Rest := ToAsciiLowerString(UnicodeString(Element.GetAttribute(TQualifiedName(kSVGSystemLanguageAttr))));
  Found := False;
  while Rest <> '' do
    if IsOurLanguage(NextPart(Rest, ',')) then Found := True;
  Result := Found;
end;

{  }
function TLayoutTreeBuilder.CreateSVG(Element: TElement; Parent: TLayoutObject): TLayoutObject;
var
  Kind: TSVGKind;
  IsUsed: Boolean;
begin
  IsUsed := (Parent.Element <> nil) and (Parent.Element.TagQName.Impl.SVGTag = kSVGUseTag);
  if not KindOfSVG(Element, Parent, IsUsed, Kind) then Exit(nil);
  if Kind = TSVGKind.kForeignObject then Result := TLayoutSVGForeignObject.Create(FView, Element)
  else if Kind = TSVGKind.kText then Result := TLayoutSVGText.Create(FView, Element)
  else Result := TLayoutSVGObject.Create(FView, Element);
  Result.SVG := TSVGLayoutData.Create(Kind);
  if IsUsed then Result.SVG.UseElement := Parent.Element;
  if Kind <> TSVGKind.kImage then Exit;
  { A picture in another file is named from where that file is. }
  if FEngineOfUse = nil then Result.SVG.Image := FEngine.ImageOf(Element)
  else Result.SVG.Image := FEngine.Images.Load(ResolveIn(FEngineOfUse.BaseUrl, EmbeddedUrl(Element),
    string(Element.GetDocument.CharacterSet)));
end;

{ by a use, or within something that is used }
function CanBeUsed(Element: TElement): Boolean;
begin
  Result := Element.IsSVGElement and (Element.TagQName.Impl.SVGTag in [kSVGATag, kSVGCircleTag, kSVGDescTag,
    kSVGEllipseTag, kSVGGTag, kSVGImageTag, kSVGLineTag, kSVGMetadataTag, kSVGPathTag, kSVGPolygonTag,
    kSVGPolylineTag, kSVGRectTag, kSVGSvgTag, kSVGSwitchTag, kSVGSymbolTag, kSVGTextTag, kSVGTextPathTag,
    kSVGTitleTag, kSVGTSpanTag, kSVGUseTag]);
end;

{ In a copy made for <use> no style has been worked out yet, so it is done here. }
function TLayoutTreeBuilder.StyleOfSVG(Element: TElement; ParentStyle: TComputedStyle): TComputedStyle;
var
  Above: TElement;
begin
  Element.LayoutObject := nil;
  if FUses <> nil then
  begin
    Above := FlatParentElement(Element);
    if Above = nil then Above := FUseNow;
    Element.Style := FResolverOfUse.StyleForElement(Element, Surroundings(ParentStyle, Above));
  end;
  Result := StyleOf(Element);
  if not IsForUs(Element) then Result := nil;
end;

{ letters, and elements with letters in them. Style is that of Element }
procedure TLayoutTreeBuilder.AttachTextOfSVG(Element: TElement; Style: TComputedStyle; var Context: TContext);
var
  Child: TNode;
begin
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTextNode then AttachText(TText(Child), Context)
    else if Child.IsElementNode and TElement(Child).IsSVGElement then
      AttachInlineOfSVG(TElement(Child), Style, Context);
    Child := Child.NextSibling;
  end;
end;

{ <tspan>, <textPath> and <a> in a <text>. Whatever else stands there shows nothing. }
procedure TLayoutTreeBuilder.AttachInlineOfSVG(Element: TElement; ParentStyle: TComputedStyle; var Context: TContext);
var
  Style: TComputedStyle;
  Box: TLayoutObject;
  Inner: TContext;
  Tag, ParentTag: TSVGTag;
begin
  Style := StyleOfSVG(Element, ParentStyle);
  if (Style = nil) or (Style.Display = TDisplay.kNone) then Exit;
  Tag := Element.TagQName.Impl.SVGTag;
  if not (Tag in [kSVGTSpanTag, kSVGTextPathTag, kSVGATag]) then Exit;
  if Style.Display = TDisplay.kContents then
  begin
    AttachTextOfSVG(Element, Style, Context);
    Exit;
  end;
  ParentTag := FlatParentElement(Element).TagQName.Impl.SVGTag;
  if (Tag = kSVGTextPathTag) and not (ParentTag in [kSVGATag, kSVGTextTag]) then Exit;
  Box := TLayoutSVGInline.Create(FView, Element);
  Box.SVG := TSVGLayoutData.Create(TSVGKind.kInline);
  if not Context.Parent.IsChildAllowed(Box, Style) then Exit;
  Element.LayoutObject := Box;
  Box.SetStyle(Style);
  Context.Parent.AddChild(Box, nil);
  Inner := Default(TContext);
  Inner.Parent := Box;
  AttachTextOfSVG(Element, Style, Inner);
  if AffectsWhitespaceSiblings(Box) then Context.PreviousInFlow := Box;
end;

{  }
procedure TLayoutTreeBuilder.AttachSVG(Element: TElement; ParentStyle: TComputedStyle; Parent: TLayoutObject);
var
  Style: TComputedStyle;
  Box: TLayoutObject;
  IsHidden: Boolean;
  Context: TContext;
  Child: TNode;
begin
  Style := StyleOfSVG(Element, ParentStyle);
  if Style = nil then Exit;
  if (Style.Display = TDisplay.kContents) and (Element.TagQName.Impl.SVGTag in [kSVGGTag, kSVGSvgTag]) then
  begin
    AttachSVGChildren(Element, Style, Parent);
    Exit;
  end;
  { these are there for others although nobody can see them }
  { A <marker> that is not shown can still be used by a line. }
  IsHidden := (Style.Display = TDisplay.kNone) and (Element.TagQName.Impl.SVGTag in [kSVGGTag, kSVGMarkerTag]);
  if (Style.Display in [TDisplay.kNone, TDisplay.kContents]) and not IsHidden then Exit;
  if IsTooMuch(kBytesOfElement) then Exit;
  Box := CreateSVG(Element, Parent);
  if Box = nil then Exit;
  if IsHidden and (Box.SVG.Kind = TSVGKind.kContainer) then Box.SVG.Kind := TSVGKind.kHiddenContainer;
  Element.LayoutObject := Box;
  Box.SetStyle(Style);
  Parent.InsertChild(Box, nil);
  case Box.SVG.Kind of
    TSVGKind.kShape, TSVGKind.kImage, TSVGKind.kGradient, TSVGKind.kFilter: ;
    { Ordinary HTML within a drawing. }
    TSVGKind.kForeignObject:
      begin
        Context := Default(TContext);
        Context.Parent := Box;
        FCounters.EnterObject(Box);
        Child := FlatFirstChild(Element);
        while Child <> nil do
        begin
          if Child.IsElementNode then AttachElement(TElement(Child), Context)
          else if Child.IsTextNode then AttachText(TText(Child), Context);
          Child := FlatNextSibling(Child);
        end;
        FCounters.LeaveObject(Box);
      end;
    TSVGKind.kText:
      begin
        Context := Default(TContext);
        Context.Parent := Box;
        AttachTextOfSVG(Element, Style, Context);
      end;
  else
    if Element.TagQName.Impl.SVGTag = kSVGUseTag then AttachUse(Element, Style, Box)
    else AttachSVGChildren(Element, Style, Box);
  end;
end;

{ Style is that of Element }
procedure TLayoutTreeBuilder.AttachSVGChildren(Element: TElement; Style: TComputedStyle; Parent: TLayoutObject);
var
  Child: TNode;
  IsSwitch: Boolean;
begin
  IsSwitch := Element.TagQName.Impl.SVGTag = kSVGSwitchTag;
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsElementNode and TElement(Child).IsSVGElement then
    begin
      { only the first one that is for us }
      if IsSwitch and IsForUs(TElement(Child)) then
      begin
        AttachSVG(TElement(Child), Style, Parent);
        Exit;
      end;
      if not IsSwitch then AttachSVG(TElement(Child), Style, Parent);
    end;
    Child := Child.NextSibling;
  end;
end;

{ Drawings can use parts of other files, as in <use href="icons.svg#cross">. Such a file is read, styled and laid out
  once, as a page of its own. }
function TLayoutTreeBuilder.ViewOfFile(const Url: TGURL): TLayoutView;
var
  Name: string;
  I: SizeInt;
  Image: TImageResource;
  Document: TDocument;
begin
  for I := 0 to High(FFiles) do
    if FFiles[I].Url.EqualsIgnoringRef(Url) then Exit(FFiles[I].View);
  I := Length(FFiles);
  SetLength(FFiles, I + 1);
  FFiles[I].Url := Url;
  Result := nil;
  { only from where the page itself is from }
  if not Url.IsValid or not Url.SchemeIs('data') and
    ((Url.Scheme <> FEngine.BaseUrl.Scheme) or (Url.Host <> FEngine.BaseUrl.Host) or
    (Url.Port <> FEngine.BaseUrl.Port)) then Exit;
  { only XML. Until a type comes with the data, the name has to say what is not }
  Name := LowerCase(ExtractFileExt(string(Url.Path)));
  if (Name = '.html') or (Name = '.htm') then Exit;
  Image := FEngine.Images.Load(Url.GetWithoutRef);
  if Image.Data = nil then Exit;
  Document := DocumentOfSVG(Image.Data);
  { it does not load anything more }
  FFiles[I].Engine := TStyleEngine.Create(Document, Url.GetWithoutRef, TMediaValuesData.Create(0, 0));
  FFiles[I].Engine.UpdateActiveStyle;
  FFiles[I].Engine.RecalcStyle;
  FFiles[I].Builder := TLayoutTreeBuilder.Create(FFiles[I].Engine);
  Result := FFiles[I].Builder.Build(Document);
  LayoutPage(Result);
  FFiles[I].View := Result;
  { They have to live as long as the page that points into them. }
  FView.Kept.PushBack(FFiles[I].Engine);
  FView.Kept.PushBack(Result);
end;

{ A copy of the element and all in it that <use> may show. Scripts, pictures of HTML and the like are left out. }
function TLayoutTreeBuilder.CopyForUse(Element: TElement): TElement;
var
  Child: TNode;
begin
  Result := TElement(Element.CloneNode(False));
  if Element.TagQName.Impl.SVGTag = kSVGUseTag then
  begin
    SetLength(FCopiedUses, Length(FCopiedUses) + 1);
    FCopiedUses[High(FCopiedUses)].Copied := Result;
    FCopiedUses[High(FCopiedUses)].Original := Element;
  end;
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if not Child.IsElementNode then Result.AppendChild(Child.CloneNode(False))
    else if CanBeUsed(TElement(Child)) then Result.AppendChild(CopyForUse(TElement(Child)));
    Child := Child.NextSibling;
  end;
end;

{  }
procedure TLayoutTreeBuilder.AttachUse(Use: TElement; Style: TComputedStyle; Box: TLayoutObject);
var
  Target: TElement;
  Original, Before: TElement;
  Outer: TNode;
  I, Known: SizeInt;
  Where: TLayoutView;
  Address: UnicodeString;
  Url: TGURL;
  Resolver: TStyleResolver;
  Engine: TStyleEngine;

  function ViewOf(Element: TElement): TLayoutView;
  var
    I: SizeInt;
  begin
    for I := 0 to High(FFiles) do
      if (FFiles[I].View <> nil) and (FFiles[I].View.Document = Element.GetDocument) then
        Exit(FFiles[I].View);
    Result := FView;
  end;

begin
  { what it shows may change without a change in here }
  FCanBeKept := False;
  { A <use> within a copy means what it would mean where it was copied from. }
  Original := Use;
  for I := 0 to High(FCopiedUses) do
    if FCopiedUses[I].Copied = Use then Original := FCopiedUses[I].Original;
  { in a copy from another file it is meant as it is there }
  Address := HrefOfSVG(Use);
  Where := ViewOf(Original);
  if (Where = FView) or (Address <> '') and (Address[1] = '#') then
    Target := ElementOfHref(Where, Address, Where)
  else
  begin
    Url := ResolveIn(Where.BaseUrl, Address, string(Original.GetDocument.CharacterSet));
    Where := FView;
    Target := ElementOfAddress(Url, Where);
  end;
  if (Target = nil) or not CanBeUsed(Target) then Exit;
  { one within itself }
  { A drawing that contains itself would go on without end, so it is not shown. That also holds if it does so in a
    roundabout way, which the second loop finds. }
  Outer := Original;
  while Outer <> nil do
  begin
    if Outer = Target then Exit;
    Outer := Outer.ParentNode;
  end;
  for I := 0 to High(FUses) do
  begin
    Outer := FUses[I];
    while Outer <> nil do
    begin
      if Outer = Target then Exit;
      Outer := Outer.ParentNode;
    end;
  end;
  Known := Length(FCopiedUses);
  Insert(Original, FUses, Length(FUses));
  Resolver := FResolverOfUse;
  Engine := FEngineOfUse;
  FEngineOfUse := nil;
  Before := FUseNow;
  FUseNow := Use;
  FResolverOfUse := FResolver;
  for I := 0 to High(FFiles) do
    if FFiles[I].View = Where then
    begin
      FResolverOfUse := FFiles[I].Builder.FResolver;
      FEngineOfUse := FFiles[I].Engine;
    end;
  { The rules for the copy are those of the file that it comes from, while its style is inherited from the <use>. }
  AttachSVG(CopyForUse(Target), Style, Box);
  FResolverOfUse := Resolver;
  FEngineOfUse := Engine;
  FUseNow := Before;
  SetLength(FCopiedUses, Known);
  SetLength(FUses, High(FUses));
end;

{ --- text }

function EndsWithWhitespace(Text: TLayoutObject): Boolean;
var S: UnicodeString;
begin
  S := TLayoutText(Text).Text;
  Result := (S <> '') and (AnsiChar(S[Length(S)]) in [#9..#13, ' ']) and (Ord(S[Length(S)]) < 128);
end;

{  }
procedure TLayoutTreeBuilder.AttachText(Text: TText; var Context: TContext);

  { do spaces between other things matter? }
  function IsNeeded(Style: TComputedStyle): Boolean;
  var Parent, Previous: TLayoutObject;
  begin
    Parent := Context.Parent;
    Previous := Context.PreviousInFlow;
    if Parent.IsReplaced or Parent.IsText or (Text.Length = 0) then Exit(False);
    if not Text.ContainsOnlyWhitespace then Exit(True);
    if Parent.IsTable or Parent.IsTableRow or Parent.IsTableSection or Parent.IsTableColumn or
      Parent.IsFlexibleBox or Parent.IsGrid then
      if (Previous = nil) or not Previous.IsText or not Style.ShouldPreserveBreaks and EndsWithWhitespace(Previous) then
        Exit(False);
    if (Parent.SVG <> nil) and Parent.SVG.IsText and Style.ShouldPreserveWhiteSpaces and Style.ShouldWrapLine then
      Exit(False);
    if Style.ShouldPreserveBreaks then Exit(True);
    { Spaces at the beginning of a block are never seen, and get no box. Between two words in a line they are. }
    if Previous = nil then Exit(Parent.IsLayoutInline);
    if Previous.IsText then Exit(not EndsWithWhitespace(Previous));
    Result := Previous.IsInline and not Previous.IsBR;
  end;

var
  Style, WrapperStyle: TComputedStyle;
  Parent, Next, Wrapper: TLayoutObject;
  Box: TLayoutText;
begin
  { A page is full of texts that are only a line break and some spaces between two tags; leaving them out saves much
    work. }
  Text.LayoutObject := nil;
  Style := StyleOf(FlatParentElement(Text));
  if not IsNeeded(Style) then Exit;
  if IsTooMuch(kBytesOfText + Int64(Text.Length) * kBytesOfCharacter) then Exit;
  Parent := Context.Parent;
  Next := Context.Next;
  { something is inherited from a display: contents: then there has to be an inline that has it }
  if (Style <> Parent.Style) and not Style.InheritedEqual(Parent.Style) then
  begin
    WrapperStyle := FView.AnonymousStyle(Style, TDisplay.kInline);
    Wrapper := TLayoutInline.Create(FView, nil);
    Wrapper.SetStyle(WrapperStyle);
    if Parent.IsChildAllowed(Wrapper, WrapperStyle) then
    begin
      Style := WrapperStyle;
      Parent.AddChild(Wrapper, Next);
      Parent := Wrapper;
      Next := nil;
    end;
  end;
  Box := TLayoutText.Create(FView, Text);
  if (Parent.SVG <> nil) and Parent.SVG.IsText then
    Box.SVG := TSVGLayoutData.Create(TSVGKind.kInlineText);
  if not Parent.IsChildAllowed(Box, Style) then Exit;
  Box.SetText(Text.Data);
  Text.LayoutObject := Box;
  Box.SetStyle(Style);
  Parent.AddChild(Box, Next);
  Context.PreviousInFlow := Box;
end;

{ --- pseudo-elements }

{ ::before, ::after, ::marker and others that the page asks for in its style sheet. }
procedure TLayoutTreeBuilder.AttachPseudo(Element: TElement; PseudoId: TPseudoId; Parent: TComputedStyle;
  Item: TLayoutObject; var Context: TContext);
var
  Style: TComputedStyle;
  Box: TLayoutObject;
  Inner: TContext;
begin
  Style := FResolver.StyleForPseudoElement(Element, PseudoId, Surroundings(Parent, Element));
  if FEngine.TakesSheetsOfNodes and Assigned(AnimateStyle) and (Style <> nil) and
    (PseudoId in [kPseudoIdBefore, kPseudoIdAfter, kPseudoIdMarker]) then
    Style := AnimateStyle(FEngine, FResolver, Element, PseudoId, nil, Style, Surroundings(Parent, Element));
  if (Style = nil) or (Style.Display = TDisplay.kNone) or ContentIsNone(Style) then Exit;
  { Without "content" there is no ::before; a marker has a content of its own, unless list-style is none. }
  if ContentIsNormal(Style) and ((PseudoId <> kPseudoIdMarker) or
    IsWordValue(Parent.ListStyleType, Kw.kNone) and not Parent.GeneratesMarkerImage) then Exit;
  LoadImagesOf(Style);
  Box := InsertBox(Element, PseudoId, Style, Context, Item);
  if Box = nil then
  begin
    { display: contents: only what it says }
    if (Style.Display = TDisplay.kContents) and not Context.Parent.IsReplaced then
    begin
      Box := TLayoutInline.Create(FView, Element, PseudoId);
      Style := FView.AnonymousStyle(Style, TDisplay.kInline);
      Box.SetStyle(Style);
      Context.Parent.AddChild(Box, Context.Next);
      AttachContent(Box);
      Context.PreviousInFlow := Box;
    end;
    Exit;
  end;
  FCounters.EnterObject(Box);
  if Item <> nil then Item.ListItem.Marker := Box;
  { A ::before with display: list-item has a marker itself. }
  if (PseudoId <> kPseudoIdMarker) and (Box.ListItem <> nil) then
  begin
    Inner := Default(TContext);
    Inner.Parent := Box;
    AttachPseudo(Element, kPseudoIdMarker, Style, Box, Inner);
  end;
  if (PseudoId = kPseudoIdMarker) and ContentIsNormal(Style) then AttachMarkerContent(Box)
  else AttachContent(Box);
  FCounters.LeaveObject(Box);
  if AffectsWhitespaceSiblings(Box) then Context.PreviousInFlow := Box;
end;

{  }
function TLayoutTreeBuilder.QuoteText(Style: TComputedStyle; Word: TCSSValueID): UnicodeString;

  function Mark(Depth, Which: LongInt): UnicodeString;
  const kUsual: array[0..3] of WideChar = (#$201C, #$201D, #$2018, #$2019);
  var
    List: TCSSValueList;
    Pairs: LongInt;
  begin
    { More were closed than opened. }
    if Depth < 0 then Exit('');
    if Style.Quotes is TCSSValueList then
    begin
      List := TCSSValueList(Style.Quotes);
      Pairs := List.Count div 2;
      if Pairs = 0 then Exit('');
      { Deeper than there are pairs: the last one is used again. }
      if Depth >= Pairs then Depth := Pairs - 1;
      Exit(TCSSStringValue(List[2 * Depth + Which]).Value);
    end;
    if IsWordValue(Style.Quotes, Kw.kNone) then Exit('');
    if Depth > 1 then Depth := 1;
    Result := kUsual[2 * Depth + Which];
  end;

begin
  Result := '';
  case Word of
    Kw.kOpenQuote: Result := Mark(FQuoteDepth, 0);
    Kw.kCloseQuote: Result := Mark(FQuoteDepth - 1, 1);
  end;
  case Word of
    Kw.kOpenQuote, Kw.kNoOpenQuote: Inc(FQuoteDepth);
    Kw.kCloseQuote, Kw.kNoCloseQuote: if FQuoteDepth > 0 then Dec(FQuoteDepth);
  end;
end;

{  }
procedure TLayoutTreeBuilder.AttachContent(Box: TLayoutObject);

  procedure AddText(Parent: TLayoutObject; Style: TComputedStyle; const Text: UnicodeString;
    const SymbolName: UnicodeString = '');
  var Fragment: TLayoutTextFragment;
  begin
    Fragment := TLayoutTextFragment.Create(FView, nil);
    Fragment.SetFragment(Text, 0, Length(Text));
    Fragment.SymbolName := SymbolName;
    Fragment.SetStyle(Style);
    if Parent.IsChildAllowed(Fragment, Style) then Parent.AddChild(Fragment);
  end;

  { with what is inherited from the box, and nothing else }
  function Inheriting: TComputedStyle;
  begin
    Result := TComputedStyle.CreateInheriting(Box.Style, FView.InitialStyle);
  end;

  procedure AddCounter(Counter: TCSSCounterContentValue);
  var
    Values: TArray<LongInt>;
    CounterStyle: TCounterStyle;
    I: SizeInt;
    Text: UnicodeString;
  begin
    { counters() gives those of all lists around as well, as in "2.1.3". The innermost comes first here, so they are put
      together from the back. }
    Values := FCounters.GetCounterValues(Box, Counter.Identifier, Counter.Separator = '');
    FCanBeKept := False;
    { That of lists is changed by boxes that may be kept. All others are not. }
    if FMayKeep and (Counter.Identifier.Text = 'list-item') then FNeedsAll := True;
    if Counter.ListStyle.Text = 'none' then
    begin
      AddText(Box, Box.Style, '');
      Exit;
    end;
    CounterStyle := FEngine.CounterStyles.Find(Counter.ListStyle);
    if CounterStyle = nil then CounterStyle := DecimalCounterStyle;
    if CounterStyle.IsPredefinedSymbolMarker and ((CounterStyle.Name.Text = 'disclosure-open') or
      (CounterStyle.Name.Text = 'disclosure-closed')) then
    begin
      { these are drawn, and only what is between them is text }
      for I := High(Values) downto 0 do
      begin
        AddText(Box, Box.Style, CounterStyle.GenerateRepresentation(Values[I]), CounterStyle.Name.Text);
        if (I > 0) and (Counter.Separator <> '') then AddText(Box, Box.Style, Counter.Separator);
      end;
      Exit;
    end;
    Text := CounterStyle.GenerateRepresentation(Values[0]);
    for I := 1 to High(Values) do
      Text := CounterStyle.GenerateRepresentation(Values[I]) + Counter.Separator + Text;
    AddText(Box, Box.Style, Text);
  end;

var
  Items: TCSSValueList;
  I: SizeInt;
  Quote: TLayoutQuote;
  Image: TLayoutImage;
begin
  Items := ContentItems(Box.Style);
  if Items = nil then Exit;
  { Each part of "content" gets a box of its own, one behind the other. }
  for I := 0 to Items.Count - 1 do
    if Items[I] is TCSSStringValue then AddText(Box, Box.Style, TCSSStringValue(Items[I]).Value)
    else if Items[I] is TCSSCounterContentValue then
      AddCounter(TCSSCounterContentValue(Items[I]))
    else if Items[I] is TCSSIdentifierValue then
    begin
      { how deep it is within others depends on all that comes before }
      FCanBeKept := False;
      Quote := TLayoutQuote.Create(FView, nil);
      Quote.SetStyle(Inheriting);
      if not Box.IsChildAllowed(Quote, Quote.Style) then Continue;
      AddText(Quote, Quote.Style, QuoteText(Quote.Style, TCSSIdentifierValue(Items[I]).ValueID));
      Box.AddChild(Quote);
    end
    else
    begin
      Image := TLayoutImage.Create(FView, nil);
      Image.Source := Items[I];
      SetNaturalSize(Image, nil);
      Image.SetStyle(Inheriting);
      if Box.IsChildAllowed(Image, Image.Style) then Box.AddChild(Image);
    end;
end;

{  }
procedure TLayoutTreeBuilder.AttachMarkerContent(Box: TLayoutObject);
var
  Item: TLayoutObject;
  Image: TLayoutImage;
  Fragment: TLayoutTextFragment;
  CounterStyle: TCounterStyle;
  Text: UnicodeString;
  Kind: TCSSValue;
begin
  Item := Box.Marker.ListItem;
  if Item.Style.GeneratesMarkerImage then
  begin
    Image := TLayoutImage.Create(FView, nil);
    Image.Source := Item.Style.ListStyleImage;
    SetNaturalSize(Image, nil);
    Image.SetStyle(FView.AnonymousStyle(Box.Style, TDisplay.kInline));
    Box.AddChild(Image);
    Exit;
  end;
  Kind := Item.Style.ListStyleType;
  { list-style-type is either a text in quotation marks or the name of a counter style, which the page can also define
    itself with @counter-style. }
  if IsWordValue(Kind, Kw.kNone) then Exit;
  if Kind is TCSSStringValue then
  begin
    Text := TCSSStringValue(Kind).Value;
    Box.Marker.TextType := TMarkerTextType.kStatic;
  end
  else
  begin
    CounterStyle := FEngine.CounterStyles.Find(TAtomicString.Create(Kind.CssText));
    if CounterStyle = nil then CounterStyle := DecimalCounterStyle;
    { Disc, circle and square are drawn; the text is only for those who have the page read to them. }
    if CounterStyle.IsPredefinedSymbolMarker then
    begin
      Text := CounterStyle.GenerateRepresentationWithPrefixAndSuffix(0);
      Box.Marker.TextType := TMarkerTextType.kSymbolValue;
      Box.Marker.SymbolName := CounterStyle.Name.Text;
    end
    else
    begin
      Text := CounterStyle.GenerateRepresentationWithPrefixAndSuffix(Item.ListItem.Value);
      Box.Marker.TextType := TMarkerTextType.kOrdinalValue;
    end;
  end;
  Fragment := TLayoutTextFragment.Create(FView, nil);
  Fragment.SetFragment(Text, 0, Length(Text));
  Fragment.SetStyle(FView.AnonymousStyle(Box.Style, Box.Style.Display));
  Box.AddChild(Fragment);
end;

{ --- ::first-letter }

{ CSS counts quotation marks and brackets around the letter as part of it. What belongs together, such as a letter and
  its accents, is never taken apart. }
function TLayoutTreeBuilder.FirstLetterLength(const Text: UnicodeString; PreserveBreaks: Boolean;
  var Punctuation: TPunctuation): SizeInt;

  function IsSpaceAt(I: SizeInt): Boolean;
  var C: WideChar;
  begin
    C := Text[I + 1];
    if (C = #10) or (C = #13) then Result := not PreserveBreaks
    else if Ord(C) < 128 then Result := AnsiChar(C) in [#9..#13, ' ']
    else Result := (C = #$00A0) or (u_charDirection(Ord(C)) = TCharDirection.WhiteSpaceNeutral);
  end;

  function IsPunctuationAt(I: SizeInt): Boolean;
  var C: LongInt;
  begin
    C := Ord(Text[I + 1]);
    if (C >= $D800) and (C <= $DBFF) and (I + 1 < Length(Text)) then
      C := $10000 + (C - $D800) shl 10 + (Ord(Text[I + 2]) - $DC00);
    Result := u_charType(C) in [TCharCategory.StartPunctuation, TCharCategory.EndPunctuation,
      TCharCategory.InitialPunctuation, TCharCategory.FinalPunctuation, TCharCategory.OtherPunctuation];
  end;

var
  Start: SizeInt;
  View: TStringView16;
begin
  Result := 0;
  if Text = '' then Exit;
  View := SV(Text);
  if Punctuation = TPunctuation.kNotSeen then
  begin
    while (Result < Length(Text)) and IsSpaceAt(Result) do Inc(Result);
    if Result = Length(Text) then Exit(0);
  end;
  Start := Result;
  while (Result < Length(Text)) and IsPunctuationAt(Result) do Inc(Result, LengthOfGraphemeCluster(View, Result));
  if (Result = Length(Text)) and (Result > Start) then
  begin
    { the letter may be in the next text }
    Punctuation := TPunctuation.kSeen;
    Exit;
  end;
  Punctuation := TPunctuation.kDisallow;
  if IsSpaceAt(Result) or (Text[Result + 1] = #10) or (Text[Result + 1] = #13) then Exit(0);
  Inc(Result, LengthOfGraphemeCluster(View, Result));
  while (Result < Length(Text)) and IsPunctuationAt(Result) do Inc(Result, LengthOfGraphemeCluster(View, Result));
end;

{ As it is in the document, without text-transform. }
function OriginalText(Text: TLayoutText): UnicodeString;
begin
  if Text is TLayoutTextFragment then Result := TLayoutTextFragment(Text).CompleteText
  else Result := Text.OriginalText;
end;

{  }
function TLayoutTreeBuilder.FirstLetterText(Box: TLayoutObject): TLayoutText;

  function FirstInline: TLayoutObject;
  begin
    Result := Box.FirstChild;
    while Result <> nil do
      if Result.IsFloatingOrOutOfFlow then Result := Result.NextSibling
      else if Result.IsListMarker then Result := Result.NextInPreOrderAfterChildren(Result.Marker.ListItem)
      else if Result.IsInline then Exit
      else if not Result.BehavesLikeBlockContainer or (Result.Element <> nil) and (Result.Element.HTMLTag = kButtonTag)
        or (kPseudoIdFirstLetter in Result.Style.PseudoElementStyles) then Exit(nil)
      else Result := Result.FirstChild;
  end;

var
  Current, StayWithin: TLayoutObject;
  WithPunctuation, Text: TLayoutText;
  Punctuation: TPunctuation;
begin
  Result := nil;
  if not Box.BehavesLikeBlockContainer then Exit;
  Current := FirstInline;
  if Current = nil then Exit;
  StayWithin := Current.Parent;
  { In <q>"</q>Hello the mark is in another text than the letter. Then the text with the mark is the one looked for, if
    a letter follows at all. }
  WithPunctuation := nil;
  Punctuation := TPunctuation.kNotSeen;
  while Current <> nil do
  begin
    if Current.Style.StyleType = kPseudoIdFirstLetter then
      if Current.IsFloatingOrOutOfFlow then Current := Current.FirstChild else Current := Current.NextSibling
    else if Current.IsListMarker then Current := Current.NextInPreOrderAfterChildren(StayWithin)
    else if Current.IsInline then
    begin
      if Current.IsText then
      begin
        Text := TLayoutText(Current);
        if (Text.Style.WebkitTextSecurity <> Kw.kNone) or Text.IsBR or (Text is TLayoutWordBreak) then Exit;
        if FirstLetterLength(OriginalText(Text), Text.Style.ShouldPreserveBreaks, Punctuation) > 0 then
        begin
          if WithPunctuation = nil then WithPunctuation := Text;
          if Punctuation <> TPunctuation.kSeen then Exit(WithPunctuation);
        end
        else if Punctuation = TPunctuation.kDisallow then Exit;
      end
      else if Current.IsAtomicInline then Exit;
      Current := Current.NextInPreOrder(StayWithin);
    end
    else if Current.IsFloatingOrOutOfFlow then Current := Current.NextInPreOrderAfterChildren(StayWithin)
    else Exit;
  end;
end;

{ Cuts the letter out of its text and puts it into a box of its own before the rest. }
procedure TLayoutTreeBuilder.AttachFirstLetter(Element: TElement);
var
  Text: TLayoutText;
  Style: TComputedStyle;
  Context: TContext;
  Box, Parent: TLayoutObject;
  Whole: UnicodeString;
  Count: SizeInt;
  Punctuation: TPunctuation;
  Rest, Letter: TLayoutTextFragment;
begin
  Text := FirstLetterText(LayoutObjectOf(Element));
  if Text = nil then Exit;
  Style := FResolver.StyleForPseudoElement(Element, kPseudoIdFirstLetter,
    Surroundings(Text.Parent.FirstLineStyle, Element));
  if (Style = nil) or (Style.Display = TDisplay.kNone) then Exit;
  Context := Default(TContext);
  Context.Parent := Text.Parent;
  Context.Next := Text;
  Box := InsertBox(Element, kPseudoIdFirstLetter, Style, Context);
  if Box = nil then Exit;
  Whole := OriginalText(Text);
  Punctuation := TPunctuation.kNotSeen;
  Count := FirstLetterLength(Whole, Text.Style.ShouldPreserveBreaks, Punctuation);
  if (Count = 0) and Text.Parent.IsLayoutInline then Count := Length(Whole);
  { the text falls into two }
  Rest := TLayoutTextFragment.Create(FView, Text.Node);
  Rest.SetFragment(Whole, Count, Length(Whole) - Count);
  Rest.SetStyle(Text.Style);
  if Text.Node <> nil then Text.Node.LayoutObject := Rest;
  Parent := Text.Parent;
  Parent.InsertChild(Rest, Text);
  Letter := TLayoutTextFragment.Create(FView, nil);
  Letter.SetFragment(Whole, 0, Count);
  Letter.SetStyle(Style);
  Box.AddChild(Letter);
  Parent.RemoveChild(Text);
end;

{ --- the page }

{ Usually a page scrolls as a whole. If its root or else its body says something about overflow, that is meant for the
  window and not for the element. }
function TLayoutTreeBuilder.ViewportElement: TElement;
var Root, Body: TElement;
begin
  Root := FView.Document.DocumentElement;
  if (Root = nil) or (StyleOf(Root) = nil) then Exit(nil);
  Result := Root;
  Body := FView.Document.Body;
  if not StyleOf(Root).IsOverflowVisibleAlongBothAxes or (Body = nil) or (Body.HTMLTag <> kBodyTag) or
    (StyleOf(Body) = nil) or AppliesAnyContainment(StyleOf(Root)) or AppliesAnyContainment(StyleOf(Body)) then Exit;
  Result := Body;
end;

{  }
procedure TLayoutTreeBuilder.PropagateStyles;

  function Scrolls(Overflow: TCSSValueID): TCSSValueID;
  begin
    case Overflow of
      Kw.kVisible: Result := Kw.kAuto;
      Kw.kClip: Result := Kw.kHidden;
    else Result := Overflow;
    end;
  end;

var
  Root, Body: TElement;
  RootBox: TLayoutObject;
  RootStyle, BodyStyle, From, Style: TComputedStyle;
  Child: TNode;
begin
  Root := FView.Document.DocumentElement;
  if (Root = nil) or (Root.LayoutObject = nil) then Exit;
  RootStyle := StyleOf(Root);
  BodyStyle := nil;
  Body := FView.Document.Body;
  if (Body <> nil) and (Body.HTMLTag = kBodyTag) and (Body.LayoutObject <> nil) and
    not AppliesAnyContainment(RootStyle) and not AppliesAnyContainment(StyleOf(Body)) then BodyStyle := StyleOf(Body);
  { The three things come from different elements: the direction from the body if it can, the background from the root
    unless it has none, and the overflow as ViewportElement says. }
  Style := TComputedStyle.Copy(FView.Style);
  if BodyStyle <> nil then From := BodyStyle else From := RootStyle;
  Style.SetWritingMode(From.WritingMode);
  Style.SetDirection(From.Direction);
  if (BodyStyle <> nil) and not RootStyle.HasBackground then From := BodyStyle else From := RootStyle;
  if From = RootStyle then FView.BackgroundSource := LayoutObjectOf(Root)
  else FView.BackgroundSource := LayoutObjectOf(Body);
  Style.CopyField(TCSSPropertyID.kBackgroundColor, From);
  Style.CopyField(TCSSPropertyID.kBackgroundImage, From);
  Style.CopyField(TCSSPropertyID.kBackgroundPositionX, From);
  Style.CopyField(TCSSPropertyID.kBackgroundPositionY, From);
  Style.CopyField(TCSSPropertyID.kBackgroundSize, From);
  Style.CopyField(TCSSPropertyID.kBackgroundRepeat, From);
  Style.CopyField(TCSSPropertyID.kBackgroundAttachment, From);
  Style.CopyField(TCSSPropertyID.kBackgroundOrigin, From);
  Style.CopyField(TCSSPropertyID.kBackgroundBlendMode, From);
  Style.CopyField(TCSSPropertyID.kImageRendering, From);
  if (BodyStyle <> nil) and RootStyle.IsOverflowVisibleAlongBothAxes then From := BodyStyle else From := RootStyle;
  Style.SetOverflowX(Scrolls(From.OverflowX));
  Style.SetOverflowY(Scrolls(From.OverflowY));
  Style.CopyField(TCSSPropertyID.kColor, RootStyle);
  Style.SetCurrentColor(RootStyle.CurrentColor);
  Style.SetScrollbarWidth(RootStyle.ScrollbarWidth);
  Style.SetScrollbarGutter(RootStyle.ScrollbarGutter);
  FView.SetStyle(Style);
  { the root is laid out in the direction of the body }
  if (BodyStyle = nil) or (Root.HTMLTag <> kHtmlTag) or
    (BodyStyle.WritingMode = RootStyle.WritingMode) and (BodyStyle.Direction = RootStyle.Direction) then Exit;
  Style := TComputedStyle.Copy(RootStyle);
  Style.SetWritingMode(BodyStyle.WritingMode);
  Style.SetDirection(BodyStyle.Direction);
  { Its texts have no style of their own, so they are told as well. }
  RootBox := LayoutObjectOf(Root);
  RootBox.SetStyle(Style);
  Child := Root.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTextNode and (Child.LayoutObject <> nil) then LayoutObjectOf(Child).SetStyle(Style);
    Child := Child.NextSibling;
  end;
end;

{  }
{ Nodes that are not shown any more still have a box of the tree before. In what was kept there is nothing to look for. }
procedure TLayoutTreeBuilder.ForgetOldBoxes(Root: TNode);
var
  Node: TNode;
  Box: TLayoutObject;
begin
  Node := Root;
  while Node <> nil do
  begin
    Box := LayoutObjectOf(Node);
    if (Box <> nil) and (Box.View = FView) and Box.WasKept then
    begin
      Node := NextNodeSkippingChildren(Node, Root);
      Continue;
    end;
    if (Box <> nil) and ((Box.View <> FView) or not Box.IsOfThisTree) then Node.LayoutObject := nil;
    if Node.IsElementNode and (TElement(Node).ShadowRoot <> nil) then ForgetOldBoxes(TElement(Node).ShadowRoot);
    Node := NextNode(Node, Root);
  end;
end;

function TLayoutTreeBuilder.Build(Document: TDocument; Before: TLayoutView): TLayoutView;
begin
  FMayKeep := Before <> nil;
  if FMayKeep then
  begin
    FView := Before;
    FView.BeginNextTree;
    if not BuildTree then
    begin
      { once more, with nothing of what was there }
      FMayKeep := False;
      ForgetFiles;
      FCounters.Free;
      FCounters := TCountersAttachmentContext.Create;
      FQuoteDepth := 0;
      FBytes := 0;
      FIsCut := False;
    end;
  end;
  if not FMayKeep then
  begin
    FView := TLayoutView.CreateFor(Document, FEngine.Settings.InitialStyle);
    BuildTree;
  end;
  ForgetOldBoxes(Document);
  Result := FView;
end;

{ False if it takes more than what is made anew }
function TLayoutTreeBuilder.BuildTree: Boolean;
var
  Style: TComputedStyle;
  Context: TContext;
  Document: TDocument;
begin
  Result := True;
  FNeedsAll := False;
  Document := FView.Document;
  FView.OnFirstLineStyle := InheritingStyle;
  FView.UsesFirstLineRules := True;
  FView.BaseUrl := FEngine.BaseUrl;
  FView.OnViewOfFile := ViewOfFile;
  FView.WindowWidth := Trunc(FEngine.MediaValues.Data.ViewportWidth);
  FView.WindowHeight := Trunc(FEngine.MediaValues.Data.ViewportHeight);
  Style := TComputedStyle.Copy(FView.InitialStyle);
  Style.SetDisplay(TDisplay.kBlock);
  { The window is a box that everything else is placed in, and which nothing surrounds. }
  Style.SetPosition(Kw.kAbsolute);
  Style.SetOverflowX(Kw.kAuto);
  Style.SetOverflowY(Kw.kAuto);
  FView.SetStyle(Style);
  if Document.DocumentElement = nil then Exit;
  FRootStyle := StyleOf(Document.DocumentElement);
  FView.ViewportElement := ViewportElement;
  Context := Default(TContext);
  Context.Parent := FView;
  AttachElement(Document.DocumentElement, Context);
  PropagateStyles;
  Result := not FNeedsAll;
end;

end.
