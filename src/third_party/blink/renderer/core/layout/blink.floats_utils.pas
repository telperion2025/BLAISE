{ blink.floats_utils - finds the place of a float. After Chromium 150's
  third_party/blink/renderer/core/layout/floats_utils.*, unpositioned_float.h and positioned_float.h. Copyright 2016 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - shape-outside is still to come. }
unit blink.floats_utils;
{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.layout_unit, blink.computed_style, blink.layout_geometry, blink.exclusion_space, blink.layout_object,
  blink.constraint_space, blink.layout_result;

type
  { a float that has no place yet }
  TUnpositionedFloat = record
    Box: TLayoutBox;
    { of the block that it is in, without borders and paddings }
    AvailableSize, PercentageSize: TLogicalSize;
    { it is not higher than that }
    OriginBfcOffset: TBfcOffset;
    { of the block that it is in }
    ParentSpace: TConstraintSpace;
    ParentStyle: TComputedStyle;
    { nil as long as it is not laid out }
    LayoutResult: TLayoutResult;
    { seen with the mode of the block that it is in }
    Margins: TBoxStrut;
  end;

  TPositionedFloat = record
    LayoutResult: TLayoutResult;
    { of its border box }
    BfcOffset: TBfcOffset;
  end;

{ lays it out if need be }
function ComputeMarginBoxInlineSize(var Unpositioned: TUnpositionedFloat): TLayoutUnit;
{ and adds it to ExclusionSpace }
function PositionFloat(var Unpositioned: TUnpositionedFloat; var ExclusionSpace: TExclusionSpace): TPositionedFloat;

implementation

uses blink.writing_mode, blink.text_direction, blink.layout_style, blink.length_utils, blink.block_node;

procedure LayoutFloat(var Unpositioned: TUnpositionedFloat);
var
  Space: TConstraintSpace;
begin
  { a line may have measured it already }
  if Unpositioned.LayoutResult <> nil then
    Exit;
  { it is a formatting context of its own }
  Space := TConstraintSpace.Create(Unpositioned.ParentSpace.Mode.WritingMode,
    Unpositioned.Box.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(Unpositioned.ParentStyle, Unpositioned.Box, Space);
  Space.IsPaintedAtomically := True;
  Space.SetAvailableSize(Unpositioned.AvailableSize);
  Space.SetPercentageSize(Unpositioned.PercentageSize);
  Unpositioned.LayoutResult := LayoutBlockNode(Unpositioned.Box, Space);
  Unpositioned.Margins := ComputeMarginsFor(Space, Unpositioned.Box.Style, Unpositioned.ParentSpace.Mode);
end;

function ComputeMarginBoxInlineSize(var Unpositioned: TUnpositionedFloat): TLayoutUnit;
begin
  LayoutFloat(Unpositioned);
  Result := (Unpositioned.LayoutResult.Fragment.LogicalSize(Unpositioned.ParentSpace.Mode).InlineSize +
    Unpositioned.Margins.InlineSum).ClampNegativeToZero;
end;

function PositionFloat(var Unpositioned: TUnpositionedFloat; var ExclusionSpace: TExclusionSpace): TPositionedFloat;
var
  Direction: TTextDirection;
  FloatType: TFloatType;
  Size: TLogicalSize;
  Margins: TBoxStrut;
  Origin, MarginOffset: TBfcOffset;
  LetterClear: TClearType;
  Rect: TBfcRect;
begin
  LayoutFloat(Unpositioned);
  Direction := Unpositioned.ParentSpace.Mode.Direction;
  FloatType := Unpositioned.Box.Style.FloatType(Direction);
  Size := Unpositioned.LayoutResult.Fragment.LogicalSize(Unpositioned.ParentSpace.Mode);
  Margins := Unpositioned.Margins;

  { not above the floats before it, nor beside those that it clears }
  Origin := Unpositioned.OriginBfcOffset;
  Origin.BlockOffset := MaxUnit(Origin.BlockOffset, ExclusionSpace.LastFloatBlockStart);
  if FloatType = TFloatType.kLeft then
    LetterClear := TClearType.kLeft
  else
    LetterClear := TClearType.kRight;
  AdjustToClearance(MaxUnit(ExclusionSpace.ClearanceOffset(Unpositioned.Box.Style.ClearType(Direction)),
    ExclusionSpace.InitialLetterClearanceOffset(LetterClear)), Origin);
  { the first place from there on that is wide enough }
  Rect := ExclusionSpace.FindLayoutOpportunity(Origin, Unpositioned.AvailableSize.InlineSize,
    Size.InlineSize + Margins.InlineSum).Rect;

  { a right float goes to the end of that place }
  MarginOffset := Rect.StartOffset;
  if FloatType = TFloatType.kRight then
    MarginOffset.LineOffset := MarginOffset.LineOffset + (Rect.InlineSize - (Size.InlineSize + Margins.InlineSum));
  { what is taken is the box with its margins. Negative ones can make that empty }
  ExclusionSpace.Add(TExclusionArea.Create(TBfcRect.Create(MarginOffset, TBfcOffset.Create(
    MarginOffset.LineOffset + (Size.InlineSize + Margins.InlineSum).ClampNegativeToZero,
    MarginOffset.BlockOffset + (Size.BlockSize + Margins.BlockSum).ClampNegativeToZero)), FloatType));

  { the place of the border box, without the margins }
  Result.LayoutResult := Unpositioned.LayoutResult;
  Result.BfcOffset := TBfcOffset.Create(MarginOffset.LineOffset + Margins.LineLeft(Direction),
    MarginOffset.BlockOffset + Margins.BlockStart);
end;

end.
