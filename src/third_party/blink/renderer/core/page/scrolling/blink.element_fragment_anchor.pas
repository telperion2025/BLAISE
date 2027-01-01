{ blink.element_fragment_anchor - the part of a page that its address means with what follows #: it is scrolled there
  and gets the focus; and the places to which pages are scrolled again when one comes back to them. After Chromium
  150's third_party/blink/renderer/core/: page/scrolling/element_fragment_anchor.*, dom/tree_scope.cc,
  loader/frame_loader.cc and display_lock/display_lock_utilities.cc. Copyright 1999 Lars Knoll, Antti Koivisto, Dirk
  Mueller, 2004-2012 Apple Inc. and others, 2016-2019 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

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

{ The element that a fragment means: one with this id, or else an a element with this name. In quirks mode the case of
  the name does not matter. }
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

{ First the fragment is taken as it stands, then with %XX decoded, as the HTML standard says. "#top" and "#" mean the
  beginning of the page, unless an element has this name. }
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

{ Whoever goes to a place in the page wants to see it. So whatever hides it and may be opened is opened, from the inside
  to the outside. The page hears about it beforehand through "beforematch". }
procedure RevealAncestors(Node: TNode);
var
  E: TElement;
  Inner, Child: TNode;
begin
  { Inner is the place itself. It only needs its details element opened if it is not in the summary, which is always
    visible. }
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

{ Called when the fragment of the address has changed, and while the page is loading again and again (IsAgain), because
  pictures and styles that come in later push the place away. As soon as the user has scrolled, the page is left alone.
  }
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
  { Somebody has scrolled since the last time, or there was no place to go to in the first place. }
  if IsAgain and ((Anchor = nil) or (ScrollPositionOf(Document) <> Anchor.Position)) then
    Exit;
  if not Url.HasRef and (Document.CSSTarget = nil) then
    Exit;
  Fragment := UTF8Decode(Url.Ref);
  { What comes after :~: is for the browser only (texts to be highlighted) and not a part of the name. }
  I := Pos(':~:', Fragment);
  if I > 0 then
    SetLength(Fragment, I - 1);
  Node := nil;
  if Url.HasRef then
    Node := FindAnchor(Document, Fragment);
  Target := nil;
  if Node is TElement then
    Target := TElement(Node);
  { The element that :target finds has changed, so styles must be looked at again. }
  Document.CSSTarget := Target;
  if Node = nil then
    Exit;
  if Target = nil then
    ScrollWindowTo(Window, 0, 0, Window.IsLoadDone)
  else
  begin
    if not IsAgain then
    begin
      RevealAncestors(Target);
      { The next press of Tab should go on from here. }
      if IsFocusable(Target) then
        Focus(Target, TFocusKind.kScript, False)
      else
        SetFocusedElement(Document, nil);
    end;
    { a page that is still being read is there at once }
    if Window.IsShown then
      if Window.IsLoadDone then
        ScrollIntoView(Target, 'start', 'nearest', TScrollWay.kAsStyled)
      else
        ScrollIntoView(Target, 'start', 'nearest');
  end;
  { Once everything is loaded the place does not move any more, and nothing needs to be remembered. }
  if Window.IsLoadDone or not Window.IsShown then
    Exit;
  Anchor := TAnchor.Create;
  Anchor.Position := ScrollPositionOf(Document);
  Window.Parts['anchor'] := Anchor;
end;

{ --- coming back --- }

{ Going back to a page should show the part that was seen last: the position is kept with the entry of the history. }
procedure Save(Window: TDOMWindow; Item: THistoryItem);
var
  P: TPointF;
begin
  P := ScrollPositionOf(Window.Document);
  Item.HasScroll := True;
  Item.ScrollX := P.X;
  Item.ScrollY := P.Y;
end;

{ The counterpart of Save, called once the page is laid out again. }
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
