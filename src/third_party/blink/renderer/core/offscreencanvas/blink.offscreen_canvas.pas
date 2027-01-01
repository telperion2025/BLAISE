{ blink.offscreen_canvas - a canvas that is in no page. After core/offscreencanvas/offscreen_canvas.*,
  modules/canvas/offscreencanvas/offscreen_canvas_module.* and their .idl files of Blink, Chromium 150.0.7871.323.
  Copyright 2016 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: the canvas in the page that it draws for looks at it when it is needed. }
unit blink.offscreen_canvas;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, blink.canvas_rendering_context_host, blink.event, blink.heap, blink.script_wrappable;

type
  TOffscreenCanvas = class(TEventTarget)
  public
    { nil once it is given away }
    Host: TCanvasHost;
    constructor Create(Width, Height: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

{ toBlob and convertToBlob: the name of what is made for Wanted }
function EncodingOf(const Wanted: UnicodeString): UnicodeString;
{ Quality less than 0: none was given }
function EncodeCanvas(const Image: ISkImage; const MimeType: UnicodeString; Quality: Double): RawByteString;

procedure RegisterOffscreenCanvases;

implementation

uses
  SysUtils, v8.objects, v8.promise, blink.blob, blink.canvas_rendering_context, blink.idl, blink.image_bitmap,
  blink.image_encoder, blink.string_functions, blink.v8_binding;

{ All that a canvas can do is in its host, which the element canvas has as well. This object only makes it known to
  scripts, in pages as well as in workers. }
constructor TOffscreenCanvas.Create(Width, Height: LongInt);
begin
  inherited Create;
  Host := TCanvasHost.Create(Self, Width, Height);
end;

procedure TOffscreenCanvas.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Host);
end;

function TOffscreenCanvas.IdlInterface: LongInt;
begin
  Result := iOffscreenCanvas;
end;

{ A canvas can be saved as PNG or JPEG. For every other wish the HTML standard asks for PNG, and the script can see from
  the type of the Blob what it has got. }
function EncodingOf(const Wanted: UnicodeString): UnicodeString;
begin
  Result := ToAsciiLowerString(Wanted);
  if Result <> 'image/jpeg' then
    Result := 'image/png';
end;

{ The bytes of a file with this picture. Quality only counts for JPEG; values that make no sense are treated as if there
  were none, and 0.92 is what Chromium takes then. }
function EncodeCanvas(const Image: ISkImage; const MimeType: UnicodeString; Quality: Double): RawByteString;
const
  kUsual = 0.92;
var
  Encoding: TImageEncoding;
begin
  if Image = nil then
    Exit('');
  Encoding := kPngEncoding;
  if MimeType = 'image/jpeg' then
    Encoding := kJpegEncoding;
  if not ((Quality >= 0) and (Quality <= 1)) then
    Quality := kUsual;
  Result := EncodeImage(Image.Pixmap, Encoding, Quality);
end;

{ --- for scripts --- }

function This(C: TCall): TOffscreenCanvas; inline;
begin
  Result := TOffscreenCanvas(C.This);
end;

{ Width and height are "unsigned long long" in IDL, but nothing can be drawn that large. Whatever does not fit becomes
  the largest number there is; such a canvas has no valid size and stays empty. }
function Side(Value: Int64): LongInt;
begin
  Result := MaxInt;
  if Value < MaxInt then
    Result := Value;
end;

procedure NewOffscreenCanvas(C: TCall);
begin
  C.Return(TOffscreenCanvas.Create(Side(C.Int(0)), Side(C.Int(1))));
end;

{ Once the canvas has been sent to a worker, only an empty shell is left here, and its size is 0. }
procedure GetWidth(C: TCall);
begin
  C.ReturnInt(0);
  if This(C).Host <> nil then
    C.ReturnInt(This(C).Host.Width);
end;

procedure GetHeight(C: TCall);
begin
  C.ReturnInt(0);
  if This(C).Host <> nil then
    C.ReturnInt(This(C).Host.Height);
end;

{ To set a size, even the same one, erases the canvas: SetSize takes care of that. }
procedure SetWidth(C: TCall);
begin
  if This(C).Host <> nil then
    This(C).Host.SetSize(Side(C.Int(0)), This(C).Host.Height);
end;

procedure SetHeight(C: TCall);
begin
  if This(C).Host <> nil then
    This(C).Host.SetSize(This(C).Host.Width, Side(C.Int(0)));
end;

procedure GetContext(C: TCall);
begin
  if This(C).Host = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'OffscreenCanvas object is detached')
  else
    GetContextOf(C, This(C).Host);
end;

{ transferToImageBitmap(): the picture is taken out of the canvas, which is empty afterwards but keeps its size and its
  context. That is cheaper than a copy, since nobody else has the pixels. }
procedure TransferToBitmap(C: TCall);
var
  Host: TCanvasHost;
  Bitmap: TImageBitmap;
begin
  Host := This(C).Host;
  if Host = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot transfer an ImageBitmap from a detached OffscreenCanvas')
  else if Host.Context = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'Cannot transfer an ImageBitmap from an OffscreenCanvas with no context')
  else if not Host.IsValidSize then
    C.Throw(TDOMExceptionCode.kUnknownError, 'ImageBitmap construction failed')
  else
  begin
    Bitmap := TImageBitmap.Create(Host.Snapshot, Host.IsOriginClean);
    Host.Erase;
    C.Return(Bitmap);
  end;
end;

{ convertToBlob(): the same as toBlob() of the element, but with a promise. A canvas that has seen pictures of other
  sites is not given out, or a script could read them. }
procedure ConvertToBlob(C: TCall);
var
  Host: TCanvasHost;
  MimeType: UnicodeString;
  Quality: Double;
  P: TTagged;
begin
  Host := This(C).Host;
  if Host = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'OffscreenCanvas object is detached.')
  else if not Host.IsOriginClean then
    C.Throw(TDOMExceptionCode.kSecurityError, 'Tainted OffscreenCanvas may not be exported.')
  else if not Host.IsValidSize then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The size of OffscreenCanvas is zero.')
  else if Host.Context = nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'OffscreenCanvas has no rendering context.')
  else
  begin
    MimeType := EncodingOf(C.Args[0].FieldText('type'));
    Quality := -1;
    if C.Args[0].Field('quality') <> nil then
      Quality := C.Args[0].FieldNumber('quality');
    { Encoding is done at once, not on another thread, so the promise is already kept when the script gets it. }
    P := NewPromise;
    C.ReturnValue(P);
    FulfillPromise(P, C.Realm.Wrap(TBlob.Create(EncodeCanvas(Host.Snapshot, MimeType, Quality), MimeType)));
  end;
end;

procedure RegisterOffscreenCanvases;
begin
  Method(OffscreenCanvas_constructor, NewOffscreenCanvas);
  Attribute(OffscreenCanvas_width, GetWidth, SetWidth);
  Attribute(OffscreenCanvas_height, GetHeight, SetHeight);
  Method(OffscreenCanvas_getContext, GetContext);
  Method(OffscreenCanvas_transferToImageBitmap, TransferToBitmap);
  Method(OffscreenCanvas_convertToBlob, ConvertToBlob);
end;

end.
