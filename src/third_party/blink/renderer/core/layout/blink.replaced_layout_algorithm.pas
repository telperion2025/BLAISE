{ blink.replaced_layout_algorithm - layout of images and the like. After Chromium 150's
  third_party/blink/renderer/core/layout/replaced_layout_algorithm.*. Copyright 2019 The Chromium Authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.replaced_layout_algorithm;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

uses blink.layout_geometry, blink.layout_result, blink.length_utils, blink.block_node;

type
  { all is done by ComputeReplacedSize }
  TReplacedLayoutAlgorithm = class(TLayoutAlgorithm)
  public
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

implementation

uses blink.layout_unit;

function TReplacedLayoutAlgorithm.Layout: TLayoutResult;
begin
  Result := Builder.ToBoxFragment;
end;

function TReplacedLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
begin
  Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(Builder.Size.InlineSize));
end;

end.
