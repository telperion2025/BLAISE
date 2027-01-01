{ blink.focus_controller - which element gets what is typed, and who hears when another one does. After Chromium 150's
  core/page/focus_controller.*, and what core/dom/ document.*, element.*, tree_scope.* and core/html/html_element.* have
  for it. Copyright (C) 2006-2010 Apple Inc., 2008 Nokia Corporation and/or its subsidiary(-ies), 1999 Lars Knoll, 1999
  Antti Koivisto and others. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
    }
unit blink.focus_controller;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom, blink.local_frame, blink.v8_binding;

type
  { Why the focus moves. Only by the keyboard does it have to be seen: this is what :focus-visible asks. }
  TFocusKind = (kScript, kMouse, kForward, kBackward);

var
  { the dialog that all others wait for, or nil }
  ModalDialogOf: function(Document: TDocument): TElement;
  { is it shown, so that it can have the focus? Without this function all are }
  IsRendered: function(Element: TElement): Boolean;
  { the element lost the focus, or got it: for change events, and the selection in it }
  FocusLeaves, FocusArrives: procedure(Element: TElement; Kind: TFocusKind);
  { scrolls the page so that the element, or the caret in it, can be seen }
  ShowsFocus: procedure(Element: TElement);

{ a script lets somebody write in it }
function IsEditingHost(Element: TElement): Boolean;
{ whether focus() does something for it }
function IsFocusable(Element: TElement): Boolean;
function TabIndexOf(Element: TElement): LongInt;
{ is it, or one around it, one that takes no part? }
function IsInert(Node: TNode): Boolean;
{ As focus() does. An element that cannot have it may have one in it that can. MayScroll: the page may be scrolled so that
  the element can be seen. After a click it never is }
procedure Focus(Element: TElement; Kind: TFocusKind = TFocusKind.kScript; MayScroll: Boolean = True);
{ nil: none }
procedure SetFocusedElement(Document: TDocument; Element: TElement; Kind: TFocusKind = TFocusKind.kScript;
  MayScroll: Boolean = True);
{ of a document or a shadow tree. nil if it is not in there }
function FocusedElementIn(Root: TNode): TElement;
{ the element in Host, or its shadow tree, that gets the focus for it }
function FocusDelegate(Host: TElement): TElement;
{ what has the attribute autofocus does not get the focus any more }
procedure FinishAutofocus(Document: TDocument);
{ the page that has it }
function FocusedWindow: TDOMWindow;
procedure SetFocusedWindow(Window: TDOMWindow);
{ the next one for the tabulator key; nil if there is none }
function NextByTab(Document: TDocument; From: TNode; IsForward: Boolean): TElement;
procedure RegisterFocus;

implementation

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.string_functions, blink.html_parser_idioms, blink.event,
  blink.dom_window, blink.form_state, blink.idl, blink.reflection, blink.script_wrappable;

type
  { Which page has the focus. In an object of its own so that the collector can see it. }
  TFocused = class(TGarbageCollected)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of the topmost page: who of all pages would like to have the focus }
  TAutofocus = class(TScriptWrappable)
  public
    Elements: array of TElement;
    IsDone: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  { Whoever wanted to know of each frame before this unit did. }
  PreviousBeforeFrame: procedure(Window: TDOMWindow);
  Focused: TPersistent<TFocused>;

procedure TFocused.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

{ --- which ones --- }

{ False if there is no attribute tabindex, or no number in it. }
function HasTabIndex(Element: TElement; out Value: LongInt): Boolean;
begin
  Result := Element.HasAttribute(TQualifiedName(kTabindexAttr)) and
    ParseHTMLInteger(Element.GetAttribute(TQualifiedName(kTabindexAttr)), Value);
end;

{ The outermost element of a part that somebody may write in: it has the attribute itself. }
function IsEditingHost(Element: TElement): Boolean;
var
  S: UnicodeString;
begin
  if not Element.IsHTMLElement or not Element.HasAttribute(TQualifiedName(kContenteditableAttr)) then
    Exit(False);
  S := Element.GetAttribute(TQualifiedName(kContenteditableAttr));
  Result := (S = '') or EqualIgnoringAsciiCase(S, 'true') or EqualIgnoringAsciiCase(S, 'plaintext-only');
end;

{ The one that a click on opens the element details: the first of its children that is a summary. }
function IsMainSummary(Element: TElement): Boolean;
var
  E: TElement;
begin
  if (Element.HTMLTag <> kSummaryTag) or (Element.ParentElement = nil) or
    (Element.ParentElement.HTMLTag <> kDetailsTag) then
    Exit(False);
  E := Element.ParentElement.FirstElementChild;
  while E.HTMLTag <> kSummaryTag do
    E := NextElementSibling(E);
  Result := E = Element;
end;

{ Without an attribute that says so: controls, links, frames, and what somebody may write in. }
function IsFocusableByItself(Element: TElement): Boolean;
begin
  case Element.HTMLTag of
    kInputTag: Result := (GetInputType(Element) <> kHidden) and not IsActuallyDisabled(Element);
    kButtonTag, kSelectTag, kTextareaTag: Result := not IsActuallyDisabled(Element);
    kATag, kAreaTag: Result := Element.HasAttribute(TQualifiedName(kHrefAttr));
    kIFrameTag, kEmbedTag, kObjectTag: Result := Element.HTMLTag <> kObjectTag;
    kSummaryTag: Result := IsMainSummary(Element);
    kAudioTag, kVideoTag: Result := Element.HasAttribute(TQualifiedName(kControlsAttr));
  else
    Result := Element.IsLink;
  end;
  Result := Result or IsEditingHost(Element);
end;

{ Is it, or one around it, one that takes no part? That is so by the attribute inert, or because a modal dialog is open
  and the node is outside of it. }
function IsInert(Node: TNode): Boolean;
var
  N: TNode;
  Modal: TElement;
  IsOutside: Boolean;
begin
  Modal := nil;
  if Assigned(ModalDialogOf) then
    Modal := ModalDialogOf(Node.GetDocument);
  IsOutside := Modal <> nil;
  N := Node;
  while N <> nil do
  begin
    if (N is TElement) and TElement(N).IsHTMLElement and TElement(N).HasAttribute(TQualifiedName(kInertAttr)) then
      Exit(True);
    { it is not inert for what is outside }
    if N = Modal then
      Exit(False);
    { Goes up as one sees it: through slots and out of shadow trees. }
    if (N is TElement) and (TElement(N).AssignedSlot <> nil) then
      N := TElement(N).AssignedSlot
    else
      N := N.ParentOrShadowHost;
  end;
  Result := IsOutside;
end;

{ All that is asked before an element may have the focus. The cheap questions come first, as whether it is shown needs a
  layout. }
function IsFocusable(Element: TElement): Boolean;
var
  Value: LongInt;
begin
  if not Element.IsConnected or IsInert(Element) then
    Exit(False);
  { its content has the focus in its place }
  if (Element.AuthorShadowRoot <> nil) and Element.AuthorShadowRoot.DelegatesFocus then
    Exit(False);
  if (Element.HTMLTag in [kInputTag, kButtonTag, kSelectTag, kTextareaTag]) and IsActuallyDisabled(Element) then
    Exit(False);
  if (Element.HTMLTag = kInputTag) and (GetInputType(Element) = kHidden) then
    Exit(False);
  { A disabled control or a hidden input cannot have it, whatever tabindex says; all others can if they have that. }
  if not HasTabIndex(Element, Value) and not IsFocusableByItself(Element) then
    Exit(False);
  Result := not Assigned(IsRendered) or IsRendered(Element);
end;

{ element.tabIndex: the attribute, or what is usual for the element. }
function TabIndexOf(Element: TElement): LongInt;
begin
  if HasTabIndex(Element, Result) then
    Exit;
  Result := -1;
  case Element.HTMLTag of
    kATag, kAreaTag, kInputTag, kButtonTag, kSelectTag, kTextareaTag, kIFrameTag, kFrameTag, kObjectTag, kEmbedTag:
      Result := 0;
    kSummaryTag:
      if IsMainSummary(Element) then
        Result := 0;
    kAudioTag, kVideoTag:
      if Element.HasAttribute(TQualifiedName(kControlsAttr)) then
        Result := 0;
  else
    if IsEditingHost(Element) or (Element.IsSVGElement and Element.HasLocalName(TAtomicString.Create('a'))) then
      Result := 0;
  end;
end;

{ The element in Host, or in its shadow tree, that gets the focus for it: the first with autofocus, else the first of
  all. }
function FocusDelegate(Host: TElement): TElement;
var
  Root: TNode;
  E, Inner: TElement;
begin
  { Without delegatesFocus a shadow tree does not do so. }
  if Host.AuthorShadowRoot <> nil then
  begin
    if not Host.AuthorShadowRoot.DelegatesFocus then
      Exit(nil);
    Root := Host.AuthorShadowRoot;
  end
  else
    Root := Host;
  E := NextElement(Root, Root);
  while E <> nil do
  begin
    if E.IsHTMLElement and E.HasAttribute(TQualifiedName(kAutofocusAttr)) then
    begin
      if IsFocusable(E) then
        Exit(E);
      if (E.AuthorShadowRoot <> nil) and E.AuthorShadowRoot.DelegatesFocus then
      begin
        Inner := FocusDelegate(E);
        if Inner <> nil then
          Exit(Inner);
      end;
    end;
    E := NextElement(E, Root);
  end;
  E := NextElement(Root, Root);
  while E <> nil do
  begin
    { A dialog skips those that the tabulator does not stop at. }
    if IsFocusable(E) and ((Host.HTMLTag <> kDialogTag) or (TabIndexOf(E) >= 0)) then
      Exit(E);
    { One that gives the focus on itself. }
    if (E.AuthorShadowRoot <> nil) and E.AuthorShadowRoot.DelegatesFocus then
    begin
      Inner := FocusDelegate(E);
      if Inner <> nil then
        Exit(Inner);
    end;
    E := NextElement(E, Root);
  end;
  Result := nil;
end;

{ --- who has it --- }

{ The page that has it. If that is gone, or none ever had it, it is the first page of all. }
function FocusedWindow: TDOMWindow;
begin
  Result := nil;
  if Focused.Obj <> nil then
    Result := Focused.Obj.Window;
  if ((Result = nil) or not Result.IsShown) and (Pages.Obj <> nil) and (Length(Pages.Obj.Frames) > 0) then
    Result := Pages.Obj.Frames[0].Window;
end;

{ Sends one of the events focus, blur, focusin and focusout. Other is where the focus comes from or goes to. }
procedure Tell(Target: TEventTarget; const EventType: UnicodeString; Bubbles, IsComposed: Boolean;
  Other: TElement);
var
  E: TEvent;
begin
  E := TEvent.CreateOf(iFocusEvent, EventType, Bubbles, False, IsComposed);
  E.IsTrusted := True;
  if Target is TNode then
    E.Fields.PutObj('view', TNode(Target).GetDocument.Window);
  E.RelatedTarget := Other;
  Target.DispatchEvent(E);
end;

{ Moves the focus from one page to another. Each keeps its own element, which hears of it, too. }
procedure SetFocusedWindow(Window: TDOMWindow);
var
  Old: TDOMWindow;
  E: TElement;
begin
  Old := FocusedWindow;
  if Old = Window then
    Exit;
  if Focused.Obj = nil then
    Focused.Obj := TFocused.Create;
  Focused.Obj.Window := Window;
  { First the old page: the element in it, and then the window. }
  if (Old <> nil) and Old.IsShown then
  begin
    E := Old.Document.FocusedElement;
    if E <> nil then
    begin
      Tell(E, 'blur', False, True, nil);
      Tell(E, 'focusout', True, True, nil);
    end;
    Tell(Old, 'blur', False, False, nil);
  end;
  { Then the new page, first the window. What listened may have moved the focus on again. }
  if (Window <> nil) and Window.IsShown and (FocusedWindow = Window) then
  begin
    Tell(Window, 'focus', False, False, nil);
    E := Window.Document.FocusedElement;
    if E <> nil then
    begin
      Tell(E, 'focus', False, True, nil);
      Tell(E, 'focusin', True, True, nil);
    end;
  end;
end;

{ The focus goes from one element to another within a document, with all events in the order that Chromium has. Any of
  them can call a script that moves the focus once more: then this one gives up. }
procedure SetFocusedElement(Document: TDocument; Element: TElement; Kind: TFocusKind; MayScroll: Boolean);
var
  Old: TElement;
  W, OldWindow: TDOMWindow;
begin
  W := WindowOf(Document);
  if (W = nil) or not W.IsShown then
    Exit;
  OldWindow := FocusedWindow;
  { An element gets it only if its page does. }
  if (OldWindow <> W) and (Element <> nil) then
  begin
    if (OldWindow <> nil) and (OldWindow.Document.FocusedElement <> nil) then
      SetFocusedElement(OldWindow.Document, nil, Kind);
    SetFocusedWindow(W);
  end;
  Old := Document.FocusedElement;
  if Old = Element then
    Exit;
  case Kind of
    { After a click no ring is drawn, except for fields. After the keyboard one is. A script leaves it as it was. }
    TFocusKind.kMouse: Document.HidesFocus := (Element <> nil) and not IsReadWrite(Element);
    TFocusKind.kForward, TFocusKind.kBackward: Document.HidesFocus := False;
  else
    Document.HidesFocus := Document.HidesFocus and (Element <> nil) and not IsReadWrite(Element);
  end;
  { Nobody has it while the old one hears that it has lost it. }
  Document.FocusedElement := nil;
  if Old <> nil then
  begin
    if Assigned(FocusLeaves) then
      FocusLeaves(Old, Kind);
    { A script gave it to somebody else: the new one does not get it. }
    if Document.FocusedElement <> nil then
      Element := nil;
    Tell(Old, 'blur', False, True, Element);
    if Document.FocusedElement <> nil then
      Element := nil;
    Tell(Old, 'focusout', True, True, Element);
    Tell(Old, 'DOMFocusOut', True, True, Element);
    if Document.FocusedElement <> nil then
      Element := nil;
  end;
  { Asked again now, as the events may have changed that. }
  if (Element = nil) or (Element.GetDocument <> Document) or not IsFocusable(Element) then
    Exit;
  { Now the new one has it, and hears of it. }
  Document.FocusedElement := Element;
  if Assigned(FocusArrives) then
    FocusArrives(Element, Kind);
  if MayScroll and (Kind <> TFocusKind.kMouse) and Assigned(ShowsFocus) then
    ShowsFocus(Element);
  Tell(Element, 'focus', False, True, Old);
  if Document.FocusedElement <> Element then
    Exit;
  Tell(Element, 'focusin', True, True, Old);
  if Document.FocusedElement <> Element then
    Exit;
  Tell(Element, 'DOMFocusIn', True, True, Old);
end;

{ As focus() does. An element that cannot have it may have one in it that can. }
procedure Focus(Element: TElement; Kind: TFocusKind; MayScroll: Boolean);
var
  Other: TElement;
begin
  if not Element.IsConnected or (Element.GetDocument.FocusedElement = Element) then
    Exit;
  if IsFocusable(Element) then
  begin
    SetFocusedElement(Element.GetDocument, Element, Kind, MayScroll);
    Exit;
  end;
  if (Element.AuthorShadowRoot = nil) or not Element.AuthorShadowRoot.DelegatesFocus then
    Exit;
  { it is there already }
  if (Element.GetDocument.FocusedElement <> nil) and Element.ShadowIncludes(Element.GetDocument.FocusedElement) then
    Exit;
  Other := FocusDelegate(Element);
  if Other <> nil then
    Focus(Other, Kind, MayScroll);
end;

{ document.activeElement and shadowRoot.activeElement. Out of a shadow tree one only sees its host. }
function FocusedElementIn(Root: TNode): TElement;
var
  E: TElement;
  W, Outer: TDOMWindow;
  N: TNode;
begin
  E := Root.GetDocument.FocusedElement;
  if E = nil then
  begin
    { In a page within this one? Then it is the element of that frame. }
    W := FocusedWindow;
    Outer := WindowOf(Root);
    while (W <> nil) and (W <> Outer) and (W.Frame <> nil) and (W.Frame.Parent <> nil) do
    begin
      if W.Frame.Parent.Window = Outer then
        E := W.Frame.Owner;
      W := W.Frame.Parent.Window;
    end;
    if E = nil then
      Exit(nil);
  end;
  { Goes up from tree to tree until it is the one that was asked about. }
  N := E;
  while N <> nil do
  begin
    if N.TreeRoot = Root then
      Exit(TElement(N));
    N := N.TreeRoot;
    if not (N is TShadowRoot) then
      Exit(nil);
    N := TShadowRoot(N).Host;
  end;
  Result := nil;
end;

{ --- the tabulator --- }

type
  { An entry in the order of the tabulator. }
  TTabStop = record
    Element: TElement;
    Index: LongInt;
    { it is only where one is, and cannot have the focus }
    IsMark: Boolean;
    { what is within it comes after it, in an order of its own }
    IsScope, IsStop: Boolean;
  end;
  TTabStops = array of TTabStop;

{ The children as a list. }
function NodesIn(Node: TNode): TNodes;
var
  Child: TNode;
begin
  Result := nil;
  Child := Node.FirstChild;
  while Child <> nil do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Child;
    Child := Child.NextSibling;
  end;
end;

{ A tree, a shadow tree and what a slot shows have each an order of their own: those with a number first, in the order
  of these, and then the others as they are in the tree. What is in an inner one all comes at the place of its host.
  From is where the focus is now, which is put into the list even if it cannot have the focus, so that one knows where
  to go on. }
procedure CollectStops(const Roots: TNodes; From: TNode; var List: TTabStops);
var
  Own: TTabStops;
  I, J: LongInt;
  Item: TTabStop;
  Inner: TNodes;

  { One element, if it matters at all. }
  procedure Add(E: TElement; IsScope: Boolean);
  begin
    Item := Default(TTabStop);
    Item.Element := E;
    Item.IsScope := IsScope;
    Item.IsStop := IsFocusable(E) and not ((E.AuthorShadowRoot <> nil) and E.AuthorShadowRoot.DelegatesFocus);
    if Item.IsStop then
      Item.Index := TabIndexOf(E)
    else if IsScope and not HasTabIndex(E, Item.Index) then
      Item.Index := 0;
    { Only a mark for where one is. }
    if (E = From) and not (Item.IsStop and (Item.Index >= 0)) then
    begin
      Item.IsMark := True;
      { what is in one that is left out is left out, too }
      if Item.Index < 0 then
        Item.IsScope := False;
      Item.IsStop := False;
      Item.Index := 0;
    end;
    if not Item.IsStop and not Item.IsScope and not Item.IsMark then
      Exit;
    SetLength(Own, Length(Own) + 1);
    Own[High(Own)] := Item;
  end;

  { All of the tree below N, but not into inner ones. }
  procedure Walk(N: TNode);
  var
    Child: TNode;
    IsScope: Boolean;
  begin
    if N is TElement then
    begin
      IsScope := (TElement(N).AuthorShadowRoot <> nil) or
        (TElement(N).HTMLTag = kSlotTag) and (N.TreeRoot is TShadowRoot);
      Add(TElement(N), IsScope);
      if IsScope then
        Exit;
    end
    else if N = From then
    begin
      SetLength(Own, Length(Own) + 1);
      Own[High(Own)] := Default(TTabStop);
      Own[High(Own)].IsMark := True;
    end;
    if not N.IsContainerNode then
      Exit;
    Child := N.FirstChild;
    while Child <> nil do
    begin
      Walk(Child);
      Child := Child.NextSibling;
    end;
  end;

begin
  Own := nil;
  for I := 0 to High(Roots) do
    Walk(Roots[I]);
  { Sorts by the number. Those with the same one stay in the order of the tree, and those with 0 come last. }
  for I := 1 to High(Own) do
  begin
    J := I;
    Item := Own[I];
    while (J > 0) and (Item.Index > 0) and ((Own[J - 1].Index <= 0) or (Own[J - 1].Index > Item.Index)) do
    begin
      Own[J] := Own[J - 1];
      Dec(J);
    end;
    Own[J] := Item;
  end;
  for I := 0 to High(Own) do
  begin
    { In the whole list, inner ones come at their places. Less than 0 means: not by the tabulator. }
    if Own[I].Index < 0 then
      Continue;
    if Own[I].IsStop or Own[I].IsMark then
    begin
      SetLength(List, Length(List) + 1);
      List[High(List)] := Own[I];
    end;
    if not Own[I].IsScope then
      Continue;
    Inner := nil;
    if Own[I].Element.AuthorShadowRoot <> nil then
      Inner := NodesIn(Own[I].Element.AuthorShadowRoot)
    else
    begin
      { A slot shows what is assigned to it, or its own children if there is nothing. }
      Inner := TSlotElement(Own[I].Element).AssignedNodes(False);
      if Inner = nil then
        Inner := NodesIn(Own[I].Element);
    end;
    CollectStops(Inner, From, List);
  end;
end;

{ The next one for the tabulator key; nil if there is none. Without From it begins at the start, or backwards at the
  end. }
function NextByTab(Document: TDocument; From: TNode; IsForward: Boolean): TElement;
var
  List: TTabStops;
  I, Own, Step: LongInt;
begin
  List := nil;
  CollectStops(NodesIn(Document), From, List);
  Own := -1;
  for I := 0 to High(List) do
    if (From <> nil) and ((List[I].Element = From) or List[I].IsMark) then
      Own := I;
  if IsForward then
    Step := 1
  else
  begin
    Step := -1;
    if Own < 0 then
      Own := Length(List);
  end;
  Inc(Own, Step);
  while (Own >= 0) and (Own <= High(List)) do
  begin
    if List[Own].IsStop then
      Exit(List[Own].Element);
    Inc(Own, Step);
  end;
  Result := nil;
end;

{ --- for scripts --- }

{ element.focus(), perhaps with "preventScroll: true" }
procedure DoFocus(C: TCall);
begin
  Focus(TElement(C.This), TFocusKind.kScript, not (C.Has(0) and C.Args[0].FieldFlag('preventScroll')));
end;

{ element.blur(): only if it has the focus. }
procedure DoBlur(C: TCall);
var
  E: TElement;
begin
  E := TElement(C.This);
  if FocusedElementIn(E.TreeRoot) = E then
    SetFocusedElement(E.GetDocument, nil);
end;

{ If nobody has it, the document says that the body has. }
procedure GetActiveElement(C: TCall);
var
  Root: TNode;
  E: TElement;
begin
  Root := TNode(C.This);
  E := FocusedElementIn(Root);
  if (E = nil) and (Root is TDocument) then
    E := TDocument(Root).Body;
  C.Return(E);
end;

procedure GetTabIndex(C: TCall); begin C.ReturnInt(TabIndexOf(TElement(C.This))); end;
procedure SetTabIndex(C: TCall); begin SetInt(TElement(C.This), kTabindexAttr, C.Int(0)); end;

{ document.hasFocus(): also if a page within this one has it. }
procedure HasFocus(C: TCall);
var
  W, Own: TDOMWindow;
begin
  Own := WindowOf(TNode(C.This));
  C.ReturnFlag(False);
  if Own = nil then
    Exit;
  W := FocusedWindow;
  while W <> nil do
  begin
    if W = Own then
      C.ReturnFlag(True);
    if (W.Frame = nil) or (W.Frame.Parent = nil) then
      Exit;
    W := W.Frame.Parent.Window;
  end;
end;

procedure FocusWindow(C: TCall);
begin
  if TDOMWindow(C.This).IsShown then
    SetFocusedWindow(TDOMWindow(C.This));
end;

{ The element with the focus has been taken out of the page. }
procedure ForgetFocus(Document: TDocument);
begin
  SetFocusedElement(Document, nil);
end;

{ --- autofocus --- }

procedure TAutofocus.Trace(Visitor: TVisitor);
var
  E: TElement;
begin
  inherited Trace(Visitor);
  for E in Elements do
    Visitor.Trace(E);
end;

{ All frames of a page share one list, which the outermost has. }
function AutofocusOf(Window: TDOMWindow): TAutofocus;
begin
  Window := Window.Frame.Top.Window;
  Result := TAutofocus(Window.Parts['autofocus']);
  if Result = nil then
  begin
    Result := TAutofocus.Create;
    Window.Parts['autofocus'] := Result;
  end;
end;

{ Only once in the life of a page does anything get the focus by this attribute. }
procedure FinishAutofocus(Document: TDocument);
var
  Window: TDOMWindow;
begin
  Window := WindowOf(Document);
  if (Window = nil) or not Window.IsShown or (Window.Origin <> Window.Frame.Top.Window.Origin) then
    Exit;
  AutofocusOf(Window).Elements := nil;
  AutofocusOf(Window).IsDone := True;
end;

{ An element with autofocus has come into a page. It gets the focus only before the next frame, when one knows what is
  shown. Frames of another origin may not take the focus in this way. }
procedure AutofocusArrived(Element: TElement);
var
  Window: TDOMWindow;
  F: TFrame;
  List: TAutofocus;
  I: LongInt;
begin
  Window := WindowOf(Element);
  if (Window = nil) or not Window.IsShown or (TSandboxFlag.kScripts in Window.Sandbox) then
    Exit;
  F := Window.Frame;
  while F <> nil do
  begin
    if F.Window.Origin <> Window.Origin then
      Exit;
    F := F.Parent;
  end;
  List := AutofocusOf(Window);
  if List.IsDone then
    Exit;
  { If it was on the list, it goes to the end. }
  for I := High(List.Elements) downto 0 do
    if List.Elements[I] = Element then
      Delete(List.Elements, I, 1);
  Insert(Element, List.Elements, Length(List.Elements));
  RequestFrame(Window.Frame.Top.Window);
end;

{ Before each frame of the outermost page: the first on the list that can have the focus gets it. }
procedure FlushAutofocus(Window: TDOMWindow);
var
  List: TAutofocus;
  E: TElement;
  W: TDOMWindow;
  F: TFrame;
  IsBlocked: Boolean;
begin
  if Assigned(PreviousBeforeFrame) then
    PreviousBeforeFrame(Window);
  if not Window.IsShown or (Window.Frame.Parent <> nil) or (Window.Parts['autofocus'] = nil) then
    Exit;
  List := AutofocusOf(Window);
  if List.IsDone or (List.Elements = nil) then
    Exit;
  { somebody has the focus already, be it in a page within this one; or the address says which place is to be shown }
  if (Window.Document.FocusedElement <> nil) or (Window.Document.CSSTarget <> nil) or (FocusedWindow <> Window) and
    (FocusedWindow <> nil) and (FocusedWindow.Frame <> nil) and (FocusedWindow.Frame.Top.Window = Window) then
  begin
    FinishAutofocus(Window.Document);
    Exit;
  end;
  while List.Elements <> nil do
  begin
    E := List.Elements[0];
    Delete(List.Elements, 0, 1);
    W := WindowOf(E);
    if (W = nil) or not W.IsShown or (W.Frame.Top.Window <> Window) then
      Continue;
    { a page that is to show some place of it keeps the focus there }
    IsBlocked := False;
    F := W.Frame;
    while (F <> nil) and (F.Parent <> nil) do
    begin
      IsBlocked := IsBlocked or (F.Window.Document.CSSTarget <> nil);
      F := F.Parent;
    end;
    if IsBlocked or not (IsFocusable(E) or (FocusDelegate(E) <> nil)) then
      Continue;
    FinishAutofocus(Window.Document);
    Focus(E);
  end;
end;

{ Hangs itself between the frames and whoever was there before. }
procedure RegisterFocus;
begin
  PreviousBeforeFrame := BeforeFrame;
  BeforeFrame := FlushAutofocus;
  DOMHooks.AutofocusArrived := AutofocusArrived;
  FocusGoes := ForgetFocus;
  Method(HTMLOrSVGOrMathMLElement_focus, DoFocus);
  Method(HTMLOrSVGOrMathMLElement_blur, DoBlur);
  Attribute(HTMLOrSVGOrMathMLElement_tabIndex, GetTabIndex, SetTabIndex);
  Getter(DocumentOrShadowRoot_activeElement, GetActiveElement);
  Method(Document_hasFocus, HasFocus);
  Method(Window_focus, FocusWindow);
end;

end.
