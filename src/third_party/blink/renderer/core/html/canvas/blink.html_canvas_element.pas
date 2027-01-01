{ blink.html_canvas_element - the element that scripts draw on. After core/html/canvas/html_canvas_element.*,
  modules/canvas/htmlcanvas/html_canvas_element_module.* and their .idl files of Blink, Chromium 150.0.7871.323.
  Copyright (C) 2004, 2006, 2007 Apple Inc., 2007 Alp Toker, 2010 Torch Mobile (Beijing) Co. Ltd. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.
  What is different here: captureStream is not there. Instead of WebP one gets PNG. }
unit blink.html_canvas_element;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  cc.paint_image, skia.image, blink.atomic_string, blink.canvas_rendering_context_host, blink.dom, blink.heap,
    blink.offscreen_canvas,
  blink.qualified_name;

type
  THTMLCanvasElement = class(THTMLElement)
  private
    { This one has the pixels. It is made when a script needs it for the first time. }
    FHost: TCanvasHost;
    { FShown: what was painted last. FPaintImage is the same for a list of what is to be drawn }
    FShown: ISkImage;
    FPaintImage: TPaintImage;
    function GetHost: TCanvasHost;
    { this element shows what is drawn there }
    procedure Watch(Host: TCanvasHost);
    { something was drawn, so the page has to be painted }
    procedure Changed;
    { Width or height, from its attribute. Text that is no number counts as Default_. }
    function Side(Name: THTMLAttr; Default_: LongInt): LongInt;
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { what an OffscreenCanvas draws for this one, or nil }
    Offscreen: TCanvasHost;
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    { what is to be seen now. nil if there is nothing }
    function Picture: ISkImage;
    { The same for painting: nil if there is nothing. It is good until the next time that this is asked for, and so until
      the page is painted again. }
    function PaintImage: TPaintImage;
    property Host: TCanvasHost read GetHost;
  end;

procedure RegisterCanvasElements;

implementation

uses
  SysUtils, base.base64, base.containers.span, v8.objects, v8.roots, blink.blob, blink.canvas_rendering_context,
  blink.event_loop, blink.html_parser_idioms, blink.idl, blink.local_frame, blink.reflection,
  blink.v8_binding;

const
  kDefaultWidth = 300;
  kDefaultHeight = 150;

type
  { gives a script what toBlob made }
  TBlobTask = class(TTask)
  public
    Window: TDOMWindow;
    Callback: TTagged;
    Blob: TBlob;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TBlobTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.TraceValue(Callback);
  Visitor.Trace(Blob);
end;

{ The script gets its blob a moment later, or null if there is none. }
procedure TBlobTask.Run;
begin
  if Window.IsShown then
    CallAndReport(Window.Realm, Callback, UndefinedValue, [Window.Realm.Wrap(Blob)]);
end;

destructor THTMLCanvasElement.Destroy;
begin
  FPaintImage.Free;
  inherited Destroy;
end;

procedure THTMLCanvasElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FHost);
  Visitor.Trace(Offscreen);
end;

function THTMLCanvasElement.Side(Name: THTMLAttr; Default_: LongInt): LongInt;
var
  Value: LongWord;
begin
  Result := Default_;
  if ParseHTMLNonNegativeInteger(GetAttribute(Name), Value) and (Value <= MaxInt) then
    Result := Value;
end;

{ As large as the attributes say. }
function THTMLCanvasElement.GetHost: TCanvasHost;
begin
  if FHost = nil then
  begin
    FHost := TCanvasHost.Create(Self, Side(kWidthAttr, kDefaultWidth), Side(kHeightAttr, kDefaultHeight));
    Watch(FHost);
  end;
  Result := FHost;
end;

procedure THTMLCanvasElement.Watch(Host: TCanvasHost);
begin
  Host.Viewer := Self;
  Host.OnChange := Changed;
end;

{ The boxes stay as they are, and the style does too: only what is on the screen is no longer right. This comes with each
  line that a script draws, so it does no more than count. The page is painted once after the script has ended. }
procedure THTMLCanvasElement.Changed;
var
  Window: TDOMWindow;
begin
  if not IsConnected then
    Exit;
  Window := WindowOf(Self);
  if Window <> nil then
    Inc(Window.MarkVersion);
end;

{ Setting one of them, even to the same value, empties the canvas. }
procedure THTMLCanvasElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (FHost <> nil) and ((Name = kWidthAttr) or (Name = kHeightAttr)) then
    FHost.SetSize(Side(kWidthAttr, kDefaultWidth), Side(kHeightAttr, kDefaultHeight));
end;

{ Nothing has been drawn as long as no script has asked for a context. }
function THTMLCanvasElement.Picture: ISkImage;
begin
  Result := nil;
  if Offscreen <> nil then
  begin
    if (Offscreen.Context <> nil) then
      Result := Offscreen.Snapshot;
  end
  else if (FHost <> nil) and (FHost.Context <> nil) then
    Result := FHost.Snapshot;
end;

{ A list of what is to be drawn knows a picture by its number, so there is a new one whenever something else is to be
  seen. Without a change it is the old one, and nothing is drawn anew. }
function THTMLCanvasElement.PaintImage: TPaintImage;
var
  Image: ISkImage;
begin
  Image := Picture;
  if Image <> FShown then
  begin
    FreeAndNil(FPaintImage);
    if Image <> nil then
      FPaintImage := TPixelPaintImage.Create(Image);
    FShown := Image;
  end;
  Result := FPaintImage;
end;

{ --- for scripts --- }

function This(C: TCall): THTMLCanvasElement; inline;
begin
  Result := THTMLCanvasElement(C.This);
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(This(C).Side(kWidthAttr, kDefaultWidth)); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(This(C).Side(kHeightAttr, kDefaultHeight)); end;

{ Sets the attribute, which does the rest. }
procedure SetSide(C: TCall; Name: THTMLAttr; Default_: LongInt);
var
  Value: Int64;
begin
  if This(C).Offscreen <> nil then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'Cannot resize canvas after call to transferControlToOffscreen().');
    Exit;
  end;
  Value := C.Int(0);
  if Value > MaxInt then
    Value := Default_;
  This(C).SetAttribute(Name, TAtomicString.Create(NumberText(Value)));
end;

procedure SetWidth(C: TCall); begin SetSide(C, kWidthAttr, kDefaultWidth); end;
procedure SetHeight(C: TCall); begin SetSide(C, kHeightAttr, kDefaultHeight); end;

{ getContext(kind, settings). }
procedure GetContext(C: TCall);
begin
  if This(C).Offscreen <> nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'Cannot get context from a canvas that has transferred its control to offscreen.')
  else
    GetContextOf(C, This(C).Host);
end;

{ what is saved: also of a canvas that nobody has drawn on. nil if it has no room }
function SavedPicture(E: THTMLCanvasElement): ISkImage;
begin
  if E.Offscreen <> nil then
    Exit(E.Picture);
  Result := E.Host.Snapshot;
end;

{ How good a picture is to be, from 0 to 1. -1 if the script does not say it with a number. }
function QualityOf(C: TCall; Index: LongInt): Double;
begin
  Result := -1;
  if C.Has(Index) and IsNumber(C.Value(Index)) then
    Result := NumberValue(C.Value(Index));
end;

{ Once a picture of another site was drawn on it, nobody may read it. }
function MayBeSaved(C: TCall): Boolean;
begin
  Result := This(C).Host.IsOriginClean;
  if not Result then
    C.Throw(TDOMExceptionCode.kSecurityError, 'Tainted canvases may not be exported.');
end;

{ toDataURL(type, quality): the file within an address. }
procedure ToDataUrl(C: TCall);
var
  MimeType: UnicodeString;
  Data: RawByteString;
begin
  if not MayBeSaved(C) then
    Exit;
  MimeType := EncodingOf(C.Text(0));
  Data := EncodeCanvas(SavedPicture(This(C)), MimeType, QualityOf(C, 1));
  { A canvas without pixels. }
  if Data = '' then
    C.ReturnText('data:,')
  else
    C.ReturnText('data:' + MimeType + ';base64,' + UnicodeString(Base64Encode(ByteSpan(PAnsiChar(Data),
      Length(Data)))));
end;

{ toBlob(function, type, quality). The picture is as it is now, whatever is drawn afterwards. }
procedure ToBlob(C: TCall);
var
  Task: TBlobTask;
  MimeType: UnicodeString;
  Data: RawByteString;
begin
  if not MayBeSaved(C) then
    Exit;
  MimeType := EncodingOf(C.Text(1));
  Data := EncodeCanvas(SavedPicture(This(C)), MimeType, QualityOf(C, 2));
  Task := TBlobTask.Create;
  Task.Window := WindowOfRealm(C.Realm);
  Task.Callback := C.Value(0);
  if Data <> '' then
    Task.Blob := TBlob.Create(Data, MimeType);
  PostTask(Task);
end;

{ transferControlToOffscreen(): from now on another object draws, maybe in a worker, and the element only shows it. }
procedure TransferControl(C: TCall);
var
  E: THTMLCanvasElement;
  O: TOffscreenCanvas;
begin
  E := This(C);
  if E.Offscreen <> nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot transfer control from a canvas for more than one time.')
  else if E.Host.Context <> nil then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Cannot transfer control from a canvas that has a rendering context.')
  else
  begin
    O := TOffscreenCanvas.Create(E.Host.Width, E.Host.Height);
    E.Offscreen := O.Host;
    E.Watch(O.Host);
    C.Return(O);
  end;
end;

procedure RegisterCanvasElements;
begin
  HTMLElementClasses[kCanvasTag] := THTMLCanvasElement;
  Attribute(HTMLCanvasElement_width, GetWidth, SetWidth);
  Attribute(HTMLCanvasElement_height, GetHeight, SetHeight);
  Method(HTMLCanvasElement_getContext, GetContext);
  Method(HTMLCanvasElement_toDataURL, ToDataUrl);
  Method(HTMLCanvasElement_toBlob, ToBlob);
  Method(HTMLCanvasElement_transferControlToOffscreen, TransferControl);
end;

end.
