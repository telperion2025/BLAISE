{ blink.fragment_builder - puts together the fragment of a box from those of its children. After Chromium 150's
  third_party/blink/renderer/core/layout/fragment_builder.*, box_fragment_builder.*, logical_fragment_link.h and
  oof_positioned_node.h. Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - A fragment is a whole box. It is not split among columns or pages.
  - Nothing for sticky boxes, snap areas, anchors and scroll markers.
  - Bounds of what is in a box that scrolls are kept, but not how far it scrolls. }
unit blink.fragment_builder;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.text_direction, blink.writing_mode, blink.font_metrics,
  blink.computed_style, blink.layout_geometry,
  blink.exclusion_space, blink.layout_object, blink.constraint_space, blink.layout_result;

type
  { a child with its place, while the size of the parent may still change }
  TLogicalFragmentLink = record
    Fragment: TPhysicalFragment;
    Offset: TLogicalOffset;
  end;

  { a box with position: absolute that has not met its container yet }
  TLogicalOofNode = record
    Box: TLayoutBox;
    StaticPosition: TLogicalStaticPosition;
    { nil, or an inline that it is placed against }
    InlineContainer: TLayoutInline;
  end;
  TLogicalOofNodes = TArray<TLogicalOofNode>;

  TOptionalOffset = TOptional<TLogicalOffset>;
  TOptionalRect = TOptional<TLogicalRect>;
  TOptionalStrut = TOptional<TBoxStrut>;

  { what is in lines }
  TFragmentItemsBuilderBase = class abstract(TGarbageCollected)
  public
    procedure AddLine(Line: TPhysicalLineBoxFragment; const Offset: TLogicalOffset); virtual; abstract;
    { beside a line, not in it }
    procedure AddListMarker(Marker: TPhysicalBoxFragment; const Offset: TLogicalOffset); virtual; abstract;
    { AlongBlocks: down, and not to the side }
    procedure MoveChildrenInDirection(const Offset: TLayoutUnit; AlongBlocks: Boolean); virtual; abstract;
    { the block that is the only thing in a line. nil if it is another line }
    function BlockInInline(Line: TPhysicalLineBoxFragment): TLayoutResult; virtual; abstract;
    { nil if there is nothing }
    function ToFragmentItems(const OuterSize: TPhysicalSize): TFragmentItems; virtual; abstract;
  end;

  TBoxFragmentBuilder = class(TGarbageCollected)
  private
    FBoxType: TBoxType;
    { those that were found in this box. It is still to be seen if it is their container }
    FOofCandidates: TLogicalOofNodes;
    FHasMovedChildren, FHasFloatingDescendantsForPaint: Boolean;
    function GetBoxType: TBoxType;
    { at the right place in the order of painting }
    procedure Insert(Child: TPhysicalFragment; const Offset: TLogicalOffset);
    { takes over what a child has not placed itself }
    procedure PropagateOofs(Child: TPhysicalFragment; const Offset, RelativeOffset: TLogicalOffset;
      InlineContainer: TLayoutInline);
    function PhysicalOofDescendants(const OuterSize: TPhysicalSize): TArray<TPhysicalOofNode>;
    { for what can be scrolled to: the children with their margins }
    procedure AddInflowBounds(Child: TPhysicalFragment; const Offset: TLogicalOffset; const EndMarginStrut:
      TMarginStrut;
      IsSelfCollapsing: Boolean);
  public
    LayoutObject: TLayoutObject;
    { nil for an inline }
    Box: TLayoutBox;
    Style: TComputedStyle;
    Space: TConstraintSpace;
    { of the box itself, by which all logical offsets are meant }
    Mode: TWritingDirectionMode;

    Geometry: TFragmentGeometry;
    { the height changes as more is known }
    Size: TLogicalSize;
    BorderPadding: TBoxStrut;
    { within it }
    ChildAvailableSize: TLogicalSize;
    IsNewFormattingContext: Boolean;

    Children: TArray<TLogicalFragmentLink>;
    { nil if it has no lines }
    ItemsBuilder: TFragmentItemsBuilderBase;
    { those that have to go on to the box around }
    OofDescendants: TLogicalOofNodes;
    { nil once it has its place }
    UnpositionedListMarker: TLayoutBox;

    { the place in the formatting context }
    BfcLineOffset: TLayoutUnit;
    BfcBlockOffset: TOptionalUnit;
    { the lower margins that wait for what follows }
    EndMarginStrut: TMarginStrut;
    { floats, with those that were added here }
    ExclusionSpace: TExclusionSpace;
    AdjoiningObjectTypes: TAdjoiningObjectTypes;
    { are there floats in it that go wherever its own place is? }
    HasAdjoiningObjectDescendants: Boolean;
    IsSelfCollapsing, IsPushedByFloats: Boolean;
    { the height that the content alone would give }
    IntrinsicBlockSize: TLayoutUnit;
    { for whoever puts this box in a line, a row or a cell }
    FirstBaseline, LastBaseline: TOptionalUnit;
    UseLastBaselineForInlineBaseline: Boolean;
    LinesUntilClamp: LongInt;
    WouldBeLastLineIfNotForEllipsis: Boolean;
    AnnotationOverflow, BlockEndAnnotationSpace: TLayoutUnit;

    { a percentage of its height means nothing to children }
    IsInitialBlockSizeIndefinite: Boolean;
    { then it has to be laid out again when the height becomes known }
    HasDescendantThatDependsOnPercentageBlockSize: Boolean;
    { something may stick out above, so painting cannot stop early }
    MayHaveDescendantAboveBlockStart: Boolean;
    InflowBounds: TOptionalRect;
    StyleVariant: TStyleVariant;
    IsHiddenForPaint, IsInlineFormattingContext, IsFieldsetContainer, IsTablePart, IsBlockInInline,
      HasCollapsedBorders: Boolean;
    { of an inline box around a block: it is not drawn }
    IsOpaque: Boolean;
    { of an inline box: is that side in this line? }
    SidesToInclude: TLogicalBoxSides;
    { for tables and grids: columns, gaps, and what a parent asks for }
    TableCellColumnIndex: LongInt;
    TableData, GapData, AlgorithmData: TGarbageCollected;

    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry);
    { AMode: that of the lines }
    constructor CreateForInline(AObject: TLayoutObject; AStyle: TComputedStyle; ASpace: TConstraintSpace;
      const AMode: TWritingDirectionMode);
    procedure Trace(Visitor: TVisitor); override;
    procedure SetGeometry(const AGeometry: TFragmentGeometry);

    { Offset is without the relative position of the child, unless RelativeOffset says so }
    procedure AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset); overload;
    procedure AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset; const Margins: TOptionalStrut);
      overload;
    procedure AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset; const Margins: TOptionalStrut;
      const RelativeOffset: TOptionalOffset; InlineContainer: TLayoutInline); overload;
    procedure AddChild(Child: TPhysicalFragment; const Offset: TLogicalOffset; const EndMarginStrut: TMarginStrut;
      IsSelfCollapsing: Boolean; const RelativeOffset: TOptionalOffset; InlineContainer: TLayoutInline);
    { only what boxes around it have to know of a child }
    procedure PropagateFrom(Child: TPhysicalFragment; const Offset, RelativeOffset: TLogicalOffset;
      InlineContainer: TLayoutInline);
    { all that are in it so far }
    procedure MoveChildrenInDirection(const Offset: TLayoutUnit; AlongBlocks: Boolean);

    { where a box would be if it were not placed }
    procedure AddOofCandidate(ABox: TLayoutBox; const Position: TLogicalStaticPosition);
    { for one that is within a line }
    procedure AddOofInlineCandidate(ABox: TLayoutBox; const Offset: TLogicalOffset;
      const LineMode: TWritingDirectionMode; const LineBlockSize: TLayoutUnit);
    function HasOofCandidates: Boolean; inline;
    { and forgets them }
    function TakeOofCandidates: TLogicalOofNodes;
    procedure MoveOofCandidatesToDescendants;

    { floats before the block has a place }
    procedure AddAdjoiningObjectTypes(Types: TAdjoiningObjectTypes);
    procedure ResetAdjoiningObjectTypes;
    procedure SetBaselines(const Baseline: TLayoutUnit);
    procedure ClearBaselines;
    function BfcOffset: TBfcOffset;

    { places what has position: absolute, and gives the fragment }
    function Finish: TLayoutResult;
    { without the first of these }
    function ToBoxFragment: TLayoutResult; inline;
    { offsets are from the upper side of letters }
    function ToInlineBoxFragment: TLayoutResult; inline;
    { PhysicalMode decides which way left and right are for the children }
    function ToFragment(PhysicalMode: TWritingMode): TLayoutResult;
    function Abort(Status: TLayoutStatus): TLayoutResult;
    { kNormalBox: as the box is }
    property BoxType: TBoxType read GetBoxType write FBoxType;
  end;

  { for one line. Its children are the boxes and texts in it }
  TLineBoxFragmentBuilder = class(TBoxFragmentBuilder)
  public
    { up and down from the baseline }
    Metrics: TFontHeight;
    { where it is, if floats push it down }
    LineBoxBfcBlockOffset, ClearanceAfterLine: TOptionalUnit;
    IsEmptyLine, HasHanging: Boolean;
    BaseDirection: TTextDirection;
    BreakToken: TInlineBreakToken;
    constructor Create(Block: TLayoutBlockFlow; ASpace: TConstraintSpace);
    procedure Trace(Visitor: TVisitor); override;
    { for another try }
    procedure Reset;
    function LineHeight: TLayoutUnit;
    { the finished line, with all its places turned to left and top }
    function ToLineBoxFragment: TLayoutResult;
  end;

function LogicalFragmentLink(Fragment: TPhysicalFragment; const Offset: TLogicalOffset): TLogicalFragmentLink; inline;

{ which edge of a box with position: absolute is where it would be otherwise }
function InlineStaticPositionEdge(Oof: TLayoutBox; JustifyItemsStyle: TComputedStyle;
  const ParentMode: TWritingDirectionMode; Swaps: Boolean = False): TInlineEdge;
function BlockStaticPositionEdge(Oof: TLayoutBox; AlignItemsStyle: TComputedStyle;
  const ParentMode: TWritingDirectionMode): TBlockEdge;

implementation

uses
  blink.length, blink.css_value_keywords, blink.layout_style, blink.style_alignment, blink.length_utils,
  blink.block_node, blink.out_of_flow_layout_part;

function LogicalFragmentLink(Fragment: TPhysicalFragment; const Offset: TLogicalOffset): TLogicalFragmentLink;
begin
  Result.Fragment := Fragment;
  Result.Offset := Offset;
end;

{ --- static positions --- }

function InlineStaticPositionEdge(Oof: TLayoutBox; JustifyItemsStyle: TComputedStyle;
  const ParentMode: TWritingDirectionMode; Swaps: Boolean): TInlineEdge;
var
  Position: TItemPosition;
  OwnMode: TWritingDirectionMode;
  Side: TPhysicalDirection;
  AtEnd: Boolean;
begin
  Position := ResolvedJustifySelf(Oof.Style, TItemPosition.kStart, JustifyItemsStyle).Position;
  case Position of
    { the end is on the other side if the line is counted from the left }
    TItemPosition.kEnd, TItemPosition.kFlexEnd, TItemPosition.kLastBaseline, TItemPosition.kRight: AtEnd := not Swaps;
    TItemPosition.kCenter: Exit(TInlineEdge.kInlineCenter);
    { its own start or end, which may be another side than that of its parent }
    TItemPosition.kSelfStart, TItemPosition.kSelfEnd:
      begin
        OwnMode := Oof.Style.GetWritingDirection;
        if IsParallelWritingMode(OwnMode.WritingMode, ParentMode.WritingMode) then
          Side := OwnMode.InlineStart
        else
          Side := OwnMode.BlockStart;
        AtEnd := (Side = ParentMode.InlineEnd) = (Position = TItemPosition.kSelfStart);
      end;
  else
    AtEnd := Swaps;
  end;
  if AtEnd then
    Result := TInlineEdge.kInlineEnd
  else
    Result := TInlineEdge.kInlineStart;
end;

function BlockStaticPositionEdge(Oof: TLayoutBox; AlignItemsStyle: TComputedStyle;
  const ParentMode: TWritingDirectionMode): TBlockEdge;
var
  Position: TItemPosition;
  OwnMode: TWritingDirectionMode;
  Side: TPhysicalDirection;
begin
  Result := TBlockEdge.kBlockStart;
  Position := ResolvedAlignSelf(Oof.Style, TItemPosition.kStart, AlignItemsStyle).Position;
  case Position of
    TItemPosition.kEnd, TItemPosition.kFlexEnd, TItemPosition.kLastBaseline: Result := TBlockEdge.kBlockEnd;
    TItemPosition.kCenter: Result := TBlockEdge.kBlockCenter;
    TItemPosition.kSelfStart, TItemPosition.kSelfEnd:
      begin
        OwnMode := Oof.Style.GetWritingDirection;
        if IsParallelWritingMode(OwnMode.WritingMode, ParentMode.WritingMode) then
          Side := OwnMode.BlockStart
        else
          Side := OwnMode.InlineStart;
        if (Side = ParentMode.BlockEnd) = (Position = TItemPosition.kSelfStart) then
          Result := TBlockEdge.kBlockEnd;
      end;
  end;
end;

{ --- TBoxFragmentBuilder --- }

constructor TBoxFragmentBuilder.Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry);
begin
  inherited Create;
  LayoutObject := ABox;
  Box := ABox;
  Style := ABox.Style;
  Space := ASpace;
  Mode := ASpace.Mode;
  IsNewFormattingContext := ASpace.IsNewFormattingContext;
  { all sides are there, until an inline box is split between lines }
  FillChar(SidesToInclude, SizeOf(SidesToInclude), Ord(True));
  SetGeometry(AGeometry);
end;

constructor TBoxFragmentBuilder.CreateForInline(AObject: TLayoutObject; AStyle: TComputedStyle;
  ASpace: TConstraintSpace; const AMode: TWritingDirectionMode);
begin
  inherited Create;
  LayoutObject := AObject;
  Style := AStyle;
  Space := ASpace;
  Mode := AMode;
  IsInlineFormattingContext := True;
  FillChar(SidesToInclude, SizeOf(SidesToInclude), Ord(True));
end;

procedure TBoxFragmentBuilder.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  Visitor.Trace(LayoutObject);
  Visitor.Trace(Style);
  Visitor.Trace(Space);
  for I := 0 to High(Children) do
    Visitor.Trace(Children[I].Fragment);
  Visitor.Trace(ItemsBuilder);
  Visitor.Trace(TableData);
  Visitor.Trace(GapData);
  Visitor.Trace(AlgorithmData);
  ExclusionSpace.Trace(Visitor);
end;

procedure TBoxFragmentBuilder.SetGeometry(const AGeometry: TFragmentGeometry);
begin
  Geometry := AGeometry;
  Size := AGeometry.BorderBoxSize;
  { a height that comes from the content is not known in advance }
  IsInitialBlockSizeIndefinite := Size.BlockSize = kIndefiniteSize;
  BorderPadding := AGeometry.Border + AGeometry.Padding;
  { an inline has no room of its own }
  if Box <> nil then
    ChildAvailableSize := CalculateChildAvailableSize(Space, Box, Size, BorderPadding);
end;

function TBoxFragmentBuilder.GetBoxType: TBoxType;
begin
  { one that was set wins, otherwise it follows from the object }
  Result := FBoxType;
  if Result <> TBoxType.kNormalBox then
    Exit;
  if LayoutObject.IsFloating then
    Result := TBoxType.kFloating
  else if LayoutObject.IsOutOfFlow then
    Result := TBoxType.kOutOfFlow
  else if IsRenderedLegend(LayoutObject) then
    Result := TBoxType.kRenderedLegend
  else if LayoutObject.IsAtomicInline then
    Result := TBoxType.kAtomicInline
  else if LayoutObject.IsInline then
    Result := TBoxType.kInlineBox
  else if IsNewFormattingContext then
    Result := TBoxType.kBlockFlowRoot;
end;

procedure TBoxFragmentBuilder.Insert(Child: TPhysicalFragment; const Offset: TLogicalOffset);
begin
  { it is painted before its list item }
  if Child.IsBox and Child.LayoutObject.IsOutsideListMarker then
    System.Insert(LogicalFragmentLink(Child, Offset), Children, 0)
  { and that of a placeholder before the text }
  else if Child.IsBox and (Children <> nil) and IsTextControlPlaceholder(Child.LayoutObject) then
    System.Insert(LogicalFragmentLink(Child, Offset), Children, High(Children))
  else
    System.Insert(LogicalFragmentLink(Child, Offset), Children, Length(Children));
end;

{ is ABox placed against that inline? }
function HoldsOof(Container: TLayoutInline; ABox: TLayoutBox): Boolean;
begin
  if ABox.Style.Position = TCSSValueID.kFixed then
    Result := Container.CanContainFixed
  else
    Result := Container.CanContainAbsolute;
end;

{ a child that is finished cannot have placed those, so they come up here }
procedure TBoxFragmentBuilder.PropagateOofs(Child: TPhysicalFragment; const Offset, RelativeOffset: TLogicalOffset;
  InlineContainer: TLayoutInline);
var
  I: SizeInt;
  Converter: TWritingModeConverter;
  Node: TLogicalOofNode;
  Source: TPhysicalOofNode;

begin
  { places are turned from left and top to those of this box }
  Converter := TWritingModeConverter.Create(Mode, Child.Size);
  for I := 0 to High(Child.OofDescendants) do
  begin
    Source := Child.OofDescendants[I];
    Node.Box := Source.Box;
    Node.StaticPosition := TLogicalStaticPosition.FromPhysical(Source.StaticPosition, Converter);
    Node.InlineContainer := Source.InlineContainer;
    { the inline that has just been closed may be what it is placed against }
    if (Node.InlineContainer = nil) and (InlineContainer <> nil) and HoldsOof(InlineContainer, Node.Box) then
      Node.InlineContainer := InlineContainer;
    Node.StaticPosition.Offset := Node.StaticPosition.Offset + Offset + RelativeOffset;
    System.Insert(Node, FOofCandidates, Length(FOofCandidates));
  end;
end;

{ what has to be known further out }
procedure TBoxFragmentBuilder.PropagateFrom(Child: TPhysicalFragment; const Offset, RelativeOffset: TLogicalOffset;
  InlineContainer: TLayoutInline);

  { top in percent is of the height of the container }
  function MovesByPercentage(ChildStyle: TComputedStyle): Boolean;
  begin
    if not ChildStyle.IsRelative then
      Result := False
    else if Style.IsHorizontalWritingMode then
      Result := ChildStyle.Top.HasPercent or ChildStyle.Bottom.HasPercent
    else
      Result := ChildStyle.Left.HasPercent or ChildStyle.Right.HasPercent;
  end;

begin
  if Child.OofDescendants <> nil then
    PropagateOofs(Child, Offset, RelativeOffset, InlineContainer);
  { percentages reach through boxes that are not placed by hand }
  if (Child.DependsOnPercentageBlockSize and not Child.IsOutOfFlow) or
    (Child.IsBox and MovesByPercentage(Child.Style)) then
    HasDescendantThatDependsOnPercentageBlockSize := True;
  { a box that is painted in one go hides the floats in it }
  if Child.IsFloating or (Child.HasFloatingDescendantsForPaint and
    not (Child.IsBox and TPhysicalBoxFragment(Child).IsPaintedAtomically)) then
    FHasFloatingDescendantsForPaint := True;
  { only within the same formatting context }
  if not Child.IsFormattingContextRoot and Child.HasAdjoiningObjectDescendants then
    HasAdjoiningObjectDescendants := True;
end;

procedure TBoxFragmentBuilder.AddInflowBounds(Child: TPhysicalFragment; const Offset: TLogicalOffset;
  const EndMarginStrut: TMarginStrut; IsSelfCollapsing: Boolean);
var
  Margins: TBoxStrut;
  Strut: TMarginStrut;
  ChildSize: TLogicalSize;
  Bounds: TLogicalRect;

  { on the side where one can scroll margins count, on the other one only if they are negative }
  procedure Restrict(var Scrolled, Other: TLayoutUnit; const Extent: TLayoutUnit);
  begin
    Other := Other.ClampNegativeToZero;
    Scrolled := MaxUnit(Scrolled, -Extent);
  end;

begin
  { a line has no margins }
  Margins := Default(TBoxStrut);
  if Child.IsBox then
    Margins := ComputeMarginsFor(Child.Style, ChildAvailableSize.InlineSize, Mode);
  { the margin below joins those that wait }
  Strut := EndMarginStrut;
  Strut.Append(Margins.BlockEnd, False);
  if IsSelfCollapsing then
    Margins.BlockEnd := Strut.Sum - EndMarginStrut.Sum
  else
    Margins.BlockEnd := Strut.Sum;
  ChildSize := Child.LogicalSize(Mode);
  Bounds := TLogicalRect.Create(Offset, ChildSize);
  { what sticks out where one cannot scroll does not matter }
  if not Margins.IsEmpty then
  begin
    if OverflowsTo(Box, Mode.InlineStart) then
      Restrict(Margins.InlineStart, Margins.InlineEnd, ChildSize.InlineSize)
    else
      Restrict(Margins.InlineEnd, Margins.InlineStart, ChildSize.InlineSize);
    if OverflowsTo(Box, Mode.BlockStart) then
      Restrict(Margins.BlockStart, Margins.BlockEnd, ChildSize.BlockSize)
    else
      Restrict(Margins.BlockEnd, Margins.BlockStart, ChildSize.BlockSize);
    { the box grows by its margins on all sides }
    Bounds.Offset := Bounds.Offset - TLogicalOffset.Create(Margins.InlineStart, Margins.BlockStart);
    Bounds.Size := Bounds.Size + Margins;
  end;
  if InflowBounds.HasValue then
    InflowBounds.Ptr^.UniteEvenIfEmpty(Bounds)
  else
    InflowBounds := Bounds;
end;

procedure TBoxFragmentBuilder.AddChild(Child: TPhysicalFragment; const Offset: TLogicalOffset;
  const EndMarginStrut: TMarginStrut; IsSelfCollapsing: Boolean; const RelativeOffset: TOptionalOffset;
  InlineContainer: TLayoutInline);
var
  Relative: TLogicalOffset;
begin
  { an inline box gets the offset from its line }
  Relative := RelativeOffset.ValueOr(Default(TLogicalOffset));
  if not RelativeOffset.HasValue and (FBoxType <> TBoxType.kInlineBox) then
  begin
    { lines have been moved by what is in them already }
    if Child.IsLineBox then
      MayHaveDescendantAboveBlockStart := MayHaveDescendantAboveBlockStart or Child.MayHaveDescendantAboveBlockStart
    else
    begin
      { position: relative moves it, but not what follows it }
      Relative := ComputeRelativeOffset(Child.Style, Mode, ChildAvailableSize);
      if ((Offset.BlockOffset < 0) and not Child.IsOutOfFlow) or
        (not Child.IsFormattingContextRoot and Child.MayHaveDescendantAboveBlockStart) then
        MayHaveDescendantAboveBlockStart := True;
    end;
    { only what scrolls needs to know how far its content goes }
    if (Box <> nil) and Box.IsScrollContainer and not Child.IsOutOfFlow then
      AddInflowBounds(Child, Offset, EndMarginStrut, IsSelfCollapsing);
  end;
  { order matters: first what it hands on, then the child itself }
  PropagateFrom(Child, Offset, Relative, InlineContainer);
  Insert(Child, Offset + Relative);
end;

procedure TBoxFragmentBuilder.AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset;
  const Margins: TOptionalStrut; const RelativeOffset: TOptionalOffset; InlineContainer: TLayoutInline);
begin
  { items in lines keep their own list too }
  if (ItemsBuilder <> nil) and ChildResult.Fragment.IsLineBox then
    ItemsBuilder.AddLine(ChildResult.Line, Offset);
  AddChild(ChildResult.Fragment, Offset, ChildResult.EndMarginStrut, ChildResult.IsSelfCollapsing, RelativeOffset,
    InlineContainer);
  { for the browser's tools and for painting }
  if Margins.HasValue then
    ChildResult.Box.Margins := Margins.Value.ToPhysical(Mode);
end;

procedure TBoxFragmentBuilder.AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset;
  const Margins: TOptionalStrut);
begin
  AddResult(ChildResult, Offset, Margins, TOptionalOffset.None, nil);
end;

procedure TBoxFragmentBuilder.AddResult(ChildResult: TLayoutResult; const Offset: TLogicalOffset);
begin
  AddResult(ChildResult, Offset, TOptionalStrut.None);
end;

procedure TBoxFragmentBuilder.MoveChildrenInDirection(const Offset: TLayoutUnit; AlongBlocks: Boolean);
var
  I: SizeInt;
  Delta: TLogicalOffset;
begin
  if Offset.IsZero then
    Exit;
  { painting has to know that children are not where the lines say }
  FHasMovedChildren := True;
  if AlongBlocks then
    Delta := TLogicalOffset.Create(LayoutUnit(0), Offset)
  else
    Delta := TLogicalOffset.Create(Offset, LayoutUnit(0));
  { all that has an offset has to move }
  if FirstBaseline.HasValue then
    FirstBaseline := FirstBaseline.Value + Delta.BlockOffset;
  if LastBaseline.HasValue then
    LastBaseline := LastBaseline.Value + Delta.BlockOffset;
  if InflowBounds.HasValue then
    InflowBounds.Ptr^.Offset := InflowBounds.Value.Offset + Delta;
  for I := 0 to High(Children) do
    Children[I].Offset := Children[I].Offset + Delta;
  for I := 0 to High(FOofCandidates) do
    FOofCandidates[I].StaticPosition.Offset := FOofCandidates[I].StaticPosition.Offset + Delta;
  if ItemsBuilder <> nil then
    ItemsBuilder.MoveChildrenInDirection(Offset, AlongBlocks);
end;

procedure TBoxFragmentBuilder.AddOofCandidate(ABox: TLayoutBox; const Position: TLogicalStaticPosition);
var
  Node: TLogicalOofNode;
begin
  Node.Box := ABox;
  Node.StaticPosition := Position;
  Node.InlineContainer := nil;
  System.Insert(Node, FOofCandidates, Length(FOofCandidates));
end;

procedure TBoxFragmentBuilder.AddOofInlineCandidate(ABox: TLayoutBox; const Offset: TLogicalOffset;
  const LineMode: TWritingDirectionMode; const LineBlockSize: TLayoutUnit);
var
  Position: TLogicalStaticPosition;
begin
  Position := TLogicalStaticPosition.Create(Offset, InlineStaticPositionEdge(ABox, nil, LineMode, LineMode.IsRtl),
    BlockStaticPositionEdge(ABox, nil, LineMode));
  { in the middle or at the end of the line, if it is aligned so }
  case Position.BlockEdge of
    TBlockEdge.kBlockCenter: Position.Offset.BlockOffset := Position.Offset.BlockOffset + LineBlockSize / 2;
    TBlockEdge.kBlockEnd: Position.Offset.BlockOffset := Position.Offset.BlockOffset + LineBlockSize;
  end;
  AddOofCandidate(ABox, Position);
end;

function TBoxFragmentBuilder.HasOofCandidates: Boolean;
begin
  Result := FOofCandidates <> nil;
end;

function TBoxFragmentBuilder.TakeOofCandidates: TLogicalOofNodes;
begin
  Result := FOofCandidates;
  FOofCandidates := nil;
end;

{ once an inline is finished: what is in it and placed against it is marked }
procedure TBoxFragmentBuilder.MoveOofCandidatesToDescendants;
var
  I: SizeInt;
begin
  OofDescendants := Concat(OofDescendants, FOofCandidates);
  FOofCandidates := nil;
  if not LayoutObject.IsLayoutInline then
    Exit;
  for I := 0 to High(OofDescendants) do
    if (OofDescendants[I].InlineContainer = nil) and
      HoldsOof(TLayoutInline(LayoutObject), OofDescendants[I].Box) then
      OofDescendants[I].InlineContainer := TLayoutInline(LayoutObject);
end;

procedure TBoxFragmentBuilder.AddAdjoiningObjectTypes(Types: TAdjoiningObjectTypes);
begin
  AdjoiningObjectTypes := AdjoiningObjectTypes + Types;
  HasAdjoiningObjectDescendants := HasAdjoiningObjectDescendants or (Types <> []);
end;

procedure TBoxFragmentBuilder.ResetAdjoiningObjectTypes;
begin
  AdjoiningObjectTypes := [];
  HasAdjoiningObjectDescendants := False;
end;

{ for a box that has just one }
procedure TBoxFragmentBuilder.SetBaselines(const Baseline: TLayoutUnit);
begin
  FirstBaseline := Baseline;
  LastBaseline := Baseline;
end;

procedure TBoxFragmentBuilder.ClearBaselines;
begin
  FirstBaseline.Reset;
  LastBaseline.Reset;
end;

function TBoxFragmentBuilder.BfcOffset: TBfcOffset;
begin
  Result := TBfcOffset.Create(BfcLineOffset, BfcBlockOffset.Value);
end;

function TBoxFragmentBuilder.Finish: TLayoutResult;
begin
  { now that the size is known }
  LayoutOutOfFlowParts(Self);
  Result := ToBoxFragment;
end;

function TBoxFragmentBuilder.ToBoxFragment: TLayoutResult;
begin
  Result := ToFragment(Mode.WritingMode);
end;

{ in lines the sides are over and under, which in some vertical modes are the other way round }
function TBoxFragmentBuilder.ToInlineBoxFragment: TLayoutResult;
begin
  Result := ToFragment(ToLineWritingMode(Mode.WritingMode));
end;

{ the places as seen from left and top }
function TBoxFragmentBuilder.PhysicalOofDescendants(const OuterSize: TPhysicalSize): TArray<TPhysicalOofNode>;
var
  Converter: TWritingModeConverter;
  Node: TPhysicalOofNode;
  I: SizeInt;
begin
  Converter := TWritingModeConverter.Create(Mode, OuterSize);
  Result := nil;
  SetLength(Result, Length(OofDescendants));
  for I := 0 to High(OofDescendants) do
  begin
    Node.Box := OofDescendants[I].Box;
    Node.StaticPosition := OofDescendants[I].StaticPosition.ToPhysical(Converter);
    Node.InlineContainer := OofDescendants[I].InlineContainer;
    Result[I] := Node;
  end;
end;

function TBoxFragmentBuilder.ToFragment(PhysicalMode: TWritingMode): TLayoutResult;
var
  Fragment: TPhysicalBoxFragment;
  Converter: TWritingModeConverter;
  I: SizeInt;

  { which borders of an inline box are drawn here }
  procedure IncludeSide(Side: TPhysicalDirection; IsThere: Boolean);
  begin
    case Side of
      TPhysicalDirection.kUp: Fragment.IncludeTop := IsThere;
      TPhysicalDirection.kRight: Fragment.IncludeRight := IsThere;
      TPhysicalDirection.kDown: Fragment.IncludeBottom := IsThere;
      TPhysicalDirection.kLeft: Fragment.IncludeLeft := IsThere;
    end;
  end;

begin
  Fragment := TPhysicalBoxFragment.Create;
  Fragment.LayoutObject := LayoutObject;
  Fragment.StyleVariant := StyleVariant;
  { the size is turned, and all offsets below need it }
  Fragment.Size := Size.ToPhysical(Mode.WritingMode);
  Fragment.BoxType := BoxType;
  Fragment.IsHiddenForPaint := Space.IsHiddenForPaint or IsHiddenForPaint;
  { it is a block in an inline if the box itself says so, or the line that holds it }
  Fragment.IsBlockInInline := IsBlockInInline or ((Fragment.BoxType = TBoxType.kNormalBox) and (Box <> nil) and
    Box.IsBlockInInline);
  Fragment.HasFloatingDescendantsForPaint := FHasFloatingDescendantsForPaint;
  Fragment.HasAdjoiningObjectDescendants := HasAdjoiningObjectDescendants;
  Fragment.MayHaveDescendantAboveBlockStart := MayHaveDescendantAboveBlockStart;
  Fragment.DependsOnPercentageBlockSize := HasDescendantThatDependsOnPercentageBlockSize;
  { does its own height depend on a percentage? }
  if Box <> nil then
    Fragment.DependsOnPercentageBlockSize := (HasDescendantThatDependsOnPercentageBlockSize and
      UseParentPercentageBlockSizeForChildren(Box)) or Style.LogicalHeight.MayHavePercentDependence or
      Style.LogicalMinHeight.MayHavePercentDependence or Style.LogicalMaxHeight.MayHavePercentDependence;

  { with the final size, places counted from the right can be turned }
  Converter := TWritingModeConverter.Create(TWritingDirectionMode.Create(PhysicalMode, Mode.Direction), Fragment.Size);
  SetLength(Fragment.Children, Length(Children));
  for I := 0 to High(Children) do
  begin
    Fragment.Children[I].Fragment := Children[I].Fragment;
    Fragment.Children[I].Offset := Converter.ToPhysical(Children[I].Offset, Children[I].Fragment.Size);
  end;
  { and those in lines }
  if ItemsBuilder <> nil then
    Fragment.Items := ItemsBuilder.ToFragmentItems(Fragment.Size);

  Fragment.OofDescendants := PhysicalOofDescendants(Fragment.Size);

  { borders and paddings are kept for painting }
  Fragment.Border := Geometry.Border.ToPhysical(Mode);
  Fragment.Padding := Geometry.Padding.ToPhysical(Mode);
  Converter := TWritingModeConverter.Create(Mode, Fragment.Size);
  Fragment.HasInflowBounds := InflowBounds.HasValue;
  if InflowBounds.HasValue then
    Fragment.InflowBounds := Converter.ToPhysical(InflowBounds.Value);
  Fragment.IsPaintedAtomically := Space.IsPaintedAtomically;
  Fragment.IsInlineFormattingContext := IsInlineFormattingContext;
  Fragment.IsFieldsetContainer := IsFieldsetContainer;
  Fragment.IsTablePart := IsTablePart;
  Fragment.IsOpaque := IsOpaque;
  Fragment.HasMovedChildren := FHasMovedChildren;
  Fragment.HasCollapsedBorders := HasCollapsedBorders;
  Fragment.TableCellColumnIndex := TableCellColumnIndex;
  Fragment.TableData := TableData;
  Fragment.GapData := GapData;
  IncludeSide(Mode.InlineStart, SidesToInclude.InlineStart);
  IncludeSide(Mode.InlineEnd, SidesToInclude.InlineEnd);
  IncludeSide(Mode.BlockStart, SidesToInclude.BlockStart);
  IncludeSide(Mode.BlockEnd, SidesToInclude.BlockEnd);
  { contain: layout hides the baseline, but not that of a cell }
  if not LayoutObject.ShouldApplyLayoutContainment or LayoutObject.IsTableCell then
  begin
    Fragment.FirstBaseline := FirstBaseline;
    Fragment.LastBaseline := LastBaseline;
  end;
  Fragment.UseLastBaselineForInlineBaseline := UseLastBaselineForInlineBaseline;

  { a result with everything but the fragment, which is also what an aborted layout gives }
  Result := Abort(TLayoutStatus.kSuccess);
  Result.Fragment := Fragment;
end;

function TBoxFragmentBuilder.Abort(Status: TLayoutStatus): TLayoutResult;
begin
  { what the layout of the parent goes on with }
  Result := TLayoutResult.Create;
  Result.Status := Status;
  Result.Space := Space;
  Result.ExclusionSpace := ExclusionSpace;
  Result.BfcLineOffset := BfcLineOffset;
  Result.BfcBlockOffset := BfcBlockOffset;
  Result.EndMarginStrut := EndMarginStrut;
  Result.IntrinsicBlockSize := IntrinsicBlockSize;
  Result.AnnotationOverflow := AnnotationOverflow;
  Result.BlockEndAnnotationSpace := BlockEndAnnotationSpace;
  Result.AdjoiningObjectTypes := AdjoiningObjectTypes;
  Result.IsSelfCollapsing := IsSelfCollapsing;
  Result.IsPushedByFloats := IsPushedByFloats;
  Result.IsInitialBlockSizeIndefinite := IsInitialBlockSizeIndefinite;
  Result.HasDescendantThatDependsOnPercentageBlockSize := HasDescendantThatDependsOnPercentageBlockSize;
  Result.LinesUntilClamp := LinesUntilClamp;
  Result.WouldBeLastLineIfNotForEllipsis := WouldBeLastLineIfNotForEllipsis;
  Result.AlgorithmData := AlgorithmData;
end;

{ TLineBoxFragmentBuilder }

constructor TLineBoxFragmentBuilder.Create(Block: TLayoutBlockFlow; ASpace: TConstraintSpace);
begin
  { in a line all places are counted from the left }
  CreateForInline(Block, Block.Style, ASpace, TWritingDirectionMode.Create(ASpace.Mode.WritingMode,
    TTextDirection.kLtr));
  Metrics := TFontHeight.Empty;
end;

procedure TLineBoxFragmentBuilder.Trace(Visitor: TVisitor);
begin
  inherited;
  Visitor.Trace(BreakToken);
end;

procedure TLineBoxFragmentBuilder.Reset;
begin
  { the same line may be tried several times, beside different floats }
  Children := nil;
  FOofCandidates := nil;
  UnpositionedListMarker := nil;
  AnnotationOverflow := LayoutUnit(0);
  BfcBlockOffset := TOptionalUnit.None;
  LineBoxBfcBlockOffset := TOptionalUnit.None;
  IsPushedByFloats := False;
  Size.InlineSize := LayoutUnit(0);
  Metrics := TFontHeight.Empty;
  IsEmptyLine := False;
  FHasFloatingDescendantsForPaint := False;
  HasDescendantThatDependsOnPercentageBlockSize := False;
end;

function TLineBoxFragmentBuilder.LineHeight: TLayoutUnit;
begin
  Result := Metrics.LineHeight.ClampNegativeToZero;
end;

function TLineBoxFragmentBuilder.ToLineBoxFragment: TLayoutResult;
var
  Fragment: TPhysicalLineBoxFragment;
begin
  { the mode in which upright letters stand on a line }
  Mode := TWritingDirectionMode.Create(ToLineWritingMode(Mode.WritingMode), Mode.Direction);
  Fragment := TPhysicalLineBoxFragment.Create;
  Fragment.LayoutObject := LayoutObject;
  Fragment.StyleVariant := StyleVariant;
  Fragment.Size := Size.ToPhysical(Mode.WritingMode);
  Fragment.OofDescendants := PhysicalOofDescendants(Fragment.Size);
  Fragment.IsHiddenForPaint := Space.IsHiddenForPaint or IsHiddenForPaint;
  Fragment.IsBlockInInline := IsBlockInInline;
  Fragment.HasFloatingDescendantsForPaint := FHasFloatingDescendantsForPaint;
  Fragment.HasAdjoiningObjectDescendants := HasAdjoiningObjectDescendants;
  Fragment.DependsOnPercentageBlockSize := HasDescendantThatDependsOnPercentageBlockSize;
  Fragment.MayHaveDescendantAboveBlockStart := MayHaveDescendantAboveBlockStart;
  Fragment.IsEmpty := IsEmptyLine;
  Fragment.Metrics := Metrics;
  Fragment.BaseDirection := BaseDirection;
  Fragment.HasHanging := HasHanging;
  Fragment.BreakToken := BreakToken;
  Result := Abort(TLayoutStatus.kSuccess);
  Result.Fragment := Fragment;
  Result.LineBoxBfcBlockOffset := LineBoxBfcBlockOffset;
  Result.ClearanceAfterLine := ClearanceAfterLine;
end;

end.
