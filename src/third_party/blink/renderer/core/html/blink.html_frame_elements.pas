{ blink.html_frame_elements - iframe and frame: a page within a page. After Chromium 150's
  third_party/blink/renderer/core/html/html_frame_element_base.*, html_iframe_element.*, html_frame_owner_element.* and
  html_frame_element.*. Copyright 1999-2009 Lars Knoll, Antti Koivisto, Simon Hausmann, Dirk Mueller, Apple Inc.,
  2009 Ericsson AB, The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here: only the attributes sandbox, loading and referrerpolicy limit what the page within may do. }
unit blink.html_frame_elements;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.atomic_string, blink.qualified_name, blink.dom, blink.html_elements, blink.v8_binding,
  blink.local_frame;

type
  { that may have a page within }
  TFrameOwnerElement = class(THTMLFormAssociatedElement)
  protected
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
  public
    { nil if it has none now }
    Frame: TFrame;
    procedure Trace(Visitor: TVisitor); override;
    { only an object is }
    function IsFormAssociated: Boolean; override;
  end;

  { iframe, and frame in a frameset. Both get a page as soon as they are in one. }
  THTMLFrameElement = class(TFrameOwnerElement)
  private
    { what is asked for once it is nearly seen: with the address as it was when it was said }
    FLazyUrl: TGURL;
    procedure Load(IsFirst: Boolean);
    function IsToBeLazy: Boolean;
    procedure Wait(const Url: TGURL);
    procedure LazyBegins;
  protected
    procedure DidInsertSubtree; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  end;

{ is a page of this address twice around what W shows already? }
function IsWithinItself(W: TDOMWindow; const Url: TGURL): Boolean;
{ for scripts: contentWindow and contentDocument }
procedure FrameWindow(C: TCall);
procedure FrameDocument(C: TCall);
procedure RegisterFrameElements;

implementation

uses
  v8.roots, blink.intersection_observer, blink.string_functions, blink.script_wrappable, blink.idl, blink.reflection,
  blink.dom_methods, blink.embedded_page, blink.fragment_painter, blink.page_layout, blink.paint_artifact,
  cc.paint_op_buffer, gfx.geometry, skia.rect;

{ Only an object belongs to a form. }
function TFrameOwnerElement.IsFormAssociated: Boolean;
begin
  Result := HTMLTag = kObjectTag;
end;

procedure TFrameOwnerElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
end;

{ A page that shows itself in a frame would go on forever. Twice is allowed. }
function IsWithinItself(W: TDOMWindow; const Url: TGURL): Boolean;
var
  F: TFrame;
  Count: LongInt;
begin
  Count := 0;
  { Goes outwards through all pages around. }
  F := W.Frame;
  while F <> nil do
  begin
    if Url.EqualsIgnoringRef(GURL(F.Window.Document.Url)) then
      Inc(Count);
    F := F.Parent;
  end;
  Result := Count > 1;
end;

{ Shows what the attributes say. IsFirst: the frame is new, so it is nothing to go back to. }
procedure THTMLFrameElement.Load(IsFirst: Boolean);
var
  Url: TGURL;
  S: UnicodeString;
  W: TDOMWindow;
  Kind: TNavigationKind;
begin
  W := WindowOf(Self);
  Kind := TNavigationKind.kPush;
  if IsFirst then
    Kind := TNavigationKind.kReplace;
  { The text of the page is in the attribute. That counts more than an address. }
  if HasAttribute(kSrcdocAttr) and (HTMLTag = kIFrameTag) then
  begin
    if IsToBeLazy then
    begin
      Wait(GURL(UnicodeString('about:srcdoc')));
      Exit;
    end;
    Frame.NavigateToText(GetAttribute(kSrcdocAttr), W, Kind);
    Exit;
  end;
  { Without an address, or with one that is of no use, it is an empty page. }
  S := StripLeadingAndTrailingHTMLSpaces(GetAttribute(kSrcAttr));
  Url := GURL(UnicodeString('about:blank'));
  if S <> '' then
  begin
    Url := CompleteUrl(GetDocument, S);
    if not Url.IsValid or IsWithinItself(W, Url) then
      Url := GURL(UnicodeString('about:blank'));
  end;
  { A new frame has an empty page already, so nothing is to be loaded. The event comes at once. }
  if IsFirst and (Frame.Restores = nil) and Url.IsAboutBlank then
  begin
    Frame.Window.Document.Url := UrlText(Url);
    { that is there already }
    Fire('load');
    Exit;
  end;
  { What needs no network can as well be shown now. }
  if Url.SchemeIsHTTPOrHTTPS and IsToBeLazy then
    Wait(Url)
  else
    Frame.Navigate(RequestOf(Self, Url), Kind, W);
end;

{ once is enough }
function THTMLFrameElement.IsToBeLazy: Boolean;
begin
  Result := (HTMLTag = kIFrameTag) and not Frame.IsLate and WindowOf(Self).MayRunScripts and
    EqualIgnoringAsciiCase(GetAttribute(kLoadingAttr).Text, 'lazy');
end;

{ Waits until somebody is about to see it. The margin is how many pixels it may still be away. }
procedure THTMLFrameElement.Wait(const Url: TGURL);
const
  kMargin = 2500;
begin
  { what was to come before does not }
  Frame.StopLoading;
  Frame.IsLazy := True;
  FLazyUrl := Url;
  WatchLazily(Self, LazyBegins, kMargin);
end;

{ It is nearly seen now, or the attribute has gone: loads what has waited. }
procedure THTMLFrameElement.LazyBegins;
begin
  StopWatching(Self);
  if (Frame = nil) or not Frame.IsLazy then
    Exit;
  Frame.IsLate := True;
  if FLazyUrl.IsAboutSrcdoc then
    Frame.NavigateToText(GetAttribute(kSrcdocAttr), WindowOf(Self), TNavigationKind.kReplace)
  else
    Frame.Navigate(RequestOf(Self, FLazyUrl), TNavigationKind.kReplace, WindowOf(Self));
end;

{ The element is in a page now, with all that is in it: it gets a frame. }
procedure THTMLFrameElement.DidInsertSubtree;
var
  W: TDOMWindow;
begin
  inherited DidInsertSubtree;
  W := WindowOf(Self);
  { Not in a document that no window shows. }
  if (Frame <> nil) or not IsConnected or (W = nil) or not W.IsShown or (W.Document <> GetDocument) then
    Exit;
  Frame := TFrame.Create(W.Frame, Self, GetAttribute(kNameAttr), UrlText(BaseUrl(GetDocument)));
  Load(True);
end;

{ The element goes out of the page, and the page in it ends for good, even if the element is put somewhere else. }
procedure TFrameOwnerElement.RemovedFrom(InsertionPoint: TContainerNode);
var
  F: TFrame;
begin
  inherited RemovedFrom(InsertionPoint);
  if (Frame = nil) or IsConnected then
    Exit;
  if Frame.IsLazy then
    StopWatching(Self);
  { Before the page is told of its end, as its scripts may look at this element. }
  F := Frame;
  Frame := nil;
  F.Detach;
end;

{ A change of an address loads another page. }
procedure THTMLFrameElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Frame = nil then
    Exit;
  if (Name = kSandboxAttr) and (HTMLTag = kIFrameTag) then
    { it counts from the next page on }
    Frame.Sandbox := SandboxOf(Self) + WindowOf(Self).Sandbox
  else if (Name = kLoadingAttr) and Frame.IsLazy and not EqualIgnoringAsciiCase(Value.Text, 'lazy') then
    LazyBegins
  else if (Name = kSrcdocAttr) and (HTMLTag = kIFrameTag) then
    Load(False)
  else if (Name = kSrcAttr) and not (HasAttribute(kSrcdocAttr) and (HTMLTag = kIFrameTag)) then
    Load(False);
end;

{ --- drawing --- }

{ Draws the page in a frame as it is now: what its scripts have made of it, and scrolled to where it is. A page that is
  not laid out, as the frame has no size, shows nothing. }
function RecordLiveFrame(Owner: TElement; out Rec: IPaintRecord): Boolean;
var
  Page: TPageLayout;
  Artifact: TPaintArtifact;
  List: TDisplayItemList;
  Size: TSize;
  Recorder: TPaintRecorder;
begin
  Rec := nil;
  Result := (Owner is TFrameOwnerElement) and (TFrameOwnerElement(Owner).Frame <> nil);
  if not Result then
    Exit;
  { the picture of a page in another process is put there by the browser }
  if TFrameOwnerElement(Owner).Frame.IsRemote then
  begin
    Size := SizeOfWindow(TFrameOwnerElement(Owner).Frame.Window);
    if Size.IsEmpty then
      Exit;
    Recorder := TPaintRecorder.Create;
    Recorder.DrawHole(TFrameOwnerElement(Owner).Frame.Id, TSkRect.MakeWH(Size.Width, Size.Height));
    Rec := Recorder.Finish;
    Recorder.Free;
    Exit;
  end;
  Page := LaidOut(TFrameOwnerElement(Owner).Frame.Window.Document);
  if (Page = nil) or (Page.Result_ = nil) or Page.Size.IsEmpty then
    Exit;
  { Where it has no background, the page around it shows through. }
  Page.View.IsTransparent := True;
  List := nil;
  Artifact := TPaintArtifact.Create;
  try
    PaintPage(Page.View, Page.Result_.Box, Page.Engine.Images, Artifact, True);
    List := Artifact.ToDisplayList(Artifact.Trees.Root);
    Rec := List.AsRecord;
  finally
    List.Free;
    Artifact.Free;
  end;
end;

{ --- for scripts --- }

{ contentWindow: also of a page of another origin, which gives away nearly nothing. }
procedure FrameWindow(C: TCall);
begin
  if TFrameOwnerElement(C.This).Frame = nil then
    C.ReturnNull
  else
    C.ReturnValue(TFrameOwnerElement(C.This).Frame.Proxy);
end;

{ contentDocument: only of a page of the same origin. }
procedure FrameDocument(C: TCall);
var
  F: TFrame;
begin
  F := TFrameOwnerElement(C.This).Frame;
  if (F = nil) or IsForeign(C.Realm, F.Window) then
    C.ReturnNull
  else
    C.Return(F.Window.Document);
end;

{ The text as it is written in the attribute. }
procedure GetSrcdoc(C: TCall); begin C.ReturnText(TElement(C.This).GetAttribute(kSrcdocAttr)); end;

procedure SetSrcdoc(C: TCall);
begin
  TElement(C.This).SetAttribute(kSrcdocAttr, TAtomicString.Create(TextOf(C.Args[0]^)));
end;

procedure RegisterFrameElements;
begin
  RecordFrame := RecordLiveFrame;
  HTMLElementClasses[kIFrameTag] := THTMLFrameElement;
  HTMLElementClasses[kFrameTag] := THTMLFrameElement;
  Getter(HTMLIFrameElement_contentWindow, FrameWindow);
  Getter(HTMLIFrameElement_contentDocument, FrameDocument);
  Method(HTMLIFrameElement_getSVGDocument, FrameDocument);
  Getter(HTMLFrameElement_contentWindow, FrameWindow);
  Getter(HTMLFrameElement_contentDocument, FrameDocument);
  Attribute(HTMLIFrameElement_srcdoc, GetSrcdoc, SetSrcdoc);
end;

end.
