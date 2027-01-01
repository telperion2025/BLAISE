{ blink.line_truncator - an ellipsis in place of what has no room in a line: text-overflow, and the last line of
  line-clamp. After Chromium 150's third_party/blink/renderer/core/layout/inline/line_truncator.*. Copyright 2018 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - An ellipsis in the middle, which only the names of chosen files have, comes with the controls of forms. }
unit blink.line_truncator;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.layout_unit, blink.line_info, blink.inline_box_state;

{ gives the new width }
function TruncateLine(Info: TLineInfo; const LineWidth: TLayoutUnit; Line: TLogicalLineItems;
  States: TInlineLayoutStateStack): TLayoutUnit;
{ the character, or three dots if the font hasn't got it }
function EllipsisTextFor(Info: TLineInfo): UnicodeString;

implementation

uses
  blink.text_direction, blink.font, blink.font_metrics, blink.harfbuzz_shaper, blink.shape_result,
  blink.layout_geometry,
  blink.layout_style, blink.layout_result;

function EllipsisTextFor(Info: TLineInfo): UnicodeString;
begin
  Result := '...';
  { most fonts have the character }
  if (Info.LineStyle.Font.PrimaryFont <> nil) and (Info.LineStyle.Font.PrimaryFont.GlyphForCharacter($2026) <> 0) then
    Result := #$2026;
end;

{ OOFs in it are still shown }
procedure HideChild(Child: TLogicalLineItem);
begin
  { something in it with position: absolute would be hidden too }
  if (Child.LayoutResult <> nil) and (Child.Fragment.OofDescendants <> nil) then
    Exit;
  Child.IsHiddenForPaint := True;
end;

function TruncateLine(Info: TLineInfo; const LineWidth: TLayoutUnit; Line: TLogicalLineItems;
  States: TInlineLayoutStateStack): TLayoutUnit;
var
  { the side where the text begins }
  Direction: TTextDirection;
  AvailableWidth, EllipsisWidth, Offset: TLayoutUnit;
  { the text of the ellipsis }
  Text: UnicodeString;
  Shape: TShapeResultView;
  { the part of a text that is shown }
  Child, First, Truncated, Ellipsis: TLogicalLineItem;
  Metrics: TFontHeight;
  { the item after which the ellipsis stands }
  I, Found: LongInt;

  { up to where the ellipsis is }
  procedure CutText(Source: TLogicalLineItem; const Space: TLayoutUnit);
  var
    Whole: TShapeResult;
    Fits: LongInt;
    X: Single;
  begin
    Whole := Source.ShapeResult.CreateShapeResult;
    X := Space.ToFloat;
    { in this direction the text is cut on the left }
    if Direction = TTextDirection.kRtl then
      X := Whole.Width - X;
    { how many characters have room }
    Fits := Whole.OffsetToFit(X, Direction);
    { none or all of them: it is no use to cut it }
    if (Fits = 0) or (Fits = Source.EndOffset - Source.StartOffset) then
    begin
      { the first one in the line is always seen in part }
      if Source <> First then
        Exit;
      if Fits = 0 then
        Fits := 1
      else
        Dec(Fits);
    end;
    Truncated := TLogicalLineItem.CreateCopy(Source);
    { the end or the beginning of the text goes, depending on its direction }
    if (Direction = TTextDirection.kRtl) = Whole.IsRtl then
      Truncated.EndOffset := Source.StartOffset + Fits
    else
      Truncated.StartOffset := Source.StartOffset + Fits;
    { letters are not shaped again }
    Truncated.ShapeResult := TShapeResultView.Create(Whole, Truncated.StartOffset, Truncated.EndOffset);
    Truncated.InlineSize := Truncated.ShapeResult.SnappedWidth;
  end;

  { is that the last one that is shown? }
  function EllipsizeChild: Boolean;
  var
    Space: TLayoutUnit;
  begin
    Result := False;
    { inlines and places are not looked at: what is in them is }
    if not Child.HasInFlowFragment or ((Child.LayoutResult <> nil) and Child.Fragment.IsBox and
      (Child.LayoutResult.Box.BoxType = TBoxType.kInlineBox)) then
      Exit;
    { how much room is left from where it begins }
    if Direction = TTextDirection.kLtr then
      Space := AvailableWidth - Child.Rect.Offset.InlineOffset
    else
      Space := AvailableWidth - (LineWidth - (Child.Rect.Offset.InlineOffset + Child.InlineSize));
    { it is outside of the line }
    if Space <= 0 then
    begin
      if Child <> First then
        HideChild(Child);
      Exit;
    end;
    { and beside the ellipsis }
    Space := Space - EllipsisWidth;
    { it has room for all of it }
    if Space >= Child.InlineSize then
      Exit(True);
    { for a part of it, or it must be shown }
    if (Space > 0) or (Child = First) then
    begin
      { a box cannot be cut }
      if Child.ShapeResult = nil then
        Result := Child = First
      else
      begin
        CutText(Child, Space);
        Result := Truncated <> nil;
      end;
      if Result then
        Exit;
    end;
    { no room for it and the ellipsis }
    if Child <> First then
      HideChild(Child);
  end;

begin
  Direction := Info.BaseDirection;
  AvailableWidth := Info.AvailableWidth - Info.TextIndent;
  { the ellipsis has the font of the block, and not of the text }
  Text := EllipsisTextFor(Info);
  Shape := TShapeResultView.Create(THarfBuzzShaper.Create(Text).Shape(Info.LineStyle.Font, Direction));
  EllipsisWidth := Shape.SnappedWidth;

  Truncated := nil;
  Found := -1;
  { from the end of the line to its beginning }
  if Direction = TTextDirection.kLtr then
  begin
    First := Line.FirstInFlowChild;
    for I := Line.Count - 1 downto 0 do
    begin
      Child := Line.Items[I];
      if EllipsizeChild then
      begin
        Found := I;
        Break;
      end;
    end;
  end
  else
  begin
    First := Line.LastInFlowChild;
    for I := 0 to Line.Count - 1 do
    begin
      Child := Line.Items[I];
      if EllipsizeChild then
      begin
        Found := I;
        Break;
      end;
    end;
  end;
  { nothing is shown at all }
  if Found < 0 then
    Exit(LineWidth);

  { the last one that is seen }
  Child := Line.Items[Found];
  if Truncated <> nil then
  begin
    { the part that is shown comes after the whole, which is hidden }
    Line.Insert(Found + 1, Truncated);
    States.ChildInserted(Found + 1);
    HideChild(Child);
    { the part is on the right side of the whole }
    if Direction = TTextDirection.kRtl then
      Truncated.Rect.Offset.InlineOffset := Truncated.Rect.Offset.InlineOffset + Child.InlineSize -
        Truncated.InlineSize;
    Child := Truncated;
  end;

  { right after it }
  if Direction = TTextDirection.kLtr then
    Offset := Child.Rect.Offset.InlineOffset + Child.InlineSize
  else
    Offset := Child.Rect.Offset.InlineOffset - EllipsisWidth;
  Metrics := Default(TFontHeight);
  if Info.LineStyle.Font.PrimaryFont <> nil then
    Metrics := Info.LineStyle.Font.PrimaryFont.FontMetrics.GetFontHeight(Info.LineStyle.GetFontBaseline);
  Ellipsis := TLogicalLineItem.Create;
  { it belongs to the same object, so that a click on it finds something }
  Ellipsis.LayoutObject := Child.FindLayoutObject;
  { but has the style of the block }
  Ellipsis.StyleVariant := TStyleVariant.kEllipsis;
  if Info.UseFirstLineStyle then
    Ellipsis.StyleVariant := TStyleVariant.kFirstLineEllipsis;
  Ellipsis.ShapeResult := Shape;
  Ellipsis.IsGeneratedText := True;
  Ellipsis.GeneratedText := Text;
  Ellipsis.EndOffset := Length(Text);
  { on the baseline of the line }
  Ellipsis.Rect.Offset := TLogicalOffset.Create(Offset, -Metrics.Ascent);
  Ellipsis.Rect.Size := TLogicalSize.Create(EllipsisWidth, Metrics.LineHeight);
  Ellipsis.InlineSize := EllipsisWidth;
  Ellipsis.BidiLevel := 0;
  Line.Add(Ellipsis);
  { the line may be longer than before, as the ellipsis is behind it }
  Result := MaxUnit(Offset + EllipsisWidth, LineWidth);
end;

end.
