{ blink.out_of_flow_layout_part - places boxes with position: absolute and fixed. After Chromium 150's
  third_party/blink/renderer/core/layout/out_of_flow_layout_part.* and inline/inline_containing_block_utils.*. Copyright
  2016 and 2020 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Such a box goes up from box to box together with the place where it would be otherwise, until one comes that it is
  placed against.

  What is different here:
  - No pages and columns, no anchors and position-try, and no top layer. }
unit blink.out_of_flow_layout_part;
{$mode delphi}{$H+}{$scopedenums on}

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
    function IsContainingBlockFor(const Candidate: TLogicalOofNode): Boolean;
    procedure GatherFromItems(Items: TFragmentItems; const Offset: TPhysicalOffset; var Geometry: TInlineGeometry);
    procedure AddInlineContainingBlock(Container: TLayoutInline);
    function ContainingBlockOf(const Candidate: TLogicalOofNode): TContainingBlockInfo;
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
  Border := FBuilder.Geometry.Border + FBuilder.Geometry.Scrollbar;
  FDefault.Mode := FBuilder.Space.Mode;
  FDefault.IsHiddenForPaint := FBuilder.Space.IsHiddenForPaint;
  FDefault.Rect := TLogicalRect.Create(TLogicalOffset.Create(Border.InlineStart, Border.BlockStart),
    ShrinkLogicalSize(FBuilder.Size, Border));
end;

function TOutOfFlowLayoutPart.IsContainingBlockFor(const Candidate: TLogicalOofNode): Boolean;
begin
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
  for Item in Items.Items do
  begin
    if Item.ItemType = TFragmentItemType.kLine then
      Line := Item.Line;
    if (Item.Box = nil) or (Item.LayoutObject <> Geometry.Inline_) then
      Continue;
    Rect := Item.Rect + Offset;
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
  for I := 0 to High(FInlines) do
    if FInlines[I].Inline_ = Container then
      Exit;
  Geometry := Default(TInlineGeometry);
  Geometry.Inline_ := Container;
  Converter := TWritingModeConverter.Create(FDefault.Mode, FBuilder.Size);
  if FBuilder.ItemsBuilder <> nil then
    GatherFromItems(FBuilder.ItemsBuilder.ToFragmentItems(Converter.OuterSize), Default(TPhysicalOffset), Geometry)
  else
    { the inline is in one of the blocks without an element of their own }
    for Child in FBuilder.Children do
      if (Child.Fragment is TPhysicalBoxFragment) and Child.Fragment.LayoutObject.IsAnonymousBlockFlow and
        (TPhysicalBoxFragment(Child.Fragment).Items <> nil) then
        GatherFromItems(TPhysicalBoxFragment(Child.Fragment).Items, Converter.ToPhysical(Child.Offset,
          Child.Fragment.Size), Geometry);

  Info.Inline_ := Container;
  Info.Mode := Container.Style.GetWritingDirection;
  Info.IsHiddenForPaint := Geometry.IsHiddenForPaint;
  Border := ComputeBordersForInline(Container.Style);
  IsSameDirection := FDefault.Mode = Info.Mode;
  Start := Converter.ToLogical(Geometry.First.Offset, Geometry.First.Size);
  End_ := Converter.ToLogical(Geometry.Last.Offset, Geometry.Last.Size) + Converter.ToLogical(Geometry.Last.Size);
  { it is at the start of its first and at the end of its last line }
  Start.BlockOffset := Start.BlockOffset + Border.BlockStart;
  End_.BlockOffset := End_.BlockOffset - Border.BlockEnd;
  if IsSameDirection then
  begin
    Start.InlineOffset := Start.InlineOffset + Border.InlineStart;
    End_.InlineOffset := End_.InlineOffset - Border.InlineEnd;
  end;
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
  if Candidate.InlineContainer <> nil then
    for I := 0 to High(FInlines) do
      if FInlines[I].Inline_ = Candidate.InlineContainer then
        Exit(FInlines[I]);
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
  Info := ContainingBlockOf(Candidate);
  Box := Candidate.Box;
  Style := Box.Style;
  Own := Style.GetWritingDirection;
  Container := FBuilder.Space.Mode;
  ContentSize := Info.Rect.Size.ToPhysical(Container.WritingMode);

  Space := TConstraintSpace.Create(Container.WritingMode, Own, True);
  Space.SetAvailableSize(Info.Rect.Size);
  Space.SetPercentageSize(Info.Rect.Size);
  Space.IsHiddenForPaint := Info.IsHiddenForPaint;

  Alignment := ComputeAlignment(Style, Info.Mode, Own);
  Insets := ComputeOutOfFlowInsets(Style, Space.AvailableSize);
  StaticPosition := Candidate.StaticPosition;
  StaticPosition.Offset := StaticPosition.Offset - Info.Rect.Offset;
  StaticPosition := TLogicalStaticPosition.FromPhysical(
    StaticPosition.ToPhysical(TWritingModeConverter.Create(Container, ContentSize)),
    TWritingModeConverter.Create(Own, ContentSize));
  Imcb := ComputeInsetModifiedContainingBlock(Box, Space.AvailableSize, Alignment, Insets, StaticPosition, Info.Mode,
    Own);
  BorderPadding := ComputeBorders(Space, Box) + ComputePadding(Space, Style);
  InlineBehavior := BehaviorOf(Alignment.Inline_.Position, Imcb.Inline_.HasAutoInset);
  BlockBehavior := BehaviorOf(Alignment.Block.Position, Imcb.Block.HasAutoInset);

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
  Dimensions := Default(TOofDimensions);
  ComputeOofInlineDimensions(Box, Space, Imcb, BorderPadding, ReplacedSizeOrNil, Default(TBoxStrut), InlineBehavior,
    BlockBehavior, Info.Mode, Dimensions);
  Result := ComputeOofBlockDimensions(Box, Space, Imcb, BorderPadding, ReplacedSizeOrNil, Default(TBoxStrut),
    BlockBehavior, Info.Mode, Dimensions);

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
  if Builder.HasOofCandidates then
    TOutOfFlowLayoutPart.Create(Builder).LayoutCandidates(Builder.TakeOofCandidates);
end;

end.
