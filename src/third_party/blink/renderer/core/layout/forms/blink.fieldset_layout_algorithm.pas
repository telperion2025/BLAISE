{ blink.fieldset_layout_algorithm - layout of a fieldset: a border with a legend on it, and below that all else in
  a box of its own. After Chromium 150's
  third_party/blink/renderer/core/layout/forms/fieldset_layout_algorithm.*. Copyright 2019 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.fieldset_layout_algorithm;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.layout_unit, blink.layout_geometry, blink.layout_object, blink.constraint_space, blink.layout_result,
  blink.length_utils, blink.block_node;

type
  TFieldsetLayoutAlgorithm = class(TLayoutAlgorithm)
  private
    { the box itself, which knows its legend and its content }
    FFieldset: TLayoutFieldset;
    { how far down the content goes so far }
    FIntrinsicBlockSize: TLayoutUnit;
    FBorders, FPadding: TBoxStrut;
    { on the upper border }
    procedure LayoutLegend(Legend: TLayoutBox);
    { below the legend. It has the padding and does all that the style says of children }
    procedure LayoutContent(PaddingBoxSize: TLogicalSize);
    { the room for the content box }
    function ContentSpace(const PaddingBoxSize: TLogicalSize): TConstraintSpace;
  public
    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

implementation

uses
  blink.length, blink.css_value_keywords, blink.text_direction, blink.writing_mode, blink.computed_style,
  blink.layout_style;

type
  Kw = TCSSValueID;
  TLegendAlignment = (kStart, kCenter, kEnd);

{ auto margins come before text-align }
function LegendAlignmentOf(LegendStyle, FieldsetStyle: TComputedStyle): TLegendAlignment;
var StartIsAuto, EndIsAuto: Boolean;
begin
  StartIsAuto := LegendStyle.MarginsFor(FieldsetStyle.GetWritingDirection, TLogicalDirection.kInlineStart).IsAuto;
  EndIsAuto := LegendStyle.MarginsFor(FieldsetStyle.GetWritingDirection, TLogicalDirection.kInlineEnd).IsAuto;
  Result := TLegendAlignment.kStart;
  if StartIsAuto then
    if EndIsAuto then Result := TLegendAlignment.kCenter else Result := TLegendAlignment.kEnd
  else if not EndIsAuto then
    case LegendStyle.TextAlign of
      Kw.kLeft: if FieldsetStyle.GetDirection = TTextDirection.kRtl then Result := TLegendAlignment.kEnd;
      Kw.kRight: if FieldsetStyle.GetDirection = TTextDirection.kLtr then Result := TLegendAlignment.kEnd;
      Kw.kCenter: Result := TLegendAlignment.kCenter;
    end;
end;

constructor TFieldsetLayoutAlgorithm.Create(ABox: TLayoutBox; ASpace: TConstraintSpace;
  const AGeometry: TFragmentGeometry);
begin
  inherited;
  FFieldset := TLayoutFieldset(ABox);
  FBorders := AGeometry.Border;
  FPadding := AGeometry.Padding;
end;

function TFieldsetLayoutAlgorithm.Layout: TLayoutResult;
var
  PaddingBoxSize: TLogicalSize;
  OfLegend, Least: TLayoutUnit;
begin
  { begins below the upper border, or below the legend if that is lower }
  FIntrinsicBlockSize := FBorders.BlockStart;
  PaddingBoxSize := ShrinkLogicalSize(Builder.Size, FBorders);
  Least := LayoutUnit(0);
  if FFieldset.Legend <> nil then
  begin
    LayoutLegend(FFieldset.Legend);
    { below the border }
    OfLegend := FIntrinsicBlockSize - FBorders.BlockStart;
    { the legend takes some of a given height }
    if PaddingBoxSize.BlockSize <> kIndefiniteSize then
      PaddingBoxSize.BlockSize := MaxUnit(PaddingBoxSize.BlockSize - OfLegend, FPadding.BlockSum);
    { it is never lower than its legend }
    if not Box.ShouldApplyBlockSizeContainment then Least := BorderPadding.BlockSum + OfLegend;
  end;
  { the content comes last, as it is below the legend }
  LayoutContent(PaddingBoxSize);

  FIntrinsicBlockSize := ClampIntrinsicBlockSize(Space, Box, BorderPadding, FIntrinsicBlockSize + FBorders.BlockEnd,
    kIndefiniteSize);
  { the given height, but not less than the legend needs }
  Builder.Size.BlockSize := MaxUnit(Least, ComputeBlockSizeForFragment(Space, Box, BorderPadding,
    FIntrinsicBlockSize, Builder.Size.InlineSize));
  Builder.IntrinsicBlockSize := FIntrinsicBlockSize;
  { the border has a gap at the legend, which painting has to know }
  Builder.IsFieldsetContainer := True;
  { a percentage of the height goes to the content, which is a box in between }
  if Style.LogicalHeight.HasPercentOrStretch or Style.LogicalMinHeight.HasPercentOrStretch or
    Style.LogicalMaxHeight.HasPercentOrStretch then Builder.HasDescendantThatDependsOnPercentageBlockSize := True;
  Result := Builder.Finish;
end;

{ in the middle of the border if that is higher }
procedure TFieldsetLayoutAlgorithm.LayoutLegend(Legend: TLayoutBox);
var
  LegendSpace: TConstraintSpace;
  LegendResult: TLayoutResult;
  PercentageSize, Size: TLogicalSize;
  Margins: TBoxStrut;
  Offset: TLogicalOffset;
  Free: TLayoutUnit;
begin
  { laid out like a block in the fieldset }
  PercentageSize := CalculateChildPercentageSize(Space, Box, ChildAvailableSize);
  Margins := ComputeMarginsFor(Legend.Style, PercentageSize.InlineSize, Space.Mode);
  LegendSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Legend.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(Style, Legend, LegendSpace);
  LegendSpace.SetAvailableSize(ChildAvailableSize);
  LegendSpace.SetPercentageSize(PercentageSize);
  LegendResult := LayoutBlockNode(Legend, LegendSpace);
  Size := LegendResult.Fragment.LogicalSize(Space.Mode);

  { half of the border is above and half below }
  Offset.BlockOffset := (FBorders.BlockStart - Size.BlockSize).ClampNegativeToZero / 2;
  FIntrinsicBlockSize := MaxUnit(FBorders.BlockStart, Offset.BlockOffset + Size.BlockSize + Margins.BlockEnd);
  Offset.InlineOffset := BorderPadding.InlineStart + Margins.InlineStart;
  { to the side that align or text-align say }
  Free := ChildAvailableSize.InlineSize - Size.InlineSize;
  if Free > 0 then
    case LegendAlignmentOf(Legend.Style, Style) of
      TLegendAlignment.kCenter: Offset.InlineOffset := Offset.InlineOffset + Free / 2;
      TLegendAlignment.kEnd: Offset.InlineOffset := Offset.InlineOffset + Free - Margins.InlineEnd;
    end;
  Builder.AddResult(LegendResult, Offset);
end;

{ as wide as the fieldset, and as high if that is known }
function TFieldsetLayoutAlgorithm.ContentSpace(const PaddingBoxSize: TLogicalSize): TConstraintSpace;
begin
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, FFieldset.Content.Style.GetWritingDirection, True);
  Result.SetAvailableSize(PaddingBoxSize);
  Result.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
  Result.SetPercentageSize(Space.PercentageSize);
  Result.SetIsFixedBlockSize(PaddingBoxSize.BlockSize <> kIndefiniteSize);
  Result.BaselineAlgorithmType := Space.BaselineAlgorithmType;
end;

procedure TFieldsetLayoutAlgorithm.LayoutContent(PaddingBoxSize: TLogicalSize);
var
  ContentResult: TLayoutResult;
  Most: TLayoutUnit;
begin
  ContentResult := LayoutBlockNode(FFieldset.Content, ContentSpace(PaddingBoxSize));
  if PaddingBoxSize.BlockSize = kIndefiniteSize then
  begin
    { it has to know if there is a max-height, since it is the one that scrolls }
    Most := ResolveInitialMaxBlockLength(Space, Style, BorderPadding, Style.LogicalMaxHeight, kIndefiniteSize);
    if Most <> TLayoutUnit.Max then
    begin
      if Most > FPadding.BlockSum then
        Most := MaxUnit(Most - (FIntrinsicBlockSize + FBorders.BlockEnd), FPadding.BlockSum);
      { it would get higher than allowed, so it is laid out again with that height }
      if ContentResult.Fragment.LogicalSize(Space.Mode).BlockSize >= Most then
      begin
        PaddingBoxSize.BlockSize := Most;
        ContentResult := LayoutBlockNode(FFieldset.Content, ContentSpace(PaddingBoxSize));
      end;
    end;
  end;
  Builder.AddResult(ContentResult, TLogicalOffset.Create(FBorders.InlineStart, FIntrinsicBlockSize));
  { the baseline of a fieldset is that of its content }
  if ContentResult.Box.FirstBaseline.HasValue then
    Builder.FirstBaseline := FIntrinsicBlockSize + ContentResult.Box.FirstBaseline.Value;
  if ContentResult.Box.LastBaseline.HasValue then
    Builder.LastBaseline := FIntrinsicBlockSize + ContentResult.Box.LastBaseline.Value;
  if ContentResult.Box.UseLastBaselineForInlineBaseline then Builder.UseLastBaselineForInlineBaseline := True;
  { the content ends here }
  FIntrinsicBlockSize := FIntrinsicBlockSize + ContentResult.Fragment.LogicalSize(Space.Mode).BlockSize;
end;

{ the wider of legend and content }
function TFieldsetLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;

  function ContributionOf(Child: TLayoutBox): TMinMaxSizesResult;
  var ChildSpace: TConstraintSpace;
  begin
    ChildSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
    SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child, ChildSpace);
    ChildSpace.SetAvailableSize(TLogicalSize.Create(kIndefiniteSize, kIndefiniteSize));
    ChildSpace.SetPercentageSize(TLogicalSize.Create(kIndefiniteSize, kIndefiniteSize));
    Result := ComputeMinAndMaxContentContribution(Style, Child, ChildSpace, Default(TMinMaxSizesFloatInput));
    Result.Sizes := Result.Sizes + ComputeMarginsFor(ChildSpace, Child.Style, Space.Mode).InlineSum;
  end;

var OfContent: TMinMaxSizesResult;
begin
  { as if it were empty }
  if Box.ShouldApplyInlineSizeContainment then
  begin
    CalculateMinMaxSizesIgnoringChildren(Box, BorderPadding, Result);
    Exit;
  end;
  Result := Default(TMinMaxSizesResult);
  if FFieldset.Legend <> nil then Result := ContributionOf(FFieldset.Legend);
  { the legend is within the padding, and the content has the padding in it }
  Result.Sizes := Result.Sizes + FPadding.InlineSum;
  OfContent := ContributionOf(FFieldset.Content);
  Result.Sizes.MinSize := MaxUnit(Result.Sizes.MinSize, OfContent.Sizes.MinSize);
  Result.Sizes.MaxSize := MaxUnit(Result.Sizes.MaxSize, OfContent.Sizes.MaxSize);
  Result.DependsOnBlockConstraints := Result.DependsOnBlockConstraints or OfContent.DependsOnBlockConstraints;
  Result.Sizes := Result.Sizes + FBorders.InlineSum;
end;

end.
