{ blink.layout_result - what comes out of laying out a box: its size, what is in it and where. After Chromium 150's
  third_party/blink/renderer/core/layout/physical_fragment.h, physical_box_fragment.h, physical_fragment_link.h,
  layout_result.h, oof_positioned_node.h, logical_box_fragment.cc, inline/physical_line_box_fragment.h,
  inline/inline_break_token.h and inline/fragment_item.h. Copyright 2017 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Nothing is packed to save memory, and a box is never in more than one piece, as there are no pages and columns
    yet.
  - Nothing for finger scrolling, anchors and hit tests. What sticks out of a box is worked out when it is drawn.
  - A list of the items in lines is a plain array. They keep their place in the box whose lines they are in. }
unit blink.layout_result;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.text_direction, blink.writing_mode, blink.font_metrics,
  blink.shape_result, blink.computed_style, blink.layout_geometry, blink.exclusion_space, blink.layout_object,
  blink.constraint_space, blink.font, blink.svg_text_data;

type
  { those from kAtomicInline on have floats and margins of their own }
  TBoxType = (kNormalBox, kInlineBox, kAtomicInline, kFloating, kOutOfFlow, kBlockFlowRoot, kRenderedLegend);

  { with what style it is drawn: the usual one, that of a first line, or for an ellipsis that of the block }
  TStyleVariant = (kStandard, kFirstLine, kEllipsis, kFirstLineEllipsis);

  TPhysicalFragment = class;
  TPhysicalBoxFragment = class;
  TPhysicalLineBoxFragment = class;
  TLayoutResult = class;

  TPhysicalFragmentLink = record
    Fragment: TPhysicalFragment;
    Offset: TPhysicalOffset;
  end;

  { one with position: absolute or fixed, on the way to the box that it is placed against }
  TPhysicalOofNode = record
    Box: TLayoutBox;
    StaticPosition: TPhysicalStaticPosition;
    { if that is an inline: which one }
    InlineContainer: TLayoutInline;
  end;

  { a place among the items }
  TInlineItemTextIndex = record
    ItemIndex, TextOffset: LongInt;
    class function Create(AnItemIndex, ATextOffset: LongInt): TInlineItemTextIndex; static; inline;
    function IsZero: Boolean; inline;
    class operator Equal(const A, B: TInlineItemTextIndex): Boolean; inline;
    class operator NotEqual(const A, B: TInlineItemTextIndex): Boolean; inline;
    class operator LessThan(const A, B: TInlineItemTextIndex): Boolean; inline;
    class operator GreaterThanOrEqual(const A, B: TInlineItemTextIndex): Boolean; inline;
  end;

  { the lines go on from there }
  TInlineBreakToken = class(TGarbageCollected)
  public
    Start: TInlineItemTextIndex;
    { nil at the very end }
    Style: TComputedStyle;
    IsForcedBreak, UseFirstLineStyle, HasClonedBoxDecorations, IsPastFirstFormattedLine: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TPhysicalFragment = class abstract(TGarbageCollected)
  public
    LayoutObject: TLayoutObject;
    StyleVariant: TStyleVariant;
    Size: TPhysicalSize;
    Children: TArray<TPhysicalFragmentLink>;
    OofDescendants: TArray<TPhysicalOofNode>;
    IsHiddenForPaint: Boolean;
    IsBlockInInline: Boolean;
    HasFloatingDescendantsForPaint: Boolean;
    HasAdjoiningObjectDescendants: Boolean;
    DependsOnPercentageBlockSize: Boolean;
    MayHaveDescendantAboveBlockStart: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IsBox: Boolean; inline;
    function IsLineBox: Boolean; inline;
    function IsFloating: Boolean;
    function IsOutOfFlow: Boolean;
    function IsFormattingContextRoot: Boolean;
    function Style: TComputedStyle;
    function LogicalSize(const Mode: TWritingDirectionMode): TLogicalSize;
  end;

  TFragmentItemType = (kText, kLine, kBox);
  TTextItemType = (kNormal, kForcedLineBreak, kFlowControl, kSymbolMarker);

  { a piece of text, a line, or an inline box or one that stands in a line. What is in a line or an inline box follows
    it }
  TFragmentItem = class(TGarbageCollected)
  public
    ItemType: TFragmentItemType;
    LayoutObject: TLayoutObject;
    StyleVariant: TStyleVariant;
    { in the box with the lines }
    Rect: TPhysicalRect;
    { with itself }
    DescendantsCount: LongInt;
    IsHiddenForPaint: Boolean;
    BidiLevel: Byte;

    { --- text }
    TextType: TTextItemType;
    { hyphens and ellipses have it here, others in the text of the box }
    IsGeneratedText: Boolean;
    GeneratedText: UnicodeString;
    StartOffset, EndOffset: LongInt;
    { nil for line feeds and such }
    ShapeResult: TShapeResultView;

    { a line, or a box. An inline box with nothing in it that shows has none }
    Line: TPhysicalLineBoxFragment;
    Box: TPhysicalBoxFragment;
    { of letters in an svg. nil elsewhere }
    SVG: TSVGTextFragment;
    procedure Trace(Visitor: TVisitor); override;
    function Style: TComputedStyle;
    { of letters in an svg it is as large as they are on the screen }
    function Font: TFont;
    { of the first or the usual line }
    function Text(Container: TPhysicalBoxFragment): UnicodeString;
  end;

  TFragmentItems = class(TGarbageCollected)
  public
    Items: TArray<TFragmentItem>;
    { of all lines, and of the first if it differs because of ::first-line }
    TextContent, FirstLineTextContent: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TPhysicalBoxFragment = class(TPhysicalFragment)
  public
    BoxType: TBoxType;
    Border, Padding, Margins: TPhysicalBoxStrut;
    { nil if it has no lines }
    Items: TFragmentItems;
    { in the direction of the blocks. No value if there are no lines. For others there are FirstBaselineFor and
      LastBaselineFor }
    FirstBaseline, LastBaseline: TOptionalUnit;
    UseLastBaselineForInlineBaseline: Boolean;
    IsPaintedAtomically: Boolean;
    IsInlineFormattingContext: Boolean;
    IsFieldsetContainer: Boolean;
    IsTablePart: Boolean;
    HasMovedChildren: Boolean;
    { of an inline around a block: it is not drawn }
    IsOpaque: Boolean;
    { which borders and paddings an inline box has here. Others are in another line }
    IncludeTop, IncludeRight, IncludeBottom, IncludeLeft: Boolean;
    { around all children and their margins. Only for a box that scrolls }
    HasInflowBounds: Boolean;
    InflowBounds: TPhysicalRect;
    { once blink.scrollable_overflow has been asked }
    HasScrollableOverflow: Boolean;
    ScrollableOverflow: TPhysicalRect;
    { of tables: borders that are shared, columns, and so on; and what is between the items of grids }
    TableData, GapData: TGarbageCollected;
    HasCollapsedBorders: Boolean;
    TableCellColumnIndex: LongInt;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function ContentOffset: TPhysicalOffset;
    function IsTable: Boolean;
    { no value too if lines of that mode run across those of this box }
    function FirstBaselineFor(const Mode: TWritingDirectionMode): TOptionalUnit;
    function LastBaselineFor(const Mode: TWritingDirectionMode): TOptionalUnit;
    { how much of it is above and below the baseline when it stands in a line }
    function BaselineMetrics(const Mode: TWritingDirectionMode; const LineMargins: TLineBoxStrut;
      Baseline: TFontBaseline): TFontHeight;
    { must it stand on its lower edge in a line although it has lines? }
    function ForceInlineBaselineSynthesis: Boolean;
  end;

  TPhysicalLineBoxFragment = class(TPhysicalFragment)
  public
    { without anything that takes room: no line at all }
    IsEmpty: Boolean;
    Metrics: TFontHeight;
    BaseDirection: TTextDirection;
    HasHanging: Boolean;
    { nil for the last line }
    BreakToken: TInlineBreakToken;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { others than kSuccess ask for something to be done again }
  TLayoutStatus = (kSuccess, kBfcBlockOffsetResolved, kNeedsLineClampRelayout, kAlgorithmSpecific);

  TLayoutResult = class(TGarbageCollected)
  public
    Status: TLayoutStatus;
    { nil unless it is a success }
    Fragment: TPhysicalFragment;
    Space: TConstraintSpace;
    ExclusionSpace: TExclusionSpace;
    BfcLineOffset: TLayoutUnit;
    { no value: it is so empty that its margins above and below are one }
    BfcBlockOffset: TOptionalUnit;
    { of a line that floats push down }
    LineBoxBfcBlockOffset: TOptionalUnit;
    EndMarginStrut: TMarginStrut;
    IntrinsicBlockSize: TLayoutUnit;
    ClearanceAfterLine: TOptionalUnit;
    AnnotationOverflow, BlockEndAnnotationSpace, AnnotationBlockOffsetAdjustment: TLayoutUnit;
    AdjoiningObjectTypes: TAdjoiningObjectTypes;
    IsSelfCollapsing, IsPushedByFloats: Boolean;
    IsInitialBlockSizeIndefinite: Boolean;
    HasDescendantThatDependsOnPercentageBlockSize: Boolean;
    LinesUntilClamp: LongInt;
    WouldBeLastLineIfNotForEllipsis: Boolean;
    { of one with position: absolute, for the box that it is placed against }
    OofOffset: TLogicalOffset;
    OofInsets: TBoxStrut;
    { what grids and tables find out }
    AlgorithmData: TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
    function Box: TPhysicalBoxFragment;
    function Line: TPhysicalLineBoxFragment;
  end;

function StyleOfVariant(Of_: TLayoutObject; Variant: TStyleVariant): TComputedStyle;

implementation

uses blink.css_value_keywords, blink.css_property_names, blink.layout_style;

{ TInlineItemTextIndex }

class function TInlineItemTextIndex.Create(AnItemIndex, ATextOffset: LongInt): TInlineItemTextIndex;
begin
  Result.ItemIndex := AnItemIndex;
  Result.TextOffset := ATextOffset;
end;

function TInlineItemTextIndex.IsZero: Boolean;
begin
  Result := (ItemIndex = 0) and (TextOffset = 0);
end;

class operator TInlineItemTextIndex.Equal(const A, B: TInlineItemTextIndex): Boolean;
begin
  Result := (A.TextOffset = B.TextOffset) and (A.ItemIndex = B.ItemIndex);
end;

class operator TInlineItemTextIndex.NotEqual(const A, B: TInlineItemTextIndex): Boolean;
begin
  Result := (A.TextOffset <> B.TextOffset) or (A.ItemIndex <> B.ItemIndex);
end;

class operator TInlineItemTextIndex.LessThan(const A, B: TInlineItemTextIndex): Boolean;
begin
  Result := (A.TextOffset < B.TextOffset) or (A.ItemIndex < B.ItemIndex);
end;

class operator TInlineItemTextIndex.GreaterThanOrEqual(const A, B: TInlineItemTextIndex): Boolean;
begin
  Result := (A.TextOffset >= B.TextOffset) and (A.ItemIndex >= B.ItemIndex);
end;

procedure TInlineBreakToken.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Style);
end;

{ --- TPhysicalFragment --- }

procedure TPhysicalFragment.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  Visitor.Trace(LayoutObject);
  for I := 0 to High(Children) do
    Visitor.Trace(Children[I].Fragment);
  for I := 0 to High(OofDescendants) do
  begin
    Visitor.Trace(OofDescendants[I].Box);
    Visitor.Trace(OofDescendants[I].InlineContainer);
  end;
end;

function TPhysicalFragment.IsBox: Boolean;
begin
  Result := ClassType = TPhysicalBoxFragment;
end;

function TPhysicalFragment.IsLineBox: Boolean;
begin
  Result := ClassType = TPhysicalLineBoxFragment;
end;

function TPhysicalFragment.IsFloating: Boolean;
begin
  Result := IsBox and (TPhysicalBoxFragment(Self).BoxType = TBoxType.kFloating);
end;

function TPhysicalFragment.IsOutOfFlow: Boolean;
begin
  Result := IsBox and (TPhysicalBoxFragment(Self).BoxType = TBoxType.kOutOfFlow);
end;

function StyleOfVariant(Of_: TLayoutObject; Variant: TStyleVariant): TComputedStyle;
begin
  if (Variant in [TStyleVariant.kEllipsis, TStyleVariant.kFirstLineEllipsis]) and not Of_.IsLayoutBlockFlow and
    (Of_.ContainingBlock <> nil) then
    Of_ := Of_.ContainingBlock;
  Result := Of_.StyleFor(Variant in [TStyleVariant.kFirstLine, TStyleVariant.kFirstLineEllipsis]);
end;

function TPhysicalFragment.IsFormattingContextRoot: Boolean;
begin
  Result := IsBox and (TPhysicalBoxFragment(Self).BoxType >= TBoxType.kAtomicInline);
end;

function TPhysicalFragment.Style: TComputedStyle;
begin
  Result := StyleOfVariant(LayoutObject, StyleVariant);
end;

function TPhysicalFragment.LogicalSize(const Mode: TWritingDirectionMode): TLogicalSize;
begin
  Result := ToLogicalSize(Size, Mode.WritingMode);
end;

{ --- items --- }

procedure TFragmentItem.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(LayoutObject);
  Visitor.Trace(ShapeResult);
  Visitor.Trace(Line);
  Visitor.Trace(Box);
  Visitor.Trace(SVG);
end;

function TFragmentItem.Font: TFont;
begin
  Result := LayoutObject.FontOf(Style);
end;

function TFragmentItem.Style: TComputedStyle;
begin
  Result := StyleOfVariant(LayoutObject, StyleVariant);
end;

function TFragmentItem.Text(Container: TPhysicalBoxFragment): UnicodeString;
begin
  if IsGeneratedText then
    Exit(GeneratedText);
  if (StyleVariant = TStyleVariant.kFirstLine) and (Container.Items.FirstLineTextContent <> '') then
    Result := Copy(Container.Items.FirstLineTextContent, StartOffset + 1, EndOffset - StartOffset)
  else
    Result := Copy(Container.Items.TextContent, StartOffset + 1, EndOffset - StartOffset);
end;

procedure TFragmentItems.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(Items) do
    Visitor.Trace(Items[I]);
end;

{ --- TPhysicalBoxFragment --- }

constructor TPhysicalBoxFragment.Create;
begin
  inherited Create;
  IncludeTop := True;
  IncludeRight := True;
  IncludeBottom := True;
  IncludeLeft := True;
end;

procedure TPhysicalBoxFragment.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Items);
  Visitor.Trace(TableData);
  Visitor.Trace(GapData);
end;

function TPhysicalBoxFragment.ContentOffset: TPhysicalOffset;
begin
  Result := (Border + Padding).Offset;
end;

function TPhysicalBoxFragment.IsTable: Boolean;
begin
  Result := IsTablePart and LayoutObject.IsTable;
end;

function TPhysicalBoxFragment.ForceInlineBaselineSynthesis: Boolean;
begin
  Result := UseLastBaselineForInlineBaseline and TLayoutBox(LayoutObject).IsScrollContainer and
    not Style.IgnoresOverflowForBaseline;
end;

{ what scrolls has its baseline within it, wherever the line is }
function ClampedBaseline(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  const Baseline: TOptionalUnit): TOptionalUnit;
begin
  if Fragment.Style.GetWritingMode <> Mode.WritingMode then
    Exit(TOptionalUnit.None);
  Result := Baseline;
  if Result.HasValue and Fragment.LayoutObject.IsBox and TLayoutBox(Fragment.LayoutObject).IsScrollContainer then
    Result := MaxUnit(LayoutUnit(0), MinUnit(Result.Value, Fragment.LogicalSize(Mode).BlockSize));
end;

function TPhysicalBoxFragment.FirstBaselineFor(const Mode: TWritingDirectionMode): TOptionalUnit;
begin
  Result := ClampedBaseline(Self, Mode, FirstBaseline);
end;

function TPhysicalBoxFragment.LastBaselineFor(const Mode: TWritingDirectionMode): TOptionalUnit;
begin
  Result := ClampedBaseline(Self, Mode, LastBaseline);
end;

function TPhysicalBoxFragment.BaselineMetrics(const Mode: TWritingDirectionMode; const LineMargins: TLineBoxStrut;
  Baseline: TFontBaseline): TFontHeight;
var
  Position: TOptionalUnit;
  BlockSize, Height: TLayoutUnit;
  Strut, BorderPadding: TLineBoxStrut;
begin
  BlockSize := LogicalSize(Mode).BlockSize;
  case Style.BaselineSource of
    TCSSValueID.kFirst: Position := FirstBaselineFor(Mode);
    TCSSValueID.kLast: Position := LastBaselineFor(Mode);
  else
    if not ForceInlineBaselineSynthesis then
      if UseLastBaselineForInlineBaseline then
        Position := LastBaselineFor(Mode)
      else
        Position := FirstBaselineFor(Mode);
  end;
  if Position.HasValue then
  begin
    if Mode.IsFlippedLines then
      Result := TFontHeight.Create(BlockSize - Position.Value, Position.Value)
    else
      Result := TFontHeight.Create(Position.Value, BlockSize - Position.Value);
    Result.Ascent := Result.Ascent + LineMargins.LineOver;
    Result.Descent := Result.Descent + LineMargins.LineUnder;
    Exit;
  end;
  { its lower edge, or the middle }
  Strut := LineMargins;
  Height := BlockSize;
  case Style.BaselineEdge of
    TBaselineEdge.kMarginBox:
    begin
      Height := Height + Strut.BlockSum;
      Strut := Default(TLineBoxStrut);
    end;
    TBaselineEdge.kContentBox:
    begin
      BorderPadding := TLineBoxStrut.Create(ToLogicalStrut(Border + Padding, Mode), Mode.IsFlippedLines);
      Height := (Height - BorderPadding.BlockSum).ClampNegativeToZero;
      Strut.LineOver := Strut.LineOver + BorderPadding.LineOver;
      Strut.LineUnder := Strut.LineUnder + BorderPadding.LineUnder;
    end;
  end;
  if Baseline = kAlphabeticBaseline then
    Result := TFontHeight.Create(Height, LayoutUnit(0))
  else
    Result := TFontHeight.Create(Height - Height / 2, Height / 2);
  Result.Ascent := Result.Ascent + Strut.LineOver;
  Result.Descent := Result.Descent + Strut.LineUnder;
end;

{ --- the rest --- }

procedure TPhysicalLineBoxFragment.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(BreakToken);
end;

procedure TLayoutResult.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Fragment);
  Visitor.Trace(Space);
  ExclusionSpace.Trace(Visitor);
  Visitor.Trace(AlgorithmData);
end;

function TLayoutResult.Box: TPhysicalBoxFragment;
begin
  Result := Fragment as TPhysicalBoxFragment;
end;

function TLayoutResult.Line: TPhysicalLineBoxFragment;
begin
  Result := Fragment as TPhysicalLineBoxFragment;
end;

end.
