{ blink.image_bitmap - a picture that is ready to be drawn. After core/imagebitmap/image_bitmap.h, .cc and
  image_bitmap.idl of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium Authors; Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: how one is made is in blink.image_bitmap_factories. }
unit blink.image_bitmap;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, blink.script_wrappable;

type
  TImageBitmap = class(TScriptWrappable)
  public
    { nil once it is closed or given away }
    Image: ISkImage;
    IsClean: Boolean;
    constructor Create(const AImage: ISkImage; AIsClean: Boolean);
    function IdlInterface: LongInt; override;
    function Width: LongInt;
    function Height: LongInt;
  end;

procedure RegisterImageBitmaps;

implementation

uses
  blink.idl, blink.v8_binding;

{ A picture that has been decoded and is ready to be drawn. Its pixels never change, so any number of objects may share
  them. }
constructor TImageBitmap.Create(const AImage: ISkImage; AIsClean: Boolean);
begin
  inherited Create;
  Image := AImage;
  IsClean := AIsClean;
end;

function TImageBitmap.IdlInterface: LongInt;
begin
  Result := iImageBitmap;
end;

{ 0 after close() or after it was sent to a worker, as the HTML standard says. }
function TImageBitmap.Width: LongInt;
begin
  Result := 0;
  if Image <> nil then
    Result := Image.Pixmap.Width;
end;

function TImageBitmap.Height: LongInt;
begin
  Result := 0;
  if Image <> nil then
    Result := Image.Pixmap.Height;
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(TImageBitmap(C.This).Width); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(TImageBitmap(C.This).Height); end;
procedure Close(C: TCall); begin TImageBitmap(C.This).Image := nil; end;

procedure RegisterImageBitmaps;
begin
  Getter(ImageBitmap_width, GetWidth);
  Getter(ImageBitmap_height, GetHeight);
  Method(ImageBitmap_close, Close);
end;

end.
