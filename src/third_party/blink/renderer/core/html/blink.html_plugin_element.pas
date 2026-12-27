{ blink.html_plugin_element - object and embed: a picture or a page within a page, or what is written between the tags
  of an object that can show neither. After Chromium 150's third_party/blink/renderer/core/html/html_plugin_element.*,
  html_object_element.* and html_embed_element.*. Copyright 1999-2001 Lars Knoll, Antti Koivisto, Stefan Schimanski,
  2004-2012 Apple Inc., 2007 Trolltech ASA, The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL
  2 or later, see licences/lgpl-2.txt.

  What is different here: there are no plugins. An element that is not drawn when its turn comes gets nothing, even if
  it is drawn later. }
unit blink.html_plugin_element;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.atomic_string, blink.qualified_name, blink.dom, blink.html_frame_elements;

type
  THTMLPluginElement = class(TFrameOwnerElement)
  private
    FIsPlanned, FIsFallback: Boolean;
    procedure Plan;
    procedure Update;
    procedure Show;
    procedure Leave;
    procedure FallBack(HasFailed: Boolean);
    function IsToShow: Boolean;
  protected
    procedure DidInsertSubtree; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { an object that shows what is between its tags }
    property IsFallback: Boolean read FIsFallback;
  end;

procedure RegisterPluginElements;

implementation

uses
  url.gurl, blink.string_functions, blink.v8_binding, blink.idl, blink.event_loop, blink.fetcher, blink.local_frame,
  blink.reflection, blink.embedded_content, blink.computed_style, blink.style_engine,
  blink.page_layout, blink.image_resource;

procedure THTMLPluginElement.Plan;
begin
  if FIsPlanned or not IsConnected or (WindowOf(Self) = nil) or not WindowOf(Self).IsShown then
    Exit;
  FIsPlanned := True;
  WindowOf(Self).AddBlocker;
  PostMethod(Self, Update);
end;

procedure THTMLPluginElement.Update;
var
  W: TDOMWindow;
begin
  W := WindowOf(Self);
  FIsPlanned := False;
  if IsConnected and W.IsShown then
    Show;
  W.RemoveBlocker;
end;

{ it is drawn, and not only there for browsers that cannot show what is around it }
function THTMLPluginElement.IsToShow: Boolean;
var
  Node: TNode;
begin
  Styled(Self);
  Node := ParentNode;
  while Node <> nil do
  begin
    if (Node is THTMLPluginElement) and not THTMLPluginElement(Node).IsFallback or (Node is TElement) and
      (TElement(Node).HTMLTag in [kVideoTag, kAudioTag]) then
      Exit(False);
    if (Node is TElement) and (StyleOf(TElement(Node)) <> nil) and
      (StyleOf(TElement(Node)).Display = TDisplay.kNone) then
      Exit(False);
    Node := Node.ParentNode;
  end;
  Result := (StyleOf(Self) <> nil) and (StyleOf(Self).Display <> TDisplay.kNone);
end;

procedure THTMLPluginElement.Leave;
var
  F: TFrame;
begin
  F := Frame;
  Frame := nil;
  if F <> nil then
    F.Detach;
end;

{ HasFailed: there was something to show }
procedure THTMLPluginElement.FallBack(HasFailed: Boolean);
var
  E: TElement;
begin
  Leave;
  if HTMLTag <> kObjectTag then
    Exit;
  if HasFailed then
    Fire('error');
  if FIsFallback then
    Exit;
  FIsFallback := True;
  Inc(DOMVersion);
  E := NextElement(Self, Self);
  while E <> nil do
  begin
    if E is THTMLPluginElement then
      THTMLPluginElement(E).Plan;
    E := NextElement(E, Self);
  end;
end;

procedure THTMLPluginElement.Show;
var
  W: TDOMWindow;
  Text, MimeType: UnicodeString;
  Url: TGURL;
  Kind: TNavigationKind;
begin
  if not IsToShow then
    Exit;
  W := WindowOf(Self);
  Text := EmbeddedUrl(Self);
  if (Text = '') or (HTMLTag = kObjectTag) and (GetAttribute(TQualifiedName(kClassidAttr)).Text <> '') then
  begin
    FallBack(Text <> '');
    Exit;
  end;
  Url := CompleteUrl(GetDocument, Text);
  if Url.SchemeIs('javascript') then
    Exit;
  if not Url.IsValid or Url.SchemeIsFile and not GURL(GetDocument.Url).SchemeIsFile or IsWithinItself(W, Url) then
  begin
    FallBack(True);
    Exit;
  end;
  MimeType := MimeTypeOf(GetAttribute(TQualifiedName(kTypeAttr)).Text);
  if MimeType = '' then
    MimeType := MimeTypeOfUrl(UrlText(Url));
  if IsImageMimeType(MimeType) and (MimeType <> 'image/svg+xml') then
  begin
    Leave;
    if LayoutOfWindow(W).Engine.Images.Load(Url).IsBroken then
    begin
      FallBack(True);
      if HTMLTag = kEmbedTag then
        Fire('error');
      Exit;
    end;
    FIsFallback := False;
    Inc(DOMVersion);
    Fire('load');
    Exit;
  end;
  if (MimeType <> '') and (MimeType <> 'image/svg+xml') and not IsFrameMimeType(MimeType) then
  begin
    FallBack(True);
    Exit;
  end;
  FIsFallback := False;
  Kind := TNavigationKind.kPush;
  if Frame = nil then
  begin
    Kind := TNavigationKind.kReplace;
    Frame := TFrame.Create(W.Frame, Self, GetAttribute(TQualifiedName(kNameAttr)), UrlText(BaseUrl(GetDocument)));
  end;
  Frame.Navigate(RequestOf(Self, Url), Kind, W);
end;

procedure THTMLPluginElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  FIsFallback := False;
  Plan;
end;

procedure THTMLPluginElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if HTMLTag = kEmbedTag then
  begin
    if (Name = kSrcAttr) or (Name = kTypeAttr) then
      Plan;
  end
  else if (Name = kDataAttr) or (Name = kClassidAttr) or (Name = kTypeAttr) and not HasAttribute(kDataAttr) then
    Plan;
end;

function Refuse(Frame: TFrame; IsGood: Boolean): Boolean;
begin
  Result := not IsGood and (Frame.Owner is THTMLPluginElement) and (Frame.Owner.HTMLTag = kObjectTag);
  if Result then
    THTMLPluginElement(Frame.Owner).FallBack(True);
end;

procedure RegisterPluginElements;
begin
  HTMLElementClasses[kObjectTag] := THTMLPluginElement;
  HTMLElementClasses[kEmbedTag] := THTMLPluginElement;
  RefuseAnswer := Refuse;
  Getter(HTMLObjectElement_contentWindow, FrameWindow);
  Getter(HTMLObjectElement_contentDocument, FrameDocument);
  Method(HTMLObjectElement_getSVGDocument, FrameDocument);
  Method(HTMLEmbedElement_getSVGDocument, FrameDocument);
end;

end.
