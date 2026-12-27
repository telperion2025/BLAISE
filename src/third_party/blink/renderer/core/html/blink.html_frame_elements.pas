{ blink.html_frame_elements - iframe and frame: a page within a page. After Chromium 150's
  third_party/blink/renderer/core/html/html_frame_element_base.*, html_iframe_element.*, html_frame_owner_element.* and
  html_frame_element.*. Copyright 1999-2009 Lars Knoll, Antti Koivisto, Simon Hausmann, Dirk Mueller, Apple Inc.,
  2009 Ericsson AB, The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here: sandbox and lazy loading count for nothing yet. }
unit blink.html_frame_elements;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.dom, blink.local_frame;

type
  THTMLFrameElement = class(THTMLElement)
  private
    procedure Load(IsFirst: Boolean);
  protected
    procedure DidInsertSubtree; override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { nil if it is not in a page that is shown }
    Frame: TFrame;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure RegisterFrameElements;

implementation

uses
  url.gurl, v8.roots, blink.string_functions, blink.v8_binding, blink.script_wrappable, blink.idl, blink.reflection,
  blink.dom_methods;

procedure THTMLFrameElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
end;

{ is a page of this address around this one already? }
function IsWithinItself(Frame: TFrame; const Url: TGURL): Boolean;
var
  F: TFrame;
  Count: LongInt;
begin
  Count := 0;
  F := Frame.Parent;
  while F <> nil do
  begin
    if Url.EqualsIgnoringRef(GURL(F.Window.Document.Url)) then
      Inc(Count);
    F := F.Parent;
  end;
  Result := Count > 1;
end;

procedure THTMLFrameElement.Load(IsFirst: Boolean);
var
  Url: TGURL;
  S: UnicodeString;
  W: TDOMWindow;
begin
  W := WindowOf(Self);
  if HasAttribute(kSrcdocAttr) and (HTMLTag = kIFrameTag) then
  begin
    Frame.NavigateToText(GetAttribute(kSrcdocAttr), W);
    Exit;
  end;
  S := StripLeadingAndTrailingHTMLSpaces(GetAttribute(kSrcAttr));
  Url := GURL(UnicodeString('about:blank'));
  if S <> '' then
  begin
    Url := CompleteUrl(GetDocument, S);
    if not Url.IsValid or IsWithinItself(Frame, Url) then
      Url := GURL(UnicodeString('about:blank'));
  end;
  if IsFirst and Url.IsAboutBlank and not Url.HasRef and not Url.HasQuery then
  begin
    { that is there already }
    Fire('load');
    Exit;
  end;
  Frame.Navigate(RequestOf(Self, Url), TNavigationKind.kReplace, W);
end;

procedure THTMLFrameElement.DidInsertSubtree;
var
  W: TDOMWindow;
begin
  inherited DidInsertSubtree;
  W := WindowOf(Self);
  if (Frame <> nil) or not IsConnected or (W = nil) or not W.IsShown or (W.Document <> GetDocument) then
    Exit;
  Frame := TFrame.Create(W.Frame, Self, GetAttribute(kNameAttr), UrlText(BaseUrl(GetDocument)));
  Load(True);
end;

procedure THTMLFrameElement.RemovedFrom(InsertionPoint: TContainerNode);
var
  F: TFrame;
begin
  inherited RemovedFrom(InsertionPoint);
  if (Frame = nil) or IsConnected then
    Exit;
  F := Frame;
  Frame := nil;
  F.Detach;
end;

procedure THTMLFrameElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Frame = nil then
    Exit;
  if Name = kNameAttr then
    Frame.Name := Value
  else if (Name = kSrcdocAttr) and (HTMLTag = kIFrameTag) then
    Load(False)
  else if (Name = kSrcAttr) and not IsNull and not (HasAttribute(kSrcdocAttr) and (HTMLTag = kIFrameTag)) then
    Load(False);
end;

{ --- for scripts --- }

procedure FrameWindow(C: TCall);
begin
  if THTMLFrameElement(C.This).Frame = nil then
    C.ReturnNull
  else
    C.ReturnValue(THTMLFrameElement(C.This).Frame.Proxy);
end;

procedure FrameDocument(C: TCall);
var
  F: TFrame;
begin
  F := THTMLFrameElement(C.This).Frame;
  if (F = nil) or (F.Window.Origin <> WindowOfRealm(CallerRealm).Origin) or (F.Window.Origin = 'null') then
    C.ReturnNull
  else
    C.Return(F.Window.Document);
end;

procedure GetSrcdoc(C: TCall); begin C.ReturnText(TElement(C.This).GetAttribute(kSrcdocAttr)); end;

procedure SetSrcdoc(C: TCall);
begin
  TElement(C.This).SetAttribute(kSrcdocAttr, TAtomicString.Create(TextOf(C.Args[0]^)));
end;

procedure RegisterFrameElements;
begin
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
