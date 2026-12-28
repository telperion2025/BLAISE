{ blink.html_image_element - pictures, as scripts find them: when they are there, and how large. After
  core/html/html_image_element.*, html_image_element.idl, html_source_element.* and core/loader/image_loader.* of
  Blink, Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll, Antti Koivisto, (C) 2004-2010 Apple Inc. and others,
  see licences/lgpl-2.txt. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later.
  What is different here: a picture comes at once when it is its turn. loading=lazy waits for nothing. Whether another
  origin allows it to be read is not asked. }
unit blink.html_image_element;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.image, url.gurl, blink.heap, blink.atomic_string, blink.qualified_name, blink.dom, blink.html_elements,
  blink.local_frame,
    blink.image_resource,
  blink.v8_binding;

type
  { An img. It goes through these states: a change of its attributes calls Reconsider, which puts it on a list; a
    microtask then finds out which address it is; and a task gets the picture and sends the event. }
  THTMLImageElement = class(THTMLFormAssociatedElement)
  private
    { nil if there is none yet, or none at all }
    FResource: TImageResource;
    FUrl: TGURL;
    { how many of its pixels are one of CSS }
    FDensity: Single;
    { it is in the list for the next microtask }
    FIsListed: Boolean;
    { the window that waits for it }
    FListedBy: TDOMWindow;
    { it was asked for, and is not there }
    FIsPending: Boolean;
    { it waits until it is nearly seen; and it did so once }
    FIsLazy, FWasLazy: Boolean;
    { counts the changes, so that a task knows that it comes too late }
    FRun: LongInt;
    { of decode, until the picture is there }
    FPromises: array of TValueHolder;
    { of FResource, once somebody has asked, or of what was there before }
    FPixels: ISkImage;
    FPixelsOf: TImageResource;
    { Chooses among src, srcset, sizes and the source elements beside it. IsAsked: there was something to choose from,
      so that finding no address is an error. }
    function FindUrl(out Address: TGURL; out Density: Single; out IsAsked: Boolean): Boolean;
    { It is known now whether the picture is there: tells those that wait for decode. }
    procedure Settle(IsThere: Boolean);
    { Posts the task that gets the picture. }
    procedure PostLoad(const Address: TGURL; Density: Single; IsThere, IsKnown: Boolean);
    { The part that is done in the microtask. }
    procedure Update;
    { Is it one that waits until it is nearly seen? Only if scripts may run, by the standard, as a page could find out
      else how far somebody has scrolled. }
    function IsToBeLazy: Boolean;
    procedure LazyBegins;
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure DidMoveToNewDocument(OldDocument: TDocument); override;
  public
    procedure Trace(Visitor: TVisitor); override;
    { something says that another picture is to be shown }
    procedure Reconsider;
    function IsComplete: Boolean;
    { a script may read its pixels }
    function IsClean: Boolean;
    { in pixels of CSS; 0 if there is no picture }
    procedure GetNaturalSize(out Width, Height: Single);
    { nil if there are none. Of a drawing, as large as it says itself }
    function Pixels: ISkImage;
    property Resource: TImageResource read FResource;
    { where it is from }
    property CurrentUrl: TGURL read FUrl;
  end;

  { says where the pictures beside it may come from }
  THTMLSourceElement = class(THTMLElement)
  private
    procedure Tell(Parent: TContainerNode);
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
  end;

{ nil if it cannot be drawn. Of a drawing without a size of its own, as large as Width and Height }
function PixelsOfResource(Resource: TImageResource; Width, Height: Single): ISkImage;

var
  { a source has come into or gone out of an element that is no picture }
  OnSourceMoved: procedure(Parent, Source: TElement; IsAdded: Boolean);

procedure RegisterImageElements;

implementation

uses
  gfx.geometry, v8.builtins, v8.install, v8.isolate, v8.js_objects, v8.objects, v8.promise, v8.roots,
  skia.blend_mode, skia.canvas, skia.pixmap, cc.paint_image, cc.paint_op_buffer, blink.embedded_content,
  blink.event_loop, blink.fetcher, blink.html_parser_idioms, blink.html_srcset_parser, blink.idl, blink.image,
  blink.intersection_observer,
  blink.layout_object, blink.layout_result, blink.page_layout, blink.reflection,
  blink.script_wrappable, blink.string_functions, blink.style_engine;

type
  { All images whose attributes have changed since the last microtask. }
  TImages = class(TGarbageCollected)
  public
    Items: array of THTMLImageElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { Gets a picture and sends load or error. }
  TLoadTask = class(TTask)
  public
    Image: THTMLImageElement;
    Window: TDOMWindow;
    Run_: LongInt;
    Address: TGURL;
    Density: Single;
    { there is an address; and the picture is there already }
    IsThere, IsKnown: Boolean;
    { the window waits for it }
    IsBlocking: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Abort; override;
  end;

var
  { those that the next microtask looks at }
  Listed: TPersistent<TImages>;
  { The number of the builtin function that the microtask calls. }
  UpdateId: LongInt;
  { what is shown of those that are not there yet }
  NotYet: TPersistent<TImageResource>;

procedure TImages.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Items) do
    Visitor.Trace(Items[I]);
end;

procedure TLoadTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Image);
  Visitor.Trace(Window);
end;

{ window.stop() or a new page: the picture is not wanted any more. }
procedure TLoadTask.Abort;
begin
  Cancel;
  if IsBlocking then
    Window.RemoveBlocker;
end;

{ If the image has got another address meanwhile, there is another task for that, and this one only lets the window go
  on. }
procedure TLoadTask.Run;
var
  IsLoaded: Boolean;
  Before: Double;
begin
  if Window.IsShown and (Image.FRun = Run_) then
  begin
    if IsThere and not IsKnown then
    begin
      { ImageAsker says for whom it is, as the element may have attributes about how to ask. }
      if (LayoutOfWindow(Window).Engine.Images.Find(Address) = nil) and
        FetchLater(RequestOf(Image, Address), Self) then
        Exit;
      Before := SumOfDelays;
      LayoutOfWindow(Window).ImageAsker := Image;
      Image.FResource := LayoutOfWindow(Window).Engine.Images.Load(Address);
      LayoutOfWindow(Window).ImageAsker := nil;
      Image.FUrl := Address;
      Image.FDensity := Density;
      if SumOfDelays > Before then
      begin
        { it takes a while }
        IsKnown := True;
        PostTask(Self, SumOfDelays - Before);
        Exit;
      end;
    end;
    { Now it is known. The size may be another one, so the page is laid out anew. }
    IsLoaded := IsThere and not Image.FResource.IsBroken;
    Image.Settle(IsLoaded);
    if IsLoaded then
      Image.Fire('load')
    else
      Image.Fire('error');
  end;
  if IsBlocking then
    Window.RemoveBlocker;
end;

{ The microtask: goes once through all images on the list. The list is taken first, as Update may put new ones there. }
function UpdateTask(const Args: TArguments): TTagged;
var
  List: TImages;
  I: LongInt;
begin
  List := Listed.Obj;
  Listed.Obj := nil;
  if List <> nil then
    for I := 0 to High(List.Items) do
    begin
      List.Items[I].Update;
      { Update has its own reason to wait, if there is something to load }
      List.Items[I].FListedBy.RemoveBlocker;
    end;
  Result := UndefinedValue;
end;

{ --- the element --- }

procedure THTMLImageElement.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FListedBy);
  Visitor.Trace(FResource);
  Visitor.Trace(FPixelsOf);
  for I := 0 to High(FPromises) do
    Visitor.Trace(FPromises[I]);
end;

{ Is it the element picture, in which source elements say what is to be shown? }
function IsPicture(Node: TNode): Boolean;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kPictureTag);
end;

{ Which picture fits depends on the window: how wide it is and which media queries match. }
function THTMLImageElement.FindUrl(out Address: TGURL; out Density: Single; out IsAsked: Boolean): Boolean;
var
  Engine: TStyleEngine;
  Source: TImageSource;
  S: UnicodeString;
begin
  Address := Default(TGURL);
  Engine := LayoutOfWindow(WindowOf(Self)).Engine;
  Source := SourceOfImage(Self, Engine.Settings.ParserContext, Engine.Medium);
  Density := Source.Candidate.Density;
  IsAsked := HasAttribute(kSrcAttr) or HasAttribute(kSrcsetAttr) or IsPicture(ParentNode);
  S := StripLeadingAndTrailingHTMLSpaces(Source.Candidate.Url);
  Result := S <> '';
  if Result then
    Address := CompleteUrl(GetDocument, S);
end;

{ IsKnown: the picture is there already, and only the event is missing. An image that was lazy does not keep the window
  from being loaded. }
procedure THTMLImageElement.PostLoad(const Address: TGURL; Density: Single; IsThere, IsKnown: Boolean);
var
  Task: TLoadTask;
begin
  Task := TLoadTask.Create;
  Task.Image := Self;
  Task.Window := WindowOf(Self);
  Task.Run_ := FRun;
  Task.Address := Address;
  Task.Density := Density;
  Task.IsThere := IsThere;
  Task.IsKnown := IsKnown;
  Task.IsBlocking := not FWasLazy;
  if Task.IsBlocking then
    Task.Window.AddBlocker;
  Task.Window.NoteLoad(Task);
  PostTask(Task);
end;

{ Update the image data, as the standard calls it, up to the point where it waits for a microtask. }
procedure THTMLImageElement.Reconsider;
var
  W: TDOMWindow;
  Saved: TTagged;
  Address: TGURL;
  Density: Single;
  IsThere, IsAsked: Boolean;
  Known: TImageResource;
begin
  W := WindowOf(Self);
  if (W = nil) or not W.IsShown then
    Exit;
  { Any task that is on its way comes too late now. Those that wait for decode are told that this picture will not come.
    }
  Inc(FRun);
  NoteStyleChange(kContentChanged);
  FIsLazy := False;
  FWasLazy := False;
  Settle(False);
  IsThere := FindUrl(Address, Density, IsAsked);
  if IsThere and not HasAttribute(kSrcsetAttr) and not IsPicture(ParentNode) then
  begin
    { one that was shown before is there at once }
    { Only the event comes later. }
    Known := LayoutOfWindow(W).Engine.Images.Find(Address);
    if (Known <> nil) and not Known.IsBroken then
    begin
      FResource := Known;
      FUrl := Address;
      FDensity := Density;
      PostLoad(Address, Density, True, True);
      Exit;
    end;
  end;
  { Until the microtask the old picture is still shown, if there will be a new one. }
  FIsPending := IsThere;
  if not IsThere then
    FResource := nil;
  if FIsListed then
    Exit;
  FIsListed := True;
  { the window does not say that it has loaded before }
  W.AddBlocker;
  FListedBy := W;
  { The first one on the list asks for the microtask, in the page that it belongs to. }
  if Listed.Obj = nil then
  begin
    Listed.Obj := TImages.Create;
    if UpdateId = 0 then
      UpdateId := RegisterBuiltin(UpdateTask);
    Saved := CurrentNativeContext;
    CurrentNativeContext := W.Realm.Context;
    EnqueueMicrotask(NewBuiltinClosure(UpdateId, EmptyString, 0, 0));
    CurrentNativeContext := Saved;
  end;
  SetLength(Listed.Obj.Items, Length(Listed.Obj.Items) + 1);
  Listed.Obj.Items[High(Listed.Obj.Items)] := Self;
end;

{ Looks at the attributes again, as a script may have changed all of them since. }
procedure THTMLImageElement.Update;
var
  W: TDOMWindow;
  Address: TGURL;
  Density: Single;
  IsThere, IsAsked: Boolean;
begin
  FIsListed := False;
  W := WindowOf(Self);
  if (W = nil) or not W.IsShown then
    Exit;
  IsThere := FindUrl(Address, Density, IsAsked);
  if IsThere and not FIsPending then
    { it was there already, and a task will say so }
    Exit;
  { Only an element in the page can come into sight. }
  if IsThere and IsToBeLazy then
  begin
    FIsLazy := True;
    FResource := nil;
    if IsConnected then
      WatchLazily(Self, LazyBegins);
    Exit;
  end;
  { An address, or an error because there is none. }
  if IsThere or IsAsked then
    PostLoad(Address, Density, IsThere, False);
end;

function THTMLImageElement.IsToBeLazy: Boolean;
begin
  Result := EqualIgnoringAsciiCase(GetAttribute(kLoadingAttr).Text, 'lazy') and WindowOf(Self).MayRunScripts;
end;

{ It is nearly seen, or the attribute loading has gone. }
procedure THTMLImageElement.LazyBegins;
var
  Address: TGURL;
  Density: Single;
  IsThere, IsAsked: Boolean;
begin
  if not FIsLazy then
    Exit;
  FIsLazy := False;
  FWasLazy := True;
  StopWatching(Self);
  if WindowOf(Self) = nil then
    Exit;
  IsThere := FindUrl(Address, Density, IsAsked);
  PostLoad(Address, Density, IsThere, False);
end;

{ Also called when it is known that it will not come. }
procedure THTMLImageElement.Settle(IsThere: Boolean);
var
  I: LongInt;
begin
  FIsPending := False;
  { it has another size }
  NoteStyleChange(kContentChanged);
  for I := 0 to High(FPromises) do
    if IsThere then
      FulfillPromise(FPromises[I].Value, UndefinedValue)
    else
      RejectPromise(FPromises[I].Value, NewDOMException(TDOMExceptionCode.kEncodingError,
        'The source image cannot be decoded.'));
  FPromises := nil;
end;

{ These are what the choice of the picture depends on. }
procedure THTMLImageElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kSrcAttr) or (Name = kSrcsetAttr) or (Name = kSizesAttr) or (Name = kCrossoriginAttr) or
    (Name = kReferrerpolicyAttr) and FIsLazy then
    Reconsider
  else if (Name = kLoadingAttr) and FIsLazy and not IsToBeLazy then
    LazyBegins;
end;

{ In a picture other sources count. Elsewhere it makes no difference where it is, unless it waits to be seen. }
procedure THTMLImageElement.InsertedInto(InsertionPoint: TContainerNode);
begin
  inherited InsertedInto(InsertionPoint);
  if (InsertionPoint = ParentNode) and IsPicture(ParentNode) then
    Reconsider
  else if FIsLazy and IsConnected then
    WatchLazily(Self, LazyBegins);
end;

{ Out of a picture, only its own attributes count again. }
procedure THTMLImageElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if FIsLazy then
    StopWatching(Self);
  if IsPicture(InsertionPoint) and (ParentNode = nil) then
    Reconsider;
end;

{ The same address may mean something else there. }
procedure THTMLImageElement.DidMoveToNewDocument(OldDocument: TDocument);
begin
  inherited DidMoveToNewDocument(OldDocument);
  if HasAttribute(kSrcAttr) or HasAttribute(kSrcsetAttr) then
    Reconsider;
end;

{ Also true for one without an address, or with a picture that is broken. }
function THTMLImageElement.IsComplete: Boolean;
begin
  Result := not FIsPending;
end;

{ A canvas with a picture of another origin in it cannot be read by scripts any more, unless crossorigin was set. }
function THTMLImageElement.IsClean: Boolean;
var
  W: TDOMWindow;
begin
  W := WindowOf(Self);
  Result := (FResource = nil) or FUrl.SchemeIs('data') or HasAttribute(kCrossoriginAttr) or (W = nil) or
    (OriginText(FUrl) = W.Origin) or FUrl.SchemeIs('blob');
end;

{ A drawing may have no size of its own. Then it is 300 by 150, or what follows from one side and the ratio. }
procedure THTMLImageElement.GetNaturalSize(out Width, Height: Single);
var
  Sizing: TNaturalSizing;
begin
  Width := 0;
  Height := 0;
  if (FResource = nil) or FResource.IsBroken then
    Exit;
  Sizing := FResource.Sizing;
  Width := 300;
  Height := 150;
  if Sizing.HasWidth then
    Width := Sizing.Width;
  if Sizing.HasHeight then
    Height := Sizing.Height;
  if (Sizing.RatioWidth > 0) and (Sizing.RatioHeight > 0) then
    if not Sizing.HasHeight then
      Height := Width * Sizing.RatioHeight / Sizing.RatioWidth
    else if not Sizing.HasWidth then
      Width := Height * Sizing.RatioWidth / Sizing.RatioHeight;
  { A picture for screens of twice the density is half as large as it has pixels. }
  if FDensity > 0 then
  begin
    Width := Width / FDensity;
    Height := Height / FDensity;
  end;
end;

{ Draws the picture into a bitmap of its own size. }
function PixelsOfResource(Resource: TImageResource; Width, Height: Single): ISkImage;
var
  Image: IImage;
  Size: TSizeF;
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Recorder: TPaintRecorder;
begin
  Result := nil;
  if (Resource = nil) or Resource.IsBroken then
    Exit;
  { of one that moves the first frame, as the standard says }
  Image := Resource.GetImage(TSizeF.Create(Width, Height), 1, True);
  if Image = nil then
    Exit;
  Size := Image.Size;
  { A drawing without a size is as large as the caller wants it. }
  if not Image.HasIntrinsicSize then
    Size := TSizeF.Create(Width, Height);
  { Nothing to draw, or more than there is memory for. }
  if (Size.Width < 1) or (Size.Height < 1) or (Size.Width * Size.Height > 1 shl 28) then
    Exit;
  Bitmap.Allocate(Round(Size.Width), Round(Size.Height));
  Canvas := TSkCanvas.Create(Bitmap.Pixmap);
  { The picture draws itself as it would in a page. }
  Recorder := TPaintRecorder.Create;
  Image.Draw(Recorder, TRectF.Create(0, 0, Bitmap.Pixmap.Width, Bitmap.Pixmap.Height),
    TRectF.Create(0, 0, Size.Width, Size.Height), kSkBlendSrcOver, kFilterNone);
  Recorder.Finish.Playback(Canvas);
  Recorder.Free;
  Canvas.Free;
  Bitmap.Pixmap.IsOpaque := Image.IsOpaque;
  Result := SkMakeImage(Bitmap);
end;

{ Drawn once and kept, as a canvas may ask for them in every frame. }
function THTMLImageElement.Pixels: ISkImage;
var
  Width, Height: Single;
begin
  if (FResource = nil) or FResource.IsBroken then
    Exit(nil);
  if FPixelsOf <> FResource then
  begin
    GetNaturalSize(Width, Height);
    FPixels := PixelsOfResource(FResource, Width * FDensity, Height * FDensity);
    FPixelsOf := FResource;
  end;
  Result := FPixels;
end;

{ --- source --- }

{ All images beside it have to choose again. }
procedure THTMLSourceElement.Tell(Parent: TContainerNode);
var
  Node: TNode;
begin
  if not IsPicture(Parent) then
    Exit;
  Node := Parent.FirstChild;
  while Node <> nil do
  begin
    if Node is THTMLImageElement then
      THTMLImageElement(Node).Reconsider;
    Node := Node.NextSibling;
  end;
end;

procedure THTMLSourceElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kSrcsetAttr) or (Name = kSizesAttr) or (Name = kMediaAttr) or (Name = kTypeAttr) then
    Tell(ParentNode);
end;

{ Media elements also have sources, and hear of them by OnSourceMoved. }
procedure THTMLSourceElement.InsertedInto(InsertionPoint: TContainerNode);
begin
  inherited InsertedInto(InsertionPoint);
  if InsertionPoint <> ParentNode then
    Exit;
  Tell(ParentNode);
  if (ParentNode is TElement) and Assigned(OnSourceMoved) then
    OnSourceMoved(TElement(ParentNode), Self, True);
end;

{ ParentNode is still there if it was taken out together with its parent: then the two stay together. }
procedure THTMLSourceElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if ParentNode <> nil then
    Exit;
  Tell(InsertionPoint);
  if (InsertionPoint is TElement) and Assigned(OnSourceMoved) then
    OnSourceMoved(TElement(InsertionPoint), Self, False);
end;

{ What a page shows of an image. One that is not there yet has an empty picture, so that its text is not shown in its
  place. }
function ImageForLayout(Element: TElement; out Density: Single): TImageResource;
var
  Image: THTMLImageElement;
begin
  Result := nil;
  Density := 1;
  if not (Element is THTMLImageElement) then
    Exit;
  Image := THTMLImageElement(Element);
  Result := Image.FResource;
  if (Result <> nil) and (Image.FDensity > 0) then
    Density := Image.FDensity;
  if (Result = nil) and (Image.FIsPending or Image.FIsListed) then
  begin
    if NotYet.Obj = nil then
      NotYet.Obj := TImageResource.CreateEmpty;
    Result := NotYet.Obj;
  end;
end;

{ --- for scripts --- }

{ The element whose method was called. }
function Image(C: TCall): THTMLImageElement; inline;
begin
  Result := THTMLImageElement(C.This);
end;

{ new Image(width, height) }
procedure NewImage(C: TCall);
var
  E: TElement;
begin
  E := WindowOfRealm(C.Realm).Document.CreateElement(TQualifiedName(kImgTag));
  if C.Has(0) then
    E.SetAttribute(kWidthAttr, TAtomicString.Create(NumberText(C.Int(0))));
  if C.Has(1) then
    E.SetAttribute(kHeightAttr, TAtomicString.Create(NumberText(C.Int(1))));
  C.Return(E);
end;

{ Of what is within its borders. False if it is not shown. }
function ShownSize(E: TElement; out Size: TSizeF): Boolean;
var
  Page: TPageLayout;
  Box: TLayoutObject;
  First: LongInt;
  Fragment: TPhysicalBoxFragment;
begin
  Result := False;
  Page := LaidOut(E);
  if Page = nil then
    Exit;
  Box := LayoutObjectOf(E);
  if Box = nil then
    Exit;
  First := Page.FirstPiece(Box);
  if First < 0 then
    Exit;
  Fragment := Page.Piece(First).Fragment;
  if Fragment = nil then
    Exit;
  Result := True;
  Size := TSizeF.Create((Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right - Fragment.Padding.Left -
    Fragment.Padding.Right).ToFloat, (Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom -
    Fragment.Padding.Top - Fragment.Padding.Bottom).ToFloat);
end;

{ width and height: as it is shown, else as the attribute says, else as the picture itself is. }
function SideOf(I: THTMLImageElement; IsWidth: Boolean): LongInt;
var
  Size: TSizeF;
  Dimension: THTMLDimension;
  Text: UnicodeString;
  Width, Height: Single;
begin
  if ShownSize(I, Size) then
  begin
    if not IsWidth then
      Size.Width := Size.Height;
    Exit(Round(Size.Width));
  end;
  if IsWidth then
    Text := I.GetAttribute(kWidthAttr)
  else
    Text := I.GetAttribute(kHeightAttr);
  if ParseDimensionValue(Text, Dimension) and (Dimension.Kind = THTMLDimensionType.kAbsolute) then
    Exit(Trunc(Dimension.Value));
  I.GetNaturalSize(Width, Height);
  if not IsWidth then
    Width := Height;
  Result := Round(Width);
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(SideOf(Image(C), True)); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(SideOf(Image(C), False)); end;

{ Writing the property writes the attribute. }
procedure SetWidth(C: TCall);
begin
  Image(C).SetAttribute(kWidthAttr, TAtomicString.Create(NumberText(C.Int(0))));
end;

procedure SetHeight(C: TCall);
begin
  Image(C).SetAttribute(kHeightAttr, TAtomicString.Create(NumberText(C.Int(0))));
end;

{ naturalWidth and naturalHeight, in whole pixels. }
procedure GetNatural(C: TCall);
var
  Width, Height: Single;
begin
  Image(C).GetNaturalSize(Width, Height);
  if C.Member.Code = HTMLImageElement_naturalHeight then
    Width := Height;
  C.ReturnInt(Trunc(Width));
end;

procedure GetComplete(C: TCall); begin C.ReturnFlag(Image(C).IsComplete); end;

{ The address that was chosen, also if the picture has not come yet. }
procedure GetCurrentSrc(C: TCall);
var
  Address: TGURL;
  Density: Single;
  IsAsked: Boolean;
begin
  if not Image(C).FUrl.IsEmpty then
    C.ReturnText(UrlText(Image(C).FUrl))
  else if (WindowOf(Image(C)) <> nil) and Image(C).FindUrl(Address, Density, IsAsked) then
    C.ReturnText(UrlText(Address))
  else
    C.ReturnText('');
end;

{ x and y: where it is in the page. }
procedure GetPlace(C: TCall);
var
  Page: TPageLayout;
  Box: TLayoutObject;
  Place: TRectF;
  First: LongInt;
begin
  Page := LaidOut(Image(C));
  Place := TRectF.Create(0, 0, 0, 0);
  Box := nil;
  if Page <> nil then
    Box := LayoutObjectOf(Image(C));
  if Box <> nil then
  begin
    First := Page.FirstPiece(Box);
    if First >= 0 then
    begin
      Place.X := Page.Piece(First).Offset.Left.ToFloat;
      Place.Y := Page.Piece(First).Offset.Top.ToFloat;
    end;
  end;
  if C.Member.Code = HTMLImageElement_y then
    Place.X := Place.Y;
  C.ReturnInt(Trunc(Place.X));
end;

{ image.decode(): a promise that is fulfilled when the picture is ready to be drawn. All are as soon as they are there.
  }
procedure DecodeImage(C: TCall);
var
  I: THTMLImageElement;
  W: TDOMWindow;
  P: TTagged;
begin
  I := Image(C);
  W := WindowOf(I);
  P := NewPromise;
  C.ReturnValue(P);
  if (W <> nil) and W.IsShown and I.FIsPending then
  begin
    SetLength(I.FPromises, Length(I.FPromises) + 1);
    I.FPromises[High(I.FPromises)] := TValueHolder.Create(P);
  end
  else if (W <> nil) and W.IsShown and (I.FResource <> nil) and not I.FResource.IsBroken then
    FulfillPromise(P, UndefinedValue)
  else
    RejectPromise(P, NewDOMException(TDOMExceptionCode.kEncodingError, 'The source image cannot be decoded.'));
end;

{ The style engine asks ImageForLayout which picture an element shows. }
procedure RegisterImageElements;
begin
  HTMLElementClasses[kImgTag] := THTMLImageElement;
  HTMLElementClasses[kSourceTag] := THTMLSourceElement;
  LiveImageOf := ImageForLayout;
  Method(HTMLImageElement_factory, NewImage);
  Attribute(HTMLImageElement_width, GetWidth, SetWidth);
  Attribute(HTMLImageElement_height, GetHeight, SetHeight);
  Getter(HTMLImageElement_naturalWidth, GetNatural);
  Getter(HTMLImageElement_naturalHeight, GetNatural);
  Getter(HTMLImageElement_complete, GetComplete);
  Getter(HTMLImageElement_currentSrc, GetCurrentSrc);
  Getter(HTMLImageElement_x, GetPlace);
  Getter(HTMLImageElement_y, GetPlace);
  Method(HTMLImageElement_decode, DecodeImage);
end;

end.
