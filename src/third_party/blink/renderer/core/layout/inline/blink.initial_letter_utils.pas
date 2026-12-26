{ blink.initial_letter_utils - initial-letter: the first letter of a paragraph over several lines. After Chromium
  150's third_party/blink/renderer/core/layout/inline/initial_letter_utils.*. Copyright 2022 The Chromium Authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.initial_letter_utils;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses
  blink.layout_unit, blink.font_metrics, blink.layout_geometry, blink.exclusion_space, blink.line_info,
  blink.inline_box_state;

{ in the box of the letter: as wide as what is drawn of it }
function CalculateInitialLetterBoxInlineSize(Line: TLineInfo): TLayoutUnit;
{ there too: as high as what is drawn of it }
function AdjustInitialLetterInTextPosition(Line: TLogicalLineItems): TFontHeight;
{ in the first line of the paragraph: puts the box where it belongs, and gives what other lines go around }
function PostPlaceInitialLetterBox(const LineMetrics: TFontHeight; const Margins: TBoxStrut; Line: TLogicalLineItems;
  const LineOrigin: TBfcOffset; Info: TLineInfo): TExclusionArea;

implementation

uses
  Math, blink.text_direction, blink.writing_mode, blink.length_functions, blink.css_value, blink.css_primitive_value,
  blink.css_value_keywords, blink.computed_style, blink.layout_style, blink.shape_result, blink.layout_result,
  blink.inline_item;

type
  TInitialLetter = record
    Size: Single;
    Sink: LongInt;
    IsRaise, IsIntegerSink: Boolean;
  end;

function InitialLetterOf(Style: TComputedStyle): TInitialLetter;
var
  Value, Second: TCSSValue;
begin
  Result := Default(TInitialLetter);
  Value := Style.InitialLetter;
  Second := nil;
  if Value is TCSSValueList then
  begin
    if TCSSValueList(Value).Count > 1 then
      Second := TCSSValueList(Value)[1];
    Value := TCSSValueList(Value)[0];
  end;
  if Value is TCSSPrimitiveValue then
    Result.Size := TCSSPrimitiveValue(Value).ComputeNumber(nil);
  if Second is TCSSPrimitiveValue then
  begin
    Result.IsIntegerSink := True;
    Result.Sink := Round(TCSSPrimitiveValue(Second).ComputeNumber(nil));
  end
  else if (Second <> nil) and IsWordValue(Second, TCSSValueID.kRaise) then
  begin
    Result.IsRaise := True;
    Result.Sink := 1;
  end
  else
    Result.Sink := Floor(Result.Size);
end;

function InkBounds(Shape: TShapeResultView; Style: TComputedStyle; out Baseline: TLayoutUnit): TLogicalRect;
var
  Bounds: TPhysicalRect;
begin
  Bounds := TPhysicalRect.EnclosingRect(Shape.ComputeInkBounds);
  Baseline := LayoutUnit(Style.Font.PrimaryFont.FontMetrics.Ascent);
  Result := TLogicalRect.Create(Bounds.Left, Bounds.Top + Baseline, Bounds.Width, Bounds.Height);
end;

function StandsUpright(Style: TComputedStyle): Boolean;
begin
  Result := IsHorizontalTypographicMode(Style.GetWritingMode) or (Style.TextOrientation = TCSSValueID.kSideways);
end;

function CalculateInitialLetterBoxInlineSize(Line: TLineInfo): TLayoutUnit;
var
  Piece: TInlineItemResult;
  Baseline: TLayoutUnit;
begin
  Result := Line.TextIndent;
  for Piece in Line.Results do
    if (Piece.ShapeResult = nil) or (Piece.Item.ItemType <> TInlineItemType.kText) then
      Result := Result + Piece.InlineSize
    else
      Result := Result + InkBounds(Piece.ShapeResult, Piece.Item.Style, Baseline).Size.InlineSize;
end;

function AdjustInitialLetterInTextPosition(Line: TLogicalLineItems): TFontHeight;
var
  Item: TLogicalLineItem;
  Style: TComputedStyle;
  Bounds: TLogicalRect;
  Baseline, Ascent: TLayoutUnit;
begin
  Result := TFontHeight.Empty;
  for Item in Line.Items do
  begin
    if (Item.ShapeResult = nil) or (Item.Item = nil) or (Item.Item.ItemType <> TInlineItemType.kText) then
      Continue;
    Style := Item.Style;
    Bounds := InkBounds(Item.ShapeResult, Style, Baseline);
    Item.Rect.Offset.InlineOffset := Item.Rect.Offset.InlineOffset - Bounds.Offset.InlineOffset;
    Item.Rect.Offset.BlockOffset :=
      -Style.Font.PrimaryFont.FontMetrics.GetFontHeight(Style.GetFontBaseline).Ascent;
    Item.InlineSize := Bounds.Size.InlineSize;
    if StandsUpright(Style) then
      Ascent := Baseline - Bounds.Offset.BlockOffset
    else
      Ascent := TLayoutUnit.FromFloatFloor((Bounds.Size.BlockSize / 2).ToFloat);
    Result.Unite(TFontHeight.Create(Ascent, Bounds.Size.BlockSize - Ascent));
  end;
end;

{ from the upper side of the line. StartAdjust: how far the letter stands out above it }
function BoxBlockOffset(Fragment: TPhysicalBoxFragment; const BlockSize: TLayoutUnit; Paragraph: TComputedStyle;
  out StartAdjust: TLayoutUnit): TLayoutUnit;
var
  Letter: TInitialLetter;
  LineHeight, Ascent: TLayoutUnit;
  Size, Sink: LongInt;
  Metrics: TFontHeight;
begin
  Letter := InitialLetterOf(Fragment.Style);
  LineHeight := Paragraph.ComputedLineHeight;
  Size := Ceil(Letter.Size);
  if Letter.IsRaise or Letter.IsIntegerSink then
    Sink := Letter.Sink
  else
    Sink := Size;
  StartAdjust := LayoutUnit(0);
  if Size < Sink then
    Exit(LineHeight * Sink - BlockSize);
  StartAdjust := LineHeight * (Size - Sink);
  if not StandsUpright(Fragment.Style) then
    Exit((LineHeight * Size - BlockSize) / 2);
  Ascent := Fragment.FirstBaseline.ValueOr(LayoutUnit(0));
  if Paragraph.GetWritingDirection.IsFlippedLines then
    Ascent := BlockSize - Ascent;
  Metrics := Paragraph.Font.PrimaryFont.FontMetrics.GetFontHeight(Paragraph.GetFontBaseline);
  Metrics.AddLeading(CalculateLeadingSpace(LineHeight, Metrics));
  Result := LayoutUnit(LineHeight.ToFloat * Letter.Size) - Ascent - Metrics.Descent;
end;

function PostPlaceInitialLetterBox(const LineMetrics: TFontHeight; const Margins: TBoxStrut; Line: TLogicalLineItems;
  const LineOrigin: TBfcOffset; Info: TLineInfo): TExclusionArea;
var
  Item: TLogicalLineItem;
  Mode: TWritingDirectionMode;
  Size, MarginBox: TLogicalSize;
  StartAdjust, BlockOffset, Adjusted, InlineOffset: TLayoutUnit;
  Start, End_: TBfcOffset;
  FloatType: TFloatType;
begin
  for Item in Line.Items do
    if Item.IsInitialLetterBox then
      Break;
  Mode := Info.LineStyle.GetWritingDirection;
  Size := Item.Fragment.LogicalSize(Mode);
  BlockOffset := BoxBlockOffset(Item.LayoutResult.Box, Size.BlockSize, Info.LineStyle, StartAdjust) +
    Margins.BlockStart;
  Info.InitialLetterBlockStartAdjustment := StartAdjust;
  Adjusted := BlockOffset - StartAdjust;
  if Mode.IsFlippedLines then
    Adjusted := Info.LineStyle.ComputedLineHeight - Adjusted - Size.BlockSize;
  Item.Rect.Offset.BlockOffset := Adjusted - LineMetrics.Ascent;

  InlineOffset := Item.Rect.Offset.InlineOffset;
  MarginBox := TLogicalSize.Create((Size.InlineSize + Margins.InlineSum).ClampNegativeToZero,
    (Size.BlockSize + Margins.BlockSum).ClampNegativeToZero);
  if Mode.Direction = TTextDirection.kLtr then
  begin
    FloatType := TFloatType.kLeft;
    Start.LineOffset := LineOrigin.LineOffset + InlineOffset - Margins.InlineStart;
  end
  else
  begin
    FloatType := TFloatType.kRight;
    Start.LineOffset := LineOrigin.LineOffset + InlineOffset + Size.InlineSize - MarginBox.InlineSize +
      Margins.InlineEnd;
  end;
  Start.BlockOffset := LineOrigin.BlockOffset + MinUnit(BlockOffset - Margins.BlockStart, LayoutUnit(0));
  End_ := TBfcOffset.Create(Start.LineOffset + MarginBox.InlineSize,
    LineOrigin.BlockOffset + BlockOffset - Margins.BlockStart + MarginBox.BlockSize);
  Result := TExclusionArea.CreateForInitialLetterBox(TBfcRect.Create(Start, End_), FloatType);
  Info.InitialLetterBoxBlockSize := Result.Rect.BlockSize;
end;

end.
