{ skia.paint - how a shape is to be drawn. After include/core/SkPaint.h and
  src/core/SkPaint.cpp of the Skia that is in Chromium 150. Copyright 2006 The Android Open
  Source Project. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here:
  - a paint is a plain record; the only path effects are dashes, and the only mask filters blurs;
  - blenders of one's own are left out. }
unit skia.paint;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}

interface

uses
  skia.blend_mode, skia.color, skia.color_filter, skia.dash, skia.mask_blur, skia.scan_hair, skia.shader,
  skia.stroke;

type
  { filled, a line around it, or both }
  TSkPaintStyle = (kSkFill, kSkStroke, kSkStrokeAndFill);

  { how something is drawn, but not what }
  TSkPaint = record
    Color: TSkColor4f;
    Style: TSkPaintStyle;
    { for lines: how wide, and how far sharp corners may stick out }
    StrokeWidth, StrokeMiter: Single;
    { how lines end, and how they meet }
    StrokeCap: TSkStrokeCap;
    StrokeJoin: TSkStrokeJoin;
    { smooth edges, and dots against stripes of colour }
    AntiAlias, Dither: Boolean;
    BlendMode: TSkBlendMode;
    Dash: TSkDash;
    { colours for places, in place of Color, of which only alpha counts then }
    Shader: ISkShader;
    ColorFilter: ISkColorFilter;
    { soft edges }
    Blur: TSkMaskBlur;
    class operator Initialize(var P: TSkPaint);
    { from 0 to 255, as the colour has it }
    function Alpha: Byte;
    { whatever is drawn with it, everything stays as it was }
    function DrawsNothing: Boolean;
    procedure SetAlpha(Value: Byte);
    procedure SetColor(Value: TSkColor);
    function StrokeRec(ResScale: Single = 1): TSkStrokeRec;
  end;

implementation

class operator TSkPaint.Initialize(var P: TSkPaint);
begin
  { black, and the whole shape is filled }
  P.Color := TSkColor4f.Create(0, 0, 0, 1);
  P.Style := kSkFill;
  { 0 is the thinnest line that there is }
  P.StrokeWidth := 0;
  P.StrokeMiter := kSkDefaultMiter;
  P.StrokeCap := kSkButtCap;
  P.StrokeJoin := kSkMiterJoin;
  P.AntiAlias := False;
  P.Dither := False;
  { over what is there }
  P.BlendMode := kSkBlendSrcOver;
end;

{ then nobody has to do the work }
function TSkPaint.DrawsNothing: Boolean;
begin
  { something transparent changes nothing with these modes }
  Result := (BlendMode = kSkBlendDst) or (Alpha = 0) and (ColorFilter = nil) and (BlendMode in [kSkBlendSrcOver,
    kSkBlendSrcATop, kSkBlendDstOut, kSkBlendDstOver, kSkBlendPlus]);
end;

{ from 0 to 255 }
function TSkPaint.Alpha: Byte;
begin
  Result := Color.ToSkColor shr 24;
end;

{ the colour itself stays }
procedure TSkPaint.SetAlpha(Value: Byte);
begin
  Color.A := Single(Value) * Single(1 / 255);
end;

procedure TSkPaint.SetColor(Value: TSkColor);
begin
  Color := TSkColor4f.FromSkColor(Value);
end;

{ all that is needed to make a shape from a line }
function TSkPaint.StrokeRec(ResScale: Single): TSkStrokeRec;
begin
  Result.Width := StrokeWidth;
  Result.StrokeAndFill := False;
  Result.MiterLimit := StrokeMiter;
  Result.ResScale := ResScale;
  Result.Cap := StrokeCap;
  Result.Join := StrokeJoin;
  { a filled shape has no line }
  case Style of
    kSkFill:
      { less than 0 means that it is filled }
      Result.Width := -1;
    kSkStrokeAndFill:
      { a line without a width adds nothing to the shape }
      if StrokeWidth = 0 then
        Result.Width := -1
      else
        Result.StrokeAndFill := True;
  end;
end;

end.
