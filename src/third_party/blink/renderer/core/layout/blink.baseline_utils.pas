{ blink.baseline_utils - which baselines of the boxes in a flex container or a grid are put on one line. After Chromium
  150's third_party/blink/renderer/core/layout/baseline_utils.h and logical_box_fragment.h. Copyright 2017-2022 The
  Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.baseline_utils;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses blink.layout_unit, blink.writing_mode, blink.font_metrics, blink.layout_geometry, blink.layout_result;

type
  { boxes in one row may have baselines from different sides. Those of the major group are aligned to the start }
  TBaselineGroup = (kMajor, kMinor);

{ for the lines of which mode a child gives its baseline. IsParallel: it is for a row, not for a column }
function DetermineBaselineWritingMode(const Container: TWritingDirectionMode; ChildMode: TWritingMode;
  IsParallel: Boolean): TWritingMode;
{ IsFlipped: the container goes from its end to its start }
function DetermineBaselineGroup(const Container: TWritingDirectionMode; BaselineMode: TWritingMode; IsParallel,
  IsLastBaseline: Boolean; IsFlipped: Boolean = False): TBaselineGroup;

{ of a box without lines }
function SynthesizedBaseline(Baseline: TFontBaseline; IsFlippedLines: Boolean; const BlockSize: TLayoutUnit):
  TLayoutUnit;
function FirstBaselineOrSynthesize(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  Baseline: TFontBaseline): TLayoutUnit;
function LastBaselineOrSynthesize(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  Baseline: TFontBaseline): TLayoutUnit;

implementation

function DetermineBaselineWritingMode(const Container: TWritingDirectionMode; ChildMode: TWritingMode;
  IsParallel: Boolean): TWritingMode;
begin
  if IsParallelWritingMode(Container.WritingMode, ChildMode) = IsParallel then
    Result := ChildMode
  else if IsParallel then
    Result := Container.WritingMode
  else if ChildMode <> TWritingMode.kHorizontalTb then
    Result := TWritingMode.kHorizontalTb
  else if Container.IsLtr then
    Result := TWritingMode.kVerticalLr
  else
    Result := TWritingMode.kVerticalRl;
end;

function DetermineBaselineGroup(const Container: TWritingDirectionMode; BaselineMode: TWritingMode; IsParallel,
  IsLastBaseline: Boolean; IsFlipped: Boolean): TBaselineGroup;
var
  IsStart: Boolean;
begin
  if IsParallel then
    IsStart := BaselineMode = Container.WritingMode
  else
    IsStart := (BaselineMode in [TWritingMode.kVerticalRl, TWritingMode.kSidewaysRl]) <> Container.IsLtr;
  if (IsStart <> IsLastBaseline) <> IsFlipped then
    Result := TBaselineGroup.kMajor
  else
    Result := TBaselineGroup.kMinor;
end;

function SynthesizedBaseline(Baseline: TFontBaseline; IsFlippedLines: Boolean; const BlockSize: TLayoutUnit):
  TLayoutUnit;
begin
  if Baseline <> kAlphabeticBaseline then
    Result := BlockSize / 2
  else if IsFlippedLines then
    Result := LayoutUnit(0)
  else
    Result := BlockSize;
end;

function FirstBaselineOrSynthesize(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := Fragment.FirstBaselineFor(Mode).ValueOr(SynthesizedBaseline(Baseline, Mode.IsFlippedLines,
    Fragment.LogicalSize(Mode).BlockSize));
end;

function LastBaselineOrSynthesize(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  Baseline: TFontBaseline): TLayoutUnit;
begin
  Result := Fragment.LastBaselineFor(Mode).ValueOr(SynthesizedBaseline(Baseline, Mode.IsFlippedLines,
    Fragment.LogicalSize(Mode).BlockSize));
end;

end.
