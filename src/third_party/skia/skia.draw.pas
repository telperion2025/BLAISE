{ skia.draw - draws shapes on pixels. After src/core/SkDraw.cpp, SkDraw.h, SkDrawProcs.h and
  SkPathUtils.cpp and SkBlitter::Choose of the Skia that is in Chromium 150. Copyright 2006
  The Android Open Source Project; 2011-2025 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.draw;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  skia.rect, skia.matrix, skia.rrect, skia.path, skia.pixmap, skia.blitter, skia.raster_clip,
  skia.scan_hair, skia.stroke, skia.dash, skia.paint, skia.image;

type
  { points on their own, each two joined, or all of them }
  TSkPointMode = (kSkPoints, kSkLines, kSkPolygon);

  { what is drawn on a surface of one byte: colours like anywhere else; how much of each pixel is
    covered; or that, added to what is covered already }
  TSkMaskMode = (kSkNoMask, kSkCoverageMask, kSkGlyphMask);

  TSkDraw = record
  private
    { a path that is in pixels already }
    procedure DrawDevPath(const Raw: TSkPathRaw; const Paint: TSkPaint; DoFill: Boolean);
    { points and lines without width }
    function DrawHairPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt;
      const Paint: TSkPaint): Boolean;
    procedure DrawRectWith(const R: TSkRect; const Paint: TSkPaint; PaintMatrix: PSkMatrix;
      const Shown: TSkRect);
    procedure DrawDashedLine(const A, B: TSkPoint; const Paint: TSkPaint);
  { one drawing step: into what, with which matrix, and with which clip }
  public
    Dst: TSkPixmap;
    CTM: TSkMatrix;
    Clip: PSkRasterClip;
    MaskMode: TSkMaskMode;
    { Dst does not say which colours its numbers stand for }
    HasNoSpace: Boolean;
    class operator Initialize(var D: TSkDraw);
    { to be freed by the caller }
    function CreateBlitter(const Paint: TSkPaint): TSkBlitter;
    procedure DrawPaint(const Paint: TSkPaint);
    procedure DrawRect(const R: TSkRect; const Paint: TSkPaint);
    procedure DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
    procedure DrawPath(const Path: TSkPath; const Paint: TSkPaint);
    procedure DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt; const Paint: TSkPaint);
    { Src, a part of Image, comes to fill R. IsStrict: what is beside that part does not show
      at the edges, even where pixels are mixed. Only alpha of Paint counts }
    procedure DrawImageRect(const Image: ISkImage; const Src, R: TSkRect;
      const Sampling: TSkSampling; const Paint: TSkPaint; IsStrict: Boolean);
    { all of Image; what Shown says is to be as large as it }
    procedure DrawBitmap(const Image: ISkImage; const Matrix: TSkMatrix; const Shown: TSkRect;
      const Sampling: TSkSampling; const Paint: TSkPaint);
    { all of Image, pixel by pixel, whatever CTM is. X and Y are pixels of the device }
    procedure DrawLayer(const Image: ISkImage; X, Y: LongInt; const Paint: TSkPaint);
  end;

{ Src made as large as Dst is }
procedure SkScalePixels(const Src: ISkImage; const Dst: TSkPixmap; const Sampling: TSkSampling);

{ the outline of what Paint draws of Src. False: Dst is to be drawn as a thin line }
function SkFillPathWithPaint(const Src: TSkPath; const Paint: TSkPaint; out Dst: TSkPath;
  Cull: PSkRect; const CTM: TSkMatrix): Boolean;

implementation

uses
  skia.a8_blitter, skia.argb32_blitter, skia.blend_mode, skia.color, skia.color_filter, skia.image_shader,
  skia.pipeline_blitter, skia.shader, skia.sprite_blitter;

type
  { how a rectangle is best drawn }
  TRectKind = (kFillRect, kStrokeRect, kHairRect, kPathRect);

{ other colours need the way with fractions }
function FitsInBytes(const C: TSkColor4f): Boolean;
begin
  Result := (C.R >= 0) and (C.R <= 1) and (C.G >= 0) and (C.G <= 1) and (C.B >= 0) and (C.B <= 1);
end;

{ the fastest blitter that can do what the paint wants }
function ChooseBlitter(const Draw: TSkDraw; const Paint: TSkPaint; const DevBounds: TSkRect): TSkBlitter;
var
  P: TSkPaint;
  IsSolid: Boolean;
  Context: TSkShaderContext;
begin
  { letters and clips are drawn as alpha only }
  if Draw.MaskMode <> kSkNoMask then
    Exit(SkCreateA8Blitter(Draw.Dst, Draw.MaskMode = kSkCoverageMask));
  { a mode that gives the same but is simpler is taken }
  P := Paint;
  IsSolid := (P.Alpha = 255) and (P.Shader = nil) and (P.ColorFilter = nil);
  case P.BlendMode of
    kSkBlendSrc:
      { opaque colours hide all }
      if IsSolid then
        P.BlendMode := kSkBlendSrcOver;
    kSkBlendDst:
      { this one changes nothing }
      Exit(TSkNullBlitter.Create);
    kSkBlendDstIn:
      if IsSolid then
        Exit(TSkNullBlitter.Create);
    kSkBlendClear:
      begin
        { clearing is drawing nothing in place of what is there }
        P.Shader := nil;
        P.ColorFilter := nil;
        P.BlendMode := kSkBlendSrc;
        P.SetColor(0);
      end;
  end;
  { the filter becomes part of the shader or changes the only colour }
  if P.ColorFilter <> nil then
    if P.Shader <> nil then
    begin
      P.Shader := SkMakeFilterShader(P.Shader, P.Color.A, P.ColorFilter);
      P.Color.A := 1;
    end
    else
      P.Color := SkFilterColor(P.Color, P.ColorFilter);
  { a single colour needs no dots to look smooth }
  P.Dither := P.Dither and (P.Shader <> nil) and not P.Shader.IsConstant;
  { the short ways are only for colours over others }
  if not P.Dither and (P.BlendMode = kSkBlendSrcOver) and (Draw.Dst.Format = kSkN32) then
    if P.Shader <> nil then
    begin
      Context := P.Shader.MakeContext(Draw.CTM, P.Alpha);
      if Context <> nil then
        Exit(TSkARGB32ShaderBlitter.Create(Draw.Dst, Context));
    end
    else if FitsInBytes(P.Color) then
      Exit(SkCreateColorBlitter(Draw.Dst, P.Color.ToSkColor));
  { the way that can do everything }
  Result := SkCreatePipelineBlitter(Draw.Dst, P, Draw.CTM, DevBounds, not Draw.HasNoSpace);
  if Result = nil then
    Result := TSkNullBlitter.Create;
end;

{ lines, dashes and widths become an area that can be filled }
function SkFillPathWithPaint(const Src: TSkPath; const Paint: TSkPaint; out Dst: TSkPath;
  Cull: PSkRect; const CTM: TSkMatrix): Boolean;
var
  Rec: TSkStrokeRec;
  Builder: TSkPathBuilder;
begin
  { a point that is no number spoils all of it }
  if not Src.IsFinite then
  begin
    Dst := TSkPath.Empty;
    Exit(False);
  end;
  { how fine curves have to be depends on how large they are shown }
  Rec := Paint.StrokeRec(SkComputeResScaleForStroking(CTM));
  Dst := Src;
  { first dashes, then the outline of the line }
  if not Paint.Dash.IsNone and Paint.Dash.FilterPath(Builder, Src, Rec, Cull) then
    Dst := Builder.Detach;
  Builder.Reset;
  if Rec.ApplyToPath(Dst, Builder) then
    Dst := Builder.Detach;
  if not Dst.IsFinite then
    Dst := TSkPath.Empty;
  { the thinnest lines have no outline }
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

{ the faster ways count in numbers of 16 bits before the point }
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
  { the longer side and half of the shorter one, without a square root }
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
  { only for thin lines, not for what is filled }
  if Paint.Style <> kSkStroke then
    Exit(False);
  { 0 stands for the thinnest line there is }
  if Paint.StrokeWidth = 0 then
    Exit(True);
  if not Paint.AntiAlias or M.HasPerspective then
    Exit(False);
  { how thick it is on the screen, in both directions }
  V[0].SetXY(Paint.StrokeWidth, 0);
  V[1].SetXY(0, Paint.StrokeWidth);
  M.MapVectors(@V[0], @V[0], 2);
  Len0 := FastLength(V[0]);
  Len1 := FastLength(V[1]);
  Result := (Len0 <= 1) and (Len1 <= 1);
  if Result then
    { the paler, the thinner it is }
    Coverage := SkMidpoint(Len0, Len1);
end;

function WithHairline(const Paint: TSkPaint; const M: TSkMatrix): TSkPaint;
var
  Coverage: Single;
begin
  Result := Paint;
  if not TreatAsHairline(Paint, M, Coverage) then
    Exit;
  { one pixel thick, so nothing gets paler }
  if Coverage = 1 then
    Result.StrokeWidth := 0
  { less opaque, where that looks the same }
  else if SkBlendSupportsCoverageAsAlpha(Paint.BlendMode) then
  begin
    { a line thinner than a pixel is one pixel wide }
    Result.StrokeWidth := 0;
    Result.SetAlpha(LongInt(Paint.Alpha) * FloatToInt(Coverage * Single(256)) shr 8);
  end;
end;

{ how wide a line is in pixels, across and down }
function StrokeSize(const Paint: TSkPaint; const M: TSkMatrix): TSkPoint;
begin
  Result := M.MapVector(Paint.StrokeWidth, Paint.StrokeWidth);
  Result.SetXY(Abs(Result.X), Abs(Result.Y));
end;

{ only for matrices that keep it a rectangle }
function RectKindOf(const R: TSkRect; const Paint: TSkPaint; const M: TSkMatrix): TRectKind;
var
  Style: TSkPaintStyle;
begin
  Style := Paint.Style;
  { a line without width around it adds nothing that is seen }
  if (Style = kSkStrokeAndFill) and (Paint.StrokeWidth = 0) then
    Style := kSkFill;
  { what is no longer a rectangle on the screen is drawn as a path }
  if not Paint.Dash.IsNone or not Paint.Blur.IsNone or not M.RectStaysRect or (Style = kSkStrokeAndFill) then
    Result := kPathRect
  else if Style = kSkFill then
    Result := kFillRect
  else if Paint.StrokeWidth = 0 then
    Result := kHairRect
  { with other corners it is not a rectangle with a hole }
  else if not R.IsEmpty and (Paint.StrokeJoin = kSkMiterJoin) and (Paint.StrokeMiter >= kSkSqrt2) then
    Result := kStrokeRect
  else
    Result := kPathRect;
end;

{ without a clip nothing can be drawn }
class operator TSkDraw.Initialize(var D: TSkDraw);
begin
  D.Clip := nil;
  D.MaskMode := kSkNoMask;
  D.HasNoSpace := False;
end;

function TSkDraw.CreateBlitter(const Paint: TSkPaint): TSkBlitter;
begin
  Result := ChooseBlitter(Self, Paint, Default(TSkRect));
end;

{ all that the clip leaves }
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

{ both are the same here }
procedure TSkDraw.DrawRect(const R: TSkRect; const Paint: TSkPaint);
begin
  DrawRectWith(R, Paint, nil, R);
end;

{ With PaintMatrix R is what it takes to Shown, and so is what is to be drawn of the shader }
procedure TSkDraw.DrawRectWith(const R: TSkRect; const Paint: TSkPaint; PaintMatrix: PSkMatrix;
  const Shown: TSkRect);
var
  Draw: TSkDraw;
  Kind: TRectKind;
  Dev, Box: TSkRect;
  Corners: array[0..1] of TSkPoint;
  Size: TSkPoint;
  Blitter: TSkBlitter;
begin
  if Clip^.IsEmpty then
    Exit;
  Draw := Self;
  { the shader is moved, but not the shape }
  if PaintMatrix <> nil then
    Draw.CTM.PreConcat(PaintMatrix^);
  { how the rectangle can be drawn }
  Kind := RectKindOf(R, Paint, CTM);
  if Kind <> kPathRect then
  begin
    { two corners are enough as it stays a rectangle }
    Corners[0].SetXY(Shown.Left, Shown.Top);
    Corners[1].SetXY(Shown.Right, Shown.Bottom);
    CTM.MapPoints(@Corners[0], @Corners[0], 2);
    Dev := TSkRect.MakeLTRB(Corners[0].X, Corners[0].Y, Corners[1].X, Corners[1].Y).MakeSorted;
    Box := Dev;
    { how much is drawn, together with the line around it }
    if Paint.Style <> kSkFill then
      if Paint.StrokeWidth = 0 then
        Box.Outset(1, 1)
      else
      begin
        Size := StrokeSize(Paint, CTM);
        Box.Outset(Size.X * Single(0.5), Size.Y * Single(0.5));
      end;
    { numbers that would go wrong are not drawn at all }
    if TooBigForMath(Box) then
      Exit;
    { too large for fixed numbers, but a path is cut to fit }
    if not FitsInFixed(Box) and (Kind <> kHairRect) then
      Kind := kPathRect;
  end;
  if Kind = kPathRect then
  begin
    Draw.DrawPath(TSkPath.MakeRect(R), Paint);
    Exit;
  end;
  { all of it is outside of the clip }
  if Clip^.QuickReject(Box.RoundOut) then
    Exit;
  Blitter := ChooseBlitter(Draw, Paint, Dev);
  { each kind with smooth edges or without }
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

{ most have no blur and go the way of all paths }
procedure TSkDraw.DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
var
  Coverage: Single;
  Dev: TSkRRect;
  Blitter: TSkBlitter;
  IsDrawn: Boolean;
begin
  if Clip^.IsEmpty then
    Exit;
  { blurred round rectangles have a faster way }
  if not Paint.Blur.IsNone and Paint.Dash.IsNone and (Paint.Style = kSkFill) and
    not TreatAsHairline(Paint, CTM, Coverage) and R.Transform(CTM, Dev) then
  begin
    Blitter := ChooseBlitter(Self, Paint, R.Rect);
    IsDrawn := Paint.Blur.DrawRRect(Dev, CTM, Clip^, Blitter);
    Blitter.Free;
    if IsDrawn then
      Exit;
  end;
  DrawPath(TSkPath.MakeRRect(R), Paint);
end;

procedure TSkDraw.DrawDevPath(const Raw: TSkPathRaw; const Paint: TSkPaint; DoFill: Boolean);
var
  Blitter: TSkBlitter;
begin
  { it can't be on the picture anyway }
  if TooBigForMath(Raw.Bounds) then
    Exit;
  Blitter := ChooseBlitter(Self, Paint, Raw.Bounds);
  { a blur draws the shape itself, if it can }
  if not Paint.Blur.IsNone and Paint.Blur.DrawPath(Raw, CTM, Clip^, Blitter, DoFill) then
    { done }
  else if not DoFill then
    Clip^.HairPath(Raw, Blitter, Paint.StrokeCap, Paint.AntiAlias)
  else if Paint.AntiAlias then
    Clip^.AntiFillPath(Raw, Blitter)
  else
    Clip^.FillPath(Raw, Blitter);
  Blitter.Free;
end;

{ turns the paint's wishes into a path in pixels }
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
  { a very thin line becomes a hairline that is paler }
  Thin := WithHairline(Paint, CTM);
  DoFill := True;
  Shape := Path;
  { only then an outline has to be made }
  if not Thin.Dash.IsNone or (Thin.Style <> kSkFill) then
  begin
    CullPtr := nil;
    { what lies outside of the clip needs no dashes, so the clip is taken back to the path }
    if CTM.Invert(Inverse) then
    begin
      Cull := Inverse.MapRect(TSkRect.Make(Clip^.Bounds.MakeOutset(1, 1)));
      CullPtr := @Cull;
    end;
    DoFill := SkFillPathWithPaint(Path, Thin, Shape, CullPtr, CTM);
  end;
  { the outline is made first, and turned after that }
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
  { these need a real path }
  if not Paint.Dash.IsNone or not Paint.Blur.IsNone then
    Exit;
  { how large each point is, or below 0 if this way will not do }
  Radius := -1;
  if Paint.StrokeWidth = 0 then
    Radius := 0.5
  { squares that stay squares }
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
    { so many at once, since they have to be mapped }
    N := SkMin(Count, kMaxPoints);
    CTM.MapPoints(@Dev[0], Points, N);
    if not SkArePointsFinite(@Dev[0], N) then
      Break;
    { lines that are as thin as possible }
    if (Paint.StrokeWidth = 0) and (Mode <> kSkPoints) then
    begin
      if Mode = kSkPolygon then
        if Paint.AntiAlias then
          Clip^.AntiHairLine(@Dev[0], N, Blitter)
        else
          Clip^.HairLine(@Dev[0], N, Blitter)
      else
        { two points for each line }
        for I := 0 to N div 2 - 1 do
          if Paint.AntiAlias then
            Clip^.AntiHairLine(@Dev[I * 2], 2, Blitter)
          else
            Clip^.HairLine(@Dev[I * 2], 2, Blitter);
    end
    else
      { points as squares }
      for I := 0 to N - 1 do
        { a single pixel }
        if not Paint.AntiAlias and (Radius <= 0.5) then
          Clip^.FillIRect(TSkIRect.MakeXYWH(SkFloorToInt(Dev[I].X), SkFloorToInt(Dev[I].Y), 1, 1), Blitter)
        else
        begin
          { a square around the point }
          R := TSkRect.MakeLTRB(Dev[I].X - Radius, Dev[I].Y - Radius, Dev[I].X + Radius, Dev[I].Y + Radius);
          if not R.Intersect(ClipBounds) then
            Continue;
          if Paint.AntiAlias then
            Clip^.AntiFillRect(R, Blitter)
          else
            Clip^.FillRect(R, Blitter);
        end;
    if N = Count then
      { 32 at a time }
      Break;
    { a line goes on from the last one }
    if Mode = kSkPolygon then
      Dec(N);
    Inc(Points, N);
    Dec(Count, N);
  end;
  Blitter.Free;
end;

{ a straight dashed line, as in borders }
procedure TSkDraw.DrawDashedLine(const A, B: TSkPoint; const Paint: TSkPaint);
var
  Line: TSkPath;
  Dashes: TSkDashPoints;
  Filled: TSkPaint;
  I: LongInt;
begin
  { dashes as rectangles if they are simple, or else as a path }
  Line := TSkPath.MakeLine(A, B);
  Filled := Paint;
  if not Paint.Dash.AsPoints(Dashes, Line, Paint.StrokeRec, CTM, TSkRect.Make(Clip^.Bounds)) then
  begin
    Filled.Style := kSkStroke;
    DrawPath(Line, Filled);
    Exit;
  end;
  { the dashes are done, so what is left is filled }
  Filled.Dash := Default(TSkDash);
  Filled.Style := kSkFill;
  { the first one can be shorter, and so can the last }
  if not Dashes.First.IsEmpty then
    DrawPath(Dashes.First, Filled);
  if not Dashes.Last.IsEmpty then
    DrawPath(Dashes.Last, Filled);
  for I := 0 to High(Dashes.Points) do
    DrawRect(TSkRect.MakeLTRB(Dashes.Points[I].X - Dashes.Size.X, Dashes.Points[I].Y - Dashes.Size.Y,
      Dashes.Points[I].X + Dashes.Size.X, Dashes.Points[I].Y + Dashes.Size.Y), Filled);
end;

{ the general way, for all that DrawHairPoints does not do }
procedure TSkDraw.DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt; const Paint: TSkPaint);
var
  Other: TSkPaint;
  Radius, L, T: Single;
  I: LongInt;
begin
  if Mode = kSkLines then
    { lines need two points each }
    Count := Count and not 1;
  if (Count = 0) or Clip^.IsEmpty then
    Exit;
  { thin ones and squares are done here }
  if DrawHairPoints(Mode, Points, Count, Paint) then
    Exit;
  if not SkArePointsFinite(Points, Count) then
    Exit;
  { one line with dashes is common, for borders and underlines }
  if (Mode = kSkLines) and (Count = 2) and not Paint.Dash.IsNone then
  begin
    DrawDashedLine(Points[0], Points[1], Paint);
    Exit;
  end;
  Other := Paint;
  { each point is a circle or a square of its own }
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
  { lines, joined or not, each as a path of its own }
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

{ ---- pictures ---------------------------------------------------------------------- }

{ the pixels are neither scaled nor turned, nor mixed, but only put down }
function IsSprite(const M: TSkMatrix; Width, Height: LongInt; const Sampling: TSkSampling;
  AntiAlias: Boolean): Boolean;
var
  Sixteenths, Moved: TSkIRect;
  R: TSkRect;
begin
  { some filters mix even where nothing moves }
  if (Sampling.IsCubic and (Sampling.B <> 0)) or not M.IsScaleTranslate then
    Exit(False);
  { half a pixel to the side needs mixing }
  if (Sampling.Filter = kSkFilterLinear) and ((Frac(M.TransX) <> 0) or (Frac(M.TransY) <> 0)) then
    Exit(False);
  if not AntiAlias and M.IsTranslate then
    Exit(True);
  { mirrored }
  if (M.ScaleX < 0) or (M.ScaleY < 0) then
    Exit(False);
  { where it would be, and where whole pixels would put it }
  R := M.MapRect(TSkRect.MakeWH(Width, Height));
  Moved := TSkIRect.MakeXYWH(SkRoundToInt(M.TransX), SkRoundToInt(M.TransY), Width, Height);
  { smooth edges show a sixteenth of a pixel }
  if AntiAlias then
  begin
    R := TSkRect.MakeLTRB(R.Left * 16, R.Top * 16, R.Right * 16, R.Bottom * 16);
    Moved := TSkIRect.MakeLTRB(Moved.Left * 16, Moved.Top * 16, Moved.Right * 16, Moved.Bottom * 16);
  end;
  Sixteenths := R.Round;
  Result := Moved = Sixteenths;
end;

{ Matrix takes the picture to Shown }
procedure TSkDraw.DrawBitmap(const Image: ISkImage; const Matrix: TSkMatrix; const Shown: TSkRect;
  const Sampling: TSkSampling; const Paint: TSkPaint);
var
  M: TSkMatrix;
  P: TSkPixmap;
  WithShader: TSkPaint;
  Place: TSkIRect;
  Blitter: TSkBlitter;
begin
  { nothing to draw or nowhere to draw it }
  P := Image.Pixmap;
  if Clip^.IsEmpty or (P.Width = 0) or (P.Height = 0) then
    Exit;
  M := TSkMatrix.Concat(CTM, Matrix);
  if Clip^.QuickReject(M.MapRect(TSkRect.MakeWH(P.Width, P.Height)).RoundOut) then
    Exit;
  { pixels that are only put down are much faster }
  if (Paint.ColorFilter = nil) and IsSprite(M, P.Width, P.Height, Sampling, Paint.AntiAlias) then
  begin
    Place := TSkIRect.MakeXYWH(SkRoundToInt(M.TransX), SkRoundToInt(M.TransY), P.Width, P.Height);
    { this way only if the clip cuts nothing off }
    if Clip^.IsWhole or Clip^.QuickContains(Place) then
    begin
      Blitter := SkCreateSpriteBlitter(Dst, Paint, P, Place.Left, Place.Top);
      Clip^.FillIRect(Place, Blitter);
      Blitter.Free;
      Exit;
    end;
  end;
  { or else a rectangle that is filled with the picture }
  WithShader := Paint;
  WithShader.Shader := SkMakeImageShader(Image, kSkTileClamp, kSkTileClamp, Sampling, TSkMatrix.Identity);
  DrawRectWith(TSkRect.MakeWH(P.Width, P.Height), WithShader, @Matrix, Shown);
end;

procedure TSkDraw.DrawLayer(const Image: ISkImage; X, Y: LongInt; const Paint: TSkPaint);
var
  Draw: TSkDraw;
  Layer: TSkPaint;
begin
  Draw := Self;
  { only its place counts, whatever the matrix is }
  Draw.CTM := TSkMatrix.Translate(X, Y);
  { a layer has no style of its own }
  Layer := Paint;
  Layer.Style := kSkFill;
  Layer.Dash := Default(TSkDash);
  Layer.Blur.Sigma := 0;
  Layer.AntiAlias := True;
  Draw.DrawBitmap(Image, TSkMatrix.Identity, TSkRect.Make(Image.Pixmap.Bounds), Default(TSkSampling), Layer);
end;

{ where the matrix can't be made nothing is moved }
function RectToRectOrIdentity(const Src, Dst: TSkRect): TSkMatrix;
begin
  if not TSkMatrix.RectToRect(Src, Dst, kSkFillScaleToFit, Result) then
    Result := TSkMatrix.Identity;
end;

{ the part of the picture becomes a shader for a rectangle }
procedure TSkDraw.DrawImageRect(const Image: ISkImage; const Src, R: TSkRect;
  const Sampling: TSkSampling; const Paint: TSkPaint; IsStrict: Boolean);
var
  Bounds, Part, Shown: TSkRect;
  M: TSkMatrix;
  Plain: TSkPaint;
  How: TSkSampling;
  Pixels: TSkIRect;
  Bitmap: TSkBitmap;
begin
  { lines and dashes mean nothing for a picture }
  Plain := Paint;
  Plain.Style := kSkFill;
  Plain.Dash := Default(TSkDash);
  How := Sampling;
  { in smaller versions the edges are mixed already }
  if IsStrict and (How.Mipmap <> kSkMipmapNone) then
    How := TSkSampling.Make(How.Filter);
  Bounds := TSkRect.Make(Image.Pixmap.Bounds);
  M := RectToRectOrIdentity(Src, R);
  Part := Src;
  Shown := R;
  { a part beyond the picture is not drawn, and the place gets smaller with it }
  if not Bounds.Contains(Src) then
  begin
    if not Part.Intersect(Bounds) then
      Exit;
    Shown := M.MapRect(Part);
    if not Shown.IsFinite then
      Exit;
  end;
  { all of the picture is wanted }
  if Part.Contains(Bounds) then
  begin
    DrawBitmap(Image, M, Shown, How, Plain);
    Exit;
  end;
  { a smaller picture has no pixels beside it that could show }
  if IsStrict or How.IsNearest then
  begin
    Pixels := Part.RoundOut;
    Bitmap := Image.Bitmap;
    Bitmap.Pixmap := Bitmap.Pixmap.Subset(Pixels);
    { the smaller picture starts somewhere else }
    M.PreTranslate(Pixels.Left, Pixels.Top);
    { Whole pixels that only move are put down as they are, wherever the part begins. Skia does so only from the corner,
      but the pixels are the same, and tiles are drawn ten times as fast. }
    if (Part = TSkRect.Make(Pixels)) and ((Pixels.Left = 0) and (Pixels.Top = 0) or (Plain.ColorFilter = nil) and
      IsSprite(TSkMatrix.Concat(CTM, M), Bitmap.Pixmap.Width, Bitmap.Pixmap.Height, How, Plain.AntiAlias)) then
      DrawBitmap(SkMakeImage(Bitmap), M, Shown, How, Plain)
    else
    begin
      Plain.Shader := SkMakeImageShader(SkMakeImage(Bitmap), kSkTileClamp, kSkTileClamp, How, M);
      DrawRect(Shown, Plain);
    end;
    Exit;
  end;
  { pixels beside the part may be mixed in }
  Plain.Shader := SkMakeImageShader(Image, kSkTileClamp, kSkTileClamp, How, M);
  DrawRect(Shown, Plain);
end;

{ makes a picture of another size }
procedure SkScalePixels(const Src: ISkImage; const Dst: TSkPixmap; const Sampling: TSkSampling);
var
  P: TSkPixmap;
  Draw: TSkDraw;
  Clip: TSkRasterClip;
  Paint: TSkPaint;
  Row: LongInt;
begin
  P := Src.Pixmap;
  { the same size is a copy, row by row }
  if (P.Width = Dst.Width) and (P.Height = Dst.Height) then
  begin
    for Row := 0 to P.Height - 1 do
      Move(P.Addr32(0, Row)^, Dst.Addr32(0, Row)^, P.Width * 4);
    Exit;
  end;
  { or else all of Dst is filled with the picture }
  Draw.Dst := Dst;
  Draw.CTM := TSkMatrix.Identity;
  Clip := TSkRasterClip.Make(Dst.Bounds);
  Draw.Clip := @Clip;
  Paint.BlendMode := kSkBlendSrc;
  Paint.Shader := SkMakeImageShader(Src, kSkTileClamp, kSkTileClamp, Sampling,
    RectToRectOrIdentity(TSkRect.Make(P.Bounds), TSkRect.Make(Dst.Bounds)));
  Draw.DrawPaint(Paint);
end;

end.
