{ blink.layout_style - what layout asks of a style. After core/style/computed_style.h, computed_style.cc and
  computed_style_constants.h of Blink, Chromium 150.0.7871.323. Copyright (C) 2003-2008, 2010, 2011 Apple Inc. and
  others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - It is a helper of TComputedStyle, which itself only knows the values.
  - There are no animations, offset paths or anchors. }
unit blink.layout_style;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.layout_unit, blink.length, blink.css_value_keywords, blink.css_property_names, blink.css_value,
  blink.text_direction, blink.writing_mode, blink.layout_geometry, blink.exclusion_space, blink.font_metrics,
  blink.font, blink.css_length_resolver, blink.computed_style;

type
  TContainment = (kInlineSize, kBlockSize, kStyle, kLayout, kPaint);
  TContainments = set of TContainment;
  { kAuto too if the ratio is of no use, such as 0 / 1 }
  TAspectRatioType = (kAuto, kAutoAndRatio, kRatio);

  TLayoutStyle = class helper for TComputedStyle
    function GetWritingMode: TWritingMode;
    function GetDirection: TTextDirection;
    function GetWritingDirection: TWritingDirectionMode;

    { --- the kind of box }
    function IsDisplayInline: Boolean;
    function IsDisplayListItem_: Boolean;
    { -webkit-box }
    function IsDeprecatedFlexbox: Boolean;
    function IsDisplayFlex: Boolean;
    function IsDisplayGrid: Boolean;
    function IsDisplayTable: Boolean;
    { an inline that is laid out as one piece }
    function IsAtomicInline: Boolean;

    { --- what is drawn around the content }
    function HasBackground: Boolean;
    function HasBackgroundImage: Boolean;
    { 0 where no line is drawn }
    function UsedBorderWidths: TPhysicalBoxStrut;
    function HasBorder: Boolean;
    function HasBorderDecoration: Boolean;
    function HasBoxDecorationBackground: Boolean;
    function HasOutline: Boolean;
    function MayHavePadding: Boolean;
    function MayHaveMargin: Boolean;

    { --- containment, overflow and stacking }
    function Containments: TContainments;
    function ContainsPaint: Boolean;
    function ContainsLayout: Boolean;
    function ContainsStyle: Boolean;
    { in both directions }
    function ContainsSize: Boolean;
    function ContainsInlineSize: Boolean;
    function ContainsBlockSize: Boolean;
    { container-type: size or inline-size }
    function IsSizeContainer: Boolean;
    function IsOverflowVisibleAlongBothAxes: Boolean;
    function IsScrollContainer: Boolean;
    function IsOverflowVisibleOrClip: Boolean;
    function HasWillChange(const Name: UnicodeString): Boolean;
    function HasTransform: Boolean;
    function HasTransformRelatedProperty: Boolean;
    function HasFilter: Boolean;
    function HasBackdropFilter: Boolean;

    { --- sizes in the direction of the lines and across it }
    function LogicalWidth: TLength;
    function LogicalHeight: TLength;
    function LogicalMinWidth: TLength;
    function LogicalMinHeight: TLength;
    function LogicalMaxWidth: TLength;
    function LogicalMaxHeight: TLength;
    function BoxSizingIsBorderBox: Boolean;
    function AspectRatioType: TAspectRatioType;
    { width to height, only if it is not kAuto }
    function LayoutAspectRatio: TPhysicalSize;
    function LogicalAspectRatio: TLogicalSize;
    { with auto the ratio is that of the content }
    function RatioIsOfBorderBox: Boolean;
    { of contain-intrinsic-width and -height. kIndefiniteSize if they say nothing }
    function ContainIntrinsicSize(Inline_: Boolean): TLayoutUnit;
    { the sides are those of a container with that mode }
    function MarginsFor(const Mode: TWritingDirectionMode; Side: TLogicalDirection): TLength;
    { in the same way for padding, and for this style's own mode }
    function LogicalPadding(Side: TLogicalDirection): TLength;
    function HasMarginBlockStartQuirk: Boolean;
    function HasMarginBlockEndQuirk: Boolean;
    { overflow in the direction of the blocks, and along the lines }
    function OverflowBlockDirection: TCSSValueID;
    function OverflowInlineDirection: TCSSValueID;
    { what lines are aligned to }
    function GetFontBaseline: TFontBaseline;
    { position: relative, but not sticky }
    function IsRelative: Boolean;

    { --- lines }
    function ShouldPreserveWhiteSpaces: Boolean;
    function ShouldCollapseWhiteSpaces: Boolean;
    function ShouldPreserveBreaks: Boolean;
    function ShouldCollapseBreaks: Boolean;
    { white-space-collapse: break-spaces }
    function ShouldBreakSpaces: Boolean;
    function ShouldWrapLine: Boolean;
    function ShouldBreakOnlyAfterWhiteSpace: Boolean;
    function NeedsTrailingSpace: Boolean;
    function ShouldBreakWords: Boolean;
    function IsCollapsibleWhiteSpace(C: WideChar): Boolean;
    function ComputedLineHeight(InFont: TFont = nil): TLayoutUnit;
    function TextIndentLength: TLength;
    function GetTabSize: TTabSize;
    { text-indent: hanging, each-line }
    function HasTextIndentWord(Word: TCSSValueID): Boolean;
    { it has a number of lines after which text ends }
    function HasLineClamp: Boolean;
    function HyphenString: UnicodeString;
    function HasTextTransform(Word: TCSSValueID): Boolean;

    { --- flex containers, with -webkit-box }
    function IsColumnFlexbox: Boolean;
    { from the end on }
    function IsReverseFlexbox: Boolean;
    function IsWrapReverseFlexbox: Boolean;
    function IsMultiLineFlexbox: Boolean;
    { with flex-wrap: balance how many lines there are at least. 0 without it }
    function BalancedFlexLineCount: LongInt;
    { of a box in ParentStyle's box }
    function FlexGrowIn(ParentStyle: TComputedStyle): Single;
    function FlexShrinkIn(ParentStyle: TComputedStyle): Single;
    { 0 for normal }
    function UsedRowGap(const PercentageSize: TLayoutUnit): TLayoutUnit;
    function UsedColumnGap(const PercentageSize: TLayoutUnit): TLayoutUnit;

    { --- tables, lists and floats }
    { its first row says how wide columns are }
    function IsFixedTableLayout: Boolean;
    function TableBorderSpacing: TLogicalSize;
    { with a picture in place of a disc or a number }
    function GeneratesMarkerImage: Boolean;
    { which side, and past which floats, for the direction of the container }
    function FloatType(ContainerDirection: TTextDirection): TFloatType;
    function ClearType(ContainerDirection: TTextDirection): TClearType;

    function IsWord(ID: TCSSPropertyID; Word: TCSSValueID): Boolean;
    { all that is inherited is the same }
    function InheritedEqual(Other: TComputedStyle): Boolean;
  end;

function IsWordValue(Value: TCSSValue; Word: TCSSValueID): Boolean;
{ or one of a list }
function HasWord(Value: TCSSValue; Word: TCSSValueID): Boolean;
{ for computed values, which are in pixels before zoom. It is shared, and nobody has to free it }
function PixelResolver(Zoom: Single): TCSSLengthResolver;
{ of a computed value, which is in pixels or per cent }
function ComputedLength(Value: TCSSValue; Zoom: Single = 1): TLength;

function HasMask(Style: TComputedStyle): Boolean;
function HasClipPath(Style: TComputedStyle): Boolean;
function HasReflection(Style: TComputedStyle): Boolean;
{ one that also makes a stacking context }
function HasStackingGroupingProperty(Style: TComputedStyle): Boolean;
{ what is in such a one is flattened first }
function HasGroupingProperty(Style: TComputedStyle): Boolean;

implementation

uses
  gfx.geometry, blink.css_primitive_value, blink.color, blink.style_color,
  blink.computed_style_constants, blink.length_functions, blink.simple_font_data;

type
  Kw = TCSSValueID;

  { computed values are in pixels already }
  TPixelResolver = class(TCSSLengthResolver)
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  end;

function TPixelResolver.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
begin
  Result := 0;
end;

function TPixelResolver.ViewportWidth(Kind: TViewportKind): Double;
begin
  Result := 0;
end;

function TPixelResolver.ViewportHeight(Kind: TViewportKind): Double;
begin
  Result := 0;
end;

function TPixelResolver.ContainerWidth: Double;
begin
  Result := 0;
end;

function TPixelResolver.ContainerHeight: Double;
begin
  Result := 0;
end;

function TPixelResolver.IsHorizontalWritingMode: Boolean;
begin
  Result := True;
end;

var
  { the last few that were asked for: a page rarely has more than one zoom }
  PixelResolvers: array[0..7] of TCSSLengthResolver;
  NextPixelResolver: LongInt;

function PixelResolver(Zoom: Single): TCSSLengthResolver;
var
  I: LongInt;
begin
  for I := 0 to High(PixelResolvers) do
    if (PixelResolvers[I] <> nil) and (PixelResolvers[I].Zoom = Zoom) then
      Exit(PixelResolvers[I]);
  Result := TPixelResolver.Create(Zoom);
  PixelResolvers[NextPixelResolver].Free;
  PixelResolvers[NextPixelResolver] := Result;
  { The oldest one makes room. }
  NextPixelResolver := (NextPixelResolver + 1) and High(PixelResolvers);
end;

{ The length in a computed value, for layout. It can still have a part in per cent. }
function ComputedLength(Value: TCSSValue; Zoom: Single): TLength;
begin
  Result := TCSSPrimitiveValue(Value).ConvertToLength(PixelResolver(Zoom));
end;

{ Is it this keyword? }
function IsWordValue(Value: TCSSValue; Word: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = Word);
end;

{ none, or a list in which there is nothing else }
function IsNone(Value: TCSSValue): Boolean;
var I: SizeInt;
begin
  if Value = nil then Exit(True);
  if Value.ClassType <> TCSSValueList then Exit(IsWordValue(Value, Kw.kNone));
  for I := 0 to TCSSValueList(Value).Count - 1 do
    if not IsWordValue(TCSSValueList(Value)[I], Kw.kNone) then Exit(False);
  Result := True;
end;

{ Is it this keyword, or a list with it? }
function HasWord(Value: TCSSValue; Word: TCSSValueID): Boolean;
var I: SizeInt;
begin
  Result := IsWordValue(Value, Word);
  if not Result and (Value is TCSSValueList) then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      if IsWordValue(TCSSValueList(Value)[I], Word) then Exit(True);
end;

{ TLayoutStyle }

function TLayoutStyle.IsWord(ID: TCSSPropertyID; Word: TCSSValueID): Boolean;
begin
  Result := IsWordValue(Value(ID), Word);
end;

function TLayoutStyle.GetWritingMode: TWritingMode;
begin
  case WritingMode of
    Kw.kVerticalRl: Result := TWritingMode.kVerticalRl;
    Kw.kVerticalLr: Result := TWritingMode.kVerticalLr;
    Kw.kSidewaysRl: Result := TWritingMode.kSidewaysRl;
    Kw.kSidewaysLr: Result := TWritingMode.kSidewaysLr;
  else Result := TWritingMode.kHorizontalTb;
  end;
end;

function TLayoutStyle.GetDirection: TTextDirection;
begin
  if Direction = Kw.kRtl then Result := TTextDirection.kRtl else Result := TTextDirection.kLtr;
end;

function TLayoutStyle.GetWritingDirection: TWritingDirectionMode;
begin
  Result.WritingMode := GetWritingMode;
  Result.Direction := GetDirection;
end;

{ --- the kind of box }

function TLayoutStyle.IsDisplayInline: Boolean;
begin
  Result := IsDisplayInlineType(Display);
end;

function TLayoutStyle.IsDisplayListItem_: Boolean;
begin
  Result := IsDisplayListItem(Display);
end;

function TLayoutStyle.IsDeprecatedFlexbox: Boolean;
begin
  Result := Display in [TDisplay.kWebkitBox, TDisplay.kWebkitInlineBox];
end;

function TLayoutStyle.IsDisplayFlex: Boolean;
begin
  Result := Display in [TDisplay.kFlex, TDisplay.kInlineFlex];
end;

function TLayoutStyle.IsDisplayGrid: Boolean;
begin
  Result := Display in [TDisplay.kGrid, TDisplay.kInlineGrid];
end;

function TLayoutStyle.IsDisplayTable: Boolean;
begin
  Result := Display in [TDisplay.kTable, TDisplay.kInlineTable];
end;

{ Boxes that stand in a line of text like a single large letter. }
function TLayoutStyle.IsAtomicInline: Boolean;
begin
  Result := Display in [TDisplay.kInlineBlock, TDisplay.kInlineTable, TDisplay.kWebkitInlineBox,
    TDisplay.kInlineFlex, TDisplay.kInlineGrid, TDisplay.kInlineFlowRootListItem, TDisplay.kMath];
end;

{ --- what is drawn around the content }

function TLayoutStyle.HasBackground: Boolean;
begin
  Result := (ResolveColor(BackgroundColor, CurrentColor).Alpha > 0) or HasBackgroundImage;
end;

function TLayoutStyle.HasBackgroundImage: Boolean;
begin
  Result := not IsNone(BackgroundImage);
end;

{ A border without a style has no width, whatever is said about it. }
function TLayoutStyle.UsedBorderWidths: TPhysicalBoxStrut;

  function Used(Line: TCSSValueID; Width: Single): TLayoutUnit;
  begin
    if (Line = Kw.kNone) or (Line = Kw.kHidden) then
      Result := LayoutUnit(0)
    else
      Result := LayoutUnit(Trunc(Width));
  end;

begin
  Result := TPhysicalBoxStrut.Create(Used(BorderTopStyle, BorderTopWidth), Used(BorderRightStyle, BorderRightWidth),
    Used(BorderBottomStyle, BorderBottomWidth), Used(BorderLeftStyle, BorderLeftWidth));
end;

function TLayoutStyle.HasBorder: Boolean;
begin
  Result := not UsedBorderWidths.IsZero;
end;

function TLayoutStyle.HasBorderDecoration: Boolean;
begin
  Result := HasBorder or not IsNone(BorderImageSource) or not IsNone(BorderShape);
end;

{ Is there anything to draw for the box itself, apart from its content? }
function TLayoutStyle.HasBoxDecorationBackground: Boolean;
begin
  Result := HasBackground or HasBorderDecoration or (EffectiveAppearance <> TAppearance.kNoAppearance) or
    not IsNone(BoxShadow);
end;

function TLayoutStyle.HasOutline: Boolean;
begin
  Result := IsOutlineVisible;
end;

function TLayoutStyle.MayHavePadding: Boolean;
begin
  Result := not PaddingLeft.IsZero or not PaddingRight.IsZero or not PaddingTop.IsZero or not PaddingBottom.IsZero;
end;

function TLayoutStyle.MayHaveMargin: Boolean;

  function Counts(const Margin: TLength): Boolean;
  begin
    Result := not Margin.IsZero or Margin.IsAuto;
  end;

begin
  Result := Counts(MarginLeft) or Counts(MarginRight) or Counts(MarginTop) or Counts(MarginBottom);
end;

{ --- containment, overflow and stacking }

{ What an element keeps to itself. Other properties than "contain" bring some of it too, such as container-type and
  content-visibility. }
function TLayoutStyle.Containments: TContainments;
var Value: TCSSValue;
begin
  Result := [];
  Value := Contain;
  if not IsNone(Value) then
  begin
    if HasWord(Value, Kw.kStrict) then
      Result := [TContainment.kInlineSize, TContainment.kBlockSize, TContainment.kStyle, TContainment.kLayout,
        TContainment.kPaint]
    else if HasWord(Value, Kw.kContent) then
      Result := [TContainment.kStyle, TContainment.kLayout, TContainment.kPaint];
    if HasWord(Value, Kw.kSize) then Result := Result + [TContainment.kInlineSize, TContainment.kBlockSize];
    if HasWord(Value, Kw.kInlineSize) then Include(Result, TContainment.kInlineSize);
    if HasWord(Value, Kw.kBlockSize) then Include(Result, TContainment.kBlockSize);
    if HasWord(Value, Kw.kStyle) then Include(Result, TContainment.kStyle);
    if HasWord(Value, Kw.kLayout) then Include(Result, TContainment.kLayout);
    if HasWord(Value, Kw.kPaint) then Include(Result, TContainment.kPaint);
  end;
  Value := ContainerType;
  if not IsWordValue(Value, Kw.kNormal) then
  begin
    if HasWord(Value, Kw.kSize) then
      Result := Result + [TContainment.kStyle, TContainment.kInlineSize, TContainment.kBlockSize];
    if HasWord(Value, Kw.kInlineSize) then Result := Result + [TContainment.kStyle, TContainment.kInlineSize];
    if HasWord(Value, Kw.kAnchored) then Include(Result, TContainment.kStyle);
  end;
  if ContentVisibility <> Kw.kVisible then
    Result := Result + [TContainment.kStyle, TContainment.kLayout, TContainment.kPaint];
  { what is not shown has no size of its own. Here auto is always near the screen }
  if ContentVisibility = Kw.kHidden then
    Result := Result + [TContainment.kInlineSize, TContainment.kBlockSize];
end;

function TLayoutStyle.ContainsPaint: Boolean;
begin
  Result := TContainment.kPaint in Containments;
end;

function TLayoutStyle.ContainsLayout: Boolean;
begin
  Result := TContainment.kLayout in Containments;
end;

function TLayoutStyle.ContainsStyle: Boolean;
begin
  Result := TContainment.kStyle in Containments;
end;

function TLayoutStyle.ContainsSize: Boolean;
begin
  Result := [TContainment.kInlineSize, TContainment.kBlockSize] <= Containments;
end;

function TLayoutStyle.ContainsInlineSize: Boolean;
begin
  Result := TContainment.kInlineSize in Containments;
end;

function TLayoutStyle.ContainsBlockSize: Boolean;
begin
  Result := TContainment.kBlockSize in Containments;
end;

function TLayoutStyle.IsSizeContainer: Boolean;
begin
  Result := (StyleType = kPseudoIdNone) and
    (HasWord(ContainerType, Kw.kSize) or HasWord(ContainerType, Kw.kInlineSize));
end;

function TLayoutStyle.IsOverflowVisibleAlongBothAxes: Boolean;
begin
  Result := (OverflowX = Kw.kVisible) and (OverflowY = Kw.kVisible);
end;

function TLayoutStyle.IsOverflowVisibleOrClip: Boolean;
begin
  Result := ((OverflowX = Kw.kVisible) or (OverflowX = Kw.kClip)) and
    ((OverflowY = Kw.kVisible) or (OverflowY = Kw.kClip));
end;

function TLayoutStyle.IsScrollContainer: Boolean;
begin
  Result := not IsOverflowVisibleOrClip;
end;

{ Does will-change name this property, or does an animation change it? Then the element behaves as if it already had it. }
function TLayoutStyle.HasWillChange(const Name: UnicodeString): Boolean;
const
  kNames: array[TAnimatedKind] of PWideChar = ('opacity', 'transform', 'translate', 'rotate', 'scale', 'filter',
    'backdrop-filter');
var
  Names: TCSSValue;
  Kind: TAnimatedKind;
  I: SizeInt;
begin
  if AnimatedKinds <> [] then
    for Kind := Low(TAnimatedKind) to High(TAnimatedKind) do
      if (Kind in AnimatedKinds) and (Name = kNames[Kind]) then Exit(True);
  Names := WillChange;
  if (Names = nil) or IsWordValue(Names, Kw.kAuto) then Exit(False);
  { a shorthand stands for all that it sets }
  if (Name = 'mask-image') and HasWillChange('mask') then Exit(True);
  if (Name = '-webkit-mask-box-image-source') and HasWillChange('-webkit-mask-box-image') then Exit(True);
  if ((Name = 'offset-path') or (Name = 'offset-position')) and HasWillChange('offset') then Exit(True);
  if Names is TCSSValueList then
  begin
    for I := 0 to TCSSValueList(Names).Count - 1 do
      if TCSSValueList(Names)[I].CssText = Name then Exit(True);
    Result := False;
  end
  else Result := Names.CssText = Name;
end;

function TLayoutStyle.HasTransform: Boolean;
begin
  Result := not IsNone(Transform) or not IsNone(Translate) or not IsNone(Rotate) or not IsNone(Scale) or
    not IsNone(OffsetPath);
end;

function TLayoutStyle.HasTransformRelatedProperty: Boolean;
begin
  Result := HasTransform or (TransformStyle = Kw.kPreserve3d) or not IsNone(Perspective) or
    HasWillChange('transform') or HasWillChange('translate') or HasWillChange('rotate') or HasWillChange('scale') or
    HasWillChange('perspective') or HasWillChange('transform-style') or HasWillChange('offset-path') or
    HasWillChange('offset-position');
end;

function TLayoutStyle.HasFilter: Boolean;
begin
  Result := not IsNone(Filter) or HasWillChange('filter');
end;

function TLayoutStyle.HasBackdropFilter: Boolean;
begin
  Result := not IsNone(BackdropFilter) or HasWillChange('backdrop-filter');
end;

{ --- sizes }

function TLayoutStyle.LogicalWidth: TLength;
begin
  if IsHorizontalWritingMode then Result := Width else Result := Height;
end;

{ of a / b, or auto and that in a list. 0 by 0 for auto alone }
function RatioOf(Value: TCSSValue; out HasAuto: Boolean): TPhysicalSize;
var
  Items: TCSSValueList;
  Ratio: TSizeF;
begin
  Result := Default(TPhysicalSize);
  HasAuto := False;
  if not (Value is TCSSValueList) then
    Exit;
  Items := TCSSValueList(Value);
  if (Items.Count = 2) and (Items[1] is TCSSValueList) then
  begin
    HasAuto := True;
    Items := TCSSValueList(Items[1]);
  end;
  Ratio.Width := TCSSPrimitiveValue(Items[0]).ComputeNumber(nil);
  Ratio.Height := TCSSPrimitiveValue(Items[1]).ComputeNumber(nil);
  Result := LayoutRatioFromSizeF(Ratio);
end;

function TLayoutStyle.AspectRatioType: TAspectRatioType;
var
  HasAuto: Boolean;
begin
  if RatioOf(AspectRatio, HasAuto).IsEmpty then
    Result := TAspectRatioType.kAuto
  else if HasAuto then
    Result := TAspectRatioType.kAutoAndRatio
  else
    Result := TAspectRatioType.kRatio;
end;

function TLayoutStyle.LayoutAspectRatio: TPhysicalSize;
var
  HasAuto: Boolean;
begin
  Result := RatioOf(AspectRatio, HasAuto);
end;

function TLayoutStyle.LogicalAspectRatio: TLogicalSize;
begin
  Result := ToLogicalSize(LayoutAspectRatio, GetWritingMode);
end;

{ With "auto" in it, or box-sizing: content-box, the ratio is that of the content. }
function TLayoutStyle.RatioIsOfBorderBox: Boolean;
begin
  Result := BoxSizingIsBorderBox and (AspectRatioType = TAspectRatioType.kRatio);
end;

{ The size that an element with contain: size is laid out with, or kIndefiniteSize if none is given. }
function TLayoutStyle.ContainIntrinsicSize(Inline_: Boolean): TLayoutUnit;
var
  Value: TCSSValue;
  I: SizeInt;
begin
  Result := kIndefiniteSize;
  if Inline_ = IsHorizontalWritingMode then
    Value := ContainIntrinsicWidth
  else
    Value := ContainIntrinsicHeight;
  if Value is TCSSPrimitiveValue then
    Exit(LayoutUnit(ComputedLength(Value).Pixels));
  if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      if TCSSValueList(Value)[I] is TCSSPrimitiveValue then
        Exit(LayoutUnit(ComputedLength(TCSSValueList(Value)[I]).Pixels));
end;

{ Which side of the page the start or the end is, for a way of writing. }
function PhysicalSide(const Mode: TWritingDirectionMode; Side: TLogicalDirection): TPhysicalDirection;
begin
  case Side of
    TLogicalDirection.kInlineStart: Result := Mode.InlineStart;
    TLogicalDirection.kInlineEnd: Result := Mode.InlineEnd;
    TLogicalDirection.kBlockStart: Result := Mode.BlockStart;
  else
    Result := Mode.BlockEnd;
  end;
end;

function TLayoutStyle.MarginsFor(const Mode: TWritingDirectionMode; Side: TLogicalDirection): TLength;
begin
  case PhysicalSide(Mode, Side) of
    TPhysicalDirection.kUp: Result := MarginTop;
    TPhysicalDirection.kRight: Result := MarginRight;
    TPhysicalDirection.kDown: Result := MarginBottom;
  else
    Result := MarginLeft;
  end;
end;

function TLayoutStyle.LogicalPadding(Side: TLogicalDirection): TLength;
begin
  case PhysicalSide(GetWritingDirection, Side) of
    TPhysicalDirection.kUp: Result := PaddingTop;
    TPhysicalDirection.kRight: Result := PaddingRight;
    TPhysicalDirection.kDown: Result := PaddingBottom;
  else
    Result := PaddingLeft;
  end;
end;

{ A margin that the browser itself gives, such as that of <p>. On old pages it vanishes at the top of a table cell. }
function TLayoutStyle.HasMarginBlockStartQuirk: Boolean;
begin
  Result := MayHaveMargin and MarginsFor(GetWritingDirection, TLogicalDirection.kBlockStart).Quirk;
end;

function TLayoutStyle.HasMarginBlockEndQuirk: Boolean;
begin
  Result := MayHaveMargin and MarginsFor(GetWritingDirection, TLogicalDirection.kBlockEnd).Quirk;
end;

function TLayoutStyle.OverflowInlineDirection: TCSSValueID;
begin
  if IsHorizontalWritingMode then
    Result := OverflowX
  else
    Result := OverflowY;
end;

function TLayoutStyle.OverflowBlockDirection: TCSSValueID;
begin
  if IsHorizontalWritingMode then
    Result := OverflowY
  else
    Result := OverflowX;
end;

{ Which line of the letters all in a line stand on. In vertical text that is their middle. }
function TLayoutStyle.GetFontBaseline: TFontBaseline;
begin
  case CssDominantBaseline of
    Kw.kMiddle: Exit(kXMiddleBaseline);
    Kw.kAlphabetic: Exit(kAlphabeticBaseline);
    Kw.kHanging: Exit(kHangingBaseline);
    Kw.kCentral: Exit(kCentralBaseline);
    Kw.kTextBeforeEdge: Exit(kTextOverBaseline);
    Kw.kTextAfterEdge: Exit(kTextUnderBaseline);
    Kw.kIdeographic: Exit(kIdeographicUnderBaseline);
    Kw.kMathematical: Exit(kMathBaseline);
  end;
  if not IsHorizontalTypographicMode(GetWritingMode) and (TextOrientation <> Kw.kSideways) then
    Result := kCentralBaseline
  else
    Result := kAlphabeticBaseline;
end;

function TLayoutStyle.IsRelative: Boolean;
begin
  Result := Position = Kw.kRelative;
end;

{ "Logical" means as seen from the lines of text: the width runs along them, the height goes from line to line. }
function TLayoutStyle.LogicalHeight: TLength;
begin
  if IsHorizontalWritingMode then Result := Height else Result := Width;
end;

function TLayoutStyle.LogicalMinWidth: TLength;
begin
  if IsHorizontalWritingMode then Result := MinWidth else Result := MinHeight;
end;

function TLayoutStyle.LogicalMinHeight: TLength;
begin
  if IsHorizontalWritingMode then Result := MinHeight else Result := MinWidth;
end;

function TLayoutStyle.LogicalMaxWidth: TLength;
begin
  if IsHorizontalWritingMode then Result := MaxWidth else Result := MaxHeight;
end;

function TLayoutStyle.LogicalMaxHeight: TLength;
begin
  if IsHorizontalWritingMode then Result := MaxHeight else Result := MaxWidth;
end;

function TLayoutStyle.BoxSizingIsBorderBox: Boolean;
begin
  Result := BoxSizing = Kw.kBorderBox;
end;

{ --- lines }

{ white-space: pre and the like are written as two properties now, one for the spaces and one for breaking lines. }
function TLayoutStyle.ShouldPreserveWhiteSpaces: Boolean;
begin
  Result := (WhiteSpaceCollapse = Kw.kPreserve) or (WhiteSpaceCollapse = Kw.kBreakSpaces);
end;

function TLayoutStyle.ShouldCollapseWhiteSpaces: Boolean;
begin
  Result := not ShouldPreserveWhiteSpaces;
end;

function TLayoutStyle.ShouldPreserveBreaks: Boolean;
begin
  Result := WhiteSpaceCollapse <> Kw.kCollapse;
end;

function TLayoutStyle.ShouldCollapseBreaks: Boolean;
begin
  Result := WhiteSpaceCollapse = Kw.kCollapse;
end;

function TLayoutStyle.ShouldBreakSpaces: Boolean;
begin
  Result := WhiteSpaceCollapse = Kw.kBreakSpaces;
end;

function TLayoutStyle.ShouldWrapLine: Boolean;
begin
  Result := TextWrapMode = Kw.kWrap;
end;

function TLayoutStyle.ShouldBreakOnlyAfterWhiteSpace: Boolean;
begin
  Result := ShouldPreserveWhiteSpaces and ShouldWrapLine or (LineBreak = Kw.kAfterWhiteSpace);
end;

function TLayoutStyle.NeedsTrailingSpace: Boolean;
begin
  Result := ShouldBreakOnlyAfterWhiteSpace and ShouldWrapLine;
end;

{ May a word that is too long be broken anywhere? }
function TLayoutStyle.ShouldBreakWords: Boolean;
begin
  Result := ((WordBreak = Kw.kBreakWord) or (OverflowWrap <> Kw.kNormal)) and ShouldWrapLine;
end;

function TLayoutStyle.IsCollapsibleWhiteSpace(C: WideChar): Boolean;
begin
  case C of
    ' ', #9: Result := ShouldCollapseWhiteSpaces;
    #10: Result := ShouldCollapseBreaks;
  else Result := False;
  end;
end;

{ "normal" takes the distance that the font asks for. }
function TLayoutStyle.ComputedLineHeight(InFont: TFont): TLayoutUnit;
var Height: TLength;
begin
  if InFont = nil then InFont := Font;
  Height := LineHeight;
  if Height.IsAuto then
  begin
    if InFont.PrimaryFont = nil then Exit(TLayoutUnit.FromRawValue(0));
    Exit(InFont.PrimaryFont.FontMetrics.FixedLineSpacing);
  end;
  if Height.HasPercent then
    Exit(MinimumValueForLength(Height, TLayoutUnit.FromFloatRound(InFont.Description.ComputedSize)));
  Result := TLayoutUnit.FromFloatRound(Height.Pixels);
end;

{ text-indent can have further words after the length. }
function TLayoutStyle.TextIndentLength: TLength;
var
  Value: TCSSValue;
begin
  Value := TextIndent;
  if Value is TCSSValueList then
    Value := TCSSValueList(Value)[0];
  Result := ComputedLength(Value);
end;

function TLayoutStyle.GetTabSize: TTabSize;
var
  Size: TCSSPrimitiveValue;
begin
  Size := TabSize as TCSSPrimitiveValue;
  if Size.IsNumber then
    Result := TTabSize.Create(Size.ComputeNumber(nil))
  else
    Result := TTabSize.Create(ComputedLength(Size).Pixels, False);
end;

{ Whether "hanging" or "each-line" is among them. }
function TLayoutStyle.HasTextIndentWord(Word: TCSSValueID): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if TextIndent is TCSSValueList then
    for I := 1 to TCSSValueList(TextIndent).Count - 1 do
      Result := Result or IsWordValue(TCSSValueList(TextIndent)[I], Word);
end;

{ -webkit-line-clamp works only together with display: -webkit-box. }
function TLayoutStyle.HasLineClamp: Boolean;
begin
  Result := (OriginalDisplay in [TDisplay.kWebkitBox, TDisplay.kWebkitInlineBox]) and (WebkitLineClamp > 0);
end;

{ What stands at the end of a line whose last word was broken: the hyphen of Unicode if the font has one. }
function TLayoutStyle.HyphenString: UnicodeString;
begin
  if HyphenateCharacter is TCSSStringValue then Exit(TCSSStringValue(HyphenateCharacter).Value);
  if (Font.PrimaryFont <> nil) and (Font.PrimaryFont.GlyphForCharacter($2010) <> 0) then Result := #$2010
  else Result := '-';
end;

function TLayoutStyle.HasTextTransform(Word: TCSSValueID): Boolean;
begin
  Result := HasWord(TextTransform, Word);
end;

{ --- flex containers }

{ Do the items go from top to bottom? The old -webkit-box has properties of its own for all of this. }
function TLayoutStyle.IsColumnFlexbox: Boolean;
begin
  if IsDeprecatedFlexbox then
    Result := WebkitBoxOrient = Kw.kVertical
  else
    Result := (FlexDirection = Kw.kColumn) or (FlexDirection = Kw.kColumnReverse);
end;

function TLayoutStyle.IsReverseFlexbox: Boolean;
begin
  if IsDeprecatedFlexbox then
    Result := WebkitBoxDirection = Kw.kReverse
  else
    Result := (FlexDirection = Kw.kRowReverse) or (FlexDirection = Kw.kColumnReverse);
end;

{ flex-wrap may be two words }
function HasFlexWrapWord(Style: TComputedStyle; Word: TCSSValueID): Boolean;
var
  I: SizeInt;
begin
  Result := IsWordValue(Style.FlexWrap, Word);
  if Style.FlexWrap is TCSSValueList then
    for I := 0 to TCSSValueList(Style.FlexWrap).Count - 1 do
      Result := Result or IsWordValue(TCSSValueList(Style.FlexWrap)[I], Word);
end;

function TLayoutStyle.IsWrapReverseFlexbox: Boolean;
begin
  Result := not IsDeprecatedFlexbox and HasFlexWrapWord(Self, Kw.kWrapReverse);
end;

function TLayoutStyle.IsMultiLineFlexbox: Boolean;
begin
  Result := not IsDeprecatedFlexbox and not HasFlexWrapWord(Self, Kw.kNowrap);
end;

function TLayoutStyle.BalancedFlexLineCount: LongInt;
begin
  if IsDeprecatedFlexbox or not HasFlexWrapWord(Self, Kw.kBalance) then
    Result := 0
  else
    Result := FlexLineCount;
end;

{ The same property has another name within a -webkit-box. }
function TLayoutStyle.FlexGrowIn(ParentStyle: TComputedStyle): Single;
begin
  if not ParentStyle.IsDeprecatedFlexbox then
    Result := FlexGrow
  else if WebkitBoxFlex > 0 then
    Result := WebkitBoxFlex
  else
    Result := 0;
end;

function TLayoutStyle.FlexShrinkIn(ParentStyle: TComputedStyle): Single;
begin
  if ParentStyle.IsDeprecatedFlexbox then
    Result := FlexGrowIn(ParentStyle)
  else
    Result := FlexShrink;
end;

{ PercentageSize is what a percentage refers to. If it is not known yet, a percentage counts as 0. }
function TLayoutStyle.UsedRowGap(const PercentageSize: TLayoutUnit): TLayoutUnit;
begin
  Result := MinimumValueForLength(RowGap, MaxUnit(PercentageSize, LayoutUnit(0)));
end;

function TLayoutStyle.UsedColumnGap(const PercentageSize: TLayoutUnit): TLayoutUnit;
begin
  Result := MinimumValueForLength(ColumnGap, MaxUnit(PercentageSize, LayoutUnit(0)));
end;

{ --- tables, lists and floats }

{ Without a width, table-layout: fixed has no effect. }
function TLayoutStyle.IsFixedTableLayout: Boolean;
begin
  Result := (TableLayout = Kw.kFixed) and not LogicalWidth.HasAuto and not LogicalWidth.HasMaxContent;
end;

{ Borders that are joined have nothing between them. }
function TLayoutStyle.TableBorderSpacing: TLogicalSize;
begin
  if BorderCollapse = Kw.kCollapse then
    Result := Default(TLogicalSize)
  else
    Result := TLogicalSize.Create(LayoutUnit(WebkitBorderHorizontalSpacing), LayoutUnit(WebkitBorderVerticalSpacing));
end;

function TLayoutStyle.GeneratesMarkerImage: Boolean;
begin
  Result := IsDisplayListItem_ and not IsNone(ListStyleImage);
end;

{ inline-start and inline-end depend on the direction of the text around it. }
function TLayoutStyle.FloatType(ContainerDirection: TTextDirection): TFloatType;
begin
  case Floating of
    Kw.kLeft: Result := TFloatType.kLeft;
    Kw.kRight: Result := TFloatType.kRight;
    Kw.kInlineStart:
      if ContainerDirection = TTextDirection.kLtr then Result := TFloatType.kLeft else Result := TFloatType.kRight;
    Kw.kInlineEnd:
      if ContainerDirection = TTextDirection.kLtr then Result := TFloatType.kRight else Result := TFloatType.kLeft;
  else Result := TFloatType.kNone;
  end;
end;

function TLayoutStyle.ClearType(ContainerDirection: TTextDirection): TClearType;
begin
  case Clear of
    Kw.kLeft: Result := TClearType.kLeft;
    Kw.kRight: Result := TClearType.kRight;
    Kw.kBoth: Result := TClearType.kBoth;
    Kw.kInlineStart:
      if ContainerDirection = TTextDirection.kLtr then Result := TClearType.kLeft else Result := TClearType.kRight;
    Kw.kInlineEnd:
      if ContainerDirection = TTextDirection.kLtr then Result := TClearType.kRight else Result := TClearType.kLeft;
  else Result := TClearType.kNone;
  end;
end;

{ If this holds, the styles of the children need not be computed again. }
function TLayoutStyle.InheritedEqual(Other: TComputedStyle): Boolean;
var Group: TStyleGroupID;
begin
  if Self = Other then Exit(True);
  for Group := TStyleGroupID.kInherited to High(Group) do
    if not SharesGroup(Group, Other) then Exit(False);
  Result := InheritedVariables = Other.InheritedVariables;
end;

{ is none of its layers something else than none? }
function IsNothing(Value: TCSSValue): Boolean;
var
  I: SizeInt;
begin
  if (Value = nil) or IsWordValue(Value, Kw.kNone) then
    Exit(True);
  if not (Value is TCSSValueList) or (Value is TCSSFunctionValue) then
    Exit(False);
  for I := 0 to TCSSValueList(Value).Count - 1 do
    if not IsWordValue(TCSSValueList(Value)[I], Kw.kNone) then
      Exit(False);
  Result := True;
end;

function HasMask(Style: TComputedStyle): Boolean;
begin
  Result := not IsNothing(Style.MaskImage) or not IsNothing(Style.WebkitMaskBoxImageSource);
end;

function HasClipPath(Style: TComputedStyle): Boolean;
begin
  Result := not IsNothing(Style.ClipPath);
end;

function HasReflection(Style: TComputedStyle): Boolean;
begin
  Result := not IsNothing(Style.WebkitBoxReflect);
end;

{ With one of these an element is drawn as a whole, and nothing from outside can come between its parts. }
function HasStackingGroupingProperty(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Opacity <> 1) or Style.HasWillChange('opacity') or Style.HasFilter or HasReflection(Style)
    or HasClipPath(Style) or (Style.Isolation <> Kw.kAuto) or HasMask(Style) or (Style.MixBlendMode <> Kw.kNormal)
    or Style.HasBackdropFilter;
end;

{ "clip" does not make a stacking context, but it cuts off all children. }
function HasGroupingProperty(Style: TComputedStyle): Boolean;
begin
  Result := HasStackingGroupingProperty(Style)
    or not IsWordValue(Style.Clip, Kw.kAuto) and Style.HasOutOfFlowPosition;
end;

end.
