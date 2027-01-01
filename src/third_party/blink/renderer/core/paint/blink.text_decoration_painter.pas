{ blink.text_decoration_painter - lines under, over and through text. After Chromium 150's
  third_party/blink/renderer/core/paint/text_decoration_info.cc, text_decoration_painter.cc, decoration_line_painter.cc,
  inline_paint_context.cc and core/layout/text_decoration_offset.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is
  different here:
  - The boxes that lines belong to are looked for when a text has lines, and not kept while the page is drawn.
  - Not here: marks for spelling and grammar, selected text, and lines that leave out spaces. }
unit blink.text_decoration_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.box_border_painter, blink.color, blink.computed_style, blink.font, blink.layout_geometry,
  blink.layout_result, blink.layout_unit, blink.shape_result_bloberizer, cc.paint_op_buffer,
  skia.image_filter_types;

type
  { a fill and a stroke, in the order that they are drawn in }
  TSVGTextPaints = array of TPaintFlags;

  { the text that is to get lines. In vertical text all of this is as if it were horizontal }
  TDecoratedText = record
    { the box with the lines, and the text in its Items }
    Container: TPhysicalBoxFragment;
    ItemIndex: LongInt;
    { of Container }
    PaintOffset: TPhysicalOffset;
    { of the text }
    Left, Top, Width: TLayoutUnit;
    { and of its first letter }
    OriginX, OriginY: Single;
    { all is black }
    IsTextClip: Boolean;
    { in an svg, where lines are drawn like letters: with Paints. Font is the one that the text is shaped in }
    IsSVG: Boolean;
    Font: TFont;
    Paints: TSVGTextPaints;
  end;

  TDecorationPainter = class
  private type
    { a decoration is measured by the box that has it, not by each text in it }
    TBox = record
      Style: TComputedStyle;
      { of its text, in the box with the lines }
      Top: TLayoutUnit;
    end;
    TBoxes = array of TBox;
    TLineKind = (kUnderline, kOverline, kLineThrough);
    { what is there of one text-decoration }
    TResolved = record
      Source: TAppliedTextDecoration;
      Style: TComputedStyle;
      Font: TFont;
      HasUnderline, HasOverline, HasLineThrough: Boolean;
      { the line is on the other side, as in vertical Japanese }
      IsFlipped: Boolean;
      Thickness: Single;
      { from the box that the line belongs to }
      OffsetFromBox: TLayoutUnit;
    end;
  private
    FContext: TPaintRecorder;
    FText: TDecoratedText;
    FItem: TFragmentItem;
    FStyle: TComputedStyle;
    FDecorations: TAppliedTextDecorations;
    FBoxes: TBoxes;
    FHasBoxes, FSmooth: Boolean;
    { of all lines, while they are not drawn but measured: then there is no context }
    FBounds: TRectF;
    function FindBoxes: TBoxes;
    function BoxOf(Inline_: TObject; LineIndex: LongInt; Style: TComputedStyle): TBox;
    function Resolve(Index: LongInt): TResolved;
    { Bounds: of all that is drawn of the line }
    procedure ClipToInk(Bounds: TRectF; Thickness: Single);
    procedure PaintInSVG(const Line: TRectF; Stroke: TStrokeStyle; DoubleOffset, WavyOffset: Single);
    procedure PaintLine(const D: TResolved; Kind: TLineKind; Offset: Single; IsShadow: Boolean);
    procedure PaintAll(LineThrough, IsShadow: Boolean);
    function ShadowFilter: ISkImageFilter;
    procedure Paint(LineThrough: Boolean);
  public
    constructor Create(Context: TPaintRecorder; const Text: TDecoratedText);
    { below the letters, and above them }
    procedure PaintExceptLineThrough;
    procedure PaintOnlyLineThrough;
    { where all lines of Text are }
    class function BoundsOf(const Text: TDecoratedText): TRectF; static;
  end;

function HasTextDecorations(Style: TComputedStyle): Boolean;
{ the shadows of Style's text. Without the text itself, or with it }
function TextShadowLooper(Style: TComputedStyle; WithText: Boolean): TDrawLooper;

implementation

uses
  Math, icu.uscript, blink.css_value, blink.css_value_keywords, blink.float_rounded_rect,
  blink.font_description, blink.font_metrics, blink.graphics_context, blink.layout_object,
  blink.layout_style, blink.length, blink.length_functions, blink.shadow, blink.simple_font_data, blink.writing_mode,
  skia.color, skia.draw, skia.image_filters, skia.matrix, skia.paint, skia.path, skia.rect, skia.shader, skia.stroke;

type
  Kw = TCSSValueID;

  { one wave: how long it is, how high its curve is pulled, and where it starts }
  TWave = record
    Length, ControlPointDistance, Phase: Single;
  end;

const
  { no gap beside a letter is wider than this }
  kMaxDilation = 13;

function HasTextDecorations(Style: TComputedStyle): Boolean;
begin
  Result := (Style.TextDecorations <> nil) and (Style.TextDecorations.Items.Size > 0);
end;

{ halves go away from 0 }
function RoundAway(Value: Single): Single;
begin
  if Value < 0 then
    Result := Ceil(Double(Value) - 0.5)
  else
    Result := Floor(Double(Value) + 0.5);
end;

{ a list of ways in which each letter is drawn, one after the other }
function TextShadowLooper(Style: TComputedStyle; WithText: Boolean): TDrawLooper;
var
  Shadows: TShadows;
  Itself: TLooperLayer;
  I: LongInt;
begin
  Shadows := ShadowsOf(Style.TextShadow, Style);
  Result := nil;
  if Shadows = nil then
    Exit;
  { the first in the list is drawn on top }
  if WithText then
  begin
    Itself := Default(TLooperLayer);
    Itself.IsUnmodified := True;
    Insert(Itself, Result, 0);
  end;
  for I := 0 to High(Shadows) do
    Insert(Shadows[I].Looper[0], Result, Length(Result));
end;

{ --- where lines are }

{ where the font says, right below all letters, or above them }
type
  TUnderlinePosition = (kNearBaselineAuto, kNearBaselineFromFont, kUnder, kOver);

{ text-underline-position, and what auto means for each script }
function UnderlinePositionOf(Style: TComputedStyle): TUnderlinePosition;
var
  Position: TCSSValue;
  Script: LongInt;
begin
  { left to right text: near the base line }
  Position := Style.TextUnderlinePosition;
  if Style.GetFontBaseline <> kCentralBaseline then
  begin
    if HasWord(Position, Kw.kUnder) then
      Exit(kUnder);
    if HasWord(Position, Kw.kFromFont) then
      Exit(kNearBaselineFromFont);
    Exit(kNearBaselineAuto);
  end;
  { vertical text }
  Script := Style.Font.Description.GetScript;
  { in Japanese and Korean the line is on the right side of the text, which is over it here }
  if (Script = USCRIPT_KATAKANA_OR_HIRAGANA) or (Script = USCRIPT_HANGUL) then
  begin
    if HasWord(Position, Kw.kLeft) then
      Exit(kUnder);
    Exit(kOver);
  end;
  if HasWord(Position, Kw.kRight) then
    Exit(kOver);
  Result := kUnder;
end;

{ text-underline-offset. A percentage is of the size of the letters }
function UnderlineOffsetToPixels(const Offset: TLength; Font: TFont): Single;
begin
  if Offset.IsAuto then
    Exit(0);
  Result := FloatValueForLength(Offset, Font.Description.ComputedSize);
end;

{ without a word from the page: a little below the base line, further away the thicker the line is }
function UnderlineOffsetAuto(Font: TSimpleFontData; const Offset: TLength; Pixels, Thickness: Single): LongInt;
var
  Gap: LongInt;
begin
  Gap := 0;
  if Offset.IsAuto then
    Gap := Max(1, Ceil(Single(Thickness / 2)));
  Result := Trunc(Font.FontMetrics.Ascent + Gap + RoundAway(Pixels));
end;

{ TextStyle is that of the text, BoxFont of the box that the line belongs to }
function OffsetForUnder(const Offset: TLength; TextStyle: TComputedStyle; BoxFont: TFont; Thickness: Single;
  Position: TFontVerticalPositionType): LongInt;
var
  Font: TSimpleFontData;
  Baseline: TFontBaseline;
  Pixels, Place: TLayoutUnit;
begin
  Font := BoxFont.PrimaryFont;
  if Font = nil then
    Exit(0);
  Baseline := TextStyle.GetFontBaseline;
  Pixels := TLayoutUnit.FromFloatRound(UnderlineOffsetToPixels(Offset, BoxFont));
  { upwards on the other side }
  if IsLineOverSide(Position) then
    Pixels := -Pixels;
  { from the top of the text to the edge that was named }
  Place := TLayoutUnit.FromFloatRound(Font.FontMetrics.FloatAscentTo(Baseline) -
    Font.VerticalPosition(Position, Baseline).ToFloat) + Pixels;
  Result := Place.Floor;
  { the line must not lie on the letters, so it is moved by its own thickness }
  if Position = kTextTop then
    Result := Result - Floor(Thickness)
  else if IsLineOverSide(Position) then
    Result := Result - 1 - Floor(Thickness)
  else
    Result := Result + 1;
end;

{ three ways to find the place, from the top of the text }
function UnderlineOffset(TextStyle: TComputedStyle; BoxFont: TFont; Position: TUnderlinePosition;
  const Offset: TLength; Thickness: Single): LongInt;
var
  Font: TSimpleFontData;
  Pixels: Single;
begin
  if Position = kUnder then
    Exit(OffsetForUnder(Offset, TextStyle, BoxFont, Thickness, kBottomOfEmHeight));
  Font := BoxFont.PrimaryFont;
  Pixels := UnderlineOffsetToPixels(Offset, BoxFont);
  if (Position = kNearBaselineFromFont) and Font.FontMetrics.UnderlinePosition.HasValue then
    Exit(Trunc(RoundAway(Font.FontMetrics.FloatAscent + Font.FontMetrics.UnderlinePosition.Value + Pixels)));
  Result := UnderlineOffsetAuto(Font, Offset, Pixels, Thickness);
end;

{ auto is a tenth of the size of the letters }
function ThicknessOf(const Decoration: TAppliedTextDecoration; BoxFont: TFont; Minimum: Single): Single;
var
  Size: Single;
  Font: TSimpleFontData;
begin
  Size := BoxFont.Description.ComputedSize;
  Result := Size / 10;
  Font := BoxFont.PrimaryFont;
  if (Decoration.Thickness <> nil) and not IsWordValue(Decoration.Thickness, Kw.kAuto) and (Font <> nil) then
    { a length of the page, or what the font says }
    if not IsWordValue(Decoration.Thickness, Kw.kFromFont) then
      Result := RoundAway(FloatValueForLength(ComputedLength(Decoration.Thickness, Decoration.Zoom), Size))
    else if Font.FontMetrics.UnderlineThickness.HasValue then
      Result := Font.FontMetrics.UnderlineThickness.Value;
  { so that it is never too thin to be seen }
  if Result < Minimum then
    Result := Minimum;
end;

function StrokeStyleOf(Style: TCSSValueID): TStrokeStyle;
begin
  case Style of
    Kw.kDouble: Result := kDoubleStroke;
    Kw.kDotted: Result := kDottedStroke;
    Kw.kDashed: Result := kDashedStroke;
    Kw.kWavy: Result := kWavyStroke;
  else
    Result := kSolidStroke;
  end;
end;

{ --- drawing them }

{ one at whole pixels, so that it is as dark as possible }
procedure DrawAsRect(Context: TPaintRecorder; const Line: TRectF; const Color: TColor);
var
  R: TRectF;
begin
  R := TRectF.Create(Line.X, Floor(Single(Line.Y + 0.5)), Line.Width, Max(Floor(Line.Height), 1));
  Context.FillRect(R, Color);
end;

{ the middle of a dotted or dashed line, from A to B }
procedure GetSnappedPoints(const Line: TRectF; out A, B: TPoint);
begin
  A := TPoint.Create(Trunc(Line.X), Floor(Single(Line.Y + Max(Single(Line.Height / 2), 0.5))));
  B := TPoint.Create(Trunc(Single(Line.X + Line.Width)), A.Y);
end;

{ Flags get what is needed for the kind of line, but one that is a line already is drawn along the edge of it }
procedure DrawAsStroke(Context: TPaintRecorder; const Line: TRectF; Stroke: TStrokeStyle; Flags: TPaintFlags);
var
  A, B: TPoint;
  Thickness: LongInt;
  P, Q: TSkPoint;
  Edge: TPaintFlags;
  Path: TSkPath;
begin
  GetSnappedPoints(Line, A, B);
  Thickness := Trunc(RoundAway(Line.Height));
  P := TSkPoint.Make(A.X, A.Y);
  Q := TSkPoint.Make(B.X, B.Y);
  { the middle of a line with an odd width is in the middle of a pixel }
  if Odd(Thickness) then
  begin
    P.Y := P.Y + 0.5;
    Q.Y := Q.Y + 0.5;
  end;
  { round dots reach over the ends, so the line starts half a dot later }
  if (Stroke = kDottedStroke) and (Thickness > 3) then
  begin
    P.X := P.X + Thickness / 2;
    Q.X := Q.X - Thickness / 2;
  end;
  { for letters that are only outlines the dots are outlines too }
  if Flags.Paint.Style = kSkStroke then
  begin
    SetupStroke(Edge, Line.Height, Stroke, B.X - A.X, Thickness);
    SkFillPathWithPaint(TSkPath.MakeLine(P, Q), Edge.Paint, Path, nil, TSkMatrix.Identity);
    Context.DrawPath(Path, Flags);
    Exit;
  end;
  { the pattern is made to fit the length }
  SetupStroke(Flags, Line.Height, Stroke, B.X - A.X, Thickness);
  Context.DrawLine(P, Q, Flags);
end;

{ one as thick as the line needs, and no less than one pixel }
function MakeWave(Thickness: Single): TWave;
begin
  Thickness := Max(1, Thickness);
  Result.Length := 1 + 2 * RoundAway(2 * Thickness + 0.5);
  Result.ControlPointDistance := 0.5 + RoundAway(3 * Thickness + 0.5);
  { it starts one wave earlier, so that no end is seen }
  Result.Phase := -Result.Length;
end;

{ the middle of it }
function WavyPathFrom(const Wave: TWave; Left, Y, Width: Single): TSkPath;
var
  Builder: TSkPathBuilder;
  X, Finish: Single;
begin
  X := Left + Wave.Phase;
  Finish := Left + Width + Wave.Length;
  Builder.MoveTo(TSkPoint.Make(X, Y));
  { one wave longer at both ends, as the clip cuts it }
  while X < Finish do
  begin
    Builder.CubicTo(X + Wave.Length * 0.5, Y + Wave.ControlPointDistance, X + Wave.Length * 0.5,
      Y - Wave.ControlPointDistance, X + Wave.Length, Y);
    X := X + Wave.Length;
  end;
  Result := Builder.Detach;
end;

{ only one of them, to be repeated }
function WavyPath(const Wave: TWave): TSkPath;
begin
  Result := WavyPathFrom(Wave, 0, 0.5, Wave.Length);
end;

{ of one wave }
function WavyBounds(const Wave: TWave; const Path: TSkPath; Thickness: Single): TRectF;
var
  Rec: TSkStrokeRec;
  Stroked: TSkPathBuilder;
  Bounds: TSkRect;
begin
  Rec := TSkStrokeRec.Fill;
  Rec.Width := Thickness;
  { a rough outline is enough here }
  Rec.ResScale := 0.3;
  Rec.ApplyToPath(Path, Stroked);
  Bounds := Stroked.Detach.TightBounds;
  Result := TRectF.Create(0, Floor(Bounds.Top), Wave.Length, Ceil(Bounds.Bottom) - Floor(Bounds.Top));
end;

{ where all of it is }
function WavyRect(const Line: TRectF; Offset: Single): TRectF;
var
  Wave: TWave;
  Bounds: TRectF;
begin
  Wave := MakeWave(Line.Height);
  Bounds := WavyBounds(Wave, WavyPath(Wave), Line.Height);
  Result := TRectF.Create(Line.X, Line.Y + Bounds.Y + Offset, Line.Width, Bounds.Height);
end;

{ Color is all that matters of Paint }
procedure DrawWave(Context: TPaintRecorder; const Line: TRectF; Offset: Single; const Paint: TSkPaint);
var
  Wave: TWave;
  Path: TSkPath;
  Bounds, Where: TRectF;
  Recorder: TPaintRecorder;
  Flags, Pen: TPaintFlags;
begin
  Wave := MakeWave(Line.Height);
  Path := WavyPath(Wave);
  Bounds := WavyBounds(Wave, Path, Line.Height);
  Recorder := TPaintRecorder.Create;
  Recorder.Translate(0, -Bounds.Y);
  { a black pen, which then gets the colour }
  Pen := MakeStrokeFlags(TColor.FromRGB(0, 0, 0), Line.Height);
  Pen.Paint.Color := Paint.Color;
  Recorder.DrawPath(Path, Pen);
  Flags.Paint.AntiAlias := True;
  Flags.Paint.Color.A := 1;
  Flags.Shader := MakeRecordPaintShader(Recorder.Finish, TSkRect.MakeWH(Bounds.Width, Bounds.Height), kSkTileRepeat,
    kSkTileDecal, TSkMatrix.Identity);
  Recorder.Free;
  { from the start of the text to its end }
  Where := WavyRect(Line, Offset);
  Context.Save;
  Context.Translate(Where.X, Where.Y);
  Context.DrawRect(TSkRect.MakeWH(Where.Width, Where.Height), Flags);
  Context.Restore;
end;

{ the edge of the whole line, drawn with Flags }
procedure DrawWaveRibbon(Context: TPaintRecorder; const Line: TRectF; Offset: Single; const Flags: TPaintFlags);
var
  Wave: TWave;
  Pen: TSkPaint;
  Path: TSkPath;
  Where: TRectF;
begin
  Wave := MakeWave(Line.Height);
  Pen.Style := kSkStroke;
  Pen.StrokeWidth := Line.Height;
  { the wave with its thickness, as a path that can be filled }
  SkFillPathWithPaint(WavyPathFrom(Wave, Line.X, Line.Y + Offset + 0.5, Line.Width), Pen, Path, nil,
    TSkMatrix.Identity);
  Where := WavyRect(Line, Offset);
  { the outline is half outside }
  if Flags.Paint.Style = kSkStroke then
    Where.Outset(TOutsetsF.TLBR(Flags.Paint.StrokeWidth * 0.5, 0, Flags.Paint.StrokeWidth * 0.5, 0));
  Context.Save;
  Context.Clip(Where);
  Context.DrawPath(Path, Flags);
  Context.Restore;
end;

{ where one of the lines is drawn, with all that belongs to its kind }
function BoundsOfLine(const Line: TRectF; Stroke: TStrokeStyle; DoubleOffset, WavyOffset: Single): TRectF;
var
  A, B: TPoint;
begin
  Result := Line;
  case Stroke of
    kDottedStroke, kDashedStroke:
      begin
        { these are at whole pixels }
        GetSnappedPoints(Line, A, B);
        Result := TRectF.Create(A.X, A.Y - RoundAway(Line.Height) / 2, B.X - A.X, RoundAway(Line.Height));
      end;
    kWavyStroke:
      Result := WavyRect(Line, WavyOffset);
    kDoubleStroke:
      begin
        { the second line can be above the first }
        if DoubleOffset < 0 then
          Result.Y := Result.Y + DoubleOffset;
        Result.Height := Result.Height + Abs(DoubleOffset);
      end;
  end;
end;

{ TDecorationPainter }

constructor TDecorationPainter.Create(Context: TPaintRecorder; const Text: TDecoratedText);
var
  I: LongInt;
begin
  inherited Create;
  FContext := Context;
  FText := Text;
  FItem := Text.Container.Items.Items[Text.ItemIndex];
  FStyle := FItem.Style;
  FDecorations := FStyle.TextDecorations;
  { the dots for text that was cut off have no lines }
  if FItem.StyleVariant in [TStyleVariant.kEllipsis, TStyleVariant.kFirstLineEllipsis] then
    FDecorations := nil;
  if (FDecorations = nil) or (FDecorations.Items.Size = 0) then
    Exit;
  { in an svg each text is measured by itself }
  if not Text.IsSVG then
  begin
    FBoxes := FindBoxes;
    FHasBoxes := True;
  end;
  { dots and dashes need smooth edges, and then all of them get them }
  for I := 0 to FDecorations.Items.Size - 1 do
    if (FDecorations.Items[I].Style = Kw.kDotted) or (FDecorations.Items[I].Style = Kw.kDashed) then
      FSmooth := True;
end;

{ Inline_: an inline around the text. Lines are counted from its text, and not from its padding }
function TDecorationPainter.BoxOf(Inline_: TObject; LineIndex: LongInt; Style: TComputedStyle): TBox;
var
  I: LongInt;
  Items: TArray<TFragmentItem>;
  Box: TLayoutObject;
begin
  Result.Style := Style;
  Items := FText.Container.Items.Items;
  { the box with that object that goes over this text }
  for I := FText.ItemIndex - 1 downto LineIndex + 1 do
    { the last item before the text is the innermost }
    if (Items[I].LayoutObject = Inline_) and (I + Items[I].DescendantsCount > FText.ItemIndex) then
    begin
      Result.Top := Items[I].Rect.Top;
      if Items[I].Box <> nil then
        Result.Top := Result.Top + Items[I].Box.ContentOffset.Top;
      Exit;
    end;
  { it has no box of its own: then it is where the first thing in it is }
  for I := LineIndex + 1 to FText.ItemIndex do
  begin
    Box := Items[I].LayoutObject;
    { is this item within the inline? }
    while (Box <> nil) and (Box <> Inline_) and (Box <> FText.Container.LayoutObject) do
      Box := Box.Parent;
    if Box = Inline_ then
    begin
      Result.Top := Items[I].Rect.Top;
      Exit;
    end;
  end;
  Result.Top := FItem.Rect.Top;
end;

{ for each of the decorations. Fewer if it is not known to which box one belongs }
function TDecorationPainter.FindBoxes: TBoxes;
var
  LineIndex, I: LongInt;
  Items: TArray<TFragmentItem>;
  Line: TFragmentItem;
  Box: TLayoutObject;
  IsFirstLine: Boolean;
  Found: TBoxes;
  Of_: TBox;

  { how many decorations there are up to this box }
  function CountOf(Style: TComputedStyle): LongInt;
  begin
    Result := 0;
    if Style.TextDecorations <> nil then
      Result := Style.TextDecorations.Items.Size;
  end;

  { those that Box has and what is around it has not }
  procedure Collect(Box: TLayoutObject);
  var
    Style, Around: TComputedStyle;
    First, I: LongInt;
    New: TBox;
  begin
    { up to the block, whose lines are counted with the line }
    if (Box = nil) or (Box = FText.Container.LayoutObject) or (Box.Parent = nil) then
      Exit;
    Style := Box.StyleFor(IsFirstLine);
    Around := Box.Parent.StyleFor(IsFirstLine);
    { those that the parent has too belong to a box further out }
    First := CountOf(Around);
    if CountOf(Style) >= First then
      Collect(Box.Parent)
    else
      { it starts anew }
      First := 0;
    if CountOf(Style) <= First then
      Exit;
    New := BoxOf(Box, LineIndex, Style);
    { an inline-block forgets the ones around it }
    if Length(Found) > First then
      SetLength(Found, First);
    for I := First to CountOf(Style) - 1 do
      Insert(New, Found, Length(Found));
  end;

begin
  { the line that the text is in }
  Items := FText.Container.Items.Items;
  LineIndex := FText.ItemIndex;
  while (LineIndex > 0) and (Items[LineIndex].ItemType <> TFragmentItemType.kLine) do
    Dec(LineIndex);
  Line := Items[LineIndex];
  IsFirstLine := FItem.StyleVariant = TStyleVariant.kFirstLine;
  Found := nil;
  { lines of the block are placed as for a text that stands right in the line }
  if (Line.ItemType = TFragmentItemType.kLine) and (CountOf(Line.Style) > 0) then
  begin
    Of_.Style := Line.Style;
    Of_.Top := Line.Rect.Top;
    if (Line.Line <> nil) and (Of_.Style.Font.PrimaryFont <> nil) then
      { from the base line up to the top of its letters }
      Of_.Top := Of_.Top + Line.Line.Metrics.Ascent - Of_.Style.Font.PrimaryFont.FontMetrics.FixedAscent;
    for I := 0 to CountOf(Line.Style) - 1 do
      Insert(Of_, Found, Length(Found));
  end;
  Box := FItem.LayoutObject;
  if Box.IsText then
    Box := Box.Parent;
  Collect(Box);
  Result := Found;
end;

{ all that has to be known to draw one decoration }
function TDecorationPainter.Resolve(Index: LongInt): TResolved;
var
  WasUnder: Boolean;
begin
  Result.Source := FDecorations.Items[Index];
  Result.HasUnderline := HasWord(Result.Source.Line, Kw.kUnderline);
  Result.HasOverline := HasWord(Result.Source.Line, Kw.kOverline);
  Result.HasLineThrough := HasWord(Result.Source.Line, Kw.kLineThrough);
  { boxes in vertical text cannot be compared like this }
  if FHasBoxes and ((Index > High(FBoxes)) or not IsHorizontalWritingMode(FBoxes[Index].Style.GetWritingMode)) then
    FHasBoxes := False;
  Result.Style := FStyle;
  Result.OffsetFromBox := LayoutUnit(0);
  if FHasBoxes then
    Result.Style := FBoxes[Index].Style;
  { in an svg the text says which font }
  Result.Font := FText.Font;
  if Result.Font = nil then
    Result.Font := Result.Style.Font;
  { over and under change places }
  Result.IsFlipped := UnderlinePositionOf(Result.Style) = kOver;
  if Result.IsFlipped then
  begin
    WasUnder := Result.HasUnderline;
    Result.HasUnderline := Result.HasOverline;
    Result.HasOverline := WasUnder;
  end;
  { from the box to the text, which can be higher or lower }
  if FHasBoxes and Result.HasUnderline then
    Result.OffsetFromBox := FBoxes[Index].Top + FText.PaintOffset.Top - FText.Top;
  Result.Thickness := ThicknessOf(Result.Source, Result.Font, Ord(not FText.IsSVG));
end;

{ the line is interrupted where letters go below it }
procedure TDecorationPainter.ClipToInk(Bounds: TRectF; Thickness: Single);
var
  Intercepts: TTextIntercepts;
  I: LongInt;
  Top, Dilation: Single;
  Hole: TRectF;
  Text: UnicodeString;
begin
  { without letters there is nothing to leave out }
  if (FStyle.TextDecorationSkipInk = Kw.kNone) or (FItem.ShapeResult = nil) or FItem.Font.ShouldSkipDrawing then
    Exit;
  { a letter that only touches the line does not count }
  Bounds.Inset(TInsetsF.TLBR(0.5, 0, 0.5, 0));
  Top := Bounds.Y - FText.OriginY;
  { the text itself is needed to know which letters are never skipped }
  if FItem.IsGeneratedText then
    Text := FItem.GeneratedText
  else if (FItem.StyleVariant = TStyleVariant.kFirstLine) and
    (FText.Container.Items.FirstLineTextContent <> '') then
    Text := FText.Container.Items.FirstLineTextContent
  else
    Text := FText.Container.Items.TextContent;
  { from where to where the letters are at the height of the line }
  Intercepts := InterceptsOf(TextBlobsOf(FItem.ShapeResult, FStyle.TextDecorationSkipInk <> Kw.kAll, Text), Top,
    Top + Bounds.Height);
  Dilation := Min(Thickness, kMaxDilation);
  for I := 0 to High(Intercepts) do
  begin
    Hole := TRectF.Create(FText.OriginX + Intercepts[I].Start, FText.OriginY + Top,
      Intercepts[I].End_ - Intercepts[I].Start, Bounds.Height);
    { a gap as wide as the line is thick on both sides of the letter }
    Hole.Outset(TOutsetsF.TLBR(1, Dilation, 1, Dilation));
    FContext.ClipOut(Hole);
  end;
end;

{ nothing is moved to whole pixels }
procedure TDecorationPainter.PaintInSVG(const Line: TRectF; Stroke: TStrokeStyle; DoubleOffset, WavyOffset: Single);
var
  I: LongInt;
  Flags: TPaintFlags;
  Second: TRectF;
begin
  { once for the fill and once for the stroke }
  for I := 0 to High(FText.Paints) do
  begin
    Flags := FText.Paints[I];
    case Stroke of
      kWavyStroke:
        { a plain colour can use the repeated wave }
        if (Flags.Paint.Style = kSkFill) and not Flags.HasShader and (Flags.Looper = nil) then
          DrawWave(FContext, Line, WavyOffset, Flags.Paint)
        else
          DrawWaveRibbon(FContext, Line, WavyOffset, Flags);
      kDottedStroke, kDashedStroke:
        DrawAsStroke(FContext, Line, Stroke, Flags);
    else
      FContext.DrawRect(ToSkRect(Line), Flags);
      if Stroke = kDoubleStroke then
      begin
        Second := Line;
        Second.Y := Second.Y + DoubleOffset;
        FContext.DrawRect(ToSkRect(Second), Flags);
      end;
    end;
  end;
end;

{ Offset: from the top of the text }
procedure TDecorationPainter.PaintLine(const D: TResolved; Kind: TLineKind; Offset: Single; IsShadow: Boolean);
var
  Line, Bounds: TRectF;
  Stroke: TStrokeStyle;
  DoubleOffset, WavyOffset: Single;
  Color: TColor;
  Flags: TPaintFlags;
begin
  Line := TRectF.Create(FText.Left.ToFloat, FText.Top.ToFloat + Offset, FText.Width.ToFloat, D.Thickness);
  Stroke := StrokeStyleOf(D.Source.Style);
  { how far the second line is from the first }
  DoubleOffset := D.Thickness + 1;
  WavyOffset := DoubleOffset;
  case Kind of
    kOverline:
      begin
        { upwards, away from the letters }
        DoubleOffset := -DoubleOffset;
        WavyOffset := DoubleOffset;
      end;
    kLineThrough:
      begin
        { through the text, the wave is in the middle }
        DoubleOffset := Floor(DoubleOffset);
        WavyOffset := 0;
      end;
  end;
  Bounds := BoundsOfLine(Line, Stroke, DoubleOffset, WavyOffset);
  { only its size is wanted }
  if FContext = nil then
  begin
    FBounds.Union(Bounds);
    Exit;
  end;
  { a line through the text never has gaps }
  if Kind <> kLineThrough then
    ClipToInk(Bounds, Line.Height);
  if Line.Width <= 0 then
    Exit;
  if FText.IsSVG then
  begin
    PaintInSVG(Line, Stroke, DoubleOffset, WavyOffset);
    Exit;
  end;
  { the shadow and a clip only need its shape }
  Color := D.Source.Color;
  if IsShadow or FText.IsTextClip then
    Color := TColor.FromRGB(0, 0, 0);
  case Stroke of
    kWavyStroke:
      DrawWave(FContext, Line, WavyOffset, TPaintFlags.Make(Color.ToSkColor4f).Paint);
    kDottedStroke, kDashedStroke:
      begin
        Flags := TPaintFlags.Make(Color.ToSkColor4f, FSmooth);
        DrawAsStroke(FContext, Line, Stroke, Flags);
      end;
  else
    DrawAsRect(FContext, Line, Color);
    if Stroke = kDoubleStroke then
    begin
      Line.Y := Line.Y + DoubleOffset;
      DrawAsRect(FContext, Line, Color);
    end;
  end;
end;

{ LineThrough: only these lines, or only the others }
procedure TDecorationPainter.PaintAll(LineThrough, IsShadow: Boolean);
var
  I: LongInt;
  D: TResolved;
  Position: TUnderlinePosition;
  Offset: Single;
begin
  for I := 0 to FDecorations.Items.Size - 1 do
  begin
    D := Resolve(I);
    if D.Font.PrimaryFont = nil then
      Continue;
    { in the middle of the small letters: two thirds of the way down from the top }
    if LineThrough then
    begin
      if D.HasLineThrough then
        PaintLine(D, kLineThrough, 2 * D.Font.PrimaryFont.FontMetrics.FloatAscent / 3 - D.Thickness / 2, IsShadow);
      Continue;
    end;
    if D.HasUnderline then
    begin
      Position := UnderlinePositionOf(D.Style);
      { the offset of the page then belongs to the other line }
      if D.IsFlipped then
        Offset := UnderlineOffset(FStyle, D.Font, kUnder, TLength.Create(TLengthType.kAuto), D.Thickness)
      else
        Offset := UnderlineOffset(FStyle, D.Font, Position, D.Source.UnderlineOffset, D.Thickness);
      PaintLine(D, kUnderline, Offset + D.OffsetFromBox.ToFloat, IsShadow);
    end;
    if D.HasOverline then
    begin
      if D.IsFlipped then
        Offset := OffsetForUnder(D.Source.UnderlineOffset, FStyle, D.Font, D.Thickness, kTopOfEmHeight)
      else
        Offset := OffsetForUnder(TLength.Create(TLengthType.kAuto), FStyle, D.Font, D.Thickness, kTextTop);
      PaintLine(D, kOverline, Offset, IsShadow);
    end;
  end;
end;

{ the shadows of what is drawn with it, without that itself. nil if there are none }
function TDecorationPainter.ShadowFilter: ISkImageFilter;
var
  Shadows: TShadows;
  Filters: TSkImageFilters;
  Sigma: Single;
  I: LongInt;
begin
  Shadows := ShadowsOf(FStyle.TextShadow, FStyle);
  Filters := nil;
  { the last one is below the others }
  for I := High(Shadows) downto 0 do
    if Shadows[I].Color.Alpha > 0 then
    begin
      Sigma := BlurRadiusToSigma(Shadows[I].Blur);
      Insert(SkMakeDropShadowFilter(Shadows[I].X, Shadows[I].Y, Sigma, Sigma, Shadows[I].Color.ToSkColor4f, True, nil),
        Filters, Length(Filters));
    end;
  if Filters = nil then
    Result := nil
  else if Length(Filters) = 1 then
    Result := Filters[0]
  else
    Result := SkMakeMergeFilter(Filters);
end;

{ most text has no such line, so that is found out first }
procedure TDecorationPainter.Paint(LineThrough: Boolean);
var
  Shadow: TPaintFlags;
  I: LongInt;
  Any: Boolean;
begin
  if FDecorations = nil then
    Exit;
  Any := False;
  for I := 0 to FDecorations.Items.Size - 1 do
    Any := Any or (LineThrough and HasWord(FDecorations.Items[I].Line, Kw.kLineThrough)) or
      (not LineThrough and (HasWord(FDecorations.Items[I].Line, Kw.kUnderline) or
      HasWord(FDecorations.Items[I].Line, Kw.kOverline)));
  if not Any then
    Exit;
  FContext.Save;
  { no shadow in a clip }
  if not FText.IsTextClip then
  begin
    Shadow := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1));
    Shadow.ImageFilter := ShadowFilter;
    if Shadow.ImageFilter <> nil then
    begin
      { all lines in one layer, so that their shadows do not darken each other }
      FContext.SaveLayer(nil, Shadow);
      PaintAll(LineThrough, True);
      FContext.Restore;
    end;
  end;
  { now the lines themselves }
  PaintAll(LineThrough, False);
  FContext.Restore;
end;

{ without a context, so that nothing is drawn }
class function TDecorationPainter.BoundsOf(const Text: TDecoratedText): TRectF;
var
  Painter: TDecorationPainter;
begin
  Painter := TDecorationPainter.Create(nil, Text);
  if (Painter.FDecorations <> nil) and (Painter.FDecorations.Items.Size > 0) then
  begin
    Painter.PaintAll(False, False);
    Painter.PaintAll(True, False);
  end;
  Result := Painter.FBounds;
  Painter.Free;
end;

procedure TDecorationPainter.PaintExceptLineThrough;
begin
  Paint(False);
end;

procedure TDecorationPainter.PaintOnlyLineThrough;
begin
  Paint(True);
end;

end.
