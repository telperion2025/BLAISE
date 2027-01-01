{ blink.layout_object - the tree of boxes and texts that a page is laid out as. After core/layout/layout_object.*,
  layout_object_child_list.*, layout_box_model_object.*, layout_box.*, layout_block.*, layout_block_flow.*,
  layout_inline.*, layout_text.*, layout_text_fragment.*, layout_view.*, layout_replaced.*, layout_image.*,
  layout_br.*, layout_word_break.*, layout_counter.*, layout_quote.*, flex/, forms/, grid/, list/ and table/ of Blink,
  Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2000 Dirk Mueller, 2000 Simon Hausmann,
  2003-2013 Apple Inc., 2006 Andrew Wellington, 2009 Google Inc. and others; Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - All these classes know each other, which in Pascal takes one unit. What a layout makes of them, and how, is in
    others.
  - The tree is made once for a page, from its beginning to its end. Nothing in it changes after that.
  - A pseudo-element has no node: its boxes have that of its element, and say which pseudo-element they are.
  - What to number and what to write into a counter or a quote is found by the one who makes the tree.
  - There are no columns of text, ruby, upright digits in vertical text, or MathML yet. }
unit blink.layout_object;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.vector, url.gurl, blink.layout_unit, blink.css_value, blink.computed_style_constants, blink.dom,
  blink.computed_style, blink.layout_style, blink.image_resource, blink.svg_layout_data, blink.layout_geometry,
  blink.font;

type
  TLayoutView = class;
  { nil if there is no such file, or it is not for this page }
  TViewOfFile = function(const Url: TGURL): TLayoutView of object;
  TOnFileNeeded = procedure(View: TLayoutView) of object;
  TLayoutBlock = class;
  { the classes in this unit refer to each other, so they are announced first }
  TLayoutBlockFlow = class;
  TLayoutBox = class;

  TLayoutObject = class;

  { of a box that is a list item }
  TListItemData = class(TGarbageCollected)
  public
    { nil if it shows none }
    Marker: TLayoutObject;
    Value: LongInt;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { what a marker says: something of its own, or what list-style-type gives }
  TMarkerTextType = (kNotText, kStatic, kOrdinalValue, kSymbolValue);

  { of a box that is a list marker }
  TMarkerData = class(TGarbageCollected)
  public
    ListItem: TLayoutObject;
    TextType: TMarkerTextType;
    { a disc, circle, square or triangle is drawn. Which one }
    SymbolName: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TLayoutObject = class(TGarbageCollected)
  private
    { nil if no element made it, as with the block around a run of text }
    FNode: TNode;
    FPseudoId: TPseudoId;
    { the second one is that of the first line, once somebody asked for it }
    FStyle, FFirstLineStyle: TComputedStyle;
    FHasFirstLineStyle: Boolean;
    FView: TLayoutView;
    { its neighbours in the tree }
    FParent, FPrevious, FNext, FFirstChild, FLastChild: TLayoutObject;
    { the numbers of the tree that it was made for, and of the last one that it was put into as it was }
    FMadeFor, FKeptFor: LongWord;
    { read from the style when that is set, as they are asked for very often }
    FIsInline, FIsFloating, FIsOutOfFlow, FChildrenInline, FHasNonVisibleOverflow, FHasBoxDecorationBackground,
      FCanContainAbsolute, FCanContainFixed: Boolean;
    { First goes, and all up to Last }
    procedure MoveChildrenTo(Target, First, Last: TLayoutObject);
    { a cell needs a row, a row a table, and so on }
    function RequiresAnonymousTableWrappers(Child: TLayoutObject): Boolean;
    function ComputeFirstLineStyle: TComputedStyle;
    { in an anonymous table if need be }
    procedure AddWrappedChild(Child, Before: TLayoutObject);
  protected
    { each class adds what it can be }
    procedure UpdateFromStyle; virtual;
    { where a page scrolls: what the root says is done by the window }
    function RespectsCSSOverflow: Boolean; virtual;
  public
    { nil or data of this object }
    ListItem: TListItemData;
    Marker: TMarkerData;
    { what others keep here }
    LayoutData: TGarbageCollected;
    { what blink.paint_layer keeps here while the page is drawn }
    PaintData: TObject;
    { nil if it is no part of an svg }
    SVG: TSVGLayoutData;
    { Can it be put into the next tree with all that is in it, if nothing of that has changed? And how many bytes
      blink.layout_tree_builder has counted for it }
    CanBeKept: Boolean;
    CountedBytes: Int64;
    { ANode is nil for an anonymous one, and for a pseudo-element its element. The style is still to be given }
    constructor Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId = kPseudoIdNone); virtual;
    procedure Trace(Visitor: TVisitor); override;
    procedure SetStyle(AStyle: TComputedStyle);

    { for tests and messages: LayoutBlockFlow and so on }
    function Name: UnicodeString;
    function IsText: Boolean; inline;
    function IsBox: Boolean; inline;
    function IsLayoutInline: Boolean; inline;
    function IsLayoutBlock: Boolean; inline;
    function IsLayoutBlockFlow: Boolean; inline;
    function IsAnonymous: Boolean; inline;
    function IsPseudoElement: Boolean; inline;
    { the element html, for a page in HTML }
    function IsDocumentElement: Boolean;
    function IsBody: Boolean;
    { nil if it is anonymous or of a text }
    function Element: TElement;
    function IsAnonymousBlockFlow: Boolean;
    { around blocks that are within an inline }
    function IsBlockInInline: Boolean; inline;
    function IsAtomicInline: Boolean; inline;
    { a text in an svg. It is laid out like a block }
    function IsSVGText: Boolean; inline;
    { that of AStyle, which is one of this. In a text in an svg it is as large as on the screen }
    function FontOf(AStyle: TComputedStyle): TFont;
    function IsFloatingOrOutOfFlow: Boolean; inline;
    function IsListMarker: Boolean; inline;
    function IsOutsideListMarker: Boolean;
    function IsInsideListMarker: Boolean;
    function IsTable: Boolean; inline;
    function IsTableCaption: Boolean; inline;
    function IsTableSection: Boolean; inline;
    function IsTableRow: Boolean; inline;
    function IsTableCell: Boolean; inline;
    function IsTableColumn: Boolean; inline;
    { anything in a table but the table itself }
    function IsTablePart: Boolean;
    function IsFlexibleBox: Boolean; inline;
    function IsGrid: Boolean; inline;
    function IsFieldset: Boolean; inline;
    { it may stand on the upper border of a fieldset }
    function IsRenderedLegendCandidate: Boolean;
    { and it does }
    function IsRenderedLegend: Boolean;
    { an image or a control }
    function IsSemiReplaced: Boolean;
    function IsReplaced: Boolean; inline;
    function IsBR: Boolean; inline;
    { position: relative or sticky }
    function IsRelativelyPositioned: Boolean;
    { can it have blocks or lines in it, as display says? }
    function BehavesLikeBlockContainer: Boolean;
    { of paint and layout; and of sizes }
    function IsEligibleForContainment: Boolean; virtual;
    function IsEligibleForSizeContainment: Boolean; virtual;
    { nothing in it is painted outside }
    function ShouldApplyPaintContainment: Boolean;
    { nothing in it moves anything outside, and nothing outside moves it }
    function ShouldApplyLayoutContainment: Boolean;
    { it is as large as if it were empty }
    function ShouldApplySizeContainment: Boolean;
    function ShouldApplyInlineSizeContainment: Boolean;
    function ShouldApplyBlockSizeContainment: Boolean;

    { may a child with this style be in it? }
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; virtual;
    { puts it in, perhaps into an anonymous box that is made for it. Before is a child of this one, or nil for the
      end }
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); virtual;
    { without any of that }
    procedure InsertChild(Child, Before: TLayoutObject);
    procedure RemoveChild(Child: TLayoutObject);
    { Out of the tree of before, which nobody needs any more, to be put into the next one as it is, with its layout }
    procedure KeepForNextTree;
    { is it in the tree that its page has now? }
    function IsOfThisTree: Boolean;
    { the same, and it was in the one before as well }
    function WasKept: Boolean; inline;

    { the one after it when walking from above to below, but not out of StayWithin }
    function NextInPreOrder(StayWithin: TLayoutObject = nil): TLayoutObject;
    function NextInPreOrderAfterChildren(StayWithin: TLayoutObject = nil): TLayoutObject;
    function PreviousInPreOrder: TLayoutObject;
    { the block that it is laid out in. For one with position: absolute it is that which it is placed against }
    function ContainingBlock: TLayoutBlock;
    { as before, but it may be an inline }
    function Container: TLayoutObject;
    { itself, or the nearest one around it that is a box }
    function EnclosingBox: TLayoutBox;

    { with what ::first-line says. The usual style if it says nothing }
    function FirstLineStyle: TComputedStyle;
    function StyleFor(IsFirstLine: Boolean): TComputedStyle; inline;

    property Node: TNode read FNode;
    property PseudoId: TPseudoId read FPseudoId;
    property Style: TComputedStyle read FStyle;
    property View: TLayoutView read FView;
    property Parent: TLayoutObject read FParent;
    property PreviousSibling: TLayoutObject read FPrevious;
    property NextSibling: TLayoutObject read FNext;
    property FirstChild: TLayoutObject read FFirstChild;
    property LastChild: TLayoutObject read FLastChild;
    property IsInline: Boolean read FIsInline;
    property IsFloating: Boolean read FIsFloating;
    property IsOutOfFlow: Boolean read FIsOutOfFlow;
    { it has only inlines, or floats and such in between; otherwise only blocks }
    property ChildrenInline: Boolean read FChildrenInline;
    { overflow is something other than visible }
    property HasNonVisibleOverflow: Boolean read FHasNonVisibleOverflow;
    { it has a background, a border or the like, so there is something to paint }
    property HasBoxDecorationBackground: Boolean read FHasBoxDecorationBackground;
    { are those with position: absolute or fixed that are in it placed against it? }
    property CanContainAbsolute: Boolean read FCanContainAbsolute;
    property CanContainFixed: Boolean read FCanContainFixed;
  end;
  TLayoutObjectClass = class of TLayoutObject;

  { --- text --- }

  TLayoutText = class(TLayoutObject)
  private
    { as it is in the page, and as it is shown }
    FOriginalText, FText: UnicodeString;
    { so that capitalize knows whether a word goes on }
    function PreviousCharacter: WideChar;
    { works out the text that is shown }
    procedure Transform;
  protected
    procedure UpdateFromStyle; override;
  public
    { of this whole object }
    procedure SetText(const AText: UnicodeString);
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
    { as text-transform says. Previous is the character before AText }
    class function TransformText(AStyle: TComputedStyle; const AText: UnicodeString; Previous: WideChar): UnicodeString;
      static;
    { of the page }
    property OriginalText: UnicodeString read FOriginalText;
    { after text-transform and -webkit-text-security }
    property Text: UnicodeString read FText;
  end;

  { of a br: a line feed }
  TLayoutBR = class(TLayoutText)
  public
    constructor Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId = kPseudoIdNone); override;
  end;

  { of a wbr }
  TLayoutWordBreak = class(TLayoutText)
  end;

  { a part of a text, or one that comes from the property content }
  TLayoutTextFragment = class(TLayoutText)
  private
    { the text that it is a part of }
    FCompleteText: UnicodeString;
    FStart: SizeInt;
  public
    { not empty if it is a counter that is drawn as such a triangle }
    SymbolName: UnicodeString;
    procedure SetFragment(const Complete: UnicodeString; AStart, ALength: SizeInt);
    property CompleteText: UnicodeString read FCompleteText;
    property Start: SizeInt read FStart;
  end;

  { --- inlines --- }

  TLayoutInline = class(TLayoutObject)
  private
    { blocks in an inline go into a box of their own }
    function AnonymousContainerForBlocks: TLayoutBlockFlow;
  protected
    procedure UpdateFromStyle; override;
  public
    { it is drawn or moves others, so it needs a box in the lines. Others have only their content. Known once the
      lines of
      its block are laid out }
    ShouldCreateBoxFragment: Boolean;
    constructor Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId = kPseudoIdNone); override;
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
  end;

  { of open-quote and close-quote }
  TLayoutQuote = class(TLayoutInline)
  end;

  { --- boxes --- }

  TLayoutBox = class(TLayoutObject)
  protected
    procedure UpdateFromStyle; override;
    function RespectsCSSOverflow: Boolean; override;
  public
    { its floats and margins stay within }
    function CreatesNewFormattingContext: Boolean; virtual;
    function IsEligibleForContainment: Boolean; override;
    function IsEligibleForSizeContainment: Boolean; override;
    { are its lines from above to below, and its container's not, or the other way round? }
    function IsWritingModeRoot: Boolean;
    function IsScrollContainer: Boolean;
  end;

  TLayoutBlock = class(TLayoutBox)
  private
    { for inlines between blocks }
    function AnonymousBlock: TLayoutBlockFlow;
    { the block whose first line begins with that of this one }
    function FirstLineStyleParentBlock: TLayoutBlock;
  public
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
    { has it the height of a line even if there is nothing in it, as where one can write? }
    function HasLineIfEmpty: Boolean;
  end;

  TLayoutBlockFlow = class(TLayoutBlock)
  private
    { it had only inlines, and now a block comes }
    procedure MakeChildrenNonInline(InsertionPoint: TLayoutObject);
  public
    { what is in its lines, once it is known }
    InlineData: TGarbageCollected;
    constructor Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId = kPseudoIdNone); override;
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
    procedure Trace(Visitor: TVisitor); override;
    function CreatesNewFormattingContext: Boolean; override;
    { does text that is too long end with an ellipsis? }
    function ShouldTruncateOverflowingText: Boolean;
    { the box of ::first-letter with initial-letter }
    function IsInitialLetterBox: Boolean;
    { an anonymous block has it only if it is at the beginning }
    function CanContainFirstFormattedLine: Boolean;
    { the first one below that has lines and to which that of this one belongs }
    function NearestInnerBlockWithFirstLine: TLayoutBlockFlow;
  end;

  { all but the legend goes into an anonymous box, since what is below the legend is laid out as display says }
  TLayoutFieldset = class(TLayoutBlockFlow)
  { what the inner box takes over from the style of the fieldset }
  private
    function ContentStyle(ADisplay: TDisplay): TComputedStyle;
  protected
    procedure UpdateFromStyle; override;
    function RespectsCSSOverflow: Boolean; override;
  public
    constructor Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId = kPseudoIdNone); override;
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
    function CreatesNewFormattingContext: Boolean; override;
    { nil if it has none }
    function Legend: TLayoutBox;
    { the box with all the rest }
    function Content: TLayoutBlock;
  end;

  { an input or textarea to write in }
  TLayoutTextControl = class abstract(TLayoutBlockFlow)
  public
    function CreatesNewFormattingContext: Boolean; override;
  end;

  { an input with one line }
  TLayoutTextControlSingleLine = class(TLayoutTextControl)
  protected
    function RespectsCSSOverflow: Boolean; override;
  end;

  TLayoutTextControlMultiLine = class(TLayoutTextControl)
  end;

  { of the text in there. Each line of a textarea is a block of its own }
  TLayoutTextControlInnerEditor = class(TLayoutBlockFlow)
  private
    function IsMultiLine: Boolean;
  public
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
  end;

  { th and td, and whatever says display: table-cell }
  TLayoutTableCell = class(TLayoutBlockFlow)
  public
    function CreatesNewFormattingContext: Boolean; override;
    function ColSpan: LongInt;
    { 0 is for all that follow }
    function RowSpan: LongInt;
  end;

  TLayoutTableCaption = class(TLayoutBlockFlow)
  public
    function CreatesNewFormattingContext: Boolean; override;
  end;

  { the parts of a table wrap what does not belong there }
  TLayoutTableBox = class abstract(TLayoutBlock)
  protected
    function RespectsCSSOverflow: Boolean; override;
    { what may be in this part as it is }
    function CanBeDirectChild(Child: TLayoutObject): Boolean; virtual; abstract;
    { the part that has to be around everything else }
    function NewPart: TLayoutObject; virtual; abstract;
  public
    procedure AddChild(Child: TLayoutObject; Before: TLayoutObject = nil); override;
  end;

  TLayoutTable = class(TLayoutTableBox)
  protected
    function CanBeDirectChild(Child: TLayoutObject): Boolean; override;
    function NewPart: TLayoutObject; override;
  public
    { its borders and columns, once they are known }
    Grid: TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TLayoutTableSection = class(TLayoutTableBox)
  protected
    function CanBeDirectChild(Child: TLayoutObject): Boolean; override;
    function NewPart: TLayoutObject; override;
  end;

  TLayoutTableRow = class(TLayoutTableBox)
  protected
    function CanBeDirectChild(Child: TLayoutObject): Boolean; override;
    function NewPart: TLayoutObject; override;
  end;

  { a column or a group of them }
  TLayoutTableColumn = class(TLayoutBox)
  protected
    function RespectsCSSOverflow: Boolean; override;
  public
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
    { colgroup and not col }
    function IsColumnGroup: Boolean;
    { how many columns it is for }
    function Span: LongInt;
  end;

  { of -webkit-box too }
  TLayoutFlexibleBox = class(TLayoutBlock)
  end;

  TLayoutGrid = class(TLayoutBlock)
  public
    { where its items go, once that is known }
    Cache: TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { a box with something from outside in it }
  TLayoutReplaced = class(TLayoutBox)
  public
    { what it has by itself, in pixels of the page. A ratio may be there without sizes }
    HasNaturalWidth, HasNaturalHeight: Boolean;
    NaturalWidth, NaturalHeight: Single;
    NaturalRatioWidth, NaturalRatioHeight: Single;
    { a TEmbeddedPage, if it shows one }
    Page: TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
  end;

  { img, and pictures from CSS }
  TLayoutImage = class(TLayoutReplaced)
  public
    { of the property content or list-style-image; nil for that of its element }
    Source: TCSSValue;
    { nil if it is made, such as a gradient }
    Image: TImageResource;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { a film or a sound. What it consists of is only what the browser put there, and all of that is as large as it is.
    Image is what is seen as long as a film does not play }
  TLayoutMedia = class(TLayoutImage)
  public
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
  end;

  { an svg within a page of HTML }
  TLayoutSVGRoot = class(TLayoutReplaced)
  public
    { as large as this without padding and borders, whatever it says, if it is a picture. Empty otherwise }
    ContainerSize: TPhysicalSize;
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
  end;

  { all that is in an svg, but for texts and what follows. SVG says what it is }
  TLayoutSVGObject = class(TLayoutObject)
  protected
    procedure UpdateFromStyle; override;
  public
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
  end;

  { has HTML in it }
  TLayoutSVGForeignObject = class(TLayoutBlockFlow)
  protected
    procedure UpdateFromStyle; override;
  public
    function CreatesNewFormattingContext: Boolean; override;
  end;

  { a text, with letters and more inlines in it }
  TLayoutSVGText = class(TLayoutBlockFlow)
  protected
    procedure UpdateFromStyle; override;
    function RespectsCSSOverflow: Boolean; override;
  public
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
    function CreatesNewFormattingContext: Boolean; override;
  end;

  { a tspan or textPath, or an a in a text }
  TLayoutSVGInline = class(TLayoutInline)
  protected
    procedure UpdateFromStyle; override;
  public
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
  end;

  { asks for a style again, now with another one to inherit from }
  TInheritingStyle = function(Element: TElement; PseudoId: TPseudoId; Parent: TComputedStyle): TComputedStyle of object;

  { the whole page }
  TLayoutView = class(TLayoutBlockFlow)
  { the page that it is made from }
  private
    FDocument: TDocument;
    FInitialStyle: TComputedStyle;
    FViewportElement: TElement;
    { goes up by one with each tree that is made for the page. From 1 }
    FTreeNumber: LongWord;
  protected
    procedure UpdateFromStyle; override;
  public
    { for what is in a first line; and is there anything to ask for? }
    OnFirstLineStyle: TInheritingStyle;
    UsesFirstLineRules: Boolean;
    BaseUrl: TGURL;
    { of a file of SVG, for what is in there }
    OnViewOfFile: TViewOfFile;
    { called each time that something of such a file is asked for, so that it is ready to be painted }
    OnFileNeeded: TOnFileNeeded;
    { as long as this one is needed, these are }
    Kept: TVector<TGarbageCollected>;
    WindowWidth, WindowHeight: LongInt;
    { it is a picture, and has no white paper behind it }
    IsTransparent: Boolean;
    { the root or the body, whose background is drawn all over the window instead of in its box }
    BackgroundSource: TLayoutObject;
    { AInitialStyle: with every property at its initial value }
    constructor CreateFor(ADocument: TDocument; AInitialStyle: TComputedStyle);
    { Empties it, so that the next tree can be made in it. Boxes of the old one can come back into it, as they know
      their view }
    procedure BeginNextTree;
    procedure Trace(Visitor: TVisitor); override;
    function IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean; override;
    function CreatesNewFormattingContext: Boolean; override;
    { what is inherited from Parent, and nothing else }
    function AnonymousStyle(AParent: TComputedStyle; ADisplay: TDisplay): TComputedStyle;
    property Document: TDocument read FDocument;
    property InitialStyle: TComputedStyle read FInitialStyle;
    { the root or the body, whose overflow is that of the window }
    property ViewportElement: TElement read FViewportElement write FViewportElement;
  end;

{ nil if it has none }
function LayoutObjectOf(Node: TNode): TLayoutObject; inline;

implementation

uses
  base.strings.string_view, icu.casemap, icu.ucase, icu.brkiter, blink.atomic_string, blink.qualified_name,
  blink.css_value_keywords, blink.css_property_names, blink.layout_locale, blink.character_break_iterator,
  blink.html_parser_idioms, blink.style_alignment, blink.form_state;

type
  Kw = TCSSValueID;

function LayoutObjectOf(Node: TNode): TLayoutObject;
begin
  { the node knows it, but not its class }
  Result := TLayoutObject(Node.LayoutObject);
end;

{ TListItemData }

procedure TListItemData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Marker);
end;

{ TMarkerData }

procedure TMarkerData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(ListItem);
end;

{ TLayoutObject }

constructor TLayoutObject.Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId);
begin
  FView := AView;
  FNode := ANode;
  FPseudoId := APseudoId;
  FMadeFor := AView.FTreeNumber;
end;

procedure TLayoutObject.Trace(Visitor: TVisitor);
var Child: TLayoutObject;
begin
  Visitor.Trace(FNode);
  Visitor.Trace(SVG);
  Visitor.Trace(FStyle);
  Visitor.Trace(FFirstLineStyle);
  Visitor.Trace(FView);
  Visitor.Trace(FParent);
  Visitor.Trace(ListItem);
  Visitor.Trace(Marker);
  Visitor.Trace(LayoutData);
  { a child holds its brothers only through this }
  Child := FFirstChild;
  while Child <> nil do
  begin
    Visitor.Trace(Child);
    Child := Child.FNext;
  end;
end;

procedure TLayoutObject.SetStyle(AStyle: TComputedStyle);
begin
  { all that is read from the style is read again }
  FStyle := AStyle;
  FHasFirstLineStyle := False;
  UpdateFromStyle;
end;

procedure TLayoutObject.UpdateFromStyle;

  { the box all but the legend is in }
  function IsContentOfFieldset: Boolean;
  begin
    Result := IsAnonymous and (FParent <> nil) and FParent.IsFieldset;
  end;

  { is it what position: fixed in it is placed against? Usually only the window is }
  function IsFixedContainer: Boolean;
  begin
    if Self = FView then Exit(True);
    { a filter makes a picture of all that is in it, so nothing can stay with the window }
    if not IsDocumentElement and (Style.HasFilter or Style.HasBackdropFilter) then Exit(True);
    if (Self is TLayoutTextControl) or IsContentOfFieldset and FParent.FCanContainFixed then Exit(True);
    if IsBox and Style.HasTransformRelatedProperty then Exit(True);
    { contain, and the promise of it }
    Result := IsEligibleForContainment and (Style.ContainsPaint or Style.ContainsLayout or
      Style.HasWillChange('contain'));
  end;

begin
  { the part that is the same for all kinds }
  FIsInline := Style.IsDisplayInline;
  { a text has no box }
  if IsText then Exit;
  FIsOutOfFlow := Style.HasOutOfFlowPosition;
  FHasBoxDecorationBackground := Style.HasBoxDecorationBackground;
  FCanContainFixed := IsFixedContainer;
  { any position but static is enough for position: absolute }
  FCanContainAbsolute := FCanContainFixed or (Style.Position <> Kw.kStatic) or Style.HasWillChange('position') or
    IsContentOfFieldset and FParent.FCanContainAbsolute;
end;

function TLayoutObject.RespectsCSSOverflow: Boolean;
begin
  Result := False;
end;

function TLayoutObject.Name: UnicodeString;
begin
  { without the T that every class in Pascal begins with }
  Result := UnicodeString(Copy(ClassName, 2, 255));
end;

function TLayoutObject.IsText: Boolean;
begin
  Result := Self is TLayoutText;
end;

function TLayoutObject.IsBox: Boolean;
begin
  Result := Self is TLayoutBox;
end;

function TLayoutObject.IsLayoutInline: Boolean;
begin
  Result := Self is TLayoutInline;
end;

function TLayoutObject.IsLayoutBlock: Boolean;
begin
  Result := Self is TLayoutBlock;
end;

function TLayoutObject.IsLayoutBlockFlow: Boolean;
begin
  Result := Self is TLayoutBlockFlow;
end;

function TLayoutObject.IsAnonymous: Boolean;
begin
  Result := FNode = nil;
end;

function TLayoutObject.IsPseudoElement: Boolean;
begin
  Result := FPseudoId <> kPseudoIdNone;
end;

function TLayoutObject.IsDocumentElement: Boolean;
begin
  Result := (FNode <> nil) and (FPseudoId = kPseudoIdNone) and (FNode = FView.Document.DocumentElement);
end;

function TLayoutObject.IsBody: Boolean;
begin
  Result := (Element <> nil) and (FPseudoId = kPseudoIdNone) and (Element.HTMLTag = kBodyTag);
end;

function TLayoutObject.Element: TElement;
begin
  if (FNode <> nil) and FNode.IsElementNode then Result := TElement(FNode) else Result := nil;
end;

function TLayoutObject.IsAnonymousBlockFlow: Boolean;
begin
  { a table cell has another display, and an outside marker or such is not anonymous }
  Result := IsAnonymous and (Style.Display = TDisplay.kBlock) and IsLayoutBlockFlow and
    (Style.StyleType = kPseudoIdNone) and not IsListMarker and (Self <> FView);
end;

function TLayoutObject.IsBlockInInline: Boolean;
begin
  Result := (FNode = nil) and not FIsInline and IsLayoutBlockFlow and (FParent <> nil) and FParent.IsLayoutInline and
    not IsFloatingOrOutOfFlow;
end;

function TLayoutObject.IsSVGText: Boolean;
begin
  Result := (SVG <> nil) and (SVG.Kind = TSVGKind.kText);
end;

function TLayoutObject.FontOf(AStyle: TComputedStyle): TFont;
begin
  { a text in an svg is laid out in the size that it has on the screen, and drawn smaller again }
  if (SVG <> nil) and (SVG.ScaledFont <> nil) then
    Result := SVG.ScaledFont
  else
    Result := AStyle.Font;
end;

function TLayoutObject.IsAtomicInline: Boolean;
begin
  Result := FIsInline and IsBox;
end;

function TLayoutObject.IsFloatingOrOutOfFlow: Boolean;
begin
  Result := FIsFloating or FIsOutOfFlow;
end;

function TLayoutObject.IsListMarker: Boolean;
begin
  Result := Marker <> nil;
end;

function TLayoutObject.IsOutsideListMarker: Boolean;
begin
  Result := (Marker <> nil) and IsBox;
end;

function TLayoutObject.IsInsideListMarker: Boolean;
begin
  Result := (Marker <> nil) and not IsBox;
end;

function TLayoutObject.IsTable: Boolean;
begin
  Result := Self is TLayoutTable;
end;

function TLayoutObject.IsTableCaption: Boolean;
begin
  Result := Self is TLayoutTableCaption;
end;

function TLayoutObject.IsTableSection: Boolean;
begin
  Result := Self is TLayoutTableSection;
end;

function TLayoutObject.IsTableRow: Boolean;
begin
  Result := Self is TLayoutTableRow;
end;

function TLayoutObject.IsTableCell: Boolean;
begin
  Result := Self is TLayoutTableCell;
end;

function TLayoutObject.IsTableColumn: Boolean;
begin
  Result := Self is TLayoutTableColumn;
end;

function TLayoutObject.IsTablePart: Boolean;
begin
  Result := IsTableCell or IsTableColumn or IsTableCaption or IsTableRow or IsTableSection;
end;

function TLayoutObject.IsFlexibleBox: Boolean;
begin
  Result := Self is TLayoutFlexibleBox;
end;

function TLayoutObject.IsGrid: Boolean;
begin
  Result := Self is TLayoutGrid;
end;

function TLayoutObject.IsFieldset: Boolean;
begin
  Result := Self is TLayoutFieldset;
end;

function TLayoutObject.IsRenderedLegendCandidate: Boolean;
begin
  { a legend counts if it is neither placed nor floats }
  Result := not FIsOutOfFlow and (FPseudoId = kPseudoIdNone) and (Element <> nil) and
    (Element.HTMLTag = kLegendTag) and not Style.IsFloating;
end;

function TLayoutObject.IsRenderedLegend: Boolean;
begin
  Result := IsRenderedLegendCandidate and (FParent <> nil) and FParent.IsFieldset and
    (TLayoutFieldset(FParent).Legend = Self);
end;

function TLayoutObject.IsSemiReplaced: Boolean;
begin
  Result := (Element <> nil) and (FPseudoId = kPseudoIdNone) and ((Element.HTMLTag = kImgTag) or
    IsFormControl(Element) and (Element.HTMLTag <> kFieldsetTag));
end;

function TLayoutObject.IsReplaced: Boolean;
begin
  Result := Self is TLayoutReplaced;
end;

function TLayoutObject.IsBR: Boolean;
begin
  Result := Self is TLayoutBR;
end;

function TLayoutObject.IsRelativelyPositioned: Boolean;
begin
  Result := not IsText and Style.HasInFlowPosition;
end;

function TLayoutObject.BehavesLikeBlockContainer: Boolean;
begin
  Result := IsLayoutBlockFlow and IsDisplayBlockContainer(Style.Display);
end;

function TLayoutObject.IsEligibleForContainment: Boolean;
begin
  Result := False;
end;

function TLayoutObject.IsEligibleForSizeContainment: Boolean;
begin
  Result := False;
end;

function TLayoutObject.ShouldApplyPaintContainment: Boolean;
begin
  Result := IsEligibleForContainment and Style.ContainsPaint;
end;

function TLayoutObject.ShouldApplyLayoutContainment: Boolean;
begin
  Result := IsEligibleForContainment and Style.ContainsLayout;
end;

function TLayoutObject.ShouldApplySizeContainment: Boolean;
begin
  Result := IsEligibleForSizeContainment and Style.ContainsSize;
end;

function TLayoutObject.ShouldApplyInlineSizeContainment: Boolean;
begin
  Result := IsEligibleForSizeContainment and Style.ContainsInlineSize;
end;

function TLayoutObject.ShouldApplyBlockSizeContainment: Boolean;
begin
  Result := IsEligibleForSizeContainment and Style.ContainsBlockSize;
end;

{ --- children }

function TLayoutObject.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := True;
end;

procedure TLayoutObject.InsertChild(Child, Before: TLayoutObject);
begin
  { it must not be in another place yet }
  Assert(Child.FParent = nil);
  Assert((Before = nil) or (Before.FParent = Self));
  Child.FParent := Self;
  Child.FNext := Before;
  { the four links around the new child }
  if Before <> nil then
  begin
    Child.FPrevious := Before.FPrevious;
    Before.FPrevious := Child;
  end
  else
  begin
    Child.FPrevious := FLastChild;
    FLastChild := Child;
  end;
  if Child.FPrevious <> nil then Child.FPrevious.FNext := Child else FFirstChild := Child;
end;

{ it is not freed. The collector does that if nobody needs it }
procedure TLayoutObject.RemoveChild(Child: TLayoutObject);
begin
  Assert(Child.FParent = Self);
  if Child.FPrevious <> nil then Child.FPrevious.FNext := Child.FNext else FFirstChild := Child.FNext;
  if Child.FNext <> nil then Child.FNext.FPrevious := Child.FPrevious else FLastChild := Child.FPrevious;
  Child.FParent := nil;
  Child.FPrevious := nil;
  Child.FNext := nil;
end;

{ Its old parent and brothers still point here, but they go. }
procedure TLayoutObject.KeepForNextTree;
begin
  FParent := nil;
  FPrevious := nil;
  FNext := nil;
  FKeptFor := FView.FTreeNumber;
end;

{ If it is not known of the box itself, it may be in one that was kept, which is all that knows it. }
function TLayoutObject.IsOfThisTree: Boolean;
var
  Box: TLayoutObject;
begin
  Box := Self;
  while (Box <> nil) and (Box.FMadeFor <> FView.FTreeNumber) and (Box.FKeptFor <> FView.FTreeNumber) do
    Box := Box.FParent;
  Result := Box <> nil;
end;

function TLayoutObject.WasKept: Boolean;
begin
  Result := FKeptFor = FView.FTreeNumber;
end;

{ from First up to Last, which stays }
procedure TLayoutObject.MoveChildrenTo(Target, First, Last: TLayoutObject);
var Next: TLayoutObject;
begin
  { one after the other, so that every link is right at each step }
  while First <> Last do
  begin
    Next := First.FNext;
    RemoveChild(First);
    Target.InsertChild(First, nil);
    First := Next;
  end;
end;

function TLayoutObject.RequiresAnonymousTableWrappers(Child: TLayoutObject): Boolean;
begin
  { columns are straight in the table, or in a group }
  if Child.IsTableColumn then
    Exit(not IsTable and not ((Child.Style.Display = TDisplay.kTableColumn) and IsTableColumn));
  if Child.IsTableCaption or Child.IsTableSection then Exit(not IsTable);
  if Child.IsTableRow then Exit(not IsTableSection);
  Result := Child.IsTableCell and not IsTableRow;
end;

procedure TLayoutObject.AddChild(Child, Before: TLayoutObject);
begin
  AddWrappedChild(Child, Before);
end;

procedure TLayoutObject.AddWrappedChild(Child, Before: TLayoutObject);
var
  After, Table: TLayoutObject;
  Display: TDisplay;
begin
  if RequiresAnonymousTableWrappers(Child) then
  begin
    { cells that follow each other share one table }
    if Before <> nil then After := Before.FPrevious else After := FLastChild;
    if (After <> nil) and After.IsAnonymous and After.IsTable then Table := After
    else
    begin
      { the style of that table has nothing but what is inherited }
      Table := TLayoutTable.Create(FView, nil);
      if IsLayoutInline then Display := TDisplay.kInlineTable else Display := TDisplay.kTable;
      Table.SetStyle(FView.AnonymousStyle(Style, Display));
      InsertChild(Table, Before);
    end;
    { the table makes the row and the section, if they are missing }
    Table.AddChild(Child);
  end
  else InsertChild(Child, Before);
  { what the first letter of a word is depends on the text before }
  if Child.IsText and Child.Style.HasTextTransform(Kw.kCapitalize) then TLayoutText(Child).Transform;
end;

{ --- walking }

function TLayoutObject.NextInPreOrder(StayWithin: TLayoutObject): TLayoutObject;
begin
  if FFirstChild <> nil then Result := FFirstChild else Result := NextInPreOrderAfterChildren(StayWithin);
end;

function TLayoutObject.NextInPreOrderAfterChildren(StayWithin: TLayoutObject): TLayoutObject;
var Current: TLayoutObject;
begin
  { up, until there is one to the right }
  Current := Self;
  while Current <> StayWithin do
  begin
    if Current.FNext <> nil then Exit(Current.FNext);
    Current := Current.FParent;
    if Current = nil then Break;
  end;
  Result := nil;
end;

{ the last one deep in the brother before it }
function TLayoutObject.PreviousInPreOrder: TLayoutObject;
begin
  Result := FPrevious;
  if Result = nil then Exit(FParent);
  while Result.FLastChild <> nil do Result := Result.FLastChild;
end;

function TLayoutObject.Container: TLayoutObject;
var IsFixed: Boolean;
begin
  { the parent, unless it is placed }
  Result := FParent;
  if IsText or not FIsOutOfFlow then Exit;
  IsFixed := Style.Position = Kw.kFixed;
  { goes up to one that can hold it }
  while Result <> nil do
  begin
    if IsFixed and Result.FCanContainFixed or not IsFixed and Result.FCanContainAbsolute then Exit;
    Result := Result.FParent;
  end;
end;

function TLayoutObject.ContainingBlock: TLayoutBlock;
var Current: TLayoutObject;
begin
  Current := Container;
  { an anonymous block is not one that boxes are placed against }
  while (Current <> nil) and (not Current.IsLayoutBlock or not IsText and FIsOutOfFlow and Current.IsAnonymousBlockFlow)
    do Current := Current.FParent;
  Result := TLayoutBlock(Current);
end;

function TLayoutObject.EnclosingBox: TLayoutBox;
var Current: TLayoutObject;
begin
  Current := Self;
  while (Current <> nil) and not Current.IsBox do Current := Current.FParent;
  Result := TLayoutBox(Current);
end;

{ --- the first line }

{ nil if it is not another one }
function TLayoutObject.ComputeFirstLineStyle: TComputedStyle;

  { kept if it was worked out before }
  function OwnFirstLine(Which: TLayoutObject): TComputedStyle;
  begin
    if Which.FHasFirstLineStyle then Result := Which.FFirstLineStyle else Result := Which.ComputeFirstLineStyle;
  end;

var
  Block: TLayoutBlock;
  Above: TComputedStyle;
begin
  { a text is written in the style of what it is in }
  if IsText then
  begin
    if FParent = nil then Exit(nil);
    Exit(OwnFirstLine(FParent));
  end;
  Result := nil;
  if Style.StyleType = kPseudoIdMarker then { it stays as it is }
  else if BehavesLikeBlockContainer then
  begin
    Block := TLayoutBlock(Self);
    while (Block <> nil) and (Result = nil) do
    begin
      if (kPseudoIdFirstLine in Block.Style.PseudoElementStyles) and (Block.Element <> nil) and
        not Block.IsPseudoElement then
        Result := FView.OnFirstLineStyle(Block.Element, kPseudoIdFirstLine, Style);
      Block := Block.FirstLineStyleParentBlock;
    end;
  end
  else if Self is TLayoutQuote then Result := OwnFirstLine(FParent)
  { an inline inherits from the first line, and then its own rules come }
  else if IsLayoutInline and not IsAnonymous and (FPseudoId <> kPseudoIdFirstLetter) and (FParent <> nil) then
  begin
    Above := OwnFirstLine(FParent);
    if Above <> nil then Result := FView.OnFirstLineStyle(Element, FPseudoId, Above);
  end;
  FFirstLineStyle := Result;
  { also if there is none, so as not to ask again }
  FHasFirstLineStyle := True;
end;

function TLayoutObject.FirstLineStyle: TComputedStyle;
begin
  Result := nil;
  { most pages say nothing of first lines, so this is quick }
  if FView.UsesFirstLineRules then
    if FHasFirstLineStyle then Result := FFirstLineStyle else Result := ComputeFirstLineStyle;
  if Result = nil then Result := Style;
end;

function TLayoutObject.StyleFor(IsFirstLine: Boolean): TComputedStyle;
begin
  if IsFirstLine then Result := FirstLineStyle else Result := FStyle;
end;

{ --- TLayoutText --- }

procedure TLayoutText.UpdateFromStyle;
begin
  inherited;
  FIsInline := True;
  Transform;
end;

procedure TLayoutText.SetText(const AText: UnicodeString);
begin
  FOriginalText := AText;
  if Style <> nil then Transform;
end;

procedure TLayoutText.AddChild(Child, Before: TLayoutObject);
begin
  Assert(False, 'a text has no children');
end;

{ in the text before this one }
function TLayoutText.PreviousCharacter: WideChar;
var Before: TLayoutObject;
begin
  { goes back over inlines and empty texts to the nearest letter }
  Before := PreviousInPreOrder;
  while (Before <> nil) and (Before.IsLayoutInline or Before.IsText and (TLayoutText(Before).Text = '')) do
    Before := Before.PreviousInPreOrder;
  Result := ' ';
  if (Before <> nil) and Before.IsText then
    Result := TLayoutText(Before).Text[Length(TLayoutText(Before).Text)];
end;

{ the first letter of each word large. A no-break space parts words here }
function Capitalize(const Text: UnicodeString; Previous: WideChar): UnicodeString;
var
  Spaced: UnicodeString;
  Words: TBreakIterator;
  I, Start, Finish: SizeInt;
  C: LongInt;
begin
  if Text = '' then Exit('');
  { the character before is put in front, so that a word that goes on is seen as one }
  Spaced := Previous + Text;
  for I := 1 to Length(Spaced) do
    if Spaced[I] = #$00A0 then Spaced[I] := ' ';
  Result := '';
  { the rules of Unicode for where words end }
  Words := TBreakIterator.Create(TBreakRules.Word);
  try
    Words.SetText(SV(Spaced));
    Start := Words.First;
    Finish := Words.Next;
    while Finish >= 0 do
    begin
      { Start is where the word begins, counted from 0. The first character is not part of the text }
      if Start > 0 then
      begin
        C := Ord(Spaced[Start + 1]);
        I := 1;
        { a letter that takes two code units }
        if (C >= $D800) and (C <= $DBFF) and (Start + 1 < Length(Spaced)) then
        begin
          C := $10000 + (C - $D800) shl 10 + (Ord(Spaced[Start + 2]) - $DC00);
          I := 2;
        end;
        { with the no-break spaces of the text }
        if Text[Start] = #$00A0 then Result := Result + #$00A0
        else
        begin
          { title case, which for a few letters is not the same as upper case }
          C := u_totitle(C);
          { back into one or two code units }
          if C < $10000 then Result := Result + WideChar(C)
          else Result := Result + WideChar($D7C0 + C shr 10) + WideChar($DC00 + C and $3FF);
        end;
        Result := Result + Copy(Text, Start + I, Finish - Start - I);
      end
      { all before the first word, without the character that was put in front }
      else Result := Result + Copy(Text, 1, Finish - 1);
      Start := Finish;
      Finish := Words.Next;
    end;
  finally
    Words.Free;
  end;
end;

{ many fonts do not have the capital letters that Georgian got in 2018 }
function WithoutNewGeorgianCapitals(const Text: UnicodeString): UnicodeString;
var I: SizeInt;
begin
  Result := Text;
  for I := 1 to Length(Result) do
    if (Ord(Result[I]) >= $1C90) and (Ord(Result[I]) <= $1CBF) then
      Result[I] := WideChar(Ord(Result[I]) - ($1C90 - $10D0));
end;

class function TLayoutText.TransformText(AStyle: TComputedStyle; const AText: UnicodeString; Previous: WideChar):
  UnicodeString;

  { in Turkish an i has a dot in upper case too, so the language matters }
  function LocaleOf: RawByteString;
  begin
    Result := '';
    if AStyle.Font.Description.Locale <> nil then
      Result := RawByteString(AStyle.Font.Description.Locale.LocaleString.Text);
  end;

begin
  Result := AText;
  if Result = '' then Exit;
  if AStyle.HasTextTransform(Kw.kCapitalize) then Result := Capitalize(Result, Previous)
  else if AStyle.HasTextTransform(Kw.kUppercase) then
    Result := WithoutNewGeorgianCapitals(CaseMapToUpper(LocaleOf, SV(Result)))
  else if AStyle.HasTextTransform(Kw.kLowercase) then Result := CaseMapToLower(LocaleOf, SV(Result));
end;

procedure TLayoutText.Transform;

  { one sign for each letter that is seen, as in a field for a password }
  procedure Mask(C: WideChar);
  var I: SizeInt;
  begin
    SetLength(FText, NumGraphemeClusters(SV(FText)));
    for I := 1 to Length(FText) do FText[I] := C;
  end;

var I: SizeInt;
begin
  { a word may have begun in the text before }
  FText := TransformText(Style, FOriginalText, PreviousCharacter);
  case Style.WebkitTextSecurity of
    Kw.kDisc: Mask(#$2022);
    Kw.kCircle: Mask(#$25E6);
    Kw.kSquare: Mask(#$25A0);
  end;
  { in an svg a line end is a space }
  if SVG <> nil then
    for I := 1 to Length(FText) do
      if (FText[I] = #9) or (FText[I] = #10) or (FText[I] = #13) then FText[I] := ' ';
end;

{ TLayoutBR }

constructor TLayoutBR.Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId);
begin
  inherited;
  { it is a line feed in the text of the block }
  FOriginalText := #10;
end;

{ TLayoutTextFragment }

procedure TLayoutTextFragment.SetFragment(const Complete: UnicodeString; AStart, ALength: SizeInt);
begin
  FCompleteText := Complete;
  FStart := AStart;
  SetText(Copy(Complete, AStart + 1, ALength));
end;

{ --- TLayoutInline --- }

constructor TLayoutInline.Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId);
begin
  inherited;
  FChildrenInline := True;
end;

{ an inline cannot be placed by hand. If it is, it has become a block }
procedure TLayoutInline.UpdateFromStyle;
begin
  inherited;
  FIsInline := True;
  FIsOutOfFlow := False;
end;

function TLayoutInline.AnonymousContainerForBlocks: TLayoutBlockFlow;
var NewStyle: TComputedStyle;
begin
  NewStyle := FView.AnonymousStyle(Style, TDisplay.kBlock);
  { the direction is that of the block, since a block in it stands like one of the block's }
  NewStyle.SetDirection(ContainingBlock.Style.Direction);
  Result := TLayoutBlockFlow.Create(FView, nil);
  Result.SetStyle(NewStyle);
end;

procedure TLayoutInline.AddChild(Child, Before: TLayoutObject);
var Box: TLayoutObject;
begin
  { those can stand in lines }
  if Child.IsInline or Child.IsFloatingOrOutOfFlow or Child.IsTablePart then
  begin
    inherited AddChild(Child, Before);
    Exit;
  end;
  { blocks one after the other share one box }
  if Before <> nil then Box := Before.FPrevious else Box := FLastChild;
  if (Box = nil) or not Box.IsBlockInInline then
  begin
    Box := AnonymousContainerForBlocks;
    InsertChild(Box, Before);
  end;
  Box.AddChild(Child);
end;

{ --- TLayoutBox --- }

procedure TLayoutBox.UpdateFromStyle;
begin
  inherited;
  { an item of a flex or grid box does not float }
  FIsFloating := not FIsOutOfFlow and Style.IsFloating and not Style.IsFlexOrGridItem;
  { overflow counts from here on }
  FHasNonVisibleOverflow := RespectsCSSOverflow and
    (not Style.IsOverflowVisibleAlongBothAxes or ShouldApplyPaintContainment);
  { the canvas behind the page is painted for these }
  if IsDocumentElement then FHasBoxDecorationBackground := True;
end;

function TLayoutBox.RespectsCSSOverflow: Boolean;
begin
  { what the body or the root says is for the window }
  Result := (FNode = nil) or IsPseudoElement or (FNode <> FView.ViewportElement);
end;

function TLayoutBox.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

{ the parts of a table cannot be cut off from each other }
function TLayoutBox.IsEligibleForContainment: Boolean;
begin
  Result := not IsTableRow and not IsTableSection;
end;

function TLayoutBox.IsEligibleForSizeContainment: Boolean;
begin
  Result := not IsTable and not IsTableSection and not IsTableRow and not IsTableCell;
end;

function TLayoutBox.IsWritingModeRoot: Boolean;
begin
  Result := (FParent = nil) or (FParent.Style.WritingMode <> Style.WritingMode);
end;

function TLayoutBox.IsScrollContainer: Boolean;
begin
  { what cannot be scrolled is cut off instead }
  Result := not IsReplaced and FHasNonVisibleOverflow and Style.IsScrollContainer;
end;

{ --- TLayoutBlock --- }

{ can one write in it, and not in what it is in? }
function IsRootEditableElement(Node: TNode): Boolean;

  function IsEditable(Node: TNode): Boolean;
  begin
    while Node <> nil do
    begin
      { contenteditable becomes a property of the style }
      if Node.IsElementNode and TElement(Node).IsHTMLElement and (TElement(Node).Style <> nil) then
        Exit(TComputedStyle(TElement(Node).Style).WebkitUserModify <> Kw.kReadOnly);
      Node := Node.ParentNode;
    end;
    Result := False;
  end;

begin
  { the outermost one: its parent is not editable }
  Result := (Node <> nil) and Node.IsElementNode and IsEditable(Node) and ((Node.ParentNode = nil) or
    not Node.ParentNode.IsElementNode or not IsEditable(Node.ParentNode) or
    (TElement(Node).HTMLTag = kBodyTag));
end;

function TLayoutBlock.HasLineIfEmpty: Boolean;
begin
  Result := (FirstLineStyle.InternalEmptyLineHeight = Kw.kFabricated) or IsRootEditableElement(Node);
end;

function TLayoutBlock.AnonymousBlock: TLayoutBlockFlow;
begin
  Result := TLayoutBlockFlow.Create(FView, nil);
  Result.SetStyle(FView.AnonymousStyle(Style, TDisplay.kBlock));
end;

procedure TLayoutBlock.AddChild(Child, Before: TLayoutObject);
var After: TLayoutObject;
begin
  { a block, which goes in as it is }
  if not Child.IsInline and not Child.IsTablePart then
  begin
    inherited AddChild(Child, Before);
    Exit;
  end;
  { inlines one after the other share one block }
  if Before <> nil then After := Before.FPrevious else After := FLastChild;
  if (After = nil) or not After.IsAnonymousBlockFlow then
  begin
    After := AnonymousBlock;
    InsertChild(After, Before);
  end;
  After.AddChild(Child);
end;

function TLayoutBlock.FirstLineStyleParentBlock: TLayoutBlock;
var First: TLayoutObject;
begin
  { only a block in the flow of its parent can begin with its parent's first line }
  if FIsInline or IsFloatingOrOutOfFlow or (FParent = nil) or not FParent.BehavesLikeBlockContainer then Exit(nil);
  First := FParent.FFirstChild;
  while First.IsFloatingOrOutOfFlow or First.IsListMarker do First := First.FNext;
  if First = Self then Result := TLayoutBlock(FParent) else Result := nil;
end;

{ --- TLayoutBlockFlow --- }

constructor TLayoutBlockFlow.Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId);
begin
  inherited;
  FChildrenInline := True;
end;

{ Before InsertionPoint comes a block: puts each run of inlines into an anonymous one }
procedure TLayoutBlockFlow.MakeChildrenNonInline(InsertionPoint: TLayoutObject);

  { with floats and such in between, but at least one inline }
  function FindRun(Current: TLayoutObject; out First, Last: TLayoutObject): Boolean;
  var SawInline: Boolean;
  begin
    { a marker beside the text does not count }
    if (Current <> nil) and Current.IsOutsideListMarker then Current := Current.FNext;
    { a run with only floats is left as it is }
    repeat
      while (Current <> nil) and not (Current.FIsInline or Current.IsFloatingOrOutOfFlow) do Current := Current.FNext;
      First := Current;
      Last := Current;
      if Current = nil then Exit(False);
      SawInline := Current.FIsInline;
      Current := Current.FNext;
      { goes on to the next block, or to where the new one comes }
      while (Current <> nil) and (Current.FIsInline or Current.IsFloatingOrOutOfFlow) and (Current <> InsertionPoint) do
      begin
        Last := Current;
        SawInline := SawInline or Current.FIsInline;
        Current := Current.FNext;
      end;
    until SawInline;
    Result := True;
  end;

var
  Child, First, Last: TLayoutObject;
  Block: TLayoutBlockFlow;
begin
  FChildrenInline := False;
  Child := FFirstChild;
  while (Child <> nil) and FindRun(Child, First, Last) do
  begin
    { the run is moved into a new block, in its place }
    Child := Last.FNext;
    Block := AnonymousBlock;
    InsertChild(Block, First);
    MoveChildrenTo(Block, First, Child);
  end;
end;

procedure TLayoutBlockFlow.AddChild(Child, Before: TLayoutObject);

  { floats beside a run belong to its lines, so they move in with it }
  procedure TakeFloatsBefore(Block: TLayoutObject);
  var First: TLayoutObject;
  begin
    First := Block;
    while (First.FPrevious <> nil) and First.FPrevious.IsFloatingOrOutOfFlow do First := First.FPrevious;
    MoveChildrenTo(Block, First, Block);
  end;

  procedure TakeFloatsAfter(Block: TLayoutObject);
  var Last: TLayoutObject;
  begin
    Last := Block.FNext;
    while (Last <> nil) and Last.IsFloatingOrOutOfFlow do Last := Last.FNext;
    MoveChildrenTo(Block, Block.FNext, Last);
  end;

var
  IsBlockLevel, MadeNonInline: Boolean;
  After, Block, Above, Next: TLayoutObject;
begin
  { floats and placed boxes fit among inlines and among blocks }
  IsBlockLevel := not Child.IsInline and not Child.IsFloatingOrOutOfFlow;
  MadeNonInline := False;
  { the first block among inlines: they have to move into blocks }
  if FChildrenInline then
  begin
    if IsBlockLevel then
    begin
      MakeChildrenNonInline(Before);
      MadeNonInline := True;
      { the one that it should be before has been moved into a new block }
      if (Before <> nil) and (Before.FParent <> Self) then Before := Before.FParent;
    end;
  end
  { an inline among blocks: goes into the anonymous block before it, or into a new one }
  else if not IsBlockLevel then
  begin
    if Before <> nil then After := Before.FPrevious else After := FLastChild;
    if (After <> nil) and After.IsAnonymousBlockFlow then
    begin
      After.AddChild(Child);
      Exit;
    end;
    if Child.IsInline and not Child.IsOutsideListMarker then
    begin
      Block := AnonymousBlock;
      InsertChild(Block, Before);
      TakeFloatsBefore(Block);
      Block.AddChild(Child);
      TakeFloatsAfter(Block);
      Exit;
    end;
  end;
  { not that of TLayoutBlock, which has only blocks }
  AddWrappedChild(Child, Before);
  { an anonymous block around blocks is of no use }
  if MadeNonInline and IsAnonymousBlockFlow and (FParent <> nil) and FParent.IsLayoutBlockFlow and
    not FParent.IsFieldset and not (FParent is TLayoutTextControlInnerEditor) then
  begin
    { its children take its place }
    Above := FParent;
    Next := FNext;
    Above.RemoveChild(Self);
    while FFirstChild <> nil do
    begin
      After := FFirstChild;
      RemoveChild(After);
      Above.InsertChild(After, Next);
    end;
  end;
end;

function TLayoutBlockFlow.CreatesNewFormattingContext: Boolean;
begin
  { floats, flex items, what scrolls, and so on: each keeps its margins and floats }
  Result := IsRenderedLegend or IsSemiReplaced or IsInline or IsFloatingOrOutOfFlow or IsScrollContainer or
    IsWritingModeRoot or FParent.IsFlexibleBox or
    FParent.IsGrid or IsDocumentElement or (Style.Display in [TDisplay.kFlowRoot, TDisplay.kFlowRootListItem]) or
    ShouldApplyPaintContainment or ShouldApplyLayoutContainment or Style.IsSizeContainer or Style.HasLineClamp or
    Style.SpecifiesColumns or (Style.ColumnSpan = Kw.kAll) or
    not ToContentAlignment(Style.AlignContent).IsNormal;
end;

procedure TLayoutBlockFlow.Trace(Visitor: TVisitor);
begin
  inherited;
  Visitor.Trace(InlineData);
end;

function TLayoutBlockFlow.ShouldTruncateOverflowingText: Boolean;
var
  Box: TLayoutObject;
begin
  Box := Self;
  { the text may be in a block that only holds the inlines of the real one }
  if IsAnonymousBlockFlow then
  begin
    Box := Parent;
    if (Box = nil) or not Box.BehavesLikeBlockContainer then
      Exit(False);
  end;
  Result := Box.HasNonVisibleOverflow and not IsWordValue(Box.Style.TextOverflow, TCSSValueID.kClip);
end;

function TLayoutBlockFlow.IsInitialLetterBox: Boolean;
begin
  Result := (FPseudoId = kPseudoIdFirstLetter) and not Style.IsWord(TCSSPropertyID.kInitialLetter, Kw.kNormal);
end;

function TLayoutBlockFlow.CanContainFirstFormattedLine: Boolean;
var
  Previous: TLayoutObject;
begin
  if not IsAnonymousBlockFlow or Style.IsFlexOrGridItem then
    Exit(True);
  { a marker does not make it the second one }
  Previous := PreviousSibling;
  while (Previous <> nil) and Previous.IsOutsideListMarker do
    Previous := Previous.PreviousSibling;
  Result := Previous = nil;
end;

function TLayoutBlockFlow.NearestInnerBlockWithFirstLine: TLayoutBlockFlow;
var Child: TLayoutObject;
begin
  { goes down through first children until there are lines }
  if FChildrenInline then Exit(Self);
  Child := FFirstChild;
  while (Child <> nil) and not Child.IsFloatingOrOutOfFlow and Child.IsLayoutBlockFlow do
  begin
    if Child.FChildrenInline then Exit(TLayoutBlockFlow(Child));
    Child := Child.FFirstChild;
  end;
  Result := nil;
end;

{ --- controls --- }

constructor TLayoutFieldset.Create(AView: TLayoutView; ANode: TNode; APseudoId: TPseudoId);
begin
  inherited;
  FChildrenInline := False;
end;

function TLayoutFieldset.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

{ the box in it does this }
function TLayoutFieldset.RespectsCSSOverflow: Boolean;
begin
  Result := False;
end;

function TLayoutFieldset.ContentStyle(ADisplay: TDisplay): TComputedStyle;
begin
  Result := FView.AnonymousStyle(Style, ADisplay);
  { the inner box does what the fieldset says of its content }
  Result.SetAlignContent(Style.AlignContent);
  Result.SetAlignItems(Style.AlignItems);
  Result.SetBorderBottomLeftRadius(Style.BorderBottomLeftRadius);
  Result.SetBorderBottomRightRadius(Style.BorderBottomRightRadius);
  Result.SetBorderTopLeftRadius(Style.BorderTopLeftRadius);
  Result.SetBorderTopRightRadius(Style.BorderTopRightRadius);
  Result.SetPaddingTop(Style.PaddingTop);
  Result.SetPaddingRight(Style.PaddingRight);
  Result.SetPaddingBottom(Style.PaddingBottom);
  Result.SetPaddingLeft(Style.PaddingLeft);
  Result.SetBoxDecorationBreak(Style.BoxDecorationBreak);
  { columns, although they are not laid out yet }
  if Style.SpecifiesColumns then
  begin
    Result.SetColumnCount(Style.ColumnCount);
    Result.SetColumnWidth(Style.ColumnWidth);
    Result.SetColumnHeight(Style.ColumnHeight);
    Result.SetColumnWrap(Style.ColumnWrap);
  end;
  { gaps and the lines in them }
  Result.SetColumnGap(Style.ColumnGap);
  Result.SetColumnFill(Style.ColumnFill);
  Result.SetColumnRuleColor(Style.ColumnRuleColor);
  Result.SetRowRuleColor(Style.RowRuleColor);
  Result.SetColumnRuleStyle(Style.ColumnRuleStyle);
  Result.SetRowRuleStyle(Style.RowRuleStyle);
  Result.SetColumnRuleWidth(Style.ColumnRuleWidth);
  Result.SetRowRuleWidth(Style.RowRuleWidth);
  { flex and grid }
  Result.SetFlexDirection(Style.FlexDirection);
  Result.SetFlexWrap(Style.FlexWrap);
  Result.SetGridAutoColumns(Style.GridAutoColumns);
  Result.SetGridAutoFlow(Style.GridAutoFlow);
  Result.SetGridAutoRows(Style.GridAutoRows);
  Result.SetGridColumnEnd(Style.GridColumnEnd);
  Result.SetGridColumnStart(Style.GridColumnStart);
  Result.SetGridRowEnd(Style.GridRowEnd);
  Result.SetGridRowStart(Style.GridRowStart);
  Result.SetGridTemplateColumns(Style.GridTemplateColumns);
  Result.SetGridTemplateRows(Style.GridTemplateRows);
  Result.SetGridTemplateAreas(Style.GridTemplateAreas);
  Result.SetRowGap(Style.RowGap);
  Result.SetJustifyContent(Style.JustifyContent);
  Result.SetJustifyItems(Style.JustifyItems);
  { it scrolls instead of the fieldset }
  Result.SetOverflowX(Style.OverflowX);
  Result.SetOverflowY(Style.OverflowY);
  Result.SetUnicodeBidi(Style.UnicodeBidi);
end;

procedure TLayoutFieldset.UpdateFromStyle;
var Box: TLayoutBlock;
begin
  inherited;
  { the inner box is there from the start }
  if FFirstChild <> nil then Exit;
  { display: flex or grid is for the content, and not for the legend }
  case Style.Display of
    TDisplay.kFlex, TDisplay.kInlineFlex:
    begin
      Box := TLayoutFlexibleBox.Create(FView, nil);
      Box.SetStyle(ContentStyle(TDisplay.kFlex));
    end;
    TDisplay.kGrid, TDisplay.kInlineGrid:
    begin
      Box := TLayoutGrid.Create(FView, nil);
      Box.SetStyle(ContentStyle(TDisplay.kGrid));
    end;
  else
    Box := TLayoutBlockFlow.Create(FView, nil);
    Box.SetStyle(ContentStyle(TDisplay.kFlowRoot));
  end;
  InsertChild(Box, nil);
  { it depends on the parent what it is the containing block of }
  Box.UpdateFromStyle;
end;

function TLayoutFieldset.Legend: TLayoutBox;
begin
  { it is before the inner box }
  if FFirstChild.IsAnonymous then Result := nil else Result := TLayoutBox(FFirstChild);
end;

function TLayoutFieldset.Content: TLayoutBlock;
begin
  Result := TLayoutBlock(FLastChild);
end;

procedure TLayoutFieldset.AddChild(Child, Before: TLayoutObject);
begin
  { only the first legend is one. All others are content }
  if Child.IsRenderedLegendCandidate and (Legend = nil) then InsertChild(Child, FFirstChild)
  else Content.AddChild(Child, Before);
end;

function TLayoutTextControl.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

{ the text in it moves, and not the field }
function TLayoutTextControlSingleLine.RespectsCSSOverflow: Boolean;
begin
  Result := False;
end;

function TLayoutTextControlInnerEditor.IsMultiLine: Boolean;
begin
  Result := Node.ShadowHost.HTMLTag = kTextareaTag;
end;

procedure TLayoutTextControlInnerEditor.AddChild(Child, Before: TLayoutObject);
begin
  if not IsMultiLine then
  begin
    inherited;
    Exit;
  end;
  Assert(Before = nil);
  { a new line of the textarea begins after a line feed }
  if (FLastChild = nil) or FLastChild.FLastChild.IsBR then inherited AddChild(AnonymousBlock);
  FLastChild.AddChild(Child);
end;

{ --- tables --- }

{ of an attribute such as colspan }
function SpanOf(Element: TElement; const Name: TQualifiedName; Least, Most: LongInt): LongInt;
var Value: LongWord;
begin
  Result := 1;
  { without the attribute, or with one that is no number, it is 1 }
  if (Element = nil) or not Element.HasAttribute(Name) then Exit;
  if not ParseHTMLNonNegativeInteger(UnicodeString(Element.GetAttribute(Name)), Value) then Exit;
  { too small is as if it were not there; too large is the most that is allowed }
  if Value < LongWord(Least) then Exit(1);
  if Value > LongWord(Most) then Result := Most else Result := LongInt(Value);
end;

function TLayoutTableCell.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

function TLayoutTableCell.ColSpan: LongInt;
begin
  { only cells in HTML have it, not every element with display: table-cell }
  if (Element = nil) or not (Element.HTMLTag in [kTdTag, kThTag]) then Exit(1);
  Result := SpanOf(Element, TQualifiedName(kColspanAttr), 1, 1000);
end;

function TLayoutTableCell.RowSpan: LongInt;
begin
  if (Element = nil) or not (Element.HTMLTag in [kTdTag, kThTag]) then Exit(1);
  Result := SpanOf(Element, TQualifiedName(kRowspanAttr), 0, 65534);
end;

function TLayoutTableCaption.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

procedure TLayoutTableBox.AddChild(Child, Before: TLayoutObject);
var After: TLayoutObject;
begin
  { it fits here as it is }
  if CanBeDirectChild(Child) then
  begin
    AddWrappedChild(Child, Before);
    Exit;
  end;
  { all others go into a part that is made for them. The same one, as long as it is the last }
  if Before <> nil then After := Before.FPrevious else After := FLastChild;
  if (After = nil) or not After.IsAnonymous then
  begin
    After := NewPart;
    InsertChild(After, Before);
  end;
  After.AddChild(Child);
end;

function TLayoutTableBox.RespectsCSSOverflow: Boolean;
begin
  { a section and a row cannot scroll }
  Result := IsTable and inherited;
end;

procedure TLayoutTable.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Grid);
  inherited;
end;

procedure TLayoutGrid.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Cache);
end;

function TLayoutTable.CanBeDirectChild(Child: TLayoutObject): Boolean;
begin
  Result := Child.IsTableCaption or Child.IsTableColumn or Child.IsTableSection;
end;

function TLayoutTable.NewPart: TLayoutObject;
begin
  Result := TLayoutTableSection.Create(FView, nil);
  Result.SetStyle(FView.AnonymousStyle(Style, TDisplay.kTableRowGroup));
end;

function TLayoutTableSection.CanBeDirectChild(Child: TLayoutObject): Boolean;
begin
  Result := Child.IsTableRow;
end;

function TLayoutTableSection.NewPart: TLayoutObject;
begin
  Result := TLayoutTableRow.Create(FView, nil);
  Result.SetStyle(FView.AnonymousStyle(Style, TDisplay.kTableRow));
end;

function TLayoutTableRow.CanBeDirectChild(Child: TLayoutObject): Boolean;
begin
  Result := Child.IsTableCell;
end;

function TLayoutTableRow.NewPart: TLayoutObject;
begin
  Result := TLayoutTableCell.Create(FView, nil);
  Result.SetStyle(FView.AnonymousStyle(Style, TDisplay.kTableCell));
end;

function TLayoutTableColumn.RespectsCSSOverflow: Boolean;
begin
  Result := False;
end;

function TLayoutTableColumn.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := Child.IsTableColumn and (ChildStyle.Display = TDisplay.kTableColumn);
end;

function TLayoutTableColumn.IsColumnGroup: Boolean;
begin
  Result := Style.Display = TDisplay.kTableColumnGroup;
end;

function TLayoutTableColumn.Span: LongInt;
begin
  if (Element = nil) or not (Element.HTMLTag in [kColTag, kColgroupTag]) then Exit(1);
  Result := SpanOf(Element, TQualifiedName(kSpanAttr), 1, 1000);
end;

{ --- what comes from outside --- }

function TLayoutReplaced.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := False;
end;

function TLayoutMedia.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  { only the box with the controls }
  Result := (Child.Node <> nil) and not ChildStyle.HasOutOfFlowPosition and Child.IsFlexibleBox;
end;

function TLayoutSVGRoot.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := Child.SVG <> nil;
end;

procedure TLayoutSVGObject.UpdateFromStyle;
begin
{ display, float and position mean nothing for shapes }
end;

function TLayoutSVGObject.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := Child.SVG <> nil;
end;

procedure TLayoutSVGForeignObject.UpdateFromStyle;
begin
  { whatever its style says, it is a block at its own place }
  inherited;
  FIsInline := False;
  FIsFloating := False;
  FIsOutOfFlow := False;
  { the svg is where its children end }
  FCanContainAbsolute := True;
  FCanContainFixed := True;
end;

function TLayoutSVGForeignObject.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

{ of a text or of what is in it }
function IsPartOfSVGText(Child: TLayoutObject): Boolean;
begin
  Result := (Child.SVG <> nil) and (Child.SVG.Kind in [TSVGKind.kInline, TSVGKind.kInlineText]);
end;

procedure TLayoutSVGText.UpdateFromStyle;
begin
  inherited;
  FIsInline := False;
  FIsFloating := False;
  FIsOutOfFlow := False;
end;

function TLayoutSVGText.RespectsCSSOverflow: Boolean;
begin
  Result := False;
end;

function TLayoutSVGText.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := IsPartOfSVGText(Child);
end;

function TLayoutSVGText.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

procedure TLayoutSVGInline.UpdateFromStyle;
begin
  inherited;
  FIsFloating := False;
end;

function TLayoutSVGInline.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;

  function IsTag(AnObject: TLayoutObject; Tag: TSVGTag): Boolean;
  begin
    Result := (AnObject.Element <> nil) and (AnObject.Element.TagQName.Impl.SVGTag = Tag);
  end;

begin
  if not IsPartOfSVGText(Child) then
    Exit(False);
  { text in them is fine }
  if Child.IsText then
    Exit(True);
  { no path in a path, and no link in a link }
  if IsTag(Self, kSVGTextPathTag) and IsTag(Child, kSVGTextPathTag) then
    Exit(False);
  Result := not IsTag(Self, kSVGATag) or not IsTag(Child, kSVGATag) and
    ((Parent = nil) or Parent.IsChildAllowed(Child, ChildStyle));
end;

procedure TLayoutReplaced.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Page);
  inherited;
end;

procedure TLayoutImage.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Source);
  Visitor.Trace(Image);
  inherited;
end;

{ --- TLayoutView --- }

constructor TLayoutView.CreateFor(ADocument: TDocument; AInitialStyle: TComputedStyle);
begin
  { it is its own view }
  inherited Create(Self, ADocument);
  FTreeNumber := 1;
  FMadeFor := 1;
  FDocument := ADocument;
  FInitialStyle := AInitialStyle;
end;

procedure TLayoutView.BeginNextTree;
begin
  Inc(FTreeNumber);
  FFirstChild := nil;
  FLastChild := nil;
  LayoutData := nil;
  InlineData := nil;
  BackgroundSource := nil;
  Kept.Clear;
  { as it is at the beginning }
  FChildrenInline := True;
end;

procedure TLayoutView.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  { files and such that have to stay as long as the page }
  for I := 0 to Kept.Size - 1 do Visitor.Trace(Kept[I]);
  Visitor.Trace(FDocument);
  Visitor.Trace(FInitialStyle);
  Visitor.Trace(FViewportElement);
  inherited;
end;

procedure TLayoutView.UpdateFromStyle;
begin
  inherited;
  { the page fills the window, and has white paper behind it }
  FIsInline := False;
  FHasBoxDecorationBackground := True;
end;

function TLayoutView.IsChildAllowed(Child: TLayoutObject; ChildStyle: TComputedStyle): Boolean;
begin
  Result := Child.IsBox;
end;

function TLayoutView.CreatesNewFormattingContext: Boolean;
begin
  Result := True;
end;

function TLayoutView.AnonymousStyle(AParent: TComputedStyle; ADisplay: TDisplay): TComputedStyle;
begin
  Result := TComputedStyle.CreateInheriting(AParent, FInitialStyle);
  { unicode-bidi is not inherited, but a box in between has to keep it }
  if Result.UnicodeBidi <> AParent.UnicodeBidi then Result.SetUnicodeBidi(AParent.UnicodeBidi);
  Result.SetDisplay(ADisplay);
end;

end.
