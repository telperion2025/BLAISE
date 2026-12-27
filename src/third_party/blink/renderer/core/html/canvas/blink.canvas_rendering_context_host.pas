{ blink.canvas_rendering_context_host - the pixels of a canvas, whatever draws on it and whoever it belongs to. After
  Chromium 150's third_party/blink/renderer/core/html/canvas/canvas_rendering_context_host.* and
  third_party/blink/renderer/platform/graphics/canvas_resource_provider.*. Copyright 2016, 2017 The Chromium Authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is different here:
  - What is drawn is drawn at once, always by the processor, with eight bits for each channel and in sRGB. }
unit blink.canvas_rendering_context_host;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.canvas, skia.image, skia.pixmap, blink.heap, blink.script_wrappable;

type
  TCanvasNotice = procedure of object;

  TCanvasHost = class(TScriptWrappable)
  private
    FWidth, FHeight: LongInt;
    FBitmap: TSkBitmap;
    FCanvas: TSkCanvas;
    FSnapshot: ISkImage;
    { what is shown instead of what was drawn, which may have another size }
    FShown: ISkImage;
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
    { something else is to be seen }
    OnChange: TCanvasNotice;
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
  Visitor.Trace(Context);
end;

function TCanvasHost.IsValidSize: Boolean;
begin
  Result := (FWidth > 0) and (FHeight > 0) and (FWidth <= kMaxSide) and (FHeight <= kMaxSide)
    and (Int64(FWidth) * FHeight <= kMaxArea);
end;

procedure TCanvasHost.Forget;
begin
  FCanvas.Free;
  FCanvas := nil;
  FSnapshot := nil;
  FShown := nil;
  FBitmap := Default(TSkBitmap);
end;

procedure TCanvasHost.SetSize(AWidth, AHeight: LongInt);
begin
  if (AWidth <> FWidth) or (AHeight <> FHeight) then
    Forget;
  FWidth := AWidth;
  FHeight := AHeight;
  IsOriginClean := True;
  if FCanvas <> nil then
    Clear;
  if Assigned(OnReset) then
    OnReset;
  DidDraw;
end;

procedure TCanvasHost.Erase;
var
  Color: TSkPMColor;
begin
  FShown := nil;
  if Canvas = nil then
    Exit;
  DidDraw;
  Color := 0;
  if IsOpaque then
    Color := kOpaqueBlack;
  FBitmap.Pixmap.Erase(Color);
end;

procedure TCanvasHost.Clear;
begin
  if Canvas = nil then
    Exit;
  Erase;
  FCanvas.Free;
  FCanvas := TSkCanvas.Create(FBitmap.Pixmap);
end;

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

procedure TCanvasHost.DidDraw;
begin
  Inc(Version);
  FSnapshot := nil;
  if Assigned(OnChange) then
    OnChange;
end;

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

procedure TCanvasHost.Show(const Image: ISkImage);
begin
  DidDraw;
  FShown := Image;
end;

function TCanvasHost.Pixels: PSkPixmap;
begin
  Result := nil;
  if Canvas <> nil then
    Result := @FBitmap.Pixmap;
end;

end.
