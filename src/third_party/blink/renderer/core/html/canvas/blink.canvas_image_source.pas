{ blink.canvas_image_source - what can be drawn on a canvas as a picture, whatever it is. After
  core/html/canvas/canvas_image_source.*, modules/canvas/canvas2d/canvas_image_source_util.* and GetSourceImageForCanvas
  of those that are one, of Blink, Chromium 150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version
    copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: videos have no pictures. }
unit blink.canvas_image_source;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, blink.script_wrappable, blink.v8_binding;

type
  TSourceState = (kNormalSource, kUndecodableSource, kIncompleteSource, kInvalidSource);

  TCanvasSource = record
    State: TSourceState;
    { nil if State is not kNormalSource }
    Image: ISkImage;
    { as large as it is drawn if nobody says }
    Width, Height: Single;
    IsOpaque, IsClean: Boolean;
  end;

{ DefaultWidth and DefaultHeight are for those that have no size. False if it threw }
function TakeCanvasSource(C: TCall; Obj: TScriptWrappable; DefaultWidth, DefaultHeight: Single;
  out Source: TCanvasSource): Boolean;

implementation

uses
  blink.atomic_string, blink.canvas_rendering_context_host, blink.dom, blink.embedded_content,
    blink.html_canvas_element,
  blink.html_image_element, blink.image_bitmap, blink.image_resource, blink.offscreen_canvas, blink.page_layout,
  blink.reflection, blink.string_functions, blink.local_frame, blink.qualified_name, url.gurl;

{ Whoever draws from a canvas that has seen pictures of other sites has seen them as well. }
procedure TakeHost(Host: TCanvasHost; const Image: ISkImage; var Source: TCanvasSource);
begin
  Source.Image := Image;
  Source.IsClean := Host.IsOriginClean;
  if Image = nil then
    Source.State := kInvalidSource;
end;

{ For drawImage(), createPattern() and createImageBitmap(): all of them take the same kinds of things. Those that are
  not loaded yet are no error, nothing is drawn then; but a canvas without room and a bitmap that was given away are. }
function TakeCanvasSource(C: TCall; Obj: TScriptWrappable; DefaultWidth, DefaultHeight: Single;
  out Source: TCanvasSource): Boolean;

  function Fail(const Message: UnicodeString): Boolean;
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, Message);
    Result := False;
  end;

var
  Canvas: THTMLCanvasElement;
  Picture: THTMLImageElement;
  Resource: TImageResource;
  Url: UnicodeString;
  Address: TGURL;
begin
  Source := Default(TCanvasSource);
  Source.IsClean := True;
  Result := True;
  if Obj is THTMLCanvasElement then
  begin
    Canvas := THTMLCanvasElement(Obj);
    if (Canvas.Host.Width = 0) or (Canvas.Host.Height = 0) then
      Exit(Fail('The image argument is a canvas element with a width or height of 0.'));
    { The canvas was handed to a worker or to another object with transferControlToOffscreen(), which draws now. }
    if Canvas.Offscreen <> nil then
      Source.Image := Canvas.Picture;
    if (Canvas.Offscreen <> nil) and (Source.Image <> nil) then
      TakeHost(Canvas.Offscreen, Source.Image, Source)
    else
      TakeHost(Canvas.Host, Canvas.Host.Snapshot, Source);
  end
  else if Obj is TOffscreenCanvas then
  begin
    if TOffscreenCanvas(Obj).Host = nil then
      Exit(Fail('The image source is detached'));
    if (TOffscreenCanvas(Obj).Host.Width = 0) or (TOffscreenCanvas(Obj).Host.Height = 0) then
      Exit(Fail('The image argument is an OffscreenCanvas element with a width or height of 0.'));
    TakeHost(TOffscreenCanvas(Obj).Host, TOffscreenCanvas(Obj).Host.Snapshot, Source);
  end
  else if Obj is TImageBitmap then
  begin
    if TImageBitmap(Obj).Image = nil then
      Exit(Fail('The image source is detached'));
    Source.Image := TImageBitmap(Obj).Image;
    Source.IsClean := TImageBitmap(Obj).IsClean;
  end
  else if Obj is THTMLImageElement then
  begin
    Picture := THTMLImageElement(Obj);
    Source.IsClean := Picture.IsClean;
    if not Picture.IsComplete or (Picture.Resource = nil) then
      Source.State := kIncompleteSource
    else if Picture.Resource.IsBroken then
      Source.State := kUndecodableSource
    else
    begin
      { A drawing in SVG may have no size of its own. Then it is drawn as large as it is wanted. }
      if Picture.Resource.Sizing.HasWidth or Picture.Resource.Sizing.HasHeight then
        Source.Image := Picture.Pixels
      else
        Source.Image := PixelsOfResource(Picture.Resource, DefaultWidth, DefaultHeight);
      Picture.GetNaturalSize(Source.Width, Source.Height);
      if Source.Image = nil then
        Source.State := kUndecodableSource;
    end;
  end
  else if (Obj is TSVGElement) and (WindowOf(TSVGElement(Obj)) <> nil) then
  begin
    { image in a drawing }
    Url := StripLeadingAndTrailingHTMLSpaces(HrefOfSVG(TSVGElement(Obj)));
    if Url = '' then
      Source.State := kIncompleteSource
    else
    begin
      Address := CompleteUrl(TSVGElement(Obj).GetDocument, Url);
      Resource := LayoutOfWindow(WindowOf(TSVGElement(Obj))).Engine.Images.Load(Address);
      Source.IsClean := Address.SchemeIs('data') or
        (OriginText(Address) = WindowOf(TSVGElement(Obj)).Origin);
      Source.Image := PixelsOfResource(Resource, DefaultWidth, DefaultHeight);
      if Source.Image = nil then
        Source.State := kUndecodableSource;
    end;
  end
  else
    Source.State := kInvalidSource;
  if Source.State <> kNormalSource then
    Source.Image := nil
  else
  begin
    Source.IsOpaque := Source.Image.Pixmap.IsOpaque;
    { Nobody has said how large it is: one pixel of the picture for one of the canvas. }
    if Source.Width = 0 then
    begin
      Source.Width := Source.Image.Pixmap.Width;
      Source.Height := Source.Image.Pixmap.Height;
    end;
  end;
end;

end.
