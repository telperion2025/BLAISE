{ blink.text_painter - the letters of a line, with all that is drawn with them, and the marks of lists. After Chromium
  150's third_party/blink/renderer/core/paint/text_fragment_painter.cc, text_painter.cc and line_relative_rect.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is
  different here:
  - Not here: selected text, marks for spelling and for what was searched, and the caret.
  - Not here yet: the marks of text-emphasis, text that is combined or fitted, and SVG. }
unit blink.text_painter;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  gfx.geometry, blink.layout_geometry, blink.layout_result, cc.paint_op_buffer;

{ is there anything to draw? }
function IsTextVisible(Item: TFragmentItem): Boolean;
{ where the text at ItemIndex is. ParentOffset: of the line or the inline box that it is in. Both are in Container, and
  PaintOffset is that of Container }
function TextRectOf(Item: TFragmentItem; const ParentOffset, PaintOffset: TPhysicalOffset): TPhysicalRect;
{ letters may reach out of their rectangle }
function TextVisualRect(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Rect: TPhysicalRect): TRect;
{ IsTextClip: only the shape is wanted, in black }
procedure PaintText(Context: TPaintRecorder; Container: TPhysicalBoxFragment; ItemIndex: LongInt;
  const Rect: TPhysicalRect; const PaintOffset: TPhysicalOffset; IsTextClip: Boolean);

implementation

uses
  gfx.transform, blink.color, blink.computed_style, blink.css_value, blink.css_value_keywords,
  blink.float_rounded_rect, blink.font, blink.graphics_context, blink.layout_object, blink.layout_style,
  blink.layout_unit, blink.list_marker, blink.shadow, blink.shape_result_bloberizer, blink.simple_font_data,
  blink.style_color, blink.text_decoration_painter, blink.text_direction, blink.writing_mode,
  skia.paint, skia.path, skia.rect;

type
  Kw = TCSSValueID;

function IsTextVisible(Item: TFragmentItem): Boolean;
begin
  Result := not Item.IsHiddenForPaint and (Item.ShapeResult <> nil) and
    (Item.TextType <> TTextItemType.kFlowControl) and
    (Item.Style.Visibility = Kw.kVisible);
end;

function TextRectOf(Item: TFragmentItem; const ParentOffset, PaintOffset: TPhysicalOffset): TPhysicalRect;
begin
  { lines begin on whole pixels, so that letters of all lines look the same }
  Result := Item.Rect;
  Result.Offset.Left := PaintOffset.Left + Item.Rect.Left;
  Result.Offset.Top := LayoutUnit((PaintOffset.Top + ParentOffset.Top).Round) + (Item.Rect.Top - ParentOffset.Top);
end;

{ Outsets are those of the page, and Ink is as if the text were horizontal }
procedure ExpandForShadow(var Ink: TPhysicalRect; const Outsets: TOutsetsF; Mode: TWritingMode);
var
  Top, Right, Bottom, Left: TLayoutUnit;

  function Reach(Value: Single): TLayoutUnit;
  begin
    if Value < 0 then
      Value := 0;
    Result := TLayoutUnit.FromFloatCeil(Value);
  end;

begin
  Top := Reach(Outsets.Top);
  Right := Reach(Outsets.Right);
  Bottom := Reach(Outsets.Bottom);
  Left := Reach(Outsets.Left);
  if Mode = TWritingMode.kSidewaysLr then
    Ink.Expand(TPhysicalBoxStrut.Create(Left, Top, Right, Bottom))
  else if not IsHorizontalWritingMode(Mode) then
    Ink.Expand(TPhysicalBoxStrut.Create(Right, Bottom, Left, Top))
  else
    Ink.Expand(TPhysicalBoxStrut.Create(Top, Right, Bottom, Left));
end;

function TextVisualRect(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Rect: TPhysicalRect): TRect;
var
  Item: TFragmentItem;
  Style: TComputedStyle;
  { as if the text were horizontal }
  Ink: TPhysicalRect;
  Text: TDecoratedText;
  Lines: TRectF;
  Shadows: TShadows;
  Around: TOutsetsF;
  I: LongInt;
begin
  Item := Container.Items.Items[ItemIndex];
  Style := Item.Style;
  Ink := TPhysicalRect.Create(LayoutUnit(0), LayoutUnit(0), LayoutUnit(0), LayoutUnit(0));
  if not Style.Font.ShouldSkipDrawing then
    Ink := TPhysicalRect.EnclosingRect(Item.ShapeResult.ComputeInkBounds);
  if Style.Font.PrimaryFont <> nil then
    Ink.Offset.Top := Ink.Offset.Top + Style.Font.PrimaryFont.FontMetrics.FixedAscent;
  if Style.WebkitTextStrokeWidth <> 0 then
    Ink.Inflate(TLayoutUnit.FromFloatCeil(Style.WebkitTextStrokeWidth / 2));
  if HasTextDecorations(Style) then
  begin
    Text := Default(TDecoratedText);
    Text.Container := Container;
    Text.ItemIndex := ItemIndex;
    Text.Left := Item.Rect.Left;
    Text.Top := Item.Rect.Top;
    Text.Width := Ink.Size.Width;
    Lines := TDecorationPainter.BoundsOf(Text);
    Lines.Offset(-Text.Left.ToFloat, -Text.Top.ToFloat);
    Ink.Unite(TPhysicalRect.EnclosingRect(Lines));
  end;
  Shadows := ShadowsOf(Style.TextShadow, Style);
  if Shadows <> nil then
  begin
    Around := TOutsetsF.Create(0);
    for I := 0 to High(Shadows) do
      Around.SetToMax(Shadows[I].Outsets);
    ExpandForShadow(Ink, Around, Style.GetWritingMode);
  end;
  Ink := TWritingModeConverter.Create(TWritingDirectionMode.Create(Style.GetWritingMode, TTextDirection.kLtr),
    Rect.Size).ToPhysical(TLogicalRect.Create(Ink.Offset.Left, Ink.Offset.Top, Ink.Size.Width, Ink.Size.Height));
  Ink.Unite(TPhysicalRect.Create(TPhysicalOffset.Create(LayoutUnit(0), LayoutUnit(0)), Rect.Size));
  Ink.Offset := Ink.Offset + Rect.Offset;
  Result := ToEnclosingRect(Ink);
end;

{ --- marks of lists }

function DisclosurePath(Style: TComputedStyle; const Rect: TRectF; IsOpen: Boolean): TSkPath;
type
  TCorners = array[0..2] of TSkPoint;
const
  kLeft: TCorners = ((X: 1; Y: 0), (X: 0.14; Y: 0.5), (X: 1; Y: 1));
  kRight: TCorners = ((X: 0; Y: 0), (X: 0.86; Y: 0.5), (X: 0; Y: 1));
  kUp: TCorners = ((X: 0; Y: 0.93), (X: 0.5; Y: 0.07), (X: 1; Y: 0.93));
  kDown: TCorners = ((X: 0; Y: 0.07), (X: 0.5; Y: 0.93), (X: 1; Y: 0.07));
var
  Mode: TWritingDirectionMode;
  Side: TPhysicalDirection;
  Corners: TCorners;
  I: LongInt;
begin
  Mode := Style.GetWritingDirection;
  if IsOpen then
    Side := Mode.BlockEnd
  else
    Side := Mode.InlineEnd;
  case Side of
    TPhysicalDirection.kLeft: Corners := kLeft;
    TPhysicalDirection.kRight: Corners := kRight;
    TPhysicalDirection.kUp: Corners := kUp;
  else
    Corners := kDown;
  end;
  for I := 0 to 2 do
    Corners[I] := TSkPoint.Make(Single(Corners[I].X * Rect.Width) + Rect.X,
      Single(Corners[I].Y * Rect.Height) + Rect.Y);
  Result := TSkPath.MakePolygon(@Corners[0], 3, True);
end;

procedure PaintSymbol(Context: TPaintRecorder; Item: TFragmentItem; const Rect: TPhysicalRect);
var
  Name: UnicodeString;
  Where: TPhysicalRect;
  Snapped: TRect;
  Color: TColor;
begin
  Name := SymbolNameOf(Item.LayoutObject);
  Color := Item.Style.CurrentColor;
  Where := RelativeSymbolMarkerRect(Item.Style, Name, Rect.Size.Width);
  Where.Offset := Where.Offset + Rect.Offset;
  Snapped := ToPixelSnappedRect(Where);
  if Name = 'disc' then
    Context.DrawOval(ToSkRect(Snapped), TPaintFlags.Make(Color.ToSkColor4f, True))
  else if Name = 'circle' then
    Context.DrawOval(ToSkRect(Snapped), MakeStrokeFlags(Color, 1))
  else if Name = 'square' then
    Context.FillRect(Snapped, Color)
  else
    Context.FillPath(DisclosurePath(Item.Style, Where.ToRectF, Name = 'disclosure-open'), Color);
end;

{ --- letters }

function StrokesFirst(Style: TComputedStyle): Boolean;
var
  Order: TCSSValue;
  I: LongInt;
begin
  Order := Style.PaintOrder;
  if IsWordValue(Order, Kw.kStroke) then
    Exit(True);
  Result := False;
  if Order is TCSSValueList then
    for I := 0 to TCSSValueList(Order).Count - 1 do
    begin
      if IsWordValue(TCSSValueList(Order)[I], Kw.kFill) then
        Exit(False);
      if IsWordValue(TCSSValueList(Order)[I], Kw.kStroke) then
        Exit(True);
    end;
end;

type
  { with vertical text turned, so that its lines go across }
  TLineRect = record
    Left, Over, InlineSize, BlockSize: TLayoutUnit;
    function ToPhysical(Mode: TWritingMode): TTransform;
  end;

function TLineRect.ToPhysical(Mode: TWritingMode): TTransform;
begin
  if Mode <> TWritingMode.kSidewaysLr then
    Result := TTransform.Affine(0, 1, -1, 0, (Left + Over + BlockSize).ToFloat, (Over - Left).ToFloat)
  else
    Result := TTransform.Affine(0, -1, 1, 0, (Left - Over).ToFloat, (Left + Over + InlineSize).ToFloat);
end;

procedure DrawLetters(Context: TPaintRecorder; Style: TComputedStyle; const Blobs: TTextBlobs; X, Y: Single;
  const Looper: TDrawLooper; IsTextClip: Boolean);
var
  Fill, Stroke: TColor;
  StrokeWidth: Single;
  Pass: LongInt;
  Flags: TPaintFlags;
begin
  StrokeWidth := Style.WebkitTextStrokeWidth;
  if IsTextClip then
  begin
    Fill := TColor.FromRGB(0, 0, 0);
    Stroke := Fill;
  end
  else
  begin
    Fill := ResolveColor(Style.WebkitTextFillColor, Style.CurrentColor);
    Stroke := ResolveColor(Style.WebkitTextStrokeColor, Style.CurrentColor);
  end;
  for Pass := 0 to 1 do
    if (Pass = 0) xor (not IsTextClip and StrokesFirst(Style)) then
    begin
      Flags := TPaintFlags.Make(Fill.ToSkColor4f, True);
      Flags.Looper := Looper;
      DrawTextBlobs(Context, Blobs, X, Y, Flags);
    end
    else if StrokeWidth > 0 then
    begin
      Flags := MakeStrokeFlags(Stroke, StrokeWidth);
      { the letters have the shadow already }
      DrawTextBlobs(Context, Blobs, X, Y, Flags);
    end;
end;

procedure PaintText(Context: TPaintRecorder; Container: TPhysicalBoxFragment; ItemIndex: LongInt;
  const Rect: TPhysicalRect; const PaintOffset: TPhysicalOffset; IsTextClip: Boolean);
var
  Item: TFragmentItem;
  Style: TComputedStyle;
  Font: TSimpleFontData;
  Mode: TWritingMode;
  Line: TLineRect;
  Ascent: LongInt;
  X, Y: Single;
  Blobs: TTextBlobs;
  HasLines, IsTurned: Boolean;
  Looper: TDrawLooper;
  Decorated: TDecoratedText;
  Lines: TDecorationPainter;
begin
  Item := Container.Items.Items[ItemIndex];
  Style := Item.Style;
  if Item.TextType = TTextItemType.kSymbolMarker then
  begin
    PaintSymbol(Context, Item, Rect);
    Exit;
  end;
  if Style.Font.ShouldSkipDrawing then
    Exit;
  Mode := Style.GetWritingMode;
  IsTurned := not IsHorizontalWritingMode(Mode);
  Line.Left := Rect.Offset.Left;
  Line.Over := Rect.Offset.Top;
  Line.InlineSize := Rect.Size.Width;
  Line.BlockSize := Rect.Size.Height;
  if IsTurned then
  begin
    Line.InlineSize := Rect.Size.Height;
    Line.BlockSize := Rect.Size.Width;
    Context.Save;
    Context.Concat(Line.ToPhysical(Mode).ToSkMatrix);
  end;
  Font := Style.Font.PrimaryFont;
  Ascent := 0;
  if Font <> nil then
    Ascent := Font.FontMetrics.Ascent;
  X := Rect.Offset.Left.ToFloat;
  Y := (Rect.Offset.Top + Ascent).ToFloat;
  Blobs := TextBlobsOf(Item.ShapeResult);
  HasLines := HasTextDecorations(Style);
  Looper := nil;
  if not IsTextClip then
    Looper := TextShadowLooper(Style, not HasLines);
  Lines := nil;
  if HasLines then
  begin
    { shadows are below the lines too }
    if Looper <> nil then
      DrawLetters(Context, Style, Blobs, X, Y, Looper, IsTextClip);
    Looper := nil;
    Decorated.Container := Container;
    Decorated.ItemIndex := ItemIndex;
    Decorated.PaintOffset := PaintOffset;
    Decorated.Left := Line.Left;
    Decorated.Top := Line.Over;
    Decorated.Width := Line.InlineSize;
    Decorated.OriginX := X;
    Decorated.OriginY := Y;
    Decorated.IsTextClip := IsTextClip;
    Lines := TDecorationPainter.Create(Context, Decorated);
    Lines.PaintExceptLineThrough;
  end;
  DrawLetters(Context, Style, Blobs, X, Y, Looper, IsTextClip);
  if Lines <> nil then
    Lines.PaintOnlyLineThrough;
  Lines.Free;
  if IsTurned then
    Context.Restore;
end;

end.
