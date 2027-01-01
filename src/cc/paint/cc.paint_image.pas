{ cc.paint_image - draws pictures as the compositor does when it draws tiles with the
  processor: a picture that comes out at half its size or less is first made smaller by
  halves, and what is left is done by mixing four pixels. After Chromium 150's
  cc/paint/draw_image.cc, paint_op.cc (DrawImageRectOp), paint_flags.cc
  (FilterQualityToSkSamplingOptions), paint_shader.cc (CreateDecodedImage),
  cc/tiles/mipmap_util.cc, software_image_decode_cache.cc, cc/raster/task_graph_work_queue.cc and
  software_image_decode_cache_utils.cc. Copyright 2015-2017 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - each picture keeps the smaller versions it was drawn with, for as long as it lives;
  - in Chromium the versions a tile needs are made before it is drawn, by tasks that all have the
    same priority. They are taken from a heap, so not in the order of the drawing, and one version
    may be made from another that is ready. Here a tile where that matters is drawn once more;
  - pictures of more than 64 megabytes are not cut first;
  - no HDR and no gain maps. }
unit cc.paint_image;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses skia.draw, skia.image, skia.matrix, skia.paint, skia.pixmap, skia.rect, skia.shader;

type
  { how carefully pixels are mixed when the size changes }
  TFilterQuality = (kFilterNone, kFilterLow, kFilterMedium, kFilterHigh);

  { a picture of a page, whose pixels are only made when they are needed }
  TPaintImage = class
  private type
    { one of the smaller versions }
    TScaled = record
      Src: TSkIRect;
      Width, Height: LongInt;
      Image: ISkImage;
    end;
  private
    FUniqueID: QWord;
    FWidth, FHeight: LongInt;
    FImage: ISkImage;
    { all that were made so far; one without Image could not be made }
    FScaled: array of TScaled;
    { throws a version away, or all pixels when Width is 0, so that it is made again }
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
    { lets go of all pixels. They are made again when they are needed }
    procedure ForgetAll;
    { no other picture has this number }
    property UniqueID: QWord read FUniqueID;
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

{ Around the drawing of a tile while others are drawn beside it. Pixels that are there are used, but none are made, as
  this changes the picture, and the order in which it is done counts. False: some were missing, so the tile has to be
  drawn again by the main thread alone. }
procedure BeginSharedTile;
function EndSharedTile: Boolean;
{ it is certain already that the present tile will be drawn again }
function IsTileLost: Boolean; inline;

threadvar
  IsTileShared, WasPictureMissing: Boolean;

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

{ remembers that a version was made, but only while a tile is drawn }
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

procedure BeginSharedTile;
begin
  IsTileShared := True;
  WasPictureMissing := False;
end;

function EndSharedTile: Boolean;
begin
  IsTileShared := False;
  Result := not WasPictureMissing;
  WasPictureMissing := False;
end;

function IsTileLost: Boolean;
begin
  Result := WasPictureMissing;
end;

{ Called before pixels are made: True if they must not be }
function IsRefused: Boolean;
begin
  Result := IsTileShared;
  if Result then
    WasPictureMissing := True;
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
  { numbers stand for the elements, since these are all the same }
  for I := 0 to Count - 1 do
    Heap[I] := I;
  { made a heap }
  for Start := Count div 2 - 1 downto 0 do
  begin
    Top := Heap[Start];
    Hole := Start;
    { with equal ones the C++ library always goes down to the first child, whatever that is }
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
    { the first one is taken out, and the last one goes to the hole that is left at the end of the
      way down }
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
  { the order matters only if the same picture was asked for twice: one could be made from the
    other }
  for I := 1 to High(Requests) do
    for J := 0 to I - 1 do
      if Requests[I].Image = Requests[J].Image then
        Result := False;
  if Result then
    Exit;
  { all that was made for the tile is forgotten, and made once more in the other order }
  for I := 0 to High(Requests) do
    Requests[I].Image.Forget(Requests[I].Src, Requests[I].Width, Requests[I].Height);
  for I in HeapOrder(Length(Requests)) do
    if Requests[I].Width = 0 then
      Requests[I].Image.Image
    else
      Requests[I].Image.Scaled(Requests[I].Src, Requests[I].Width, Requests[I].Height);
end;

var
  LastPictureID: QWord;

constructor TPaintImage.Create(Width, Height: LongInt);
begin
  inherited Create;
  FUniqueID := InterlockedIncrement64(LastPictureID);
  FWidth := Width;
  FHeight := Height;
end;

function TPaintImage.Image: ISkImage;
begin
  if FImage = nil then
  begin
    if IsRefused then
      Exit(nil);
    FImage := Decode(FWidth, FHeight);
  end;
  Result := FImage;
end;

procedure TPaintImage.ForgetAll;
begin
  FImage := nil;
  FScaled := nil;
end;

procedure TPaintImage.Forget(const Src: TSkIRect; Width, Height: LongInt);
var
  I: LongInt;
begin
  if Width = 0 then
    FImage := nil;
  { from the back, as deleting moves what comes after }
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
  { not there in just this size: one will be made }
  if (Best < 0) or (FScaled[Best].Width <> Width) or (FScaled[Best].Height <> Height) then
  begin
    if IsRefused then
      Exit(nil);
    Note(Self, Src, Width, Height);
  end;
  if Best >= 0 then
  begin
    { the same size, or a larger one to make it from }
    From := FScaled[Best].Image;
    if (From = nil) or (FScaled[Best].Width = Width) and (FScaled[Best].Height = Height) then
      Exit(From);
  end
  else
  begin
    { the whole picture, and no pixels yet: a decoder may give a small one at once, which is much
      faster }
    if (Src = TSkIRect.MakeWH(FWidth, FHeight)) and (FImage = nil) then
      S.Image := Decode(Width, Height);
    { or else all pixels are made, and the part is cut out of them }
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
    { each pixel from the four nearest ones }
    SkScalePixels(From, Made.Pixmap, TSkSampling.Make(kSkFilterLinear, kSkMipmapNearest));
    S.Image := SkMakeImage(Made);
  end;
  { kept in any case. One that could not be made will not be tried again }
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
  { pixels that are there can only be given as they are }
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
        { a curve through 16 pixels, which looks better when it grows }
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
{ rounded up, so that no row is lost }
end;

{ how often to halve, for it to be still no smaller than wanted }
function LevelForSize(SrcWidth, SrcHeight, Width, Height: LongInt): LongInt;
begin
  Result := 0;
  { stops at one pixel, which can not be made smaller }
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
  { no Image: nothing is drawn }
  Result := Default(TDecodedImage);
  Result.ScaleX := 1;
  Result.ScaleY := 1;
  if not Src.Intersect(TSkIRect.MakeWH(Image.Width, Image.Height)) then
    Exit;
  { how large a pixel of the picture will be }
  ScaleX := Matrix.ScaleX;
  ScaleY := Matrix.ScaleY;
  IsKnown := True;
  { it is turned or slanted: the matrix has to be taken apart to find that out }
  if Matrix.Kind and kSkAffineMask <> 0 then
    IsKnown := Matrix.DecomposeScale(ScaleX, ScaleY, Rest);
  Width := SkRoundToInt(Abs(Src.Width * ScaleX));
  Height := SkRoundToInt(Abs(Src.Height * ScaleY));
  { smaller than half a pixel cannot be seen }
  if (Width <= 0) or (Height <= 0) then
    Exit;
  Result.Sampling := SamplingFor(kFilterLow, False);
  if Quality = kFilterNone then
    Result.Sampling := SamplingFor(kFilterNone, False);
  Level := LevelForSize(Src.Width, Src.Height, Width, Height);
  { no need for a smaller version, or no way to know which one }
  if (Quality = kFilterNone) or (Level = 0) or not IsKnown then
  begin
    if Image.FImage = nil then
      { the pixels will be made now }
      Note(Image, Src, 0, 0);
    Result.Image := Image.Image;
    Exit;
  end;
  { the last size that is still as large as wanted, or larger }
  Width := HalvedSize(Src.Width, Level);
  Height := HalvedSize(Src.Height, Level);
  Result.Image := Image.Scaled(Src, Width, Height);
  Result.Left := Src.Left;
  Result.Top := Src.Top;
  { as the size was rounded, this counts how much smaller it really is }
  Level := LevelForSize(Src.Width, Src.Height, Width, Height);
  Result.ScaleX := Single(HalvedSize(Src.Width, Level)) / Src.Width;
  Result.ScaleY := Single(HalvedSize(Src.Height, Level)) / Src.Height;
end;

function IsOne(ScaleX, ScaleY: Single): Boolean;
const
  { the smallest step from 1 that a Single has }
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
  { one of the two is empty }
  if not TSkMatrix.RectToRect(Src, Dst, kSkFillScaleToFit, M) then
    Exit;
  Decoded := DecodeForDraw(Image, Src.RoundOut, Quality, TSkMatrix.Concat(Draw.CTM, M));
  if Decoded.Image = nil then
    Exit;
  { the version begins where Src does, and may be smaller: so the part is to be counted again }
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
  { the shader sees a smaller picture, so its matrix has to make that larger again }
  M := Local;
  if not IsOne(Decoded.ScaleX, Decoded.ScaleY) then
    M.PreScale(Single(1) / Decoded.ScaleX, Single(1) / Decoded.ScaleY);
  Result := SkMakeImageShader(Decoded.Image, TileX, TileY, Decoded.Sampling, M);
end;

end.
