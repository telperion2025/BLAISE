{ blink.nine_piece_image_painter - border-image: a picture is cut into nine pieces, which go to the corners, the sides
  and the middle of a box. After Chromium 150's third_party/blink/renderer/core/paint/nine_piece_image_painter.cc,
  core/style/nine_piece_image.cc and core/css/resolver/css_to_style_map.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE; and
  copyright (C) 1999 Lars Knoll and others, 2003-2008 Apple Inc., LGPL 2 or later, see licences/lgpl-2.txt. What is
  different here:
  - The values are read from the style for each drawing. }
unit blink.nine_piece_image_painter;

{$mode delphi}{$H+}

interface

uses
  blink.box_border_painter, blink.computed_style, blink.css_value, blink.css_value_keywords, blink.image_resource,
  blink.layout_geometry, blink.style_image, cc.paint_image, cc.paint_op_buffer;

type
  { a border-image, or a -webkit-mask-box-image }
  TNinePieceImage = record
  private
    { the values as they were written, read only when it is drawn }
    FStyle: TComputedStyle;
    FImage: TStyleImage;
    FSlice, FWidth, FOutset, FRepeat: TCSSValue;
  public
    class function BorderOf(Style: TComputedStyle; Images: TImageLoader): TNinePieceImage; static;
    class function MaskOf(Style: TComputedStyle; Images: TImageLoader): TNinePieceImage; static;
    { the mask of a -webkit-box-reflect, or nil }
    class function MaskOfReflection(Mask: TCSSValue; Style: TComputedStyle; Images: TImageLoader): TNinePieceImage;
      static;
    function IsNone: Boolean; inline;
    { there is one, and it could be loaded }
    function CanRender: Boolean;
    { it can go beyond the box }
    function Outsets: TPhysicalBoxStrut;
    { does nothing if it cannot be drawn }
    procedure Paint(Context: TPaintRecorder; const Rect: TPhysicalRect; Sides: TBoxSides = kAllSides);
  end;

{ how far the border-image goes beyond the box, whether it could be loaded or not }
function BorderImageOutsets(Style: TComputedStyle): TPhysicalBoxStrut;
{ the same for a -webkit-mask-box-image }
function MaskBoxImageOutsets(Style: TComputedStyle): TPhysicalBoxStrut;
{ the border of a box, with a picture or without }
procedure PaintBorderOrImage(Context: TPaintRecorder; const Rect: TPhysicalRect; Style: TComputedStyle;
  Images: TImageLoader; Bleed: TBleedAvoidance; Sides: TBoxSides = kAllSides);

implementation

uses
  Math, gfx.geometry, skia.blend_mode, blink.box_painter, blink.css_length_resolver, blink.css_primitive_value,
  blink.css_unit_type, blink.css_values, blink.image,
  blink.layout_style, blink.layout_unit, blink.length, blink.nine_piece_image_grid;

type
  Kw = TCSSValueID;


{ False: there is no room for a single one }
function FindTiles(Rule: TCSSValueID; Dest, Source: Single; out Scale, Phase, Spacing: Single): Boolean;
var
  Count: Single;
begin
  Result := True;
  Scale := 1;
  Phase := 0;
  Spacing := 0;
  case Rule of
    { a whole number of them, each a little larger or smaller }
    Kw.kRound:
      begin
        Count := Max(1, Floor(Single(Dest / Source) + 0.5));
        Scale := Dest / Single(Source * Count);
      end;
    { one in the middle, and as many beside it as there is room for, cut off at the ends }
    Kw.kRepeat:
      Phase := Single(Dest - Source) / 2;
    { a whole number at their own size, with equal gaps }
    Kw.kSpace:
      begin
        { as many as fit in completely }
        Count := Floor(Single(Dest / Source));
        if Count = 0 then
          Exit(False);
        { there is a gap before the first and after the last one too }
        Spacing := Single(Dest - Single(Source * Count)) / (Double(Count) + 1);
        Phase := Spacing;
      end;
  end;
end;

{ TNinePieceImage }

class function TNinePieceImage.BorderOf(Style: TComputedStyle; Images: TImageLoader): TNinePieceImage;
begin
  Result.FStyle := Style;
  Result.FImage := TStyleImage.Create(Style.BorderImageSource, Images);
  Result.FSlice := Style.BorderImageSlice;
  Result.FWidth := Style.BorderImageWidth;
  Result.FOutset := Style.BorderImageOutset;
  Result.FRepeat := Style.BorderImageRepeat;
end;

class function TNinePieceImage.MaskOf(Style: TComputedStyle; Images: TImageLoader): TNinePieceImage;
begin
  Result.FStyle := Style;
  Result.FImage := TStyleImage.Create(Style.WebkitMaskBoxImageSource, Images);
  Result.FSlice := Style.WebkitMaskBoxImageSlice;
  Result.FWidth := Style.WebkitMaskBoxImageWidth;
  Result.FOutset := Style.WebkitMaskBoxImageOutset;
  Result.FRepeat := Style.WebkitMaskBoxImageRepeat;
end;

{ written as one list: the picture, sizes with slashes, and the rule }
class function TNinePieceImage.MaskOfReflection(Mask: TCSSValue; Style: TComputedStyle;
  Images: TImageLoader): TNinePieceImage;
var
  Source, Part: TCSSValue;
  Sizes: TCSSValueList;
  Zero: TCSSValue;
  I: LongInt;
begin
  Result.FStyle := Style;
  Source := nil;
  Zero := TCSSNumericLiteralValue.Create(0, TUnitType.kNumber);
  { without sizes it is not cut, and its middle is drawn }
  Result.FSlice := TCSSBorderImageSliceValue.Create(TCSSQuadValue.Create(Zero), True);
  Result.FWidth := nil;
  Result.FOutset := nil;
  Result.FRepeat := nil;
  if Mask is TCSSValueList then
    for I := 0 to TCSSValueList(Mask).Count - 1 do
    begin
      Part := TCSSValueList(Mask)[I];
      { slice / width / outset }
      if (Part is TCSSValueList) and (TCSSValueList(Part).Separator = TCSSValueListSeparator.kSlash) then
      begin
        Sizes := TCSSValueList(Part);
        Result.FSlice := Sizes[0];
        if Sizes.Count > 1 then
          Result.FWidth := Sizes[1];
        if Sizes.Count > 2 then
          Result.FOutset := Sizes[2];
      end
      { the picture comes first }
      else if I = 0 then
        Source := Part
      else
        Result.FRepeat := Part;
    end;
  Result.FImage := TStyleImage.Create(Source, Images);
end;

{ the property is none }
function TNinePieceImage.IsNone: Boolean;
begin
  Result := FImage.IsNone;
end;

function TNinePieceImage.CanRender: Boolean;
begin
  Result := not FImage.IsNone and FImage.CanRender;
end;

{ a number, which is Factor. False if it is something else }
function TakesNumber(Value: TCSSValue; Zoom: Single; out Factor: Double): Boolean;
var
  Resolver: TCSSLengthResolver;
begin
  Result := (Value is TCSSPrimitiveValue) and TCSSPrimitiveValue(Value).IsNumber;
  Factor := 0;
  if not Result then
    Exit;
  Resolver := NewPixelResolver(Zoom);
  Factor := TCSSPrimitiveValue(Value).ComputeNumber(Resolver);
  Resolver.Free;
end;

{ how far it goes beyond the box on each side }
function OutsetsFrom(Value: TCSSValue; Style: TComputedStyle): TPhysicalBoxStrut;
var
  Quad: TCSSQuadValue;
  Border: TPhysicalBoxStrut;

  function Side(Part: TCSSValue; const Width: TLayoutUnit): TLayoutUnit;
  var
    Factor: Double;
  begin
    { a number is times the width of the border }
    if TakesNumber(Part, Style.EffectiveZoom, Factor) then
      Result := LayoutUnit(Factor * Width.ToInt)
    { anything else is a length }
    else if Part is TCSSPrimitiveValue then
      Result := LayoutUnit(ComputedLength(Part, Style.EffectiveZoom).Pixels)
    else
      Result := LayoutUnit(0);
  end;

begin
  { never set }
  if not (Value is TCSSQuadValue) then
    Exit(Default(TPhysicalBoxStrut));
  Quad := TCSSQuadValue(Value);
  Border := Style.UsedBorderWidths;
  Result := TPhysicalBoxStrut.Create(Side(Quad.Top, Border.Top), Side(Quad.Right, Border.Right),
    Side(Quad.Bottom, Border.Bottom), Side(Quad.Left, Border.Left));
end;

function TNinePieceImage.Outsets: TPhysicalBoxStrut;
begin
  Result := OutsetsFrom(FOutset, FStyle);
end;

procedure TNinePieceImage.Paint(Context: TPaintRecorder; const Rect: TPhysicalRect; Sides: TBoxSides);
var
  Around: TPhysicalRect;
  Room, Unzoomed: TSizeF;
  Zoom: Single;
  Image: IImage;
  Values: TNinePieceValues;
  Grid: TNinePieceGrid;
  Slices: TCSSQuadValue;
  Quality: TFilterQuality;
  Column, Row: LongInt;

  { if it isn't one of four, they are all automatic }
  function PartOf(Value: TCSSValue; Side: TBoxSide): TCSSValue;
  begin
    Result := nil;
    if Value is TCSSQuadValue then
      case Side of
        kTopSide: Result := TCSSQuadValue(Value).Top;
        kRightSide: Result := TCSSQuadValue(Value).Right;
        kBottomSide: Result := TCSSQuadValue(Value).Bottom;
        kLeftSide: Result := TCSSQuadValue(Value).Left;
      end;
  end;

  { in pixels of the picture, or as a percentage of it }
  function SliceOf(Value: TCSSValue): TLength;
  var
    Number: Double;
  begin
    { whole pixels }
    if TakesNumber(Value, Zoom, Number) then
      Result := TLength.FromPixels(Floor(Number + 0.5))
    else
      Result := ComputedLength(Value, Zoom);
  end;

  { how thick the drawn border is }
  function WidthOf(Value: TCSSValue): TBorderImageWidth;
  begin
    Result.IsNumber := TakesNumber(Value, Zoom, Result.Number);
    if Result.IsNumber then
      Exit;
    if Value is TCSSPrimitiveValue then
      Result.Length := ComputedLength(Value, Zoom)
    else
      Result.Length := TLength.Create(TLengthType.kAuto);
  end;

  { one word for both axes, or two }
  procedure TakeRules;
  begin
    Values.RuleX := Kw.kStretch;
    Values.RuleY := Kw.kStretch;
    if FRepeat is TCSSValuePair then
    begin
      Values.RuleX := TCSSIdentifierValue(TCSSValuePair(FRepeat).First).ValueID;
      Values.RuleY := TCSSIdentifierValue(TCSSValuePair(FRepeat).Second).ValueID;
    end
    else if FRepeat is TCSSIdentifierValue then
    begin
      Values.RuleX := TCSSIdentifierValue(FRepeat).ValueID;
      Values.RuleY := Values.RuleX;
    end;
  end;

  { one of the nine }
  procedure PaintPiece(const Piece: TNinePiece);
  var
    Tiling: TImageTiling;
    ScaleX, ScaleY, PhaseX, PhaseY, SpacingX, SpacingY: Single;
  begin
    if not Piece.IsDrawable then
      Exit;
    { stretched both ways: a single picture }
    if (Piece.RuleX = Kw.kStretch) and (Piece.RuleY = Kw.kStretch) then
    begin
      Image.Draw(Context, Piece.Dest, Piece.Source, kSkBlendSrcOver, Quality);
      Exit;
    end;
    { if none fits along one axis nothing is drawn, not even along the other }
    if not FindTiles(Piece.RuleX, Piece.Dest.Width, Single(Piece.Source.Width * Piece.ScaleX), ScaleX, PhaseX,
      SpacingX) or not FindTiles(Piece.RuleY, Piece.Dest.Height,
      Single(Piece.Source.Height * Piece.ScaleY), ScaleY, PhaseY, SpacingY) then
      Exit;
    Tiling.ImageRect := Piece.Source;
    Tiling.Spacing := TSizeF.Create(SpacingX, SpacingY);
    { its own scale and that of the rule together }
    Tiling.Scale.X := Piece.ScaleX * ScaleX;
    Tiling.Scale.Y := Piece.ScaleY * ScaleY;
    { the pattern begins at the corner of the whole picture, so its part has to be taken off }
    Tiling.Phase := TPointF.Create(Piece.Dest.X + Single(PhaseX - Single(Piece.Source.X * Tiling.Scale.X)),
      Piece.Dest.Y + Single(PhaseY - Single(Piece.Source.Y * Tiling.Scale.Y)));
    Image.DrawTiled(Context, Piece.Dest, Tiling, kSkBlendSrcOver, Quality);
  end;

begin
  { a picture that is not there yet }
  if not CanRender or not (FSlice is TCSSBorderImageSliceValue) then
    Exit;
  { the box and what the picture is allowed beyond it }
  Around := Rect;
  Around.Expand(Outsets);
  Zoom := FStyle.EffectiveZoom;
  Room := TSizeF.Create(Around.Width.ToFloat, Around.Height.ToFloat);
  { a gradient is made in the size that is needed }
  Image := FImage.GetImage(FStyle, FImage.ImageSize(Zoom, Room));
  if Image = nil then
    Exit;
  TakeRules;
  Slices := TCSSBorderImageSliceValue(FSlice).Slices;
  Values.Fill := TCSSBorderImageSliceValue(FSlice).Fill;
  Values.Slices[kTopSide] := SliceOf(Slices.Top);
  Values.Slices[kRightSide] := SliceOf(Slices.Right);
  Values.Slices[kBottomSide] := SliceOf(Slices.Bottom);
  Values.Slices[kLeftSide] := SliceOf(Slices.Left);
  { the widths say nothing if there are not four of them }
  Values.Widths[kTopSide] := WidthOf(PartOf(FWidth, kTopSide));
  Values.Widths[kRightSide] := WidthOf(PartOf(FWidth, kRightSide));
  Values.Widths[kBottomSide] := WidthOf(PartOf(FWidth, kBottomSide));
  Values.Widths[kLeftSide] := WidthOf(PartOf(FWidth, kLeftSide));
  { a picture without a size of its own is measured in pixels of CSS too, which tells how many of its pixels go to
    one }
  Unzoomed := FImage.ImageSize(1, TSizeF.Create(Room.Width / Zoom, Room.Height / Zoom));
  Grid := TNinePieceGrid.Create(Values, Image.Size, Image.Size.Width / Unzoomed.Width,
    Image.Size.Height / Unzoomed.Height, Zoom, ToPixelSnappedRect(Around), FStyle.UsedBorderWidths, Sides);

  Quality := ImageQualityOf(FStyle);
  for Column := 0 to 2 do
    for Row := 0 to 2 do
      PaintPiece(Grid.PieceAt(Column, Row));
end;

{ --- for others }

{ also used to see what must be drawn again }
function BorderImageOutsets(Style: TComputedStyle): TPhysicalBoxStrut;
begin
  if (Style.BorderImageSource = nil) or IsWordValue(Style.BorderImageSource, Kw.kNone) then
    Result := Default(TPhysicalBoxStrut)
  else
    Result := OutsetsFrom(Style.BorderImageOutset, Style);
end;

function MaskBoxImageOutsets(Style: TComputedStyle): TPhysicalBoxStrut;
begin
  if (Style.WebkitMaskBoxImageSource = nil) or IsWordValue(Style.WebkitMaskBoxImageSource, Kw.kNone) then
    Result := Default(TPhysicalBoxStrut)
  else
    Result := OutsetsFrom(Style.WebkitMaskBoxImageOutset, Style);
end;

{ only without a picture is the border-style used }
procedure PaintBorderOrImage(Context: TPaintRecorder; const Rect: TPhysicalRect; Style: TComputedStyle;
  Images: TImageLoader; Bleed: TBleedAvoidance; Sides: TBoxSides);
var
  Image: TNinePieceImage;
begin
  Image := TNinePieceImage.BorderOf(Style, Images);
  if Image.CanRender then
    Image.Paint(Context, Rect, Sides)
  else
    PaintBoxBorder(Context, Rect, Style, Bleed, Sides);
end;

end.
