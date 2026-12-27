{ blink.resize_observer - tells scripts when an element has another size. After core/resize_observer of Blink, Chromium
  150.0.7871.323. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.
  What is different here: a box in pieces has the size of its first piece. }
unit blink.resize_observer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, gfx.geometry, blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  { Which size of an element is watched. In the order of the interface file. }
  TResizeBox = (kBorderBox, kContentBox, kDevicePixelContentBox);

  { One size, along the lines of text and across them. }
  TResizeObserverSize = class(TScriptWrappable)
  public
    InlineSize, BlockSize: Double;
    constructor Create(const Size: TSizeF);
    function IdlInterface: LongInt; override;
  end;

  { What a script gets for one element whose size has changed. }
  TResizeObserverEntry = class(TScriptWrappable)
  public
    Target: TElement;
    ContentRect: TScriptWrappable;
    Sizes: array[TResizeBox] of TResizeObserverSize;
    { arrays of scripts, once they were asked for. 0 before }
    Arrays: array[TResizeBox] of TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { One element that is watched. }
  TResizeObservation = record
    Element: TElement;
    Box: TResizeBox;
    { as it was told last }
    Known: TSizeF;
  end;

  { The object of the script, with its function and all elements that it watches. }
  TResizeObserver = class(TScriptWrappable)
  private
    FRealm: TRealm;
    FCallback: TTagged;
    FTargets: array of TResizeObservation;
  public
    constructor Create(ARealm: TRealm; ACallback: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

procedure RegisterResizeObservers;

implementation

uses
  v8.js_objects, v8.roots, blink.dom_geometry, blink.dom_window, blink.event, blink.idl, blink.layout_object,
  blink.layout_result, blink.local_frame, blink.page_layout, blink.writing_mode;

type
  { All observers of a window that watch something. It is a part of the window. }
  TObservers = class(TScriptWrappable)
  public
    List: array of TResizeObserver;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of one element, in the directions of its writing }
  TBoxSizes = record
    Sizes: array[TResizeBox] of TSizeF;
    ContentRect: TRectF;
  end;

var
  { Who else wants to know that a frame is done. That one is called first. }
  PreviousAfterFrame: procedure(Window: TDOMWindow);

procedure TObservers.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do
    Visitor.Trace(List[I]);
end;

constructor TResizeObserverSize.Create(const Size: TSizeF);
begin
  InlineSize := Size.Width;
  BlockSize := Size.Height;
end;

function TResizeObserverSize.IdlInterface: LongInt;
begin
  Result := iResizeObserverSize;
end;

procedure TResizeObserverEntry.Trace(Visitor: TVisitor);
var
  Box: TResizeBox;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(ContentRect);
  for Box := Low(TResizeBox) to High(TResizeBox) do
  begin
    Visitor.Trace(Sizes[Box]);
    Visitor.TraceValue(Arrays[Box]);
  end;
end;

function TResizeObserverEntry.IdlInterface: LongInt;
begin
  Result := iResizeObserverEntry;
end;

constructor TResizeObserver.Create(ARealm: TRealm; ACallback: TTagged);
begin
  FRealm := ARealm;
  FCallback := ACallback;
end;

procedure TResizeObserver.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FRealm);
  Visitor.TraceValue(FCallback);
  for I := 0 to High(FTargets) do
    Visitor.Trace(FTargets[I].Element);
end;

function TResizeObserver.IdlInterface: LongInt;
begin
  Result := iResizeObserver;
end;

{ All sizes of an element as the page is now. Everything is zero if it is not shown. }
function Measure(Element: TElement): TBoxSizes;
var
  Page: TPageLayout;
  Box: TLayoutObject;
  Fragment: TPhysicalBoxFragment;
  Index: LongInt;
  Kind: TResizeBox;
  Bounds: TRectF;
  Side: Single;
begin
  Result := Default(TBoxSizes);
  Page := nil;
  if Element.IsConnected then
    Page := LaidOut(Element);
  if Page = nil then
    Exit;
  Box := LayoutObjectOf(Element);
  if Box = nil then
    Exit;
  Index := Page.FirstPiece(Box);
  if Index < 0 then
    Exit;
  Fragment := Page.Piece(Index).Fragment;
  { What is drawn in SVG has no box, but a rectangle around it. }
  if Element.IsSVGElement and not (Box is TLayoutBox) then
  begin
    Bounds := Page.BoundsOf(Box);
    for Kind := Low(TResizeBox) to High(TResizeBox) do
      Result.Sizes[Kind] := TSizeF.Create(Bounds.Width, Bounds.Height);
    Result.ContentRect := TRectF.Create(0, 0, Bounds.Width, Bounds.Height);
    Exit;
  end;
  { Something within a line has no size of its own. }
  if not (Box is TLayoutBox) or (Fragment = nil) then
    { something in a line }
    Exit;
  Result.Sizes[TResizeBox.kBorderBox] := TSizeF.Create(Fragment.Size.Width.ToFloat, Fragment.Size.Height.ToFloat);
  { The contents begin behind the padding, as the border is not counted. }
  Result.ContentRect := TRectF.Create(Fragment.Padding.Left.ToFloat, Fragment.Padding.Top.ToFloat,
    (Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right - Fragment.Padding.Left -
    Fragment.Padding.Right).ToFloat, (Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom -
    Fragment.Padding.Top - Fragment.Padding.Bottom).ToFloat);
  Result.Sizes[TResizeBox.kContentBox] := TSizeF.Create(Result.ContentRect.Width, Result.ContentRect.Height);
  Result.Sizes[TResizeBox.kDevicePixelContentBox] := TSizeF.Create(Round(Result.ContentRect.Width),
    Round(Result.ContentRect.Height));
  { If the text runs from top to bottom, width and height change their places. }
  if not Box.Style.IsHorizontalWritingMode then
    for Kind := Low(TResizeBox) to High(TResizeBox) do
    begin
      Side := Result.Sizes[Kind].Width;
      Result.Sizes[Kind].Width := Result.Sizes[Kind].Height;
      Result.Sizes[Kind].Height := Side;
    end;
end;

{ How many nodes are around this one, through shadow trees. }
function DepthOf(Node: TNode): LongInt;
begin
  Result := 0;
  while Node <> nil do
  begin
    Inc(Result);
    if (Node.ParentNode = nil) and (Node is TShadowRoot) then
      Node := TShadowRoot(Node).Host
    else
      Node := Node.ParentNode;
  end;
end;

{ tells all that have changed and are deeper than Depth, which becomes that of the highest of them. False if there are
  none. IsSkipped: some have changed and were not deeper }
function Tell(Observers: TObservers; var Depth: LongInt; out IsSkipped: Boolean): Boolean;
var
  Entries: array of array of TScriptWrappable;
  List: array of TResizeObserver;
  I, J, Least, Here: LongInt;
  Sizes: TBoxSizes;
  Kind: TResizeBox;
  E: TResizeObserverEntry;
  All, This: TTagged;
begin
  Result := False;
  IsSkipped := False;
  Least := High(LongInt);
  List := Copy(Observers.List);
  Entries := nil;
  SetLength(Entries, Length(List));
  for I := 0 to High(List) do
    { First all are measured, and the list for each observer is made. Scripts run only afterwards. }
    for J := 0 to High(List[I].FTargets) do
    begin
      Sizes := Measure(List[I].FTargets[J].Element);
      Kind := List[I].FTargets[J].Box;
      if (Sizes.Sizes[Kind].Width = List[I].FTargets[J].Known.Width)
        and (Sizes.Sizes[Kind].Height = List[I].FTargets[J].Known.Height) then
        Continue;
      Here := DepthOf(List[I].FTargets[J].Element);
      { What a function of a script does may change sizes again. To come to an end, each round only takes elements that
        are deeper than those of the round before. }
      if Here <= Depth then
      begin
        IsSkipped := True;
        Continue;
      end;
      if Here < Least then
        Least := Here;
      List[I].FTargets[J].Known := Sizes.Sizes[Kind];
      E := TResizeObserverEntry.Create;
      E.Target := List[I].FTargets[J].Element;
      E.ContentRect := TDOMRect.Create(Sizes.ContentRect);
      for Kind := Low(TResizeBox) to High(TResizeBox) do
        E.Sizes[Kind] := TResizeObserverSize.Create(Sizes.Sizes[Kind]);
      Insert(E, Entries[I], Length(Entries[I]));
      Result := True;
    end;
  if not Result then
    Exit;
  Depth := Least;
  { Each observer gets one call with all of its elements. }
  for I := 0 to High(List) do
    if Entries[I] <> nil then
    begin
      All := ArrayOfObjects(List[I].FRealm, Entries[I]);
      This := List[I].FRealm.Wrap(List[I]);
      CallAndReport(List[I].FRealm, List[I].FCallback, This, [All, This]);
    end;
end;

{ Comes after each frame, when the page is laid out and before it is painted. }
procedure StepObservers(Window: TDOMWindow);
var
  Observers: TObservers;
  Depth: LongInt;
  IsSkipped: Boolean;
  E: TEvent;
begin
  if Assigned(PreviousAfterFrame) then
    PreviousAfterFrame(Window);
  Observers := TObservers(Window.Parts['resizes']);
  if (Observers = nil) or not Window.IsShown then
    Exit;
  Depth := 0;
  { Goes on as long as deeper elements have changed. }
  while Tell(Observers, Depth, IsSkipped) and Window.IsShown do;
  { Some are left for the next frame, and the standard wants an error for that. }
  if IsSkipped then
  begin
    E := TEvent.CreateOf(iErrorEvent, 'error', False, True);
    E.Fields.PutText('message', 'ResizeObserver loop completed with undelivered notifications.');
    Window.DispatchEvent(E);
  end;
  { Nothing tells when a size changes, so it is looked again with the next frame. }
  if Observers.List <> nil then
    RequestFrame(Window);
end;

{ --- for scripts --- }

function This(C: TCall): TResizeObserver; inline;
begin
  Result := TResizeObserver(C.This);
end;

procedure NewObserver(C: TCall);
begin
  C.Return(TResizeObserver.Create(C.Realm, C.Value(0)));
end;

{ The list of the window. It is made if it is not there yet. }
function ObserversOf(O: TResizeObserver): TObservers;
var
  Window: TDOMWindow;
begin
  Result := nil;
  Window := WindowOfRealm(O.FRealm);
  if Window = nil then
    Exit;
  Result := TObservers(Window.Parts['resizes']);
  if Result = nil then
  begin
    Result := TObservers.Create;
    Window.Parts['resizes'] := Result;
  end;
end;

{ Out of the list of the window, so that the observer can go. }
procedure Forget(O: TResizeObserver);
var
  Observers: TObservers;
  I: LongInt;
begin
  Observers := ObserversOf(O);
  if Observers <> nil then
    for I := High(Observers.List) downto 0 do
      if Observers.List[I] = O then
        Delete(Observers.List, I, 1);
end;

{ This element is watched no more. }
procedure Remove(O: TResizeObserver; Element: TElement);
var
  I: LongInt;
begin
  for I := High(O.FTargets) downto 0 do
    if O.FTargets[I].Element = Element then
      Delete(O.FTargets, I, 1);
end;

{ observe(): watching an element twice only changes the box that counts. }
procedure Observe(C: TCall);
var
  T: TResizeObservation;
  Observers: TObservers;
begin
  T := Default(TResizeObservation);
  T.Element := TElement(C.Obj(0));
  T.Box := TResizeBox.kContentBox;
  if C.Has(1) and (C.Args[1].Field('box') <> nil) then
    T.Box := TResizeBox(C.Args[1].FieldInt('box'));
  { so that it is told once in any case }
  T.Known := TSizeF.Create(-1, -1);
  Remove(This(C), T.Element);
  Insert(T, This(C).FTargets, Length(This(C).FTargets));
  Observers := ObserversOf(This(C));
  if Observers = nil then
    Exit;
  { It is in the list once, as the last one. }
  Forget(This(C));
  Insert(This(C), Observers.List, Length(Observers.List));
  RequestFrame(WindowOfRealm(This(C).FRealm));
end;

{ unobserve(). }
procedure Unobserve(C: TCall);
begin
  Remove(This(C), TElement(C.Obj(0)));
  if This(C).FTargets = nil then
    Forget(This(C));
end;

{ disconnect(): forgets all elements. }
procedure Disconnect(C: TCall);
begin
  This(C).FTargets := nil;
  Forget(This(C));
end;

function Entry(C: TCall): TResizeObserverEntry; inline;
begin
  Result := TResizeObserverEntry(C.This);
end;

procedure GetTarget(C: TCall); begin C.Return(Entry(C).Target); end;
procedure GetContentRect(C: TCall); begin C.Return(Entry(C).ContentRect); end;

{ The three sizes are arrays with one size in them. They are always the same arrays. }
procedure ReturnSizes(C: TCall; Box: TResizeBox);
begin
  if Entry(C).Arrays[Box] = 0 then
    Entry(C).Arrays[Box] := ArrayOfObjects(C.Realm, [Entry(C).Sizes[Box]]);
  C.ReturnValue(Entry(C).Arrays[Box]);
end;

procedure GetBorderBox(C: TCall); begin ReturnSizes(C, TResizeBox.kBorderBox); end;
procedure GetContentBox(C: TCall); begin ReturnSizes(C, TResizeBox.kContentBox); end;
procedure GetPixelBox(C: TCall); begin ReturnSizes(C, TResizeBox.kDevicePixelContentBox); end;
procedure GetInlineSize(C: TCall); begin C.ReturnNumber(TResizeObserverSize(C.This).InlineSize); end;
procedure GetBlockSize(C: TCall); begin C.ReturnNumber(TResizeObserverSize(C.This).BlockSize); end;

{ Gets into the line of those that are called after a frame. }
procedure RegisterResizeObservers;
begin
  PreviousAfterFrame := AfterFrame;
  AfterFrame := StepObservers;
  Method(ResizeObserver_constructor, NewObserver);
  Method(ResizeObserver_observe, Observe);
  Method(ResizeObserver_unobserve, Unobserve);
  Method(ResizeObserver_disconnect, Disconnect);
  Getter(ResizeObserverEntry_target, GetTarget);
  Getter(ResizeObserverEntry_contentRect, GetContentRect);
  Getter(ResizeObserverEntry_borderBoxSize, GetBorderBox);
  Getter(ResizeObserverEntry_contentBoxSize, GetContentBox);
  Getter(ResizeObserverEntry_devicePixelContentBoxSize, GetPixelBox);
  Getter(ResizeObserverSize_inlineSize, GetInlineSize);
  Getter(ResizeObserverSize_blockSize, GetBlockSize);
end;

end.
