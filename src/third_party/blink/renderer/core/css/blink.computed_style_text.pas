{ blink.computed_style_text - what a script sees when it asks for the style of
  an element. After Chromium 150's third_party/blink/renderer/core/css/
  properties/computed_style_utils.*, css/properties/longhands/
  longhands_custom.cc and css/css_computed_style_declaration.*. Copyright 2016-2025
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - It knows nothing of where the element is: width and its like are as in the
    style, as they are for an element that is not shown.
  - Only longhands and properties that the page made. }
unit blink.computed_style_text;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_property_names, blink.css_value, blink.computed_style;

{ The same as a value, which can also be put into a style again. nil if there is nothing to be seen }
function ComputedStyleValue(Style: TComputedStyle; ID: TCSSPropertyID): TCSSValue;
{ empty if a script may not see it. ID may be one that stands for others, such as inline-size }
function ComputedStyleText(Style: TComputedStyle; ID: TCSSPropertyID): UnicodeString;

implementation

uses
  blink.length, blink.css_value_keywords, blink.css_primitive_value, blink.css_unit_type,
  blink.css_color_value, blink.css_values, blink.css_image_values,
  blink.color, blink.style_color, blink.css_direction_aware_resolver;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

function Word(ID: TCSSValueID): TCSSValue; inline;
begin
  Result := TCSSIdentifierValue.Create(ID);
end;

function Number(Value: Double; UnitType: TUnitType = TUnitType.kNumber): TCSSValue; inline;
begin
  Result := TCSSNumericLiteralValue.Create(Value, UnitType);
end;

{ Styles are kept in pixels of the screen, with the zoom of the page in them. Scripts must not notice the zoom, so it is
  taken out again here. }
function Pixels(Value: Single; Style: TComputedStyle): TCSSValue;
begin
  Result := Number(Single(Value / Style.EffectiveZoom), TUnitType.kPixels);
end;

{ Auto is the word for a length that is auto }
function LengthValue(const Length: TLength; Zoom: Single; Auto: TCSSValueID = Kw.kAuto): TCSSValue;
begin
  case Length.LengthType of
    TLengthType.kAuto: Result := Word(Auto);
    TLengthType.kMinContent: Result := Word(Kw.kMinContent);
    TLengthType.kMaxContent: Result := Word(Kw.kMaxContent);
    TLengthType.kStretch: Result := Word(Kw.kStretch);
    TLengthType.kFitContent: Result := Word(Kw.kFitContent);
    TLengthType.kNone: Result := Word(Kw.kNone);
    TLengthType.kContent: Result := Word(Kw.kContent);
    TLengthType.kOverlapJoin: Result := Word(Kw.kOverlapJoin);
    else Result := TCSSPrimitiveValue.CreateFromLength(Length, Zoom);
  end;
end;

function IsKeyword(Value: TCSSValue; ID: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = ID);
end;

{ --- the kinds of fields }

{  }
function LengthOf(Style: TComputedStyle; ID: TCSSPropertyID): TCSSValue;
var
  Length: TLength;
  Auto: TCSSValueID;
begin
  Length := Style.Length(ID);
  Auto := Kw.kAuto;
  case ID of
    P.kColumnGap, P.kRowGap: Auto := Kw.kNormal;
    { auto is only something of its own for the items of flex boxes and grids. Elsewhere it has always been given as 0.
      }
    P.kMinWidth, P.kMinHeight: if Length.IsAuto and (not Style.IsFlexOrGridItem or Style.IsEnsuredInDisplayNone)
      then Exit(Pixels(0, Style));
    P.kLetterSpacing: if Length.IsZero then Exit(Word(Kw.kNormal));
    P.kLineHeight:
      if Length.LengthType = TLengthType.kAuto then Auto := Kw.kNormal
      else if Length.LengthType = TLengthType.kPercent then
        Exit(Pixels(Single(Single(Length.Percent * Style.FontSize) / 100), Style));
  end;
  Result := LengthValue(Length, Style.EffectiveZoom, Auto);
end;

{ Single numbers, with or without a unit. }
function NumberOf(Style: TComputedStyle; ID: TCSSPropertyID): TCSSValue;

  { a border that has no style takes no space }
  function BorderWidth(BorderStyle: TCSSPropertyID): TCSSValue;
  begin
    if (Style.Keyword(BorderStyle) = Kw.kNone) or (Style.Keyword(BorderStyle) = Kw.kHidden) then
      Result := Number(0, TUnitType.kPixels)
    else Result := Pixels(Style.Number(ID), Style);
  end;

begin
  case ID of
    P.kBorderTopWidth: Result := BorderWidth(P.kBorderTopStyle);
    P.kBorderRightWidth: Result := BorderWidth(P.kBorderRightStyle);
    P.kBorderBottomWidth: Result := BorderWidth(P.kBorderBottomStyle);
    P.kBorderLeftWidth: Result := BorderWidth(P.kBorderLeftStyle);
    P.kFontSize,
    P.kOutlineOffset, P.kOutlineWidth, P.kScrollMarginTop, P.kScrollMarginRight, P.kScrollMarginBottom,
    P.kScrollMarginLeft, P.kWebkitBorderHorizontalSpacing, P.kWebkitBorderVerticalSpacing,
    P.kWebkitTextStrokeWidth: Result := Pixels(Style.Number(ID), Style);
    P.kFontStretch: Result := Number(Style.Number(ID), TUnitType.kPercentage);
    else Result := Number(Style.Number(ID));
  end;
end;

{ z-index can also be auto, and that is kept beside the number. }
function IntegerOf(Style: TComputedStyle; ID: TCSSPropertyID): TCSSValue;
begin
  if (ID = P.kZIndex) and Style.HasAutoZIndex then Exit(Word(Kw.kAuto));
  if (ID = P.kWebkitLineClamp) and (Style.WebkitLineClamp = 0) then Exit(Word(Kw.kNone));
  Result := Number(Style.Integer(ID), TUnitType.kInteger);
end;

{ Always the shortest way of writing it: "inline-block" and not "inline flow-root". }
function DisplayValue(Display: TDisplay): TCSSValue;
const
  kWords: array[TDisplay.kInline..TDisplay.kMath] of TCSSValueID = (
    Kw.kInline, Kw.kBlock, Kw.kListItem, Kw.kInlineBlock, Kw.kTable, Kw.kInlineTable, Kw.kTableRowGroup,
    Kw.kTableHeaderGroup, Kw.kTableFooterGroup, Kw.kTableRow, Kw.kTableColumnGroup, Kw.kTableColumn,
    Kw.kTableCell, Kw.kTableCaption, Kw.kWebkitBox, Kw.kWebkitInlineBox, Kw.kFlex, Kw.kInlineFlex, Kw.kGrid,
    Kw.kInlineGrid, Kw.kContents, Kw.kFlowRoot, Kw.kNone, Kw.kMath);

  function Both(A, B: TCSSValueID; C: TCSSValueID = Kw.kInvalid): TCSSValue;
  begin
    Result := TCSSValueList.SpaceSeparatedOf([Word(A), Word(B)]);
    if C <> Kw.kInvalid then TCSSValueList(Result).Append(Word(C));
  end;

begin
  case Display of
    TDisplay.kBlockMath: Result := Both(Kw.kBlock, Kw.kMath);
    TDisplay.kInlineListItem: Result := Both(Kw.kInline, Kw.kListItem);
    TDisplay.kFlowRootListItem: Result := Both(Kw.kFlowRoot, Kw.kListItem);
    TDisplay.kInlineFlowRootListItem: Result := Both(Kw.kInline, Kw.kFlowRoot, Kw.kListItem);
    TDisplay.kRuby: Result := Word(Kw.kRuby);
    TDisplay.kBlockRuby: Result := Both(Kw.kBlock, Kw.kRuby);
    TDisplay.kRubyText: Result := Word(Kw.kRubyText);
    else Result := Word(kWords[Display]);
  end;
end;

{ --- shorthands }

{ the layers of a background or a mask: x y, x y }
function PositionOf(Style: TComputedStyle; XID, YID: TCSSPropertyID): TCSSValue;
var
  X, Y: TCSSValue;
  List: TCSSValueList;
  I, Count: SizeInt;

  function Layer(Value: TCSSValue; Index: SizeInt): TCSSValue;
  begin
    if (Value is TCSSValueList) and (TCSSValueList(Value).Separator = TCSSValueListSeparator.kComma) then
      Result := TCSSValueList(Value)[Index]
    else Result := Value;
  end;

begin
  X := Style.Value(XID);
  Y := Style.Value(YID);
  Count := 1;
  if (X is TCSSValueList) and (TCSSValueList(X).Separator = TCSSValueListSeparator.kComma) then
    Count := TCSSValueList(X).Count;
  List := TCSSValueList.CreateCommaSeparated;
  for I := 0 to Count - 1 do List.Append(TCSSValueList.SpaceSeparatedOf([Layer(X, I), Layer(Y, I)]));
  Result := List;
end;

{ Only what is not as it would be anyway is written down. }
function TextDecorationOf(Style: TComputedStyle): TCSSValue;
var List: TCSSValueList;
begin
  List := TCSSValueList.CreateSpaceSeparated;
  if not IsKeyword(Style.TextDecorationLine, Kw.kNone) then List.Append(Style.TextDecorationLine);
  if not IsKeyword(Style.TextDecorationThickness, Kw.kAuto) then List.Append(Style.TextDecorationThickness);
  if Style.TextDecorationStyle <> Kw.kSolid then List.Append(Word(Style.TextDecorationStyle));
  if not IsCurrentColor(Style.TextDecorationColor) then List.Append(Style.TextDecorationColor);
  if List.Count = 0 then List.Append(Word(Kw.kNone));
  Result := List;
end;

{  }
function FontVariantOf(Style: TComputedStyle): TCSSValue;
const
  kParts: array[0..6] of TCSSPropertyID = (P.kFontVariantLigatures, P.kFontVariantCaps, P.kFontVariantAlternates,
    P.kFontVariantNumeric, P.kFontVariantEastAsian, P.kFontVariantPosition, P.kFontVariantEmoji);
var
  List: TCSSValueList;
  ID: TCSSPropertyID;
  Value: TCSSValue;
  HasNoLigatures: Boolean;
begin
  HasNoLigatures := False;
  List := TCSSValueList.CreateSpaceSeparated;
  for ID in kParts do
  begin
    Value := ComputedStyleValue(Style, ID);
    { there is no word for this together with others }
    if IsKeyword(Value, Kw.kNone) then HasNoLigatures := True;
    if not IsKeyword(Value, Kw.kNormal) then List.Append(Value);
  end;
  { A shorthand that cannot say what the parts are is empty. }
  if HasNoLigatures and (List.Count > 1) then Exit(nil);
  if List.Count = 0 then List.Append(Word(Kw.kNormal));
  Result := List;
end;

{ the parts of a picture as a border }
function ImageOf(Style: TComputedStyle; Source, Slice, Width, Outset, Rep: TCSSPropertyID): TCSSValue;
var Sizes: TCSSValueList;
begin
  Result := Style.Value(Source);
  if IsKeyword(Result, Kw.kNone) then Exit;
  Sizes := TCSSValueList.CreateSlashSeparated;
  Sizes.Append(Style.Value(Slice));
  Sizes.Append(Style.Value(Width));
  Sizes.Append(Style.Value(Outset));
  Result := TCSSValueList.SpaceSeparatedOf([Result, Sizes, Style.Value(Rep)]);
end;

{ the lines of this element and of those around it }
function DecorationsInEffect(Style: TComputedStyle): TCSSValue;
const
  kLines: array[0..5] of TCSSValueID = (Kw.kUnderline, Kw.kOverline, Kw.kLineThrough, Kw.kBlink, Kw.kSpellingError,
    Kw.kGrammarError);
var
  Line: TCSSValueID;
  I: SizeInt;
  Item: TCSSValue;
  List: TCSSValueList;
begin
  List := TCSSValueList.CreateSpaceSeparated;
  if Style.TextDecorations <> nil then
    for Line in kLines do
      for I := 0 to Style.TextDecorations.Items.Size - 1 do
      begin
        Item := Style.TextDecorations.Items.Peek(I).Line;
        if IsKeyword(Item, Line) or (Item is TCSSValueList) and TCSSValueList(Item).HasValue(Word(Line)) then
        begin
          List.Append(Word(Line));
          Break;
        end;
      end;
  if List.Count = 0 then Result := Word(Kw.kNone) else Result := List;
end;

{ it is not zoomed, so it is kept as a word }
function IsInitialRuleWidth(Value: TCSSValue): Boolean;
begin
  Result := IsKeyword(Value, Kw.kMedium) or (Value is TCSSValueList) and (TCSSValueList(Value).Count = 1) and
    IsKeyword(TCSSValueList(Value)[0], Kw.kMedium);
end;

{ auto is no time at all, as long as it is time that moves the animation }
function DurationsOf(Style: TComputedStyle): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  Result := Style.AnimationDuration;
  if IsKeyword(Result, Kw.kAuto) then Exit(Number(0, TUnitType.kSeconds));
  if not (Result is TCSSValueList) then Exit;
  List := TCSSValueList.CreateCommaSeparated;
  for I := 0 to TCSSValueList(Result).Count - 1 do
    if IsKeyword(TCSSValueList(Result)[I], Kw.kAuto) then List.Append(Number(0, TUnitType.kSeconds))
    else List.Append(TCSSValueList(Result)[I]);
  Result := List;
end;

{ --- all of them }

{ a colour that is currentcolor, or made from it, as it is in this style }
function ColorOf(Style: TComputedStyle; Value: TCSSValue): TCSSValue;
begin
  if IsKeyword(Value, Kw.kNone) then Result := Value
  else Result := TCSSColor.Create(ResolveColor(Value, Style.CurrentColor));
end;

{ of what lies between columns or rows. An item may be repeat() }
function GapColorsOf(Style: TComputedStyle; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.CreateCommaSeparated;
    for I := 0 to TCSSValueList(Value).Count - 1 do
      List.Append(GapColorsOf(Style, TCSSValueList(Value)[I]));
    Result := List;
  end
  else if Value is TCSSRepeatValue then Result := TCSSRepeatValue.Create(TCSSRepeatValue(Value).Repetitions,
    TCSSValueList(GapColorsOf(Style, TCSSRepeatValue(Value).Values)))
  else Result := ColorOf(Style, Value);
end;

type
  { puts the colour of the text in the place of currentcolor }
  TColorResolver = class(TCSSValueMap)
  public
    CurrentColor: TColor;
    function Map(Value: TCSSValue): TCSSValue; override;
  end;

function TColorResolver.Map(Value: TCSSValue): TCSSValue;
begin
  if Value = nil then Exit(nil);
  if IsCurrentColor(Value) or (Value is TCSSColorMixValue) or (Value is TCSSRelativeColorValue) or
    (Value is TCSSContrastColorValue) then Exit(TCSSColor.Create(ResolveColor(Value, CurrentColor)));
  if Value is TCSSURIValue then Exit(Value);
  Result := Value.Mapped(Self);
end;

function WithColors(Style: TComputedStyle; Value: TCSSValue): TCSSValue;
var Resolver: TColorResolver;
begin
  Resolver := TColorResolver.Create;
  try
    Resolver.CurrentColor := Style.CurrentColor;
    Result := Resolver.Map(Value);
  finally
    Resolver.Free;
  end;
end;

{ once if both are the same }
function ContainIntrinsicSizeOf(Style: TComputedStyle): TCSSValue;
begin
  Result := Style.ContainIntrinsicWidth;
  if Result.CssText <> Style.ContainIntrinsicHeight.CssText then
    Result := TCSSValueList.SpaceSeparatedOf([Result, Style.ContainIntrinsicHeight]);
end;

{ What getComputedStyle() gives for a property, for all those that are not simply kept as a value of CSS. The width and
  height of a box are not from here; they are asked of the layout. }
function ComputedStyleValue(Style: TComputedStyle; ID: TCSSPropertyID): TCSSValue;
var Zoom: Single;
begin
  Zoom := Style.EffectiveZoom;
  case ID of
    P.kBackgroundPosition: Exit(PositionOf(Style, P.kBackgroundPositionX, P.kBackgroundPositionY));
    P.kMaskPosition: Exit(PositionOf(Style, P.kWebkitMaskPositionX, P.kWebkitMaskPositionY));
    P.kTextDecoration: Exit(TextDecorationOf(Style));
    P.kFontVariant: Exit(FontVariantOf(Style));
    P.kWebkitMaskBoxImage: Exit(WithColors(Style, ImageOf(Style, P.kWebkitMaskBoxImageSource,
      P.kWebkitMaskBoxImageSlice,
      P.kWebkitMaskBoxImageWidth, P.kWebkitMaskBoxImageOutset, P.kWebkitMaskBoxImageRepeat)));
    P.kDisplay: Exit(DisplayValue(Style.Display));
    P.kBackgroundColor, P.kBorderTopColor, P.kBorderRightColor, P.kBorderBottomColor, P.kBorderLeftColor,
    P.kFloodColor, P.kLightingColor, P.kOutlineColor, P.kStopColor, P.kTextDecorationColor, P.kTextEmphasisColor,
    P.kWebkitTapHighlightColor, P.kWebkitTextFillColor, P.kWebkitTextStrokeColor:
      Exit(ColorOf(Style, Style.Value(ID)));
    P.kColor: Exit(TCSSColor.Create(Style.CurrentColor));
    P.kCaretColor:
      if IsKeyword(Style.CaretColor, Kw.kAuto) then Exit(TCSSColor.Create(Style.CurrentColor))
      else Exit(ColorOf(Style, Style.CaretColor));
    P.kAccentColor:
      if not IsKeyword(Style.AccentColor, Kw.kAuto) then Exit(ColorOf(Style, Style.AccentColor));
    P.kColumnRuleColor, P.kRowRuleColor: Exit(GapColorsOf(Style, Style.Value(ID)));
    P.kColumnRuleWidth, P.kRowRuleWidth: if IsInitialRuleWidth(Style.Value(ID)) then Exit(Pixels(3, Style));
    P.kAnimationDuration: Exit(DurationsOf(Style));
    P.kJustifyItems: if IsKeyword(Style.JustifyItems, Kw.kLegacy) then Exit(Word(Kw.kNormal));
    { only what is above all else in the page has another value }
    P.kOverlay: Exit(Word(Kw.kNone));
    P.kPositionAnchor: if IsKeyword(Style.PositionAnchor, Kw.kNormal) then Exit(Word(Kw.kNone));
    P.kContainIntrinsicSize: Exit(ContainIntrinsicSizeOf(Style));
    P.kBoxShadow, P.kTextShadow, P.kFilter, P.kBackdropFilter, P.kBackgroundImage, P.kMaskImage,
    P.kListStyleImage, P.kBorderImageSource, P.kWebkitMaskBoxImageSource, P.kContent, P.kFill,
    P.kStroke:
      Exit(WithColors(Style, Style.Value(ID)));
    P.kWebkitTextDecorationsInEffect: Exit(DecorationsInEffect(Style));
    P.kWebkitTextOrientation: if Style.TextOrientation = Kw.kMixed then Exit(Word(Kw.kVerticalRight))
      else Exit(Word(Style.TextOrientation));
    P.kWebkitRubyPosition: if Style.RubyPosition = Kw.kOver then Exit(Word(Kw.kBefore)) else Exit(Word(Kw.kAfter));
    P.kWebkitTextCombine: if Style.TextCombineUpright = Kw.kAll then Exit(Word(Kw.kHorizontal))
      else Exit(Word(Style.TextCombineUpright));
    P.kWebkitBorderImage: Exit(WithColors(Style, ImageOf(Style, P.kBorderImageSource, P.kBorderImageSlice,
      P.kBorderImageWidth,
      P.kBorderImageOutset, P.kBorderImageRepeat)));
    P.kFloat: if Style.HasOutOfFlowPosition then Exit(Word(Kw.kNone));
    P.kOutlineStyle: if Style.OutlineStyleIsAuto then Exit(Word(Kw.kAuto));
  end;
  Result := nil;
  if IsShorthand(ID) then Exit;
  case FieldOf(ID).Kind of
    TStyleFieldKind.kKeyword: Result := Word(Style.Keyword(ID));
    TStyleFieldKind.kLength: Result := LengthOf(Style, ID);
    TStyleFieldKind.kNumber: Result := NumberOf(Style, ID);
    TStyleFieldKind.kInteger: Result := IntegerOf(Style, ID);
    TStyleFieldKind.kValue: Result := Style.Value(ID);
  end;
end;

function ComputedStyleText(Style: TComputedStyle; ID: TCSSPropertyID): UnicodeString;
var Value: TCSSValue;
begin
  case ID of
    { these are written in their own way }
    P.kWebkitTextOrientation, P.kWebkitRubyPosition, P.kWebkitTextCombine: ;
    else ID := ResolveSurrogateProperty(ID, Style.WritingMode, Style.Direction);
  end;
  Value := ComputedStyleValue(Style, ID);
  if Value = nil then Result := '' else Result := Value.CssText;
end;

end.
