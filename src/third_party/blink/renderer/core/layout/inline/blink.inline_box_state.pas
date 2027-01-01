{ blink.inline_box_state - what stands in a line, and the inlines that are open while it is filled: how high they are,
  and how far vertical-align moves them. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/inline_box_state.*, logical_line_item.* and line_utils.*. Copyright
  2016 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Items of a line and the data of boxes are objects, so putting them in another order moves only pointers.
  - Nothing for ruby, text-fit, text-emphasis, SVG and dominant-baseline yet. }
unit blink.inline_box_state;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  icu.ubidi, blink.heap, blink.layout_unit, blink.text_direction, blink.writing_mode, blink.computed_style,
  blink.font_metrics, blink.font, blink.shape_result, blink.layout_geometry, blink.layout_object,
  blink.constraint_space,
  blink.layout_result, blink.inline_item, blink.line_info;

const
  { for an item that has no level }
  kNoBidiLevel = $FF;

type
  { only some fields are used at a time: for a text, a box, something without a place yet, or a place that is kept for
    an inline box }
  TLogicalLineItem = class(TGarbageCollected)
  public
    { a text or a control }
    Item: TInlineItem;
    ShapeResult: TShapeResultView;
    StartOffset, EndOffset: LongInt;
    { if it is not in the text of the block: a hyphen, or an ellipsis }
    IsGeneratedText: Boolean;
    GeneratedText: UnicodeString;
    LayoutResult: TLayoutResult;
    { what an ellipsis stands for }
    LayoutObject: TLayoutObject;
    StyleVariant: TStyleVariant;
    { with position: absolute, and the writing mode of what it is placed in }
    OutOfFlowBox: TLayoutObject;
    { needed to know which side its place is counted from }
    ContainerMode: TWritingDirectionMode;
    { a float that has no room beside the line and must wait }
    UnpositionedFloat: TLayoutObject;
    { without margins. From the upper side of the line, at last }
    Rect: TLogicalRect;
    BfcOffset: TBfcOffset;
    { with margins }
    InlineSize: TLayoutUnit;
    MarginLineLeft: TLayoutUnit;
    { from 1; 0 for none }
    BoxDataIndex: LongInt;
    { of an inline box, with itself }
    ChildrenCount: LongInt;
    BidiLevel: UBiDiLevel;
    HasOnlyBidiTrailingSpaces, IsHiddenForPaint: Boolean;
    constructor Create;
    { all fields }
    constructor CreateCopy(Source: TLogicalLineItem);
    constructor CreatePlaceholder(const BlockOffset, BlockSize: TLayoutUnit);
    { to keep its place while the items are put in order }
    constructor CreateBidiLevel(Level: UBiDiLevel);
    constructor CreateBox(AResult: TLayoutResult; const Offset: TLogicalOffset; const AnInlineSize: TLayoutUnit;
      Level: UBiDiLevel);
    constructor CreateText(AnItem: TInlineItem; Shape: TShapeResultView; AStart, AnEnd: LongInt;
      const BlockOffset, AnInlineSize, TextHeight: TLayoutUnit);
    procedure Trace(Visitor: TVisitor); override;
    { nil for a text }
    function Fragment: TPhysicalFragment; inline;
    function IsInitialLetterBox: Boolean;
    { does it take part in the line? }
    function HasInFlowFragment: Boolean;
    function HasInFlowOrFloatingFragment: Boolean; inline;
    { or something with position: absolute }
    function HasFragment: Boolean; inline;
    { it only keeps a place }
    function IsPlaceholder: Boolean; inline;
    { it goes where its neighbours go }
    function IsOpaqueToBidiReordering: Boolean;
    function Style: TComputedStyle;
    { nil for a place that is kept }
    function FindLayoutObject: TLayoutObject;
  end;

  TLogicalLineItems = class(TGarbageCollected)
  public
    Items: TArray<TLogicalLineItem>;
    procedure Trace(Visitor: TVisitor); override;
    function Count: LongInt; inline;
    procedure Add(Item: TLogicalLineItem);
    { and boxes that go on past Index get longer }
    procedure Insert(Index: LongInt; Item: TLogicalLineItem);
    { nil if there is none }
    function FirstInFlowChild: TLogicalLineItem;
    { the same from the end }
    function LastInFlowChild: TLogicalLineItem;
    { of the block that stands in this line alone, or nil }
    function BlockInInlineResult: TLayoutResult;
    procedure MoveInInlineDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
    { all items }
    procedure MoveInBlockDirection(const Delta: TLayoutUnit); overload;
    { and those from Start to End_ }
    procedure MoveInBlockDirection(const Delta: TLayoutUnit; Start, End_: LongInt); overload;
  end;

  { the values of vertical-align; kLength is also for percentages }
  TVerticalAlign = (kBaseline, kMiddle, kSub, kSuper, kTextTop, kTextBottom, kTop, kBottom, kBaselineMiddle, kLength);

  { items that cannot be moved up or down before the height of the line, or of a box, is known }
  TPendingPositions = record
    FragmentStart, FragmentEnd: LongInt;
    Metrics: TFontHeight;
    Align: TVerticalAlign;
  end;

  { an inline that is open, or the line }
  TInlineBoxState = class(TGarbageCollected)
  public
    { where in the line it begins }
    FragmentStart: LongInt;
    { nil for the line }
    Item: TInlineItem;
    Style: TComputedStyle;
    { of its first available font }
    Font: TFont;
    { of all in it, and of its own text. Up and down from its baseline }
    Metrics, TextMetrics: TFontHeight;
    { where text in it begins, and how high that is without the leading }
    TextTop, TextHeight: TLayoutUnit;
    { does it begin and end in this line? }
    HasStartEdge, HasEndEdge: Boolean;
    { in the direction of the line }
    Margins, Borders, Padding: TLineBoxStrut;
    { what waits for the height of this box }
    Pending: TArray<TPendingPositions>;
    { line-height: normal takes regard of all fonts }
    IncludeUsedFonts: Boolean;
    { in a text in an svg: how much larger letters are than they say, and what of them stands on the same height as
      those of the parent }
    IsSVG: Boolean;
    ScalingFactor: Single;
    AlignmentType: TFontBaseline;
    { is it drawn, so that it needs a box of its own? }
    NeedsBoxFragment: Boolean;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    { of that object }
    procedure ResetStyle(AStyle: TComputedStyle; AnObject: TLayoutObject);
    { False if nothing in it has a height yet }
    function HasMetrics: Boolean;
    { height of the font with the leading of line-height }
    procedure ComputeTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
    { unless it has them }
    procedure EnsureTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
    { as if there were no text in it }
    procedure ResetTextMetrics;
    { makes room for all fonts that the letters were taken from }
    procedure AccumulateUsedFonts(Shape: TShapeResultView);
    { distance from the baseline to the upper side of its text }
    function FindTextTop(Baseline: TFontBaseline): TLayoutUnit;
  end;

  { an inline box that is closed: which items are in it, and what it looks like at its sides }
  TBoxData = class(TGarbageCollected)
  public
    FragmentStart, FragmentEnd: LongInt;
    Item: TInlineItem;
    Rect: TLogicalRect;
    { the box may go on in another line, and has no edge there }
    HasLineLeftEdge, HasLineRightEdge: Boolean;
    Borders, Padding: TLineBoxStrut;
    { already swapped if the text runs from right to left }
    MarginLineLeft, MarginLineRight: TLayoutUnit;
    MarginBorderPaddingLineLeft, MarginBorderPaddingLineRight: TLayoutUnit;
    { from 1; 0 for none. The second is the next piece, if text in both directions cuts the box }
    ParentIndex, FragmentedIndex: LongInt;
    constructor CreatePart(Source: TBoxData; Start, End_: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    { makes the fragment that is drawn }
    function CreateBoxFragment(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
      IsOpaque: Boolean = False): TLayoutResult;
  end;

  { the inlines that are open at some place in a line, from the line itself inwards }
  TInlineLayoutStateStack = class(TGarbageCollected)
  private
    FStack: TArray<TInlineBoxState>;
    FBoxes: TArray<TBoxData>;
    FHasBlockInInline: Boolean;
    procedure EndBoxState(Space: TConstraintSpace; Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline);
    { the place in the row of items where the box will be put when it is closed }
    procedure AddBoxFragmentPlaceholder(Box: TInlineBoxState; Line: TLogicalLineItems; Baseline: TFontBaseline);
    procedure AddBoxData(Space: TConstraintSpace; Box: TInlineBoxState; Line: TLogicalLineItems);
    { how far an element in an svg is moved }
    function BaselineShiftInSVG(Index: LongInt): TLayoutUnit;
    function ApplyBaselineShift(Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline): Boolean;
    { how high the box is without children that go to its top or bottom }
    function MetricsForTopAndBottomAlign(Box: TInlineBoxState; Line: TLogicalLineItems): TFontHeight;
    { finds again which items are in a box after they changed places }
    function UpdateBoxDataFragmentRange(Line: TLogicalLineItems; Index: LongInt; var Parts: TArray<TBoxData>): LongInt;
    { the pieces of a box that was cut have only the outer edges }
    procedure UpdateFragmentedBoxDataEdges(Parts: TArray<TBoxData>);
  public
    { a line without content has no height }
    IsEmptyLine: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    { the outermost one is the line }
    function LineBoxState: TInlineBoxState; inline;
    { these return the box that is open now }
    function OnBeginPlaceItems(Block: TLayoutBlockFlow; Info: TLineInfo; Baseline: TFontBaseline;
      LineHeightQuirk: Boolean; Line: TLogicalLineItems): TInlineBoxState;
    function OnOpenTag(Item: TInlineItem; Piece: TInlineItemResult; Baseline: TFontBaseline; Line: TLogicalLineItems;
      MayNeedBoxFragment: Boolean = True): TInlineBoxState;
    function OnCloseTag(Space: TConstraintSpace; Line: TLogicalLineItems; Box: TInlineBoxState; Baseline:
      TFontBaseline):
      TInlineBoxState;
    { closes all that is still open }
    procedure OnEndPlaceItems(Space: TConstraintSpace; Line: TLogicalLineItems; Baseline: TFontBaseline);
    { the line then has the height of that block }
    procedure OnBlockInInline(const Metrics: TFontHeight; Line: TLogicalLineItems);
    { an item was put before that index, so all later ones move }
    procedure ChildInserted(Index: LongInt);
    { around the ordering of items by the direction of their text }
    procedure PrepareForReorder(Line: TLogicalLineItems);
    procedure UpdateAfterReorder(Line: TLogicalLineItems);
    { gives the width }
    function ComputeInlinePositions(Line: TLogicalLineItems; Position: TLayoutUnit; IgnoreEdges: Boolean): TLayoutUnit;
    { position: relative of the inlines }
    procedure ApplyRelativePositioning(Space: TConstraintSpace; Line: TLogicalLineItems);
    { at last, when all places are known }
    procedure CreateBoxFragments(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
      IsOpaque: Boolean);
  end;

{ half above and half below }
function CalculateLeadingSpace(const LineHeight: TLayoutUnit; const Current: TFontHeight): TFontHeight;
function VerticalAlignOf(Style: TComputedStyle): TVerticalAlign;

implementation

uses
  blink.optional, blink.length, blink.length_functions, blink.css_value, blink.css_value_keywords,
  blink.simple_font_data, blink.layout_style, blink.length_utils, blink.fragment_builder, blink.svg_layout;

type
  Kw = TCSSValueID;

function CalculateLeadingSpace(const LineHeight: TLayoutUnit; const Current: TFontHeight): TFontHeight;
var
  Above: TLayoutUnit;
begin
  { rounded down, so half a pixel more is below }
  Above := LayoutUnit(((LineHeight - Current.LineHeight) / 2).Floor);
  Result := TFontHeight.Create(Above, LineHeight - Current.LineHeight - Above);
end;

function VerticalAlignOf(Style: TComputedStyle): TVerticalAlign;
var
  Value: TCSSValue;
begin
  { a word, or else a length }
  Value := Style.VerticalAlign;
  if not (Value is TCSSIdentifierValue) then
    Exit(TVerticalAlign.kLength);
  case TCSSIdentifierValue(Value).ValueID of
    Kw.kMiddle: Result := TVerticalAlign.kMiddle;
    Kw.kSub: Result := TVerticalAlign.kSub;
    Kw.kSuper: Result := TVerticalAlign.kSuper;
    Kw.kTextTop: Result := TVerticalAlign.kTextTop;
    Kw.kTextBottom: Result := TVerticalAlign.kTextBottom;
    Kw.kTop: Result := TVerticalAlign.kTop;
    Kw.kBottom: Result := TVerticalAlign.kBottom;
    Kw.kWebkitBaselineMiddle: Result := TVerticalAlign.kBaselineMiddle;
  else
    Result := TVerticalAlign.kBaseline;
  end;
end;

{ TLogicalLineItem }

constructor TLogicalLineItem.Create;
begin
  inherited Create;
  { no level, so that it takes over that of its neighbours }
  BidiLevel := kNoBidiLevel;
  ContainerMode := TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr);
end;

constructor TLogicalLineItem.CreateCopy(Source: TLogicalLineItem);
begin
  inherited Create;
  Item := Source.Item;
  ShapeResult := Source.ShapeResult;
  StartOffset := Source.StartOffset;
  EndOffset := Source.EndOffset;
  IsGeneratedText := Source.IsGeneratedText;
  GeneratedText := Source.GeneratedText;
  LayoutResult := Source.LayoutResult;
  LayoutObject := Source.LayoutObject;
  StyleVariant := Source.StyleVariant;
  OutOfFlowBox := Source.OutOfFlowBox;
  ContainerMode := Source.ContainerMode;
  UnpositionedFloat := Source.UnpositionedFloat;
  Rect := Source.Rect;
  BfcOffset := Source.BfcOffset;
  InlineSize := Source.InlineSize;
  MarginLineLeft := Source.MarginLineLeft;
  BoxDataIndex := Source.BoxDataIndex;
  ChildrenCount := Source.ChildrenCount;
  BidiLevel := Source.BidiLevel;
  HasOnlyBidiTrailingSpaces := Source.HasOnlyBidiTrailingSpaces;
  IsHiddenForPaint := Source.IsHiddenForPaint;
end;

constructor TLogicalLineItem.CreatePlaceholder(const BlockOffset, BlockSize: TLayoutUnit);
begin
  Create;
  Rect.Offset.BlockOffset := BlockOffset;
  Rect.Size.BlockSize := BlockSize;
end;

constructor TLogicalLineItem.CreateBidiLevel(Level: UBiDiLevel);
begin
  Create;
  BidiLevel := Level;
end;

constructor TLogicalLineItem.CreateBox(AResult: TLayoutResult; const Offset: TLogicalOffset;
  const AnInlineSize: TLayoutUnit; Level: UBiDiLevel);
begin
  Create;
  LayoutResult := AResult;
  Rect.Offset := Offset;
  InlineSize := AnInlineSize;
  BidiLevel := Level;
end;

constructor TLogicalLineItem.CreateText(AnItem: TInlineItem; Shape: TShapeResultView; AStart, AnEnd: LongInt;
  const BlockOffset, AnInlineSize, TextHeight: TLayoutUnit);
begin
  Create;
  Item := AnItem;
  ShapeResult := Shape;
  StartOffset := AStart;
  EndOffset := AnEnd;
  Rect.Offset.BlockOffset := BlockOffset;
  Rect.Size.BlockSize := TextHeight;
  InlineSize := AnInlineSize;
  BidiLevel := AnItem.BidiLevel;
end;

procedure TLogicalLineItem.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
  Visitor.Trace(ShapeResult);
  Visitor.Trace(LayoutResult);
  Visitor.Trace(LayoutObject);
  Visitor.Trace(OutOfFlowBox);
  Visitor.Trace(UnpositionedFloat);
end;

function TLogicalLineItem.Fragment: TPhysicalFragment;
begin
  if LayoutResult <> nil then
    Result := LayoutResult.Fragment
  else
    Result := nil;
end;

function TLogicalLineItem.IsInitialLetterBox: Boolean;
begin
  Result := (LayoutResult <> nil) and LayoutResult.Fragment.LayoutObject.IsLayoutBlockFlow and
    { the first letter of a paragraph, made large }
    TLayoutBlockFlow(LayoutResult.Fragment.LayoutObject).IsInitialLetterBox;
end;

function TLogicalLineItem.HasInFlowFragment: Boolean;
begin
  { floats are out of the flow, although they have a fragment }
  Result := (Item <> nil) or ((LayoutResult <> nil) and not LayoutResult.Fragment.IsFloating);
end;

function TLogicalLineItem.HasInFlowOrFloatingFragment: Boolean;
begin
  Result := (Item <> nil) or (LayoutResult <> nil) or (LayoutObject <> nil);
end;

{ also things that will be placed only later }
function TLogicalLineItem.HasFragment: Boolean;
begin
  Result := HasInFlowOrFloatingFragment or (OutOfFlowBox <> nil);
end;

function TLogicalLineItem.IsPlaceholder: Boolean;
begin
  { an item that has only a level is not a place that is kept }
  Result := not HasFragment and (BidiLevel = kNoBidiLevel);
end;

function TLogicalLineItem.IsOpaqueToBidiReordering: Boolean;
begin
  { boxes of inlines go where their content goes }
  Result := IsPlaceholder or ((LayoutResult <> nil) and LayoutResult.Fragment.LayoutObject.IsLayoutInline);
end;

function TLogicalLineItem.Style: TComputedStyle;
begin
  if LayoutResult <> nil then
    Result := LayoutResult.Fragment.Style
  else if Item <> nil then
    Result := Item.Style
  else
    Result := nil;
end;

function TLogicalLineItem.FindLayoutObject: TLayoutObject;
begin
  if Item <> nil then
    Result := Item.LayoutObject
  else if LayoutResult <> nil then
    Result := LayoutResult.Fragment.LayoutObject
  else
    Result := nil;
end;

{ TLogicalLineItems }

procedure TLogicalLineItems.Trace(Visitor: TVisitor);
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    Visitor.Trace(Item);
end;

function TLogicalLineItems.Count: LongInt;
begin
  Result := Length(Items);
end;

procedure TLogicalLineItems.Add(Item: TLogicalLineItem);
begin
  System.Insert(Item, Items, Length(Items));
end;

procedure TLogicalLineItems.Insert(Index: LongInt; Item: TLogicalLineItem);
var
  I: LongInt;
begin
  { only boxes that go over that place get longer }
  for I := 0 to Index - 1 do
    if (Items[I].ChildrenCount > 0) and (I + Items[I].ChildrenCount > Index) then
      Inc(Items[I].ChildrenCount);
  System.Insert(Item, Items, Index);
end;

function TLogicalLineItems.FirstInFlowChild: TLogicalLineItem;
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    if Item.HasInFlowFragment then
      Exit(Item);
  Result := nil;
end;

function TLogicalLineItems.LastInFlowChild: TLogicalLineItem;
var
  I: LongInt;
begin
  for I := High(Items) downto 0 do
    if Items[I].HasInFlowFragment then
      Exit(Items[I]);
  Result := nil;
end;

function TLogicalLineItems.BlockInInlineResult: TLayoutResult;
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    if (Item.LayoutResult <> nil) and Item.LayoutResult.Fragment.IsBlockInInline then
      Exit(Item.LayoutResult);
  Result := nil;
end;

procedure TLogicalLineItems.MoveInInlineDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
var
  I: LongInt;
begin
  for I := Start to End_ - 1 do
    with Items[I].Rect.Offset do
      InlineOffset := InlineOffset + Delta;
end;

procedure TLogicalLineItems.MoveInBlockDirection(const Delta: TLayoutUnit);
begin
  MoveInBlockDirection(Delta, 0, Count);
end;

procedure TLogicalLineItems.MoveInBlockDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
var
  I: LongInt;
begin
  for I := Start to End_ - 1 do
    with Items[I].Rect.Offset do
      BlockOffset := BlockOffset + Delta;
end;

{ TInlineBoxState }

constructor TInlineBoxState.Create;
begin
  inherited Create;
  Metrics := TFontHeight.Empty;
  TextMetrics := TFontHeight.Empty;
end;

procedure TInlineBoxState.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
  Visitor.Trace(Style);
  Visitor.Trace(Font);
end;

procedure TInlineBoxState.ResetStyle(AStyle: TComputedStyle; AnObject: TLayoutObject);
begin
  Style := AStyle;
  { the font of the first line may differ }
  Font := AnObject.FontOf(AStyle);
  IsSVG := (AnObject.SVG <> nil) and AnObject.SVG.IsText;
  { all below is only for text in an svg }
  if not IsSVG then
    Exit;
  ScalingFactor := AnObject.SVG.ScalingFactor;
  { which line of the letters is put on that of the parent }
  case AStyle.AlignmentBaseline of
    Kw.kBeforeEdge, Kw.kTextBeforeEdge: AlignmentType := kTextOverBaseline;
    Kw.kMiddle: AlignmentType := kXMiddleBaseline;
    Kw.kCentral: AlignmentType := kCentralBaseline;
    Kw.kAfterEdge, Kw.kTextAfterEdge: AlignmentType := kTextUnderBaseline;
    Kw.kIdeographic: AlignmentType := kIdeographicUnderBaseline;
    Kw.kAlphabetic: AlignmentType := kAlphabeticBaseline;
    Kw.kHanging: AlignmentType := kHangingBaseline;
    Kw.kMathematical: AlignmentType := kMathBaseline;
  else
    AlignmentType := AStyle.GetFontBaseline;
  end;
end;

function TInlineBoxState.HasMetrics: Boolean;
begin
  { a child that waits will have a height too }
  Result := not Metrics.IsEmpty or (Pending <> nil);
end;

procedure TInlineBoxState.ComputeTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
begin
  { dominant-baseline wins over what the line says }
  if IsSVG and (AStyle.CssDominantBaseline <> Kw.kInvalid) and (AStyle.CssDominantBaseline <> Kw.kAuto) then
    Baseline := AStyle.GetFontBaseline;
  { in an svg heights are not rounded }
  if (AFont.PrimaryFont <> nil) and IsSVG then
    TextMetrics := AFont.PrimaryFont.FontMetrics.GetFloatFontHeight(Baseline)
  else if AFont.PrimaryFont <> nil then
    TextMetrics := AFont.PrimaryFont.FontMetrics.GetFontHeight(Baseline)
  { without a font there is no height }
  else
    TextMetrics := Default(TFontHeight);
  { the text itself, before the leading is added }
  TextTop := -TextMetrics.Ascent;
  TextHeight := TextMetrics.LineHeight;
  TextMetrics.AddLeading(CalculateLeadingSpace(AStyle.ComputedLineHeight(AFont), TextMetrics));
  Metrics.Unite(TextMetrics);
  { with line-height: normal other fonts can make the line higher }
  IncludeUsedFonts := AStyle.LineHeight.IsAuto;
end;

procedure TInlineBoxState.EnsureTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
begin
  { the first text in the box does it }
  if TextMetrics.IsEmpty then
    ComputeTextMetrics(AStyle, AFont, Baseline);
end;

procedure TInlineBoxState.ResetTextMetrics;
begin
  Metrics := TFontHeight.Empty;
  TextMetrics := Metrics;
  TextTop := Default(TLayoutUnit);
  TextHeight := TextTop;
end;

procedure TInlineBoxState.AccumulateUsedFonts(Shape: TShapeResultView);
var
  Baseline: TFontBaseline;
  Data: TSimpleFontData;
  Used: TFontHeight;
begin
  { each font has its own height }
  Baseline := Style.GetFontBaseline;
  for Data in Shape.UsedFonts do
  begin
    Used := Data.FontMetrics.GetFontHeight(Baseline);
    { and the room that the font itself wants between lines }
    Used.AddLeading(CalculateLeadingSpace(Data.FontMetrics.FixedLineSpacing, Used));
    Metrics.Unite(Used);
  end;
end;

function TInlineBoxState.FindTextTop(Baseline: TFontBaseline): TLayoutUnit;
begin
  { known already, if there was text in it }
  if not TextMetrics.IsEmpty then
    Result := TextTop
  else if Font.PrimaryFont <> nil then
    Result := -Font.PrimaryFont.FontMetrics.FixedAscent(Baseline)
  else
    Result := Default(TLayoutUnit);
end;

{ TBoxData }

{ a further piece of a box that was cut }
constructor TBoxData.CreatePart(Source: TBoxData; Start, End_: LongInt);
begin
  inherited Create;
  FragmentStart := Start;
  FragmentEnd := End_;
  Item := Source.Item;
  Rect := Source.Rect;
end;

procedure TBoxData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
end;

function TBoxData.CreateBoxFragment(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
  IsOpaque: Boolean): TLayoutResult;
var
  Style, ChildStyle: TComputedStyle;
  Builder: TBoxFragmentBuilder;
  Geometry: TFragmentGeometry;
  Mode: TWritingMode;
  Child: TLogicalLineItem;
  I: LongInt;
begin
  Style := Item.Style;
  { an inline has the writing mode of its style }
  Mode := Style.GetWritingMode;
  Geometry := Default(TFragmentGeometry);
  { a negative margin may make it narrower than nothing }
  Geometry.BorderBoxSize := TLogicalSize.Create(Rect.Size.InlineSize.ClampNegativeToZero, Rect.Size.BlockSize);
  Geometry.Border := Borders.ToBoxStrut(IsFlippedLinesWritingMode(Mode));
  Geometry.Padding := Padding.ToBoxStrut(IsFlippedLinesWritingMode(Mode));
  Builder := TBoxFragmentBuilder.CreateForInline(Item.LayoutObject, Style, Space,
    TWritingDirectionMode.Create(Mode, TTextDirection.kLtr));
  Builder.SetGeometry(Geometry);
  { what it looks like }
  Builder.BoxType := TBoxType.kInlineBox;
  Builder.StyleVariant := Item.StyleVariant;
  Builder.IsOpaque := IsOpaque;
  { only sides that are there are drawn }
  Builder.SidesToInclude.InlineStart := HasLineLeftEdge and not IsOpaque;
  Builder.SidesToInclude.InlineEnd := HasLineRightEdge and not IsOpaque;
  Builder.SidesToInclude.BlockStart := not IsOpaque;
  Builder.SidesToInclude.BlockEnd := not IsOpaque;

  { what is directly in it: children of children are handed on by those themselves }
  I := FragmentStart;
  while I < FragmentEnd do
  begin
    Child := Line.Items[I];
    if Child.ChildrenCount > 0 then
      Inc(I, Child.ChildrenCount)
    else
      Inc(I);
    { with position: absolute it is looked after by the nearest box that holds it }
    if Child.OutOfFlowBox <> nil then
    begin
      Builder.AddOofInlineCandidate(TLayoutBox(Child.OutOfFlowBox), Child.Rect.Offset - Rect.Offset,
        Child.ContainerMode, LineHeight);
      { now it is taken, and the line must not take it too }
      Child.OutOfFlowBox := nil;
    end
    else if Child.LayoutResult <> nil then
    begin
      ChildStyle := Child.Fragment.Style;
      { the offset from before position: relative, as overflow is counted from there }
      Builder.PropagateFrom(Child.Fragment,
        Child.Rect.Offset - Rect.Offset - ComputeRelativeOffsetForInline(Space, ChildStyle),
        ComputeRelativeOffsetForOofInInline(Space, ChildStyle), nil);
    end;
  end;
  { those that found no place here go on to the box outside }
  Builder.MoveOofCandidatesToDescendants;
  Result := Builder.ToInlineBoxFragment;
end;

{ TInlineLayoutStateStack }

procedure TInlineLayoutStateStack.Trace(Visitor: TVisitor);
var
  State: TInlineBoxState;
  Box: TBoxData;
begin
  for State in FStack do
    Visitor.Trace(State);
  for Box in FBoxes do
    Visitor.Trace(Box);
end;

function TInlineLayoutStateStack.LineBoxState: TInlineBoxState;
begin
  Result := FStack[0];
end;

function TInlineLayoutStateStack.OnBeginPlaceItems(Block: TLayoutBlockFlow; Info: TLineInfo; Baseline: TFontBaseline;
  LineHeightQuirk: Boolean; Line: TLogicalLineItems): TInlineBoxState;
var
  Box, Usual: TInlineBoxState;
begin
  { the stack lives on from line to line }
  FHasBlockInInline := False;
  if FStack = nil then
    { the first line has nothing open but itself }
    FStack := [TInlineBoxState.Create]
  else
    { those that are still open from the line before }
    for Box in FStack do
    begin
      Box.FragmentStart := Line.Count;
      { a box that goes on in this line is drawn here again }
      if Box.NeedsBoxFragment then
        AddBoxFragmentPlaceholder(Box, Line, Baseline);
      { in quirks mode a line is only as high as what is in it }
      if LineHeightQuirk then
        Box.ResetTextMetrics
      else
        Box.Metrics := Box.TextMetrics;
      { only with box-decoration-break: clone each piece has its first edge }
      if Box.HasStartEdge then
        Box.HasStartEdge := Box.NeedsBoxFragment and (Box.Style.BoxDecorationBreak = Kw.kClone);
    end;

  { the first line may have another style }
  if LineBoxState.Style <> Info.LineStyle then
  begin
    LineBoxState.ResetStyle(Info.LineStyle, Block);
    if not LineHeightQuirk then
    begin
      LineBoxState.ComputeTextMetrics(Info.LineStyle, LineBoxState.Font, Baseline);
      { the usual style may be higher than that of the first line, and then it counts }
      if Info.UseFirstLineStyle and (Info.LineStyle <> Block.Style) and
        (Block.Style.ComputedLineHeight > Info.LineStyle.ComputedLineHeight) then
      begin
        Usual := TInlineBoxState.Create;
        Usual.ResetStyle(Block.Style, Block);
        Usual.ComputeTextMetrics(Block.Style, Block.Style.Font, Baseline);
        LineBoxState.TextMetrics := Usual.TextMetrics;
        LineBoxState.Metrics := Usual.Metrics;
      end;
    end;
  end;
  { the innermost one that is open }
  Result := FStack[High(FStack)];
end;

function TInlineLayoutStateStack.OnOpenTag(Item: TInlineItem; Piece: TInlineItemResult; Baseline: TFontBaseline;
  Line: TLogicalLineItems; MayNeedBoxFragment: Boolean): TInlineBoxState;
begin
  Result := TInlineBoxState.Create;
  System.Insert(Result, FStack, Length(FStack));
  Result.FragmentStart := Line.Count;
  Result.ResetStyle(Item.Style, Item.LayoutObject);
  { an inline begins here }
  Result.Item := Item;
  Result.HasStartEdge := True;
  Result.Margins := Piece.Margins;
  Result.Borders := Piece.Borders;
  Result.Padding := Piece.Padding;
  { whether it is drawn is known before }
  if MayNeedBoxFragment and Item.ShouldCreateBoxFragment then
  begin
    Result.NeedsBoxFragment := True;
    AddBoxFragmentPlaceholder(Result, Line, Baseline);
  end;
end;

function TInlineLayoutStateStack.OnCloseTag(Space: TConstraintSpace; Line: TLogicalLineItems; Box: TInlineBoxState;
  Baseline: TFontBaseline): TInlineBoxState;
begin
  { this one ends in this line }
  Box.HasEndEdge := True;
  EndBoxState(Space, High(FStack), Line, Baseline);
  SetLength(FStack, Length(FStack) - 1);
  { what comes next is in the one around it }
  Result := FStack[High(FStack)];
end;

procedure TInlineLayoutStateStack.OnEndPlaceItems(Space: TConstraintSpace; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  I: LongInt;
  Box: TBoxData;
begin
  { from inside to outside, since each adds to the height of the next }
  for I := High(FStack) downto 0 do
  begin
    { with box-decoration-break: clone it is closed for now }
    if FStack[I].NeedsBoxFragment and (FStack[I].Style.BoxDecorationBreak = Kw.kClone) then
      FStack[I].HasEndEdge := True;
    EndBoxState(Space, I, Line, Baseline);
  end;
  { now the places have been moved up or down }
  for Box in FBoxes do
    Box.Rect.Offset := Line.Items[Box.FragmentStart].Rect.Offset;
end;

procedure TInlineLayoutStateStack.EndBoxState(Space: TConstraintSpace; Index: LongInt; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  Box: TInlineBoxState;
  IsPending: Boolean;
begin
  { what is drawn, then where it goes, and at last what it means for the one outside }
  Box := FStack[Index];
  if Box.NeedsBoxFragment then
    AddBoxData(Space, Box, Line);
  { a box that waits adds its height later }
  IsPending := ApplyBaselineShift(Index, Line, Baseline);
  if (Index > 0) and not IsPending then
    FStack[Index - 1].Metrics.Unite(Box.Metrics);
end;

procedure TInlineLayoutStateStack.OnBlockInInline(const Metrics: TFontHeight; Line: TLogicalLineItems);
var
  Box: TInlineBoxState;
  Item: TLogicalLineItem;
begin
  FHasBlockInInline := True;
  { no text beside it, so all have the height of the block }
  for Box in FStack do
    Box.Metrics := Metrics;
  for Item in Line.Items do
  begin
    Item.Rect.Offset.BlockOffset := LayoutUnit(0);
    Item.Rect.Size.BlockSize := Metrics.LineHeight;
  end;
end;

procedure TInlineLayoutStateStack.AddBoxFragmentPlaceholder(Box: TInlineBoxState; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  Offset, Size: TLayoutUnit;
  Height: TFontHeight;
begin
  { a line without content does not get higher by it }
  Offset := LayoutUnit(0);
  Size := Offset;
  if not IsEmptyLine then
  begin
    { as high as its font, whatever is in it }
    Height := Default(TFontHeight);
    if Box.Font.PrimaryFont <> nil then
      Height := Box.Font.PrimaryFont.FontMetrics.GetFontHeight(Baseline);
    Offset := -Height.Ascent - (Box.Borders.LineOver + Box.Padding.LineOver);
    Size := Height.LineHeight + Box.Borders.BlockSum + Box.Padding.BlockSum;
  end;
  Line.Add(TLogicalLineItem.CreatePlaceholder(Offset, Size));
end;

procedure TInlineLayoutStateStack.AddBoxData(Space: TConstraintSpace; Box: TInlineBoxState; Line: TLogicalLineItems);
var
  Data: TBoxData;
  Placeholder: TLogicalLineItem;
  HasEdge: Boolean;
  Swapped, Advance: TLayoutUnit;
begin
  { the item that was kept when the box was opened }
  Placeholder := Line.Items[Box.FragmentStart];
  Data := TBoxData.Create;
  Data.FragmentStart := Box.FragmentStart;
  Data.FragmentEnd := Line.Count;
  Data.Item := Box.Item;
  Data.Rect.Size := Placeholder.Rect.Size;
  Data.Borders := Box.Borders;
  Data.Padding := Box.Padding;
  { the edges are those of the text direction, and are swapped below }
  if Box.HasStartEdge then
  begin
    Data.HasLineLeftEdge := True;
    Data.MarginLineLeft := Box.Margins.InlineStart;
    Data.MarginBorderPaddingLineLeft := Box.Margins.InlineStart + Box.Borders.InlineStart + Box.Padding.InlineStart;
  end
  { it goes on from the line before: nothing is drawn here }
  else
  begin
    Data.Borders.InlineStart := LayoutUnit(0);
    Data.Padding.InlineStart := LayoutUnit(0);
  end;
  if Box.HasEndEdge then
  begin
    Data.HasLineRightEdge := True;
    Data.MarginLineRight := Box.Margins.InlineEnd;
    Data.MarginBorderPaddingLineRight := Box.Margins.InlineEnd + Box.Borders.InlineEnd + Box.Padding.InlineEnd;
  end
  else
  begin
    Data.Borders.InlineEnd := LayoutUnit(0);
    Data.Padding.InlineEnd := LayoutUnit(0);
  end;
  { from here on it is left and right }
  if Box.Style.GetDirection = TTextDirection.kRtl then
  begin
    HasEdge := Data.HasLineLeftEdge;
    Data.HasLineLeftEdge := Data.HasLineRightEdge;
    Data.HasLineRightEdge := HasEdge;
    Swapped := Data.MarginLineLeft;
    Data.MarginLineLeft := Data.MarginLineRight;
    Data.MarginLineRight := Swapped;
    Swapped := Data.MarginBorderPaddingLineLeft;
    Data.MarginBorderPaddingLineLeft := Data.MarginBorderPaddingLineRight;
    Data.MarginBorderPaddingLineRight := Swapped;
  end;

  { more than the place itself is in it }
  if Data.FragmentEnd > Data.FragmentStart + 1 then
  begin
    System.Insert(Data, FBoxes, Length(FBoxes));
    Exit;
  end;
  { nothing is in it: then it is an item like others }
  Placeholder.Rect.Offset.InlineOffset := Placeholder.Rect.Offset.InlineOffset + Data.MarginLineLeft;
  Placeholder.Rect.Offset := Placeholder.Rect.Offset + ComputeRelativeOffsetForInline(Space, Data.Item.Style);
  Advance := Data.MarginBorderPaddingLineLeft + Data.MarginBorderPaddingLineRight;
  Data.Rect.Size.InlineSize := Advance - Data.MarginLineLeft - Data.MarginLineRight;
  { so it is made at once, and not at the end of the line }
  Placeholder.LayoutResult := Data.CreateBoxFragment(Space, Line, LayoutUnit(0));
  Placeholder.InlineSize := Advance;
end;

procedure TInlineLayoutStateStack.ChildInserted(Index: LongInt);
var
  State: TInlineBoxState;
  Box: TBoxData;
begin
  { an item before the box moves it, one within makes it longer }
  for State in FStack do
    if State.FragmentStart >= Index then
      Inc(State.FragmentStart);
  for Box in FBoxes do
  begin
    if Box.FragmentStart >= Index then
      Inc(Box.FragmentStart);
    if Box.FragmentEnd >= Index then
      Inc(Box.FragmentEnd);
  end;
end;

{ --- text in both directions }

procedure TInlineLayoutStateStack.PrepareForReorder(Line: TLogicalLineItems);
var
  Index, Inner, I: LongInt;
begin
  { inner boxes come before those around them }
  for Index := 1 to Length(FBoxes) do
    for I := FBoxes[Index - 1].FragmentStart to FBoxes[Index - 1].FragmentEnd - 1 do
    begin
      Inner := Line.Items[I].BoxDataIndex;
      { not in a box yet }
      if Inner = 0 then
      begin
        Line.Items[I].BoxDataIndex := Index;
        Continue;
      end;
      { goes outwards from the box that is known until this one is found }
      while Inner <> Index do
      begin
        if FBoxes[Inner - 1].ParentIndex = 0 then
        begin
          FBoxes[Inner - 1].ParentIndex := Index;
          Break;
        end;
        Inner := FBoxes[Inner - 1].ParentIndex;
      end;
    end;
end;

procedure TInlineLayoutStateStack.UpdateAfterReorder(Line: TLogicalLineItems);
var
  Box: TBoxData;
  Parts: TArray<TBoxData>;
  Index: LongInt;
begin
  if FBoxes = nil then
    Exit;
  { all ranges are found anew }
  for Box in FBoxes do
  begin
    Box.FragmentStart := 0;
    Box.FragmentEnd := 0;
  end;
  Parts := nil;
  { a box can now have several pieces, since its items need not be beside each other }
  Index := 0;
  while Index < Line.Count do
    Index := UpdateBoxDataFragmentRange(Line, Index, Parts);
  { the pieces were found from inside to outside and need sorting }
  if Parts <> nil then
    UpdateFragmentedBoxDataEdges(Parts);
end;

{ finds the items beside each other that are in one box }
function TInlineLayoutStateStack.UpdateBoxDataFragmentRange(Line: TLogicalLineItems; Index: LongInt;
  var Parts: TArray<TBoxData>): LongInt;
var
  BoxIndex, Start: LongInt;
  Item: TLogicalLineItem;
  Box, Part: TBoxData;
begin
  while Index < Line.Count do
  begin
    { not in any box }
    BoxIndex := Line.Items[Index].BoxDataIndex;
    if BoxIndex = 0 then
    begin
      Inc(Index);
      Continue;
    end;
    { the box that this item is in now }
    Box := FBoxes[BoxIndex - 1];
    { next time the item stands for the box around this one }
    Line.Items[Index].BoxDataIndex := Box.ParentIndex;
    Start := Index;
    Inc(Index);
    while Index < Line.Count do
    begin
      { a box within this one comes first: it hands its items over to this box }
      Item := Line.Items[Index];
      while (Item.BoxDataIndex > 0) and (Item.BoxDataIndex < BoxIndex) do
        UpdateBoxDataFragmentRange(Line, Index, Parts);
      if Item.BoxDataIndex <> BoxIndex then
        Break;
      Item.BoxDataIndex := Box.ParentIndex;
      Inc(Index);
    end;
    { the first piece of the box }
    if Box.FragmentEnd = 0 then
    begin
      Box.FragmentStart := Start;
      Box.FragmentEnd := Index;
    end
    { it was found before, so this is a further piece }
    else
    begin
      Part := TBoxData.CreatePart(Box, Start, Index);
      Part.FragmentedIndex := BoxIndex;
      System.Insert(Part, Parts, Length(Parts));
    end;
    { the same items must be looked at again for the box outside }
    if Box.ParentIndex > 0 then
      Exit(Start);
    Exit(Index);
  end;
  Result := Index;
end;

procedure TInlineLayoutStateStack.UpdateFragmentedBoxDataEdges(Parts: TArray<TBoxData>);
var
  I, J, At: LongInt;
  Part, Box, Last: TBoxData;
begin
  { sorted by the box, and then from left to right }
  for I := 1 to High(Parts) do
  begin
    Part := Parts[I];
    J := I;
    while (J > 0) and ((Parts[J - 1].FragmentedIndex > Part.FragmentedIndex) or
      { pieces are few, so this simple way is quick enough }
      ((Parts[J - 1].FragmentedIndex = Part.FragmentedIndex) and (Parts[J - 1].FragmentStart > Part.FragmentStart))) do
    begin
      Parts[J] := Parts[J - 1];
      Dec(J);
    end;
    Parts[J] := Part;
  end;

  { from the end, so that the indexes before stay right }
  for I := High(Parts) downto 0 do
  begin
    Part := Parts[I];
    At := Part.FragmentedIndex;
    Part.FragmentedIndex := 0;
    System.Insert(Part, FBoxes, At);
    { the boxes after it have moved by one }
    for Box in FBoxes do
      if Box.FragmentedIndex >= At then
        Inc(Box.FragmentedIndex);
    if FBoxes[At - 1].FragmentedIndex = 0 then
      FBoxes[At - 1].FragmentedIndex := At;
  end;
  { the right edge belongs to the last piece }
  for Box in FBoxes do
    { what the first piece knew about that edge goes over to the last one }
    if (Box.FragmentedIndex > 0) and Box.HasLineRightEdge then
    begin
      Last := FBoxes[Box.FragmentedIndex];
      Last.HasLineRightEdge := True;
      Last.MarginLineRight := Box.MarginLineRight;
      Last.MarginBorderPaddingLineRight := Box.MarginBorderPaddingLineRight;
      Last.Padding.InlineEnd := Box.Padding.InlineEnd;
      Box.HasLineRightEdge := False;
      Box.MarginLineRight := LayoutUnit(0);
      Box.MarginBorderPaddingLineRight := LayoutUnit(0);
      Box.Padding.InlineEnd := LayoutUnit(0);
    end;
end;

{ --- places along the line }

function TInlineLayoutStateStack.ComputeInlinePositions(Line: TLogicalLineItems; Position: TLayoutUnit;
  IgnoreEdges: Boolean): TLayoutUnit;
type
  TEdges = record
    Left, Right: TLayoutUnit;
  end;
var
  Item, First, Last: TLogicalLineItem;
  Box: TBoxData;
  Edges: TArray<TEdges>;
  Left, Right: TLayoutUnit;
begin
  { one after the other, each as wide as it is }
  for Item in Line.Items do
  begin
    { what it was moved by before, and must not count for the box }
    Item.MarginLineLeft := Item.Rect.Offset.InlineOffset;
    Item.Rect.Offset.InlineOffset := Item.Rect.Offset.InlineOffset + Position;
    if Item.HasFragment then
      Position := Position + Item.InlineSize;
  end;
  if FBoxes = nil then
    Exit(Position);

  { the borders and margins of boxes push everything after them on }
  if not IgnoreEdges then
    for Box in FBoxes do
    begin
      { all in the box and after it moves }
      if not Box.MarginBorderPaddingLineLeft.IsZero then
      begin
        Line.MoveInInlineDirection(Box.MarginBorderPaddingLineLeft, Box.FragmentStart, Line.Count);
        Position := Position + Box.MarginBorderPaddingLineLeft;
      end;
      { all after the box moves }
      if not Box.MarginBorderPaddingLineRight.IsZero then
      begin
        Line.MoveInInlineDirection(Box.MarginBorderPaddingLineRight, Box.FragmentEnd, Line.Count);
        Position := Position + Box.MarginBorderPaddingLineRight;
      end;
    end;

  { of boxes that begin or end at the same item }
  Edges := nil;
  SetLength(Edges, Line.Count);
  { inner boxes come first, so the outer ones can add their edges }
  for Box in FBoxes do
  begin
    First := Line.Items[Box.FragmentStart];
    Last := Line.Items[Box.FragmentEnd - 1];
    Left := First.Rect.Offset.InlineOffset - First.MarginLineLeft;
    Right := Last.Rect.Offset.InlineOffset - Last.MarginLineLeft + Last.InlineSize;
    { the box reaches over its borders and paddings, but not its margins }
    if not IgnoreEdges then
    begin
      Edges[Box.FragmentStart].Left := Edges[Box.FragmentStart].Left + Box.MarginBorderPaddingLineLeft;
      Edges[Box.FragmentEnd - 1].Right := Edges[Box.FragmentEnd - 1].Right + Box.MarginBorderPaddingLineRight;
      Left := Left + Box.MarginLineLeft;
      Right := Right - Box.MarginLineRight;
    end;
    { the edges of boxes within that begin at the same item }
    Left := Left - Edges[Box.FragmentStart].Left;
    Right := Right + Edges[Box.FragmentEnd - 1].Right;
    Box.Rect.Offset.InlineOffset := Left;
    Box.Rect.Size.InlineSize := Right - Left;
  end;
  Result := Position;
end;

procedure TInlineLayoutStateStack.ApplyRelativePositioning(Space: TConstraintSpace; Line: TLogicalLineItems);
var
  Moved: TArray<TLogicalOffset>;
  Box: TBoxData;
  Offset: TLogicalOffset;
  I: LongInt;
begin
  if FBoxes = nil then
    Exit;
  Moved := nil;
  SetLength(Moved, Line.Count);
  { a box within another is moved by both }
  for Box in FBoxes do
  begin
    Offset := ComputeRelativeOffsetForInline(Space, Box.Item.Style);
    for I := Box.FragmentStart to Box.FragmentEnd - 1 do
    begin
      Line.Items[I].Rect.Offset := Line.Items[I].Rect.Offset + Offset;
      Moved[I] := Moved[I] + Offset;
    end;
  end;
  { the box moves as far as its first item did }
  for Box in FBoxes do
    Box.Rect.Offset := Box.Rect.Offset + Moved[Box.FragmentStart];
end;

procedure TInlineLayoutStateStack.CreateBoxFragments(Space: TConstraintSpace; Line: TLogicalLineItems;
  const LineHeight: TLayoutUnit; IsOpaque: Boolean);
var
  Box: TBoxData;
  Item: TLogicalLineItem;
  Fragment: TLayoutResult;
  Start, End_: LongInt;
begin
  { inner boxes first, so that outer ones find them ready }
  for Box in FBoxes do
  begin
    Start := Box.FragmentStart;
    End_ := Box.FragmentEnd;
    Fragment := Box.CreateBoxFragment(Space, Line, LineHeight, IsOpaque);
    Item := Line.Items[Start];
    { the item that was kept takes the box }
    if Item.IsPlaceholder then
    begin
      Item.LayoutResult := Fragment;
      Item.Rect := Box.Rect;
      Item.ChildrenCount := End_ - Start;
      Continue;
    end;
    { a further piece of a box has no place of its own yet }
    Item := TLogicalLineItem.Create;
    Item.LayoutResult := Fragment;
    Item.Rect := Box.Rect;
    Item.ChildrenCount := End_ - Start + 1;
    Item.BidiLevel := 0;
    Line.Insert(Start, Item);
    ChildInserted(Start + 1);
  end;
  FBoxes := nil;
end;

{ --- vertical-align }

{ how far down an element of a text in an svg goes, for baseline-shift and alignment-baseline }
function TInlineLayoutStateStack.BaselineShiftInSVG(Index: LongInt): TLayoutUnit;

  { how far the line it is aligned to is from that of the font }
  function Alignment(Box: TInlineBoxState): TLayoutUnit;
  begin
    Result := LayoutUnit(0);
    if Box.Font.PrimaryFont <> nil then
      Result := Box.Font.PrimaryFont.FontMetrics.FixedAscent(Box.Style.GetFontBaseline) -
        Box.Font.PrimaryFont.FontMetrics.FixedAscent(Box.AlignmentType);
  end;

var
  Box: TInlineBoxState;
  Value: TCSSValue;
  FontSize: Single;
begin
  Box := FStack[Index];
  Value := Box.Style.BaselineShift;
  Result := LayoutUnit(0);
  { half the height of the font, down or up }
  if IsWordValue(Value, Kw.kSub) or IsWordValue(Value, Kw.kSuper) then
  begin
    if Box.Font.PrimaryFont <> nil then
      Result := LayoutUnit(Single(Box.Font.PrimaryFont.FontMetrics.FloatHeight / 2));
    if IsWordValue(Value, Kw.kSuper) and (Box.Font.PrimaryFont <> nil) then
      Result := LayoutUnit(Single(-Box.Font.PrimaryFont.FontMetrics.FloatHeight / 2));
  end
  { a length goes up if it is positive }
  else if not (Value is TCSSIdentifierValue) then
  begin
    FontSize := Box.Font.Description.ComputedPixelSize / Box.ScalingFactor;
    Result := LayoutUnit(Single(-SVGLengthOf(Value, Box.Style, FontSize) * Box.ScalingFactor));
  end;
  { then the lines of this one and the parent are put on each other }
  Result := Result + Alignment(Box);
  if Index > 0 then
    Result := Result - Alignment(FStack[Index - 1]);
end;

{ True if it can only be placed later }
function TInlineLayoutStateStack.ApplyBaselineShift(Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline):
  Boolean;
var
  Box, Parent: TInlineBoxState;
  Shift, FontSize, Height: TLayoutUnit;
  I, End_, Ancestor: LongInt;
  HasTopOrBottom: Boolean;
  Max: TFontHeight;
  Align: TVerticalAlign;
  Length_: TLength;

  { a child that waited is moved and makes this one higher }
  procedure MoveChild(var Child: TPendingPositions);
  begin
    Child.Metrics.Move(Shift);
    Box.Metrics.Unite(Child.Metrics);
    Line.MoveInBlockDirection(Shift, Child.FragmentStart, Child.FragmentEnd);
  end;

  { it is kept until the box that it depends on has its height }
  procedure MakePending(Target: TInlineBoxState);
  var
    Positions: TPendingPositions;
  begin
    Positions.FragmentStart := Box.FragmentStart;
    Positions.FragmentEnd := End_;
    Positions.Metrics := Box.Metrics;
    Positions.Align := Align;
    System.Insert(Positions, Target.Pending, Length(Target.Pending));
  end;

begin
  Result := False;
  { the block fills all of the line }
  if FHasBlockInInline then
    Exit;
  Box := FStack[Index];

  { what waited for the height of this one }
  if Box.Pending <> nil then
  begin
    HasTopOrBottom := False;
    { text-top and text-bottom depend only on the font, so they come first }
    for I := 0 to High(Box.Pending) do
    begin
      if Box.Pending[I].Metrics.IsEmpty then
        Box.Pending[I].Metrics := Default(TFontHeight);
      Shift := LayoutUnit(0);
      case Box.Pending[I].Align of
        TVerticalAlign.kTextTop:
          Shift := Box.Pending[I].Metrics.Ascent + Box.FindTextTop(Baseline);
        TVerticalAlign.kTextBottom:
          if Box.Font.PrimaryFont <> nil then
            Shift := Box.Font.PrimaryFont.FontMetrics.FixedDescent(Baseline) - Box.Pending[I].Metrics.Descent;
      { top and bottom come after that }
      else
        HasTopOrBottom := True;
        Continue;
      end;
      MoveChild(Box.Pending[I]);
    end;
    if HasTopOrBottom then
    begin
      { now the height without them is known }
      Max := MetricsForTopAndBottomAlign(Box, Line);
      for I := 0 to High(Box.Pending) do
      begin
        case Box.Pending[I].Align of
          TVerticalAlign.kTop: Shift := Box.Pending[I].Metrics.Ascent - Max.Ascent;
          TVerticalAlign.kBottom: Shift := Max.Descent - Box.Pending[I].Metrics.Descent;
        else
          Continue;
        end;
        MoveChild(Box.Pending[I]);
      end;
    end;
    Box.Pending := nil;
  end;

  { now the box itself, in the one around it }
  Align := VerticalAlignOf(Box.Style);
  End_ := Line.Count;
  { text in an svg has its own rules }
  if Box.IsSVG then
  begin
    if Box.FragmentStart = End_ then
      Exit;
    Shift := BaselineShiftInSVG(Index);
    if not Box.Metrics.IsEmpty then
      Box.Metrics.Move(Shift);
    Line.MoveInBlockDirection(Shift, Box.FragmentStart, End_);
    Exit;
  end;
  { it stays where it is }
  if (Align = TVerticalAlign.kBaseline) or (Box.FragmentStart = End_) or (Index = 0) then
    Exit;

  Parent := FStack[Index - 1];
  { how far down it goes }
  case Align of
    TVerticalAlign.kSub, TVerticalAlign.kSuper:
      begin
        { a fifth of the font size down or a third up, as other browsers do }
        FontSize := TLayoutUnit.FromFloatRound(Parent.Style.Font.Description.ComputedSize);
        if Align = TVerticalAlign.kSub then
          Shift := FontSize / 5 + LayoutUnit(1)
        else
          Shift := -(FontSize / 3 + LayoutUnit(1));
      end;
    { percentages are of the line-height of the box itself }
    TVerticalAlign.kLength:
      begin
        Length_ := ComputedLength(Box.Style.VerticalAlign, Box.Style.EffectiveZoom);
        if Length_.HasPercent then
          Height := Box.Style.ComputedLineHeight
        else
          Height := Box.TextMetrics.LineHeight;
        Shift := -ValueForLength(Length_, Height);
      end;
    { its middle to half the height of an x above the baseline }
    TVerticalAlign.kMiddle, TVerticalAlign.kBaselineMiddle:
      begin
        Shift := (Box.Metrics.Ascent - Box.Metrics.Descent) / 2;
        if (Align = TVerticalAlign.kMiddle) and (Parent.Style.Font.PrimaryFont <> nil) then
          Shift := Shift - TLayoutUnit.FromFloatRound(Parent.Style.Font.PrimaryFont.FontMetrics.XHeight / 2);
      end;
    TVerticalAlign.kTop, TVerticalAlign.kBottom:
      begin
        { the line, or the nearest box that is aligned in this way too }
        Ancestor := Index - 1;
        while (Ancestor > 0) and not (VerticalAlignOf(FStack[Ancestor].Style) in [TVerticalAlign.kTop,
          TVerticalAlign.kBottom]) do
          Dec(Ancestor);
        MakePending(FStack[Ancestor]);
        Exit(True);
      end;
  { text-top and text-bottom wait for the parent }
  else
    MakePending(Parent);
    Exit(True);
  end;
  { it moves with all that is in it }
  if not Box.Metrics.IsEmpty then
    Box.Metrics.Move(Shift);
  Line.MoveInBlockDirection(Shift, Box.FragmentStart, End_);
end;

function TInlineLayoutStateStack.MetricsForTopAndBottomAlign(Box: TInlineBoxState; Line: TLogicalLineItems):
  TFontHeight;
var
  Metrics, Part: TFontHeight;
  Data: TBoxData;
  Ascent: TLayoutUnit;
  Child: TPendingPositions;
begin
  { boxes that are closed count although they are not in Box.Metrics yet }
  Metrics := Box.Metrics;
  { the height that such a box has with its line-height }
  for Data in FBoxes do
  begin
    if VerticalAlignOf(Data.Item.Style) in [TVerticalAlign.kTop, TVerticalAlign.kBottom] then
      Continue;
    { the place is the upper side of the border box, above the baseline }
    Ascent := -Line.Items[Data.FragmentStart].Rect.Offset.BlockOffset;
    Part := TFontHeight.Create(Ascent - Data.Padding.LineOver,
      Data.Rect.Size.BlockSize - Ascent - Data.Padding.LineUnder);
    Part.AddLeading(CalculateLeadingSpace(Data.Item.Style.ComputedLineHeight, Part));
    Metrics.Unite(Part);
  end;
  { there is nothing else in the box }
  if Metrics.IsEmpty then
    Metrics := Default(TFontHeight);

  Result := Metrics;
  { a child that is higher makes room on the side it is not aligned to }
  for Child in Box.Pending do
    if (Child.Align in [TVerticalAlign.kTop, TVerticalAlign.kBottom]) and
      (Child.Metrics.LineHeight > Result.LineHeight) then
      if Child.Align = TVerticalAlign.kTop then
        Result := TFontHeight.Create(Metrics.Ascent, Child.Metrics.LineHeight - Metrics.Ascent)
      else
        Result := TFontHeight.Create(Child.Metrics.LineHeight - Metrics.Descent, Metrics.Descent);
end;

end.
