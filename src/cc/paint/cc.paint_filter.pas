{ cc.paint_filter - filters that begin with something that was drawn: a list of what to draw, a picture, or a
  shader. After Chromium 150's cc/paint/paint_filter.cc (RecordPaintFilter, ImagePaintFilter, ShaderPaintFilter) and
  Skia's src/effects/imagefilters/SkPictureImageFilter.cpp, SkImageImageFilter.cpp and src/core/SkImageFilterTypes.cpp
  (FilterResult::MakeFromPicture, MakeFromImage). Copyright 2017 The Chromium Authors, 2013-2023 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE and licences/skia.txt.

  What is different here:
  - Only these three are here. All other kinds of filter have no more to say than Skia's own, and those are used. }
unit cc.paint_filter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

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
  base.content_hash, Math, skia.blend_mode, skia.canvas, skia.color, skia.effect_shaders, skia.image_filters,
    skia.m44, skia.matrix,
  skia.paint, skia.pixmap, skia.shader;

type
  { what the three have in common: they need nothing of what is on the page, and know how large they are }
  TSourceFilter = class(TSkImageFilter)
  private
    FBounds: TSkRect;
  protected
    { Bounds within what is asked for, in pixels of the layer. False: nothing }
    function FindBounds(const Context: TSkFilterContext; out Bounds: TSkIRect): Boolean;
  public
    procedure AddTo(var Hash: TContentHash); override;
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
    { the part of the image, in its pixels }
    FSrc: TSkRect;
    FSampling: TSkSampling;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  end;

{ TSourceFilter }

function TSourceFilter.FindBounds(const Context: TSkFilterContext; out Bounds: TSkIRect): Boolean;
begin
  { to whole pixels, outwards, so that nothing is lost }
  Bounds := SkFilterRoundOut(Context.Mapping.RectToLayer(FBounds));
  Result := Bounds.Intersect(Context.Desired);
end;

function TSourceFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  { nothing is needed from below: it makes its own pixels }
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
  { a canvas that draws straight into these pixels }
  Result := TSkCanvas.Create(Pixels);
  M := Layer;
  { the surface begins at Left and Top, but its pixels at 0 }
  M.PostTranslate(-Left, -Top);
  Result.SetMatrix(M);
end;

{ --- a list of what to draw --- }

function MakeRecordFilter(const Rec: IPaintRecord; const Bounds: TSkRect): ISkImageFilter;
var
  Made: TRecordFilter;
begin
  { nothing to draw is not an error: a filter that gives nothing }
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
  { nothing of it can be seen, so nothing is drawn }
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
  { only if it grows both ways, for then another way of mixing pixels is better }
  IsLarger := (Src.Height < Dst.Height) and (Src.Width < Dst.Width);
  Made := TImageFilter.Create;
  Result := Made;
  Made.FImage := Image;
  Made.FBounds := Dst;
  Made.FSampling := SamplingFor(Quality, IsLarger);
  Whole := TSkRect.MakeWH(Image.Pixmap.Width, Image.Pixmap.Height);
  { a part of Src is outside of the image: only what is inside is drawn, and Dst is made smaller by as much }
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
  { whole pixels: the image itself can be used, and is moved to its place only when it is drawn }
  if TSkRect.Make(Subset) = FSrc then
  begin
    Part := FImage.Bitmap;
    Pixels := FImage.Pixmap;
    { only a part of it, so that no pixel from beside it is mixed in }
    if (Subset.Width <> Pixels.Width) or (Subset.Height <> Pixels.Height) then
    begin
      Part.Allocate(Subset.Width, Subset.Height);
      for Y := 0 to Subset.Height - 1 do
        Move(Pixels.Addr32(Subset.Left, Subset.Top + Y)^, Part.Pixmap.Addr32(0, Y)^, Subset.Width * 4);
    end;
    { from the image to the place in the filter, and then to the layer }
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
    { with parts of pixels the edges are soft, and so it is drawn here }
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
  { one colour everywhere }
  if not Flags.HasShader then
    Exit(SkMakeShaderFilter(SkMakeColorShader(Flags.Paint.Color), Flags.Paint.Dither));
  Shader := Flags.Shader.Resolve(TSkMatrix.Identity, Flags.Quality);
  { an opacity makes the shader's colours weaker }
  if (Shader <> nil) and (Flags.Paint.Color.A < 1) then
    Shader := SkMakeBlendShader(kSkBlendDstIn, Shader, SkMakeColorShader(TSkColor4f.FromSkColor(
      TSkColor4f.Create(1, 1, 1, Flags.Paint.Color.A).ToSkColor)));
  Result := SkMakeShaderFilter(Shader, Flags.Paint.Dither);
end;

procedure TSourceFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Unknown;
end;

end.
