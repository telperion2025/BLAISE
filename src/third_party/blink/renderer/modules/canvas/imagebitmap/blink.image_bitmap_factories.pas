{ blink.image_bitmap_factories - createImageBitmap. After modules/canvas/imagebitmap/image_bitmap_factories.*,
  core/imagebitmap/image_bitmap.cc and image_bitmap_source.* of Blink, Chromium 150.0.7871.323. Copyright (c) 2013 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: pictures are read at once. Pixels are always multiplied with their alpha, and colours always
  converted. Videos have no pictures. }
unit blink.image_bitmap_factories;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure RegisterBitmapFactories;

implementation

uses
  Math, SysUtils, skia.canvas, skia.image, skia.matrix, skia.paint, skia.pixmap, skia.rect, cc.paint_image, v8.objects,
  v8.promise, blink.blob, blink.canvas_image_source, blink.canvas_rendering_context_host, blink.html_canvas_element,
  blink.html_image_element, blink.idl, blink.image_bitmap, blink.image_data, blink.image_decoder, blink.image_resource,
  blink.offscreen_canvas, blink.script_wrappable, blink.v8_binding;

{ Reads a file with a picture. nil if it is none. }
function PixelsOfBlob(Blob: TBlob): ISkImage;
var
  Data: TBytes;
  Info: TImageInfo;
  Resource: TImageResource;
begin
  Result := nil;
  Data := nil;
  SetLength(Data, Length(Blob.Data));
  if Data <> nil then
    Move(Blob.Data[1], Data[0], Length(Data));
  if not ReadImageInfo(Data, Info) then
    Exit;
  Resource := TImageResource.Create(Data);
  Result := PixelsOfResource(Resource, Info.Width, Info.Height);
end;

{ The part Crop of Image, in the size Width by Height, and maybe upside down. }
function Prepared(const Image: ISkImage; const Crop: TSkIRect; Width, Height: LongInt; Quality: TFilterQuality;
  IsFlipped: Boolean): ISkImage;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Paint: TSkPaint;
  Whole: TSkRect;
begin
  { Nothing to be done: a picture never changes, so it can be shared. }
  if (Crop = Image.Pixmap.Bounds) and (Width = Crop.Width) and (Height = Crop.Height) and not IsFlipped then
    Exit(Image);
  Bitmap.Allocate(Width, Height);
  Canvas := TSkCanvas.Create(Bitmap.Pixmap);
  if IsFlipped then
  begin
    Canvas.Translate(0, Height);
    Canvas.Scale(1, -1);
  end;
  { The picture is drawn as a whole, moved and scaled so that only the part is seen. }
  Canvas.Scale(Width / Crop.Width, Height / Crop.Height);
  Canvas.Translate(-Crop.Left, -Crop.Top);
  Whole := TSkRect.Make(Image.Pixmap.Bounds);
  Canvas.DrawImageRect(Image, Whole, Whole, SamplingFor(Quality, (Width >= Crop.Width) and (Height >= Crop.Height)),
    Paint, False);
  Canvas.Free;
  { Beyond the edge of the picture there is nothing. }
  Bitmap.Pixmap.IsOpaque := Image.Pixmap.IsOpaque and Image.Pixmap.Bounds.Contains(Crop);
  Result := SkMakeImage(Bitmap);
end;

{ createImageBitmap(source, options), or with a rectangle between the two. The bindings make a rejected promise of what
  is thrown here. }
procedure CreateBitmap(C: TCall);

  procedure Fail(const Message: UnicodeString);
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, Message);
  end;

  { Is there anything in it? }
  function HasRoom(Width, Height: Int64): Boolean;
  begin
    Result := (Width <> 0) and (Height <> 0);
    if Width = 0 then
      Fail('The source image width is 0.')
    else if Height = 0 then
      Fail('The source image height is 0.');
  end;

const
  kLargest = 1 shl 28;
  kNoPicture = 'No image can be retrieved from the provided element.';
var
  Obj: TScriptWrappable;
  Options: PIdlValue;
  HasCrop: Boolean;
  Source: TCanvasSource;
  Left, Top, Width, Height, NewWidth, NewHeight: Int64;
  Crop: TSkIRect;
  Quality: TFilterQuality;
  P: TTagged;
begin
  Obj := C.Obj(0);
  HasCrop := C.Overload = 1;
  Crop := TSkIRect.MakeEmpty;
  Options := C.Args[1];
  { The rectangle may be given from any of its corners. }
  if HasCrop then
  begin
    Options := C.Args[5];
    Left := C.Int(1);
    Top := C.Int(2);
    Width := C.Int(3);
    Height := C.Int(4);
    if (Width = 0) or (Height = 0) then
    begin
      if Width = 0 then
        C.ThrowRange('The crop rect width is 0.')
      else
        C.ThrowRange('The crop rect height is 0.');
      Exit;
    end;
    if Width < 0 then
    begin
      Left := Left + Width;
      Width := -Width;
    end;
    if Height < 0 then
    begin
      Top := Top + Height;
      Height := -Height;
    end;
    { as Chromium does it with sums that are too large }
    Left := Max(Low(LongInt), Left);
    Top := Max(Low(LongInt), Top);
    Crop := TSkIRect.MakeLTRB(Left, Top, Min(High(LongInt), Left + Width), Min(High(LongInt), Top + Height));
  end;
  { Then the pixels, depending on what the source is. }
  Source := Default(TCanvasSource);
  Source.IsClean := True;
  if Obj is TBlob then
  begin
    Source.Image := PixelsOfBlob(TBlob(Obj));
    if Source.Image = nil then
    begin
      Fail('The source image could not be decoded.');
      Exit;
    end;
  end
  { Its array may have gone to a worker. }
  else if Obj is TImageData then
  begin
    if TImageData(Obj).IsDetached then
    begin
      Fail('The source data has been detached.');
      Exit;
    end;
    Source.Image := SkMakeImage(TImageData(Obj).Premultiplied);
  end
  else
  begin
    { The rest are elements and other things that can be drawn on a canvas. }
    if (Obj is THTMLCanvasElement) and not HasRoom(THTMLCanvasElement(Obj).Host.Width,
      THTMLCanvasElement(Obj).Host.Height) then
      Exit;
    if (Obj is TOffscreenCanvas) and (TOffscreenCanvas(Obj).Host <> nil) and
      not HasRoom(TOffscreenCanvas(Obj).Host.Width, TOffscreenCanvas(Obj).Host.Height) then
      Exit;
    if not TakeCanvasSource(C, Obj, 300, 150, Source) then
      Exit;
    if Source.Image = nil then
    begin
      Fail(kNoPicture);
      Exit;
    end;
    { A drawing that does not say how large it is can be any size, so somebody has to say it. }
    if (Obj is THTMLImageElement) and not HasCrop and (Options.Field('resizeWidth') = nil) and
      (Options.Field('resizeHeight') = nil) and not (THTMLImageElement(Obj).Resource.Sizing.HasWidth and
      THTMLImageElement(Obj).Resource.Sizing.HasHeight) then
    begin
      Fail('The image element contains an SVG image without intrinsic dimensions, and no resize options or crop ' +
        'region are specified.');
      Exit;
    end;
  end;
  if not HasCrop then
    Crop := Source.Image.Pixmap.Bounds;
  { The size that it is to have. If only one side is given, the other one follows. }
  NewWidth := Crop.Width;
  NewHeight := Crop.Height;
  if Options.Field('resizeWidth') <> nil then
  begin
    NewWidth := Options.FieldInt('resizeWidth');
    if Options.Field('resizeHeight') = nil then
      NewHeight := Ceil(NewWidth * Crop.Height / Crop.Width);
  end;
  if Options.Field('resizeHeight') <> nil then
  begin
    NewHeight := Options.FieldInt('resizeHeight');
    if Options.Field('resizeWidth') = nil then
      NewWidth := Ceil(NewHeight * Crop.Width / Crop.Height);
  end;
  if (NewWidth = 0) or (NewHeight = 0) then
  begin
    Fail('The resize width or height is equal to 0.');
    Exit;
  end;
  { This would need more than a gigabyte. }
  if NewWidth * NewHeight > kLargest then
  begin
    Fail('The ImageBitmap could not be allocated.');
    Exit;
  end;
  { How pixels are mixed when it becomes smaller or larger. }
  Quality := kFilterLow;
  if Options.FieldText('resizeQuality') = 'pixelated' then
    Quality := kFilterNone
  else if Options.FieldText('resizeQuality') = 'medium' then
    Quality := kFilterMedium
  else if Options.FieldText('resizeQuality') = 'high' then
    Quality := kFilterHigh;
  P := NewPromise;
  C.ReturnValue(P);
  FulfillPromise(P, C.Realm.Wrap(TImageBitmap.Create(Prepared(Source.Image, Crop, NewWidth, NewHeight, Quality,
    Options.FieldText('imageOrientation') = 'flipY'), Source.IsClean)));
end;

procedure RegisterBitmapFactories;
begin
  Method(WindowOrWorkerGlobalScope_createImageBitmap, CreateBitmap);
end;

end.
