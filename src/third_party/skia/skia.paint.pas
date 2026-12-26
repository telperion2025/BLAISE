{ skia.paint - how a shape is to be drawn. After include/core/SkPaint.h and SkBlendMode.h and
  src/core/SkPaint.cpp and SkBlendMode.cpp of the Skia that is in Chromium 150. Copyright 2006
  The Android Open Source Project. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see licences/skia.txt.

  What is different here:
  - a paint is a plain record; the only path effects are dashes;
  - blenders of one's own are left out. }
unit skia.paint;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}

interface

uses skia.color, skia.dash, skia.scan_hair, skia.stroke;

type
  TSkBlendMode = (kSkBlendClear, kSkBlendSrc, kSkBlendDst, kSkBlendSrcOver, kSkBlendDstOver,
    kSkBlendSrcIn, kSkBlendDstIn, kSkBlendSrcOut, kSkBlendDstOut, kSkBlendSrcATop,
    kSkBlendDstATop, kSkBlendXor, kSkBlendPlus, kSkBlendModulate, kSkBlendScreen,
    kSkBlendOverlay, kSkBlendDarken, kSkBlendLighten, kSkBlendColorDodge, kSkBlendColorBurn,
    kSkBlendHardLight, kSkBlendSoftLight, kSkBlendDifference, kSkBlendExclusion,
    kSkBlendMultiply, kSkBlendHue, kSkBlendSaturation, kSkBlendColor, kSkBlendLuminosity);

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
    class operator Initialize(var P: TSkPaint);
    { from 0 to 255, as the colour has it }
    function Alpha: Byte;
    procedure SetAlpha(Value: Byte);
    procedure SetColor(Value: TSkColor);
    function StrokeRec(ResScale: Single = 1): TSkStrokeRec;
  end;

{ a pixel that is covered in part can be drawn as one that shines through }
function SkBlendSupportsCoverageAsAlpha(Mode: TSkBlendMode): Boolean;

implementation

class operator TSkPaint.Initialize(var P: TSkPaint);
begin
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
      Result.Width := -1;
    kSkStrokeAndFill:
      if StrokeWidth = 0 then
        Result.Width := -1
      else
        Result.StrokeAndFill := True;
  end;
end;

function SkBlendSupportsCoverageAsAlpha(Mode: TSkBlendMode): Boolean;
begin
  Result := Mode in [kSkBlendDst, kSkBlendDstOver, kSkBlendPlus, kSkBlendDstOut, kSkBlendSrcATop,
    kSkBlendSrcOver, kSkBlendXor];
end;

end.
