{ blink.text_painter - the letters of a line, with all that is drawn with them, and the marks of lists. After Chromium
  150's third_party/blink/renderer/core/paint/text_fragment_painter.cc, text_painter.cc and line_relative_rect.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is
  different here:
  - Of ::selection only the two colours count, not its lines and shadows. A rule for ::selection that fits an element
    further out counts only if none fits nearer to the text; Chromium lets the inner ones inherit from the outer ones.
  - Not here: marks for spelling and for what was searched. The caret is in blink.fragment_painter.
  - Not here yet: the marks of text-emphasis, and text that is combined or fitted. }
unit blink.text_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.affine_transform, blink.computed_style, blink.layout_geometry, blink.layout_object,
  blink.layout_result, blink.text_decoration_painter, cc.paint_op_buffer;

type
  { how AnObject, an inline or a whole text in an svg, wants what is drawn for it. ShaderTransform: what is drawn is
    drawn with the inverse of it. Letters are as much larger as the scale of AnObject says }
  TMakeSVGTextPaints = function(AnObject: TLayoutObject; TextStyle: TComputedStyle;
    const ShaderTransform: TAffineTransform): TSVGTextPaints of object;

var
  { which part of an item somebody has marked, as places in the row of its block. See blink.selection }
  MarkedPart: function(Items: TFragmentItems; Index: LongInt; out Start, Stop: LongInt): Boolean;
  { the style of ::selection for a text, or nil if the page has none for it. See blink.page_layout }
  StyleOfMarked: function(Text: TLayoutObject): TComputedStyle;

{ is there anything to draw? }
function IsTextVisible(Item: TFragmentItem): Boolean;
{ where the text at ItemIndex is. ParentOffset: of the line or the inline box that it is in. Both are in Container, and
  PaintOffset is that of Container }
function TextRectOf(Item: TFragmentItem; const ParentOffset, PaintOffset: TPhysicalOffset): TPhysicalRect;
{ letters may reach out of their rectangle, which is as large as Size: how far, from its corner }
function TextInkOverflow(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Size: TPhysicalSize): TPhysicalRect;
{ the same around Rect, in whole pixels }
function TextVisualRect(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Rect: TPhysicalRect): TRect;
{ IsTextClip: only the shape is wanted, in black }
procedure PaintText(Context: TPaintRecorder; Container: TPhysicalBoxFragment; ItemIndex: LongInt;
  const Rect: TPhysicalRect; const PaintOffset: TPhysicalOffset; IsTextClip: Boolean);
{ does paint-order put the stroke before the fill? }
function StrokesFirst(Style: TComputedStyle): Boolean;
{ of a text in an svg }
procedure PaintTextInSVG(Context: TPaintRecorder; Container: TPhysicalBoxFragment; ItemIndex: LongInt;
  const MakePaints: TMakeSVGTextPaints);

implementation

uses
  gfx.transform, blink.color, blink.css_value, blink.css_value_keywords,
  blink.float_rounded_rect, blink.font, blink.graphics_context, blink.layout_style,
  blink.layout_unit, blink.list_marker, blink.shadow, blink.shape_result_bloberizer, blink.simple_font_data,
  blink.style_color, blink.svg_text_layout_algorithm, blink.text_direction, blink.text_places, blink.writing_mode,
  skia.paint, skia.path, skia.rect;

type
  Kw = TCSSValueID;

{ a line break and such are items too, but there is nothing to see of them }
function IsTextVisible(Item: TFragmentItem): Boolean;
begin
  Result := not Item.IsHiddenForPaint and (Item.ShapeResult <> nil) and
    (Item.TextType <> TTextItemType.kFlowControl) and
    (Item.Style.Visibility = Kw.kVisible);
end;

{ in the space of what is drawn }
{ The rectangle of what is marked in an item, or an empty one. The item begins at Left and Over and is Height high, as
  the text runs. What is marked is as high as the line. }
function MarkedRect(Container: TPhysicalBoxFragment; ItemIndex: LongInt; Left, Over, Height: Single): TRectF;
var
  Start, Stop, Line: LongInt;
  From, To_, Swap: Single;
  Item: TFragmentItem;
begin
  Result := Default(TRectF);
  if not Assigned(MarkedPart) or not MarkedPart(Container.Items, ItemIndex, Start, Stop) then
    Exit;
  From := DistanceInItem(Container.Items, ItemIndex, Start);
  To_ := DistanceInItem(Container.Items, ItemIndex, Stop);
  { from right to left }
  if From > To_ then
  begin
    Swap := From;
    From := To_;
    To_ := Swap;
  end;
  Result := TRectF.Create(Left + From, Over, To_ - From, Height);
  { the line around it. Upright lines are left as they are }
  Item := Container.Items.Items[ItemIndex];
  if not Item.Style.IsHorizontalWritingMode then
    Exit;
  Line := ItemIndex;
  while (Line >= 0) and (Container.Items.Items[Line].ItemType <> TFragmentItemType.kLine) do
    Dec(Line);
  if Line < 0 then
    Exit;
  Result.Y := Result.Y + (Container.Items.Items[Line].Rect.Top - Item.Rect.Top).ToFloat;
  Result.Height := Container.Items.Items[Line].Rect.Height.ToFloat;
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

  { whole parts of a pixel, and never inwards }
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
  { each side of the page is another side of the text }
  if Mode = TWritingMode.kSidewaysLr then
    Ink.Expand(TPhysicalBoxStrut.Create(Left, Top, Right, Bottom))
  { turned clockwise }
  else if not IsHorizontalWritingMode(Mode) then
    Ink.Expand(TPhysicalBoxStrut.Create(Right, Bottom, Left, Top))
  else
    Ink.Expand(TPhysicalBoxStrut.Create(Top, Right, Bottom, Left));
end;

function TextInkOverflow(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Size: TPhysicalSize): TPhysicalRect;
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
  { all is measured along the text and turned at the end }
  Item := Container.Items.Items[ItemIndex];
  Style := Item.Style;
  Ink := TPhysicalRect.Create(LayoutUnit(0), LayoutUnit(0), LayoutUnit(0), LayoutUnit(0));
  if not Style.Font.ShouldSkipDrawing then
    { the letters come out of their box in some fonts, such as in italics }
    Ink := TPhysicalRect.EnclosingRect(Item.ShapeResult.ComputeInkBounds);
  { from the base line to the top of the text }
  if Style.Font.PrimaryFont <> nil then
    Ink.Offset.Top := Ink.Offset.Top + Style.Font.PrimaryFont.FontMetrics.FixedAscent;
  { half of the stroke is outside of the letter }
  if Style.WebkitTextStrokeWidth <> 0 then
    Ink.Inflate(TLayoutUnit.FromFloatCeil(Style.WebkitTextStrokeWidth / 2));
  { underlines can be far below }
  if HasTextDecorations(Style) then
  begin
    { only the place of the text is needed for this }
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
  { the largest reach of all shadows on each side }
  Shadows := ShadowsOf(Style.TextShadow, Style);
  if Shadows <> nil then
  begin
    Around := TOutsetsF.Create(0);
    for I := 0 to High(Shadows) do
      Around.SetToMax(Shadows[I].Outsets);
    ExpandForShadow(Ink, Around, Style.GetWritingMode);
  end;
  { back to the directions of the page }
  Ink := TWritingModeConverter.Create(TWritingDirectionMode.Create(Style.GetWritingMode, TTextDirection.kLtr),
    Size).ToPhysical(TLogicalRect.Create(Ink.Offset.Left, Ink.Offset.Top, Ink.Size.Width, Ink.Size.Height));
  { at least the rectangle itself }
  Ink.Unite(TPhysicalRect.Create(TPhysicalOffset.Create(LayoutUnit(0), LayoutUnit(0)), Size));
  Result := Ink;
end;

function TextVisualRect(Container: TPhysicalBoxFragment; ItemIndex: LongInt; const Rect: TPhysicalRect): TRect;
var
  Marked: TRectF;
begin
  Result := ToEnclosingRect(TextInkOverflow(Container, ItemIndex, Rect.Size) + Rect.Offset);
  if not Container.Items.Items[ItemIndex].Style.IsHorizontalWritingMode then
    Exit;
  Marked := MarkedRect(Container, ItemIndex, Rect.Left.ToFloat, Rect.Top.ToFloat, Rect.Height.ToFloat);
  if not Marked.IsEmpty then
    Result.Union(gfx.geometry.ToEnclosingRect(Marked));
end;

{ --- marks of lists }

{ the triangle beside the element details, which points to where it will open }
function DisclosurePath(Style: TComputedStyle; const Rect: TRectF; IsOpen: Boolean): TSkPath;
type
  TCorners = array[0..2] of TSkPoint;
{ the corners, from 0 to 1 }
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
  { closed it points along the line, open to the next line }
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

{ a disc, a circle, a square or a triangle }
procedure PaintSymbol(Context: TPaintRecorder; Item: TFragmentItem; const Rect: TPhysicalRect);
var
  Name: UnicodeString;
  Where: TPhysicalRect;
  Snapped: TRect;
  Color: TColor;
begin
  Name := SymbolNameOf(Item.LayoutObject);
  Color := Item.Style.CurrentColor;
  { the place beside the text that is left for it }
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

{ the first of the two words decides }
function StrokesFirst(Style: TComputedStyle): Boolean;
var
  Order: TCSSValue;
  I: LongInt;
begin
  Order := Style.PaintOrder;
  { stroke alone means before all others }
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

{ a quarter of a turn, around the corner of the rectangle }
function TLineRect.ToPhysical(Mode: TWritingMode): TTransform;
begin
  if Mode <> TWritingMode.kSidewaysLr then
    Result := TTransform.Affine(0, 1, -1, 0, (Left + Over + BlockSize).ToFloat, (Over - Left).ToFloat)
  else
    Result := TTransform.Affine(0, -1, 1, 0, (Left - Over).ToFloat, (Left + Over + InlineSize).ToFloat);
end;

{ the fill and the stroke of all letters }
procedure DrawLetters(Context: TPaintRecorder; Style: TComputedStyle; const Blobs: TTextBlobs; X, Y: Single;
  const Looper: TDrawLooper; IsTextClip: Boolean; IsMarked: Boolean = False; MarkedStyle: TComputedStyle = nil);
var
  Fill, Stroke: TColor;
  StrokeWidth: Single;
  Pass: LongInt;
  Flags: TPaintFlags;
begin
  StrokeWidth := Style.WebkitTextStrokeWidth;
  { the shape is all that counts }
  if IsTextClip then
  begin
    Fill := TColor.FromRGB(0, 0, 0);
    Stroke := Fill;
  end
  else
  begin
    { without the two properties it is the colour of the text }
    Fill := ResolveColor(Style.WebkitTextFillColor, Style.CurrentColor);
    Stroke := ResolveColor(Style.WebkitTextStrokeColor, Style.CurrentColor);
  end;
  if IsMarked then
    if MarkedStyle <> nil then
      Fill := ResolveColor(MarkedStyle.WebkitTextFillColor, MarkedStyle.CurrentColor)
    else
      Fill := TColor.FromRGB(255, 255, 255);
  { two passes, of which paint-order can exchange the order }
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

{ one item of a line: shadows, lines below, letters, and the line through them }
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
  Marked: TRectF;
  MarkedStyle: TComputedStyle;
begin
  Decorated := Default(TDecoratedText);
  Item := Container.Items.Items[ItemIndex];
  Style := Item.Style;
  { marks of lists that are not letters }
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
  { drawn across and turned as a whole }
  if IsTurned then
  begin
    Line.InlineSize := Rect.Size.Height;
    Line.BlockSize := Rect.Size.Width;
    Context.Save;
    Context.Concat(Line.ToPhysical(Mode).ToSkMatrix);
  end;
  { what is marked has another colour behind it, over the background and below the letters }
  Marked := Default(TRectF);
  if not IsTextClip then
    Marked := MarkedRect(Container, ItemIndex, Line.Left.ToFloat, Line.Over.ToFloat, Line.BlockSize.ToFloat);
  MarkedStyle := nil;
  if not Marked.IsEmpty then
  begin
    if Assigned(StyleOfMarked) then
      MarkedStyle := StyleOfMarked(Item.LayoutObject);
    { the page has its own colours for it; if it only names one of them, the other one is not that of the browser }
    if MarkedStyle <> nil then
      Context.FillRect(Marked, ResolveColor(MarkedStyle.BackgroundColor, MarkedStyle.CurrentColor))
    else
      Context.FillRect(Marked, TColor.FromRGB($19, $67, $D2));
  end;
  { the letters stand on the base line }
  Font := Style.Font.PrimaryFont;
  Ascent := 0;
  if Font <> nil then
    Ascent := Font.FontMetrics.Ascent;
  X := Rect.Offset.Left.ToFloat;
  Y := (Rect.Offset.Top + Ascent).ToFloat;
  Blobs := TextBlobsOf(Item.ShapeResult);
  HasLines := HasTextDecorations(Style);
  Looper := nil;
  { with lines, the shadows are drawn by themselves first }
  if not IsTextClip then
    Looper := TextShadowLooper(Style, not HasLines);
  Lines := nil;
  if HasLines then
  begin
    { shadows are below the lines too }
    if Looper <> nil then
      DrawLetters(Context, Style, Blobs, X, Y, Looper, IsTextClip);
    Looper := nil;
    { what is needed to place and draw the lines }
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
  if Marked.IsEmpty then
    DrawLetters(Context, Style, Blobs, X, Y, Looper, IsTextClip)
  else
  begin
    { the letters are drawn twice: once where they are marked and once elsewhere }
    Context.Save;
    Context.ClipOut(Marked);
    DrawLetters(Context, Style, Blobs, X, Y, Looper, IsTextClip);
    Context.Restore;
    Context.Save;
    Context.Clip(Marked);
    DrawLetters(Context, Style, Blobs, X, Y, nil, IsTextClip, True, MarkedStyle);
    Context.Restore;
  end;
  if Lines <> nil then
    { this one is over the letters }
    Lines.PaintOnlyLineThrough;
  Lines.Free;
  if IsTurned then
    Context.Restore;
end;

{ --- in an svg --- }

{ the one that the lines of a text belong to }
function DecoratingObjectOf(Text: TLayoutObject): TLayoutObject;
begin
  { up to the element that has the property itself }
  Result := Text.Parent;
  while (Result <> nil) and ((Result.Style.TextDecorationLine = nil) or
    IsWordValue(Result.Style.TextDecorationLine, Kw.kNone)) do
    Result := Result.Parent;
end;

{ in an svg each letter or run of letters can have a place, a turn and a scale of its own }
procedure PaintTextInSVG(Context: TPaintRecorder; Container: TPhysicalBoxFragment; ItemIndex: LongInt;
  const MakePaints: TMakeSVGTextPaints);
var
  Item: TFragmentItem;
  Style: TComputedStyle;
  Mode: TWritingMode;
  Line: TLineRect;
  Width, Height: Single;
  Factor, X, Y: Single;
  Ascent: LongInt;
  ShaderTransform, M: TAffineTransform;
  Blobs: TTextBlobs;
  Paints: TSVGTextPaints;
  Decorated: TDecoratedText;
  Lines: TDecorationPainter;
  Owner: TLayoutObject;

  { once for each paint }
  procedure DrawThem;
  var
    I: LongInt;
  begin
    for I := 0 to High(Paints) do
      DrawTextBlobs(Context, Blobs, X, Y, Paints[I]);
  end;

begin
  Item := Container.Items.Items[ItemIndex];
  if Item.Font.ShouldSkipDrawing then
    Exit;
  Style := Item.Style;
  Mode := Style.GetWritingMode;
  { as if it were not stretched, for that is done by a transform }
  Width := Item.SVG.Rect.Width;
  Height := Item.SVG.Rect.Height;
  if Item.SVG.LengthAdjustScale <> 1 then
    if IsHorizontalWritingMode(Mode) then
      Width := Width / Item.SVG.LengthAdjustScale
    else
      Height := Height / Item.SVG.LengthAdjustScale;
  { as for other text, from its corner to the base line }
  Line.Left := LayoutUnit(Item.SVG.Rect.X);
  Line.Over := LayoutUnit(Item.SVG.Rect.Y);
  Line.InlineSize := LayoutUnit(Width);
  Line.BlockSize := LayoutUnit(Height);
  Ascent := 0;
  if Item.Font.PrimaryFont <> nil then
    Ascent := Item.Font.PrimaryFont.FontMetrics.Ascent;
  X := Line.Left.ToFloat;
  Y := (Line.Over + Ascent).ToFloat;

  Context.Save;
  ShaderTransform := TAffineTransform.Identity;
  { the font is larger than asked for, so that it is sharp on the screen }
  Factor := SVGScalingFactorOf(Item);
  if Factor <> 1 then
  begin
    Context.Scale(1 / Factor, 1 / Factor);
    { gradients are not part of this, so it is taken back for them }
    ShaderTransform.Scale(Factor);
  end;
  { how the text is turned, stretched and put on a path }
  M := SVGTransformForPaint(Item);
  if not M.IsIdentity then
  begin
    Context.Concat(M.ToSkM44);
    ShaderTransform.PostConcat(M.Inverse);
  end;
  { vertical text is turned once more }
  if not IsHorizontalWritingMode(Mode) then
  begin
    Line.InlineSize := LayoutUnit(Height);
    Line.BlockSize := LayoutUnit(Width);
    M := TAffineTransform.From(Line.ToPhysical(Mode));
    Context.Concat(M.ToSkM44);
    ShaderTransform.PostConcat(M.Inverse);
  end;

  Blobs := TextBlobsOf(Item.ShapeResult);
  { the paints of the inline around it }
  Paints := MakePaints(Item.LayoutObject.Parent, Style, ShaderTransform);
  Lines := nil;
  Owner := nil;
  { the lines have the colours of the one who asked for them }
  if HasTextDecorations(Style) then
    Owner := DecoratingObjectOf(Item.LayoutObject);
  if Owner <> nil then
  begin
    { twice, for its shadows are below the lines too }
    if ShadowsOf(Style.TextShadow, Style) <> nil then
      DrawThem;
    Decorated := Default(TDecoratedText);
    Decorated.Container := Container;
    Decorated.ItemIndex := ItemIndex;
    Decorated.Left := Line.Left;
    Decorated.Top := Line.Over;
    Decorated.Width := Line.InlineSize;
    Decorated.OriginX := X;
    Decorated.OriginY := Y;
    Decorated.IsSVG := True;
    Decorated.Font := Item.Font;
    Decorated.Paints := MakePaints(Owner, Style, ShaderTransform);
    Lines := TDecorationPainter.Create(Context, Decorated);
    Lines.PaintExceptLineThrough;
  end;
  DrawThem;
  if Lines <> nil then
    Lines.PaintOnlyLineThrough;
  Lines.Free;
  Context.Restore;
end;

end.
