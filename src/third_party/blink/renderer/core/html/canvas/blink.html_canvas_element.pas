{ blink.html_canvas_element - the element that scripts draw on. After core/html/canvas/html_canvas_element.*,
  modules/canvas/htmlcanvas/html_canvas_element_module.* and their .idl files of Blink, Chromium 150.0.7871.323.
  Copyright (C) 2004, 2006, 2007 Apple Inc., 2007 Alp Toker, 2010 Torch Mobile (Beijing) Co. Ltd. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/blink-apple.txt.
  What is different here: captureStream is not there. Instead of WebP one gets PNG. }
unit blink.html_canvas_element;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, blink.atomic_string, blink.canvas_rendering_context_host, blink.dom, blink.heap, blink.offscreen_canvas,
  blink.qualified_name;

type
  THTMLCanvasElement = class(THTMLElement)
  private
    FHost: TCanvasHost;
    function GetHost: TCanvasHost;
    function Side(Name: THTMLAttr; Default_: LongInt): LongInt;
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { which draws for this one }
    { what an OffscreenCanvas draws for this one, or nil }
    Offscreen: TCanvasHost;
    procedure Trace(Visitor: TVisitor); override;
    { what is to be seen now. nil if there is nothing }
    function Picture: ISkImage;
    property Host: TCanvasHost read GetHost;
  end;

procedure RegisterCanvasElements;

implementation

uses
  base.base64, base.containers.span, v8.objects, v8.roots, blink.blob, blink.canvas_rendering_context,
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

procedure TBlobTask.Run;
begin
  if Window.IsShown then
    CallAndReport(Window.Realm, Callback, UndefinedValue, [Window.Realm.Wrap(Blob)]);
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

function THTMLCanvasElement.GetHost: TCanvasHost;
begin
  if FHost = nil then
    FHost := TCanvasHost.Create(Self, Side(kWidthAttr, kDefaultWidth), Side(kHeightAttr, kDefaultHeight));
  Result := FHost;
end;

procedure THTMLCanvasElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (FHost <> nil) and ((Name = kWidthAttr) or (Name = kHeightAttr)) then
    FHost.SetSize(Side(kWidthAttr, kDefaultWidth), Side(kHeightAttr, kDefaultHeight));
end;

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

{ --- for scripts --- }

function This(C: TCall): THTMLCanvasElement; inline;
begin
  Result := THTMLCanvasElement(C.This);
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(This(C).Side(kWidthAttr, kDefaultWidth)); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(This(C).Side(kHeightAttr, kDefaultHeight)); end;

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

function QualityOf(C: TCall; Index: LongInt): Double;
begin
  Result := -1;
  if C.Has(Index) and IsNumber(C.Value(Index)) then
    Result := NumberValue(C.Value(Index));
end;

function MayBeSaved(C: TCall): Boolean;
begin
  Result := This(C).Host.IsOriginClean;
  if not Result then
    C.Throw(TDOMExceptionCode.kSecurityError, 'Tainted canvases may not be exported.');
end;

procedure ToDataUrl(C: TCall);
var
  MimeType: UnicodeString;
  Data: RawByteString;
begin
  if not MayBeSaved(C) then
    Exit;
  MimeType := EncodingOf(C.Text(0));
  Data := EncodeCanvas(SavedPicture(This(C)), MimeType, QualityOf(C, 1));
  if Data = '' then
    C.ReturnText('data:,')
  else
    C.ReturnText('data:' + MimeType + ';base64,' + UnicodeString(Base64Encode(ByteSpan(PAnsiChar(Data),
      Length(Data)))));
end;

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
