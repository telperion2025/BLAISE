{ blink.justification_utils - text-align: justify. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/justification_utils.*. Copyright 2024 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, SVG and text-combine-upright yet. }
unit blink.justification_utils;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.layout_unit, blink.line_info;

{ shares Space among the places of the line that may get wider. False if there are none }
function ApplyJustification(const Space: TLayoutUnit; Line: TLineInfo): Boolean;

implementation

uses
  base.strings.string_view, blink.string_view, blink.text_direction, blink.justification_opportunity,
  blink.css_value_keywords,
  blink.shape_result, blink.shape_result_spacing, blink.inline_item;

const
  { in the text it stands for a box }
  kObjectReplacementCharacter = #$FFFC;

{ where text-justify lets the text get wider }
function MethodOf(Piece: TInlineItemResult): TTextJustify;
begin
  { only what has an object has a style }
  if Piece.Item.LayoutObject = nil then
    Exit(kJustifyNone);
  case Piece.Item.Style.TextJustify of
    TCSSValueID.kNone: Result := kJustifyNone;
    TCSSValueID.kInterWord: Result := kJustifyInterWord;
    TCSSValueID.kInterCharacter, TCSSValueID.kDistribute: Result := kJustifyInterCharacter;
  else
    Result := kJustifyAuto;
  end;
end;

{ in the order in which they are seen, as what is before a letter counts }
procedure CountOpportunities(Line: TLineInfo; EndOffset: LongInt; var Spacing: TShapeResultSpacing);
var
  I: LongInt;
  Last: TInlineItemResult;

  { a hyphen at the end is not in the text }
  procedure CountHyphen;
  begin
    if Last.IsHyphenated then
      Spacing.CountOpportunities(MethodOf(Last), SV(Last.HyphenText), Line.BaseDirection);
  end;

  procedure Count(Piece: TInlineItemResult);
  var
    Start, End_: LongInt;
  begin
    { spaces that hang over get nothing }
    if (Piece.StartOffset >= EndOffset) or Piece.HasOnlyPreWrapTrailingSpaces then
      Exit;
    { text, cut at the end of the line }
    if Piece.ShapeResult <> nil then
    begin
      Start := Piece.ShapeResult.StartIndex;
      End_ := Piece.ShapeResult.EndIndex;
      if End_ > EndOffset then
        End_ := EndOffset;
      Spacing.CountOpportunities(MethodOf(Piece), SV(Copy(Spacing.Text, Start + 1, End_ - Start)), Line.BaseDirection);
    end
    { a box in the line has room beside it too }
    else if Piece.Item.ItemType = TInlineItemType.kAtomicInline then
      Spacing.CountOpportunity(MethodOf(Piece), kObjectReplacementCharacter);
  end;

begin
  if Line.Results = nil then
    Exit;
  { only the last text can end with a hyphen }
  Last := Line.Results[High(Line.Results)];
  { from right to left the last one is seen first }
  if Line.BaseDirection = TTextDirection.kRtl then
  begin
    CountHyphen;
    for I := High(Line.Results) downto 0 do
      Count(Line.Results[I]);
  end
  else
  begin
    for I := 0 to High(Line.Results) do
      Count(Line.Results[I]);
    CountHyphen;
  end;
end;

{ now each piece gets its share }
procedure Widen(Line: TLineInfo; var Spacing: TShapeResultSpacing);
var
  Piece: TInlineItemResult;
  Shape: TShapeResult;
  Before, After: TTextRunLayoutUnit;
begin
  for Piece in Line.Results do
  begin
    if Piece.HasOnlyPreWrapTrailingSpaces then
      Break;
    if Piece.ShapeResult <> nil then
    begin
      { the letters are shared with the item, so a copy is made wider }
      Shape := Piece.ShapeResult.CreateShapeResult;
      Shape.ApplyExpansion(MethodOf(Piece), Spacing, Piece.StartOffset - Shape.StartIndex);
      Piece.InlineSize := Shape.SnappedWidth;
      { the hyphen itself does not get wider }
      if Piece.IsHyphenated then
        Piece.InlineSize := Piece.InlineSize + Piece.HyphenInlineSize;
      Piece.ShapeResult := TShapeResultView.Create(Shape);
    end
    { the room is kept in finer units, and rounded here }
    else if Piece.Item.ItemType = TInlineItemType.kAtomicInline then
    begin
      Spacing.ComputeExpansionOf(MethodOf(Piece), kObjectReplacementCharacter, Before, After);
      Piece.InlineSize := Piece.InlineSize + TLayoutUnit.FromRawValue(SarLongint(Before + After, 10));
      Piece.SpacingBefore := TLayoutUnit.FromRawValue(SarLongint(Before, 10));
    end;
  end;
end;

function ApplyJustification(const Space: TLayoutUnit; Line: TLineInfo): Boolean;
var
  Spacing: TShapeResultSpacing;
  EndOffset: LongInt;
  Text: UnicodeString;
begin
  { without spaces at the end }
  EndOffset := Line.EndOffsetForJustify;
  { nothing to share }
  if Line.IsEmptyLine or (Space <= 0) or (EndOffset = Line.StartOffset) then
    Exit(False);
  Text := Line.ItemsData.Text;
  { what is behind does not belong to the line }
  if EndOffset <> Line.EndTextOffset then
    Text := Copy(Text, 1, EndOffset);
  if Text = '' then
    Exit(False);
  Spacing := TShapeResultSpacing.Create(Text);
  { first it counts, and then it knows how much each place gets }
  Spacing.BeginExpansionSetup(InlineUnitFromLayoutUnit(Space));
  CountOpportunities(Line, EndOffset, Spacing);
  Spacing.EndExpansionSetup;
  Result := Spacing.HasExpansion;
  { only if there was a place }
  if Result then
    Widen(Line, Spacing);
end;

end.
