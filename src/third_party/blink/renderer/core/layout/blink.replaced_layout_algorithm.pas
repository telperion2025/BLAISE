{ blink.replaced_layout_algorithm - layout of images and the like. After Chromium 150's
  third_party/blink/renderer/core/layout/replaced_layout_algorithm.*. Copyright 2019 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.replaced_layout_algorithm;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses blink.layout_geometry, blink.layout_result, blink.length_utils, blink.block_node;

type
  { nearly all is done by ComputeReplacedSize }
  TReplacedLayoutAlgorithm = class(TLayoutAlgorithm)
  private
    procedure LayoutMediaChildren;
  public
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

implementation

uses blink.layout_unit, blink.layout_object, blink.constraint_space, blink.layout_style;

function TReplacedLayoutAlgorithm.Layout: TLayoutResult;
begin
  { only films and sounds have boxes in them }
  if Box is TLayoutMedia then
    LayoutMediaChildren;
  Result := Builder.ToBoxFragment;
end;

{ the controls are as large as the film }
procedure TReplacedLayoutAlgorithm.LayoutMediaChildren;
var
  Child: TLayoutBox;
  ChildSpace: TConstraintSpace;
  Size: TLogicalSize;
begin
  { without borders and paddings }
  Size := TLogicalSize.Create((Builder.Size.InlineSize - BorderPadding.InlineSum).ClampNegativeToZero,
    (Builder.Size.BlockSize - BorderPadding.BlockSum).ClampNegativeToZero);
  Child := TLayoutBox(Box.FirstChild);
  while Child <> nil do
  begin
    ChildSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
    ChildSpace.SetAvailableSize(Size);
    { fixed, whatever the controls say }
    ChildSpace.IsFixedInlineSize := True;
    ChildSpace.IsFixedBlockSize := True;
    Builder.AddResult(LayoutBlockNode(Child, ChildSpace),
      TLogicalOffset.Create(BorderPadding.InlineStart, BorderPadding.BlockStart));
    Child := TLayoutBox(Child.NextSibling);
  end;
end;

function TReplacedLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
begin
  { the size does not depend on the room for the content }
  Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(Builder.Size.InlineSize));
end;

end.
