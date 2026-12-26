{ cc.paint_image - draws pictures as the compositor does when it draws tiles with the
  processor: a picture that comes out at half its size or less is first made smaller by
  halves, and what is left is done by mixing four pixels. After Chromium 150's
  cc/paint/draw_image.cc, paint_op.cc (DrawImageRectOp), paint_flags.cc
  (FilterQualityToSkSamplingOptions), paint_shader.cc (CreateDecodedImage),
  cc/tiles/mipmap_util.cc, software_image_decode_cache.cc, cc/raster/task_graph_work_queue.cc and
  software_image_decode_cache_utils.cc. Copyright 2015-2017 The Chromium Authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - each picture keeps the smaller versions it was drawn with, for as long as it lives;
  - in Chromium the versions a tile needs are made before it is drawn, by tasks that all have the
    same priority. They are taken from a heap, so not in the order of the drawing, and one version
    may be made from another that is ready. Here a tile where that matters is drawn once more;
  - pictures of more than 64 megabytes are not cut first;
  - no HDR and no gain maps. }
unit cc.paint_image;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses skia.draw, skia.image, skia.matrix, skia.paint, skia.pixmap, skia.rect, skia.shader;

type
  TFilterQuality = (kFilterNone, kFilterLow, kFilterMedium, kFilterHigh);

  TPaintImage = class
  private type
    TScaled = record
      Src: TSkIRect;
      Width, Height: LongInt;
      Image: ISkImage;
    end;
  private
    FWidth, FHeight: LongInt;
    FImage: ISkImage;
    FScaled: array of TScaled;
    procedure Forget(const Src: TSkIRect; Width, Height: LongInt);
  protected
    { one of the size Width by Height, or nil where it cannot be made so at once. What is made
      here is asked for once }
    function Decode(Width, Height: LongInt): ISkImage; virtual; abstract;
  public
    constructor Create(Width, Height: LongInt);
    { all its pixels; nil if there are none }
    function Image: ISkImage;
    { Src, a part of it, made smaller }
    function Scaled(const Src: TSkIRect; Width, Height: LongInt): ISkImage;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
  end;

  { pixels that are there already }
  TPixelPaintImage = class(TPaintImage)
  private
    FPixels: ISkImage;
  protected
    function Decode(Width, Height: LongInt): ISkImage; override;
  public
    constructor Create(const Pixels: ISkImage);
  end;

{ draws Src, a part of Image, so that it fills Dst }
procedure DrawPaintImageRect(var Draw: TSkDraw; Image: TPaintImage; const Src, Dst: TSkRect;
  Quality: TFilterQuality; const Paint: TSkPaint; IsStrict: Boolean);
{ colours from Image. CTM is the matrix it will be drawn with. nil if nothing is to be drawn }
function CreatePaintImageShader(Image: TPaintImage; TileX, TileY: TSkTileMode;
  const Local, CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
{ IsUpscale: it will be larger in both directions; else that is not known }
function SamplingFor(Quality: TFilterQuality; IsUpscale: Boolean): TSkSampling;

{ around the drawing of a tile. False: it has to be drawn again, as versions of pictures that were
  made for it have now been made in the order of Chromium's tasks }
procedure BeginTileImages;
function EndTileImages: Boolean;

implementation

uses skia.image_shader;

type
  { a version of a picture that was made for the tile. One as large as the picture has no Width }
  TRequest = record
    Image: TPaintImage;
    Src: TSkIRect;
    Width, Height: LongInt;
  end;

var
  IsInTile: Boolean = False;
  Requests: array of TRequest;

procedure Note(Image: TPaintImage; const Src: TSkIRect; Width, Height: LongInt);
var
  R: TRequest;
begin
  if not IsInTile then
    Exit;
  R.Image := Image;
  R.Src := Src;
  R.Width := Width;
  R.Height := Height;
  Insert(R, Requests, Length(Requests));
end;

procedure BeginTileImages;
begin
  Requests := nil;
  IsInTile := True;
end;

{ the order in which the heap of the C++ library gives back Count elements that are all equal }
function HeapOrder(Count: LongInt): TArray<LongInt>;
var
  Heap: TArray<LongInt>;
  I, Start, Hole, Top: LongInt;
begin
  SetLength(Heap, Count);
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
    Heap[I] := I;
  { made a heap }
  for Start := Count div 2 - 1 downto 0 do
  begin
    Top := Heap[Start];
    Hole := Start;
    while 2 * Hole + 1 < Count do
    begin
      Heap[Hole] := Heap[2 * Hole + 1];
      Hole := 2 * Hole + 1;
    end;
    Heap[Hole] := Top;
  end;
  { and emptied }
  for I := 0 to Count - 1 do
  begin
    Result[I] := Heap[0];
    Hole := 0;
    while 2 * Hole + 1 < Count - I do
    begin
      Heap[Hole] := Heap[2 * Hole + 1];
      Hole := 2 * Hole + 1;
    end;
    Heap[Hole] := Heap[Count - I - 1];
  end;
end;

function EndTileImages: Boolean;
var
  I, J: LongInt;
begin
  IsInTile := False;
  Result := True;
  for I := 1 to High(Requests) do
    for J := 0 to I - 1 do
      if Requests[I].Image = Requests[J].Image then
        Result := False;
  if Result then
    Exit;
  for I := 0 to High(Requests) do
    Requests[I].Image.Forget(Requests[I].Src, Requests[I].Width, Requests[I].Height);
  for I in HeapOrder(Length(Requests)) do
    if Requests[I].Width = 0 then
      Requests[I].Image.Image
    else
      Requests[I].Image.Scaled(Requests[I].Src, Requests[I].Width, Requests[I].Height);
end;

constructor TPaintImage.Create(Width, Height: LongInt);
begin
  inherited Create;
  FWidth := Width;
  FHeight := Height;
end;

function TPaintImage.Image: ISkImage;
begin
  if FImage = nil then
    FImage := Decode(FWidth, FHeight);
  Result := FImage;
end;

procedure TPaintImage.Forget(const Src: TSkIRect; Width, Height: LongInt);
var
  I: LongInt;
begin
  if Width = 0 then
    FImage := nil;
  for I := High(FScaled) downto 0 do
    if (FScaled[I].Src = Src) and (FScaled[I].Width = Width) and (FScaled[I].Height = Height) then
      Delete(FScaled, I, 1);
end;

function TPaintImage.Scaled(const Src: TSkIRect; Width, Height: LongInt): ISkImage;
var
  I, Best: LongInt;
  S: TScaled;
  From: ISkImage;
  Part, Made: TSkBitmap;
begin
  { the smallest one there is that is not too small }
  Best := -1;
  for I := 0 to High(FScaled) do
    if (FScaled[I].Src = Src) and (FScaled[I].Width >= Width) and (FScaled[I].Height >= Height) and
      ((Best < 0) or (FScaled[I].Width < FScaled[Best].Width) and
      (FScaled[I].Height < FScaled[Best].Height)) then
      Best := I;
  S.Src := Src;
  S.Width := Width;
  S.Height := Height;
  S.Image := nil;
  if (Best < 0) or (FScaled[Best].Width <> Width) or (FScaled[Best].Height <> Height) then
    Note(Self, Src, Width, Height);
  if Best >= 0 then
  begin
    From := FScaled[Best].Image;
    if (From = nil) or (FScaled[Best].Width = Width) and (FScaled[Best].Height = Height) then
      Exit(From);
  end
  else
  begin
    if (Src = TSkIRect.MakeWH(FWidth, FHeight)) and (FImage = nil) then
      S.Image := Decode(Width, Height);
    if (S.Image = nil) and (Image <> nil) then
    begin
      Part := Image.Bitmap;
      Part.Pixmap := Part.Pixmap.Subset(Src);
      From := SkMakeImage(Part);
    end;
  end;
  if (S.Image = nil) and (From <> nil) then
  begin
    Made.Allocate(Width, Height);
    SkScalePixels(From, Made.Pixmap, TSkSampling.Make(kSkFilterLinear, kSkMipmapNearest));
    S.Image := SkMakeImage(Made);
  end;
  Insert(S, FScaled, Length(FScaled));
  Result := S.Image;
end;

constructor TPixelPaintImage.Create(const Pixels: ISkImage);
begin
  inherited Create(Pixels.Pixmap.Width, Pixels.Pixmap.Height);
  FPixels := Pixels;
end;

function TPixelPaintImage.Decode(Width, Height: LongInt): ISkImage;
begin
  Result := nil;
  if (Width = Self.Width) and (Height = Self.Height) then
    Result := FPixels;
end;

function SamplingFor(Quality: TFilterQuality; IsUpscale: Boolean): TSkSampling;
const
  kThird: Single = 1 / 3;
begin
  case Quality of
    kFilterHigh:
      if IsUpscale then
        Result := TSkSampling.MakeCubic(kThird, kThird)
      else
        Result := TSkSampling.Make(kSkFilterLinear, kSkMipmapLinear);
    kFilterMedium: Result := TSkSampling.Make(kSkFilterLinear, kSkMipmapLinear);
    kFilterLow: Result := TSkSampling.Make(kSkFilterLinear);
  else
    Result := TSkSampling.Make(kSkFilterNearest);
  end;
end;

{ ---- smaller versions -------------------------------------------------------------- }

function HalvedSize(Size, Level: LongInt): LongInt;
begin
  if Level = 0 then
    Exit(Size);
  Result := SkMax(1, (Size + (1 shl Level - 1)) shr Level);
end;

{ how often to halve, for it to be still no smaller than wanted }
function LevelForSize(SrcWidth, SrcHeight, Width, Height: LongInt): LongInt;
begin
  Result := 0;
  while (HalvedSize(SrcHeight, Result + 1) >= Height) and (HalvedSize(SrcWidth, Result + 1) >= Width)
    and not ((HalvedSize(SrcHeight, Result) = 1) and (HalvedSize(SrcWidth, Result) = 1)) do
    Inc(Result);
end;

type
  TDecodedImage = record
    Image: ISkImage;
    { what was cut off before it, and how much smaller it is }
    Left, Top: LongInt;
    ScaleX, ScaleY: Single;
    Sampling: TSkSampling;
  end;

{ Matrix takes the picture to what is drawn on }
function DecodeForDraw(Image: TPaintImage; Src: TSkIRect; Quality: TFilterQuality;
  const Matrix: TSkMatrix): TDecodedImage;
var
  ScaleX, ScaleY: Single;
  Rest: TSkMatrix;
  IsKnown: Boolean;
  Width, Height, Level: LongInt;
begin
  Result := Default(TDecodedImage);
  Result.ScaleX := 1;
  Result.ScaleY := 1;
  if not Src.Intersect(TSkIRect.MakeWH(Image.Width, Image.Height)) then
    Exit;
  ScaleX := Matrix.ScaleX;
  ScaleY := Matrix.ScaleY;
  IsKnown := True;
  if Matrix.Kind and kSkAffineMask <> 0 then
    IsKnown := Matrix.DecomposeScale(ScaleX, ScaleY, Rest);
  Width := SkRoundToInt(Abs(Src.Width * ScaleX));
  Height := SkRoundToInt(Abs(Src.Height * ScaleY));
  if (Width <= 0) or (Height <= 0) then
    Exit;
  Result.Sampling := SamplingFor(kFilterLow, False);
  if Quality = kFilterNone then
    Result.Sampling := SamplingFor(kFilterNone, False);
  Level := LevelForSize(Src.Width, Src.Height, Width, Height);
  if (Quality = kFilterNone) or (Level = 0) or not IsKnown then
  begin
    if Image.FImage = nil then
      Note(Image, Src, 0, 0);
    Result.Image := Image.Image;
    Exit;
  end;
  Width := HalvedSize(Src.Width, Level);
  Height := HalvedSize(Src.Height, Level);
  Result.Image := Image.Scaled(Src, Width, Height);
  Result.Left := Src.Left;
  Result.Top := Src.Top;
  Level := LevelForSize(Src.Width, Src.Height, Width, Height);
  Result.ScaleX := Single(HalvedSize(Src.Width, Level)) / Src.Width;
  Result.ScaleY := Single(HalvedSize(Src.Height, Level)) / Src.Height;
end;

function IsOne(ScaleX, ScaleY: Single): Boolean;
const
  kEpsilon: Single = 1.1920928955078125e-7;
begin
  Result := (Abs(ScaleX - 1) < kEpsilon) and (Abs(ScaleY - 1) < kEpsilon);
end;

procedure DrawPaintImageRect(var Draw: TSkDraw; Image: TPaintImage; const Src, Dst: TSkRect;
  Quality: TFilterQuality; const Paint: TSkPaint; IsStrict: Boolean);
var
  M: TSkMatrix;
  Decoded: TDecodedImage;
  Part: TSkRect;
begin
  if not TSkMatrix.RectToRect(Src, Dst, kSkFillScaleToFit, M) then
    Exit;
  Decoded := DecodeForDraw(Image, Src.RoundOut, Quality, TSkMatrix.Concat(Draw.CTM, M));
  if Decoded.Image = nil then
    Exit;
  Part := Src.MakeOffset(-Decoded.Left, -Decoded.Top);
  if not IsOne(Decoded.ScaleX, Decoded.ScaleY) then
    Part := TSkRect.MakeXYWH(Part.Left * Decoded.ScaleX, Part.Top * Decoded.ScaleY,
      Part.Width * Decoded.ScaleX, Part.Height * Decoded.ScaleY);
  Draw.DrawImageRect(Decoded.Image, Part, Dst, Decoded.Sampling, Paint, IsStrict);
end;

function CreatePaintImageShader(Image: TPaintImage; TileX, TileY: TSkTileMode;
  const Local, CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
var
  Decoded: TDecodedImage;
  M: TSkMatrix;
begin
  Decoded := DecodeForDraw(Image, TSkIRect.MakeWH(Image.Width, Image.Height), Quality,
    TSkMatrix.Concat(Local, CTM));
  if Decoded.Image = nil then
    Exit(nil);
  M := Local;
  if not IsOne(Decoded.ScaleX, Decoded.ScaleY) then
    M.PreScale(Single(1) / Decoded.ScaleX, Single(1) / Decoded.ScaleY);
  Result := SkMakeImageShader(Decoded.Image, TileX, TileY, Decoded.Sampling, M);
end;

end.
