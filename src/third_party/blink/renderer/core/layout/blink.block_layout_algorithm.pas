{ blink.block_layout_algorithm - puts blocks one below the other, with floats beside them, and lines. After Chromium
  150's third_party/blink/renderer/core/layout/block_layout_algorithm.*, block_layout_algorithm_utils.* and
  list/unpositioned_list_marker.*. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  Margins that touch each other become one. So where a block begins is not known until something in it takes room,
  which may be deep within. Until then its floats are laid out where the block probably is. If that was wrong, the
  layout is given up with the right place in the result, and is done again.

  What is different here:
  - Nothing for pages and columns, and for lines that stay the same when a page changes.
  - text-box-trim and margin-trim are still to come. }
unit blink.block_layout_algorithm;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.computed_style, blink.layout_geometry, blink.exclusion_space,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.fragment_builder, blink.length_utils,
  blink.inline_node, blink.block_node;

type
  { where the next child goes }
  TPreviousInflowPosition = record
    { below what has been placed so far, from the upper edge of this block }
    LogicalBlockOffset: TLayoutUnit;
    { margins that wait for the next thing that takes room }
    MarginStrut: TMarginStrut;
    { room for ruby. Negative if it is used already }
    BlockEndAnnotationSpace: TLayoutUnit;
    { an empty child was pushed down by floats. Then its margin may not leave this block }
    SelfCollapsingChildHadClearance: Boolean;
  end;

  { what is known about a child before it is laid out }
  TInflowChildData = record
    { where it probably is in the formatting context. For blocks above which nothing has taken room it is a guess }
    BfcOffsetEstimate: TBfcOffset;
    { with the upper margin of the child }
    MarginStrut: TMarginStrut;
    Margins: TBoxStrut;
    IsPushedByFloats: Boolean;
  end;

  { as align-content says. Safe: what is too large does not stick out above }
  TBlockContentAlignment = (kStart, kBaseline, kSafeCenter, kUnsafeCenter, kSafeEnd, kUnsafeEnd);

  TBlockLayoutAlgorithm = class(TLayoutAlgorithm)
  private
    { what percentages in children are of. For images it can be another size }
    FChildPercentageSize, FReplacedChildPercentageSize: TLogicalSize;
    FIntrinsicBlockSize: TLayoutUnit;
    { floats were laid out for a guessed place. If the place is another one, all is done again }
    FAbortWhenBfcBlockOffsetUpdated: Boolean;
    { line-clamp: only so many lines are shown }
    FClampsLines, FIgnoresLineClamp: Boolean;
    FLinesUntilClamp: LongInt;
    { an ellipsis ends the text, so what comes later is not counted }
    FIgnoresFurtherLines: Boolean;
    { below the last line that counts }
    FIsClamped: Boolean;
    FPositionWhenClamped: TPreviousInflowPosition;
    { kept from one line to the next, so that the text is not looked at from its beginning again }
    FContext: TInlineChildLayoutContext;

    function LayoutChildren: TLayoutResult;
    { what is done once all children have their places }
    function FinishLayout(Previous: TPreviousInflowPosition): TLayoutResult;
    { one that is placed by hand takes no room here. Only the place where it would be is kept }
    procedure HandleOutOfFlow(const Previous: TPreviousInflowPosition; Child: TLayoutBox);
    { a float goes to the side, and lines beside it get shorter }
    procedure HandleFloat(const Previous: TPreviousInflowPosition; Child: TLayoutBox);
    { a child whose floats and margins stay within, so it goes beside floats like a box }
    function HandleNewFormattingContext(const Child: TLayoutInputNode; var Previous: TPreviousInflowPosition):
      TLayoutStatus;
    { nil if AbortIfCleared, and it has to go below floats }
    function LayoutNewFormattingContext(const Child: TLayoutInputNode; const ChildData: TInflowChildData;
      Origin: TBfcOffset; AbortIfCleared: Boolean; out ChildBfcOffset: TBfcOffset; out ResolvedMargins: TBoxStrut):
      TLayoutResult;
    { all other children: blocks whose margins can join with those here, and lines }
    function HandleInflow(const Child: TLayoutInputNode; var BreakToken: TInlineBreakToken;
      var Previous: TPreviousInflowPosition): TLayoutStatus;

    { of this block, or where it is thought to be as long as that is not known }
    function BfcBlockOffset: TLayoutUnit;
    { where the border of a next child would begin, if it had no margin }
    function NextBorderEdge(const Previous: TPreviousInflowPosition): TLayoutUnit;
    { False if the layout has to be done again }
    function ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition; Offset: TLayoutUnit;
      const Forced: TOptionalUnit): Boolean; overload;
    function ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition; const Offset: TLayoutUnit): Boolean;
      overload;
    function ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition): Boolean; overload;

    { what a percentage in the child is of }
    function PercentageSizeFor(const Child: TLayoutInputNode): TLogicalSize;
    { is the child as wide as this block, or only as its content? }
    function InlineAutoBehaviorOf(const Child: TLayoutInputNode; IsInParallelFlow: Boolean): TAutoSizeBehavior;
    { AdditionalLineOffset: how far alignment moves it, apart from the margins }
    function CalculateMargins(const Child: TLayoutInputNode; IsNewFc: Boolean; out AdditionalLineOffset: TLayoutUnit):
      TBoxStrut;
    function ComputeChildData(const Previous: TPreviousInflowPosition; const Child: TLayoutInputNode;
      IsNewFc: Boolean): TInflowChildData;
    { the room for the child, and all that it has to know of what is around it }
    function CreateChildSpace(const Child: TLayoutInputNode; const ChildData: TInflowChildData;
      const Available: TLogicalSize; IsNewFc: Boolean; const ChildBfcBlockOffset: TOptionalUnit;
      HasClearancePastAdjoiningFloats: Boolean; const BlockStartAnnotationSpace: TLayoutUnit): TConstraintSpace;
    { where the next child goes, after this one }
    function ComputeInflowPosition(const Previous: TPreviousInflowPosition; const Child: TLayoutInputNode;
      const ChildData: TInflowChildData; const ChildBfcBlockOffset: TOptionalUnit; const LogicalOffset: TLogicalOffset;
      ChildResult: TLayoutResult; HadClearance: Boolean): TPreviousInflowPosition;
    { floats and margins are counted from the left, places in a box from where its lines begin }
    function LogicalInlineOffset(const ChildLineOffset, ParentLineOffset, ChildInlineSize: TLayoutUnit): TLayoutUnit;
    { where a child is at one side, in the middle or as justify-self says }
    function AlignmentOffset(ChildStyle: TComputedStyle; const Available, ChildInlineSize: TLayoutUnit;
      const Margins: TBoxStrut): TLayoutUnit;
    { is there a reason to move a child to a side at all? }
    function NeedsAlignment(ChildStyle: TComputedStyle): Boolean;

    { the first and the last baseline in this block are kept for whoever puts it into a line }
    procedure PropagateBaselineFromLine(Line: TPhysicalLineBoxFragment; const BlockOffset: TLayoutUnit);
    procedure PropagateBaselineFromBlock(Child: TPhysicalBoxFragment; const Margins: TBoxStrut;
      const BlockOffset: TLayoutUnit);
    procedure SetBaselineOfEmptyLine;
    { one or more lines fewer that may still be shown }
    procedure UpdateLineClamp(ChildResult: TLayoutResult; const Previous: TPreviousInflowPosition);
    { what the root and the body in quirks mode take off the height of the window }
    function QuirkyBodyMarginSum(const EndStrut: TMarginStrut): TLayoutUnit;

    { gives a list marker its place beside Content, if that has a line. False: do the layout again }
    function PositionOrPropagateListMarker(Content: TPhysicalFragment; var ContentOffset: TLogicalOffset;
      var Previous: TPreviousInflowPosition): Boolean;
    { the list item has no text, so the marker makes a line of its own }
    function PositionListMarkerWithoutLines(var Previous: TPreviousInflowPosition): Boolean;
    function LayoutListMarker(Marker: TLayoutBox): TLayoutResult;
    { the text that says what to write into a field }
    procedure LayoutPlaceholder(Placeholder: TLayoutBox; var Previous: TPreviousInflowPosition);
    { a marker at the side of the text has to get out of the way of floats too }
    function OffsetBesideFloats(Marker: TLayoutBox; const BlockOffset: TLayoutUnit): TLayoutUnit;
  public
    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry); override;
    procedure Trace(Visitor: TVisitor); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

{ how what is in a box is moved if the box is higher }
function ComputeContentAlignment(Style: TComputedStyle; LikeTableCell: Boolean): TBlockContentAlignment;
{ where an inline would begin }
function OutOfFlowStaticInlineLevelOffset(ContainerStyle: TComputedStyle; const Origin: TBfcOffset;
  ExclusionSpace: TExclusionSpace; const AvailableInlineSize: TLayoutUnit): TLayoutUnit;

implementation

uses
  blink.length, blink.length_functions, blink.font_metrics, blink.simple_font_data, blink.writing_mode,
  blink.text_direction, blink.css_value, blink.css_value_keywords, blink.dom, blink.qualified_name,
  blink.computed_style_constants,
  blink.style_alignment, blink.layout_style, blink.floats_utils, blink.table_layout_utils,
  blink.list_marker, blink.form_state, blink.shadow_elements;

type
  Kw = TCSSValueID;

function ComputeContentAlignment(Style: TComputedStyle; LikeTableCell: Boolean): TBlockContentAlignment;
var
  Alignment: TContentAlignment;
  Position: TContentPosition;
  IsSafe: Boolean;
begin
  { several ways to share room mean the same when there is only one thing to move }
  Alignment := ToContentAlignment(Style.AlignContent);
  Position := Alignment.Position;
  IsSafe := Alignment.Overflow <> TOverflowAlignment.kUnsafe;
  { between: at the start. Around and evenly: in the middle }
  case Alignment.Distribution of
    TContentDistribution.kSpaceBetween, TContentDistribution.kStretch: Position := TContentPosition.kFlexStart;
    TContentDistribution.kSpaceAround, TContentDistribution.kSpaceEvenly:
      begin
        Position := TContentPosition.kCenter;
        IsSafe := True;
      end;
  end;
  if Position = TContentPosition.kLastBaseline then
  begin
    Position := TContentPosition.kEnd;
    IsSafe := True;
  end;
  { a cell without align-content goes by vertical-align }
  if (Position = TContentPosition.kNormal) and LikeTableCell then
  begin
    IsSafe := True;
    if IsWordValue(Style.VerticalAlign, Kw.kTop) then
      Position := TContentPosition.kStart
    else if IsWordValue(Style.VerticalAlign, Kw.kMiddle) then
      Position := TContentPosition.kCenter
    else if IsWordValue(Style.VerticalAlign, Kw.kBottom) then
      Position := TContentPosition.kEnd
    else
      Position := TContentPosition.kBaseline;
  end;
  case Position of
    TContentPosition.kCenter:
      if IsSafe then
        Result := TBlockContentAlignment.kSafeCenter
      else
        Result := TBlockContentAlignment.kUnsafeCenter;
    TContentPosition.kEnd, TContentPosition.kFlexEnd:
      if IsSafe then
        Result := TBlockContentAlignment.kSafeEnd
      else
        Result := TBlockContentAlignment.kUnsafeEnd;
    TContentPosition.kBaseline: Result := TBlockContentAlignment.kBaseline;
  else
    Result := TBlockContentAlignment.kStart;
  end;
end;

{ once the height is known: moves everything down if the content is lower than the box }
procedure AlignBlockContent(Builder: TBoxFragmentBuilder; const ContentBlockSize: TLayoutUnit);
var
  Alignment: TBlockContentAlignment;
  Free: TLayoutUnit;
  Element: TElement;
begin
  { a button, for one, has its text in the middle }
  if Builder.Style.InternalAlignContentBlock = Kw.kCenter then
  begin
    Free := Builder.Size.BlockSize - ContentBlockSize;
    Element := Builder.Box.Element;
    { text that is too high for a button does not stick out above }
    if (Element <> nil) and ((Element.HTMLTag = kButtonTag) or (Element.HTMLTag = kInputTag) and
      (GetInputType(Element) in [TInputType.kSubmit, TInputType.kReset, TInputType.kButton])) then
      Free := Free.ClampNegativeToZero;
    Builder.MoveChildrenInDirection(Free / 2, True);
    Exit;
  end;
  if not (Builder.Style.Display in [TDisplay.kBlock, TDisplay.kInlineBlock, TDisplay.kFlowRoot, TDisplay.kListItem,
    TDisplay.kTableCell, TDisplay.kTableCaption]) then
    Exit;
  { other blocks go by align-content }
  Alignment := ComputeContentAlignment(Builder.Style, False);
  Free := Builder.Size.BlockSize - ContentBlockSize;
  if Alignment in [TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kSafeEnd] then
    Free := Free.ClampNegativeToZero;
  case Alignment of
    TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kUnsafeCenter:
      Builder.MoveChildrenInDirection(Free / 2, True);
    TBlockContentAlignment.kSafeEnd, TBlockContentAlignment.kUnsafeEnd: Builder.MoveChildrenInDirection(Free, True);
  end;
end;

function OutOfFlowStaticInlineLevelOffset(ContainerStyle: TComputedStyle; const Origin: TBfcOffset;
  ExclusionSpace: TExclusionSpace; const AvailableInlineSize: TLayoutUnit): TLayoutUnit;
var
  Rect: TBfcRect;
  LineOffset: TLayoutUnit;
  Direction: TTextDirection;
begin
  Direction := ContainerStyle.GetDirection;
  { floats and text-align count, as for a word in a line }
  Rect := ExclusionSpace.FindLayoutOpportunity(Origin, AvailableInlineSize).Rect;
  LineOffset := LineOffsetForTextAlign(ContainerStyle.TextAlign, Direction, Rect.InlineSize);
  { the offset is from where the lines begin, so in Hebrew it is from the right }
  if Direction = TTextDirection.kLtr then
    Result := Rect.StartOffset.LineOffset - Origin.LineOffset + LineOffset
  else
    Result := AvailableInlineSize - (Rect.EndOffset.LineOffset - Origin.LineOffset) + Rect.InlineSize - LineOffset;
  { the first line may be moved in }
  if not ContainerStyle.HasTextIndentWord(Kw.kHanging) then
    Result := Result + MinimumValueForLength(ContainerStyle.TextIndentLength, AvailableInlineSize);
end;

{ --- list markers --- }

{ in quirks mode a list in a list item begins below its marker }
function OccupiesWholeLine(Marker: TLayoutObject): Boolean;
var
  Next: TLayoutObject;
begin
  Next := Marker.NextSibling;
  Result := Marker.View.Document.InQuirksMode and (Next <> nil) and not Next.IsInline and
    not Next.IsFloatingOrOutOfFlow and (Next.Element <> nil) and
    (Next.Element.HTMLTag in [kUlTag, kOlTag]);
end;

{ a marker is laid out like a box in a line }
function TBlockLayoutAlgorithm.LayoutListMarker(Marker: TLayoutBox): TLayoutResult;
begin
  Result := LayoutAtomicInline(Marker, Space, Style, Space.UseFirstLineStyle, TBaselineAlgorithmType.kDefault);
end;

{ how far a marker is moved to the side by floats at that height }
function TBlockLayoutAlgorithm.OffsetBesideFloats(Marker: TLayoutBox; const BlockOffset: TLayoutUnit): TLayoutUnit;
var
  Origin: TBfcOffset;
  Rect: TBfcRect;
  LineEnd: TLayoutUnit;
begin
  Result := LayoutUnit(0);
  if not Builder.BfcBlockOffset.HasValue then
    Exit;
  Origin := TBfcOffset.Create(Builder.BfcLineOffset + BorderPadding.InlineStart,
    Builder.BfcBlockOffset.Value + BlockOffset);
  Rect := Space.ExclusionSpace.FindLayoutOpportunity(Origin, ChildAvailableSize.InlineSize).Rect;
  LineEnd := Origin.LineOffset + ChildAvailableSize.InlineSize;
  if Marker.Style.GetDirection = TTextDirection.kLtr then
    Result := (Rect.StartOffset.LineOffset - Origin.LineOffset).ClampNegativeToZero
  else
    Result := (LineEnd - Rect.EndOffset.LineOffset).ClampNegativeToZero;
end;

function TBlockLayoutAlgorithm.PositionOrPropagateListMarker(Content: TPhysicalFragment;
  var ContentOffset: TLogicalOffset; var Previous: TPreviousInflowPosition): Boolean;
var
  Marker: TLayoutBox;
  Baseline: TOptionalUnit;
  MarkerResult: TLayoutResult;
  Offset: TLogicalOffset;
  Adjustment: TLayoutUnit;
begin
  { there may be nothing to do }
  Marker := Builder.UnpositionedListMarker;
  if Marker = nil then
    Exit(True);
  { on the baseline of a line, unless that line is empty }
  if Content.IsLineBox then
  begin
    if not TPhysicalLineBoxFragment(Content).IsEmpty or (TPhysicalLineBoxFragment(Content).BreakToken = nil) then
      Baseline := TPhysicalLineBoxFragment(Content).Metrics.Ascent;
  end
  else
    { or of the first line in a block }
    Baseline := TPhysicalBoxFragment(Content).FirstBaselineFor(Space.Mode);
  { no line there: perhaps in the next child }
  if not Baseline.HasValue then
    Exit(True);
  { from here on the marker has a place }
  Builder.UnpositionedListMarker := nil;
  MarkerResult := LayoutListMarker(Marker);
  { a marker with something in it takes room, so this block has a place now }
  if not Builder.BfcBlockOffset.HasValue and MarkerResult.BfcBlockOffset.HasValue and
    not ResolveBfcBlockOffset(Previous) then
    Exit(False);
  Offset := TLogicalOffset.Create(OutsideListMarkerOffset(Marker,
    MarkerResult.Fragment.LogicalSize(Space.Mode).InlineSize), ContentOffset.BlockOffset);
  { puts the two baselines at one height. Whichever is higher is moved down }
  Adjustment := Baseline.Value - MarkerResult.Box.BaselineMetrics(Space.Mode, Default(TLineBoxStrut),
    Style.GetFontBaseline).Ascent;
  if Adjustment >= 0 then
    Offset.BlockOffset := Offset.BlockOffset + Adjustment
  else
    ContentOffset.BlockOffset := ContentOffset.BlockOffset - Adjustment;
  Offset.InlineOffset := Offset.InlineOffset + OffsetBesideFloats(Marker, Offset.BlockOffset);
  { where there are lines it is one of the things in them }
  if Builder.ItemsBuilder <> nil then
    Builder.ItemsBuilder.AddListMarker(MarkerResult.Box, Offset)
  else
    Builder.AddResult(MarkerResult, Offset);
  Result := True;
end;

procedure TBlockLayoutAlgorithm.LayoutPlaceholder(Placeholder: TLayoutBox; var Previous: TPreviousInflowPosition);
var
  Available: TLogicalSize;
  IsFixed, IsNewFc: Boolean;
  Inner: TPhysicalFragment;
  Node: TLayoutInputNode;
  PlaceholderResult: TLayoutResult;
  Offset: TLogicalOffset;
  Own, Moved: TLayoutUnit;
begin
  Available := ChildAvailableSize;
  IsFixed := Style.FieldSizing = Kw.kFixed;
  { it has the place of what somebody writes }
  if IsFixed and (Builder.Children <> nil) then
  begin
    Inner := Builder.Children[0].Fragment;
    if Inner.IsBox and IsTextControlContainer(Inner.LayoutObject.Node) and (Inner.Children <> nil) then
      Available.InlineSize := Inner.Children[0].Fragment.LogicalSize(Space.Mode).InlineSize;
  end;
  { it is laid out like any other child }
  Node := TLayoutInputNode.Create(Placeholder);
  IsNewFc := Node.CreatesNewFormattingContext;
  PlaceholderResult := LayoutBlockNode(Placeholder, CreateChildSpace(Node, ComputeChildData(Previous, Node, IsNewFc),
    Available, IsNewFc, TOptionalUnit.None, False, LayoutUnit(0)));
  Offset := TLogicalOffset.Create(BorderPadding.InlineStart, BorderPadding.BlockStart);
  { in a field of one line its baseline is that of what is written }
  if (Box.Element.HTMLTag <> kTextareaTag) and Builder.FirstBaseline.HasValue and
    PlaceholderResult.Box.FirstBaselineFor(Space.Mode).HasValue then
  begin
    Own := PlaceholderResult.Box.FirstBaselineFor(Space.Mode).Value;
    Offset.BlockOffset := Builder.FirstBaseline.Value - Own;
    if not IsFixed and (Offset.BlockOffset < BorderPadding.BlockStart) then
    begin
      { it is higher, and the field grows with it }
      Moved := BorderPadding.BlockStart - Offset.BlockOffset;
      Builder.Children[0].Offset.BlockOffset := Builder.Children[0].Offset.BlockOffset + Moved;
      Builder.SetBaselines(Builder.FirstBaseline.Value + Moved);
      Offset.BlockOffset := BorderPadding.BlockStart;
    end;
  end;
  Builder.AddResult(PlaceholderResult, Offset);
  { a field that is as large as its content is so for the placeholder too }
  if not IsFixed then
    Previous.LogicalBlockOffset := MaxUnit(Previous.LogicalBlockOffset, Offset.BlockOffset +
      PlaceholderResult.Fragment.LogicalSize(Space.Mode).BlockSize);
end;

function TBlockLayoutAlgorithm.PositionListMarkerWithoutLines(var Previous: TPreviousInflowPosition): Boolean;
var
  Marker: TLayoutBox;
  MarkerResult: TLayoutResult;
  Size: TLogicalSize;
begin
  { at the top, as there is no line that it could stand beside }
  Marker := Builder.UnpositionedListMarker;
  MarkerResult := LayoutListMarker(Marker);
  if not Builder.BfcBlockOffset.HasValue and MarkerResult.BfcBlockOffset.HasValue and
    not ResolveBfcBlockOffset(Previous) then
    Exit(False);
  Size := MarkerResult.Fragment.LogicalSize(Space.Mode);
  Builder.AddResult(MarkerResult, TLogicalOffset.Create(OutsideListMarkerOffset(Marker, Size.InlineSize),
    LayoutUnit(0)));
  { the list item is at least as high as its marker }
  if Builder.BfcBlockOffset.HasValue then
  begin
    FIntrinsicBlockSize := MaxUnit(Size.BlockSize, FIntrinsicBlockSize);
    Builder.Size.BlockSize := MaxUnit(Size.BlockSize, Builder.Size.BlockSize);
  end;
  Builder.UnpositionedListMarker := nil;
  Result := True;
end;

{ --- TBlockLayoutAlgorithm --- }

constructor TBlockLayoutAlgorithm.Create(ABox: TLayoutBox; ASpace: TConstraintSpace;
  const AGeometry: TFragmentGeometry);
var
  Marker: TLayoutObject;
begin
  inherited Create(ABox, ASpace, AGeometry);
  { the floats around it that came before are known here }
  Builder.ExclusionSpace := ASpace.ExclusionSpace;
  FChildPercentageSize := CalculateChildPercentageSize(ASpace, ABox, ChildAvailableSize);
  FReplacedChildPercentageSize := CalculateReplacedChildPercentageSize(ASpace, ABox, ChildAvailableSize,
    BorderPadding);
  FClampsLines := ASpace.ClampsLines;
  FLinesUntilClamp := ASpace.LinesUntilClamp;
  { a list item waits with its marker until a line comes }
  if (ABox.ListItem <> nil) and not ASpace.IsAnonymous then
  begin
    Marker := ABox.ListItem.Marker;
    if (Marker <> nil) and Marker.IsOutsideListMarker and not OccupiesWholeLine(Marker) then
      Builder.UnpositionedListMarker := TLayoutBox(Marker);
  end;
end;

procedure TBlockLayoutAlgorithm.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FContext);
end;

function TBlockLayoutAlgorithm.BfcBlockOffset: TLayoutUnit;
begin
  Result := Builder.BfcBlockOffset.ValueOr(Space.BfcOffset.BlockOffset);
end;

function TBlockLayoutAlgorithm.NextBorderEdge(const Previous: TPreviousInflowPosition): TLayoutUnit;
begin
  Result := BfcBlockOffset + Previous.LogicalBlockOffset + Previous.MarginStrut.Sum;
end;

function TBlockLayoutAlgorithm.PercentageSizeFor(const Child: TLayoutInputNode): TLogicalSize;
begin
  if Child.IsReplaced then
    Result := FReplacedChildPercentageSize
  else
    Result := FChildPercentageSize;
end;

{ min-content is the width of the longest word, max-content without any line break }
function TBlockLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Sizes: TMinMaxSizes;
  LeftFloats, RightFloats, Outer, LeftInset, RightInset: TLayoutUnit;
  Child: TLayoutInputNode;
  IsNewFc, DependsOnBlock: Boolean;
  Clear: TClearType;
  ChildFloats: TMinMaxSizesFloatInput;
  ChildSpace: TConstraintSpace;
  ChildResult: TMinMaxSizesResult;
  Margins: TBoxStrut;
  Direction: TTextDirection;

  { floats and a margin on the same side share the room, unless the margin is negative }
  function Inset(const Floats, Margin: TLayoutUnit): TLayoutUnit;
  begin
    if Margin > 0 then
      Result := MaxUnit(Floats, Margin)
    else
      Result := Floats + Margin;
  end;

begin
  { a size may be set by contain or by a form control }
  if CalculateMinMaxSizesIgnoringChildren(Box, BorderPadding, Result) then
    Exit;
  Sizes := Default(TMinMaxSizes);
  DependsOnBlock := False;
  Direction := Style.GetDirection;
  { the floats so far are beside each other }
  LeftFloats := FloatInput.FloatLeftInlineSize;
  RightFloats := FloatInput.FloatRightInlineSize;
  Child := FirstChildNode(Box);
  while not Child.IsNull do
  begin
    { these have no say in the width }
    if Child.IsOutOfFlow or not Child.IsInline and IsTextControlPlaceholder(Child.Box) and
      (Style.FieldSizing = Kw.kFixed) then
    begin
      Child := Child.NextSibling;
      Continue;
    end;
    IsNewFc := Child.CreatesNewFormattingContext;
    if Child.IsFloating or IsNewFc then
    begin
      { clear puts it below, so those floats are not beside it }
      Clear := Child.Style.ClearType(Direction);
      if Clear <> TClearType.kNone then
        Sizes.MaxSize := MaxUnit(Sizes.MaxSize, LeftFloats + RightFloats);
      if Clear in [TClearType.kBoth, TClearType.kLeft] then
        LeftFloats := LayoutUnit(0);
      if Clear in [TClearType.kBoth, TClearType.kRight] then
        RightFloats := LayoutUnit(0);
    end;
    ChildFloats := Default(TMinMaxSizesFloatInput);
    { only what is in lines can have the floats of this block beside it }
    if Child.IsInline or Child.IsAnonymousBlockFlow then
    begin
      ChildFloats.FloatLeftInlineSize := LeftFloats;
      ChildFloats.FloatRightInlineSize := RightFloats;
    end;

    { a space without a height, just for measuring }
    ChildSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, IsNewFc);
    SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child.Box, ChildSpace);
    ChildSpace.SetAvailableSize(TLogicalSize.Create(kIndefiniteSize, ChildAvailableSize.BlockSize));
    ChildSpace.SetPercentageSize(TLogicalSize.Create(kIndefiniteSize, PercentageSizeFor(Child).BlockSize));
    if (Child.IsInline or Child.IsAnonymousBlockFlow) and
      (FReplacedChildPercentageSize.BlockSize <> FChildPercentageSize.BlockSize) then
      ChildSpace.SetReplacedChildPercentageSize(TLogicalSize.Create(kIndefiniteSize,
        FReplacedChildPercentageSize.BlockSize));

    if Child.IsInline then
    begin
      ChildResult := ComputeInlineMinMaxSizes(TLayoutBlockFlow(Box), Style.GetWritingMode, ChildSpace, ChildFloats);
      Margins := Default(TBoxStrut);
    end
    else
    begin
      ChildResult := ComputeMinAndMaxContentContribution(Style, Child.Box, ChildSpace, ChildFloats);
      Margins := ComputeMarginsFor(ChildSpace, Child.Style, Space.Mode);
    end;

    { floats add up, as they may all be side by side }
    if Child.IsFloating then
    begin
      Outer := (ChildResult.Sizes.MaxSize + Margins.InlineSum).ClampNegativeToZero;
      if Child.Style.FloatType(Direction) = TFloatType.kLeft then
        LeftFloats := LeftFloats + Outer
      else
        RightFloats := RightFloats + Outer;
      Outer := LeftFloats + RightFloats;
    end
    { what cannot have floats in it has to have them beside it }
    else if IsNewFc then
    begin
      { beside the floats, which may take the place of its margins }
      LeftInset := Inset(LeftFloats, Margins.LineLeft(Direction));
      RightInset := Inset(RightFloats, Margins.LineRight(Direction));
      Outer := ChildResult.Sizes.MaxSize + LeftInset + RightInset;
    end
    else
      Outer := ChildResult.Sizes.MaxSize + Margins.InlineSum;
    { the widest child decides }
    Sizes.MaxSize := MaxUnit(Sizes.MaxSize, Outer);
    Sizes.MinSize := MaxUnit(Sizes.MinSize, ChildResult.Sizes.MinSize + Margins.InlineSum);
    DependsOnBlock := DependsOnBlock or ChildResult.DependsOnBlockConstraints;
    { text or a block ends the row of floats }
    if not Child.IsFloating then
    begin
      LeftFloats := LayoutUnit(0);
      RightFloats := LayoutUnit(0);
    end;
    Child := Child.NextSibling;
  end;
  Result := TMinMaxSizesResult.Create(Sizes + BorderPadding.InlineSum, DependsOnBlock);
end;

function TBlockLayoutAlgorithm.Layout: TLayoutResult;
var
  Again: TBlockLayoutAlgorithm;
begin
  { a second run is needed if line-clamp has cut off nothing. Then no ellipsis may be there }
  Result := LayoutChildren;
  if Result.Status = TLayoutStatus.kNeedsLineClampRelayout then
  begin
    Again := TBlockLayoutAlgorithm.Create(Box, Space, Builder.Geometry);
    Again.FClampsLines := False;
    Again.FIgnoresLineClamp := True;
    Result := Again.LayoutChildren;
  end;
end;

function TBlockLayoutAlgorithm.LayoutChildren: TLayoutResult;
var
  Previous: TPreviousInflowPosition;
  ContentEdge: TLayoutUnit;
  Placeholder: TLayoutBox;
  Child: TLayoutInputNode;
  BreakToken: TInlineBreakToken;
  Status: TLayoutStatus;
begin
  { there are lines: gets the text ready for them }
  if IsInlineFormattingContextRoot(Box) then
  begin
    FContext := CreateInlineChildLayoutContext(TLayoutBlockFlow(Box), Builder);
    Builder.ItemsBuilder := FContext.ItemsBuilder;
    Builder.IsInlineFormattingContext := True;
  end;
  Builder.BfcLineOffset := Space.BfcOffset.LineOffset;
  { what is before it in the same formatting context }
  if Space.AdjoiningObjectTypes <> [] then
  begin
    { there are floats before it that move with it }
    FAbortWhenBfcBlockOffsetUpdated := True;
    Builder.AdjoiningObjectTypes := Space.AdjoiningObjectTypes;
  end;
  { line-clamp begins at this block }
  if Style.HasLineClamp and not FClampsLines and not FIgnoresLineClamp then
  begin
    FClampsLines := True;
    FLinesUntilClamp := Style.WebkitLineClamp;
  end;

  { begins below the upper border and padding }
  ContentEdge := BorderPadding.BlockStart;
  Previous := Default(TPreviousInflowPosition);
  Previous.MarginStrut := Space.MarginStrut;
  Previous.BlockEndAnnotationSpace := Builder.Geometry.Padding.BlockStart;
  { something is between the margin of this block and that of its first child, so this block has its place }
  if not ContentEdge.IsZero or Space.IsNewFormattingContext then
  begin
    if not ResolveBfcBlockOffset(Previous) then
      Exit(Builder.Abort(TLayoutStatus.kBfcBlockOffsetResolved));
    Previous.LogicalBlockOffset := ContentEdge;
  end;
  { the upper margin of a first paragraph in the body does not count in quirks mode }
  if IsQuirkyContainer(Box) then
    Previous.MarginStrut.IsQuirkyContainerStart := True;

  Placeholder := nil;
  Child := FirstChildNode(Box);
  BreakToken := nil;
  { one child after the other. For lines each turn gives one line }
  while not Child.IsNull do
  begin
    if Child.IsOutOfFlow then
      HandleOutOfFlow(Previous, Child.Box)
    else if Child.IsFloating then
      HandleFloat(Previous, Child.Box)
    { comes last, as it needs to know where the text is }
    else if not Child.IsInline and IsTextControlPlaceholder(Child.Box) then
      Placeholder := Child.Box
    { a marker beside the text has been kept already }
    else if Child.IsInline or not Child.Box.IsOutsideListMarker or OccupiesWholeLine(Child.Box) then
    begin
      if Child.CreatesNewFormattingContext then
        Status := HandleNewFormattingContext(Child, Previous)
      else
        Status := HandleInflow(Child, BreakToken, Previous);
      { gives up: whoever called lays this block out again with the right place }
      if Status <> TLayoutStatus.kSuccess then
        Exit(Builder.Abort(Status));
    end;
    { with a break token there are more lines of the same text }
    if BreakToken = nil then
      Child := Child.NextSibling;
  end;
  if Placeholder <> nil then
    LayoutPlaceholder(Placeholder, Previous);
  FIntrinsicBlockSize := ContentEdge;
  Result := FinishLayout(Previous);
end;

{ of an input or something that can be written in }
function HasLineEvenIfEmpty(Box: TLayoutBox): Boolean;
begin
  Result := Box.IsLayoutBlockFlow and TLayoutBlockFlow(Box).HasLineIfEmpty and
    ((Box.FirstChild = nil) or (Box.ChildrenInline and IsInlineNodeBlockLevel(TLayoutBlockFlow(Box))));
end;

function TBlockLayoutAlgorithm.FinishLayout(Previous: TPreviousInflowPosition): TLayoutResult;
var
  EndStrut: TMarginStrut;
  UnconstrainedSize, BlockSize, Sum: TLayoutUnit;
begin
  { exactly as many lines as there may be: none is cut off }
  if Space.IsNewFormattingContext and FIsClamped and (FLinesUntilClamp = 0) then
    Exit(Builder.Abort(TLayoutStatus.kNeedsLineClampRelayout));
  EndStrut := Previous.MarginStrut;
  { a field for text has the height of a line even if it is empty }
  if HasLineEvenIfEmpty(Box) then
  begin
    FIntrinsicBlockSize := MaxUnit(FIntrinsicBlockSize, BorderPadding.BlockStart +
      Box.FirstLineStyle.ComputedLineHeight);
    SetBaselineOfEmptyLine;
  end;
  { ruby below the last line sticks out into the padding }
  if Previous.BlockEndAnnotationSpace < 0 then
    Previous.LogicalBlockOffset := Previous.LogicalBlockOffset -
      MinUnit(Builder.Geometry.Padding.BlockEnd, -Previous.BlockEndAnnotationSpace);

  { what is after the last line that is shown does not count }
  if FIsClamped then
  begin
    FIntrinsicBlockSize := FPositionWhenClamped.LogicalBlockOffset + BorderPadding.BlockEnd;
    EndStrut := Default(TMarginStrut);
  end
  { margins stay within }
  else if not BorderPadding.BlockEnd.IsZero or Previous.SelfCollapsingChildHadClearance or
    Space.IsNewFormattingContext then
  begin
    { the box goes round its floats }
    if Space.IsNewFormattingContext then
      FIntrinsicBlockSize := MaxUnit(FIntrinsicBlockSize,
        Builder.ExclusionSpace.ClearanceOffsetIncludingInitialLetter(TClearType.kBoth));
    if not Builder.BfcBlockOffset.HasValue then
    begin
      if not ResolveBfcBlockOffset(Previous) then
        Exit(Builder.Abort(TLayoutStatus.kBfcBlockOffsetResolved));
    end
    else
    begin
      { a margin that the browser gave to a last paragraph does not count }
      if IsQuirkyContainer(Box) then
        Sum := EndStrut.QuirkyContainerSum
      else
        Sum := EndStrut.Sum;
      FIntrinsicBlockSize := MaxUnit(FIntrinsicBlockSize, Previous.LogicalBlockOffset + Sum);
    end;
    FIntrinsicBlockSize := FIntrinsicBlockSize + BorderPadding.BlockEnd;
    EndStrut := Default(TMarginStrut);
  end
  { the last margin goes on to the parent }
  else
    FIntrinsicBlockSize := MaxUnit(FIntrinsicBlockSize, Previous.LogicalBlockOffset);

  { the height of the content, before the style has its say }
  UnconstrainedSize := FIntrinsicBlockSize;
  FIntrinsicBlockSize := ClampIntrinsicBlockSize(Space, Box, BorderPadding, FIntrinsicBlockSize,
    QuirkyBodyMarginSum(EndStrut));
  BlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, FIntrinsicBlockSize, Builder.Size.InlineSize);
  Builder.Size.BlockSize := BlockSize;
  { it has no content, but a height. So it takes room after all }
  if not Builder.BfcBlockOffset.HasValue and not BlockSize.IsZero and not ResolveBfcBlockOffset(Previous) then
    Exit(Builder.Abort(TLayoutStatus.kBfcBlockOffsetResolved));
  { margins of the last child stay within if the height is not that of the content }
  if Builder.BfcBlockOffset.HasValue and ((BlockSize <> FIntrinsicBlockSize) or
    (ComputeInitialBlockSizeForFragment(Space, Box, BorderPadding, kIndefiniteSize, Builder.Size.InlineSize) <>
    kIndefiniteSize)) then
    EndStrut := Default(TMarginStrut);
  { no line came for the marker }
  if (Builder.UnpositionedListMarker <> nil) and not PositionListMarkerWithoutLines(Previous) then
    Exit(Builder.Abort(TLayoutStatus.kBfcBlockOffsetResolved));

  { what the parent wants to know }
  Builder.EndMarginStrut := EndStrut;
  Builder.IntrinsicBlockSize := FIntrinsicBlockSize;
  if Builder.BfcBlockOffset.HasValue then
    Builder.ResetAdjoiningObjectTypes
  else
  begin
    { nothing in it takes any room, so its margins above and below join }
    Builder.IsSelfCollapsing := True;
    if Space.ForcedBfcBlockOffset.HasValue then
    begin
      Builder.BfcBlockOffset := Space.ForcedBfcBlockOffset;
      Builder.IsPushedByFloats := Builder.IsPushedByFloats or Space.IsPushedByFloats;
    end;
  end;
  { cells are put in the middle or at the bottom by their row }
  if Space.IsTableCell then
    FinalizeTableCellLayout(Builder, UnconstrainedSize)
  else
    AlignBlockContent(Builder, UnconstrainedSize);
  if Space.BaselineAlgorithmType = TBaselineAlgorithmType.kInlineBlock then
    Builder.UseLastBaselineForInlineBaseline := True;
  { floats of its own do not concern what is outside }
  if Space.IsNewFormattingContext then
    Builder.ExclusionSpace := Default(TExclusionSpace)
  else
    Builder.LinesUntilClamp := FLinesUntilClamp;
  if Space.UseFirstLineStyle then
    Builder.StyleVariant := TStyleVariant.kFirstLine;
  Result := Builder.Finish;
end;

{ --- floats and boxes that are placed by hand --- }

procedure TBlockLayoutAlgorithm.HandleOutOfFlow(const Previous: TPreviousInflowPosition; Child: TLayoutBox);
var
  Position: TLogicalStaticPosition;
  Origin: TBfcOffset;
begin
  { where the next child would begin }
  Position := TLogicalStaticPosition.Create(TLogicalOffset.Create(BorderPadding.InlineStart,
    Previous.LogicalBlockOffset));
  if Builder.BfcBlockOffset.HasValue then
    Position.Offset.BlockOffset := Position.Offset.BlockOffset + Previous.MarginStrut.Sum;
  { it would have been in a line: then floats and text-align count }
  if IsDisplayInlineType(Child.Style.OriginalDisplay) then
  begin
    { the place depends on where this block turns out to be, so it is worked out again then }
    if not Builder.BfcBlockOffset.HasValue then
    begin
      Builder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kInlineOutOfFlow]);
      FAbortWhenBfcBlockOffsetUpdated := True;
    end;
    Origin := TBfcOffset.Create(Space.BfcOffset.LineOffset + BorderPadding.LineLeft(Style.GetDirection),
      Builder.BfcBlockOffset.ValueOr(Space.ExpectedBfcBlockOffset) + Position.Offset.BlockOffset);
    Position.Offset.InlineOffset := Position.Offset.InlineOffset + OutOfFlowStaticInlineLevelOffset(Style, Origin,
      Builder.ExclusionSpace, ChildAvailableSize.InlineSize);
  end
  else
  begin
    { a block stays at the side that the alignment says }
    Position.InlineEdge := InlineStaticPositionEdge(Child, Style, Space.Mode);
    Position.BlockEdge := BlockStaticPositionEdge(Child, nil, Space.Mode);
    case Position.InlineEdge of
      TInlineEdge.kInlineCenter:
        Position.Offset.InlineOffset := Position.Offset.InlineOffset + ChildAvailableSize.InlineSize / 2;
      TInlineEdge.kInlineEnd:
        Position.Offset.InlineOffset := Position.Offset.InlineOffset + ChildAvailableSize.InlineSize;
    end;
  end;
  Builder.AddOofCandidate(Child, Position);
end;

procedure TBlockLayoutAlgorithm.HandleFloat(const Previous: TPreviousInflowPosition; Child: TLayoutBox);
var
  Unpositioned: TUnpositionedFloat;
  Positioned: TPositionedFloat;
  ContainerBlockOffset: TLayoutUnit;
begin
  { if this block has no place yet, the float is put where it probably is }
  ContainerBlockOffset := Builder.BfcBlockOffset.ValueOr(Space.ExpectedBfcBlockOffset);
  Unpositioned := Default(TUnpositionedFloat);
  Unpositioned.Box := Child;
  Unpositioned.AvailableSize := ChildAvailableSize;
  Unpositioned.PercentageSize := PercentageSizeFor(TLayoutInputNode.Create(Child));
  Unpositioned.ParentSpace := Space;
  Unpositioned.ParentStyle := Style;
  Unpositioned.OriginBfcOffset := TBfcOffset.Create(Space.BfcOffset.LineOffset +
    BorderPadding.LineLeft(Space.Mode.Direction), ContainerBlockOffset);
  { a float does not join margins, so it is below them }
  if Builder.BfcBlockOffset.HasValue then
    Unpositioned.OriginBfcOffset.BlockOffset := NextBorderEdge(Previous)
  else
  begin
    { those around have to know that there is a float that moves with them }
    if Child.Style.FloatType(Space.Mode.Direction) = TFloatType.kLeft then
      Builder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kFloatLeft])
    else
      Builder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kFloatRight]);
    if not Space.ForcedBfcBlockOffset.HasValue then
      FAbortWhenBfcBlockOffsetUpdated := True;
  end;
  { finds a place where it fits, and keeps others out of there }
  Positioned := PositionFloat(Unpositioned, Builder.ExclusionSpace);
  { the place is counted from this block here }
  Builder.AddResult(Positioned.LayoutResult, TLogicalOffset.Create(
    LogicalInlineOffset(Positioned.BfcOffset.LineOffset, Space.BfcOffset.LineOffset,
    Positioned.LayoutResult.Fragment.LogicalSize(Space.Mode).InlineSize),
    Positioned.BfcOffset.BlockOffset - ContainerBlockOffset));
end;

{ --- where a child is --- }

function TBlockLayoutAlgorithm.LogicalInlineOffset(const ChildLineOffset, ParentLineOffset,
  ChildInlineSize: TLayoutUnit): TLayoutUnit;
begin
  Result := ChildLineOffset - ParentLineOffset;
  if Space.Mode.IsRtl then
    Result := Builder.Size.InlineSize - Result - ChildInlineSize;
end;

function TBlockLayoutAlgorithm.NeedsAlignment(ChildStyle: TComputedStyle): Boolean;
begin
  Result := (Style.TextAlign = Kw.kWebkitLeft) or (Style.TextAlign = Kw.kWebkitCenter) or
    (Style.TextAlign = Kw.kWebkitRight) or
    (ResolvedJustifySelf(ChildStyle, TItemPosition.kNormal, Style).Position <> TItemPosition.kNormal);
end;

function TBlockLayoutAlgorithm.AlignmentOffset(ChildStyle: TComputedStyle; const Available,
  ChildInlineSize: TLayoutUnit; const Margins: TBoxStrut): TLayoutUnit;
var
  Alignment: TSelfAlignment;
  IsSafe, AtEnd: Boolean;
  Free: TLayoutUnit;
  ChildMode, ContainerMode: TWritingDirectionMode;
  Side: TPhysicalDirection;
begin
  Alignment := ResolvedJustifySelf(ChildStyle, TItemPosition.kNormal, Style);
  IsSafe := True;
  { justify-self is before text-align. The words of WebKit move blocks too, which center needs }
  if Alignment.Position <> TItemPosition.kNormal then
    IsSafe := Alignment.Overflow = TOverflowAlignment.kSafe
  else
    { what align in HTML turns into }
    case Style.TextAlign of
      Kw.kWebkitLeft: Alignment.Position := TItemPosition.kLeft;
      Kw.kWebkitCenter: Alignment.Position := TItemPosition.kCenter;
      Kw.kWebkitRight: Alignment.Position := TItemPosition.kRight;
    end;
  Free := Available - ChildInlineSize - Margins.InlineSum;
  { what is too wide goes on at the end and not at the start }
  if IsSafe then
    Free := Free.ClampNegativeToZero;
  ContainerMode := Style.GetWritingDirection;
  AtEnd := False;
  case Alignment.Position of
    TItemPosition.kCenter: Exit(Free / 2);
    TItemPosition.kLeft: AtEnd := ContainerMode.IsRtl;
    TItemPosition.kRight: AtEnd := ContainerMode.IsLtr;
    TItemPosition.kFlexEnd, TItemPosition.kEnd: AtEnd := True;
    { the side is that of the child, which may run another way }
    TItemPosition.kSelfStart, TItemPosition.kSelfEnd:
      begin
        ChildMode := ChildStyle.GetWritingDirection;
        if IsParallelWritingMode(ChildMode.WritingMode, ContainerMode.WritingMode) then
          Side := ChildMode.InlineStart
        else
          Side := ChildMode.BlockStart;
        AtEnd := (Side = ContainerMode.InlineEnd) = (Alignment.Position = TItemPosition.kSelfStart);
      end;
  end;
  if AtEnd then
    Result := Free
  else
    Result := LayoutUnit(0);
end;

function TBlockLayoutAlgorithm.InlineAutoBehaviorOf(const Child: TLayoutInputNode; IsInParallelFlow: Boolean):
  TAutoSizeBehavior;
var
  Position: TItemPosition;
begin
  { as the content needs, unless something below says otherwise }
  Result := TAutoSizeBehavior.kFitContent;
  if Child.IsInline then
  begin
    if IsInParallelFlow then
      Result := TAutoSizeBehavior.kStretchImplicit;
    Exit;
  end;
  { a block that only holds text of this one is as wide as this one }
  if Child.IsAnonymousBlockFlow then
    Exit(TAutoSizeBehavior.kStretchImplicit);
  Position := ResolvedJustifySelf(Child.Style, TItemPosition.kNormal, Style).Position;
  if Position = TItemPosition.kStretch then
    Result := TAutoSizeBehavior.kStretchExplicit
  else if (Position = TItemPosition.kNormal) and IsInParallelFlow and
    ShouldBlockContainerChildStretchAutoInlineSize(Child.Box) then
    Result := TAutoSizeBehavior.kStretchImplicit;
end;

function TBlockLayoutAlgorithm.CalculateMargins(const Child: TLayoutInputNode; IsNewFc: Boolean;
  out AdditionalLineOffset: TLayoutUnit): TBoxStrut;
var
  ChildStyle: TComputedStyle;
  AlignOffset: TLayoutUnit;
  IsKnown: Boolean;
  Known: TLayoutUnit;

  { it takes some work, so it is done only if needed, and once }
  function ChildInlineSize: TLayoutUnit;
  var
    ChildSpace: TConstraintSpace;
  begin
    if not IsKnown then
    begin
      { a space just for the width. The height does not matter }
      ChildSpace := TConstraintSpace.Create(Space.Mode.WritingMode, ChildStyle.GetWritingDirection, False);
      ChildSpace.SetAvailableSize(ChildAvailableSize);
      ChildSpace.SetPercentageSize(FChildPercentageSize);
      case ResolvedJustifySelf(ChildStyle, TItemPosition.kNormal, Style).Position of
        TItemPosition.kStretch: ChildSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchExplicit);
        TItemPosition.kNormal: ChildSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
      else
        if Child.IsAnonymousBlockFlow then
          ChildSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit)
        else
          ChildSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kFitContent);
      end;
      Known := ComputeInlineSizeForFragment(ChildSpace, Child.Box, ComputeBorders(ChildSpace, Child.Box) +
        ComputePadding(ChildSpace, ChildStyle));
      IsKnown := True;
    end;
    Result := Known;
  end;

begin
  AdditionalLineOffset := LayoutUnit(0);
  if Child.IsInline then
    Exit(Default(TBoxStrut));
  ChildStyle := Child.Style;
  Result := ComputeMarginsFor(ChildStyle, FChildPercentageSize.InlineSize, Space.Mode);
  { for those it is done when the floats beside them are known }
  if IsNewFc then
    Exit;
  { auto margins and alignments need to know how wide the child is }
  IsKnown := False;
  AlignOffset := LayoutUnit(0);
  if ChildStyle.MarginsFor(Style.GetWritingDirection, TLogicalDirection.kInlineStart).IsAuto or
    ChildStyle.MarginsFor(Style.GetWritingDirection, TLogicalDirection.kInlineEnd).IsAuto then
    ResolveInlineAutoMargins(ChildStyle, Style, ChildAvailableSize.InlineSize, ChildInlineSize, Result)
  else if NeedsAlignment(ChildStyle) then
    AlignOffset := AlignmentOffset(ChildStyle, ChildAvailableSize.InlineSize, ChildInlineSize, Result);
  { seen from the left, what is free is on the other side }
  if Style.GetDirection = TTextDirection.kRtl then
    AdditionalLineOffset := ChildAvailableSize.InlineSize - AlignOffset - ChildInlineSize - Result.InlineSum
  else
    AdditionalLineOffset := AlignOffset;
end;

function TBlockLayoutAlgorithm.ComputeChildData(const Previous: TPreviousInflowPosition;
  const Child: TLayoutInputNode; IsNewFc: Boolean): TInflowChildData;
var
  AdditionalLineOffset: TLayoutUnit;
begin
  { its own margin joins those that wait already }
  Result.Margins := CalculateMargins(Child, IsNewFc, AdditionalLineOffset);
  Result.MarginStrut := Previous.MarginStrut;
  Result.MarginStrut.Append(Result.Margins.BlockStart, not Child.IsInline and Child.Style.HasMarginBlockStartQuirk);
  { the left edge of its border, and the height without the margins }
  Result.BfcOffsetEstimate := TBfcOffset.Create(Space.BfcOffset.LineOffset +
    BorderPadding.LineLeft(Space.Mode.Direction) + AdditionalLineOffset + Result.Margins.LineLeft(Space.Mode.Direction),
    BfcBlockOffset + Previous.LogicalBlockOffset);
  Result.IsPushedByFloats := False;
end;

function TBlockLayoutAlgorithm.CreateChildSpace(const Child: TLayoutInputNode; const ChildData: TInflowChildData;
  const Available: TLogicalSize; IsNewFc: Boolean; const ChildBfcBlockOffset: TOptionalUnit;
  HasClearancePastAdjoiningFloats: Boolean; const BlockStartAnnotationSpace: TLayoutUnit): TConstraintSpace;
var
  ChildStyle: TComputedStyle;
  IsResolved, HasStretch: Boolean;
  Clearance: TLayoutUnit;
begin
  { the room for the child and the ways in which it may fill it }
  ChildStyle := Child.Style;
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, ChildStyle.GetWritingDirection, IsNewFc);
  SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child.Box, Result);
  Result.SetInlineAutoBehavior(InlineAutoBehaviorOf(Child, Result.IsInParallelFlow));
  Result.SetAvailableSize(Available);
  Result.SetPercentageSize(PercentageSizeFor(Child));
  if (Child.IsAnonymousBlockFlow or Child.IsInline) and (FReplacedChildPercentageSize <> FChildPercentageSize) then
    Result.SetReplacedChildPercentageSize(FReplacedChildPercentageSize);
  { in a cell without a height a percentage of it means nothing at first }
  if Space.IsTableCell then
  begin
    Result.IsTableCellChild := True;
    Result.IsRestrictedBlockSizeTableCellChild := Space.IsRestrictedBlockSizeTableCell and
      (FChildPercentageSize.BlockSize = kIndefiniteSize) and not Child.IsReplaced and
      (Child.IsInline or not Child.Box.IsSemiReplaced) and
      ChildStyle.LogicalHeight.HasPercent and ((ChildStyle.OverflowBlockDirection = Kw.kAuto) or
      (ChildStyle.OverflowBlockDirection = Kw.kScroll));
  end;

  { a child may still move this block, as long as it has no place }
  IsResolved := Builder.BfcBlockOffset.HasValue;
  if not IsResolved then
    Result.ForcedBfcBlockOffset := Space.ForcedBfcBlockOffset;
  if ChildBfcBlockOffset.HasValue and not IsNewFc then
    Result.ForcedBfcBlockOffset := ChildBfcBlockOffset;
  Result.AncestorHasClearancePastAdjoiningFloats := HasClearancePastAdjoiningFloats or
    (not IsResolved and Space.AncestorHasClearancePastAdjoiningFloats);
  { the lowest float that any block around it has to be below of }
  Clearance := TLayoutUnit.Min;
  if not Space.IsNewFormattingContext then
    Clearance := Space.ClearanceOffset;
  if not Child.IsInline then
    Clearance := MaxUnit(Clearance, Builder.ExclusionSpace.ClearanceOffset(ChildStyle.ClearType(Style.GetDirection)));
  Result.SetClearanceOffset(Clearance);
  Result.BaselineAlgorithmType := Space.BaselineAlgorithmType;
  Result.IsPushedByFloats := ChildData.IsPushedByFloats;
  { only a child in the same formatting context sees the floats and margins of this one }
  if not IsNewFc then
  begin
    Result.SetMarginStrut(ChildData.MarginStrut);
    Result.SetBfcOffset(ChildData.BfcOffsetEstimate);
    Result.SetExclusionSpace(Builder.ExclusionSpace);
    if not IsResolved then
      Result.SetAdjoiningObjectTypes(Builder.AdjoiningObjectTypes);
    Result.ClampsLines := FClampsLines;
    Result.LinesUntilClamp := FLinesUntilClamp;
  end;
  Result.BlockStartAnnotationSpace := BlockStartAnnotationSpace;

  { stretch goes to the edge of this block where no border is in between, so margins do not count there }
  if Space.Mode.IsHorizontal then
    HasStretch := ChildStyle.Height.HasStretch or ChildStyle.MinHeight.HasStretch or ChildStyle.MaxHeight.HasStretch
  else
    HasStretch := ChildStyle.Width.HasStretch or ChildStyle.MinWidth.HasStretch or ChildStyle.MaxWidth.HasStretch;
  if HasStretch and not Space.IsNewFormattingContext then
    Result.SetIgnoreMarginsForStretch(Space.Mode.WritingMode, BorderPadding.BlockStart.IsZero,
      BorderPadding.BlockEnd.IsZero);
end;

{ --- the place of the block itself --- }

function ApplyClearance(Space: TConstraintSpace; var Offset: TLayoutUnit): Boolean;
begin
  Result := Space.HasClearanceOffset and (Offset < Space.ClearanceOffset);
  if Result then
    Offset := Space.ClearanceOffset;
end;

function TBlockLayoutAlgorithm.ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition; Offset: TLayoutUnit;
  const Forced: TOptionalUnit): Boolean;
begin
  { clear on this block, or on one around it }
  if Space.IsPushedByFloats then
    Builder.IsPushedByFloats := True;
  if Builder.BfcBlockOffset.HasValue then
    Exit(True);
  { a forced place comes from a second layout, and is known to be right }
  Offset := Forced.ValueOr(Offset);
  if ApplyClearance(Space, Offset) then
    Builder.IsPushedByFloats := True;
  { now it has a place, and it does not change any more }
  Builder.BfcBlockOffset := Offset;
  { the floats in it were laid out elsewhere }
  if FAbortWhenBfcBlockOffsetUpdated and (Offset <> Space.ExpectedBfcBlockOffset) then
    Exit(False);
  { from now on offsets are from the upper edge of the block }
  Previous.LogicalBlockOffset := LayoutUnit(0);
  Previous.MarginStrut := Default(TMarginStrut);
  Result := True;
end;

function TBlockLayoutAlgorithm.ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition; const Offset: TLayoutUnit):
  Boolean;
begin
  Result := ResolveBfcBlockOffset(Previous, Offset, Space.ForcedBfcBlockOffset);
end;

function TBlockLayoutAlgorithm.ResolveBfcBlockOffset(var Previous: TPreviousInflowPosition): Boolean;
begin
  Result := ResolveBfcBlockOffset(Previous, NextBorderEdge(Previous));
end;

function ToAdjoiningObjectTypes(Clear: TClearType): TAdjoiningObjectTypes;
begin
  case Clear of
    TClearType.kLeft: Result := [TAdjoiningObjectType.kFloatLeft];
    TClearType.kRight: Result := [TAdjoiningObjectType.kFloatRight];
    TClearType.kBoth: Result := kAdjoiningFloatBoth;
  else
    Result := [];
  end;
end;

{ --- children with floats of their own --- }

function TBlockLayoutAlgorithm.HandleNewFormattingContext(const Child: TLayoutInputNode;
  var Previous: TPreviousInflowPosition): TLayoutStatus;
var
  ChildData: TInflowChildData;
  AdjoiningEstimate, NonAdjoiningEstimate, Estimate, OldOffset, LineOffset: TLayoutUnit;
  IsResolvedAlready, DeterminedOffset, MarginGotSeparated, HasAdjoiningFloats, AbortIfCleared: Boolean;
  ChildOffset: TBfcOffset;
  Margins: TBoxStrut;
  ChildResult: TLayoutResult;
  Offset: TLogicalOffset;
begin
  ChildData := ComputeChildData(Previous, Child, True);
  LineOffset := Space.BfcOffset.LineOffset + BorderPadding.LineLeft(Space.Mode.Direction);
  { with its margin, which may become one with that of this block, or without if floats push it down }
  AdjoiningEstimate := ChildData.BfcOffsetEstimate.BlockOffset + ChildData.MarginStrut.Sum;
  NonAdjoiningEstimate := ChildData.BfcOffsetEstimate.BlockOffset + Previous.MarginStrut.Sum;
  Estimate := AdjoiningEstimate;
  IsResolvedAlready := False;
  DeterminedOffset := False;
  MarginGotSeparated := False;
  HasAdjoiningFloats := False;
  { this child gives this block its place, if it has none }
  if not Builder.BfcBlockOffset.HasValue then
  begin
    HasAdjoiningFloats := (Builder.AdjoiningObjectTypes * kAdjoiningFloatBoth) <> [];
    { floats before it are to be cleared, so its margin does not join that of this block }
    if Space.AncestorHasClearancePastAdjoiningFloats or
      (ToAdjoiningObjectTypes(Child.Style.ClearType(Style.GetDirection)) * Builder.AdjoiningObjectTypes <> []) then
    begin
      Estimate := NextBorderEdge(Previous);
      MarginGotSeparated := True;
    end
    { a second layout, which already knows the place }
    else if Space.ForcedBfcBlockOffset.HasValue then
    begin
      IsResolvedAlready := True;
      Estimate := Space.ForcedBfcBlockOffset.Value;
      MarginGotSeparated := Estimate <> AdjoiningEstimate;
    end;
    DeterminedOffset := True;
    if not ResolveBfcBlockOffset(Previous, Estimate) then
      Exit(TLayoutStatus.kBfcBlockOffsetResolved);
    Estimate := Builder.BfcBlockOffset.Value;
  end;

  { the margin was joined with that of this block. If floats push the child down, that was wrong }
  AbortIfCleared := not ChildData.Margins.BlockStart.IsZero and not MarginGotSeparated and DeterminedOffset;
  ChildResult := LayoutNewFormattingContext(Child, ChildData, TBfcOffset.Create(LineOffset, Estimate), AbortIfCleared,
    ChildOffset, Margins);
  if ChildResult = nil then
  begin
    { floats push it down, so its margin is not at the edge of this block }
    if DeterminedOffset then
    begin
      OldOffset := Builder.BfcBlockOffset.Value;
      Builder.BfcBlockOffset.Reset;
      ResolveBfcBlockOffset(Previous, NonAdjoiningEstimate, TOptionalUnit.None);
      if (IsResolvedAlready or HasAdjoiningFloats) and (OldOffset <> Builder.BfcBlockOffset.Value) then
        Exit(TLayoutStatus.kBfcBlockOffsetResolved);
    end;
    { the second try, now with the margins apart }
    ChildResult := LayoutNewFormattingContext(Child, ChildData, TBfcOffset.Create(LineOffset, NonAdjoiningEstimate),
      False, ChildOffset, Margins);
  end;

  { it has a place. What remains is to tell the others }
  Offset := TLogicalOffset.Create(LogicalInlineOffset(ChildOffset.LineOffset, Builder.BfcLineOffset,
    ChildResult.Fragment.LogicalSize(Space.Mode).InlineSize),
    ChildOffset.BlockOffset - Builder.BfcBlockOffset.Value);
  if not PositionOrPropagateListMarker(ChildResult.Fragment, Offset, Previous) then
    Exit(TLayoutStatus.kBfcBlockOffsetResolved);
  PropagateBaselineFromBlock(ChildResult.Box, Margins, Offset.BlockOffset);
  Builder.AddResult(ChildResult, Offset, Margins);
  Previous := ComputeInflowPosition(Previous, Child, ChildData, ChildOffset.BlockOffset, Offset, ChildResult, False);
  UpdateLineClamp(ChildResult, Previous);
  Result := TLayoutStatus.kSuccess;
end;

function TBlockLayoutAlgorithm.LayoutNewFormattingContext(const Child: TLayoutInputNode;
  const ChildData: TInflowChildData; Origin: TBfcOffset; AbortIfCleared: Boolean; out ChildBfcOffset: TBfcOffset;
  out ResolvedMargins: TBoxStrut): TLayoutResult;
var
  Opportunities: TLayoutOpportunities;
  Rect: TBfcRect;
  I: SizeInt;
  Direction: TTextDirection;
  FloatsOnLeft, FloatsOnRight, HasAutoMargins, StartIsAuto, EndIsAuto: Boolean;
  LeftMargin, RightMargin, LineLeft, LineRight, Available, AlignOffset, MarkerSize, InlineOffset, LineEnd: TLayoutUnit;
  ChildSpace: TConstraintSpace;
  Size: TLogicalSize;
  AutoMargins: TBoxStrut;
begin
  Direction := Space.Mode.Direction;
  AdjustToClearance(Builder.ExclusionSpace.ClearanceOffsetIncludingInitialLetter(
    Child.Style.ClearType(Style.GetDirection)), Origin);
  { the places where there is room, from above to below }
  Opportunities := Builder.ExclusionSpace.AllLayoutOpportunities(Origin, ChildAvailableSize.InlineSize);
  LeftMargin := ChildData.Margins.LineLeft(Direction);
  RightMargin := ChildData.Margins.LineRight(Direction);
  LineEnd := Origin.LineOffset + ChildAvailableSize.InlineSize;
  StartIsAuto := Child.Style.MarginsFor(Style.GetWritingDirection, TLogicalDirection.kInlineStart).IsAuto;
  EndIsAuto := Child.Style.MarginsFor(Style.GetWritingDirection, TLogicalDirection.kInlineEnd).IsAuto;
  { tries each one until the child fits }
  for I := 0 to High(Opportunities) do
  begin
    Rect := Opportunities[I].Rect;
    if AbortIfCleared and (Origin.BlockOffset < Rect.StartOffset.BlockOffset) then
      Exit(nil);
    { which sides have a float? }
    FloatsOnLeft := Rect.StartOffset.LineOffset <> Origin.LineOffset;
    FloatsOnRight := Rect.EndOffset.LineOffset <> LineEnd;
    LineLeft := Rect.StartOffset.LineOffset;
    LineRight := Rect.EndOffset.LineOffset;
    if not FloatsOnLeft and not FloatsOnRight then
    begin
      { negative margins may make it wider than the container }
      LineLeft := LineLeft + LeftMargin;
      LineRight := LineRight - RightMargin;
    end
    else
    begin
      { floats take the place of margins }
      LineLeft := MaxUnit(LineLeft, Origin.LineOffset + LeftMargin.ClampNegativeToZero);
      LineRight := MinUnit(LineRight, LineEnd - RightMargin.ClampNegativeToZero);
    end;
    Available := ((LineRight - LineLeft).ClampNegativeToZero + ChildData.Margins.InlineSum).ClampNegativeToZero;
    { the width of the child can depend on the place, so it is laid out for each of them }
    ChildSpace := CreateChildSpace(Child, ChildData, TLogicalSize.Create(Available, ChildAvailableSize.BlockSize), True,
      Rect.StartOffset.BlockOffset, False, LayoutUnit(0));
    Result := LayoutBlockNode(Child.Box, ChildSpace);
    Size := Result.Fragment.LogicalSize(Space.Mode);
    { it would touch a float further down }
    if Size.BlockSize > Rect.BlockSize then
      Continue;

    { margins and alignment share what is left beside it }
    AutoMargins := ChildData.Margins;
    AlignOffset := LayoutUnit(0);
    HasAutoMargins := False;
    if Child.Box.IsOutsideListMarker then
    begin
      MarkerSize := LayoutUnit(0);
      if Result.Fragment.Children <> nil then
        MarkerSize := Result.Fragment.Children[0].Fragment.LogicalSize(Space.Mode).InlineSize;
      AutoMargins.InlineStart := OutsideListMarkerOffset(Child.Box, MarkerSize);
      AutoMargins.InlineEnd := Rect.InlineSize - Size.InlineSize - AutoMargins.InlineStart;
    end
    else if StartIsAuto or EndIsAuto then
    begin
      HasAutoMargins := True;
      ResolveInlineAutoMargins(Child.Style, Style, Available, Size.InlineSize, AutoMargins);
    end
    else
      AlignOffset := AlignmentOffset(Child.Style, Rect.InlineSize, Size.InlineSize, ChildData.Margins);

    ChildBfcOffset.BlockOffset := Rect.StartOffset.BlockOffset;
    if Direction = TTextDirection.kLtr then
      ChildBfcOffset.LineOffset := LineLeft + (AutoMargins.LineLeft(Direction) - LeftMargin) + AlignOffset
    else
      ChildBfcOffset.LineOffset := LineRight - AlignOffset - (AutoMargins.LineRight(Direction) - RightMargin) -
        Size.InlineSize;
    { it still has to be clear of the floats }
    if FloatsOnLeft and (ChildBfcOffset.LineOffset < Rect.StartOffset.LineOffset) then
      Continue;
    if FloatsOnRight and (ChildBfcOffset.LineOffset + Size.InlineSize > Rect.EndOffset.LineOffset) then
      Continue;
    if (FloatsOnLeft or FloatsOnRight) and (Size.InlineSize > Rect.InlineSize) then
      Continue;

    { those that were auto get what they turned out to be }
    ResolvedMargins := ChildData.Margins;
    if HasAutoMargins then
    begin
      InlineOffset := LogicalInlineOffset(ChildBfcOffset.LineOffset, Builder.BfcLineOffset, Size.InlineSize) -
        BorderPadding.InlineStart;
      if StartIsAuto then
        ResolvedMargins.InlineStart := InlineOffset;
      if EndIsAuto then
        ResolvedMargins.InlineEnd := ChildAvailableSize.InlineSize - InlineOffset - Size.InlineSize;
    end;
    Exit;
  end;
end;

{ --- other blocks, and lines --- }

function TBlockLayoutAlgorithm.HandleInflow(const Child: TLayoutInputNode; var BreakToken: TInlineBreakToken;
  var Previous: TPreviousInflowPosition): TLayoutStatus;
var
  ChildData: TInflowChildData;
  ChildSpace: TConstraintSpace;
  ChildResult: TLayoutResult;
  Forced, ChildOffset: TOptionalUnit;
  ClearsAdjoiningFloats, IsSelfCollapsing, HadClearance, CollapsedHadClearance, NeedsRelayout: Boolean;
  Offset: TLayoutUnit;
  Strut: TMarginStrut;
  LogicalOffset: TLogicalOffset;

  { one block, or the next line }
  function LayoutChild(InSpace: TConstraintSpace): TLayoutResult;
  begin
    if Child.IsInline then
      Result := LayoutInlineNode(TLayoutBlockFlow(Box), InSpace, BreakToken, FContext)
    else
      Result := LayoutBlockNode(Child.Box, InSpace);
  end;

begin
  { clear on a child while this block has no place yet }
  ClearsAdjoiningFloats := not Builder.BfcBlockOffset.HasValue and not Child.IsInline and
    (ToAdjoiningObjectTypes(Child.Style.ClearType(Style.GetDirection)) * Builder.AdjoiningObjectTypes <> []);
  if ClearsAdjoiningFloats then
  begin
    { the floats have to have their place, and then the child is below them }
    if not ResolveBfcBlockOffset(Previous) then
      Exit(TLayoutStatus.kBfcBlockOffsetResolved);
    Forced := Builder.ExclusionSpace.ClearanceOffset(Child.Style.ClearType(Style.GetDirection));
  end;
  { lays it out where it probably is }
  ChildData := ComputeChildData(Previous, Child, False);
  ChildData.IsPushedByFloats := ClearsAdjoiningFloats;
  ChildSpace := CreateChildSpace(Child, ChildData, ChildAvailableSize, False, Forced, ClearsAdjoiningFloats,
    Previous.BlockEndAnnotationSpace);
  ChildResult := LayoutChild(ChildSpace);

  { from here on it is found out whether that was right }
  ChildOffset := ChildResult.BfcBlockOffset;
  IsSelfCollapsing := ChildResult.IsSelfCollapsing;
  HadClearance := ChildResult.IsPushedByFloats and not IsSelfCollapsing;
  if (ChildResult.Status = TLayoutStatus.kBfcBlockOffsetResolved) and not Builder.BfcBlockOffset.HasValue then
  begin
    { now this block has its place too, since their margins are one }
    FAbortWhenBfcBlockOffsetUpdated := True;
    Offset := ChildOffset.Value;
    if HadClearance then
      if Space.ClearanceOffset = ChildSpace.ClearanceOffset then
        Builder.IsPushedByFloats := True
      else
        Offset := NextBorderEdge(Previous);
    if not ResolveBfcBlockOffset(Previous, Offset, TOptionalUnit.None) then
      Exit(TLayoutStatus.kBfcBlockOffsetResolved);
  end;

  { an empty child that floats push down. Its margins join, but not with those before it }
  CollapsedHadClearance := IsSelfCollapsing and ClearsAdjoiningFloats;
  if not ChildOffset.HasValue and ChildSpace.HasClearanceOffset and not Child.IsInline and
    (Child.Style.ClearType(Style.GetDirection) <> TClearType.kNone) and
    (BfcBlockOffset + ChildResult.EndMarginStrut.Sum < ChildSpace.ClearanceOffset) then
    CollapsedHadClearance := True;
  { this block gets its place without the child, since the child is further down }
  if (CollapsedHadClearance or HadClearance) and not ResolveBfcBlockOffset(Previous) then
    Exit(TLayoutStatus.kBfcBlockOffsetResolved);

  NeedsRelayout := False;
  { the child is empty, and does not know its place }
  if not ChildOffset.HasValue then
  begin
    if Builder.BfcBlockOffset.HasValue and (ChildResult.Status = TLayoutStatus.kSuccess) then
    begin
      Offset := ChildData.BfcOffsetEstimate.BlockOffset + ChildResult.EndMarginStrut.Sum;
      ApplyClearance(ChildSpace, Offset);
      ChildOffset := Offset;
      { its floats were laid out elsewhere }
      NeedsRelayout := ChildResult.Fragment.HasAdjoiningObjectDescendants and
        (Offset <> ChildSpace.ExpectedBfcBlockOffset);
    end;
  end
  else if not CollapsedHadClearance and not HadClearance and not IsSelfCollapsing and
    not ResolveBfcBlockOffset(Previous, ChildOffset.Value) then
    Exit(TLayoutStatus.kBfcBlockOffsetResolved);

  if CollapsedHadClearance then
  begin
    { clearance keeps its margin apart from those before it }
    Strut := Default(TMarginStrut);
    Strut.Append(ChildData.Margins.BlockStart, Child.Style.HasMarginBlockStartQuirk);
    if not (ChildData.MarginStrut = Strut) then
    begin
      ChildData.MarginStrut := Strut;
      NeedsRelayout := True;
    end;
  end;

  { a second time, now with a place that is known }
  if ((ChildResult.Status = TLayoutStatus.kBfcBlockOffsetResolved) or NeedsRelayout) and ChildOffset.HasValue then
  begin
    ChildData.IsPushedByFloats := ChildResult.IsPushedByFloats;
    ChildResult := LayoutChild(CreateChildSpace(Child, ChildData, ChildAvailableSize, False, ChildOffset, False,
      LayoutUnit(0)));
    { at times it knows only now that floats push it down. The third time is the last }
    if ChildResult.Status = TLayoutStatus.kBfcBlockOffsetResolved then
    begin
      ChildOffset := ChildResult.BfcBlockOffset;
      ChildResult := LayoutChild(CreateChildSpace(Child, ChildData, ChildAvailableSize, False, ChildOffset, False,
        LayoutUnit(0)));
    end;
  end;

  { the floats in it are there for those that follow }
  Builder.ExclusionSpace := ChildResult.ExclusionSpace;
  Builder.AdjoiningObjectTypes := ChildResult.AdjoiningObjectTypes;
  if not Builder.BfcBlockOffset.HasValue then
  begin
    if ChildResult.AdjoiningObjectTypes <> [] then
      FAbortWhenBfcBlockOffsetUpdated := True;
    if ChildResult.IsPushedByFloats then
      Builder.IsPushedByFloats := True;
  end;

  { a line can be lower than its block, as it needs room beside floats }
  if ChildResult.LineBoxBfcBlockOffset.HasValue then
    ChildOffset := ChildResult.LineBoxBfcBlockOffset;
  LogicalOffset := TLogicalOffset.Create(LogicalInlineOffset(ChildResult.BfcLineOffset, Builder.BfcLineOffset,
    ChildResult.Fragment.LogicalSize(Space.Mode).InlineSize), LayoutUnit(0));
  if ChildOffset.HasValue and Builder.BfcBlockOffset.HasValue then
    LogicalOffset.BlockOffset := ChildOffset.Value - Builder.BfcBlockOffset.Value;
  { the thumb of a slider is as far along as its value says }
  if ShadowPartOf(ChildResult.Fragment.LayoutObject.Node) = TShadowPart.kSliderThumb then
    LogicalOffset.InlineOffset := LogicalOffset.InlineOffset + LayoutUnit(SliderRatio(Box.Node.ShadowHost) *
      (ChildAvailableSize.InlineSize - ChildResult.Fragment.LogicalSize(Space.Mode).InlineSize).ToFloat);
  if not PositionOrPropagateListMarker(ChildResult.Fragment, LogicalOffset, Previous) then
    Exit(TLayoutStatus.kBfcBlockOffsetResolved);
  { for the baselines of this block }
  if ChildResult.Fragment.IsLineBox then
    PropagateBaselineFromLine(ChildResult.Line, LogicalOffset.BlockOffset)
  else
    PropagateBaselineFromBlock(ChildResult.Box, ChildData.Margins, LogicalOffset.BlockOffset);
  if Child.IsInline then
    Builder.AddResult(ChildResult, LogicalOffset)
  else
    Builder.AddResult(ChildResult, LogicalOffset, ChildData.Margins);
  Previous := ComputeInflowPosition(Previous, Child, ChildData, ChildOffset, LogicalOffset, ChildResult,
    CollapsedHadClearance);
  { there are more lines if there is a token }
  if ChildResult.Fragment.IsLineBox then
    BreakToken := ChildResult.Line.BreakToken
  else
    BreakToken := nil;
  UpdateLineClamp(ChildResult, Previous);
  Result := TLayoutStatus.kSuccess;
end;

function TBlockLayoutAlgorithm.ComputeInflowPosition(const Previous: TPreviousInflowPosition;
  const Child: TLayoutInputNode; const ChildData: TInflowChildData; const ChildBfcBlockOffset: TOptionalUnit;
  const LogicalOffset: TLogicalOffset; ChildResult: TLayoutResult; HadClearance: Boolean): TPreviousInflowPosition;
var
  ClearanceAfterLine: TLayoutUnit;
  IsCollapsed: Boolean;
begin
  IsCollapsed := ChildResult.IsSelfCollapsing;
  ClearanceAfterLine := ChildResult.ClearanceAfterLine.ValueOr(LayoutUnit(0));
  { an empty child takes no room, but its margins remain }
  if IsCollapsed then
  begin
    Result.LogicalBlockOffset := Previous.LogicalBlockOffset;
    { clearance is room of its own, above the child }
    if HadClearance then
      Result.LogicalBlockOffset := Result.LogicalBlockOffset + Previous.MarginStrut.Sum +
        (ChildBfcBlockOffset.Value - ChildResult.EndMarginStrut.Sum - NextBorderEdge(Previous));
  end
  else
    { below the child, and below ruby or floats that a br clears }
    Result.LogicalBlockOffset := LogicalOffset.BlockOffset +
      ChildResult.Fragment.LogicalSize(Space.Mode).BlockSize +
      MaxUnit(ChildResult.AnnotationOverflow, ClearanceAfterLine);

  { its lower margin waits for the next one }
  Result.MarginStrut := ChildResult.EndMarginStrut;
  Result.MarginStrut.Append(ChildData.Margins.BlockEnd, not Child.IsInline and
    ((IsCollapsed and Child.Style.HasMarginBlockStartQuirk) or Child.Style.HasMarginBlockEndQuirk));
  Result.SelfCollapsingChildHadClearance := HadClearance or (Previous.SelfCollapsingChildHadClearance and IsCollapsed);
  Result.BlockEndAnnotationSpace := LayoutUnit(0);
  { ruby may use the room that is left at the end of a line }
  if not IsCollapsed then
  begin
    Result.BlockEndAnnotationSpace := ChildResult.BlockEndAnnotationSpace;
    if ChildResult.AnnotationOverflow > 0 then
      Result.BlockEndAnnotationSpace := -(ChildResult.AnnotationOverflow - ClearanceAfterLine).ClampNegativeToZero;
  end;
end;

procedure TBlockLayoutAlgorithm.UpdateLineClamp(ChildResult: TLayoutResult; const Previous: TPreviousInflowPosition);
var
  OldCount: LongInt;
begin
  { counts down with each line }
  if not FClampsLines then
    Exit;
  OldCount := FLinesUntilClamp;
  if not FIgnoresFurtherLines then
  begin
    { a block tells how many lines were left after it }
    if not ChildResult.Fragment.IsFormattingContextRoot then
      FLinesUntilClamp := ChildResult.LinesUntilClamp;
    { something follows the last line }
    if not ChildResult.Fragment.IsLineBox and (OldCount = 0) and (FLinesUntilClamp = 0) then
      FLinesUntilClamp := -1;
  end;
  if ChildResult.WouldBeLastLineIfNotForEllipsis then
    FIgnoresFurtherLines := True;
  { this was the last one, so the block ends here }
  if (FLinesUntilClamp <= 0) and not FIsClamped then
  begin
    FIsClamped := True;
    FPositionWhenClamped := Previous;
  end;
end;

{ --- baselines --- }

procedure TBlockLayoutAlgorithm.SetBaselineOfEmptyLine;
var
  LineStyle: TComputedStyle;
  FontData: TSimpleFontData;
  Offset: LongInt;
begin
  { where the baseline of a letter would be, had there been one }
  LineStyle := Box.FirstLineStyle;
  FontData := LineStyle.Font.PrimaryFont;
  if FontData = nil then
    Exit;
  if IsFlippedLinesWritingMode(LineStyle.GetWritingMode) then
    Offset := FontData.FontMetrics.DescentTo(LineStyle.GetFontBaseline)
  else
    Offset := FontData.FontMetrics.AscentTo(LineStyle.GetFontBaseline);
  Builder.SetBaselines(LayoutUnit((BorderPadding.BlockStart + LayoutUnit(Offset) +
    (LineStyle.ComputedLineHeight - LayoutUnit(FontData.FontMetrics.Height)) / 2).ToInt));
end;

procedure TBlockLayoutAlgorithm.PropagateBaselineFromLine(Line: TPhysicalLineBoxFragment;
  const BlockOffset: TLayoutUnit);
var
  Baseline: TLayoutUnit;
begin
  { lines that are not shown do not count }
  if Line.IsEmpty or (FClampsLines and (FLinesUntilClamp <= 0)) then
    Exit;
  { the line is only there to hold a block }
  if Line.IsBlockInInline then
  begin
    PropagateBaselineFromBlock(Builder.ItemsBuilder.BlockInInline(Line).Box, Default(TBoxStrut), BlockOffset);
    Exit;
  end;
  if IsFlippedLinesWritingMode(Style.GetWritingMode) then
    Baseline := BlockOffset + Line.Metrics.Descent
  else
    Baseline := BlockOffset + Line.Metrics.Ascent;
  if not Builder.FirstBaseline.HasValue then
    Builder.FirstBaseline := Baseline;
  Builder.LastBaseline := Baseline;
end;

procedure TBlockLayoutAlgorithm.PropagateBaselineFromBlock(Child: TPhysicalBoxFragment; const Margins: TBoxStrut;
  const BlockOffset: TLayoutUnit);
var
  First, Last: TOptionalUnit;
  IsInlineBlock: Boolean;
begin
  { a table in an inline-block gives no last baseline }
  IsInlineBlock := Space.BaselineAlgorithmType = TBaselineAlgorithmType.kInlineBlock;
  if (Child.IsTable and IsInlineBlock) or (FClampsLines and (FLinesUntilClamp <= 0)) then
    Exit;
  First := Child.FirstBaselineFor(Space.Mode);
  if not Builder.FirstBaseline.HasValue and First.HasValue then
    Builder.FirstBaseline := BlockOffset + First.Value;
  { the last line of an inline-block stands on the line that it is in }
  if not IsInlineBlock or Child.UseLastBaselineForInlineBaseline then
    Last := Child.LastBaselineFor(Space.Mode)
  else
    Last := First;
  { what scrolls stands with its lower edge on the line }
  if IsInlineBlock and Child.ForceInlineBaselineSynthesis and
    (Child.Style.GetWritingMode = Space.Mode.WritingMode) then
    Last := Child.LogicalSize(Space.Mode).BlockSize + Margins.BlockEnd;
  if Last.HasValue then
    Builder.LastBaseline := BlockOffset + Last.Value;
end;

function TBlockLayoutAlgorithm.QuirkyBodyMarginSum(const EndStrut: TMarginStrut): TLayoutUnit;
var
  EndMargin: TLayoutUnit;
  Strut: TMarginStrut;
begin
  { only a root or body in quirks mode that is as high as the window }
  if not IsQuirkyAndFillsViewport(Box) or not Style.LogicalHeight.IsAuto or Space.IsNewFormattingContext then
    Exit(kIndefiniteSize);
  EndMargin := ComputeMarginsForSelf(Space, Style).BlockEnd;
  { the margins of the body and of what is in it may have joined }
  if not Builder.BfcBlockOffset.HasValue then
    Exit(EndStrut.Sum + EndMargin);
  Strut := EndStrut;
  Strut.Append(EndMargin, Style.HasMarginBlockEndQuirk);
  Result := Builder.BfcBlockOffset.Value - Space.BfcOffset.BlockOffset + Strut.Sum;
end;

end.
