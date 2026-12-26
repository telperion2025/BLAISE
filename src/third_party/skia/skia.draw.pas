{ skia.draw - draws shapes on pixels. After src/core/SkDraw.cpp, SkDraw.h, SkDrawProcs.h and
  SkPathUtils.cpp and SkBlitter::Choose of the Skia that is in Chromium 150. Copyright 2006
  The Android Open Source Project; 2011-2025 Google Inc. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/skia.txt. }
unit skia.draw;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  skia.rect, skia.matrix, skia.rrect, skia.path, skia.pixmap, skia.blitter, skia.raster_clip,
  skia.scan_hair, skia.stroke, skia.dash, skia.paint;

type
  { points on their own, each two joined, or all of them }
  TSkPointMode = (kSkPoints, kSkLines, kSkPolygon);

  TSkDraw = record
  private
    procedure DrawDevPath(const Raw: TSkPathRaw; const Paint: TSkPaint; DoFill: Boolean);
    function DrawHairPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt;
      const Paint: TSkPaint): Boolean;
    procedure DrawDashedLine(const A, B: TSkPoint; const Paint: TSkPaint);
  public
    Dst: TSkPixmap;
    CTM: TSkMatrix;
    Clip: PSkRasterClip;
    procedure DrawPaint(const Paint: TSkPaint);
    procedure DrawRect(const R: TSkRect; const Paint: TSkPaint);
    procedure DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
    procedure DrawPath(const Path: TSkPath; const Paint: TSkPaint);
    procedure DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt; const Paint: TSkPaint);
  end;

{ the outline of what Paint draws of Src. False: Dst is to be drawn as a thin line }
function SkFillPathWithPaint(const Src: TSkPath; const Paint: TSkPaint; out Dst: TSkPath;
  Cull: PSkRect; const CTM: TSkMatrix): Boolean;

implementation

uses skia.argb32_blitter, skia.blend_mode, skia.color, skia.pipeline_blitter;

type
  TRectKind = (kFillRect, kStrokeRect, kHairRect, kPathRect);

function FitsInBytes(const C: TSkColor4f): Boolean;
begin
  Result := (C.R >= 0) and (C.R <= 1) and (C.G >= 0) and (C.G <= 1) and (C.B >= 0) and (C.B <= 1);
end;

function ChooseBlitter(const Draw: TSkDraw; const Paint: TSkPaint; const DevBounds: TSkRect): TSkBlitter;
var
  P: TSkPaint;
  IsSolid: Boolean;
begin
  P := Paint;
  IsSolid := (P.Alpha = 255) and (P.Shader = nil);
  case P.BlendMode of
    kSkBlendSrc:
      if IsSolid then
        P.BlendMode := kSkBlendSrcOver;
    kSkBlendDst:
      Exit(TSkNullBlitter.Create);
    kSkBlendDstIn:
      if IsSolid then
        Exit(TSkNullBlitter.Create);
    kSkBlendClear:
      begin
        P.Shader := nil;
        P.BlendMode := kSkBlendSrc;
        P.SetColor(0);
      end;
  end;
  P.Dither := P.Dither and (P.Shader <> nil) and not P.Shader.IsConstant;
  { the short ways are only for colours over others }
  if not P.Dither and (P.Shader = nil) and (P.BlendMode = kSkBlendSrcOver) and FitsInBytes(P.Color)
    and (Draw.Dst.Format = kSkN32) then
    Exit(SkCreateColorBlitter(Draw.Dst, P.Color.ToSkColor));
  Result := SkCreatePipelineBlitter(Draw.Dst, P, Draw.CTM, DevBounds);
  if Result = nil then
    Result := TSkNullBlitter.Create;
end;

function SkFillPathWithPaint(const Src: TSkPath; const Paint: TSkPaint; out Dst: TSkPath;
  Cull: PSkRect; const CTM: TSkMatrix): Boolean;
var
  Rec: TSkStrokeRec;
  Builder: TSkPathBuilder;
begin
  if not Src.IsFinite then
  begin
    Dst := TSkPath.Empty;
    Exit(False);
  end;
  Rec := Paint.StrokeRec(SkComputeResScaleForStroking(CTM));
  Dst := Src;
  if not Paint.Dash.IsNone and Paint.Dash.FilterPath(Builder, Src, Rec, Cull) then
    Dst := Builder.Detach;
  Builder.Reset;
  if Rec.ApplyToPath(Dst, Builder) then
    Dst := Builder.Detach;
  if not Dst.IsFinite then
    Dst := TSkPath.Empty;
  Result := not Rec.IsHairline;
end;

{ numbers so large that sums with them go wrong }
function TooBigForMath(const R: TSkRect): Boolean;
const
  kLimit: Single = 3.402823466e+38 * 0.25;
begin
  Result := not ((R.Left >= -kLimit) and (R.Top >= -kLimit) and (R.Right <= kLimit) and
    (R.Bottom <= kLimit));
end;

function FitsInFixed(const R: TSkRect): Boolean;
const
  kLimit: Single = 32767;
begin
  Result := (R.Left >= -kLimit) and (R.Top >= -kLimit) and (R.Right <= kLimit) and
    (R.Bottom <= kLimit);
end;

{ how long, roughly }
function FastLength(const V: TSkPoint): Single;
var
  X, Y: Single;
begin
  X := Abs(V.X);
  Y := Abs(V.Y);
  if X < Y then
    Result := Y + X * Single(0.5)
  else
    Result := X + Y * Single(0.5);
end;

{ a smooth line that is no thicker than a pixel is drawn as one that is that thick, but paler }
function TreatAsHairline(const Paint: TSkPaint; const M: TSkMatrix; out Coverage: Single): Boolean;
var
  V: array[0..1] of TSkPoint;
  Len0, Len1: Single;
begin
  Coverage := 1;
  if Paint.Style <> kSkStroke then
    Exit(False);
  if Paint.StrokeWidth = 0 then
    Exit(True);
  if not Paint.AntiAlias or M.HasPerspective then
    Exit(False);
  V[0].SetXY(Paint.StrokeWidth, 0);
  V[1].SetXY(0, Paint.StrokeWidth);
  M.MapVectors(@V[0], @V[0], 2);
  Len0 := FastLength(V[0]);
  Len1 := FastLength(V[1]);
  Result := (Len0 <= 1) and (Len1 <= 1);
  if Result then
    Coverage := SkMidpoint(Len0, Len1);
end;

function WithHairline(const Paint: TSkPaint; const M: TSkMatrix): TSkPaint;
var
  Coverage: Single;
begin
  Result := Paint;
  if not TreatAsHairline(Paint, M, Coverage) then
    Exit;
  if Coverage = 1 then
    Result.StrokeWidth := 0
  else if SkBlendSupportsCoverageAsAlpha(Paint.BlendMode) then
  begin
    Result.StrokeWidth := 0;
    Result.SetAlpha(LongInt(Paint.Alpha) * FloatToInt(Coverage * Single(256)) shr 8);
  end;
end;

function StrokeSize(const Paint: TSkPaint; const M: TSkMatrix): TSkPoint;
begin
  Result := M.MapVector(Paint.StrokeWidth, Paint.StrokeWidth);
  Result.SetXY(Abs(Result.X), Abs(Result.Y));
end;

function RectKindOf(const R: TSkRect; const Paint: TSkPaint; const M: TSkMatrix): TRectKind;
var
  Style: TSkPaintStyle;
begin
  Style := Paint.Style;
  if (Style = kSkStrokeAndFill) and (Paint.StrokeWidth = 0) then
    Style := kSkFill;
  if not Paint.Dash.IsNone or not M.RectStaysRect or (Style = kSkStrokeAndFill) then
    Result := kPathRect
  else if Style = kSkFill then
    Result := kFillRect
  else if Paint.StrokeWidth = 0 then
    Result := kHairRect
  else if not R.IsEmpty and (Paint.StrokeJoin = kSkMiterJoin) and (Paint.StrokeMiter >= kSkSqrt2) then
    Result := kStrokeRect
  else
    Result := kPathRect;
end;

procedure TSkDraw.DrawPaint(const Paint: TSkPaint);
var
  Blitter: TSkBlitter;
begin
  if Clip^.IsEmpty then
    Exit;
  Blitter := ChooseBlitter(Self, Paint, TSkRect.Make(Dst.Bounds));
  Clip^.FillIRect(Dst.Bounds, Blitter);
  Blitter.Free;
end;

procedure TSkDraw.DrawRect(const R: TSkRect; const Paint: TSkPaint);
var
  Kind: TRectKind;
  Dev, Box: TSkRect;
  Corners: array[0..1] of TSkPoint;
  Size: TSkPoint;
  Blitter: TSkBlitter;
begin
  if Clip^.IsEmpty then
    Exit;
  Kind := RectKindOf(R, Paint, CTM);
  if Kind <> kPathRect then
  begin
    Corners[0].SetXY(R.Left, R.Top);
    Corners[1].SetXY(R.Right, R.Bottom);
    CTM.MapPoints(@Corners[0], @Corners[0], 2);
    Dev := TSkRect.MakeLTRB(Corners[0].X, Corners[0].Y, Corners[1].X, Corners[1].Y).MakeSorted;
    Box := Dev;
    if Paint.Style <> kSkFill then
      if Paint.StrokeWidth = 0 then
        Box.Outset(1, 1)
      else
      begin
        Size := StrokeSize(Paint, CTM);
        Box.Outset(Size.X * Single(0.5), Size.Y * Single(0.5));
      end;
    if TooBigForMath(Box) then
      Exit;
    if not FitsInFixed(Box) and (Kind <> kHairRect) then
      Kind := kPathRect;
  end;
  if Kind = kPathRect then
  begin
    DrawPath(TSkPath.MakeRect(R), Paint);
    Exit;
  end;
  if Clip^.QuickReject(Box.RoundOut) then
    Exit;
  Blitter := ChooseBlitter(Self, Paint, Dev);
  case Kind of
    kFillRect:
      if Paint.AntiAlias then
        Clip^.AntiFillRect(Dev, Blitter)
      else
        Clip^.FillRect(Dev, Blitter);
    kStrokeRect:
      if Paint.AntiAlias then
        Clip^.AntiFrameRect(Dev, Size, Blitter)
      else
        Clip^.FrameRect(Dev, Size, Blitter);
    kHairRect:
      if Paint.AntiAlias then
        Clip^.AntiHairRect(Dev, Blitter)
      else
        Clip^.HairRect(Dev, Blitter);
  end;
  Blitter.Free;
end;

procedure TSkDraw.DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
begin
  DrawPath(TSkPath.MakeRRect(R), Paint);
end;

procedure TSkDraw.DrawDevPath(const Raw: TSkPathRaw; const Paint: TSkPaint; DoFill: Boolean);
var
  Blitter: TSkBlitter;
begin
  if TooBigForMath(Raw.Bounds) then
    Exit;
  Blitter := ChooseBlitter(Self, Paint, Raw.Bounds);
  if not DoFill then
    Clip^.HairPath(Raw, Blitter, Paint.StrokeCap, Paint.AntiAlias)
  else if Paint.AntiAlias then
    Clip^.AntiFillPath(Raw, Blitter)
  else
    Clip^.FillPath(Raw, Blitter);
  Blitter.Free;
end;

procedure TSkDraw.DrawPath(const Path: TSkPath; const Paint: TSkPaint);
var
  Thin: TSkPaint;
  Shape: TSkPath;
  Inverse: TSkMatrix;
  Cull: TSkRect;
  CullPtr: PSkRect;
  DoFill: Boolean;
begin
  if Clip^.IsEmpty then
    Exit;
  Thin := WithHairline(Paint, CTM);
  DoFill := True;
  Shape := Path;
  if not Thin.Dash.IsNone or (Thin.Style <> kSkFill) then
  begin
    CullPtr := nil;
    if CTM.Invert(Inverse) then
    begin
      Cull := Inverse.MapRect(TSkRect.Make(Clip^.Bounds.MakeOutset(1, 1)));
      CullPtr := @Cull;
    end;
    DoFill := SkFillPathWithPaint(Path, Thin, Shape, CullPtr, CTM);
  end;
  if not CTM.IsIdentity then
    Shape := Shape.Transform(CTM);
  if not Shape.IsFinite then
    Exit;
  DrawDevPath(Shape.Raw(True), Thin, DoFill);
end;

{ what needs no outlines. False when this does }
function TSkDraw.DrawHairPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt;
  const Paint: TSkPaint): Boolean;
const
  kMaxPoints = 32;
var
  Radius: Single;
  Blitter: TSkBlitter;
  Dev: array[0..kMaxPoints - 1] of TSkPoint;
  N, I: LongInt;
  R, ClipBounds: TSkRect;
begin
  Result := False;
  if not Paint.Dash.IsNone then
    Exit;
  Radius := -1;
  if Paint.StrokeWidth = 0 then
    Radius := 0.5
  else if (Paint.StrokeCap <> kSkRoundCap) and CTM.IsScaleTranslate and (Mode = kSkPoints) and
    SkNearlyZero(CTM.ScaleX - CTM.ScaleY) then
    Radius := Paint.StrokeWidth * Abs(CTM.ScaleX) * Single(0.5);
  ClipBounds := TSkRect.Make(Clip^.Bounds);
  if not (Radius > 0) or not FitsInFixed(ClipBounds) then
    Exit;
  Result := True;
  Blitter := ChooseBlitter(Self, Paint, TSkRect.MakeEmpty);
  while Count > 0 do
  begin
    N := SkMin(Count, kMaxPoints);
    CTM.MapPoints(@Dev[0], Points, N);
    if not SkArePointsFinite(@Dev[0], N) then
      Break;
    if (Paint.StrokeWidth = 0) and (Mode <> kSkPoints) then
    begin
      if Mode = kSkPolygon then
        if Paint.AntiAlias then
          Clip^.AntiHairLine(@Dev[0], N, Blitter)
        else
          Clip^.HairLine(@Dev[0], N, Blitter)
      else
        for I := 0 to N div 2 - 1 do
          if Paint.AntiAlias then
            Clip^.AntiHairLine(@Dev[I * 2], 2, Blitter)
          else
            Clip^.HairLine(@Dev[I * 2], 2, Blitter);
    end
    else
      for I := 0 to N - 1 do
        if not Paint.AntiAlias and (Radius <= 0.5) then
          Clip^.FillIRect(TSkIRect.MakeXYWH(SkFloorToInt(Dev[I].X), SkFloorToInt(Dev[I].Y), 1, 1), Blitter)
        else
        begin
          R := TSkRect.MakeLTRB(Dev[I].X - Radius, Dev[I].Y - Radius, Dev[I].X + Radius, Dev[I].Y + Radius);
          if not R.Intersect(ClipBounds) then
            Continue;
          if Paint.AntiAlias then
            Clip^.AntiFillRect(R, Blitter)
          else
            Clip^.FillRect(R, Blitter);
        end;
    if N = Count then
      Break;
    { a line goes on from the last one }
    if Mode = kSkPolygon then
      Dec(N);
    Inc(Points, N);
    Dec(Count, N);
  end;
  Blitter.Free;
end;

procedure TSkDraw.DrawDashedLine(const A, B: TSkPoint; const Paint: TSkPaint);
var
  Line: TSkPath;
  Dashes: TSkDashPoints;
  Filled: TSkPaint;
  I: LongInt;
begin
  Line := TSkPath.MakeLine(A, B);
  Filled := Paint;
  if not Paint.Dash.AsPoints(Dashes, Line, Paint.StrokeRec, CTM, TSkRect.Make(Clip^.Bounds)) then
  begin
    Filled.Style := kSkStroke;
    DrawPath(Line, Filled);
    Exit;
  end;
  Filled.Dash := Default(TSkDash);
  Filled.Style := kSkFill;
  if not Dashes.First.IsEmpty then
    DrawPath(Dashes.First, Filled);
  if not Dashes.Last.IsEmpty then
    DrawPath(Dashes.Last, Filled);
  for I := 0 to High(Dashes.Points) do
    DrawRect(TSkRect.MakeLTRB(Dashes.Points[I].X - Dashes.Size.X, Dashes.Points[I].Y - Dashes.Size.Y,
      Dashes.Points[I].X + Dashes.Size.X, Dashes.Points[I].Y + Dashes.Size.Y), Filled);
end;

procedure TSkDraw.DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt; const Paint: TSkPaint);
var
  Other: TSkPaint;
  Radius, L, T: Single;
  I: LongInt;
begin
  if Mode = kSkLines then
    Count := Count and not 1;
  if (Count = 0) or Clip^.IsEmpty then
    Exit;
  if DrawHairPoints(Mode, Points, Count, Paint) then
    Exit;
  if not SkArePointsFinite(Points, Count) then
    Exit;
  if (Mode = kSkLines) and (Count = 2) and not Paint.Dash.IsNone then
  begin
    DrawDashedLine(Points[0], Points[1], Paint);
    Exit;
  end;
  Other := Paint;
  if Mode = kSkPoints then
  begin
    Other.Style := kSkFill;
    Radius := Paint.StrokeWidth * Single(0.5);
    for I := 0 to Count - 1 do
      if Paint.StrokeCap = kSkRoundCap then
        DrawPath(TSkPath.MakeOval(TSkRect.MakeLTRB(Points[I].X - Radius, Points[I].Y - Radius,
          Points[I].X + Radius, Points[I].Y + Radius)), Other)
      else
      begin
        L := Points[I].X - Radius;
        T := Points[I].Y - Radius;
        DrawRect(TSkRect.MakeLTRB(L, T, L + Paint.StrokeWidth, T + Paint.StrokeWidth), Other);
      end;
    Exit;
  end;
  Other.Style := kSkStroke;
  I := 0;
  while I < Count - 1 do
  begin
    DrawPath(TSkPath.MakeLine(Points[I], Points[I + 1]), Other);
    if Mode = kSkLines then
      Inc(I, 2)
    else
      Inc(I);
  end;
end;

end.
