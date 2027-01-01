{ blink.length_utils - how wide and how high a box is, from what its style says and the room it has. After Chromium
  150's third_party/blink/renderer/core/layout/length_utils.*, relative_utils.* and space_utils.*. Copyright 2016 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Scroll bars take no room, as if they lay over the content.
  - Nothing for frame sets, SVG in a frame of its own, paper edges, and columns.
  - A width or height that an auto length has instead is a kind of length here, as none of them has a number. }
unit blink.length_utils;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.layout_unit, blink.length, blink.text_direction, blink.writing_mode, blink.css_value_keywords,
  blink.computed_style, blink.layout_style, blink.layout_geometry, blink.layout_object, blink.constraint_space;

type
  { with aspect-ratio, or only that of what is in it }
  TSizeType = (kContent, kIntrinsic);
  { asked only if a size depends on the content, as that takes a layout }
  TMinMaxSizesFunc = function(SizeType: TSizeType): TMinMaxSizesResult is nested;
  TBlockSizeFunc = function(SizeType: TSizeType): TLayoutUnit is nested;

  { what floats before a box take of its lines }
  TMinMaxSizesFloatInput = record
    FloatLeftInlineSize, FloatRightInlineSize: TLayoutUnit;
  end;

  { which property the length is from. What it means if it cannot be known depends on that }
  TLengthUse = (kMin, kMain, kMax);
  { fit-content while the container is being measured, and has no width yet }
  TFitContentMode = (kNormal, kMinContribution, kMaxContribution);
  { images are measured several times: with only one of width and height, to find the other }
  TReplacedSizeMode = (kNormal, kIgnoreInlineLengths, kIgnoreBlockLengths);

  { in place of auto }
  TAutoLength = record
    Length: TLength;
    { leaves it as it is }
    class function kAuto: TAutoLength; static; inline;
    class function kMinContent: TAutoLength; static; inline;
    class function kMaxContent: TAutoLength; static; inline;
    class function kMinIntrinsic: TAutoLength; static; inline;
    class function kFitContent: TAutoLength; static; inline;
    class function kStretch: TAutoLength; static; inline;
    class function Create(const Size: TLayoutUnit): TAutoLength; static; inline;
    { so that a kind of length can stand for one }
    class operator Implicit(AType: TLengthType): TAutoLength; inline;
    function IsAuto: Boolean; inline;
    function IsStretch: Boolean; inline;
  end;

{ --- one length. All sizes are of the border box. kIndefiniteSize if it says nothing or cannot be known }
function ResolveMinInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  FitContentMode: TFitContentMode = TFitContentMode.kNormal): TLayoutUnit; overload;
function ResolveMinInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength): TLayoutUnit; overload;
{ Max if it says nothing }
function ResolveMaxInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const Available: TLayoutUnit;
  FitContentMode: TFitContentMode = TFitContentMode.kNormal): TLayoutUnit; overload;
function ResolveMaxInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength): TLayoutUnit; overload;
function ResolveMainInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  KeywordBehavior: TCalcSizeKeywordBehavior = TCalcSizeKeywordBehavior.kAsSpecified): TLayoutUnit; overload;
function ResolveMainInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength): TLayoutUnit; overload;
{ PercentageSize: nil for that of Space }
function ResolveMinBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  PercentageSize: PLayoutUnit = nil): TLayoutUnit;
function ResolveMaxBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const Available: TLayoutUnit;
  PercentageSize: PLayoutUnit = nil): TLayoutUnit;
function ResolveMainBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit):
  TLayoutUnit;
{ without knowing the content }
function ResolveInitialMinBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  const Length: TLength; const Available: TLayoutUnit): TLayoutUnit;
function ResolveInitialMaxBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  const Length: TLength; const Available: TLayoutUnit): TLayoutUnit;

{ --- aspect-ratio }
function InlineSizeFromAspectRatio(const BorderPadding: TBoxStrut; const Ratio: TLogicalSize; IsOfBorderBox: Boolean;
  const BlockSize: TLayoutUnit): TLayoutUnit;
function BlockSizeFromAspectRatio(const BorderPadding: TBoxStrut; const Ratio: TLogicalSize; IsOfBorderBox: Boolean;
  const InlineSize: TLayoutUnit): TLayoutUnit;
{ what the limits of one side say of the other }
function ComputeTransferredMinMaxInlineSizes(const Ratio: TLogicalSize; const BlockSizes: TMinMaxSizes;
  const BorderPadding: TBoxStrut; IsOfBorderBox: Boolean): TMinMaxSizes;
function ComputeTransferredMinMaxBlockSizes(const Ratio: TLogicalSize; const InlineSizes: TMinMaxSizes;
  const BorderPadding: TBoxStrut; IsOfBorderBox: Boolean): TMinMaxSizes;
function ComputeMinMaxInlineSizesFromAspectRatio(Space: TConstraintSpace; Box: TLayoutBox;
  const BorderPadding: TBoxStrut): TMinMaxSizes;

{ --- min- and max-width, min- and max-height }
function ComputeInitialMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const Available: TLayoutUnit): TMinMaxSizes; overload;
function ComputeInitialMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut):
  TMinMaxSizes; overload;
function ComputeMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; BlockSize: TBlockSizeFunc; const Available: TLayoutUnit): TMinMaxSizes;
function ComputeMinMaxInlineSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; Sizes: TMinMaxSizesFunc; IgnoreTransferred: Boolean;
  FitContentMode: TFitContentMode; const Available: TLayoutUnit): TMinMaxSizes; overload;
function ComputeMinMaxInlineSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; Sizes: TMinMaxSizesFunc): TMinMaxSizes; overload;

{ --- how much a child asks for in a container that fits its content. Margins are not in it }
function ComputeMinAndMaxContentContribution(ParentStyle: TComputedStyle; Child: TLayoutBox; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
{ with the child's own writing mode }
function ComputeMinAndMaxContentContributionForSelf(Child: TLayoutBox; Space: TConstraintSpace): TMinMaxSizesResult;
  overload;
function ComputeMinAndMaxContentContributionForSelf(Child: TLayoutBox; Space: TConstraintSpace;
  Sizes: TMinMaxSizesFunc): TMinMaxSizesResult; overload;

{ --- the size of a box }
function ComputeInlineSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut):
  TLayoutUnit; overload;
function ComputeInlineSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc): TLayoutUnit; overload;
function ComputeUsedInlineSizeForTableFragment(Space: TConstraintSpace; Box: TLayoutBox;
  const BorderPadding: TBoxStrut; const GridSizes: TMinMaxSizes): TLayoutUnit;
{ IntrinsicSize: that of the content, or kIndefiniteSize if it is not known yet }
function ComputeBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize: TLayoutUnit): TLayoutUnit; overload;
function ComputeBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize, Available: TLayoutUnit): TLayoutUnit; overload;
function ComputeInitialBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize: TLayoutUnit): TLayoutUnit;
{ of an image or the like }
function ComputeReplacedSize(Box: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut;
  Mode: TReplacedSizeMode = TReplacedSizeMode.kNormal): TLogicalSize;

{ --- margins, borders and paddings }
function ComputePhysicalMargins(Style: TComputedStyle; const PercentageSize: TPhysicalSize): TPhysicalBoxStrut;
{ the sides are those of a container with that mode }
function ComputeMarginsFor(Space: TConstraintSpace; Style: TComputedStyle; const Container: TWritingDirectionMode):
  TBoxStrut; overload;
function ComputeMarginsFor(Style: TComputedStyle; const PercentageInlineSize: TLayoutUnit;
  const Container: TWritingDirectionMode): TBoxStrut; overload;
function ComputeMarginsForSelf(Space: TConstraintSpace; Style: TComputedStyle): TBoxStrut;
function ComputeBorders(Space: TConstraintSpace; Box: TLayoutBox): TBoxStrut;
function ComputeBordersForInline(Style: TComputedStyle): TBoxStrut;
function ComputePadding(Space: TConstraintSpace; Style: TComputedStyle): TBoxStrut;
{ shares what is left among margins that are auto }
procedure ResolveInlineAutoMargins(Style, ContainerStyle: TComputedStyle; const AvailableInlineSize,
  InlineSize: TLayoutUnit; var Margins: TBoxStrut);
procedure ResolveAutoMargins(StartIsAuto, EndIsAuto: Boolean; AdditionalSpace: TLayoutUnit;
  var StartResult, EndResult: TLayoutUnit);
{ how far from the left a line begins, if that much of it is empty }
function LineOffsetForTextAlign(TextAlign: TCSSValueID; Direction: TTextDirection; const SpaceLeft: TLayoutUnit):
  TLayoutUnit;

{ --- before children are laid out }
function CalculateInitialFragmentGeometry(Space: TConstraintSpace; Box: TLayoutBox; Sizes: TMinMaxSizesFunc;
  IsIntrinsic: Boolean = False): TFragmentGeometry; overload;
function CalculateInitialFragmentGeometry(Space: TConstraintSpace; Box: TLayoutBox; IsIntrinsic: Boolean = False):
  TFragmentGeometry; overload;
{ a size without borders and paddings, and never below 0 }
function ShrinkLogicalSize(const Size: TLogicalSize; const Insets: TBoxStrut): TLogicalSize;
{ the room for children, in the box itself }
function CalculateChildAvailableSize(Space: TConstraintSpace; Box: TLayoutBox; const BorderBoxSize: TLogicalSize;
  const BorderPadding: TBoxStrut): TLogicalSize;
{ what percentages in children are of }
function CalculateChildPercentageSize(Space: TConstraintSpace; Box: TLayoutBox; const ChildAvailableSize: TLogicalSize):
  TLogicalSize;
function CalculateReplacedChildPercentageSize(Space: TConstraintSpace; Box: TLayoutBox;
  const ChildAvailableSize: TLogicalSize; const BorderPadding: TBoxStrut): TLogicalSize;
{ --- and after. BodyMarginSum: kIndefiniteSize unless it is a body in quirks mode }
function ClampIntrinsicBlockSize(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  CurrentSize: TLayoutUnit; const BodyMarginSum: TLayoutUnit): TLayoutUnit;
{ False if the children count }
function CalculateMinMaxSizesIgnoringChildren(Box: TLayoutBox; const BorderPadding: TBoxStrut;
  out Sizes: TMinMaxSizesResult): Boolean;
function CalculateIntrinsicBlockSizeIgnoringChildren(Box: TLayoutBox; const BorderPadding: TBoxStrut;
  ChildrenAreLaidOut: Boolean = False): TLayoutUnit;

{ --- position: relative }
function ComputeRelativeOffset(Style: TComputedStyle; const Container: TWritingDirectionMode;
  const AvailableSize: TLogicalSize): TLogicalOffset;
{ from the left and the upper side of the line }
function ComputeRelativeOffsetForInline(Space: TConstraintSpace; Style: TComputedStyle): TLogicalOffset;
function ComputeRelativeOffsetForOofInInline(Space: TConstraintSpace; Style: TComputedStyle): TLogicalOffset;

{ --- children with lines that run across those of their container }
procedure SetOrthogonalFallbackInlineSize(ParentStyle: TComputedStyle; Child: TLayoutBox; ChildSpace: TConstraintSpace);
procedure SetOrthogonalFallbackInlineSizeIfNeeded(ParentStyle: TComputedStyle; Child: TLayoutBox;
  ChildSpace: TConstraintSpace);
{ do they take all the room if they say nothing? Tables, images and controls don't }
function ShouldBlockContainerChildStretchAutoInlineSize(Child: TLayoutBox): Boolean;
function AdjustToClearance(const ClearanceOffset: TLayoutUnit; var Offset: TBfcOffset): Boolean;

implementation

uses blink.length_functions, blink.dom, blink.block_node, blink.control_sizes;

class function TAutoLength.kAuto: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kAuto);
end;

class function TAutoLength.kMinContent: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kMinContent);
end;

class function TAutoLength.kMaxContent: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kMaxContent);
end;

class function TAutoLength.kMinIntrinsic: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kMinIntrinsic);
end;

class function TAutoLength.kFitContent: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kFitContent);
end;

class function TAutoLength.kStretch: TAutoLength;
begin
  Result.Length := TLength.Create(TLengthType.kStretch);
end;

class function TAutoLength.Create(const Size: TLayoutUnit): TAutoLength;
begin
  Result.Length := TLength.FromPixels(Size.ToFloat);
end;

class operator TAutoLength.Implicit(AType: TLengthType): TAutoLength;
begin
  Result.Length := TLength.Create(AType);
end;

function TAutoLength.IsAuto: Boolean;
begin
  Result := Length.IsAuto;
end;

function TAutoLength.IsStretch: Boolean;
begin
  Result := Length.IsStretch;
end;

function UnknownBlockSize(SizeType: TSizeType): TLayoutUnit;
begin
  Result := kIndefiniteSize;
end;

{ what auto is depends on the container }
function LengthOrAuto(const Length: TLength; const AutoLength: TAutoLength): TLength;
begin
  if Length.IsAuto then
    Result := AutoLength.Length
  else
    Result := Length;
end;

function ResolveInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const OriginalLength: TLength; const AutoLength: TAutoLength; Use: TLengthUse;
  FitContentMode: TFitContentMode; const OverrideAvailable: TLayoutUnit; KeywordBehavior: TCalcSizeKeywordBehavior):
  TLayoutUnit;
var
  Length: TLength;
  IsIndefinite: Boolean;

  { for calc-size: a part of it, without borders }
  function Evaluate(const Part: TLength): TLayoutUnit;
  begin
    Result := ResolveInlineLength(Space, Style, BorderPadding, Sizes, Part, AutoLength, Use, FitContentMode,
      OverrideAvailable, KeywordBehavior);
    if Result = kIndefiniteSize then
      IsIndefinite := True
    else if not Style.BoxSizingIsBorderBox then
      Result := Result - BorderPadding.InlineSum;
  end;

  { the caller may know better than the space }
  function Available: TLayoutUnit;
  begin
    if OverrideAvailable = kIndefiniteSize then
      Result := Space.AvailableSize.InlineSize
    else
      Result := OverrideAvailable;
  end;

  { as wide as the room, less the margins, but not less than borders and paddings }
  function Stretched: TLayoutUnit;
  var
    Margins: TBoxStrut;
  begin
    Result := Available;
    if Result = kIndefiniteSize then
      Exit;
    Margins := ComputeMarginsForSelf(Space, Style);
    if not Space.IgnoreMarginsForStretch.InlineStart then
      Result := Result - Margins.InlineStart;
    if not Space.IgnoreMarginsForStretch.InlineEnd then
      Result := Result - Margins.InlineEnd;
    Result := MaxUnit(BorderPadding.InlineSum, Result);
  end;

  { a number, a percentage or a calculation }
  function OfNumber: TLayoutUnit;
  var
    PercentageSize: TLayoutUnit;
    Input: TEvaluationInput;
  begin
    PercentageSize := Space.PercentageSize.InlineSize;
    { a percentage of something that is not known. min-width takes 0, and the others say nothing }
    if (PercentageSize = kIndefiniteSize) and Length.HasPercent then
    begin
      if Use <> TLengthUse.kMin then
        Exit(kIndefiniteSize);
      PercentageSize := LayoutUnit(0);
    end;
    { a calculation can have fit-content and such in it }
    if Length.IsCalculated then
    begin
      IsIndefinite := False;
      Input := NoEvaluationInput;
      Input.IntrinsicEvaluator := Evaluate;
      Input.CalcSizeKeywordBehavior := KeywordBehavior;
      Result := MinimumValueForLength(Length, PercentageSize, Input);
      if IsIndefinite then
        Exit(kIndefiniteSize);
    end
    else
      Result := MinimumValueForLength(Length, PercentageSize);
    { width is that of the content, unless box-sizing says that borders are in it }
    if Style.BoxSizingIsBorderBox then
      Result := MaxUnit(BorderPadding.InlineSum, Result)
    else
      Result := Result + BorderPadding.InlineSum;
  end;

  { as wide as the content, but not wider than the room and not narrower than the longest word }
  function FitContent: TLayoutUnit;
  var
    Margins: TBoxStrut;
  begin
    if Available <> kIndefiniteSize then
    begin
      Margins := ComputeMarginsForSelf(Space, Style);
      Exit(Sizes(TSizeType.kContent).Sizes.ShrinkToFit((Available - Margins.InlineSum).ClampNegativeToZero));
    end;
    { there is no room to go by yet }
    if (FitContentMode = TFitContentMode.kMinContribution) or
      ((FitContentMode = TFitContentMode.kNormal) and (Use = TLengthUse.kMin)) then
      Result := Sizes(TSizeType.kContent).Sizes.MinSize
    else if (FitContentMode = TFitContentMode.kMaxContribution) or (Use = TLengthUse.kMax) then
      Result := Sizes(TSizeType.kContent).Sizes.MaxSize
    else
      Result := kIndefiniteSize;
  end;

begin
  { from here on the length is not auto, unless auto stays as it is }
  Length := LengthOrAuto(OriginalLength, AutoLength);
  case Length.LengthType of
    TLengthType.kStretch: Result := Stretched;
    TLengthType.kPercent, TLengthType.kFixed, TLengthType.kCalculated: Result := OfNumber;
    TLengthType.kContent, TLengthType.kMaxContent: Result := Sizes(TSizeType.kContent).Sizes.MaxSize;
    TLengthType.kMinContent: Result := Sizes(TSizeType.kContent).Sizes.MinSize;
    TLengthType.kMinIntrinsic: Result := Sizes(TSizeType.kIntrinsic).Sizes.MinSize;
    TLengthType.kFitContent: Result := FitContent;
  else
    if Length.IsAuto and (Use = TLengthUse.kMin) then
      Result := BorderPadding.InlineSum
    else
      Result := kIndefiniteSize;
  end;
end;

{ the same for heights. The content gives one number here, and not two }
function ResolveBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  const OriginalLength: TLength; const AutoLength: TAutoLength; Use: TLengthUse; const OverrideAvailable: TLayoutUnit;
  OverridePercentageSize: PLayoutUnit; BlockSize: TBlockSizeFunc): TLayoutUnit;
var
  Length: TLength;
  IsIndefinite: Boolean;

  function Evaluate(const Part: TLength): TLayoutUnit;
  begin
    Result := ResolveBlockLength(Space, Style, BorderPadding, Part, AutoLength, Use, OverrideAvailable,
      OverridePercentageSize, BlockSize);
    if Result = kIndefiniteSize then
      IsIndefinite := True
    else if not Style.BoxSizingIsBorderBox then
      Result := Result - BorderPadding.BlockSum;
  end;

  function Stretched: TLayoutUnit;
  var
    Margins: TBoxStrut;
  begin
    if OverrideAvailable = kIndefiniteSize then
      Result := Space.AvailableSize.BlockSize
    else
      Result := OverrideAvailable;
    { there is no height to fill: then as high as the content }
    if Result = kIndefiniteSize then
    begin
      if Use = TLengthUse.kMain then
        Result := BlockSize(TSizeType.kContent);
      Exit;
    end;
    Margins := ComputeMarginsForSelf(Space, Style);
    if not Space.IgnoreMarginsForStretch.BlockStart then
      Result := Result - Margins.BlockStart;
    if not Space.IgnoreMarginsForStretch.BlockEnd then
      Result := Result - Margins.BlockEnd;
    Result := MaxUnit(BorderPadding.BlockSum, Result);
  end;

  function OfNumber: TLayoutUnit;
  var
    PercentageSize: TLayoutUnit;
    Input: TEvaluationInput;
  begin
    if OverridePercentageSize <> nil then
      PercentageSize := OverridePercentageSize^
    else
      PercentageSize := Space.PercentageSize.BlockSize;
    { for min-height it is 0, for height it is as if it were auto, and for max-height there is no limit }
    if (PercentageSize = kIndefiniteSize) and Length.HasPercent then
      case Use of
        TLengthUse.kMin: PercentageSize := LayoutUnit(0);
        TLengthUse.kMain: Exit(BlockSize(TSizeType.kContent));
      else
        Exit(kIndefiniteSize);
      end;
    if Length.IsCalculated then
    begin
      IsIndefinite := False;
      Input := NoEvaluationInput;
      Input.IntrinsicEvaluator := Evaluate;
      Result := MinimumValueForLength(Length, PercentageSize, Input);
      if IsIndefinite then
        Exit(kIndefiniteSize);
    end
    else
      Result := MinimumValueForLength(Length, PercentageSize);
    if Style.BoxSizingIsBorderBox then
      Result := MaxUnit(BorderPadding.BlockSum, Result)
    else
      Result := Result + BorderPadding.BlockSum;
  end;

begin
  Length := LengthOrAuto(OriginalLength, AutoLength);
  case Length.LengthType of
    TLengthType.kStretch: Result := Stretched;
    TLengthType.kPercent, TLengthType.kFixed, TLengthType.kCalculated: Result := OfNumber;
    TLengthType.kMinIntrinsic: Result := BlockSize(TSizeType.kIntrinsic);
    { all of these are the same for a height }
    TLengthType.kContent, TLengthType.kMinContent, TLengthType.kMaxContent, TLengthType.kFitContent:
      Result := BlockSize(TSizeType.kContent);
  else
    if Length.IsAuto and (Use = TLengthUse.kMin) then
      Result := BorderPadding.BlockSum
    else
      Result := kIndefiniteSize;
  end;
end;

{ with what to use if there is no answer. The next ones do the same for other properties }
function ResolveMinInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  FitContentMode: TFitContentMode): TLayoutUnit;
begin
  Result := ResolveInlineLength(Space, Style, BorderPadding, Sizes, Length, AutoLength, TLengthUse.kMin,
    FitContentMode, Available, TCalcSizeKeywordBehavior.kAsSpecified);
  if Result = kIndefiniteSize then
    Result := BorderPadding.InlineSum;
end;

function ResolveMinInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength): TLayoutUnit;
begin
  Result := ResolveMinInlineLength(Space, Style, BorderPadding, Sizes, Length, AutoLength, kIndefiniteSize);
end;

function ResolveMaxInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const Available: TLayoutUnit; FitContentMode: TFitContentMode):
  TLayoutUnit;
begin
  Result := ResolveInlineLength(Space, Style, BorderPadding, Sizes, Length, TAutoLength.kAuto, TLengthUse.kMax,
    FitContentMode, Available, TCalcSizeKeywordBehavior.kAsSpecified);
  if Result = kIndefiniteSize then
    Result := TLayoutUnit.Max;
end;

function ResolveMaxInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength): TLayoutUnit;
begin
  Result := ResolveMaxInlineLength(Space, Style, BorderPadding, Sizes, Length, kIndefiniteSize);
end;

function ResolveMainInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  KeywordBehavior: TCalcSizeKeywordBehavior): TLayoutUnit;
begin
  Result := ResolveInlineLength(Space, Style, BorderPadding, Sizes, Length, AutoLength, TLengthUse.kMain,
    TFitContentMode.kNormal, Available, KeywordBehavior);
end;

function ResolveMainInlineLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc; const Length: TLength; const AutoLength: TAutoLength): TLayoutUnit;
begin
  Result := ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Length, AutoLength, kIndefiniteSize);
end;

function ResolveMinBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit;
  PercentageSize: PLayoutUnit): TLayoutUnit;
begin
  Result := ResolveBlockLength(Space, Style, BorderPadding, Length, AutoLength, TLengthUse.kMin, Available,
    PercentageSize, BlockSize);
  if Result = kIndefiniteSize then
    Result := BorderPadding.BlockSum;
end;

function ResolveMaxBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const Available: TLayoutUnit; PercentageSize: PLayoutUnit):
  TLayoutUnit;
begin
  Result := ResolveBlockLength(Space, Style, BorderPadding, Length, TAutoLength.kAuto, TLengthUse.kMax, Available,
    PercentageSize, BlockSize);
  if Result = kIndefiniteSize then
    Result := TLayoutUnit.Max;
end;

function ResolveMainBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  BlockSize: TBlockSizeFunc; const Length: TLength; const AutoLength: TAutoLength; const Available: TLayoutUnit):
  TLayoutUnit;
begin
  Result := ResolveBlockLength(Space, Style, BorderPadding, Length, AutoLength, TLengthUse.kMain, Available, nil,
    BlockSize);
end;

function ResolveInitialMinBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  const Length: TLength; const Available: TLayoutUnit): TLayoutUnit;
begin
  Result := ResolveMinBlockLength(Space, Style, BorderPadding, UnknownBlockSize, Length, TAutoLength.kAuto, Available);
end;

function ResolveInitialMaxBlockLength(Space: TConstraintSpace; Style: TComputedStyle; const BorderPadding: TBoxStrut;
  const Length: TLength; const Available: TLayoutUnit): TLayoutUnit;
begin
  Result := ResolveMaxBlockLength(Space, Style, BorderPadding, UnknownBlockSize, Length, Available);
end;

{ --- aspect-ratio --- }

function InlineSizeFromAspectRatio(const BorderPadding: TBoxStrut; const Ratio: TLogicalSize; IsOfBorderBox: Boolean;
  const BlockSize: TLayoutUnit): TLayoutUnit;
begin
  { the ratio is of the border box, or of the content without borders }
  if IsOfBorderBox then
    Result := MaxUnit(BorderPadding.InlineSum, BlockSize.MulDiv(Ratio.InlineSize, Ratio.BlockSize))
  else
    Result := (BlockSize - BorderPadding.BlockSum).MulDiv(Ratio.InlineSize, Ratio.BlockSize) + BorderPadding.InlineSum;
end;

function BlockSizeFromAspectRatio(const BorderPadding: TBoxStrut; const Ratio: TLogicalSize; IsOfBorderBox: Boolean;
  const InlineSize: TLayoutUnit): TLayoutUnit;
begin
  if IsOfBorderBox then
    Result := MaxUnit(BorderPadding.BlockSum, InlineSize.MulDiv(Ratio.BlockSize, Ratio.InlineSize))
  else
    Result := (InlineSize - BorderPadding.InlineSum).MulDiv(Ratio.BlockSize, Ratio.InlineSize) + BorderPadding.BlockSum;
end;

{ min-height and max-height, seen through the ratio }
function ComputeTransferredMinMaxInlineSizes(const Ratio: TLogicalSize; const BlockSizes: TMinMaxSizes;
  const BorderPadding: TBoxStrut; IsOfBorderBox: Boolean): TMinMaxSizes;
begin
  Result := TMinMaxSizes.Create(LayoutUnit(0), TLayoutUnit.Max);
  if BlockSizes.MinSize > 0 then
    Result.MinSize := InlineSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, BlockSizes.MinSize);
  { no limit stays no limit }
  if BlockSizes.MaxSize <> TLayoutUnit.Max then
    Result.MaxSize := InlineSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, BlockSizes.MaxSize);
  { the lower limit wins, as always in CSS }
  Result.MaxSize := MaxUnit(Result.MaxSize, Result.MinSize);
end;

function ComputeTransferredMinMaxBlockSizes(const Ratio: TLogicalSize; const InlineSizes: TMinMaxSizes;
  const BorderPadding: TBoxStrut; IsOfBorderBox: Boolean): TMinMaxSizes;
begin
  Result := TMinMaxSizes.Create(LayoutUnit(0), TLayoutUnit.Max);
  if InlineSizes.MinSize > 0 then
    Result.MinSize := BlockSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, InlineSizes.MinSize);
  if InlineSizes.MaxSize <> TLayoutUnit.Max then
    Result.MaxSize := BlockSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, InlineSizes.MaxSize);
  Result.MaxSize := MaxUnit(Result.MaxSize, Result.MinSize);
end;

function ComputeMinMaxInlineSizesFromAspectRatio(Space: TConstraintSpace; Box: TLayoutBox;
  const BorderPadding: TBoxStrut): TMinMaxSizes;
begin
  Result := ComputeTransferredMinMaxInlineSizes(Box.Style.LogicalAspectRatio,
    ComputeInitialMinMaxBlockSizes(Space, Box, BorderPadding), BorderPadding, Box.Style.RatioIsOfBorderBox);
end;

{ --- limits --- }

{ without the content, before children are laid out }
function ComputeInitialMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const Available: TLayoutUnit): TMinMaxSizes;
begin
  { the lower limit is before the upper one }
  Result.MinSize := ResolveInitialMinBlockLength(Space, Box.Style, BorderPadding, Box.Style.LogicalMinHeight,
    Available);
  Result.MaxSize := MaxUnit(Result.MinSize, ResolveInitialMaxBlockLength(Space, Box.Style, BorderPadding,
    Box.Style.LogicalMaxHeight, Available));
end;

function ComputeInitialMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut):
  TMinMaxSizes;
begin
  Result := ComputeInitialMinMaxBlockSizes(Space, Box, BorderPadding, kIndefiniteSize);
end;

{ with the content }
function ComputeMinMaxBlockSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; BlockSize: TBlockSizeFunc; const Available: TLayoutUnit): TMinMaxSizes;
begin
  Result.MinSize := ResolveMinBlockLength(Space, Box.Style, BorderPadding, BlockSize, Box.Style.LogicalMinHeight,
    AutoMinLength, Available);
  Result.MaxSize := ResolveMaxBlockLength(Space, Box.Style, BorderPadding, BlockSize, Box.Style.LogicalMaxHeight,
    Available);
  { the least size by itself is not more than what max-height allows }
  if not AutoMinLength.IsAuto and Box.Style.LogicalMinHeight.HasAuto then
    Result.MinSize := MinUnit(Result.MinSize, Result.MaxSize);
  { a table is never smaller than its content }
  if Box.IsTable then
    Result.Encompass(BlockSize(TSizeType.kIntrinsic));
  Result.MaxSize := MaxUnit(Result.MaxSize, Result.MinSize);
end;

{ IgnoreTransferred: leaves out what the limits of the height say }
function ComputeMinMaxInlineSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; Sizes: TMinMaxSizesFunc; IgnoreTransferred: Boolean;
  FitContentMode: TFitContentMode; const Available: TLayoutUnit): TMinMaxSizes;
var
  Style: TComputedStyle;
  Transferred: TMinMaxSizes;
begin
  Style := Box.Style;
  Result.MinSize := ResolveMinInlineLength(Space, Style, BorderPadding, Sizes, Style.LogicalMinWidth, AutoMinLength,
    Available, FitContentMode);
  Result.MaxSize := ResolveMaxInlineLength(Space, Style, BorderPadding, Sizes, Style.LogicalMaxWidth, Available,
    FitContentMode);
  if not AutoMinLength.IsAuto and Style.LogicalMinWidth.HasAuto then
    Result.MinSize := MinUnit(Result.MinSize, Result.MaxSize);
  { a width that comes from the height has to respect its limits too }
  if not IgnoreTransferred and (Style.AspectRatioType <> TAspectRatioType.kAuto) and Style.LogicalWidth.HasAuto and
    (Space.InlineAutoBehavior <> TAutoSizeBehavior.kStretchExplicit) then
  begin
    Transferred := ComputeMinMaxInlineSizesFromAspectRatio(Space, Box, BorderPadding);
    Result.MinSize := MaxUnit(Result.MinSize, MinUnit(Transferred.MinSize, Result.MaxSize));
    Result.MaxSize := MinUnit(Result.MaxSize, Transferred.MaxSize);
  end;
  if Box.IsTable then
    Result.Encompass(Sizes(TSizeType.kIntrinsic).Sizes.MinSize);
  Result.MaxSize := MaxUnit(Result.MaxSize, Result.MinSize);
end;

function ComputeMinMaxInlineSizes(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const AutoMinLength: TAutoLength; Sizes: TMinMaxSizesFunc): TMinMaxSizes;
begin
  Result := ComputeMinMaxInlineSizes(Space, Box, BorderPadding, AutoMinLength, Sizes, False, TFitContentMode.kNormal,
    kIndefiniteSize);
end;

{ --- contributions --- }

{ images need no layout to be measured }
function ContributionForReplaced(Child: TLayoutBox; Space: TConstraintSpace): TMinMaxSizesResult;
var
  Style: TComputedStyle;
  BorderPadding: TBoxStrut;

  { the content is left out, so that a percentage can go down to nothing }
  function OnlyBorders(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(BorderPadding.InlineSum));
  end;

begin
  Style := Child.Style;
  BorderPadding := ComputeBorders(Space, Child) + ComputePadding(Space, Style);
  Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(ComputeReplacedSize(Child, Space, BorderPadding).InlineSize));
  { with a percentage it can become as narrow as the container needs it }
  if Style.LogicalWidth.HasPercent or Style.LogicalMaxWidth.HasPercent then
    Result.Sizes.MinSize := ResolveMinInlineLength(Space, Style, BorderPadding, OnlyBorders, Style.LogicalMinWidth,
      TAutoLength.kAuto);
  { tells whether another height would give another answer }
  Result.DependsOnBlockConstraints := Style.LogicalHeight.MayHavePercentDependence or
    Style.LogicalMinHeight.MayHavePercentDependence or Style.LogicalMaxHeight.MayHavePercentDependence or
    (Style.LogicalHeight.HasAuto and Space.IsBlockAutoBehaviorStretch);
end;

function ContributionOf(ParentMode: TWritingMode; Child: TLayoutBox; Space: TConstraintSpace;
  OriginalSizes: TMinMaxSizesFunc): TMinMaxSizesResult;
var
  Style: TComputedStyle;
  BorderPadding: TBoxStrut;
  DependsOnBlock, AppliedRatio: Boolean;

  { remembers what was found out on the way }
  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := OriginalSizes(SizeType);
    DependsOnBlock := DependsOnBlock or Result.DependsOnBlockConstraints;
    AppliedRatio := AppliedRatio or Result.AppliedAspectRatio;
  end;

var
  Extent, BlockSize: TLayoutUnit;
  Main: TLength;
  AutoMin: TAutoLength;
  Total, Limits: TMinMaxSizes;
begin
  Style := Child.Style;
  BorderPadding := ComputeBorders(Space, Child) + ComputePadding(Space, Style);
  { it is turned: its height is what the container sees as width }
  if not IsParallelWritingMode(ParentMode, Style.GetWritingMode) then
  begin
    BlockSize := ComputeBlockSizeForFragment(Space, Child, BorderPadding, kIndefiniteSize, kIndefiniteSize);
    { the height comes from the content, so it has to be laid out }
    if (BlockSize = kIndefiniteSize) or Style.LogicalMinHeight.HasContentOrIntrinsic or
      Style.LogicalMaxHeight.HasContentOrIntrinsic or Child.IsTable then
      Exit(OriginalSizes(TSizeType.kContent));
    Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(BlockSize)));
  end;

  DependsOnBlock := False;
  AppliedRatio := False;
  { a width that is known counts for both, otherwise it is that of the content }
  Main := Style.LogicalWidth;
  Extent := ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Main, TAutoLength.kFitContent);
  if Extent = kIndefiniteSize then
    Total := Sizes(TSizeType.kContent).Sizes
  else
    Total := TMinMaxSizes.Create(Extent);
  { a calculation around auto: once with the narrow and once with the wide content }
  if Main.IsCalculated and (Main.HasAuto or Main.HasFitContent or Main.HasStretch) then
  begin
    Total.MinSize := ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Main, TAutoLength.kMinContent,
      kIndefiniteSize, TCalcSizeKeywordBehavior.kAsAuto);
    Total.MaxSize := ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Main, TAutoLength.kMaxContent,
      kIndefiniteSize, TCalcSizeKeywordBehavior.kAsAuto);
  end;

  { a size from a ratio is still not less than the content }
  AutoMin := TAutoLength.kAuto;
  if AppliedRatio and not Style.IsScrollContainer then
    AutoMin := TAutoLength.kMinIntrinsic;
  { fit-content is another number for each of the two }
  if Style.LogicalMinWidth.HasFitContent or Style.LogicalMaxWidth.HasFitContent then
  begin
    Limits := ComputeMinMaxInlineSizes(Space, Child, BorderPadding, AutoMin, Sizes, False,
      TFitContentMode.kMinContribution, kIndefiniteSize);
    Total.MinSize := Limits.ClampSizeToMinAndMax(Total.MinSize);
    Limits := ComputeMinMaxInlineSizes(Space, Child, BorderPadding, AutoMin, Sizes, False,
      TFitContentMode.kMaxContribution, kIndefiniteSize);
    Total.MaxSize := Limits.ClampSizeToMinAndMax(Total.MaxSize);
  end
  { all other limits are the same for both }
  else
  begin
    Limits := ComputeMinMaxInlineSizes(Space, Child, BorderPadding, AutoMin, Sizes);
    Total.Constrain(Limits.MaxSize);
    Total.Encompass(Limits.MinSize);
  end;
  Result := TMinMaxSizesResult.Create(Total, DependsOnBlock);
end;

{ margins are not in it, as the containers treat them in different ways }
function ComputeMinAndMaxContentContribution(ParentStyle: TComputedStyle; Child: TLayoutBox; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  ParentMode: TWritingMode;

  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := ComputeMinMaxSizes(Child, ParentMode, SizeType, Space, FloatInput);
  end;

begin
  ParentMode := ParentStyle.GetWritingMode;
  if Child.IsReplaced and IsParallelWritingMode(ParentMode, Child.Style.GetWritingMode) then
    Result := ContributionForReplaced(Child, Space)
  else
    Result := ContributionOf(ParentMode, Child, Space, Sizes);
end;

function ComputeMinAndMaxContentContributionForSelf(Child: TLayoutBox; Space: TConstraintSpace): TMinMaxSizesResult;

  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := ComputeMinMaxSizes(Child, Child.Style.GetWritingMode, SizeType, Space);
  end;

begin
  Result := ComputeMinAndMaxContentContributionForSelf(Child, Space, Sizes);
end;

function ComputeMinAndMaxContentContributionForSelf(Child: TLayoutBox; Space: TConstraintSpace;
  Sizes: TMinMaxSizesFunc): TMinMaxSizesResult;
begin
  if Child.IsReplaced then
    Result := ContributionForReplaced(Child, Space)
  else
    Result := ContributionOf(Child.Style.GetWritingMode, Child, Space, Sizes);
end;

{ --- sizes of boxes --- }

{ for all that is not an image or a table, and for a table once its columns are known }
function InlineSizeOf(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc): TLayoutUnit;
var
  Style: TComputedStyle;
  Width: TLength;
  AutoLength, AutoMin: TAutoLength;
  MayApplyRatio: Boolean;
begin
  Style := Box.Style;
  Width := Style.LogicalWidth;
  { can the width follow from the height? }
  MayApplyRatio := (Style.AspectRatioType <> TAspectRatioType.kAuto) and
    (not Style.LogicalHeight.HasAuto or (Space.BlockAutoBehavior = TAutoSizeBehavior.kStretchExplicit)) and
    (ComputeBlockSizeForFragment(Space, Box, BorderPadding, kIndefiniteSize, kIndefiniteSize) <> kIndefiniteSize);

  { what auto is: as the content if there is no room to go by, as wide as the room, or in between }
  if Space.AvailableSize.InlineSize = kIndefiniteSize then
    AutoLength := TAutoLength.kMinContent
  else if (Space.InlineAutoBehavior = TAutoSizeBehavior.kStretchExplicit) or
    (not MayApplyRatio and (Space.InlineAutoBehavior = TAutoSizeBehavior.kStretchImplicit)) then
    AutoLength := TAutoLength.kStretch
  else
    AutoLength := TAutoLength.kFitContent;

  { with a ratio it is still not smaller than its content }
  AutoMin := TAutoLength.kAuto;
  if MayApplyRatio and not Style.IsScrollContainer and
    (Width.HasContentOrIntrinsic or (Width.HasAuto and not AutoLength.IsStretch)) then
    AutoMin := TAutoLength.kMinIntrinsic;

  Result := ComputeMinMaxInlineSizes(Space, Box, BorderPadding, AutoMin, Sizes).ClampSizeToMinAndMax(
    ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Width, AutoLength));
end;

function ComputeInlineSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  Sizes: TMinMaxSizesFunc): TLayoutUnit;
begin
  { the container has already decided }
  if Space.IsFixedInlineSize or Space.IsAnonymous then
    Result := Space.AvailableSize.InlineSize
  else if Box.IsTable then
    Result := ComputeTableInlineSize(Box, Space, BorderPadding)
  else
    Result := InlineSizeOf(Space, Box, BorderPadding, Sizes);
end;

function ComputeInlineSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut):
  TLayoutUnit;

  { passed on, so that it is only worked out if asked for }
  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := ComputeMinMaxSizes(Box, Space.Mode.WritingMode, SizeType, Space);
  end;

begin
  Result := ComputeInlineSizeForFragment(Space, Box, BorderPadding, Sizes);
end;

{ GridSizes are the least and the greatest width of all columns }
function ComputeUsedInlineSizeForTableFragment(Space: TConstraintSpace; Box: TLayoutBox;
  const BorderPadding: TBoxStrut; const GridSizes: TMinMaxSizes): TLayoutUnit;

  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  var
    BlockSize: TLayoutUnit;
  begin
    if (SizeType = TSizeType.kContent) and (Box.Style.AspectRatioType <> TAspectRatioType.kAuto) then
    begin
      BlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, kIndefiniteSize, kIndefiniteSize);
      if BlockSize <> kIndefiniteSize then
        Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(InlineSizeFromAspectRatio(BorderPadding,
          Box.Style.LogicalAspectRatio, Box.Style.RatioIsOfBorderBox, BlockSize))));
    end;
    Result := TMinMaxSizesResult.Create(GridSizes);
  end;

begin
  Result := InlineSizeOf(Space, Box, BorderPadding, Sizes);
end;

{ IntrinsicSize is kIndefiniteSize before the children are laid out }
function BlockSizeOf(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize, Available: TLayoutUnit): TLayoutUnit;
var
  Style: TComputedStyle;
  Height: TLength;
  AutoLength, AutoMin: TAutoLength;
  HasRatio, MayApplyRatio: Boolean;
  Limits: TMinMaxSizes;

  { with a ratio the height of the content is that which follows from the width }
  function ContentSize(SizeType: TSizeType): TLayoutUnit;
  begin
    if (SizeType = TSizeType.kContent) and MayApplyRatio then
      Result := BlockSizeFromAspectRatio(BorderPadding, Style.LogicalAspectRatio, Style.RatioIsOfBorderBox, InlineSize)
    else
      Result := IntrinsicSize;
  end;

begin
  Style := Box.Style;
  { what scrolls in a cell is as low as it may be at first }
  if Space.IsRestrictedBlockSizeTableCellChild then
    Exit(ResolveInitialMinBlockLength(Space, Style, BorderPadding, Style.LogicalMinHeight, Available));

  Height := Style.LogicalHeight;
  HasRatio := Style.AspectRatioType <> TAspectRatioType.kAuto;
  MayApplyRatio := HasRatio and (InlineSize <> kIndefiniteSize);

  { what auto is, as above for the width }
  if Space.AvailableSize.BlockSize = kIndefiniteSize then
    AutoLength := TAutoLength.kFitContent
  else if (Space.BlockAutoBehavior = TAutoSizeBehavior.kStretchExplicit) or
    (not MayApplyRatio and (Space.BlockAutoBehavior = TAutoSizeBehavior.kStretchImplicit)) then
    AutoLength := TAutoLength.kStretch
  else
    AutoLength := TAutoLength.kFitContent;

  { a height from a ratio is not less than the content, unless it scrolls }
  AutoMin := TAutoLength.kAuto;
  if (IntrinsicSize <> kIndefiniteSize) and MayApplyRatio and not Style.IsScrollContainer and
    (Height.HasContentOrIntrinsic or (Height.HasAuto and not AutoLength.IsStretch)) then
    AutoMin := TAutoLength.kMinIntrinsic;

  { height first, then the limits }
  Result := ResolveMainBlockLength(Space, Style, BorderPadding, ContentSize, Height, AutoLength, Available);
  if Result = kIndefiniteSize then
    Exit;
  Limits := ComputeMinMaxBlockSizes(Space, Box, BorderPadding, AutoMin, ContentSize, Available);
  { a flex item in a column may not get lower than its content }
  if Space.MinBlockSizeShouldEncompassIntrinsicSize and (IntrinsicSize <> kIndefiniteSize) then
    Limits.Encompass(MinUnit(IntrinsicSize, Limits.MaxSize));
  Result := Limits.ClampSizeToMinAndMax(Result);
end;

function ComputeBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize, Available: TLayoutUnit): TLayoutUnit;
begin
  { the container has already decided }
  if Space.IsFixedBlockSize then
  begin
    if Available = kIndefiniteSize then
      Result := Space.AvailableSize.BlockSize
    else
      Result := Available;
    if Space.MinBlockSizeShouldEncompassIntrinsicSize then
      Result := MaxUnit(IntrinsicSize, Result);
  end
  { a part of another box, or a cell: its height is that of the content, and the row does the rest }
  else if Space.IsAnonymous or (Space.IsTableCell and (IntrinsicSize <> kIndefiniteSize)) then
    Result := IntrinsicSize
  else
    Result := BlockSizeOf(Space, Box, BorderPadding, IntrinsicSize, InlineSize, Available);
end;

function ComputeBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize: TLayoutUnit): TLayoutUnit;
begin
  Result := ComputeBlockSizeForFragment(Space, Box, BorderPadding, IntrinsicSize, InlineSize, kIndefiniteSize);
end;

function ComputeInitialBlockSizeForFragment(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  const IntrinsicSize, InlineSize: TLayoutUnit): TLayoutUnit;
begin
  { unlike the final height it can be unknown }
  if Space.IsInitialBlockSizeIndefinite then
    Result := IntrinsicSize
  else
    Result := ComputeBlockSizeForFragment(Space, Box, BorderPadding, IntrinsicSize, InlineSize);
end;

{ --- images and the like --- }

{ if nothing is known }
function DefaultNaturalSize(Box: TLayoutBox): TLogicalSize;
var
  Zoom: Single;
begin
  Zoom := Box.Style.EffectiveZoom;
  Result := ToLogicalSize(TPhysicalSize.Create(LayoutUnit(300 * Zoom), LayoutUnit(150 * Zoom)),
    Box.Style.GetWritingMode);
end;

{ of the border box. False if there is only a ratio }
function NormalizedNaturalSize(Box: TLayoutBox; const BorderPadding: TBoxStrut; const Ratio: TLogicalSize;
  out Size: TLogicalSize): Boolean;
var
  IsOfBorderBox: Boolean;
begin
  IsOfBorderBox := Box.Style.RatioIsOfBorderBox;
  Size := ReplacedNaturalSize(Box);
  { the borders are added at once, as the ratio may be of the border box }
  if Size.InlineSize <> kIndefiniteSize then
    Size.InlineSize := Size.InlineSize + BorderPadding.InlineSum
  else if Ratio.IsEmpty then
    Size.InlineSize := DefaultNaturalSize(Box).InlineSize + BorderPadding.InlineSum;
  if Size.BlockSize <> kIndefiniteSize then
    Size.BlockSize := Size.BlockSize + BorderPadding.BlockSum
  else if Ratio.IsEmpty then
    Size.BlockSize := DefaultNaturalSize(Box).BlockSize + BorderPadding.BlockSum;
  { one side and the ratio give the other }
  if (Size.InlineSize = kIndefiniteSize) and (Size.BlockSize <> kIndefiniteSize) then
    Size.InlineSize := InlineSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, Size.BlockSize);
  { the ratio is before the height that the image says }
  if (Size.InlineSize <> kIndefiniteSize) and not Ratio.IsEmpty then
    Size.BlockSize := BlockSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, Size.InlineSize);
  Result := Size.InlineSize <> kIndefiniteSize;
end;

function ComputeReplacedSize(Box: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut;
  Mode: TReplacedSizeMode): TLogicalSize;
var
  Style: TComputedStyle;
  IsOfBorderBox, HasNatural: Boolean;
  Ratio, Natural: TLogicalSize;
  BlockLimits, InlineLimits, Transferred: TMinMaxSizes;
  { kIndefiniteSize as long as they are not known }
  UsedInline, UsedBlock, PercentageSize: TLayoutUnit;

  { the height of the content, for words like min-content }
  function BlockSizeFunc(SizeType: TSizeType): TLayoutUnit;
  begin
    if Ratio.IsEmpty then
      Result := Natural.BlockSize
    else if Mode = TReplacedSizeMode.kNormal then
      Result := ComputeReplacedSize(Box, Space, BorderPadding, TReplacedSizeMode.kIgnoreBlockLengths).BlockSize
    else if HasNatural then
      Result := Natural.BlockSize
    else
      Result := kIndefiniteSize;
  end;

  { the same for the width }
  function InlineSizeFunc(SizeType: TSizeType): TMinMaxSizesResult;
  var
    Size: TLayoutUnit;
  begin
    if Ratio.IsEmpty then
      Size := Natural.InlineSize
    { the height is known, so the width follows }
    else if UsedBlock <> kIndefiniteSize then
      Size := InlineSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, UsedBlock)
    else if not HasNatural then
      Size := kIndefiniteSize
    { asks the same without the width, so that it does not go round in circles }
    else if Mode = TReplacedSizeMode.kNormal then
      Size := ComputeReplacedSize(Box, Space, BorderPadding, TReplacedSizeMode.kIgnoreInlineLengths).InlineSize
    else
      Size := Natural.InlineSize;
    Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(Size));
  end;

  { a picture with only a ratio is as wide as the room }
  function StretchFit: TLayoutUnit;
  begin
    if Space.AvailableSize.InlineSize <> kIndefiniteSize then
      Result := ResolveMainInlineLength(Space, Style, BorderPadding, InlineSizeFunc,
        TLength.Create(TLengthType.kStretch),
        TAutoLength.kAuto)
    else
    begin
      Result := BorderPadding.InlineSum;
      { a cyclic percentage: some width is better than none }
      if Style.LogicalWidth.HasPercent then
        Result := Result + DefaultNaturalSize(Box).InlineSize;
    end;
  end;

  { is auto to be filled? }
  function AutoLengthFor(Stretches: Boolean): TAutoLength;
  begin
    if Stretches then
      Result := TAutoLength.kStretch
    else
      Result := TAutoLength.kFitContent;
  end;

begin
  Style := Box.Style;
  { a picture made from an svg file has the size that whoever shows it gives }
  if (Box is TLayoutSVGRoot) and not TLayoutSVGRoot(Box).ContainerSize.IsEmpty then
  begin
    Result := ToLogicalSize(TLayoutSVGRoot(Box).ContainerSize, Style.GetWritingMode);
    Result.InlineSize := Result.InlineSize + BorderPadding.InlineSum;
    Result.BlockSize := Result.BlockSize + BorderPadding.BlockSum;
    Exit;
  end;
  { first all that the image says by itself }
  IsOfBorderBox := Style.RatioIsOfBorderBox;
  Ratio := ReplacedAspectRatio(Box);
  HasNatural := NormalizedNaturalSize(Box, BorderPadding, Ratio, Natural);
  UsedInline := kIndefiniteSize;
  UsedBlock := kIndefiniteSize;

  { then the height, if it counts }
  if Mode = TReplacedSizeMode.kIgnoreBlockLengths then
    BlockLimits := TMinMaxSizes.Create(LayoutUnit(0), TLayoutUnit.Max)
  else
  begin
    { in quirks mode percentages look past boxes without a height }
    if Box.View.Document.InQuirksMode and not Box.IsOutOfFlow then
      PercentageSize := Space.AvailableSize.BlockSize
    else
      PercentageSize := Space.PercentageSize.BlockSize;
    BlockLimits.MinSize := ResolveMinBlockLength(Space, Style, BorderPadding, BlockSizeFunc, Style.LogicalMinHeight,
      TAutoLength.kAuto, kIndefiniteSize, @PercentageSize);
    BlockLimits.MaxSize := MaxUnit(BlockLimits.MinSize, ResolveMaxBlockLength(Space, Style, BorderPadding,
      BlockSizeFunc, Style.LogicalMaxHeight, kIndefiniteSize, @PercentageSize));
    if Space.IsFixedBlockSize then
      UsedBlock := Space.AvailableSize.BlockSize
    else
    begin
      UsedBlock := ResolveMainBlockLength(Space, Style, BorderPadding, BlockSizeFunc, Style.LogicalHeight,
        AutoLengthFor(Space.IsBlockAutoBehaviorStretch), kIndefiniteSize);
      if UsedBlock <> kIndefiniteSize then
        UsedBlock := BlockLimits.ClampSizeToMinAndMax(UsedBlock);
    end;
  end;

  { what the limits of the height mean for the width }
  if Ratio.IsEmpty then
    Transferred := TMinMaxSizes.Create(LayoutUnit(0), TLayoutUnit.Max)
  else
    Transferred := ComputeTransferredMinMaxInlineSizes(Ratio, BlockLimits, BorderPadding, IsOfBorderBox);

  { then the width }
  if Mode = TReplacedSizeMode.kIgnoreInlineLengths then
    InlineLimits := Transferred
  else
  begin
    InlineLimits.MinSize := ResolveMinInlineLength(Space, Style, BorderPadding, InlineSizeFunc, Style.LogicalMinWidth,
      TAutoLength.kAuto);
    InlineLimits.MaxSize := MaxUnit(InlineLimits.MinSize, ResolveMaxInlineLength(Space, Style, BorderPadding,
      InlineSizeFunc, Style.LogicalMaxWidth));
    if Space.IsFixedInlineSize then
      UsedInline := Space.AvailableSize.InlineSize
    else
    begin
      UsedInline := ResolveMainInlineLength(Space, Style, BorderPadding, InlineSizeFunc, Style.LogicalWidth,
        AutoLengthFor(Space.IsInlineAutoBehaviorStretch));
      if UsedInline <> kIndefiniteSize then
        UsedInline := InlineLimits.ClampSizeToMinAndMax(UsedInline);
    end;
    { the width comes from elsewhere: then the limits of the height count too }
    if UsedInline = kIndefiniteSize then
    begin
      InlineLimits.MinSize := MaxUnit(InlineLimits.MinSize, MinUnit(Transferred.MinSize, InlineLimits.MaxSize));
      InlineLimits.MaxSize := MinUnit(InlineLimits.MaxSize, Transferred.MaxSize);
    end;
  end;

  { both are known: nothing is left to the image }
  if (UsedInline <> kIndefiniteSize) and (UsedBlock <> kIndefiniteSize) then
    Exit(TLogicalSize.Create(UsedInline, UsedBlock));
  { neither side has a size, only a ratio }
  if not HasNatural and (UsedInline = kIndefiniteSize) and (UsedBlock = kIndefiniteSize) then
    UsedInline := InlineLimits.ClampSizeToMinAndMax(StretchFit);
  { one side is known and gives the other. Its own limits still count }
  if UsedInline <> kIndefiniteSize then
  begin
    if Ratio.IsEmpty then
      UsedBlock := Natural.BlockSize
    else
      UsedBlock := BlockSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, UsedInline);
    Exit(TLogicalSize.Create(UsedInline, BlockLimits.ClampSizeToMinAndMax(UsedBlock)));
  end;
  { the same with the height }
  if UsedBlock <> kIndefiniteSize then
  begin
    if Ratio.IsEmpty then
      UsedInline := Natural.InlineSize
    else
      UsedInline := InlineSizeFromAspectRatio(BorderPadding, Ratio, IsOfBorderBox, UsedBlock);
    Exit(TLogicalSize.Create(InlineLimits.ClampSizeToMinAndMax(UsedInline), UsedBlock));
  end;
  { nothing is given: the size of the image itself }
  Result := TLogicalSize.Create(InlineLimits.ClampSizeToMinAndMax(Natural.InlineSize),
    BlockLimits.ClampSizeToMinAndMax(Natural.BlockSize));
end;

{ --- margins, borders and paddings --- }

{ MayHaveMargin is quick, and nearly always False }
function ComputePhysicalMargins(Style: TComputedStyle; const PercentageSize: TPhysicalSize): TPhysicalBoxStrut;
begin
  if not Style.MayHaveMargin then
    Exit(Default(TPhysicalBoxStrut));
  { those above and below are given the width too, by whoever calls }
  Result := TPhysicalBoxStrut.Create(
    MinimumValueForLength(Style.MarginTop, PercentageSize.Height),
    MinimumValueForLength(Style.MarginRight, PercentageSize.Width),
    MinimumValueForLength(Style.MarginBottom, PercentageSize.Height),
    MinimumValueForLength(Style.MarginLeft, PercentageSize.Width));
end;

function ComputeMarginsFor(Space: TConstraintSpace; Style: TComputedStyle; const Container: TWritingDirectionMode):
  TBoxStrut;
begin
  { a part of another box has no margins of its own }
  if Space.IsAnonymous or not Style.MayHaveMargin then
    Exit(Default(TBoxStrut));
  Result := ToLogicalStrut(ComputePhysicalMargins(Style,
    Space.MarginPaddingPercentageSize.ClampIndefiniteToZero.ToPhysical(Space.Mode.WritingMode)), Container);
end;

function ComputeMarginsFor(Style: TComputedStyle; const PercentageInlineSize: TLayoutUnit;
  const Container: TWritingDirectionMode): TBoxStrut;
begin
  if not Style.MayHaveMargin then
    Exit(Default(TBoxStrut));
  Result := ToLogicalStrut(ComputePhysicalMargins(Style,
    TPhysicalSize.Create(PercentageInlineSize, PercentageInlineSize)), Container);
end;

function ComputeMarginsForSelf(Space: TConstraintSpace; Style: TComputedStyle): TBoxStrut;
begin
  Result := ComputeMarginsFor(Space, Style, Style.GetWritingDirection);
end;

function ComputeBordersForInline(Style: TComputedStyle): TBoxStrut;
begin
  Result := ToLogicalStrut(Style.UsedBorderWidths, Style.GetWritingDirection);
end;

function ComputeBorders(Space: TConstraintSpace; Box: TLayoutBox): TBoxStrut;
begin
  { cells get theirs from the table, which may have joined them }
  if Space.IsAnonymous then
    Result := Default(TBoxStrut)
  else if Space.IsTableCell then
    Result := Space.TableCellBorders
  else if Box.IsTable then
    Result := TableBorder(Box)
  else
    Result := ComputeBordersForInline(Box.Style);
end;

function ComputePadding(Space: TConstraintSpace; Style: TComputedStyle): TBoxStrut;
var
  Size: TLogicalSize;
begin
  { joined borders leave no room for the padding of a table }
  if Space.IsAnonymous or not Style.MayHavePadding or
    (Style.IsDisplayTable and (Style.BorderCollapse = TCSSValueID.kCollapse)) then
    Exit(Default(TBoxStrut));
  Size := Space.MarginPaddingPercentageSize.ClampIndefiniteToZero;
  Result := TBoxStrut.Create(
    MinimumValueForLength(Style.LogicalPadding(TLogicalDirection.kInlineStart), Size.InlineSize),
    MinimumValueForLength(Style.LogicalPadding(TLogicalDirection.kInlineEnd), Size.InlineSize),
    MinimumValueForLength(Style.LogicalPadding(TLogicalDirection.kBlockStart), Size.BlockSize),
    MinimumValueForLength(Style.LogicalPadding(TLogicalDirection.kBlockEnd), Size.BlockSize));
end;

{ for a block in the flow: too little room never gives a negative margin }
procedure ResolveInlineAutoMargins(Style, ContainerStyle: TComputedStyle; const AvailableInlineSize,
  InlineSize: TLayoutUnit; var Margins: TBoxStrut);
var
  Space: TLayoutUnit;
  Container: TWritingDirectionMode;
  StartIsAuto, EndIsAuto: Boolean;
begin
  Container := ContainerStyle.GetWritingDirection;
  Space := AvailableInlineSize - (InlineSize + Margins.InlineSum);
  StartIsAuto := Style.MarginsFor(Container, TLogicalDirection.kInlineStart).IsAuto;
  EndIsAuto := Style.MarginsFor(Container, TLogicalDirection.kInlineEnd).IsAuto;
  { both are auto: the block is in the middle }
  if StartIsAuto then
    if EndIsAuto then
      Margins.InlineStart := (Space / 2).ClampNegativeToZero
    else
      Margins.InlineStart := Space.ClampNegativeToZero;
  { the end takes the rest, so that nothing is lost by rounding }
  if EndIsAuto then
    Margins.InlineEnd := AvailableInlineSize - InlineSize - Margins.InlineStart;
end;

{ for flex and grid items, along either direction }
procedure ResolveAutoMargins(StartIsAuto, EndIsAuto: Boolean; AdditionalSpace: TLayoutUnit;
  var StartResult, EndResult: TLayoutUnit);
begin
  if StartIsAuto then
    if EndIsAuto then
    begin
      StartResult := AdditionalSpace / 2;
      AdditionalSpace := AdditionalSpace - StartResult;
    end
    else
      StartResult := AdditionalSpace;
  if EndIsAuto then
    EndResult := AdditionalSpace;
end;

function LineOffsetForTextAlign(TextAlign: TCSSValueID; Direction: TTextDirection; const SpaceLeft: TLayoutUnit):
  TLayoutUnit;
var
  Ltr: Boolean;
begin
  { there are many words, but in the end three places }
  Ltr := Direction = TTextDirection.kLtr;
  case TextAlign of
    TCSSValueID.kLeft, TCSSValueID.kWebkitLeft: ;
    TCSSValueID.kRight, TCSSValueID.kWebkitRight: TextAlign := TCSSValueID.kRight;
    TCSSValueID.kCenter, TCSSValueID.kWebkitCenter: TextAlign := TCSSValueID.kCenter;
    TCSSValueID.kEnd: if Ltr then TextAlign := TCSSValueID.kRight else TextAlign := TCSSValueID.kLeft;
  else
    if Ltr then TextAlign := TCSSValueID.kLeft else TextAlign := TCSSValueID.kRight;
  end;
  { what is too long sticks out where the text ends }
  if TextAlign = TCSSValueID.kRight then
  begin
    if Ltr then
      Result := SpaceLeft.ClampNegativeToZero
    else
      Result := SpaceLeft;
  end
  else if TextAlign = TCSSValueID.kCenter then
  begin
    if Ltr or (SpaceLeft > 0) then
      Result := (SpaceLeft / 2).ClampNegativeToZero
    else
      Result := SpaceLeft;
  end
  else if Ltr then
    Result := LayoutUnit(0)
  else
    Result := SpaceLeft.ClampPositiveToZero;
end;

{ --- before and after children --- }

{ in quirks mode the root and the body are as high as the window }
function DefaultBlockSize(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut): TLayoutUnit;
begin
  Result := kIndefiniteSize;
  if IsQuirkyAndFillsViewport(Box) then
    Result := MaxUnit((Space.AvailableSize.BlockSize - ComputeMarginsForSelf(Space, Box.Style).BlockSum).
      ClampNegativeToZero, BorderPadding.BlockSum);
end;

{ all that can be known before children are laid out }
function CalculateInitialFragmentGeometry(Space: TConstraintSpace; Box: TLayoutBox; Sizes: TMinMaxSizesFunc;
  IsIntrinsic: Boolean): TFragmentGeometry;
var
  BorderPadding: TBoxStrut;
begin
  Result := Default(TFragmentGeometry);
  Result.Border := ComputeBorders(Space, Box);
  Result.Padding := ComputePadding(Space, Box.Style);
  BorderPadding := Result.Border + Result.Padding;
  { images come with both sizes at once }
  if Box.IsReplaced then
  begin
    if IsIntrinsic then
      Result.BorderBoxSize := ComputeReplacedSize(Box, Space, BorderPadding, TReplacedSizeMode.kIgnoreInlineLengths)
    else
      Result.BorderBoxSize := ComputeReplacedSize(Box, Space, BorderPadding);
    Exit;
  end;
  { when the width is what is asked for, it cannot be known here }
  if IsIntrinsic then
    Result.BorderBoxSize.InlineSize := kIndefiniteSize
  else
    Result.BorderBoxSize.InlineSize := ComputeInlineSizeForFragment(Space, Box, BorderPadding, Sizes);
  { the height may be unknown, and then children cannot take percentages of it }
  Result.BorderBoxSize.BlockSize := ComputeInitialBlockSizeForFragment(Space, Box, BorderPadding,
    DefaultBlockSize(Space, Box, BorderPadding), Result.BorderBoxSize.InlineSize);
end;

function CalculateInitialFragmentGeometry(Space: TConstraintSpace; Box: TLayoutBox; IsIntrinsic: Boolean):
  TFragmentGeometry;

  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := ComputeMinMaxSizes(Box, Space.Mode.WritingMode, SizeType, Space);
  end;

begin
  Result := CalculateInitialFragmentGeometry(Space, Box, Sizes, IsIntrinsic);
end;

function ShrinkLogicalSize(const Size: TLogicalSize; const Insets: TBoxStrut): TLogicalSize;
begin
  Result := Size;
  { what is not known stays so }
  if Size.InlineSize <> kIndefiniteSize then
    Result.InlineSize := (Size.InlineSize - Insets.InlineSum).ClampNegativeToZero;
  if Size.BlockSize <> kIndefiniteSize then
    Result.BlockSize := (Size.BlockSize - Insets.BlockSum).ClampNegativeToZero;
end;

function CalculateChildAvailableSize(Space: TConstraintSpace; Box: TLayoutBox; const BorderBoxSize: TLogicalSize;
  const BorderPadding: TBoxStrut): TLogicalSize;
begin
  Result := ShrinkLogicalSize(BorderBoxSize, BorderPadding);
  { a block that is not from the page has no height, so what is in it looks past it }
  if Space.IsAnonymous or (Box.IsAnonymousBlockFlow and (Result.BlockSize = kIndefiniteSize)) then
    Result.BlockSize := Space.AvailableSize.BlockSize;
end;

function CalculateChildPercentageSize(Space: TConstraintSpace; Box: TLayoutBox; const ChildAvailableSize: TLogicalSize):
  TLogicalSize;
begin
  Result := ChildAvailableSize;
  { looks past boxes that are not from the page }
  if Space.IsAnonymous or Box.IsAnonymousBlockFlow then
    Result.BlockSize := Space.PercentageSize.BlockSize
  { in quirks mode also past others }
  else if not Space.IsTableCellChild and (Result.BlockSize = kIndefiniteSize) and
    UseParentPercentageBlockSizeForChildren(Box) then
    Result.BlockSize := Space.PercentageSize.BlockSize;
end;

function CalculateReplacedChildPercentageSize(Space: TConstraintSpace; Box: TLayoutBox;
  const ChildAvailableSize: TLogicalSize; const BorderPadding: TBoxStrut): TLogicalSize;
begin
  Result := ChildAvailableSize;
  if Space.IsAnonymous or Box.IsAnonymousBlockFlow then
    Result.BlockSize := Space.ReplacedChildPercentageResolutionBlockSize
  else if Space.IsTableCellChild then
    Exit
  else if Space.IsTableCell and Box.Style.LogicalHeight.IsFixed then
    { a cell with a height has it for images even if the row is not known yet }
    Result.BlockSize := (BlockSizeOf(Space, Box, BorderPadding, kIndefiniteSize, kIndefiniteSize, kIndefiniteSize) -
      BorderPadding.BlockSum).ClampNegativeToZero
  else if (Result.BlockSize = kIndefiniteSize) and UseParentPercentageBlockSizeForChildren(Box) then
    Result.BlockSize := Space.ReplacedChildPercentageResolutionBlockSize;
end;

function CalculateIntrinsicBlockSizeIgnoringChildren(Box: TLayoutBox; const BorderPadding: TBoxStrut;
  ChildrenAreLaidOut: Boolean = False): TLayoutUnit;
begin
  { contain: size, or a form control }
  Result := IntrinsicContentSizeByContainment(Box, False);
  if Result = kIndefiniteSize then
    Result := DefaultIntrinsicContentSize(Box, False, ChildrenAreLaidOut);
  if Result <> kIndefiniteSize then
    Result := Result + BorderPadding.BlockSum
  { with contain and no other size, there is only the border }
  else if Box.ShouldApplyBlockSizeContainment then
    Result := BorderPadding.BlockSum;
end;

function ClampIntrinsicBlockSize(Space: TConstraintSpace; Box: TLayoutBox; const BorderPadding: TBoxStrut;
  CurrentSize: TLayoutUnit; const BodyMarginSum: TLayoutUnit): TLayoutUnit;
var
  MarginSum: TLayoutUnit;
begin
  { a height that does not depend on children is before everything }
  Result := CalculateIntrinsicBlockSizeIgnoringChildren(Box, BorderPadding, True);
  if Result <> kIndefiniteSize then
    Exit;
  Result := CurrentSize;
  { the body in quirks mode is as high as the window, less its margins }
  if IsQuirkyAndFillsViewport(Box) and Box.Style.LogicalHeight.IsAuto and
    (Space.AvailableSize.BlockSize <> kIndefiniteSize) then
  begin
    MarginSum := BodyMarginSum;
    if MarginSum = kIndefiniteSize then
      MarginSum := ComputeMarginsForSelf(Space, Box.Style).BlockSum;
    Result := MaxUnit(Result, (Space.AvailableSize.BlockSize - MarginSum).ClampNegativeToZero);
  end;
end;

function CalculateMinMaxSizesIgnoringChildren(Box: TLayoutBox; const BorderPadding: TBoxStrut;
  out Sizes: TMinMaxSizesResult): Boolean;
var
  Size: TLayoutUnit;
begin
  { contain: inline-size, or a form control, or nothing in it at all }
  Size := IntrinsicContentSizeByContainment(Box, True);
  if Size = kIndefiniteSize then
    Size := DefaultIntrinsicContentSize(Box, True);
  if (Size = kIndefiniteSize) and (Box.ShouldApplyInlineSizeContainment or (Box.FirstChild = nil)) then
    Size := LayoutUnit(0);
  Result := Size <> kIndefiniteSize;
  if Result then
    Sizes := TMinMaxSizesResult.Create(TMinMaxSizes.Create(BorderPadding.InlineSum + Size));
end;

{ --- position: relative --- }

{ top, right, bottom and left, seen as how far the box moves }
function ComputeRelativeOffset(Style: TComputedStyle; const Container: TWritingDirectionMode;
  const AvailableSize: TLogicalSize): TLogicalOffset;
var
  Size: TPhysicalSize;
  { how far to the right, and down }
  Across, Down: TLayoutUnit;

  function Moved(const Before, After: TLength; const Whole: TLayoutUnit; StartsAtEnd: Boolean): TLayoutUnit;

    { a percentage of a height that is not known counts as auto }
    function IsKnown(const Length: TLength): Boolean;
    begin
      Result := not Length.IsAuto and not ((Whole = kIndefiniteSize) and Length.HasPercent);
    end;

  begin
    Result := LayoutUnit(0);
    { with both of them it is the one where the direction begins }
    if IsKnown(Before) and not (StartsAtEnd and IsKnown(After)) then
      Result := MinimumValueForLength(Before, Whole)
    else if IsKnown(After) then
      Result := -MinimumValueForLength(After, Whole);
  end;

  { the same way, seen from one side of the container }
  function Along(Side: TPhysicalDirection): TLayoutUnit;
  begin
    case Side of
      TPhysicalDirection.kLeft: Result := Across;
      TPhysicalDirection.kRight: Result := -Across;
      TPhysicalDirection.kUp: Result := Down;
    else
      Result := -Down;
    end;
  end;

  function Starts(Side: TPhysicalDirection): Boolean;
  begin
    Result := (Container.InlineStart = Side) or (Container.BlockStart = Side);
  end;

begin
  if not Style.IsRelative then
    Exit(Default(TLogicalOffset));
  Size := AvailableSize.ToPhysical(Container.WritingMode);
  { across and down first, and then turned to the mode of the container }
  Across := Moved(Style.Left, Style.Right, Size.Width, Starts(TPhysicalDirection.kRight));
  Down := Moved(Style.Top, Style.Bottom, Size.Height, Starts(TPhysicalDirection.kDown));
  Result := TLogicalOffset.Create(Along(Container.InlineStart), Along(Container.BlockStart));
end;

function ComputeRelativeOffsetForInline(Space: TConstraintSpace; Style: TComputedStyle): TLogicalOffset;
begin
  Result := ComputeRelativeOffsetForOofInInline(Space, Style);
  { under a line in the script is over it on the page for these modes }
  if Space.Mode.IsFlippedLines then
    Result.BlockOffset := -Result.BlockOffset;
end;

function ComputeRelativeOffsetForOofInInline(Space: TConstraintSpace; Style: TComputedStyle): TLogicalOffset;
begin
  Result := ComputeRelativeOffset(Style, Space.Mode, Space.AvailableSize);
  { lines are counted from the left, whatever the direction }
  if Space.Mode.IsRtl then
    Result.InlineOffset := -Result.InlineOffset;
end;

{ --- across the container's lines --- }

procedure SetOrthogonalFallbackInlineSize(ParentStyle: TComputedStyle; Child: TLayoutBox; ChildSpace: TConstraintSpace);
var
  Window: TPhysicalSize;
  Fallback, Size: TLayoutUnit;
  Border: TBoxStrut;
  Start, End_: TLength;
begin
  { the window is the limit, as a line needs some length }
  Window := InitialContainingBlockSize(Child);
  if ParentStyle.IsHorizontalWritingMode then
    Fallback := Window.Height
  else
    Fallback := Window.Width;
  { a height that the parent is given is better }
  Size := TLayoutUnit.Max;
  if ParentStyle.LogicalHeight.IsFixed then
    Size := LayoutUnit(ParentStyle.LogicalHeight.Pixels);
  if ParentStyle.LogicalMaxHeight.IsFixed then
    Size := MinUnit(Size, LayoutUnit(ParentStyle.LogicalMaxHeight.Pixels));
  if ParentStyle.LogicalMinHeight.IsFixed then
    Size := MaxUnit(Size, LayoutUnit(ParentStyle.LogicalMinHeight.Pixels));
  { less the borders and paddings of the parent, if they can be known }
  if ParentStyle.BoxSizingIsBorderBox then
  begin
    Start := ParentStyle.LogicalPadding(TLogicalDirection.kBlockStart);
    End_ := ParentStyle.LogicalPadding(TLogicalDirection.kBlockEnd);
    if not Start.IsFixed or not End_.IsFixed then
    begin
      ChildSpace.OrthogonalFallbackInlineSize := Fallback;
      Exit;
    end;
    Border := ComputeBordersForInline(ParentStyle);
    Size := (Size - (Border.BlockSum + LayoutUnit(Start.Pixels) + LayoutUnit(End_.Pixels))).ClampNegativeToZero;
  end;
  ChildSpace.OrthogonalFallbackInlineSize := MinUnit(Fallback, Size);
end;

procedure SetOrthogonalFallbackInlineSizeIfNeeded(ParentStyle: TComputedStyle; Child: TLayoutBox;
  ChildSpace: TConstraintSpace);
begin
  if not IsParallelWritingMode(ParentStyle.GetWritingMode, Child.Style.GetWritingMode) then
    SetOrthogonalFallbackInlineSize(ParentStyle, Child, ChildSpace);
end;

function ShouldBlockContainerChildStretchAutoInlineSize(Child: TLayoutBox): Boolean;
var
  Element: TElement;
begin
  if Child.IsReplaced or Child.IsTable then
    Exit(False);
  Element := Child.Element;
  { a control whose looks the page itself gives is a box like any other }
  Result := (Element = nil) or Child.IsPseudoElement or not IsFormControl(Element) or
    (Child.Style.EffectiveAppearance = TAppearance.kBaseSelect);
end;

{ True if it was moved down }
function AdjustToClearance(const ClearanceOffset: TLayoutUnit; var Offset: TBfcOffset): Boolean;
begin
  Result := ClearanceOffset > Offset.BlockOffset;
  if Result then
    Offset.BlockOffset := ClearanceOffset;
end;

end.
