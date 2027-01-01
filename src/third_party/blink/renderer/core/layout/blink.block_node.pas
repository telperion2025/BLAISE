{ blink.block_node - lays out a box with the algorithm for its kind, or finds out how wide it wants to be, and keeps the
  results. After Chromium 150's third_party/blink/renderer/core/layout/block_node.*, layout_input_node.* and
  layout_algorithm.h. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - A result is used again only for the very same room. There are no other uses of old results, as nothing in the tree
    changes.
  - Nothing for scroll bars, scroll anchors, container queries and scroll markers. }
unit blink.block_node;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.writing_mode, blink.computed_style, blink.dom, blink.layout_geometry,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.fragment_builder, blink.length_utils;

type
  { a child of a block: a box, or all lines of a block that has them. Box is then that block itself }
  TLayoutInputNode = record
    Box: TLayoutBox;
    IsInline: Boolean;
    class function Create(ABox: TLayoutBox; AIsInline: Boolean = False): TLayoutInputNode; static;
    { there is no such node }
    function IsNull: Boolean; inline;
    function Style: TComputedStyle; inline;
    function IsFloating: Boolean; inline;
    function IsOutOfFlow: Boolean; inline;
    function IsReplaced: Boolean; inline;
    function IsAnonymousBlockFlow: Boolean; inline;
    function CreatesNewFormattingContext: Boolean; inline;
    { null at the end, and always after lines }
    function NextSibling: TLayoutInputNode;
  end;

  { lays out one box, once }
  TLayoutAlgorithm = class abstract(TGarbageCollected)
  protected
    Builder: TBoxFragmentBuilder;
    function Space: TConstraintSpace; inline;
    function Style: TComputedStyle; inline;
    function Box: TLayoutBox; inline;
    function BorderPadding: TBoxStrut; inline;
    function ChildAvailableSize: TLogicalSize; inline;
  public
    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry); virtual;
    procedure Trace(Visitor: TVisitor); override;
    function Layout: TLayoutResult; virtual; abstract;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; virtual; abstract;
  end;
  { so that the right one can be made for each kind of box }
  TLayoutAlgorithmClass = class of TLayoutAlgorithm;

{ the whole page, in a window of the size that View knows }
function LayoutPage(View: TLayoutView): TLayoutResult;
function LayoutBlockNode(Box: TLayoutBox; Space: TConstraintSpace): TLayoutResult;
{ as it was laid out the last time. 0 by 0 if it was not }
function LaidOutSizeOf(Box: TLayoutBox): TPhysicalSize;
{ the same without borders and paddings }
function LaidOutContentSizeOf(Box: TLayoutBox): TPhysicalSize;
{ one that stands in a line. ParentSpace is that of the block with the line }
function LayoutAtomicInline(Box: TLayoutBox; ParentSpace: TConstraintSpace; ParentStyle: TComputedStyle;
  UseFirstLineStyle: Boolean; BaselineAlgorithm: TBaselineAlgorithmType = TBaselineAlgorithmType.kInlineBlock):
  TLayoutResult;
function ComputeMinMaxSizes(Box: TLayoutBox; ContainerMode: TWritingMode; SizeType: TSizeType; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; overload;
{ without floats beside it }
function ComputeMinMaxSizes(Box: TLayoutBox; ContainerMode: TWritingMode; SizeType: TSizeType;
  Space: TConstraintSpace): TMinMaxSizesResult; overload;

function FirstChildNode(Box: TLayoutBox): TLayoutInputNode;
{ has it lines? }
function IsInlineFormattingContextRoot(Box: TLayoutBox): Boolean;

{ --- what a box is }
function InitialContainingBlockSize(Box: TLayoutBox): TPhysicalSize;
{ the root and the body in quirks mode }
function IsQuirkyAndFillsViewport(Box: TLayoutBox): Boolean;
{ some margins in it do not count }
function IsQuirkyContainer(Box: TLayoutBox): Boolean;
function UseParentPercentageBlockSizeForChildren(Box: TLayoutBox): Boolean;
{ those that have a look and a size of their own }
function IsFormControl(Element: TElement): Boolean;
function IsRenderedLegend(LayoutObject: TLayoutObject): Boolean;
function IsTextControlPlaceholder(LayoutObject: TLayoutObject): Boolean;
{ does what is too large stick out on that side? }
function OverflowsTo(Box: TLayoutBox; Side: TPhysicalDirection): Boolean;

{ --- sizes that do not come from the content. kIndefiniteSize if there is none. Inline_: along the lines }
{ contain-intrinsic-size, only if contain: size is in effect }
function IntrinsicContentSizeByContainment(Box: TLayoutBox; Inline_: Boolean): TLayoutUnit;
{ of an image or the like }
function ReplacedNaturalSize(Box: TLayoutBox): TLogicalSize;
{ empty if it has none }
function ReplacedAspectRatio(Box: TLayoutBox): TLogicalSize;
{ half of the shared borders if border-collapse is collapse }
function TableBorder(Table: TLayoutBox): TBoxStrut;
function ComputeTableInlineSize(Table: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut):
  TLayoutUnit;

implementation

uses
  gfx.geometry, blink.length, blink.length_functions, blink.computed_style_constants, blink.string_functions,
  blink.qualified_name, blink.atomic_string,
  blink.css_value_keywords, blink.text_direction, blink.layout_style, blink.inline_node, blink.block_layout_algorithm,
  blink.replaced_layout_algorithm, blink.table_layout_utils, blink.table_layout_algorithm,
  blink.flex_layout_algorithm, blink.grid_layout_algorithm, blink.fieldset_layout_algorithm, blink.shadow_elements,
  blink.form_state, blink.svg_layout;

const
  { how many results are kept for each box, for different rooms }
  kMaxResults = 6;

type
  { widths of the content, for one height of the box }
  TMinMaxEntry = record
    BlockSize: TLayoutUnit;
    CellBorders: TBoxStrut;
    Result: TMinMaxSizesResult;
  end;

  { what was found out about a box so far }
  TBoxLayoutData = class(TGarbageCollected)
  public
    { the last one first }
    Results: TArray<TLayoutResult>;
    MinMaxSizes: TArray<TMinMaxEntry>;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TBoxLayoutData.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  { the results hold the fragments, which are needed for painting }
  for I := 0 to High(Results) do
    Visitor.Trace(Results[I]);
end;

{ made when it is needed first }
function DataOf(Box: TLayoutBox): TBoxLayoutData;
begin
  if Box.LayoutData = nil then
    Box.LayoutData := TBoxLayoutData.Create;
  Result := Box.LayoutData as TBoxLayoutData;
end;

{ --- TLayoutInputNode --- }

class function TLayoutInputNode.Create(ABox: TLayoutBox; AIsInline: Boolean): TLayoutInputNode;
begin
  Result.Box := ABox;
  Result.IsInline := AIsInline;
end;

function TLayoutInputNode.IsNull: Boolean;
begin
  Result := Box = nil;
end;

function TLayoutInputNode.Style: TComputedStyle;
begin
  Result := Box.Style;
end;

function TLayoutInputNode.IsFloating: Boolean;
begin
  Result := not IsInline and Box.IsFloating;
end;

function TLayoutInputNode.IsOutOfFlow: Boolean;
begin
  Result := not IsInline and Box.IsOutOfFlow;
end;

function TLayoutInputNode.IsReplaced: Boolean;
begin
  Result := not IsInline and Box.IsReplaced;
end;

function TLayoutInputNode.IsAnonymousBlockFlow: Boolean;
begin
  Result := not IsInline and Box.IsAnonymousBlockFlow;
end;

function TLayoutInputNode.CreatesNewFormattingContext: Boolean;
begin
  Result := not IsInline and Box.CreatesNewFormattingContext;
end;

{ some may be inlines all the same, if there is nothing in them }
function NextBox(LayoutObject: TLayoutObject): TLayoutInputNode;
begin
  while (LayoutObject <> nil) and LayoutObject.IsInline do
    LayoutObject := LayoutObject.NextSibling;
  Result := TLayoutInputNode.Create(TLayoutBox(LayoutObject));
end;

function TLayoutInputNode.NextSibling: TLayoutInputNode;
begin
  if IsInline then
    Result := TLayoutInputNode.Create(nil)
  else
    Result := NextBox(Box.NextSibling);
end;

function FirstChildNode(Box: TLayoutBox): TLayoutInputNode;
begin
  { text and inlines make one node together. Where only blocks are in the inlines there are no lines }
  if (Box.FirstChild <> nil) and Box.ChildrenInline and Box.IsLayoutBlockFlow and
    not IsInlineNodeBlockLevel(TLayoutBlockFlow(Box)) then
    Result := TLayoutInputNode.Create(Box, True)
  else
    Result := NextBox(Box.FirstChild);
end;

function IsInlineFormattingContextRoot(Box: TLayoutBox): Boolean;
begin
  Result := Box.IsLayoutBlockFlow and Box.ChildrenInline and FirstChildNode(Box).IsInline;
end;

{ --- TLayoutAlgorithm --- }

constructor TLayoutAlgorithm.Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry);
begin
  inherited Create;
  Builder := TBoxFragmentBuilder.Create(ABox, ASpace, AGeometry);
end;

procedure TLayoutAlgorithm.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Builder);
end;

function TLayoutAlgorithm.Space: TConstraintSpace;
begin
  Result := Builder.Space;
end;

function TLayoutAlgorithm.Style: TComputedStyle;
begin
  Result := Builder.Style;
end;

function TLayoutAlgorithm.Box: TLayoutBox;
begin
  Result := Builder.Box;
end;

function TLayoutAlgorithm.BorderPadding: TBoxStrut;
begin
  Result := Builder.BorderPadding;
end;

function TLayoutAlgorithm.ChildAvailableSize: TLogicalSize;
begin
  Result := Builder.ChildAvailableSize;
end;

{ the order matters: an image that is a flex item is still an image }
function AlgorithmFor(Box: TLayoutBox): TLayoutAlgorithmClass;
begin
  if Box.IsReplaced then
    Result := TReplacedLayoutAlgorithm
  else if Box.IsTable then
    Result := TTableLayoutAlgorithm
  else if Box.IsTableSection then
    Result := TTableSectionLayoutAlgorithm
  else if Box.IsTableRow then
    Result := TTableRowLayoutAlgorithm
  else if Box.IsFieldset then
    Result := TFieldsetLayoutAlgorithm
  else if Box.IsFlexibleBox then
    Result := TFlexLayoutAlgorithm
  else if Box.IsGrid then
    Result := TGridLayoutAlgorithm
  else
    Result := TBlockLayoutAlgorithm;
end;

{ --- layout --- }

function LayoutPage(View: TLayoutView): TLayoutResult;
var
  Space: TConstraintSpace;
  Size: TLogicalSize;
begin
  { the window is the room, and the page fills it }
  Space := TConstraintSpace.Create(View.Style.GetWritingMode, View.Style.GetWritingDirection, True);
  Size := ToLogicalSize(InitialContainingBlockSize(View), View.Style.GetWritingMode);
  Space.SetAvailableSize(Size);
  Space.SetPercentageSize(Size);
  Space.SetIsFixedInlineSize(True);
  Space.SetIsFixedBlockSize(True);
  Result := LayoutBlockNode(View, Space);
  { pictures need the sizes of all boxes, so they are done at the end }
  LayoutAllSVG(Result.Box);
end;

function LayoutBlockNode(Box: TLayoutBox; Space: TConstraintSpace): TLayoutResult;
var
  Data: TBoxLayoutData;
  I: SizeInt;
begin
  { the same question gets the same answer. Without this, nested flex boxes would take forever }
  Data := DataOf(Box);
  for I := 0 to High(Data.Results) do
    if Data.Results[I].Space.IsSame(Space) then
      Exit(Data.Results[I]);
  { the size comes first, then the algorithm for its kind }
  Result := AlgorithmFor(Box).Create(Box, Space, CalculateInitialFragmentGeometry(Space, Box)).Layout;
  { it is to be tried again, so there is nothing to keep }
  if Result.Status <> TLayoutStatus.kSuccess then
    Exit;
  { for the browser's tools and for painting. Those of cells do not count }
  if Box.Style.MayHaveMargin and not Space.IsTableCell then
    Result.Box.Margins := ComputePhysicalMargins(Box.Style,
      Space.MarginPaddingPercentageSize.ClampIndefiniteToZero.ToPhysical(Space.Mode.WritingMode));
  { the newest one is at the front, and the oldest one goes }
  Insert(Result, Data.Results, 0);
  if Length(Data.Results) > kMaxResults then
    SetLength(Data.Results, kMaxResults);
end;

function LaidOutSizeOf(Box: TLayoutBox): TPhysicalSize;
begin
  if DataOf(Box).Results = nil then
    Result := Default(TPhysicalSize)
  else
    Result := DataOf(Box).Results[0].Box.Size;
end;

function LaidOutContentSizeOf(Box: TLayoutBox): TPhysicalSize;
var
  Fragment: TPhysicalBoxFragment;
begin
  { without borders and paddings }
  Result := LaidOutSizeOf(Box);
  if DataOf(Box).Results = nil then
    Exit;
  Fragment := DataOf(Box).Results[0].Box;
  Result.Width := Result.Width - Fragment.Border.HorizontalSum - Fragment.Padding.HorizontalSum;
  Result.Height := Result.Height - Fragment.Border.VerticalSum - Fragment.Padding.VerticalSum;
end;

function LayoutAtomicInline(Box: TLayoutBox; ParentSpace: TConstraintSpace; ParentStyle: TComputedStyle;
  UseFirstLineStyle: Boolean; BaselineAlgorithm: TBaselineAlgorithmType): TLayoutResult;
var
  Space: TConstraintSpace;
begin
  { it is a formatting context of its own, seen from the line }
  Space := TConstraintSpace.Create(ParentSpace.Mode.WritingMode, Box.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(ParentStyle, Box, Space);
  Space.IsPaintedAtomically := True;
  Space.UseFirstLineStyle := UseFirstLineStyle;
  Space.IsHiddenForPaint := ParentSpace.IsHiddenForPaint;
  Space.BaselineAlgorithmType := BaselineAlgorithm;
  Space.SetAvailableSize(ParentSpace.AvailableSize);
  { an image in a cell may have another height to take percentages of }
  if Box.IsReplaced then
    Space.SetPercentageSize(ParentSpace.ReplacedChildPercentageSize)
  else
    Space.SetPercentageSize(ParentSpace.PercentageSize);
  Result := LayoutBlockNode(Box, Space);
end;

{ --- min-content and max-content --- }

function CanKeepMinMaxSizes(Box: TLayoutBox; const FloatInput: TMinMaxSizesFloatInput): Boolean;
var
  Style: TComputedStyle;
begin
  Style := Box.Style;
  { floats from outside change the result, so it would not be right for others }
  if not FloatInput.FloatLeftInlineSize.IsZero or not FloatInput.FloatRightInlineSize.IsZero then
    Exit(False);
  { percentages are of a width that is not part of the key }
  if Style.MayHavePadding and (Style.PaddingTop.HasPercent or Style.PaddingRight.HasPercent or
    Style.PaddingBottom.HasPercent or Style.PaddingLeft.HasPercent) then
    Exit(False);
  { in a grid the limits decide how many columns there are }
  if Box.IsGrid then
  begin
    if Style.LogicalMinWidth.HasPercentOrStretch or Style.LogicalMaxWidth.HasPercentOrStretch then
      Exit(False);
    if (Style.AspectRatioType <> TAspectRatioType.kAuto) and (Style.LogicalMinHeight.HasPercentOrStretch or
      Style.LogicalMaxHeight.HasPercentOrStretch) then
      Exit(False);
  end;
  Result := True;
end;

{ these get as narrow as their percentage allows if the container needs it }
function HasCompressibleWidth(Box: TLayoutBox): Boolean;
var
  InputType: UnicodeString;
begin
  if (Box.Element = nil) or Box.IsPseudoElement then
    Exit(False);
  { a field with a size that does not go by its content }
  if Box.Element.HTMLTag in [kSelectTag, kTextareaTag] then
    Exit(Box.Style.FieldSizing = TCSSValueID.kFixed);
  if Box.Element.HTMLTag <> kInputTag then
    Exit(False);
  InputType := ToAsciiLowerString(UnicodeString(Box.Element.GetAttribute(TQualifiedName(kTypeAttr))));
  if InputType = 'range' then
    Exit(True);
  { boxes to tick, buttons and such have their width from what is in them }
  Result := (InputType <> 'checkbox') and (InputType <> 'radio') and (InputType <> 'button') and
    (InputType <> 'submit') and (InputType <> 'reset') and (InputType <> 'image') and (InputType <> 'color') and
    (Box.Style.FieldSizing = TCSSValueID.kFixed);
end;

function ComputeMinMaxSizes(Box: TLayoutBox; ContainerMode: TWritingMode; SizeType: TSizeType; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Style: TComputedStyle;
  Geometry: TFragmentGeometry;
  BlockSize: TLayoutUnit;

  { does it matter how high the room is? }
  function DependsOnBlockConstraints: Boolean;
  begin
    Result := Style.LogicalHeight.HasPercentOrStretch or Style.LogicalMinHeight.HasPercentOrStretch or
      Style.LogicalMaxHeight.HasPercentOrStretch or (Style.LogicalHeight.HasAuto and Space.IsBlockAutoBehaviorStretch);
  end;

  { the slow part, with a look at what is kept }
  function OfContent: TMinMaxSizesResult;
  var
    Data: TBoxLayoutData;
    CanKeep: Boolean;
    I: SizeInt;
    Entry: TMinMaxEntry;
    Size: TLayoutUnit;
  begin
    Data := DataOf(Box);
    CanKeep := CanKeepMinMaxSizes(Box, FloatInput);
    { a kept one is good if the height does not matter, or is the same }
    if CanKeep then
      for I := 0 to High(Data.MinMaxSizes) do
      begin
        Entry := Data.MinMaxSizes[I];
        if Box.IsTableCell and not (Entry.CellBorders = Space.TableCellBorders) then
          Continue;
        if not Entry.Result.DependsOnBlockConstraints or
          ((Entry.BlockSize = BlockSize) and not UseParentPercentageBlockSizeForChildren(Box)) then
          Exit(Entry.Result);
      end;
    { the algorithm for this kind of box knows }
    Result := AlgorithmFor(Box).Create(Box, Space, Geometry).ComputeMinMaxSizes(FloatInput);
    { a percentage of nothing: it can be pressed together }
    if not Box.IsTable and Style.LogicalWidth.HasPercent and HasCompressibleWidth(Box) then
    begin
      Size := MinimumValueForLength(Style.LogicalWidth, LayoutUnit(0));
      if Style.BoxSizingIsBorderBox then
        Size := MaxUnit(Size, (Geometry.Border + Geometry.Padding).InlineSum)
      else
        Size := Size + (Geometry.Border + Geometry.Padding).InlineSum;
      Result.Sizes.MinSize := Size;
    end;
    { floats beside it would have made it a special case }
    if CanKeep then
    begin
      Entry.BlockSize := BlockSize;
      Entry.CellBorders := Space.TableCellBorders;
      Entry.Result := Result;
      Insert(Entry, Data.MinMaxSizes, 0);
      if Length(Data.MinMaxSizes) > kMaxResults then
        SetLength(Data.MinMaxSizes, kMaxResults);
    end;
  end;

var
  Limits: TMinMaxSizes;
begin
  Style := Box.Style;
  if not IsParallelWritingMode(ContainerMode, Style.GetWritingMode) then
    { its width there is its height here, which only layout tells }
    Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(LayoutBlockNode(Box, Space).Fragment.LogicalSize(
      TWritingDirectionMode.Create(ContainerMode, TTextDirection.kLtr)).InlineSize), Style.LogicalWidth.HasAuto or
      Style.LogicalWidth.HasPercentOrStretch or Style.LogicalMinWidth.HasPercentOrStretch or
      Style.LogicalMaxWidth.HasPercentOrStretch));

  Geometry := CalculateInitialFragmentGeometry(Space, Box, True);
  { images know their size }
  if Box.IsReplaced then
    Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(Geometry.BorderBoxSize.InlineSize), DependsOnBlockConstraints));
  BlockSize := Geometry.BorderBoxSize.BlockSize;
  { a height and a ratio give the width }
  if (Style.AspectRatioType <> TAspectRatioType.kAuto) and (SizeType = TSizeType.kContent) and
    (BlockSize <> kIndefiniteSize) then
    Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(InlineSizeFromAspectRatio(Geometry.Border + Geometry.Padding,
      Style.LogicalAspectRatio, Style.RatioIsOfBorderBox, BlockSize)), DependsOnBlockConstraints, True));

  { for all others the content counts }
  Result := OfContent;
  { the limits of the height count for the width too, by the ratio }
  if (Style.AspectRatioType <> TAspectRatioType.kAuto) and (BlockSize = kIndefiniteSize) then
  begin
    Limits := ComputeMinMaxInlineSizesFromAspectRatio(Space, Box, Geometry.Border + Geometry.Padding);
    Result.Sizes.MinSize := Limits.ClampSizeToMinAndMax(Result.Sizes.MinSize);
    Result.Sizes.MaxSize := Limits.ClampSizeToMinAndMax(Result.Sizes.MaxSize);
  end;
  { if the height does not matter, whoever asked may use this again for another one }
  Result.DependsOnBlockConstraints := (DependsOnBlockConstraints or UseParentPercentageBlockSizeForChildren(Box)) and
    (Result.DependsOnBlockConstraints or (Style.AspectRatioType <> TAspectRatioType.kAuto));
end;

function ComputeMinMaxSizes(Box: TLayoutBox; ContainerMode: TWritingMode; SizeType: TSizeType;
  Space: TConstraintSpace): TMinMaxSizesResult;
begin
  Result := ComputeMinMaxSizes(Box, ContainerMode, SizeType, Space, Default(TMinMaxSizesFloatInput));
end;

{ --- what a box is --- }

function InitialContainingBlockSize(Box: TLayoutBox): TPhysicalSize;
begin
  Result := TPhysicalSize.Create(LayoutUnit(Box.View.WindowWidth), LayoutUnit(Box.View.WindowHeight));
end;

function IsQuirkyAndFillsViewport(Box: TLayoutBox): Boolean;
begin
  Result := Box.View.Document.InQuirksMode and not Box.IsFloatingOrOutOfFlow and not Box.IsInline and
    (Box.IsDocumentElement or Box.IsBody);
end;

function IsQuirkyContainer(Box: TLayoutBox): Boolean;
begin
  Result := Box.View.Document.InQuirksMode and (Box.IsBody or Box.IsTableCell);
end;

function UseParentPercentageBlockSizeForChildren(Box: TLayoutBox): Boolean;
var
  IsQuirky: Boolean;
begin
  if not Box.IsLayoutBlock then
    Exit(False);
  { percentages in quirks mode look past boxes without a height }
  IsQuirky := Box.View.Document.InQuirksMode;
  { a box that is not from the page is looked through in any case }
  if Box.IsAnonymous then
  begin
    if not IsQuirky and (Box.Parent <> nil) and (Box.Parent.Element <> nil) and
      (Box.Parent.Element.HTMLTag = kFieldsetTag) then
      Exit(False);
    Exit(Box.Style.Display in [TDisplay.kBlock, TDisplay.kInlineBlock, TDisplay.kFlowRoot]);
  end;
  if not IsQuirky or not Box.Style.LogicalHeight.IsAuto or IsQuirkyAndFillsViewport(Box) then
    Exit(False);
  { a height of the thumb of a slider is of that of the slider }
  if (Box.Node <> nil) and Box.Node.IsInShadowTree and (Box.Node.ShadowHost.HTMLTag = kInputTag) and
    (GetInputType(Box.Node.ShadowHost) = TInputType.kRange) then
    Exit(True);
  Result := not Box.IsReplaced and not Box.IsTableCell and not Box.IsOutOfFlow and not Box.IsGrid and
    not Box.IsFlexibleBox;
end;

function IsFormControl(Element: TElement): Boolean;
begin
  Result := Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag];
end;

function IsRenderedLegend(LayoutObject: TLayoutObject): Boolean;
begin
  Result := LayoutObject.IsRenderedLegend;
end;

function IsTextControlPlaceholder(LayoutObject: TLayoutObject): Boolean;
begin
  Result := LayoutObject.IsBox and not LayoutObject.IsPseudoElement and IsPlaceholderPart(LayoutObject.Node);
end;

function OverflowsTo(Box: TLayoutBox; Side: TPhysicalDirection): Boolean;
var
  Mode: TWritingDirectionMode;
  Style: TComputedStyle;
  ToInlineStart, ToBlockStart: Boolean;
begin
  { things grow to the right and down, unless the box turns that round }
  Style := Box.Style;
  Mode := Style.GetWritingDirection;
  ToInlineStart := False;
  ToBlockStart := False;
  { a reversed flex box fills up from its end }
  if Box.IsFlexibleBox then
    if Style.IsColumnFlexbox then
    begin
      ToBlockStart := Style.IsReverseFlexbox;
      ToInlineStart := Style.IsWrapReverseFlexbox;
    end
    else
    begin
      ToInlineStart := Style.IsReverseFlexbox;
      ToBlockStart := Style.IsWrapReverseFlexbox;
    end;
  if (Side = Mode.InlineStart) or (Side = Mode.InlineEnd) then
    Result := ToInlineStart = (Side = Mode.InlineStart)
  else
    Result := ToBlockStart = (Side = Mode.BlockStart);
end;

{ --- sizes that do not come from the content --- }

{ contain: size makes a box as large as if it were empty, or as contain-intrinsic-size says }
function IntrinsicContentSizeByContainment(Box: TLayoutBox; Inline_: Boolean): TLayoutUnit;
begin
  if (Inline_ and Box.ShouldApplyInlineSizeContainment) or (not Inline_ and Box.ShouldApplyBlockSizeContainment) then
    Result := Box.Style.ContainIntrinsicSize(Inline_)
  else
    Result := kIndefiniteSize;
end;

function ReplacedNaturalSize(Box: TLayoutBox): TLogicalSize;
var
  Replaced: TLayoutReplaced;
  Natural: TPhysicalSize;
  Zoom: Single;
begin
  { sizes in the file are in pixels of the page, so zoom counts }
  Replaced := TLayoutReplaced(Box);
  Zoom := Box.Style.EffectiveZoom;
  Natural := TPhysicalSize.Create(kIndefiniteSize, kIndefiniteSize);
  if Replaced.HasNaturalWidth then
    Natural.Width := LayoutUnit(Replaced.NaturalWidth * Zoom);
  if Replaced.HasNaturalHeight then
    Natural.Height := LayoutUnit(Replaced.NaturalHeight * Zoom);
  Result := ToLogicalSize(Natural, Box.Style.GetWritingMode);
  { with contain it is not looked at }
  if Box.ShouldApplyInlineSizeContainment then
    Result.InlineSize := IntrinsicContentSizeByContainment(Box, True).ClampIndefiniteToZero;
  if Box.ShouldApplyBlockSizeContainment then
    Result.BlockSize := IntrinsicContentSizeByContainment(Box, False).ClampIndefiniteToZero;
end;

function ReplacedAspectRatio(Box: TLayoutBox): TLogicalSize;
var
  Natural: TPhysicalSize;
  Ratio: TSizeF;
begin
  { aspect-ratio is before that of the image }
  if Box.Style.AspectRatioType = TAspectRatioType.kRatio then
    Exit(Box.Style.LogicalAspectRatio);
  if not Box.ShouldApplyInlineSizeContainment and not Box.ShouldApplyBlockSizeContainment then
  begin
    Ratio.Width := TLayoutReplaced(Box).NaturalRatioWidth;
    Ratio.Height := TLayoutReplaced(Box).NaturalRatioHeight;
    Natural := LayoutRatioFromSizeF(Ratio);
    if not Natural.IsEmpty then
      Exit(ToLogicalSize(Natural, Box.Style.GetWritingMode));
  end;
  { with auto the ratio of the style is only for an image that has none }
  if Box.Style.AspectRatioType = TAspectRatioType.kAutoAndRatio then
    Result := Box.Style.LogicalAspectRatio
  else
    Result := Default(TLogicalSize);
end;

function TableBorder(Table: TLayoutBox): TBoxStrut;
begin
  Result := TableBordersOf(Table).TableBorder;
end;

function ComputeTableInlineSize(Table: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut):
  TLayoutUnit;
begin
  Result := InlineSizeOfTable(Table, Space, BorderPadding);
end;

initialization
  { nobody else knows this class }
  AddLayoutClasses([TBoxLayoutData]);
end.
