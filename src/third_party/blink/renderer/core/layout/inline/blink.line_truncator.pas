{ blink.line_truncator - an ellipsis in place of what has no room in a line: text-overflow, and the last line of
  line-clamp. After Chromium 150's third_party/blink/renderer/core/layout/inline/line_truncator.*. Copyright 2018 The
  Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - An ellipsis in the middle, which only the names of chosen files have, comes with the controls of forms. }
unit blink.line_truncator;
{$mode delphi}{$H+}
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
  if (Info.LineStyle.Font.PrimaryFont <> nil) and (Info.LineStyle.Font.PrimaryFont.GlyphForCharacter($2026) <> 0) then
    Result := #$2026;
end;

{ OOFs in it are still shown }
procedure HideChild(Child: TLogicalLineItem);
begin
  if (Child.LayoutResult <> nil) and (Child.Fragment.OofDescendants <> nil) then
    Exit;
  Child.IsHiddenForPaint := True;
end;

function TruncateLine(Info: TLineInfo; const LineWidth: TLayoutUnit; Line: TLogicalLineItems;
  States: TInlineLayoutStateStack): TLayoutUnit;
var
  Direction: TTextDirection;
  AvailableWidth, EllipsisWidth, Offset: TLayoutUnit;
  Text: UnicodeString;
  Shape: TShapeResultView;
  Child, First, Truncated, Ellipsis: TLogicalLineItem;
  Metrics: TFontHeight;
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
    if Direction = TTextDirection.kRtl then
      X := Whole.Width - X;
    Fits := Whole.OffsetToFit(X, Direction);
    if (Fits = 0) or (Fits = Source.EndOffset - Source.StartOffset) then
    begin
      if Source <> First then
        Exit;
      if Fits = 0 then
        Fits := 1
      else
        Dec(Fits);
    end;
    Truncated := TLogicalLineItem.CreateCopy(Source);
    if (Direction = TTextDirection.kRtl) = Whole.IsRtl then
      Truncated.EndOffset := Source.StartOffset + Fits
    else
      Truncated.StartOffset := Source.StartOffset + Fits;
    Truncated.ShapeResult := TShapeResultView.Create(Whole, Truncated.StartOffset, Truncated.EndOffset);
    Truncated.InlineSize := Truncated.ShapeResult.SnappedWidth;
  end;

  { is that the last one that is shown? }
  function EllipsizeChild: Boolean;
  var
    Space: TLayoutUnit;
  begin
    Result := False;
    if not Child.HasInFlowFragment or ((Child.LayoutResult <> nil) and Child.Fragment.IsBox and
      (Child.LayoutResult.Box.BoxType = TBoxType.kInlineBox)) then
      Exit;
    if Direction = TTextDirection.kLtr then
      Space := AvailableWidth - Child.Rect.Offset.InlineOffset
    else
      Space := AvailableWidth - (LineWidth - (Child.Rect.Offset.InlineOffset + Child.InlineSize));
    if Space <= 0 then
    begin
      if Child <> First then
        HideChild(Child);
      Exit;
    end;
    Space := Space - EllipsisWidth;
    if Space >= Child.InlineSize then
      Exit(True);
    if (Space > 0) or (Child = First) then
    begin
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
    if Child <> First then
      HideChild(Child);
  end;

begin
  Direction := Info.BaseDirection;
  AvailableWidth := Info.AvailableWidth - Info.TextIndent;
  Text := EllipsisTextFor(Info);
  Shape := TShapeResultView.Create(THarfBuzzShaper.Create(Text).Shape(Info.LineStyle.Font, Direction));
  EllipsisWidth := Shape.SnappedWidth;

  Truncated := nil;
  Found := -1;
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
  if Found < 0 then
    Exit(LineWidth);

  Child := Line.Items[Found];
  if Truncated <> nil then
  begin
    { the part that is shown comes after the whole, which is hidden }
    Line.Insert(Found + 1, Truncated);
    States.ChildInserted(Found + 1);
    HideChild(Child);
    if Direction = TTextDirection.kRtl then
      Truncated.Rect.Offset.InlineOffset := Truncated.Rect.Offset.InlineOffset + Child.InlineSize -
        Truncated.InlineSize;
    Child := Truncated;
  end;

  if Direction = TTextDirection.kLtr then
    Offset := Child.Rect.Offset.InlineOffset + Child.InlineSize
  else
    Offset := Child.Rect.Offset.InlineOffset - EllipsisWidth;
  Metrics := Default(TFontHeight);
  if Info.LineStyle.Font.PrimaryFont <> nil then
    Metrics := Info.LineStyle.Font.PrimaryFont.FontMetrics.GetFontHeight(Info.LineStyle.GetFontBaseline);
  Ellipsis := TLogicalLineItem.Create;
  Ellipsis.LayoutObject := Child.FindLayoutObject;
  Ellipsis.StyleVariant := TStyleVariant.kEllipsis;
  if Info.UseFirstLineStyle then
    Ellipsis.StyleVariant := TStyleVariant.kFirstLineEllipsis;
  Ellipsis.ShapeResult := Shape;
  Ellipsis.IsGeneratedText := True;
  Ellipsis.GeneratedText := Text;
  Ellipsis.EndOffset := Length(Text);
  Ellipsis.Rect.Offset := TLogicalOffset.Create(Offset, -Metrics.Ascent);
  Ellipsis.Rect.Size := TLogicalSize.Create(EllipsisWidth, Metrics.LineHeight);
  Ellipsis.InlineSize := EllipsisWidth;
  Ellipsis.BidiLevel := 0;
  Line.Add(Ellipsis);
  Result := MaxUnit(Offset + EllipsisWidth, LineWidth);
end;

end.
