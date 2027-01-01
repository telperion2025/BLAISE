{ blink.canvas_rendering_context_host - the pixels of a canvas, whatever draws on it and whoever it belongs to. After
  Chromium 150's third_party/blink/renderer/core/html/canvas/canvas_rendering_context_host.* and
  third_party/blink/renderer/platform/graphics/canvas_resource_provider.*. Copyright 2016, 2017 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is different here:
  - What is drawn is drawn at once, always by the processor, with eight bits for each channel and in sRGB. }
unit blink.canvas_rendering_context_host;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.canvas, skia.image, skia.pixmap, blink.heap, blink.script_wrappable;

type
  { Somebody who wants to be told that something has happened to the canvas. }
  TCanvasNotice = procedure of object;

  { The bitmap behind a canvas element or an OffscreenCanvas, with everything that both have in common. A context, such
    as the one for 2D, draws on it through Canvas, and whoever shows it takes a Snapshot. It gets its memory only when
    somebody draws or reads. }
  TCanvasHost = class(TScriptWrappable)
  private
    FWidth, FHeight: LongInt;
    FBitmap: TSkBitmap;
    FCanvas: TSkCanvas;
    FSnapshot: ISkImage;
    { what is shown instead of what was drawn, which may have another size }
    FShown: ISkImage;
    { Gives the memory back, and with it all that was drawn. }
    procedure Forget;
  public
    { an element, or an OffscreenCanvas }
    Owner: TScriptWrappable;
    { nil until somebody asks for one }
    Context: TScriptWrappable;
    { its name for getContext }
    ContextType: UnicodeString;
    { nothing shines through }
    IsOpaque: Boolean;
    { nothing was drawn that the page may not read }
    IsOriginClean: Boolean;
    { of an element: another one draws, and this shows it }
    IsTransferred: Boolean;
    { the context hears that it is all empty again }
    OnReset: TCanvasNotice;
    { something else is to be seen. Belongs to Viewer }
    OnChange: TCanvasNotice;
    { the element that shows it, or nil. For an OffscreenCanvas that is another one than Owner }
    Viewer: TScriptWrappable;
    { how often it was drawn on }
    Version: QWord;
    constructor Create(AOwner: TScriptWrappable; AWidth, AHeight: LongInt);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    function IsValidSize: Boolean;
    { also with the size that it has: all is empty after it }
    procedure SetSize(AWidth, AHeight: LongInt);
    { empty, and without anything saved }
    procedure Clear;
    { only the pixels: what was saved stays }
    procedure Erase;
    { nil if it is too large, or has no room }
    function Canvas: TSkCanvas;
    { somebody has drawn, or will at once }
    procedure DidDraw;
    { the pixels as they are now, which do not change after. nil if there are none }
    function Snapshot: ISkImage;
    { Image is shown instead of what is drawn, until that is empty again }
    procedure Show(const Image: ISkImage);
    { The pixels themselves, for getImageData and putImageData. nil if there are none. }
    function Pixels: PSkPixmap;
    property Width: LongInt read FWidth;
    property Height: LongInt read FHeight;
  end;

implementation

const
  { Chromium's kMaxCanvasArea and kMaxSkiaDim }
  kMaxArea = 32768 * 8192;
  kMaxSide = 65535;
  kOpaqueBlack = $FF000000;

{ There is no bitmap yet: many canvases are made and get their size only afterwards. }
constructor TCanvasHost.Create(AOwner: TScriptWrappable; AWidth, AHeight: LongInt);
begin
  inherited Create;
  Owner := AOwner;
  FWidth := AWidth;
  FHeight := AHeight;
  IsOriginClean := True;
end;

destructor TCanvasHost.Destroy;
begin
  FCanvas.Free;
  inherited Destroy;
end;

procedure TCanvasHost.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Owner);
  Visitor.Trace(Viewer);
  Visitor.Trace(Context);
end;

{ A canvas without an area is allowed, but there is nothing to draw on. The product is taken with 64 bits, as two sides
  that are allowed can have more pixels than fit into 32. }
function TCanvasHost.IsValidSize: Boolean;
begin
  Result := (FWidth > 0) and (FHeight > 0) and (FWidth <= kMaxSide) and (FHeight <= kMaxSide)
    and (Int64(FWidth) * FHeight <= kMaxArea);
end;

{ The bitmap frees itself when its record is emptied, but the canvas on it is an object and must go first. }
procedure TCanvasHost.Forget;
begin
  FCanvas.Free;
  FCanvas := nil;
  FSnapshot := nil;
  FShown := nil;
  FBitmap := Default(TSkBitmap);
end;

{ A script that sets width or height empties the canvas even if the number stays the same. That is an old and well-known
  way to clear one, so only the bitmap is kept in that case. }
procedure TCanvasHost.SetSize(AWidth, AHeight: LongInt);
begin
  if (AWidth <> FWidth) or (AHeight <> FHeight) then
    Forget;
  FWidth := AWidth;
  FHeight := AHeight;
  { an empty canvas has no secrets of other origins any more }
  IsOriginClean := True;
  if FCanvas <> nil then
    Clear;
  { the context forgets its colours, its lines and what was saved }
  if Assigned(OnReset) then
    OnReset;
  DidDraw;
end;

{ Nothing is not the same for all canvases: one that was made without alpha is black. }
procedure TCanvasHost.Erase;
var
  Color: TSkPMColor;
begin
  { a picture that was put in front would hide what is drawn from now on }
  FShown := nil;
  if Canvas = nil then
    Exit;
  DidDraw;
  Color := 0;
  if IsOpaque then
    Color := kOpaqueBlack;
  FBitmap.Pixmap.Erase(Color);
end;

{ A new canvas on the same bitmap has no clip, no transform and nothing saved. }
procedure TCanvasHost.Clear;
begin
  if Canvas = nil then
    Exit;
  Erase;
  FCanvas.Free;
  FCanvas := TSkCanvas.Create(FBitmap.Pixmap);
end;

{ Makes the bitmap at the first call. Afterwards it stays until the size changes. }
function TCanvasHost.Canvas: TSkCanvas;
begin
  if (FCanvas = nil) and IsValidSize then
  begin
    FBitmap.Allocate(FWidth, FHeight);
    FBitmap.Pixmap.IsOpaque := IsOpaque;
    if IsOpaque then
      FBitmap.Pixmap.Erase(kOpaqueBlack);
    FCanvas := TSkCanvas.Create(FBitmap.Pixmap);
  end;
  Result := FCanvas;
end;

{ The last snapshot is out of date. Those who still hold it keep it, as it has pixels of its own. }
procedure TCanvasHost.DidDraw;
begin
  Inc(Version);
  FSnapshot := nil;
  if Assigned(OnChange) then
    OnChange;
end;

{ Copies the pixels, but only if something was drawn since the last time. So a page that shows a canvas again and again
  without a change pays nothing. }
function TCanvasHost.Snapshot: ISkImage;
var
  Copy: TSkBitmap;
begin
  if FShown <> nil then
    Exit(FShown);
  if (FSnapshot = nil) and (Canvas <> nil) then
  begin
    Copy.Allocate(FWidth, FHeight);
    Copy.Pixmap.IsOpaque := IsOpaque;
    Move(FBitmap.Pixmap.Pixels^, Copy.Pixmap.Pixels^, SizeInt(FBitmap.Pixmap.RowBytes) * FHeight);
    FSnapshot := SkMakeImage(Copy);
  end;
  Result := FSnapshot;
end;

{ For transferFromImageBitmap and for an element whose drawing is done by an OffscreenCanvas. }
procedure TCanvasHost.Show(const Image: ISkImage);
begin
  { first this, as it tells those who watch, and they look at Version }
  DidDraw;
  FShown := Image;
end;

{ A pointer into this object: it is only good until the size changes. }
function TCanvasHost.Pixels: PSkPixmap;
begin
  Result := nil;
  if Canvas <> nil then
    Result := @FBitmap.Pixmap;
end;

end.
