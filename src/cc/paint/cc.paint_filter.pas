{ cc.paint_filter - filters that begin with something that was drawn: a list of what to draw, a picture, or a
  shader. After Chromium 150's cc/paint/paint_filter.cc (RecordPaintFilter, ImagePaintFilter, ShaderPaintFilter) and
  Skia's src/effects/imagefilters/SkPictureImageFilter.cpp, SkImageImageFilter.cpp and src/core/SkImageFilterTypes.cpp
  (FilterResult::MakeFromPicture, MakeFromImage). Copyright 2017 The Chromium Authors, 2013-2023 Google Inc.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE and licences/skia.txt.

  What is different here:
  - Only these three are here. All other kinds of filter have no more to say than Skia's own, and those are used. }
unit cc.paint_filter;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  skia.image, skia.image_filter_types, skia.rect, cc.paint_image, cc.paint_op_buffer;

{ nothing of it outside of Bounds }
function MakeRecordFilter(const Rec: IPaintRecord; const Bounds: TSkRect): ISkImageFilter;
{ the part Src of Image, in Dst }
function MakeImageFilter(const Image: ISkImage; Src: TSkRect; const Dst: TSkRect; Quality: TFilterQuality):
  ISkImageFilter;
{ the colour or the shader of Flags, everywhere }
function MakeFlagsFilter(const Flags: TPaintFlags): ISkImageFilter;

implementation

uses
  Math, skia.blend_mode, skia.canvas, skia.color, skia.effect_shaders, skia.image_filters, skia.m44, skia.matrix,
  skia.paint, skia.pixmap, skia.shader;

type
  TSourceFilter = class(TSkImageFilter)
  private
    FBounds: TSkRect;
  protected
    { Bounds within what is asked for, in pixels of the layer. False: nothing }
    function FindBounds(const Context: TSkFilterContext; out Bounds: TSkIRect): Boolean;
  public
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

  TRecordFilter = class(TSourceFilter)
  private
    FRecord: IPaintRecord;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  end;

  TImageFilter = class(TSourceFilter)
  private
    FImage: ISkImage;
    FSrc: TSkRect;
    FSampling: TSkSampling;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  end;

{ TSourceFilter }

function TSourceFilter.FindBounds(const Context: TSkFilterContext; out Bounds: TSkIRect): Boolean;
begin
  Bounds := SkFilterRoundOut(Context.Mapping.RectToLayer(FBounds));
  Result := Bounds.Intersect(Context.Desired);
end;

function TSourceFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := TSkIRect.MakeEmpty;
end;

function TSourceFilter.OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds):
  TSkMaybeBounds;
begin
  Result := TSkMaybeBounds.Of_(SkFilterRoundOut(Mapping.RectToLayer(FBounds)));
end;

{ a canvas for what goes on Surface, with the numbers of the filter }
function MakeCanvas(Surface: TSkFilterSurface; const Layer: TSkM44): TSkCanvas;
var
  Pixels: TSkPixmap;
  M: TSkM44;
  Left, Top: LongInt;
begin
  Pixels := Surface.Pixels(Left, Top);
  Result := TSkCanvas.Create(Pixels);
  M := Layer;
  M.PostTranslate(-Left, -Top);
  Result.SetMatrix(M);
end;

{ --- a list of what to draw --- }

function MakeRecordFilter(const Rec: IPaintRecord; const Bounds: TSkRect): ISkImageFilter;
var
  Made: TRecordFilter;
begin
  if (Rec = nil) or Bounds.IsEmpty then
    Exit(SkMakeEmptyFilter);
  Made := TRecordFilter.Create;
  Made.FRecord := Rec;
  Made.FBounds := Bounds;
  Result := Made;
end;

function TRecordFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Bounds: TSkIRect;
  Surface: TSkFilterSurface;
  Canvas: TSkCanvas;
begin
  if not FindBounds(Context, Bounds) then
    Exit(Default(TSkFilterResult));
  Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryUnknown);
  if Surface <> nil then
  begin
    Canvas := MakeCanvas(Surface, Context.Mapping.ParamToLayer);
    Canvas.ClipRect(FBounds);
    FRecord.Playback(Canvas);
    Canvas.Free;
  end;
  Result := Surface.Snap;
end;

{ --- a picture --- }

function MakeImageFilter(const Image: ISkImage; Src: TSkRect; const Dst: TSkRect; Quality: TFilterQuality):
  ISkImageFilter;
var
  Made: TImageFilter;
  Whole: TSkRect;
  M: TSkMatrix;
  IsLarger: Boolean;
begin
  if (Image = nil) or Src.IsEmpty or Dst.IsEmpty then
    Exit(SkMakeEmptyFilter);
  IsLarger := (Src.Height < Dst.Height) and (Src.Width < Dst.Width);
  Made := TImageFilter.Create;
  Result := Made;
  Made.FImage := Image;
  Made.FBounds := Dst;
  Made.FSampling := SamplingFor(Quality, IsLarger);
  Whole := TSkRect.MakeWH(Image.Pixmap.Width, Image.Pixmap.Height);
  if not Whole.Contains(Src) then
  begin
    if not TSkMatrix.RectToRect(Src, Dst, kSkFillScaleToFit, M) or not Src.Intersect(Whole) then
      Exit(SkMakeEmptyFilter);
    Made.FBounds := M.MapRect(Src);
    if Made.FBounds.IsEmpty then
      Exit(SkMakeEmptyFilter);
  end;
  Made.FSrc := Src;
end;

function TImageFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Subset, Bounds: TSkIRect;
  Part: TSkBitmap;
  Pixels: TSkPixmap;
  Y: LongInt;
  M: TSkMatrix;
  Surface: TSkFilterSurface;
  Canvas: TSkCanvas;
  Paint: TSkPaint;
begin
  Subset := SkFilterRoundOut(FSrc);
  if TSkRect.Make(Subset) = FSrc then
  begin
    Part := FImage.Bitmap;
    Pixels := FImage.Pixmap;
    if (Subset.Width <> Pixels.Width) or (Subset.Height <> Pixels.Height) then
    begin
      Part.Allocate(Subset.Width, Subset.Height);
      for Y := 0 to Subset.Height - 1 do
        Move(Pixels.Addr32(Subset.Left, Subset.Top + Y)^, Part.Pixmap.Addr32(0, Y)^, Subset.Width * 4);
    end;
    TSkMatrix.RectToRect(FSrc, FBounds, kSkFillScaleToFit, M);
    Exit(TSkFilterResult.Make(Part, Subset.Left, Subset.Top).ApplyTransform(Context.Desired,
      TSkMatrix.Concat(Context.Mapping.ParamToLayer.AsM33, M), FSampling));
  end;
  if not FindBounds(Context, Bounds) then
    Exit(Default(TSkFilterResult));
  Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryTransparent);
  if Surface <> nil then
  begin
    Canvas := MakeCanvas(Surface, Context.Mapping.ParamToLayer);
    Paint.AntiAlias := True;
    Canvas.DrawImageRect(FImage, FSrc, FBounds, FSampling, Paint, True);
    Canvas.Free;
  end;
  Result := Surface.Snap;
end;

{ --- a shader --- }

function MakeFlagsFilter(const Flags: TPaintFlags): ISkImageFilter;
var
  Shader: ISkShader;
begin
  if not Flags.HasShader then
    Exit(SkMakeShaderFilter(SkMakeColorShader(Flags.Paint.Color), Flags.Paint.Dither));
  Shader := Flags.Shader.Resolve(TSkMatrix.Identity, Flags.Quality);
  if (Shader <> nil) and (Flags.Paint.Color.A < 1) then
    Shader := SkMakeBlendShader(kSkBlendDstIn, Shader, SkMakeColorShader(TSkColor4f.FromSkColor(
      TSkColor4f.Create(1, 1, 1, Flags.Paint.Color.A).ToSkColor)));
  Result := SkMakeShaderFilter(Shader, Flags.Paint.Dither);
end;

end.
