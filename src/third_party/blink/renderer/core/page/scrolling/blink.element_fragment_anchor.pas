{ blink.element_fragment_anchor - the part of a page that its address means with what follows #: it is scrolled there
  and gets the focus; and the places to which pages are scrolled again when one comes back to them. After Chromium
  150's third_party/blink/renderer/core/: page/scrolling/element_fragment_anchor.*, dom/tree_scope.cc,
  loader/frame_loader.cc and display_lock/display_lock_utilities.cc. Copyright 1999 Lars Knoll, Antti Koivisto, Dirk
  Mueller, 2004-2012 Apple Inc. and others, 2016-2019 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: a page is scrolled when all of its text has come, and once more when it has all of its
  pictures, not after each change of its layout. }
unit blink.element_fragment_anchor;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom;

{ hidden=until-found and closed details around the node are opened }
procedure RevealAncestors(Node: TNode);
procedure RegisterFragmentAnchors;

implementation

uses
  gfx.geometry, url.gurl, url.url_util, base.strings.string_view, blink.heap, blink.atomic_string,
  blink.string_functions, blink.names, blink.qualified_name, blink.script_wrappable, blink.event, blink.local_frame,
  blink.focus_controller,
  blink.element_geometry, blink.page_layout, blink.scrollable_overflow, blink.session_history;

type
  { while a page is loaded: how far it was scrolled last }
  TAnchor = class(TScriptWrappable)
  public
    Position: TPointF;
  end;

{ --- where it is --- }

function FindByName(Document: TDocument; const Name: UnicodeString): TElement;
var
  E: TElement;
begin
  if Name = '' then
    Exit(nil);
  Result := Document.GetElementById(TAtomicString.Create(Name));
  if Result <> nil then
    Exit;
  E := NextElement(Document, Document);
  while E <> nil do
  begin
    if (E.HTMLTag = kATag) and E.HasAttribute(TQualifiedName(kNameAttr)) then
      if (E.GetAttribute(TQualifiedName(kNameAttr)).Text = Name) or Document.InQuirksMode and
        EqualIgnoringAsciiCase(E.GetAttribute(TQualifiedName(kNameAttr)).Text, Name) then
        Exit(E);
    E := NextElement(E, Document);
  end;
end;

{ the document itself if it is the top. nil if there is nothing of that name }
function FindAnchor(Document: TDocument; const Fragment: UnicodeString): TNode;
var
  Name: UnicodeString;
begin
  Result := FindByName(Document, Fragment);
  if Result <> nil then
    Exit;
  Name := UTF8Decode(DecodeUrlEscapeSequences(SV(UTF8Encode(Fragment)), TDecodeUrlMode.kUtf8));
  Result := FindByName(Document, Name);
  if (Result = nil) and ((Fragment = '') or EqualIgnoringAsciiCase(Name, 'top')) then
    Result := Document;
end;

procedure RevealAncestors(Node: TNode);
var
  E: TElement;
  Inner, Child: TNode;
begin
  Inner := Node;
  if not (Node is TElement) then
    Node := Node.ParentNode;
  while (Node <> nil) and (Node is TElement) do
  begin
    E := TElement(Node);
    Node := E.ParentNode;
    if E.HasAttribute(TQualifiedName(kHiddenAttr)) and
      EqualIgnoringAsciiCase(E.GetAttribute(TQualifiedName(kHiddenAttr)).Text, 'until-found') then
    begin
      E.Fire('beforematch', True);
      E.RemoveAttribute(TQualifiedName(kHiddenAttr));
    end;
    if (E.HTMLTag = kDetailsTag) and not E.HasAttribute(TQualifiedName(kOpenAttr)) and (Inner <> E) then
    begin
      { its summary can be seen in any case }
      Child := NextElement(E, E);
      while (Child <> nil) and ((Child.ParentNode <> E) or (TElement(Child).HTMLTag <> kSummaryTag)) do
        Child := NextElement(TElement(Child), E);
      if (Child = nil) or not Child.Contains(Inner) then
        E.SetAttribute(TQualifiedName(kOpenAttr), TAtomicString.Create(''));
    end;
  end;
end;

{ --- going there --- }

procedure GoToFragment(Window: TDOMWindow; IsAgain: Boolean);
var
  Document: TDocument;
  Url: TGURL;
  Fragment: UnicodeString;
  Node: TNode;
  Target: TElement;
  Anchor: TAnchor;
  I: SizeInt;
begin
  Document := Window.Document;
  Url := GURL(Document.Url);
  Anchor := TAnchor(Window.Parts['anchor']);
  if IsAgain and ((Anchor = nil) or (ScrollPositionOf(Document) <> Anchor.Position)) then
    Exit;
  if not Url.HasRef and (Document.CSSTarget = nil) then
    Exit;
  Fragment := UTF8Decode(Url.Ref);
  I := Pos(':~:', Fragment);
  if I > 0 then
    SetLength(Fragment, I - 1);
  Node := nil;
  if Url.HasRef then
    Node := FindAnchor(Document, Fragment);
  Target := nil;
  if Node is TElement then
    Target := TElement(Node);
  if Target <> Document.CSSTarget then
  begin
    Document.CSSTarget := Target;
    Inc(DOMVersion);
  end;
  if Node = nil then
    Exit;
  if Target = nil then
    ScrollWindowTo(Window, 0, 0)
  else
  begin
    if not IsAgain then
    begin
      RevealAncestors(Target);
      if IsFocusable(Target) then
        Focus(Target)
      else
        SetFocusedElement(Document, nil);
    end;
    if Window.IsShown then
      ScrollIntoView(Target, 'start', 'nearest');
  end;
  if Window.IsLoadDone or not Window.IsShown then
    Exit;
  Anchor := TAnchor.Create;
  Anchor.Position := ScrollPositionOf(Document);
  Window.Parts['anchor'] := Anchor;
end;

{ --- coming back --- }

procedure Save(Window: TDOMWindow; Item: THistoryItem);
var
  P: TPointF;
begin
  P := ScrollPositionOf(Window.Document);
  Item.HasScroll := True;
  Item.ScrollX := P.X;
  Item.ScrollY := P.Y;
end;

procedure Restore(Window: TDOMWindow; Item: THistoryItem);
begin
  ScrollWindowTo(Window, Item.ScrollX, Item.ScrollY);
end;

procedure RegisterFragmentAnchors;
begin
  FragmentChanged := GoToFragment;
  SaveScroll := Save;
  RestoreScroll := Restore;
end;

end.
