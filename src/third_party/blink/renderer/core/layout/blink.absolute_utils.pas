{ blink.absolute_utils - how large a box with position: absolute is, and where in its containing block. After Chromium
  150's third_party/blink/renderer/core/layout/absolute_utils.*. Copyright 2016 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Everything here is seen with the writing mode of the box itself, not with that of its container.

  What is different here:
  - No anchors, and with them no position-area, position-try and align-self: anchor-center. }
unit blink.absolute_utils;
{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.layout_unit, blink.optional, blink.writing_mode, blink.computed_style, blink.layout_geometry,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.style_alignment;

type
  PLogicalSize = ^TLogicalSize;

  { what the two functions below find out: how far each edge is from that of the containing block, the size, and the
    margins }
  TOofDimensions = record
    Inset: TBoxStrut;
    Size: TLogicalSize;
    Margins: TBoxStrut;
  end;

  { no value for auto }
  TOofInsets = record
    InlineStart, InlineEnd, BlockStart, BlockEnd: TOptionalUnit;
  end;

  { align-self and justify-self, already turned to the lines of the box }
  TLogicalAlignment = record
    Inline_, Block: TSelfAlignment;
  end;

  { which side holds when there is room left }
  TInsetBias = (kStart, kEnd, kEqual);
  { no value: that kind of alignment has no say }
  TOptionalBias = TOptional<TInsetBias>;

  { one direction of a containing block without the insets }
  TInsetAxis = record
    { how much is taken off at each end. What is between is where the box may be }
    StartInset, EndInset: TLayoutUnit;
    { the first one: one of the two edges is not given, so margins that are auto are 0 }
    HasAutoInset, HasDefaultAlignmentOverflow: Boolean;
    Bias: TInsetBias;
    { SafeBias is for a box that is too large; DefaultBias is the side that a box grows away from }
    SafeBias, DefaultBias: TOptionalBias;
  end;

  { the containing block after top, right, bottom and left have been taken off it }
  TInsetModifiedContainingBlock = record
    AvailableSize: TLogicalSize;
    Inline_, Block: TInsetAxis;
    function InlineSize: TLayoutUnit;
    function BlockSize: TLayoutUnit;
    function Size: TLogicalSize;
  end;

{ Own is the mode of the box, Container that of the block around it }
function ComputeAlignment(Style: TComputedStyle; const Container, Own: TWritingDirectionMode): TLogicalAlignment;
{ percentages are of AvailableSize, which is seen with the writing mode of the box }
function ComputeOutOfFlowInsets(Style: TComputedStyle; const AvailableSize: TLogicalSize): TOofInsets;
{ StaticPosition is where the box would be if it were not placed, and is used where both edges are auto }
function ComputeInsetModifiedContainingBlock(Box: TLayoutBox; const AvailableSize: TLogicalSize;
  const Alignment: TLogicalAlignment; const Insets: TOofInsets; const StaticPosition: TLogicalStaticPosition;
  const Container, Own: TWritingDirectionMode): TInsetModifiedContainingBlock;
{ ReplacedSize: nil unless it is an image or the like }
procedure ComputeOofInlineDimensions(Box: TLayoutBox; Space: TConstraintSpace;
  const Imcb: TInsetModifiedContainingBlock; const BorderPadding: TBoxStrut; ReplacedSize: PLogicalSize;
  const ContainerInsets: TBoxStrut; InlineAutoBehavior, BlockAutoBehavior: TAutoSizeBehavior;
  const Container: TWritingDirectionMode; var Dimensions: TOofDimensions);
{ the result of a layout if there had to be one, otherwise nil }
function ComputeOofBlockDimensions(Box: TLayoutBox; Space: TConstraintSpace;
  const Imcb: TInsetModifiedContainingBlock; const BorderPadding: TBoxStrut; ReplacedSize: PLogicalSize;
  const ContainerInsets: TBoxStrut; BlockAutoBehavior: TAutoSizeBehavior; const Container: TWritingDirectionMode;
  var Dimensions: TOofDimensions): TLayoutResult;

implementation

uses
  blink.length, blink.length_functions, blink.css_value_keywords, blink.layout_style, blink.length_utils,
  blink.block_node;

type
  { one side of the box and the other }
  TSides = record
    StartSide, EndSide: TLayoutUnit;
  end;

{ do the lines or blocks of Mode begin there? }
function IsStartSide(Side: TPhysicalDirection; const Mode: TWritingDirectionMode): Boolean;
begin
  Result := (Side = Mode.InlineStart) or (Side = Mode.BlockStart);
end;

function BiasOfSide(Side: TPhysicalDirection; const Mode: TWritingDirectionMode): TInsetBias;
begin
  if IsStartSide(Side, Mode) then
    Result := TInsetBias.kStart
  else
    Result := TInsetBias.kEnd;
end;

{ TInsetModifiedContainingBlock }

{ it may be less than 0 while the insets are being worked out }
function TInsetModifiedContainingBlock.InlineSize: TLayoutUnit;
begin
  Result := AvailableSize.InlineSize - Inline_.StartInset - Inline_.EndInset;
end;

function TInsetModifiedContainingBlock.BlockSize: TLayoutUnit;
begin
  Result := AvailableSize.BlockSize - Block.StartInset - Block.EndInset;
end;

function TInsetModifiedContainingBlock.Size: TLogicalSize;
begin
  Result := TLogicalSize.Create(InlineSize, BlockSize);
end;

{ --- where the box holds }

{ fills in those of the biases that come from align-self or justify-self }
procedure ResolveAlignment(const Alignment: TSelfAlignment; const Container, Own: TWritingDirectionMode;
  IsJustifyAxis: Boolean; out Bias, DefaultBias: TInsetBias; out SafeBias: TOptionalBias;
  out HasDefaultOverflow: Boolean);
var
  StartBias, EndBias: TInsetBias;
begin
  { where the container begins and ends in this direction, as the box itself sees it }
  if IsJustifyAxis then
  begin
    StartBias := BiasOfSide(Container.InlineStart, Own);
    EndBias := BiasOfSide(Container.InlineEnd, Own);
  end
  else
  begin
    StartBias := BiasOfSide(Container.BlockStart, Own);
    EndBias := BiasOfSide(Container.BlockEnd, Own);
  end;
  { without another word the box holds where the container begins }
  DefaultBias := StartBias;
  SafeBias.Reset;
  { "safe" keeps the beginning in sight if the box is too large }
  if Alignment.Overflow = TOverflowAlignment.kSafe then
    SafeBias := StartBias;
  { neither safe nor unsafe is written, but there is an alignment: then a box that is too large is moved as little as
    possible }
  HasDefaultOverflow := (Alignment.Overflow = TOverflowAlignment.kDefault) and
    (Alignment.Position <> TItemPosition.kNormal);
  Bias := StartBias;
  case Alignment.Position of
    TItemPosition.kCenter: Bias := TInsetBias.kEqual;
    TItemPosition.kEnd, TItemPosition.kFlexEnd, TItemPosition.kLastBaseline: Bias := EndBias;
    TItemPosition.kSelfStart: Bias := TInsetBias.kStart;
    TItemPosition.kSelfEnd: Bias := TInsetBias.kEnd;
    TItemPosition.kLeft, TItemPosition.kRight:
      { of the line. Lines that run upwards or downwards begin or end there }
      if (Alignment.Position = TItemPosition.kLeft) = Container.IsLtr then
        Bias := BiasOfSide(Container.InlineStart, Own)
      else
        Bias := BiasOfSide(Container.InlineEnd, Own);
  end;
end;

{ takes Amount off on the sides that the box does not hold to. In the middle each side gets half }
procedure ResizeInOneAxis(Bias: TInsetBias; const Amount: TLayoutUnit; var StartInset, EndInset: TLayoutUnit);
begin
  case Bias of
    TInsetBias.kStart: EndInset := EndInset + Amount;
    TInsetBias.kEnd: StartInset := StartInset + Amount;
    TInsetBias.kEqual:
      begin
        StartInset := StartInset + Amount / 2;
        EndInset := EndInset + Amount / 2;
      end;
  end;
end;

{ AltSafeBias: that of the other direction }
procedure ComputeAxis(const Available: TLayoutUnit; const InsetStart, InsetEnd: TOptionalUnit;
  IsStaticAlignmentParallel: Boolean; const StaticOffset: TLayoutUnit;
  StaticBias, AlignmentBias, ADefaultBias: TInsetBias; const ASafeBias, AltSafeBias: TOptionalBias;
  var Axis: TInsetAxis);
var
  HalfSize: TLayoutUnit;
begin
  Axis.HasAutoInset := not InsetStart.HasValue or not InsetEnd.HasValue;
  Axis.StartInset := InsetStart.ValueOr(LayoutUnit(0));
  Axis.EndInset := InsetEnd.ValueOr(LayoutUnit(0));
  { neither edge is given }
  if not InsetStart.HasValue and not InsetEnd.HasValue then
  begin
    { it stays where it would be without position: absolute }
    case StaticBias of
      TInsetBias.kStart: Axis.StartInset := StaticOffset;
      TInsetBias.kEnd: Axis.EndInset := Available - StaticOffset;
      TInsetBias.kEqual:
        begin
          { as far as it can go to both sides and still have the point in the middle }
          HalfSize := MinUnit(StaticOffset, Available - StaticOffset);
          Axis.StartInset := StaticOffset - HalfSize;
          Axis.EndInset := Available - StaticOffset - HalfSize;
        end;
    end;
    Axis.Bias := StaticBias;
    { the point comes from the other direction if the box has been turned }
    if IsStaticAlignmentParallel then
      Axis.SafeBias := ASafeBias
    else
      Axis.SafeBias := AltSafeBias;
  end
  { one edge is given: the box holds to that one }
  else if not InsetEnd.HasValue then
    Axis.Bias := TInsetBias.kStart
  else if not InsetStart.HasValue then
    Axis.Bias := TInsetBias.kEnd
  else
  begin
    { both edges are given, so now the alignment counts }
    Axis.Bias := AlignmentBias;
    Axis.SafeBias := ASafeBias;
    Axis.DefaultBias := ADefaultBias;
  end;
end;

function ComputeAlignment(Style: TComputedStyle; const Container, Own: TWritingDirectionMode): TLogicalAlignment;
var
  Align, Justify: TSelfAlignment;
begin
  Align := ResolvedAlignSelf(Style, TItemPosition.kNormal, nil);
  Justify := ResolvedJustifySelf(Style, TItemPosition.kNormal, nil);
  { lines run the same way: justify-self is along them. Otherwise the two change places }
  if IsParallelWritingMode(Container.WritingMode, Own.WritingMode) then
  begin
    Result.Inline_ := Justify;
    Result.Block := Align;
  end
  else
  begin
    Result.Inline_ := Align;
    Result.Block := Justify;
  end;
end;

function ComputeOutOfFlowInsets(Style: TComputedStyle; const AvailableSize: TLogicalSize): TOofInsets;
var
  Mode: TWritingDirectionMode;

  { one of top, right, bottom and left. No value for auto }
  function Resolve(Side: TPhysicalDirection; const Available: TLayoutUnit): TOptionalUnit;
  var
    Inset: TLength;
  begin
    case Side of
      TPhysicalDirection.kUp: Inset := Style.Top;
      TPhysicalDirection.kRight: Inset := Style.Right;
      TPhysicalDirection.kDown: Inset := Style.Bottom;
    else
      Inset := Style.Left;
    end;
    if Inset.IsAuto then
      Result := TOptionalUnit.None
    else
      Result := MinimumValueForLength(Inset, Available);
  end;

begin
  Mode := Style.GetWritingDirection;
  Result.InlineStart := Resolve(Mode.InlineStart, AvailableSize.InlineSize);
  Result.InlineEnd := Resolve(Mode.InlineEnd, AvailableSize.InlineSize);
  Result.BlockStart := Resolve(Mode.BlockStart, AvailableSize.BlockSize);
  Result.BlockEnd := Resolve(Mode.BlockEnd, AvailableSize.BlockSize);
end;

function ComputeInsetModifiedContainingBlock(Box: TLayoutBox; const AvailableSize: TLogicalSize;
  const Alignment: TLogicalAlignment; const Insets: TOofInsets; const StaticPosition: TLogicalStaticPosition;
  const Container, Own: TWritingDirectionMode): TInsetModifiedContainingBlock;
const
  { the edge of the static position is the side that the box holds to }
  kInlineBias: array[TInlineEdge] of TInsetBias = (TInsetBias.kStart, TInsetBias.kEqual, TInsetBias.kEnd);
  kBlockBias: array[TBlockEdge] of TInsetBias = (TInsetBias.kStart, TInsetBias.kEqual, TInsetBias.kEnd);
var
  IsParallel, IsStaticParallel: Boolean;
  InlineBias, InlineDefault, BlockBias, BlockDefault: TInsetBias;
  InlineSafe, BlockSafe: TOptionalBias;

  { gives back room, on the side that the box does not hold to }
  procedure Resize(var Axis: TInsetAxis; const Amount: TLayoutUnit);
  begin
    ResizeInOneAxis(Axis.DefaultBias.ValueOr(Axis.Bias), Amount, Axis.StartInset, Axis.EndInset);
  end;

begin
  Result := Default(TInsetModifiedContainingBlock);
  Result.AvailableSize := AvailableSize;
  IsParallel := IsParallelWritingMode(Container.WritingMode, Own.WritingMode);
  { the alignments are worked out first, since each direction may need the safe side of the other }
  ResolveAlignment(Alignment.Inline_, Container, Own, IsParallel, InlineBias, InlineDefault, InlineSafe,
    Result.Inline_.HasDefaultAlignmentOverflow);
  ResolveAlignment(Alignment.Block, Container, Own, not IsParallel, BlockBias, BlockDefault, BlockSafe,
    Result.Block.HasDefaultAlignmentOverflow);
  IsStaticParallel := StaticPosition.AlignSelfDirection = TLogicalAlignmentDirection.kBlock;
  ComputeAxis(AvailableSize.InlineSize, Insets.InlineStart, Insets.InlineEnd, IsStaticParallel,
    StaticPosition.Offset.InlineOffset, kInlineBias[StaticPosition.InlineEdge], InlineBias, InlineDefault, InlineSafe,
    BlockSafe, Result.Inline_);
  ComputeAxis(AvailableSize.BlockSize, Insets.BlockStart, Insets.BlockEnd, IsStaticParallel,
    StaticPosition.Offset.BlockOffset, kBlockBias[StaticPosition.BlockEdge], BlockBias, BlockDefault, BlockSafe,
    InlineSafe, Result.Block);

  { the edges have passed each other: then the room is 0, and not less }
  if Result.InlineSize < 0 then
    Resize(Result.Inline_, Result.InlineSize);
  if Result.BlockSize < 0 then
    Resize(Result.Block, Result.BlockSize);
  { a table may not get more room than there is }
  if Box.IsTable then
  begin
    if Result.InlineSize > AvailableSize.InlineSize then
      Resize(Result.Inline_, Result.InlineSize - AvailableSize.InlineSize);
    if Result.BlockSize > AvailableSize.BlockSize then
      Resize(Result.Block, Result.BlockSize - AvailableSize.BlockSize);
  end;
end;

{ --- margins, and with them the place }

function MarginOn(Side: TPhysicalDirection; Style: TComputedStyle): TLength;
begin
  case Side of
    TPhysicalDirection.kUp: Result := Style.MarginTop;
    TPhysicalDirection.kRight: Result := Style.MarginRight;
    TPhysicalDirection.kDown: Result := Style.MarginBottom;
  else
    Result := Style.MarginLeft;
  end;
end;

{ False if no margin is auto, or none of them counts as such }
function ComputeAutoMargins(const PercentageSize, ImcbSize: TLayoutUnit; const StartLength, EndLength: TLength;
  const Size: TLayoutUnit; HasAutoInset, IsStartDominant, IsBlockDirection: Boolean; out Margins: TSides): Boolean;
var
  FreeSpace: TLayoutUnit;
begin
  Margins := Default(TSides);
  { margins that are not auto are simply taken }
  if not StartLength.IsAuto then
    Margins.StartSide := MinimumValueForLength(StartLength, PercentageSize);
  if not EndLength.IsAuto then
    Margins.EndSide := MinimumValueForLength(EndLength, PercentageSize);
  { without both edges there is nothing to share out }
  if HasAutoInset or not (StartLength.IsAuto or EndLength.IsAuto) then
    Exit(False);
  Result := True;
  FreeSpace := ImcbSize - Size - Margins.StartSide - Margins.EndSide;
  { only one is auto: it gets all that is left }
  if not EndLength.IsAuto then
    Margins.StartSide := FreeSpace
  else if not StartLength.IsAuto then
    Margins.EndSide := FreeSpace
  { both are auto: they share it, so the box is in the middle }
  else if (FreeSpace > 0) or IsBlockDirection then
  begin
    Margins.StartSide := FreeSpace / 2;
    Margins.EndSide := FreeSpace - Margins.StartSide;
  end
  else if IsStartDominant then
    { too large: it sticks out at the end }
    Margins.EndSide := FreeSpace
  else
    Margins.StartSide := FreeSpace;
end;

function ComputeInsets(const Available, ContainerStart, ContainerEnd: TLayoutUnit; const Axis: TInsetAxis;
  const Margins: TSides; const Size: TLayoutUnit): TSides;
var
  MarginBoxSize, FreeSpace: TLayoutUnit;
  Bias: TInsetBias;
  IsSafe, FitsIn: Boolean;

  { moves the box so that its start is not outside of what is allowed }
  procedure AdjustStart;
  var
    SafeStart: TLayoutUnit;
  begin
    { a box that does not fit may use the borders of the container too }
    SafeStart := Axis.StartInset;
    if not FitsIn then
      SafeStart := MinUnit(SafeStart, -ContainerStart);
    if Result.StartSide < SafeStart then
    begin
      Result.EndSide := Result.EndSide + (Result.StartSide - SafeStart);
      Result.StartSide := SafeStart;
    end;
  end;

  { the same for its end }
  procedure AdjustEnd;
  var
    SafeEnd: TLayoutUnit;
  begin
    SafeEnd := Axis.EndInset;
    if not FitsIn then
      SafeEnd := MinUnit(SafeEnd, -ContainerEnd);
    if Result.EndSide < SafeEnd then
    begin
      Result.StartSide := Result.StartSide + (Result.EndSide - SafeEnd);
      Result.EndSide := SafeEnd;
    end;
  end;

begin
  MarginBoxSize := Margins.StartSide + Size + Margins.EndSide;
  { begins with the room between the insets, and takes from it what the box does not need }
  Result.StartSide := Axis.StartInset;
  Result.EndSide := Axis.EndInset;
  FreeSpace := Available - Result.StartSide - Result.EndSide - MarginBoxSize;
  Bias := Axis.Bias;
  { the safe side counts only if there is too little room }
  IsSafe := Axis.SafeBias.HasValue and (FreeSpace < 0);
  if IsSafe then
  begin
    FreeSpace := LayoutUnit(0);
    Bias := Axis.SafeBias.Value;
  end;
  ResizeInOneAxis(Bias, FreeSpace, Result.StartSide, Result.EndSide);

  { the box has to stay within its container, as far as it can }
  if Axis.HasDefaultAlignmentOverflow and Axis.DefaultBias.HasValue and not IsSafe then
  begin
    FitsIn := MarginBoxSize <= Available - Axis.StartInset - Axis.EndInset;
    { the side that matters more is put right last, so that it wins }
    if Axis.DefaultBias.Value = TInsetBias.kStart then
    begin
      AdjustEnd;
      AdjustStart;
    end
    else
    begin
      AdjustStart;
      AdjustEnd;
    end;
  end;
  { the insets are of the margin box so far. From here on they are of the border box }
  Result.StartSide := Result.StartSide + Margins.StartSide;
  Result.EndSide := Result.EndSide + Margins.EndSide;
end;

function ComputeAxisInsets(const Available, PercentageSize, ContainerStart, ContainerEnd: TLayoutUnit;
  const Axis: TInsetAxis; const StartLength, EndLength: TLength; const Size: TLayoutUnit;
  IsStartDominant, IsBlockDirection: Boolean; out Margins: TSides): TSides;
begin
  { margins that are auto take what is left, and the alignment has nothing to do then }
  if ComputeAutoMargins(PercentageSize, Available - Axis.StartInset - Axis.EndInset, StartLength, EndLength, Size,
    Axis.HasAutoInset, IsStartDominant, IsBlockDirection, Margins) then
  begin
    Result.StartSide := Axis.StartInset + Margins.StartSide;
    Result.EndSide := Axis.EndInset + Margins.EndSide;
  end
  else
    Result := ComputeInsets(Available, ContainerStart, ContainerEnd, Axis, Margins, Size);
end;

{ --- sizes }

{ the height is not known yet when the width is worked out }
function UnknownBlockSize(SizeType: TSizeType): TLayoutUnit;
begin
  Result := kIndefiniteSize;
end;

procedure ComputeOofInlineDimensions(Box: TLayoutBox; Space: TConstraintSpace;
  const Imcb: TInsetModifiedContainingBlock; const BorderPadding: TBoxStrut; ReplacedSize: PLogicalSize;
  const ContainerInsets: TBoxStrut; InlineAutoBehavior, BlockAutoBehavior: TAutoSizeBehavior;
  const Container: TWritingDirectionMode; var Dimensions: TOofDimensions);
var
  Style: TComputedStyle;
  Own: TWritingDirectionMode;
  Margins, Insets: TSides;

  { the widths that the content asks for, in the room that is left }
  function Sizes(SizeType: TSizeType): TMinMaxSizesResult;
  var
    ContentSpace: TConstraintSpace;
  begin
    ContentSpace := TConstraintSpace.Create(Own.WritingMode, Own, True);
    ContentSpace.SetAvailableSize(Imcb.Size);
    ContentSpace.SetPercentageSize(Space.PercentageSize);
    ContentSpace.SetBlockAutoBehavior(BlockAutoBehavior);
    Result := ComputeMinMaxSizes(Box, Own.WritingMode, SizeType, ContentSpace);
  end;

  { is the height known, so that the width can follow from aspect-ratio? }
  function MayApplyAspectRatio: Boolean;
  var
    AutoLength: TAutoLength;
  begin
    if Style.AspectRatioType = TAspectRatioType.kAuto then
      Exit(False);
    if BlockAutoBehavior = TAutoSizeBehavior.kFitContent then
      AutoLength := TAutoLength.kFitContent
    else
      AutoLength := TAutoLength.kStretch;
    Result := ResolveMainBlockLength(Space, Style, BorderPadding, UnknownBlockSize, Style.LogicalHeight, AutoLength,
      Imcb.BlockSize) <> kIndefiniteSize;
  end;

  function InlineSize: TLayoutUnit;
  var
    AutoLength, AutoMinLength: TAutoLength;
    HasRatio: Boolean;
    MainSize: TLayoutUnit;
    OverflowInline: TCSSValueID;
  begin
    { as wide as the room, unless something below says otherwise }
    AutoLength := TAutoLength.kStretch;
    AutoMinLength := TAutoLength.kAuto;
    HasRatio := False;
    case InlineAutoBehavior of
      TAutoSizeBehavior.kFitContent:
        begin
          { one edge is not given, or an alignment is: only as wide as the content needs }
          AutoLength := TAutoLength.kFitContent;
          HasRatio := MayApplyAspectRatio;
        end;
      TAutoSizeBehavior.kStretchImplicit:
        { a height and a ratio give the width, so there is nothing to stretch }
        if (not Style.LogicalHeight.HasAuto or (BlockAutoBehavior = TAutoSizeBehavior.kStretchExplicit)) and
          MayApplyAspectRatio then
        begin
          AutoLength := TAutoLength.kFitContent;
          HasRatio := True;
        end;
    end;
    if Own.IsHorizontal then
      OverflowInline := Style.OverflowX
    else
      OverflowInline := Style.OverflowY;
    { a width from a ratio is still not less than the content needs }
    if HasRatio and (OverflowInline = TCSSValueID.kVisible) then
      AutoMinLength := TAutoLength.kMinIntrinsic;
    MainSize := ResolveMainInlineLength(Space, Style, BorderPadding, Sizes, Style.LogicalWidth, AutoLength,
      Imcb.InlineSize);
    { min-width and max-width have the last word }
    Result := ComputeMinMaxInlineSizes(Space, Box, BorderPadding, AutoMinLength, Sizes, False,
      TFitContentMode.kNormal, Imcb.InlineSize).ClampSizeToMinAndMax(MainSize);
  end;

begin
  Style := Box.Style;
  Own := Style.GetWritingDirection;
  { an image has been measured before }
  if ReplacedSize <> nil then
    Dimensions.Size.InlineSize := ReplacedSize^.InlineSize
  else
    Dimensions.Size.InlineSize := InlineSize;
  { the width is known now, so the margins and the place can be found }
  Insets := ComputeAxisInsets(Space.AvailableSize.InlineSize, Space.MarginPaddingPercentageSize.InlineSize,
    ContainerInsets.InlineStart, ContainerInsets.InlineEnd, Imcb.Inline_, MarginOn(Own.InlineStart, Style),
    MarginOn(Own.InlineEnd, Style), Dimensions.Size.InlineSize, IsStartSide(Own.InlineStart, Container),
    not IsParallelWritingMode(Container.WritingMode, Own.WritingMode), Margins);
  Dimensions.Margins.InlineStart := Margins.StartSide;
  Dimensions.Margins.InlineEnd := Margins.EndSide;
  Dimensions.Inset.InlineStart := Insets.StartSide;
  Dimensions.Inset.InlineEnd := Insets.EndSide;
end;

{ a table, or a height of the content: only a layout can tell }
function CanComputeBlockSizeWithoutLayout(Box: TLayoutBox; BlockAutoBehavior: TAutoSizeBehavior): Boolean;
var
  Style: TComputedStyle;
begin
  Style := Box.Style;
  if Box.IsTable or Style.LogicalHeight.HasContentOrIntrinsic or Style.LogicalMinHeight.HasContentOrIntrinsic or
    Style.LogicalMaxHeight.HasContentOrIntrinsic then
    Exit(False);
  if not Style.LogicalHeight.HasAuto then
    Exit(True);
  case BlockAutoBehavior of
    TAutoSizeBehavior.kFitContent: Result := False;
    TAutoSizeBehavior.kStretchExplicit: Result := True;
  else
    Result := Style.AspectRatioType = TAspectRatioType.kAuto;
  end;
end;

function ComputeOofBlockDimensions(Box: TLayoutBox; Space: TConstraintSpace;
  const Imcb: TInsetModifiedContainingBlock; const BorderPadding: TBoxStrut; ReplacedSize: PLogicalSize;
  const ContainerInsets: TBoxStrut; BlockAutoBehavior: TAutoSizeBehavior; const Container: TWritingDirectionMode;
  var Dimensions: TOofDimensions): TLayoutResult;
var
  Style: TComputedStyle;
  Own: TWritingDirectionMode;
  ChildSpace: TConstraintSpace;
  MainSize: TLayoutUnit;
  Margins, Insets: TSides;
begin
  Result := nil;
  Style := Box.Style;
  Own := Style.GetWritingDirection;
  if ReplacedSize <> nil then
    Dimensions.Size.BlockSize := ReplacedSize^.BlockSize
  { it follows from the style and the room alone }
  else if CanComputeBlockSizeWithoutLayout(Box, BlockAutoBehavior) then
  begin
    MainSize := ResolveMainBlockLength(Space, Style, BorderPadding, UnknownBlockSize, Style.LogicalHeight,
      TAutoLength.kStretch,
      Imcb.BlockSize);
    Dimensions.Size.BlockSize := ComputeInitialMinMaxBlockSizes(Space, Box, BorderPadding,
      Imcb.BlockSize).ClampSizeToMinAndMax(MainSize);
  end
  else
  begin
    { the box has to be laid out to know its height. The width is fixed by now }
    ChildSpace := TConstraintSpace.Create(Own.WritingMode, Own, True);
    ChildSpace.SetAvailableSize(TLogicalSize.Create(Dimensions.Size.InlineSize, Imcb.BlockSize));
    ChildSpace.SetIsFixedInlineSize(True);
    ChildSpace.SetPercentageSize(Space.PercentageSize);
    ChildSpace.IsHiddenForPaint := Space.IsHiddenForPaint;
    ChildSpace.SetBlockAutoBehavior(BlockAutoBehavior);
    Result := LayoutBlockNode(Box, ChildSpace);
    Dimensions.Size.BlockSize := Result.Fragment.LogicalSize(Own).BlockSize;
  end;
  { percentages in margins above and below are of the width too }
  Insets := ComputeAxisInsets(Space.AvailableSize.BlockSize, Space.MarginPaddingPercentageSize.InlineSize,
    ContainerInsets.BlockStart, ContainerInsets.BlockEnd, Imcb.Block, MarginOn(Own.BlockStart, Style),
      MarginOn(Own.BlockEnd, Style),
    Dimensions.Size.BlockSize, IsStartSide(Own.BlockStart, Container),
    IsParallelWritingMode(Container.WritingMode, Own.WritingMode), Margins);
  Dimensions.Margins.BlockStart := Margins.StartSide;
  Dimensions.Margins.BlockEnd := Margins.EndSide;
  Dimensions.Inset.BlockStart := Insets.StartSide;
  Dimensions.Inset.BlockEnd := Insets.EndSide;
end;

end.
