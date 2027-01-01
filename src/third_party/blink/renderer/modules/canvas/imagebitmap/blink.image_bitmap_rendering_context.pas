{ blink.image_bitmap_rendering_context - getContext('bitmaprenderer'): a canvas that shows a picture as it is. After
  modules/canvas/imagebitmap/image_bitmap_rendering_context.* of Blink, Chromium 150.0.7871.323. Copyright 2016 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: nothing that matters. }
unit blink.image_bitmap_rendering_context;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.canvas_rendering_context_host, blink.heap, blink.script_wrappable;

type
  TBitmapRenderer = class(TScriptWrappable)
  public
    Host: TCanvasHost;
    constructor Create(AHost: TCanvasHost);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

procedure RegisterBitmapRenderer;

implementation

uses
  blink.canvas_rendering_context, blink.idl, blink.image_bitmap, blink.v8_binding;

{ getContext("bitmaprenderer"): a canvas that can only do one thing, namely show a picture that has been made elsewhere,
  often in a worker. }
constructor TBitmapRenderer.Create(AHost: TCanvasHost);
begin
  inherited Create;
  Host := AHost;
end;

procedure TBitmapRenderer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Host);
end;

function TBitmapRenderer.IdlInterface: LongInt;
begin
  Result := iImageBitmapRenderingContext;
end;

procedure GetCanvas(C: TCall); begin C.Return(TBitmapRenderer(C.This).Host.Owner); end;

{ transferFromImageBitmap(): the canvas takes over the pixels without a copy, and the bitmap is empty afterwards. With
  null the canvas is cleared. }
procedure Transfer(C: TCall);
var
  Host: TCanvasHost;
  Bitmap: TImageBitmap;
begin
  Host := TBitmapRenderer(C.This).Host;
  Bitmap := TImageBitmap(C.Obj(0));
  if Bitmap = nil then
    Host.Erase
  else if Bitmap.Image = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The input ImageBitmap has been detached')
  else
  begin
    if not Bitmap.IsClean then
      Host.IsOriginClean := False;
    Host.Show(Bitmap.Image);
    Bitmap.Image := nil;
  end;
end;

{ The settings ("alpha") are not looked at. }
function NewRenderer(Host: TCanvasHost; Settings: PIdlValue): TScriptWrappable;
begin
  Result := TBitmapRenderer.Create(Host);
end;

procedure RegisterBitmapRenderer;
begin
  RegisterContextKind('bitmaprenderer', NewRenderer);
  Getter(ImageBitmapRenderingContext_canvas, GetCanvas);
  Method(ImageBitmapRenderingContext_transferFromImageBitmap, Transfer);
end;

end.
