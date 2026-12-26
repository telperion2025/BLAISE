{ blink.layout_style - what layout asks of a style. After core/style/computed_style.h, computed_style.cc and
  computed_style_constants.h of Blink, Chromium 150.0.7871.323. Copyright (C) 2003-2008, 2010, 2011 Apple Inc. and
  others; Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - It is a helper of TComputedStyle, which itself only knows the values.
  - There are no animations, offset paths or anchors. }
unit blink.layout_style;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses
  blink.layout_unit, blink.length, blink.css_value_keywords, blink.css_property_names, blink.css_value,
  blink.text_direction, blink.writing_mode, blink.layout_geometry, blink.exclusion_space, blink.font,
  blink.computed_style;

type
  TContainment = (kInlineSize, kBlockSize, kStyle, kLayout, kPaint);
  TContainments = set of TContainment;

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
    { it has a number of lines after which text ends }
    function HasLineClamp: Boolean;
    function HyphenString: UnicodeString;
    function HasTextTransform(Word: TCSSValueID): Boolean;

    { --- lists and floats }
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

implementation

uses
  blink.color, blink.style_color, blink.computed_style_constants, blink.length_functions, blink.simple_font_data,
  blink.font_metrics;

type
  Kw = TCSSValueID;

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

function TLayoutStyle.IsAtomicInline: Boolean;
begin
  Result := Display in [TDisplay.kInlineBlock, TDisplay.kInlineTable, TDisplay.kWebkitInlineBox,
    TDisplay.kInlineFlex, TDisplay.kInlineGrid, TDisplay.kInlineFlowRootListItem, TDisplay.kMath];
end;

{ --- what is drawn around the content }

function TLayoutStyle.HasBackground: Boolean;
begin
  Result := (ResolveColor(BackgroundColor, CurrentColor).Alpha > 0) or not IsNone(BackgroundImage);
end;

function TLayoutStyle.HasBorder: Boolean;
begin
  Result := (BorderLeftWidth <> 0) or (BorderRightWidth <> 0) or (BorderTopWidth <> 0) or (BorderBottomWidth <> 0);
end;

function TLayoutStyle.HasBorderDecoration: Boolean;
begin
  Result := HasBorder or not IsNone(BorderImageSource) or not IsNone(BorderShape);
end;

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
begin
  Result := not MarginLeft.IsZero or not MarginRight.IsZero or not MarginTop.IsZero or not MarginBottom.IsZero;
end;

{ --- containment, overflow and stacking }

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

function TLayoutStyle.HasWillChange(const Name: UnicodeString): Boolean;
var
  Names: TCSSValue;
  I: SizeInt;
begin
  Names := WillChange;
  if (Names = nil) or IsWordValue(Names, Kw.kAuto) then Exit(False);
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

function TLayoutStyle.HasLineClamp: Boolean;
begin
  Result := (OriginalDisplay in [TDisplay.kWebkitBox, TDisplay.kWebkitInlineBox]) and (WebkitLineClamp > 0);
end;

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

{ --- lists and floats }

function TLayoutStyle.GeneratesMarkerImage: Boolean;
begin
  Result := IsDisplayListItem_ and not IsNone(ListStyleImage);
end;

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

function TLayoutStyle.InheritedEqual(Other: TComputedStyle): Boolean;
var Group: TStyleGroupID;
begin
  if Self = Other then Exit(True);
  for Group := TStyleGroupID.kInherited to High(Group) do
    if not SharesGroup(Group, Other) then Exit(False);
  Result := InheritedVariables = Other.InheritedVariables;
end;

end.
