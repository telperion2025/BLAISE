{ skia.paint - how a shape is to be drawn. After include/core/SkPaint.h and
  src/core/SkPaint.cpp of the Skia that is in Chromium 150. Copyright 2006 The Android Open
  Source Project. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/skia.txt.

  What is different here:
  - a paint is a plain record; the only path effects are dashes, and the only mask filters blurs;
  - blenders of one's own are left out. }
unit skia.paint;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}

interface

uses
  skia.blend_mode, skia.color, skia.color_filter, skia.dash, skia.mask_blur, skia.scan_hair, skia.shader,
  skia.stroke;

type
  TSkPaintStyle = (kSkFill, kSkStroke, kSkStrokeAndFill);

  TSkPaint = record
    Color: TSkColor4f;
    Style: TSkPaintStyle;
    StrokeWidth, StrokeMiter: Single;
    StrokeCap: TSkStrokeCap;
    StrokeJoin: TSkStrokeJoin;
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
  P.StrokeWidth := 0;
  P.StrokeMiter := kSkDefaultMiter;
  P.StrokeCap := kSkButtCap;
  P.StrokeJoin := kSkMiterJoin;
  P.AntiAlias := False;
  P.Dither := False;
  P.BlendMode := kSkBlendSrcOver;
end;

function TSkPaint.DrawsNothing: Boolean;
begin
  { something transparent changes nothing with these modes }
  Result := (BlendMode = kSkBlendDst) or (Alpha = 0) and (ColorFilter = nil) and (BlendMode in [kSkBlendSrcOver,
    kSkBlendSrcATop, kSkBlendDstOut, kSkBlendDstOver, kSkBlendPlus]);
end;

function TSkPaint.Alpha: Byte;
begin
  Result := Color.ToSkColor shr 24;
end;

procedure TSkPaint.SetAlpha(Value: Byte);
begin
  Color.A := Single(Value) * Single(1 / 255);
end;

procedure TSkPaint.SetColor(Value: TSkColor);
begin
  Color := TSkColor4f.FromSkColor(Value);
end;

function TSkPaint.StrokeRec(ResScale: Single): TSkStrokeRec;
begin
  Result.Width := StrokeWidth;
  Result.StrokeAndFill := False;
  Result.MiterLimit := StrokeMiter;
  Result.ResScale := ResScale;
  Result.Cap := StrokeCap;
  Result.Join := StrokeJoin;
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
