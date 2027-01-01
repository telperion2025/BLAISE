{ blink.out_of_flow_layout_part - places boxes with position: absolute and fixed. After Chromium 150's
  third_party/blink/renderer/core/layout/out_of_flow_layout_part.* and inline/inline_containing_block_utils.*. Copyright
  2016 and 2020 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Such a box goes up from box to box together with the place where it would be otherwise, until one comes that it is
  placed against.

  What is different here:
  - No pages and columns, no anchors and position-try, and no top layer. }
unit blink.out_of_flow_layout_part;
{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.fragment_builder;

{ those that Builder's box is the container of. The others go on to the box around it }
procedure LayoutOutOfFlowParts(Builder: TBoxFragmentBuilder);

implementation

uses
  blink.heap, blink.optional, blink.layout_unit, blink.writing_mode, blink.computed_style, blink.css_value_keywords,
  blink.layout_style, blink.style_alignment, blink.layout_geometry, blink.layout_object, blink.constraint_space,
  blink.layout_result, blink.length_utils, blink.block_node, blink.absolute_utils, blink.grid_data,
  blink.grid_layout_utils;

type
  { what a box is placed against: this box, or an inline in it }
  TContainingBlockInfo = record
    { nil for the box itself }
    Inline_: TLayoutInline;
    Mode: TWritingDirectionMode;
    IsHiddenForPaint: Boolean;
    { without the borders, in the box }
    Rect: TLogicalRect;
  end;

  { what an inline takes of its first and of its last line }
  TInlineGeometry = record
    Inline_: TLayoutInline;
    IsFound, IsHiddenForPaint: Boolean;
    First, Last: TPhysicalRect;
  end;

  TOutOfFlowLayoutPart = class(TGarbageCollected)
  private
    FBuilder: TBoxFragmentBuilder;
    FDefault: TContainingBlockInfo;
    FInlines: TArray<TContainingBlockInfo>;
    { is this the box that it has been looking for? }
    function IsContainingBlockFor(const Candidate: TLogicalOofNode): Boolean;
    { looks in the lines for the pieces of an inline }
    procedure GatherFromItems(Items: TFragmentItems; const Offset: TPhysicalOffset; var Geometry: TInlineGeometry);
    { measures an inline, once }
    procedure AddInlineContainingBlock(Container: TLayoutInline);
    { with a grid it can be a part of it }
    function ContainingBlockOf(const Candidate: TLogicalOofNode): TContainingBlockInfo;
    { finds size and place, and lays it out }
    function LayoutNode(const Candidate: TLogicalOofNode): TLayoutResult;
    procedure LayoutCandidates(const Candidates: TLogicalOofNodes);
  public
    constructor Create(ABuilder: TBoxFragmentBuilder);
  end;

constructor TOutOfFlowLayoutPart.Create(ABuilder: TBoxFragmentBuilder);
var
  Border: TBoxStrut;
begin
  inherited Create;
  FBuilder := ABuilder;
  { the edge that top and left are counted from is within the border }
  Border := FBuilder.Geometry.Border + FBuilder.Geometry.Scrollbar;
  FDefault.Mode := FBuilder.Space.Mode;
  FDefault.IsHiddenForPaint := FBuilder.Space.IsHiddenForPaint;
  FDefault.Rect := TLogicalRect.Create(TLogicalOffset.Create(Border.InlineStart, Border.BlockStart),
    ShrinkLogicalSize(FBuilder.Size, Border));
end;

function TOutOfFlowLayoutPart.IsContainingBlockFor(const Candidate: TLogicalOofNode): Boolean;
begin
  { an inline can be a container only through its block }
  if Candidate.InlineContainer <> nil then
    Result := FBuilder.LayoutObject = Candidate.Box.ContainingBlock
  else if Candidate.Box.Style.Position = TCSSValueID.kFixed then
    Result := FBuilder.LayoutObject.CanContainFixed
  else
    Result := FBuilder.LayoutObject.CanContainAbsolute;
end;

{ Offset: that of the box with the items }
procedure TOutOfFlowLayoutPart.GatherFromItems(Items: TFragmentItems; const Offset: TPhysicalOffset;
  var Geometry: TInlineGeometry);
var
  Line, FirstLine, LastLine: TPhysicalLineBoxFragment;
  Item: TFragmentItem;
  Rect: TPhysicalRect;
begin
  Line := nil;
  FirstLine := nil;
  LastLine := nil;
  { lines come before what is in them }
  for Item in Items.Items do
  begin
    if Item.ItemType = TFragmentItemType.kLine then
      Line := Item.Line;
    { only pieces of that inline }
    if (Item.Box = nil) or (Item.LayoutObject <> Geometry.Inline_) then
      Continue;
    Rect := Item.Rect + Offset;
    { more pieces in the first line }
    if (FirstLine <> nil) and (FirstLine = Line) then
      Geometry.First.Unite(Rect)
    else if not Geometry.IsFound then
    begin
      Geometry.IsFound := True;
      Geometry.IsHiddenForPaint := Line.IsHiddenForPaint;
      FirstLine := Line;
      LastLine := Line;
      Geometry.First := Rect;
      Geometry.Last := Rect;
    end;
    { the last line is the one that came last, unless it is empty }
    if LastLine = Line then
      Geometry.Last.Unite(Rect)
    else if not Line.IsEmpty then
    begin
      LastLine := Line;
      Geometry.Last := Rect;
    end;
  end;
end;

procedure TOutOfFlowLayoutPart.AddInlineContainingBlock(Container: TLayoutInline);
var
  Geometry: TInlineGeometry;
  Converter: TWritingModeConverter;
  Info: TContainingBlockInfo;
  Child: TLogicalFragmentLink;
  Border: TBoxStrut;
  Start, End_: TLogicalOffset;
  IsSameDirection: Boolean;
  I: SizeInt;
begin
  { it may have been measured for another box }
  for I := 0 to High(FInlines) do
    if FInlines[I].Inline_ = Container then
      Exit;
  Geometry := Default(TInlineGeometry);
  Geometry.Inline_ := Container;
  Converter := TWritingModeConverter.Create(FDefault.Mode, FBuilder.Size);
  { lines straight in this box }
  if FBuilder.ItemsBuilder <> nil then
    GatherFromItems(FBuilder.ItemsBuilder.ToFragmentItems(Converter.OuterSize), Default(TPhysicalOffset), Geometry)
  else
    { the inline is in one of the blocks without an element of their own }
    for Child in FBuilder.Children do
      if (Child.Fragment is TPhysicalBoxFragment) and Child.Fragment.LayoutObject.IsAnonymousBlockFlow and
        (TPhysicalBoxFragment(Child.Fragment).Items <> nil) then
        GatherFromItems(TPhysicalBoxFragment(Child.Fragment).Items, Converter.ToPhysical(Child.Offset,
          Child.Fragment.Size), Geometry);

  { the inline has a direction of its own }
  Info.Inline_ := Container;
  Info.Mode := Container.Style.GetWritingDirection;
  Info.IsHiddenForPaint := Geometry.IsHiddenForPaint;
  Border := ComputeBordersForInline(Container.Style);
  IsSameDirection := FDefault.Mode = Info.Mode;
  { to this box's own start, whichever side that is }
  Start := Converter.ToLogical(Geometry.First.Offset, Geometry.First.Size);
  End_ := Converter.ToLogical(Geometry.Last.Offset, Geometry.Last.Size) + Converter.ToLogical(Geometry.Last.Size);
  { it is at the start of its first and at the end of its last line }
  Start.BlockOffset := Start.BlockOffset + Border.BlockStart;
  End_.BlockOffset := End_.BlockOffset - Border.BlockEnd;
  { with another direction its start and end borders are at other sides }
  if IsSameDirection then
  begin
    Start.InlineOffset := Start.InlineOffset + Border.InlineStart;
    End_.InlineOffset := End_.InlineOffset - Border.InlineEnd;
  end;
  { the end may be before the start if the lines are short }
  Info.Rect.Size := TLogicalSize.Create((End_.InlineOffset - Start.InlineOffset).ClampNegativeToZero,
    (End_.BlockOffset - Start.BlockOffset).ClampNegativeToZero);
  Info.Rect.Offset := Start;
  Insert(Info, FInlines, Length(FInlines));
end;

function TOutOfFlowLayoutPart.ContainingBlockOf(const Candidate: TLogicalOofNode): TContainingBlockInfo;
var
  I: SizeInt;
begin
  Result := FDefault;
  { an inline was measured before this }
  if Candidate.InlineContainer <> nil then
    for I := 0 to High(FInlines) do
      if FInlines[I].Inline_ = Candidate.InlineContainer then
        Exit(FInlines[I]);
  { grid-row and grid-column name a part of the grid }
  if IsPlacedWithinGridArea(FBuilder.LayoutObject, Candidate.Box.Style) then
    Result.Rect := OutOfFlowContainingRect(FBuilder.Box, FBuilder.AlgorithmData as TGridLayoutData,
      Candidate.Box.Style, FDefault.Rect);
end;

function TOutOfFlowLayoutPart.LayoutNode(const Candidate: TLogicalOofNode): TLayoutResult;
var
  Info: TContainingBlockInfo;
  Box: TLayoutBox;
  Style: TComputedStyle;
  { of the box, and of the one that it is laid out in }
  Own, Container: TWritingDirectionMode;
  Space, ChildSpace: TConstraintSpace;
  ContentSize: TPhysicalSize;
  Alignment: TLogicalAlignment;
  Insets: TOofInsets;
  StaticPosition: TLogicalStaticPosition;
  Imcb: TInsetModifiedContainingBlock;
  BorderPadding, Inset: TBoxStrut;
  InlineBehavior, BlockBehavior: TAutoSizeBehavior;
  ReplacedSize: TLogicalSize;
  ReplacedSizeOrNil: PLogicalSize;
  Dimensions: TOofDimensions;

  { how large the box is if its size is auto }
  function BehaviorOf(Position: TItemPosition; HasAutoInset: Boolean): TAutoSizeBehavior;
  begin
    if HasAutoInset then
      Result := TAutoSizeBehavior.kFitContent
    else if Position = TItemPosition.kStretch then
      Result := TAutoSizeBehavior.kStretchExplicit
    else if (Position = TItemPosition.kNormal) and not Box.IsTable and not Box.IsReplaced then
      Result := TAutoSizeBehavior.kStretchImplicit
    else
      Result := TAutoSizeBehavior.kFitContent;
  end;

begin
  { what it is placed against, and from where it is seen }
  Info := ContainingBlockOf(Candidate);
  Box := Candidate.Box;
  Style := Box.Style;
  Own := Style.GetWritingDirection;
  Container := FBuilder.Space.Mode;
  ContentSize := Info.Rect.Size.ToPhysical(Container.WritingMode);

  { seen with the mode of the box itself }
  Space := TConstraintSpace.Create(Container.WritingMode, Own, True);
  Space.SetAvailableSize(Info.Rect.Size);
  Space.SetPercentageSize(Info.Rect.Size);
  Space.IsHiddenForPaint := Info.IsHiddenForPaint;

  { what the style says: alignment, edges, and where it would be otherwise }
  Alignment := ComputeAlignment(Style, Info.Mode, Own);
  Insets := ComputeOutOfFlowInsets(Style, Space.AvailableSize);
  StaticPosition := Candidate.StaticPosition;
  StaticPosition.Offset := StaticPosition.Offset - Info.Rect.Offset;
  { turned from the mode of the container to that of the box }
  StaticPosition := TLogicalStaticPosition.FromPhysical(
    StaticPosition.ToPhysical(TWritingModeConverter.Create(Container, ContentSize)),
    TWritingModeConverter.Create(Own, ContentSize));
  { the room that remains between the edges }
  Imcb := ComputeInsetModifiedContainingBlock(Box, Space.AvailableSize, Alignment, Insets, StaticPosition, Info.Mode,
    Own);
  BorderPadding := ComputeBorders(Space, Box) + ComputePadding(Space, Style);
  InlineBehavior := BehaviorOf(Alignment.Inline_.Position, Imcb.Inline_.HasAutoInset);
  BlockBehavior := BehaviorOf(Alignment.Block.Position, Imcb.Block.HasAutoInset);

  { images have their size without a layout }
  ReplacedSizeOrNil := nil;
  if Box.IsReplaced then
  begin
    ChildSpace := TConstraintSpace.Create(Own.WritingMode, Own, True);
    ChildSpace.SetAvailableSize(Imcb.Size);
    ChildSpace.SetPercentageSize(Space.PercentageSize);
    ChildSpace.SetInlineAutoBehavior(InlineBehavior);
    ChildSpace.SetBlockAutoBehavior(BlockBehavior);
    ReplacedSize := ComputeReplacedSize(Box, ChildSpace, BorderPadding);
    ReplacedSizeOrNil := @ReplacedSize;
  end;
  { first the width, as the height may depend on it }
  Dimensions := Default(TOofDimensions);
  ComputeOofInlineDimensions(Box, Space, Imcb, BorderPadding, ReplacedSizeOrNil, Default(TBoxStrut), InlineBehavior,
    BlockBehavior, Info.Mode, Dimensions);
  Result := ComputeOofBlockDimensions(Box, Space, Imcb, BorderPadding, ReplacedSizeOrNil, Default(TBoxStrut),
    BlockBehavior, Info.Mode, Dimensions);

  { the height was known without a layout, so that is still to be done }
  if Result = nil then
  begin
    ChildSpace := TConstraintSpace.Create(Own.WritingMode, Own, True);
    if Box.IsReplaced then
    begin
      ChildSpace.SetAvailableSize(Dimensions.Size);
      ChildSpace.SetIsFixedBlockSize(True);
    end
    else
    begin
      ChildSpace.SetAvailableSize(TLogicalSize.Create(Dimensions.Size.InlineSize, Imcb.BlockSize));
      ChildSpace.SetBlockAutoBehavior(BlockBehavior);
    end;
    ChildSpace.SetPercentageSize(ToLogicalSize(ContentSize, Own.WritingMode));
    ChildSpace.SetIsFixedInlineSize(True);
    ChildSpace.IsHiddenForPaint := Info.IsHiddenForPaint;
    Result := LayoutBlockNode(Box, ChildSpace);
  end;
  { back to the mode of the container, whose builder takes it }
  Inset := ToLogicalStrut(Dimensions.Inset.ToPhysical(Own), Container);
  Result.OofOffset := Info.Rect.Offset + TLogicalOffset.Create(Inset.InlineStart, Inset.BlockStart);
  Result.OofInsets := Inset;
  Result.Box.Margins := Dimensions.Margins.ToPhysical(Own);
end;

procedure TOutOfFlowLayoutPart.LayoutCandidates(const Candidates: TLogicalOofNodes);
var
  I: SizeInt;
  LayoutResult: TLayoutResult;
begin
  for I := 0 to High(Candidates) do
    { not for this box: goes on outwards }
    if not IsContainingBlockFor(Candidates[I]) then
      Insert(Candidates[I], FBuilder.OofDescendants, Length(FBuilder.OofDescendants))
    else
    begin
      if Candidates[I].InlineContainer <> nil then
        AddInlineContainingBlock(Candidates[I].InlineContainer);
      LayoutResult := LayoutNode(Candidates[I]);
      FBuilder.AddResult(LayoutResult, LayoutResult.OofOffset, TOptionalStrut.None, TOptionalOffset.None,
        Candidates[I].InlineContainer);
      { those with position: fixed in it may be placed against this box too }
      if FBuilder.HasOofCandidates then
        LayoutCandidates(FBuilder.TakeOofCandidates);
    end;
end;

procedure LayoutOutOfFlowParts(Builder: TBoxFragmentBuilder);
begin
  { most boxes have none }
  if Builder.HasOofCandidates then
    TOutOfFlowLayoutPart.Create(Builder).LayoutCandidates(Builder.TakeOofCandidates);
end;

initialization
  { nobody else knows this class }
  AddLayoutClasses([TOutOfFlowLayoutPart]);
end.
