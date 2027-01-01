{ blink.dom_methods - what scripts can do with nodes: the methods of Node, Element, Attr, CharacterData, Document,
  DOMImplementation, ShadowRoot and their mixins. After core/dom/node.*, element.*, document.*, dom_implementation.*,
  parent_node.*, child_node.*, character_data.* and shadow_root.* and core/xml/dom_parser.* of Blink, Chromium
  150.0.7871.323. Copyright (C) 1999-2001 Lars Knoll, 1999 Antti Koivisto, 2001 Peter Kelly, 2001 Dirk Mueller,
  2003-2014 Apple Inc., 2008-2012 Google Inc., 2015 The Chromium Authors and others. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.dom_methods;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.qualified_name, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  { document.implementation, which makes other documents. }
  TDOMImplementation = class(TScriptWrappable)
  public
    Document: TDocument;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { Turns texts into documents. It has nothing of its own; the class only gives scripts something to call. }
  TDOMParser = class(TScriptWrappable)
  public
    function IdlInterface: LongInt; override;
  end;

  { of TrustedHTML, TrustedScript or TrustedScriptURL }
  TTrustedText = class(TScriptWrappable)
  private
    FInterface: LongInt;
  public
    Text: UnicodeString;
    constructor Create(AInterface: LongInt; const AText: UnicodeString);
    function IdlInterface: LongInt; override;
  end;

  { Turns nodes into texts, by the rules of XML. }
  TXMLSerializer = class(TScriptWrappable)
  public
    function IdlInterface: LongInt; override;
  end;

{ how text in an element becomes nodes. nil if it threw. RunsScripts: those in it may run once they are in the page }
function ParseFragment(C: TCall; const Text: UnicodeString; Context: TElement; RunsScripts: Boolean;
  ReadsShadowRoots: Boolean = False): TDocumentFragment;
{ Text as a page of its own, that no window shows }
function ParsePage(Realm: TRealm; const Text, ContentType: UnicodeString; ReadsShadowRoots: Boolean = False):
  TDocument;
{ without a window. It has the same realm as Like }
function NewDocument(Like: TDocument; Interface_: LongInt; const ContentType: UnicodeString): TDocument;
{ text, or what a trusted type has }
function TextOf(const V: TIdlValue): UnicodeString;
{ several nodes and strings as one node }
function NodesOf(C: TCall; Document: TDocument): TNode;
{ A live list of all elements that Test finds in the document, such as document.links. Part is the name under which the
  document keeps it. }
function DocumentList(C: TCall; const Part: UnicodeString; Interface_: LongInt; Test: Pointer): TScriptWrappable;
{ Why this element cannot have a shadow tree; '' if it can. }
function WhyNoShadow(E: TElement): UnicodeString;
procedure RegisterDOMMethods;

var
  { of elements: a script that was read as part of a fragment will not run }
  MarkScripts: procedure(Fragment: TContainerNode; RunsScripts: Boolean);
  { what goes now comes back at once: moveBefore() }
  MoveNode: procedure(Begins: Boolean);

implementation

uses
  v8.objects, blink.atomic_string, blink.string_functions, blink.idl, blink.names, blink.attribute,
  blink.event, blink.node_list, blink.range, blink.markup, blink.reflection, blink.custom_element, blink.html_elements,
  blink.html_document_parser, blink.xml_document_parser, blink.css_selector, blink.selector_query, blink.local_frame;

procedure TDOMImplementation.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Document);
end;

function TDOMImplementation.IdlInterface: LongInt;
begin
  Result := iDOMImplementation;
end;

function TDOMParser.IdlInterface: LongInt;
begin
  Result := iDOMParser;
end;

constructor TTrustedText.Create(AInterface: LongInt; const AText: UnicodeString);
begin
  FInterface := AInterface;
  Text := AText;
end;

function TTrustedText.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

function TXMLSerializer.IdlInterface: LongInt;
begin
  Result := iXMLSerializer;
end;

{ Members such as innerHTML take a text or an object of a trusted type. }
function TextOf(const V: TIdlValue): UnicodeString;
begin
  if V.IsNull then
    Exit('');
  if (V.Kind = TIdlKind.kInterface) and (V.Obj is TTrustedText) then
    Result := TTrustedText(V.Obj).Text
  else
    Result := V.Text;
end;

function Atom(const S: UnicodeString): TAtomicString; inline;
begin
  Result := TAtomicString.Create(S);
end;

{ --- Node --- }

procedure GetNodeType(C: TCall); begin C.ReturnInt(Ord(TNode(C.This).GetNodeType)); end;
procedure GetNodeName(C: TCall); begin C.ReturnText(TNode(C.This).NodeName); end;
{ The address that others in this document are relative to. }
procedure GetBaseURI(C: TCall); begin C.ReturnText(UrlText(BaseUrl(TNode(C.This).GetDocument))); end;
procedure GetIsConnected(C: TCall); begin C.ReturnFlag(TNode(C.This).IsConnected); end;
procedure GetParentNode(C: TCall); begin C.Return(TNode(C.This).ParentNode); end;
procedure GetParentElement(C: TCall); begin C.Return(TNode(C.This).ParentElement); end;
procedure GetChildNodes(C: TCall); begin C.Return(ChildNodesOf(TNode(C.This))); end;
procedure GetFirstChild(C: TCall); begin C.Return(TNode(C.This).FirstChild); end;
procedure GetLastChild(C: TCall); begin C.Return(TNode(C.This).LastChild); end;
procedure GetPreviousSibling(C: TCall); begin C.Return(TNode(C.This).PreviousSibling); end;
procedure GetNextSibling(C: TCall); begin C.Return(TNode(C.This).NextSibling); end;
procedure HasChildNodes(C: TCall); begin C.ReturnFlag(TNode(C.This).FirstChild <> nil); end;
{ Do two nodes have the same content? isSameNode instead asks whether they are the same node. }
procedure IsEqual(C: TCall); begin C.ReturnFlag(not C.IsNull(0) and TNode(C.This).IsEqualNode(TNode(C.Obj(0)))); end;
procedure IsSame(C: TCall); begin C.ReturnFlag(C.This = C.Obj(0)); end;
procedure ContainsNode(C: TCall); begin C.ReturnFlag(not C.IsNull(0) and TNode(C.This).Contains(TNode(C.Obj(0)))); end;
{ compareDocumentPosition gives a sum of flags: before, behind, around, within, or in another tree. }
procedure Compare(C: TCall); begin C.ReturnInt(TNode(C.This).ComparePosition(TNode(C.Obj(0)))); end;

{ null for a document itself. }
procedure GetOwnerDocument(C: TCall);
begin
  if C.This is TDocument then
    C.ReturnNull
  else
    C.Return(TNode(C.This).GetDocument);
end;

{ The topmost node of the tree. With composed it goes through shadow trees up to the page. }
procedure GetRootNode(C: TCall);
begin
  if C.Args[0].FieldFlag('composed') then
    C.Return(TNode(C.This).ShadowIncludingRoot)
  else
    C.Return(TNode(C.This).TreeRoot);
end;

{ Only texts, comments, instructions and attributes have a value; for all others nodeValue is null, and setting it does
  nothing. }
function HasValue(Node: TNode): Boolean; inline;
begin
  Result := (Node is TCharacterData) or (Node is TAttr);
end;

procedure SetValue(Node: TNode; const Text: UnicodeString);
begin
  if Node is TCharacterData then
    TCharacterData(Node).ReplaceData(0, TCharacterData(Node).Length, Text)
  else if Node is TAttr then
    TAttr(Node).Value := Text;
end;

procedure GetNodeValue(C: TCall);
begin
  C.ReturnTextOrNull(TNode(C.This).NodeValue, not HasValue(TNode(C.This)));
end;

procedure SetNodeValue(C: TCall);
begin
  SetValue(TNode(C.This), C.Text(0));
end;

{ null for a document and a doctype, and otherwise all text below the node. }
procedure GetTextContent(C: TCall);
var
  Node: TNode;
begin
  Node := TNode(C.This);
  if (Node is TDocument) or (Node is TDocumentType) then
    C.ReturnNull
  else if HasValue(Node) then
    C.ReturnText(Node.NodeValue)
  else
    C.ReturnText(Node.TextContent);
end;

{ Replaces all children by one text. }
procedure SetTextContent(C: TCall);
var
  Node: TNode;
begin
  Node := TNode(C.This);
  if HasValue(Node) then
    SetValue(Node, TextOf(C.Args[0]^))
  else if (Node is TElement) or (Node is TDocumentFragment) then
    TContainerNode(Node).SetTextContent(TextOf(C.Args[0]^));
end;

{ Can this node have children at all? A text cannot. }
function CheckContainer(C: TCall): Boolean;
begin
  Result := C.This is TContainerNode;
  if not Result then
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'This node type does not support this method.');
end;

{ Is Child really a child of this node? nil is fine, too. }
function CheckChild(C: TCall; Child: TNode; const What: UnicodeString): Boolean;
begin
  Result := (Child = nil) or (Child.ParentNode = C.This);
  if not Result then
    C.Throw(TDOMExceptionCode.kNotFoundError, 'The node ' + What + ' is not a child of this node.');
end;

{ The four old methods give back the node that was put in or taken out. }
procedure AppendChild(C: TCall);
begin
  if CheckContainer(C) and InsertChecked(C, TContainerNode(C.This), TNode(C.Obj(0)), nil) then
    C.Return(C.Obj(0));
end;

procedure InsertBefore(C: TCall);
begin
  if CheckContainer(C) and InsertChecked(C, TContainerNode(C.This), TNode(C.Obj(0)), TNode(C.Obj(1))) then
    C.Return(C.Obj(0));
end;

{ RemoveTold also tells mutation observers and custom elements, which RemoveChild within the parser does not need. }
procedure RemoveChild(C: TCall);
begin
  if (C.This is TContainerNode) and CheckChild(C, TNode(C.Obj(0)), 'to be removed') then
  begin
    TContainerNode(C.This).RemoveTold(TNode(C.Obj(0)));
    C.Return(C.Obj(0));
  end
  else if not (C.This is TContainerNode) then
    C.Throw(TDOMExceptionCode.kNotFoundError, 'This node type does not support this method.');
end;

{ Checks what the standard wants to be checked, and puts New in the place of Old. }
procedure ReplaceIn(C: TCall; Parent: TContainerNode; New, Old: TNode);
var
  Error: TInsertionError;
begin
  if not Parent.CheckInsertion(New, Old, Old, Error) then
    C.Throw(Error.Code, Error.Message)
  else
    Parent.Replace(Old, New);
end;

{ Gives back the old node, not the new one. }
procedure ReplaceChild(C: TCall);
begin
  if CheckContainer(C) then
  begin
    ReplaceIn(C, TContainerNode(C.This), TNode(C.Obj(0)), TNode(C.Obj(1)));
    if not C.HasThrown then
      C.Return(C.Obj(1));
  end;
end;

{ Joins texts that stand next to each other, and removes empty ones. }
procedure Normalize(C: TCall);
begin
  if C.This is TContainerNode then
    TContainerNode(C.This).Normalize;
end;

{ Copies of custom elements are plain at first. Here they become what the class of the script makes of them, now that
  the whole copy is there. }
procedure UpgradeCopy(Copy_: TNode);
var
  Node: TNode;
begin
  Node := Copy_;
  while Node <> nil do
  begin
    if (Node is TElement) and (TElement(Node).CustomState = kUndefinedElement) then
      TryToUpgrade(TElement(Node));
    Node := NextNodeInShadow(Node, Copy_);
  end;
end;

{ Copies the node, with everything in it if the argument says so. Listeners are not copied. }
procedure CloneNode(C: TCall);
var
  Made: TNode;
begin
  if C.This is TShadowRoot then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'ShadowRoot nodes are not clonable.');
    Exit;
  end;
  Made := TNode(C.This).CloneNode(C.Flag(0));
  UpgradeCopy(Made);
  C.Return(Made);
end;

{ --- namespaces of a node --- }

{ The element where the search for a namespace begins. }
function NamespaceElement(Node: TNode): TElement;
begin
  if Node is TElement then
    Result := TElement(Node)
  else if Node is TDocument then
    Result := TDocument(Node).DocumentElement
  else if Node is TAttr then
    Result := TAttr(Node).Element
  else if (Node is TDocumentType) or (Node is TDocumentFragment) then
    Result := nil
  else
    Result := Node.ParentElement;
end;

{ What a prefix stands for at this element: the element and all those around it are asked, first for their own prefix
  and then for attributes xmlns. '' if nobody knows it. }
function FindNamespace(Element: TElement; const Prefix: UnicodeString): UnicodeString;
var
  I: LongInt;
  A: TAttribute;
begin
  Result := '';
  if Prefix = 'xml' then
    Exit(kXMLNamespaceURI);
  if Prefix = 'xmlns' then
    Exit(kXMLNSNamespaceURI);
  while Element <> nil do
  begin
    if not Element.NamespaceURI.IsEmpty and (Element.Prefix.Text = Prefix) then
      Exit(Element.NamespaceURI);
    for I := 0 to Element.AttributeList^.Size - 1 do
    begin
      A := Element.Attributes[I];
      if A.NamespaceURI = kXMLNSNamespaceURI then
        if ((A.Prefix = XMLNSAtom) and (A.LocalName.Text = Prefix)) or (A.Prefix.IsEmpty and
          (A.LocalName = XMLNSAtom) and (Prefix = '')) then
          Exit(A.Value);
    end;
    Element := Element.ParentElement;
  end;
end;

{ Argument 0 as a text, '' if it is null. }
function NullableText(C: TCall): UnicodeString;
begin
  if C.IsNull(0) then
    Result := ''
  else
    Result := C.Text(0);
end;

procedure LookupNamespaceURI(C: TCall);
var
  Found: UnicodeString;
  Element: TElement;
begin
  Element := NamespaceElement(TNode(C.This));
  if Element = nil then
    C.ReturnNull
  else
  begin
    Found := FindNamespace(Element, NullableText(C));
    C.ReturnTextOrNull(Found, Found = '');
  end;
end;

procedure IsDefaultNamespace(C: TCall);
begin
  if NamespaceElement(TNode(C.This)) = nil then
    C.ReturnFlag(NullableText(C) = '')
  else
    C.ReturnFlag(FindNamespace(NamespaceElement(TNode(C.This)), '') = NullableText(C));
end;

{ The other way round: a prefix for a namespace. }
procedure LookupPrefix(C: TCall);
var
  Element: TElement;
  I: LongInt;
  A: TAttribute;
begin
  C.ReturnNull;
  Element := NamespaceElement(TNode(C.This));
  if NullableText(C) = '' then
    Exit;
  while Element <> nil do
  begin
    if (Element.NamespaceURI.Text = C.Text(0)) and not Element.Prefix.IsEmpty then
    begin
      C.ReturnText(Element.Prefix);
      Exit;
    end;
    for I := 0 to Element.AttributeList^.Size - 1 do
    begin
      A := Element.Attributes[I];
      if (A.Prefix = XMLNSAtom) and (A.Value.Text = C.Text(0)) then
      begin
        C.ReturnText(A.LocalName);
        Exit;
      end;
    end;
    Element := Element.ParentElement;
  end;
end;

{ --- ParentNode, ChildNode and the like --- }

{ The live list of the children that are elements. }
procedure GetChildren(C: TCall); begin C.Return(ChildrenOf(TContainerNode(C.This))); end;
procedure GetFirstElementChild(C: TCall); begin C.Return(TContainerNode(C.This).FirstElementChild); end;
procedure GetPreviousElement(C: TCall); begin C.Return(PreviousElementSibling(TNode(C.This))); end;
procedure GetNextElement(C: TCall); begin C.Return(NextElementSibling(TNode(C.This))); end;
procedure GetChildCount(C: TCall); begin C.ReturnInt(ChildrenOf(TContainerNode(C.This)).Count); end;

{ From the end back to the first element. }
procedure GetLastElementChild(C: TCall);
var
  Node: TNode;
begin
  Node := TNode(C.This).LastChild;
  if (Node = nil) or (Node is TElement) then
    C.Return(Node)
  else
    C.Return(PreviousElementSibling(Node));
end;

{ append, before and the others take any number of nodes and texts. More than one of them become a fragment, so that
  they can be put in in one step. }
function NodesOf(C: TCall; Document: TDocument): TNode;
var
  I: LongInt;
  Fragment: TDocumentFragment;

  { Texts become nodes here. }
  function One(const V: TIdlValue): TNode;
  begin
    if (V.Kind = TIdlKind.kInterface) and (V.Obj is TNode) then
      Result := TNode(V.Obj)
    else
      Result := TText.Create(Document, TextOf(V));
  end;

begin
  if C.Count = 1 then
    Exit(One(C.Args[0]^));
  Fragment := TDocumentFragment.Create(Document);
  Result := Fragment;
  for I := 0 to C.Count - 1 do
    if not InsertChecked(C, Fragment, One(C.Args[I]^), nil) then
      Exit(nil);
end;

{ element.append(...): behind the last child. }
procedure Append(C: TCall);
var
  Node: TNode;
begin
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node <> nil then
    InsertChecked(C, TContainerNode(C.This), Node, nil);
end;

{ element.prepend(...): before the first child. }
procedure Prepend(C: TCall);
var
  Node: TNode;
begin
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node <> nil then
    InsertChecked(C, TContainerNode(C.This), Node, TNode(C.This).FirstChild);
end;

{ All children go, and the new ones come, which observers hear as one change. }
procedure ReplaceChildren(C: TCall);
var
  Node: TNode;
  Error: TInsertionError;
begin
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node = nil then
    Exit;
  if not TContainerNode(C.This).CheckInsertion(Node, nil, nil, Error) then
    C.Throw(Error.Code, Error.Message)
  else
    TContainerNode(C.This).ReplaceAll(Node);
end;

{ Is this node one of the arguments? Such a node will move, so it is no good as a place to put the others. }
function IsGiven(C: TCall; Node: TNode): Boolean;
var
  I: LongInt;
begin
  for I := 0 to C.Count - 1 do
    if (C.Args[I].Kind = TIdlKind.kInterface) and (C.Args[I].Obj = Node) then
      Exit(True);
  Result := False;
end;

{ Puts the arguments before this node. The place is found by the nearest sibling that stays where it is, as the standard
  says, since NodesOf may already take siblings out of the tree. }
procedure Before(C: TCall);
var
  Node, Previous: TNode;
  Parent: TContainerNode;
begin
  Parent := TNode(C.This).ParentNode;
  if Parent = nil then
    Exit;
  Previous := TNode(C.This).PreviousSibling;
  while (Previous <> nil) and IsGiven(C, Previous) do
    Previous := Previous.PreviousSibling;
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node = nil then
    Exit;
  if Previous = nil then
    InsertChecked(C, Parent, Node, Parent.FirstChild)
  else
    InsertChecked(C, Parent, Node, Previous.NextSibling);
end;

{ The same behind this node. }
procedure After(C: TCall);
var
  Node, Next: TNode;
  Parent: TContainerNode;
begin
  Parent := TNode(C.This).ParentNode;
  if Parent = nil then
    Exit;
  Next := TNode(C.This).NextSibling;
  while (Next <> nil) and IsGiven(C, Next) do
    Next := Next.NextSibling;
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node <> nil then
    InsertChecked(C, Parent, Node, Next);
end;

{ Puts the arguments in the place of this node. If the node was among them, it has gone from its parent by now, and the
  arguments go to where it stood. }
procedure ReplaceWith(C: TCall);
var
  Node, Next: TNode;
  Parent: TContainerNode;
begin
  Parent := TNode(C.This).ParentNode;
  if Parent = nil then
    Exit;
  Next := TNode(C.This).NextSibling;
  while (Next <> nil) and IsGiven(C, Next) do
    Next := Next.NextSibling;
  Node := NodesOf(C, TNode(C.This).GetDocument);
  if Node = nil then
    Exit;
  if TNode(C.This).ParentNode = Parent then
    ReplaceIn(C, Parent, Node, TNode(C.This))
  else
    InsertChecked(C, Parent, Node, Next);
end;

{ Nothing happens to a node that is nowhere. }
procedure Remove(C: TCall);
begin
  if TNode(C.This).ParentNode <> nil then
    TNode(C.This).ParentNode.RemoveTold(TNode(C.This));
end;

{ Moves a node without taking it out in between: a frame keeps its page, an animation goes on, and the focus stays. That
  only works within one tree. }
procedure MoveBefore(C: TCall);
var
  Node, Child: TNode;
  Parent: TContainerNode;
  Error: TInsertionError;
begin
  Parent := TContainerNode(C.This);
  Node := TNode(C.Obj(0));
  Child := TNode(C.Obj(1));
  if (Node.ShadowIncludingRoot <> Parent.ShadowIncludingRoot) or (Node.IsConnected <> Parent.IsConnected) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'State-preserving atomic move cannot be performed on nodes ' +
      'participating in an invalid hierarchy.');
    Exit;
  end;
  if not ((Node is TElement) or (Node is TCharacterData)) or (Parent is TDocument) and (Node is TText) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'State-preserving atomic move cannot be performed on this node.');
    Exit;
  end;
  if not Parent.CheckInsertion(Node, Child, nil, Error) then
  begin
    C.Throw(Error.Code, Error.Message);
    Exit;
  end;
  if Child = Node then
    Child := Node.NextSibling;
  { MoveNode tells the elements that what looks like a removal and an insertion is a move. }
  if Assigned(MoveNode) then
    MoveNode(True);
  Parent.Insert(Node, Child);
  if Assigned(MoveNode) then
    MoveNode(False);
end;

{ --- selectors --- }

{ Reads the argument as a list of selectors. Lists that have been read before are kept by the document. }
function Selectors(C: TCall): TCSSSelectorList;
begin
  Result := SelectorListOf(C.Text(0), TNode(C.This).GetDocument);
  if Result = nil then
    if C.Text(0) = '' then
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The provided selector is empty.')
    else
      C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid selector.');
end;

{ The first element that fits, in the order of the page. }
procedure QuerySelector(C: TCall);
var
  List: TCSSSelectorList;
  Found: TNodes;
begin
  List := Selectors(C);
  if List = nil then
    Exit;
  Found := FindAll(TContainerNode(C.This), List, True);
  if Found = nil then
    C.ReturnNull
  else
    C.Return(Found[0]);
end;

{ A list that does not change any more. }
procedure QuerySelectorAll(C: TCall);
var
  List: TCSSSelectorList;
begin
  List := Selectors(C);
  if List <> nil then
    C.Return(TNodeList.Create(FindAll(TContainerNode(C.This), List, False)));
end;

procedure MatchesSelector(C: TCall);
var
  List: TCSSSelectorList;
begin
  List := Selectors(C);
  if List <> nil then
    C.ReturnFlag(MatchesSelectors(TElement(C.This), List, TElement(C.This)));
end;

{ The nearest element that fits, beginning with this one and going up. }
procedure Closest(C: TCall);
var
  List: TCSSSelectorList;
begin
  List := Selectors(C);
  if List <> nil then
    C.Return(ClosestElement(TElement(C.This), List));
end;

procedure GetElementById_(C: TCall);
begin
  C.Return(TContainerNode(C.This).GetElementById(Atom(C.Text(0))));
end;

{ These lists are live: they change together with the page. }
procedure ByTagName(C: TCall); begin C.Return(ElementsByTagName(TContainerNode(C.This), C.Text(0))); end;
procedure ByClassName(C: TCall); begin C.Return(ElementsByClassName(TContainerNode(C.This), C.Text(0))); end;

procedure ByTagNameNS(C: TCall);
begin
  C.Return(ElementsByTagNameNS(TContainerNode(C.This), NullableText(C), C.Text(1)));
end;

{ --- attributes --- }

procedure GetNamespaceURI(C: TCall);
begin
  C.ReturnTextOrNull(TElement(C.This).NamespaceURI, TElement(C.This).NamespaceURI.IsEmpty);
end;

procedure GetPrefix(C: TCall); begin C.ReturnTextOrNull(TElement(C.This).Prefix, TElement(C.This).Prefix.IsEmpty); end;
procedure GetLocalName(C: TCall); begin C.ReturnText(TElement(C.This).LocalName); end;
procedure GetTagName(C: TCall); begin C.ReturnText(TElement(C.This).TagName); end;
{ Made once for each element and attribute, see TokenListOf. }
procedure GetClassList(C: TCall); begin C.Return(TokenListOf(TElement(C.This), THTMLAttr.kClassAttr)); end;
procedure GetPartList(C: TCall); begin C.Return(TokenListOf(TElement(C.This), THTMLAttr.kPartAttr)); end;
procedure HasAttributes(C: TCall); begin C.ReturnFlag(TElement(C.This).AttributeList^.Size > 0); end;

{ Made for the first who asks. }
procedure GetAttributes(C: TCall);
begin
  if TElement(C.This).Parts['attributes'] = nil then
    TElement(C.This).Parts['attributes'] := TNamedNodeMap.Create(TElement(C.This));
  C.Return(TElement(C.This).Parts['attributes']);
end;

procedure GetAttributeNames(C: TCall);
var
  Names: array of TTagged;
  I: LongInt;
begin
  SetLength(Names, TElement(C.This).AttributeList^.Size);
  for I := 0 to High(Names) do
    Names[I] := NewText(TElement(C.This).Attributes[I].Name.ToString);
  C.ReturnValue(ArrayOfValues(C.Realm, Names));
end;

{ In a page of HTML the names of attributes are in small letters. }
function NameFor(Element: TElement; const Name: UnicodeString): UnicodeString;
begin
  if Element.IsHTMLElement and not Element.GetDocument.IsXML then
    Result := ToAsciiLowerString(Name)
  else
    Result := Name;
end;

{ For getAttributeNS and the like: argument 0 is the namespace, and argument 1 the local name. }
function NameNS(C: TCall): TQualifiedName;
begin
  Result := TQualifiedName.Create(NullAtom, Atom(C.Text(1)), Atom(NullableText(C)));
end;

{ null for an attribute that is not there, as opposed to an empty one. }
procedure ReturnAttributeValue(C: TCall; Index: LongInt);
begin
  if Index < 0 then
    C.ReturnNull
  else
    C.ReturnText(TElement(C.This).Attributes[Index].Value);
end;

procedure GetAttribute(C: TCall);
begin
  ReturnAttributeValue(C, TElement(C.This).AttributeIndex(C.Text(0)));
end;

procedure GetAttributeNS(C: TCall);
begin
  ReturnAttributeValue(C, FindAttributeIndex(TElement(C.This).Attributes, NameNS(C)));
end;

{ An attribute that is there keeps the name under which it was found, with its prefix. }
procedure SetAttribute(C: TCall);
var
  E: TElement;
  I: LongInt;
begin
  E := TElement(C.This);
  if not IsValidAttributeLocalName(C.Text(0)) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, '''' + C.Text(0) + ''' is not a valid attribute name.');
    Exit;
  end;
  I := E.AttributeIndex(C.Text(0));
  if I >= 0 then
    E.SetAttribute(E.Attributes[I].Name, Atom(TextOf(C.Args[1]^)))
  else
    E.SetAttribute(TQualifiedName.Create(Atom(NameFor(E, C.Text(0)))), Atom(TextOf(C.Args[1]^)));
end;

{ Name may have a prefix here. ParseQualifiedName throws if prefix and namespace do not go together. }
procedure SetAttributeNS(C: TCall);
var
  Name: TQualifiedName;
begin
  if ParseQualifiedName(C, NullableText(C), C.Text(1), True, Name) then
    TElement(C.This).SetAttribute(Name, Atom(TextOf(C.Args[2]^)));
end;

{ Nothing happens if there is none. }
procedure RemoveAttribute(C: TCall);
var
  E: TElement;
  I: LongInt;
begin
  E := TElement(C.This);
  I := E.AttributeIndex(C.Text(0));
  if I >= 0 then
    E.RemoveAttribute(E.Attributes[I].Name);
end;

procedure RemoveAttributeNS(C: TCall); begin TElement(C.This).RemoveAttribute(NameNS(C)); end;

{ Takes the attribute away or adds an empty one; the second argument can say which of these. Gives whether it is there
  now. }
procedure ToggleAttribute(C: TCall);
var
  E: TElement;
  I: LongInt;
begin
  E := TElement(C.This);
  if not IsValidAttributeLocalName(C.Text(0)) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, '''' + C.Text(0) + ''' is not a valid attribute name.');
    Exit;
  end;
  I := E.AttributeIndex(C.Text(0));
  if I < 0 then
  begin
    if not C.Has(1) or C.Flag(1) then
      E.SetAttribute(TQualifiedName.Create(Atom(NameFor(E, C.Text(0)))), NullAtom);
    C.ReturnFlag(not C.Has(1) or C.Flag(1));
  end
  else if not C.Has(1) or not C.Flag(1) then
  begin
    E.RemoveAttribute(E.Attributes[I].Name);
    C.ReturnFlag(False);
  end
  else
    C.ReturnFlag(True);
end;

procedure HasAttribute_(C: TCall); begin C.ReturnFlag(TElement(C.This).AttributeIndex(C.Text(0)) >= 0); end;
procedure HasAttributeNS(C: TCall); begin C.ReturnFlag(TElement(C.This).HasAttribute(NameNS(C))); end;

{ The attribute as a node of its own. It is made when it is asked for, and stays the same afterwards. }
procedure GetAttributeNode(C: TCall);
var
  I: LongInt;
begin
  I := TElement(C.This).AttributeIndex(C.Text(0));
  if I < 0 then
    C.ReturnNull
  else
    C.Return(TElement(C.This).AttrNode(TElement(C.This).Attributes[I].Name));
end;

procedure GetAttributeNodeNS(C: TCall); begin C.Return(TElement(C.This).AttrNode(NameNS(C))); end;
procedure SetAttributeNode(C: TCall); begin PutAttributeNode(C, TElement(C.This), TAttr(C.Obj(0))); end;

{ The node lives on without an element. }
procedure RemoveAttributeNode(C: TCall);
var
  A: TAttr;
begin
  A := TAttr(C.Obj(0));
  if A.Element <> C.This then
    C.Throw(TDOMExceptionCode.kNotFoundError, 'The node provided is owned by another element.')
  else
  begin
    A.Element.RemoveAttribute(A.Name);
    C.Return(A);
  end;
end;

procedure GetAttrNamespace(C: TCall);
begin
  C.ReturnTextOrNull(TAttr(C.This).Name.NamespaceURI, TAttr(C.This).Name.NamespaceURI.IsEmpty);
end;

procedure GetAttrPrefix(C: TCall);
begin
  C.ReturnTextOrNull(TAttr(C.This).Name.Prefix, TAttr(C.This).Name.Prefix.IsEmpty);
end;

procedure GetAttrLocalName(C: TCall); begin C.ReturnText(TAttr(C.This).Name.LocalName); end;
procedure GetAttrName(C: TCall); begin C.ReturnText(TAttr(C.This).Name.ToString); end;
procedure GetAttrValue(C: TCall); begin C.ReturnText(TAttr(C.This).Value); end;
procedure SetAttrValue(C: TCall); begin TAttr(C.This).Value := C.Text(0); end;
procedure GetAttrElement(C: TCall); begin C.Return(TAttr(C.This).Element); end;
procedure ReturnTrue(C: TCall); begin C.ReturnFlag(True); end;

{ --- text --- }

procedure GetData(C: TCall); begin C.ReturnText(TCharacterData(C.This).Data); end;
procedure GetDataLength(C: TCall); begin C.ReturnInt(TCharacterData(C.This).Length); end;
procedure SetData(C: TCall); begin SetValue(TNode(C.This), C.Text(0)); end;

{ Is argument 0 a place within the text? }
function CheckOffset(C: TCall): Boolean;
begin
  Result := C.Int(0) <= TCharacterData(C.This).Length;
  if not Result then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The offset is greater than the node''s length.');
end;

{ how many characters argument 1 means }
function CountFrom(C: TCall): LongInt;
begin
  Result := TCharacterData(C.This).Length - C.Int(0);
  if C.Int(1) < Result then
    Result := C.Int(1);
end;

{ Offsets count from 0 here, and in Pascal's texts from 1. }
procedure SubstringData(C: TCall);
begin
  if CheckOffset(C) then
    C.ReturnText(Copy(TCharacterData(C.This).Data, C.Int(0) + 1, CountFrom(C)));
end;

procedure AppendData(C: TCall);
begin
  TCharacterData(C.This).ReplaceData(TCharacterData(C.This).Length, 0, C.Text(0));
end;

procedure InsertData(C: TCall);
begin
  if CheckOffset(C) then
    TCharacterData(C.This).ReplaceData(C.Int(0), 0, C.Text(1));
end;

procedure DeleteData(C: TCall);
begin
  if CheckOffset(C) then
    TCharacterData(C.This).ReplaceData(C.Int(0), CountFrom(C), '');
end;

procedure ReplaceData(C: TCall);
begin
  if CheckOffset(C) then
    TCharacterData(C.This).ReplaceData(C.Int(0), CountFrom(C), C.Text(2));
end;

{ This text together with those directly next to it. }
procedure GetWholeText(C: TCall); begin C.ReturnText(TText(C.This).WholeText); end;

{ Cuts the text at this place. The second half becomes the next sibling and is given back. }
procedure SplitText(C: TCall);
begin
  if CheckOffset(C) then
    C.Return(TText(C.This).SplitText(C.Int(0)));
end;

{ new Text(...) belongs to the document of the page whose constructor was called. }
procedure NewText_(C: TCall); begin C.Return(TText.Create(DocumentOf(C.Realm), C.Text(0))); end;
procedure NewComment(C: TCall); begin C.Return(TComment.Create(DocumentOf(C.Realm), C.Text(0))); end;
procedure NewFragment(C: TCall); begin C.Return(TDocumentFragment.Create(DocumentOf(C.Realm))); end;
procedure GetTarget(C: TCall); begin C.ReturnText(TProcessingInstruction(C.This).Target); end;
procedure GetDoctypeName(C: TCall); begin C.ReturnText(TDocumentType(C.This).Name); end;
procedure GetPublicId(C: TCall); begin C.ReturnText(TDocumentType(C.This).PublicId); end;
procedure GetSystemId(C: TCall); begin C.ReturnText(TDocumentType(C.This).SystemId); end;

{ --- text that becomes nodes --- }

{ Reads a text as if it stood in the element Context, whose name decides what is allowed there: a row of a table is
  dropped in a div but not in a tbody. In an XML document the text has to be correct XML. }
function ParseFragment(C: TCall; const Text: UnicodeString; Context: TElement; RunsScripts: Boolean;
  ReadsShadowRoots: Boolean = False): TDocumentFragment;
var
  Document: TDocument;
begin
  Document := Context.GetDocument;
  if Context is THTMLTemplateElement then
    { What is in a template belongs to a document without a window, so nothing of it is loaded or run. }
    Document := Document.EnsureTemplateDocument;
  Result := TDocumentFragment.Create(Document);
  if Document.IsXML and not ReadsShadowRoots then
  begin
    if not ParseXMLFragment(Text, Result, Context) then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The provided markup is invalid XML, and therefore cannot be inserted ' +
        'into an XML document.');
      Exit(nil);
    end;
  end
  else
    ParseHTMLFragment(Text, Result, Context, (Document.Window <> nil) and WindowOf(Document).MayRunScripts,
      ReadsShadowRoots);
  if Assigned(MarkScripts) then
    MarkScripts(Result, RunsScripts);
end;

{ Where the children of a node go. Those of a template are in a fragment of its own. }
function InnerTarget(Node: TNode): TContainerNode;
begin
  if Node is THTMLTemplateElement then
    Result := THTMLTemplateElement(Node).Content
  else
    Result := TContainerNode(Node);
end;

{ The text of a node: in an XML document as XML, else as HTML. }
function Written(Node: TNode; ChildrenOnly: Boolean): UnicodeString;
begin
  if Node.GetDocument.IsXML then
    Result := XMLOf(Node, ChildrenOnly)
  else
    Result := HTMLOf(Node, ChildrenOnly);
end;

procedure GetInnerHTML(C: TCall); begin C.ReturnText(Written(TNode(C.This), True)); end;
procedure GetOuterHTML(C: TCall); begin C.ReturnText(Written(TNode(C.This), False)); end;

{ innerHTML = text, for elements and shadow trees, and setHTMLUnsafe(text), which also makes shadow trees out of
  templates. }
procedure SetInnerHTML(C: TCall);
var
  Fragment: TDocumentFragment;
  Context: TElement;
begin
  if C.This is TShadowRoot then
    Context := TShadowRoot(C.This).Host
  else
    Context := TElement(C.This);
  Fragment := ParseFragment(C, TextOf(C.Args[0]^), Context, False, (C.Member.Code = Element_setHTMLUnsafe) or
    (C.Member.Code = ShadowRoot_setHTMLUnsafe));
  if Fragment <> nil then
    InnerTarget(TNode(C.This)).ReplaceAll(Fragment);
end;

{ The element that a fragment is read in, where the node is something else, or is html: then body is taken. }
function ContextFor(Node: TNode): TElement;
begin
  if (Node is TElement) and not ((Node.GetDocument.IsXML = False) and (TElement(Node).HTMLTag = THTMLTag.kHtmlTag)) then
    Result := TElement(Node)
  else
    Result := Node.GetDocument.CreateElement(THTMLTag.kBodyTag);
end;

{ Replaces the element itself. Without a parent there is no place for the new one. }
procedure SetOuterHTML(C: TCall);
var
  Fragment: TDocumentFragment;
  Element: TElement;
  Parent: TContainerNode;
  Context: TElement;
begin
  Element := TElement(C.This);
  Parent := Element.ParentNode;
  if Parent = nil then
    Exit;
  if Parent is TDocument then
  begin
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError, 'This element''s parent is of type ''#document'', which ' +
      'is not an element node.');
    Exit;
  end;
  if Parent is TElement then
    Context := TElement(Parent)
  else
    Context := ContextFor(Parent);
  Fragment := ParseFragment(C, TextOf(C.Args[0]^), Context, False);
  if Fragment <> nil then
    ReplaceIn(C, Parent, Fragment, Element);
end;

{ Turns 'beforebegin', 'afterbegin', 'beforeend' or 'afterend' into a parent and the child before which something goes.
  False after it has thrown. }
function FindPlace(C: TCall; out Parent: TContainerNode; out Next: TNode): Boolean;
var
  E: TElement;
  Where: UnicodeString;
begin
  E := TElement(C.This);
  Where := ToAsciiLowerString(C.Text(0));
  Result := True;
  Parent := E;
  Next := nil;
  if Where = 'beforebegin' then
  begin
    Parent := E.ParentNode;
    Next := E;
  end
  else if Where = 'afterend' then
  begin
    Parent := E.ParentNode;
    Next := E.NextSibling;
  end
  else if Where = 'afterbegin' then
    Next := E.FirstChild
  else if Where <> 'beforeend' then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The value provided (''' + C.Text(0) + ''') is not one of ' +
      '''beforebegin'', ''afterbegin'', ''beforeend'', or ''afterend''.');
    Result := False;
  end;
end;

{ null, if the place lies outside and the element has no parent. }
procedure InsertAdjacentElement(C: TCall);
var
  Parent: TContainerNode;
  Next: TNode;
begin
  if not FindPlace(C, Parent, Next) then
    Exit;
  if Parent = nil then
    C.ReturnNull
  else if InsertChecked(C, Parent, TNode(C.Obj(1)), Next) then
    C.Return(C.Obj(1));
end;

procedure InsertAdjacentText(C: TCall);
var
  Parent: TContainerNode;
  Next: TNode;
begin
  if FindPlace(C, Parent, Next) and (Parent <> nil) then
    InsertChecked(C, Parent, TText.Create(TNode(C.This).GetDocument, C.Text(1)), Next);
end;

procedure InsertAdjacentHTML(C: TCall);
var
  Parent: TContainerNode;
  Next: TNode;
  Fragment: TDocumentFragment;
begin
  if not FindPlace(C, Parent, Next) then
    Exit;
  if (Parent = nil) or (Parent is TDocument) then
  begin
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError, 'The element has no parent.');
    Exit;
  end;
  Fragment := ParseFragment(C, TextOf(C.Args[1]^), ContextFor(Parent), False);
  if Fragment <> nil then
    InsertChecked(C, Parent, Fragment, Next);
end;

{ Reads a text as if it stood where a range begins. Its scripts run once they are in the page, unlike those of
  innerHTML. }
procedure CreateContextualFragment(C: TCall);
var
  Node: TNode;
begin
  Node := TRange(C.This).First.Node;
  if (Node is TCharacterData) or (Node is TAttr) then
    Node := Node.ParentNode;
  if Node = nil then
    Node := TRange(C.This).First.Node;
  C.Return(ParseFragment(C, TextOf(C.Args[0]^), ContextFor(Node), True));
end;

{ Like innerHTML, but can write shadow trees as well, as templates. }
procedure GetHTML(C: TCall);
var
  Inclusion: TShadowRootInclusion;
  I: LongInt;
  Roots: PIdlValue;
begin
  Inclusion.AnySerializable := C.Args[0].FieldFlag('serializableShadowRoots');
  Inclusion.Roots := nil;
  Roots := C.Args[0].Field('shadowRoots');
  if Roots <> nil then
    for I := 0 to High(Roots.Items) do
      Insert(TShadowRoot(Roots.Items[I].Obj), Inclusion.Roots, 0);
  C.ReturnText(HTMLOf(TNode(C.This), True, Inclusion));
end;

{ --- shadow trees --- }

{ null for a closed one: only the script that made it has it. }
procedure GetShadowRoot(C: TCall);
var
  Root: TShadowRoot;
begin
  Root := TElement(C.This).AuthorShadowRoot;
  if (Root <> nil) and (Root.Mode <> kOpenMode) then
    Root := nil;
  C.Return(Root);
end;

{ The elements that the standard names, and custom ones unless their class forbids it. }
function WhyNoShadow(E: TElement): UnicodeString;
var
  D: TCustomElementDefinition;
begin
  if not E.IsHTMLElement or not (IsValidCustomElementName(E.LocalName) or (E.HTMLTag in [THTMLTag.kArticleTag,
    THTMLTag.kAsideTag, THTMLTag.kBlockquoteTag, THTMLTag.kBodyTag, THTMLTag.kDivTag, THTMLTag.kFooterTag,
    THTMLTag.kH1Tag, THTMLTag.kH2Tag, THTMLTag.kH3Tag, THTMLTag.kH4Tag, THTMLTag.kH5Tag, THTMLTag.kH6Tag,
    THTMLTag.kHeaderTag, THTMLTag.kMainTag, THTMLTag.kNavTag, THTMLTag.kPTag, THTMLTag.kSectionTag,
    THTMLTag.kSpanTag])) then
    Exit('This element does not support attachShadow');
  if (IsValidCustomElementName(E.LocalName) or not E.IsValue.IsEmpty) and (RegistryOfNode(E) <> nil) then
  begin
    D := RegistryOfNode(E).FindFor(E.IsValue, E.LocalName);
    if (D <> nil) and D.DisablesShadow then
      Exit('attachShadow() is disabled by disabledFeatures static field.');
  end;
  Result := '';
end;

{ Makes a shadow tree with the wishes of the script. One that was in the text of the page is emptied and taken over, so
  that a script can go on with what the server has sent. }
procedure AttachShadow(C: TCall);
var
  E: TElement;
  Root: TShadowRoot;
  Why: UnicodeString;
  Options, Registry: PIdlValue;
  Mode: TShadowRootMode;
begin
  E := TElement(C.This);
  Options := C.Args[0];
  Why := WhyNoShadow(E);
  if Why <> '' then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, Why);
    Exit;
  end;
  Mode := kOpenMode;
  if Options.FieldText('mode') = 'closed' then
    Mode := kClosedMode;
  Root := E.AuthorShadowRoot;
  if Root <> nil then
  begin
    { of a page that had it written: then it is only taken over }
    if Root.IsDeclarative and (Root.Mode = Mode) then
    begin
      Root.ReplaceAll(nil);
      Root.IsDeclarative := False;
      C.Return(Root);
    end
    else
      C.Throw(TDOMExceptionCode.kNotSupportedError, 'Shadow root cannot be created on a host which already hosts a ' +
        'shadow tree.');
    Exit;
  end;
  Root := E.AttachShadow;
  Root.Mode := Mode;
  Root.DelegatesFocus := Options.FieldFlag('delegatesFocus');
  Root.HasManualSlots := Options.FieldText('slotAssignment') = 'manual';
  Root.IsSerializable := Options.FieldFlag('serializable');
  Root.IsClonable := Options.FieldFlag('clonable');
  Registry := Options.Field('customElementRegistry');
  if (Registry <> nil) and Registry.IsThere then
    if Registry.IsNull then
      Root.KeepsRegistryNull := True
    else
      Root.Registry := Registry.Obj;
  { its children are not shown any more }
  E.NoteStyleChange(kShadowSheetsChanged);
  C.Return(Root);
end;

procedure GetMode(C: TCall);
begin
  if TShadowRoot(C.This).Mode = kOpenMode then
    C.ReturnText('open')
  else
    C.ReturnText('closed');
end;

procedure GetHost(C: TCall); begin C.Return(TShadowRoot(C.This).Host); end;
procedure GetDelegatesFocus(C: TCall); begin C.ReturnFlag(TShadowRoot(C.This).DelegatesFocus); end;
procedure GetSerializable(C: TCall); begin C.ReturnFlag(TShadowRoot(C.This).IsSerializable); end;
procedure GetClonable(C: TCall); begin C.ReturnFlag(TShadowRoot(C.This).IsClonable); end;

procedure GetSlotAssignment(C: TCall);
begin
  if TShadowRoot(C.This).HasManualSlots then
    C.ReturnText('manual')
  else
    C.ReturnText('named');
end;

procedure GetRegistry(C: TCall); begin C.Return(RegistryOfNode(TNode(C.This))); end;

{ The slot that shows this node; null if that is in a closed shadow tree. }
procedure GetAssignedSlot(C: TCall);
var
  Slot: TSlotElement;
begin
  Slot := TNode(C.This).AssignedSlot;
  if (Slot <> nil) and (Slot.ContainingShadowRoot <> nil) and (Slot.ContainingShadowRoot.Mode <> kOpenMode) then
    Slot := nil;
  C.Return(Slot);
end;

{ What a slot shows. With flatten, slots within slots are resolved. }
procedure ReturnAssigned(C: TCall; OnlyElements: Boolean);
var
  Nodes: TNodes;
  Objects: array of TScriptWrappable;
  Node: TNode;
begin
  Nodes := TSlotElement(C.This).AssignedNodes(C.Args[0].FieldFlag('flatten'));
  Objects := nil;
  for Node in Nodes do
    if not OnlyElements or (Node is TElement) then
      Insert(TScriptWrappable(Node), Objects, Length(Objects));
  C.ReturnObjects(Objects);
end;

procedure AssignedNodes_(C: TCall); begin ReturnAssigned(C, False); end;
procedure AssignedElements(C: TCall); begin ReturnAssigned(C, True); end;

{ slot.assign(...): in a shadow tree with slotAssignment "manual", scripts say which node goes where. Each node is in
  one slot at most, and the slots are filled anew afterwards. }
procedure AssignSlot(C: TCall);
var
  Slot, Other: TSlotElement;
  I, J: LongInt;
  Node: TNode;
  Given: TNodes;
begin
  Slot := TSlotElement(C.This);
  Given := nil;
  for I := 0 to C.Count - 1 do
  begin
    Node := TNode(C.Obj(I));
    { it goes from the slot that had it }
    Other := TSlotElement(Node.Parts['manual slot']);
    if Other <> nil then
      for J := High(Other.ManuallyAssigned) downto 0 do
        if Other.ManuallyAssigned[J] = Node then
          Delete(Other.ManuallyAssigned, J, 1);
    for J := High(Given) downto 0 do
      if Given[J] = Node then
        Node := nil;
    if Node <> nil then
    begin
      Insert(Node, Given, Length(Given));
      Node.Parts['manual slot'] := Slot;
    end;
  end;
  for Node in Slot.ManuallyAssigned do
    Node.Parts['manual slot'] := nil;
  for Node in Given do
    Node.Parts['manual slot'] := Slot;
  Slot.ManuallyAssigned := Given;
  if Slot.ContainingShadowRoot <> nil then
    Slot.ContainingShadowRoot.AssignSlots;
end;

{ --- Document --- }

{ An empty document that no window shows. Its scripts never run. }
function NewDocument(Like: TDocument; Interface_: LongInt; const ContentType: UnicodeString): TDocument;
begin
  Result := TDocument.Create;
  Result.DocumentInterface := Interface_;
  Result.ContentType := ContentType;
  Result.IsXML := ContentType <> 'text/html';
  Result.CharacterSet := 'UTF-8';
  Result.Url := 'about:blank';
  Result.CompatibilityMode := kNoQuirksMode;
  if Like <> nil then
    Result.Realm := Like.Realm;
end;

{ What DOMParser does. Such a page has the address of the page that calls, but no window. }
function ParsePage(Realm: TRealm; const Text, ContentType: UnicodeString; ReadsShadowRoots: Boolean = False):
  TDocument;
begin
  if ContentType = 'text/html' then
  begin
    Result := NewDocument(DocumentOf(Realm), iHTMLDocument, ContentType);
    { Until a doctype says something else. }
    Result.CompatibilityMode := kQuirksMode;
    Result.ReadsShadowRoots := ReadsShadowRoots;
    ParseHTMLInto(Text, Result, False);
  end
  else
  begin
    Result := ParseXMLDocument(Text);
    Result.DocumentInterface := iXMLDocument;
    Result.ContentType := ContentType;
    Result.CharacterSet := 'UTF-8';
    Result.Realm := Realm;
  end;
  Result.Url := DocumentOf(Realm).Url;
  Result.BaseUrl := DocumentOf(Realm).BaseUrl;
  if Assigned(MarkScripts) then
    MarkScripts(Result, False);
end;

{ Made when it is asked for, and then always the same. }
procedure GetImplementation(C: TCall);
var
  I: TDOMImplementation;
begin
  I := TDOMImplementation(TNode(C.This).Parts['implementation']);
  if I = nil then
  begin
    I := TDOMImplementation.Create;
    I.Document := TDocument(C.This);
    TNode(C.This).Parts['implementation'] := I;
  end;
  C.Return(I);
end;

procedure GetURL(C: TCall); begin C.ReturnText(TDocument(C.This).Url); end;
procedure GetCharacterSet(C: TCall); begin C.ReturnText(TDocument(C.This).CharacterSet); end;
procedure GetContentType(C: TCall); begin C.ReturnText(TDocument(C.This).ContentType); end;
procedure GetDoctype(C: TCall); begin C.Return(TDocument(C.This).Doctype); end;
procedure GetDocumentElement(C: TCall); begin C.Return(TDocument(C.This).DocumentElement); end;
procedure GetHead(C: TCall); begin C.Return(TDocument(C.This).Head); end;
procedure GetBody(C: TCall); begin C.Return(TDocument(C.This).Body); end;

{ Pages without a modern doctype are shown as in old browsers. }
procedure GetCompatMode(C: TCall);
begin
  if TDocument(C.This).InQuirksMode then
    C.ReturnText('BackCompat')
  else
    C.ReturnText('CSS1Compat');
end;

{ document.body = element, which must be a body or a frameset. }
procedure SetBody(C: TCall);
var
  D: TDocument;
  Old: TElement;
  New: TElement;
begin
  D := TDocument(C.This);
  New := TElement(C.Obj(0));
  if (New = nil) or not (New.HTMLTag in [THTMLTag.kBodyTag, THTMLTag.kFramesetTag]) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The new body element must be either a ''BODY'' or ''FRAMESET'' '
      +
      'element.');
    Exit;
  end;
  if D.DocumentElement = nil then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'No document element exists.');
    Exit;
  end;
  Old := D.Body;
  if Old = New then
    Exit;
  if Old <> nil then
    ReplaceIn(C, D.DocumentElement, New, Old)
  else
    InsertChecked(C, D.DocumentElement, New, nil);
end;

procedure GetTitle(C: TCall); begin C.ReturnText(TDocument(C.This).Title); end;

{ Writes the title into the element for it, which is made if there is none. An SVG document has another element of this
  name. }
procedure SetTitle(C: TCall);
var
  D: TDocument;
  Root, Title: TElement;
begin
  D := TDocument(C.This);
  Root := D.DocumentElement;
  if Root = nil then
    Exit;
  if Root.HasTagName(TSVGTag.kSVGSvgTag) then
  begin
    Title := Root.FirstElementChild;
    while (Title <> nil) and not Title.HasTagName(TSVGTag.kSVGTitleTag) do
      Title := NextElementSibling(Title);
    if Title = nil then
    begin
      Title := D.CreateElement(TSVGTag.kSVGTitleTag);
      Root.Insert(Title, Root.FirstChild);
    end;
  end
  else if Root.IsHTMLElement then
  begin
    Title := D.FirstDescendantWithTag(THTMLTag.kTitleTag);
    if Title = nil then
    begin
      if D.Head = nil then
        Exit;
      Title := D.CreateElement(THTMLTag.kTitleTag);
      D.Head.Insert(Title, nil);
    end;
  end
  else
    Exit;
  Title.SetTextContent(C.Text(0));
end;

{ document.dir is that of the element html, and only one of the three known words. }
procedure GetDir(C: TCall);
var
  Root: TElement;
  Text: UnicodeString;
begin
  Root := TDocument(C.This).DocumentElement;
  Text := '';
  if (Root <> nil) and (Root.HTMLTag = THTMLTag.kHtmlTag) then
    Text := ToAsciiLowerString(Root.GetAttribute(THTMLAttr.kDirAttr));
  if (Text <> 'ltr') and (Text <> 'rtl') and (Text <> 'auto') then
    Text := '';
  C.ReturnText(Text);
end;

procedure SetDir(C: TCall);
var
  Root: TElement;
begin
  Root := TDocument(C.This).DocumentElement;
  if (Root <> nil) and (Root.HTMLTag = THTMLTag.kHtmlTag) then
    SetText(Root, THTMLAttr.kDirAttr, C.Text(0));
end;

{ The last argument of createElement: a text in old scripts, or an object with is and customElementRegistry. }
procedure ReadCreationOptions(C: TCall; out IsValue: UnicodeString; out Registry: TCustomElementRegistry);
var
  O, F: PIdlValue;
begin
  IsValue := '';
  Registry := RegistryOfNode(TNode(C.This));
  O := C.Args[C.Count - 1];
  if O.Kind = TIdlKind.kDictionary then
  begin
    F := O.Field('is');
    if (F <> nil) and F.IsThere then
      IsValue := F.Text;
    F := O.Field('customElementRegistry');
    if (F <> nil) and F.IsThere then
      Registry := TCustomElementRegistry(F.Obj);
  end;
end;

{ In a page of HTML the name is written in small letters and the element is one of HTML. If scripts have defined an
  element of that name, its class runs now. }
procedure CreateElement(C: TCall);
var
  D: TDocument;
  Name, Space, IsValue: UnicodeString;
  Registry: TCustomElementRegistry;
begin
  D := TDocument(C.This);
  Name := C.Text(0);
  if not IsValidElementLocalName(Name) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The tag name provided (''' + Name + ''') is not a valid name.');
    Exit;
  end;
  if not D.IsXML then
    Name := ToAsciiLowerString(Name);
  Space := '';
  if not D.IsXML or (D.ContentType = 'application/xhtml+xml') then
    Space := kXHTMLNamespaceURI;
  if C.Overload = 0 then
    C.Return(CreateElementIn(D, TQualifiedName.Create(NullAtom, Atom(Name), Atom(Space))))
  else
  begin
    ReadCreationOptions(C, IsValue, Registry);
    C.Return(CreateElementFor(D, TQualifiedName.Create(NullAtom, Atom(Name), Atom(Space)), IsValue, True, Registry));
  end;
end;

{ The name comes with a prefix, and the namespace is told. }
procedure CreateElementNS(C: TCall);
var
  Name: TQualifiedName;
  IsValue: UnicodeString;
  Registry: TCustomElementRegistry;
begin
  if not ParseQualifiedName(C, NullableText(C), C.Text(1), False, Name) then
    Exit;
  if C.Overload = 0 then
    C.Return(CreateElementIn(TDocument(C.This), Name))
  else
  begin
    ReadCreationOptions(C, IsValue, Registry);
    C.Return(CreateElementFor(TDocument(C.This), Name, IsValue, True, Registry));
  end;
end;

procedure CreateFragment(C: TCall); begin C.Return(TDocumentFragment.Create(TDocument(C.This))); end;
procedure CreateText(C: TCall); begin C.Return(TText.Create(TDocument(C.This), C.Text(0))); end;
procedure CreateComment(C: TCall); begin C.Return(TComment.Create(TDocument(C.This), C.Text(0))); end;
procedure CreateRange(C: TCall); begin C.Return(TRange.Create(TDocument(C.This))); end;

{ Such sections exist only in XML. }
procedure CreateCDATA(C: TCall);
begin
  if not TDocument(C.This).IsXML then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'This operation is not supported for HTML documents.')
  else if Pos(']]>', C.Text(0)) > 0 then
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'String cannot contain '']]>'' since that is the end delimiter ' +
      'of a CData section.')
  else
    C.Return(TCDATASection.Create(TDocument(C.This), C.Text(0)));
end;

procedure CreateInstruction(C: TCall);
begin
  if not IsValidXMLName(C.Text(0)) then
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The target provided (''' + C.Text(0) +
      ''') is not a valid name.')
  else if Pos('?>', C.Text(1)) > 0 then
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The data provided (''' + C.Text(1) + ''') contains ''?>''.')
  else
    C.Return(TProcessingInstruction.Create(TDocument(C.This), C.Text(0), C.Text(1)));
end;

procedure CreateAttribute(C: TCall);
var
  Name: UnicodeString;
begin
  Name := C.Text(0);
  if not IsValidAttributeLocalName(Name) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The localName provided (''' + Name + ''') contains an invalid ' +
      'character.');
    Exit;
  end;
  if not TDocument(C.This).IsXML then
    Name := ToAsciiLowerString(Name);
  C.Return(TAttr.Create(TDocument(C.This), TQualifiedName.Create(Atom(Name)), ''));
end;

procedure CreateAttributeNS(C: TCall);
var
  Name: TQualifiedName;
begin
  if ParseQualifiedName(C, NullableText(C), C.Text(1), True, Name) then
    C.Return(TAttr.Create(TDocument(C.This), Name, ''));
end;

{ The old way to make an event, before new Event(...). Only these names are known. The event has to be initialized with
  initEvent before it can be sent. }
procedure CreateEvent(C: TCall);
const
  kNames: array[0..19] of record
    Name: UnicodeString;
    Interface_: Word;
  end = ((Name: 'event'; Interface_: iEvent), (Name: 'events'; Interface_: iEvent), (Name: 'htmlevents';
    Interface_: iEvent), (Name: 'svgevents'; Interface_: iEvent), (Name: 'beforeunloadevent'; Interface_:
    iBeforeUnloadEvent), (Name: 'compositionevent'; Interface_: iCompositionEvent), (Name: 'customevent'; Interface_:
    iCustomEvent), (Name: 'devicemotionevent'; Interface_: iDeviceMotionEvent), (Name: 'deviceorientationevent';
    Interface_: iDeviceOrientationEvent), (Name: 'dragevent'; Interface_: iDragEvent), (Name: 'focusevent';
    Interface_: iFocusEvent), (Name: 'hashchangeevent'; Interface_: iHashChangeEvent), (Name: 'keyboardevent';
    Interface_: iKeyboardEvent), (Name: 'messageevent'; Interface_: iMessageEvent), (Name: 'mouseevent'; Interface_:
    iMouseEvent), (Name: 'mouseevents'; Interface_: iMouseEvent), (Name: 'storageevent'; Interface_: iStorageEvent),
    (Name: 'textevent'; Interface_: iTextEvent), (Name: 'uievent'; Interface_: iUIEvent), (Name: 'uievents';
    Interface_: iUIEvent));
var
  I: LongInt;
  E: TEvent;
begin
  for I := 0 to High(kNames) do
    if ToAsciiLowerString(C.Text(0)) = kNames[I].Name then
    begin
      E := TEvent.CreateOf(kNames[I].Interface_, '');
      E.IsInitialized := False;
      E.IsTrusted := False;
      C.Return(E);
      Exit;
    end;
  C.Throw(TDOMExceptionCode.kNotSupportedError, 'The provided event type (''' + C.Text(0) + ''') is invalid.');
end;

{ Copies a node of another document into this one. }
procedure ImportNode(C: TCall);
var
  Node, Made: TNode;
  Deep: Boolean;
begin
  Node := TNode(C.Obj(0));
  if (Node is TDocument) or (Node is TShadowRoot) then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'The node provided is a document or a shadow root, which may not be '
      +
      'imported.');
    Exit;
  end;
  if C.Args[1].Kind = TIdlKind.kDictionary then
    Deep := not C.Args[1].FieldFlag('selfOnly')
  else
    Deep := C.Flag(1);
  Made := Node.CloneNode(Deep, TDocument(C.This));
  UpgradeCopy(Made);
  C.Return(Made);
end;

{ Takes a node from another document and gives it to this one, without a copy. }
procedure AdoptNode(C: TCall);
var
  Node: TNode;
begin
  Node := TNode(C.Obj(0));
  if Node is TDocument then
    C.Throw(TDOMExceptionCode.kNotSupportedError,
      'The node provided is of type ''#document'', which may not be adopted.')
  else if Node is TShadowRoot then
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The node provided is a shadow root, which may not be adopted.')
  else
  begin
    if (Node is TAttr) and (TAttr(Node).Element <> nil) then
      TAttr(Node).Element.RemoveAttribute(TAttr(Node).Name);
    { The content of a template must stay with its template. }
    if not ((Node is TDocumentFragment) and (TDocumentFragment(Node).TemplateHost <> nil)) then
      TDocument(C.This).AdoptNode(Node);
    C.Return(Node);
  end;
end;

procedure NewDocument_(C: TCall);
begin
  C.Return(NewDocument(DocumentOf(C.Realm), iDocument, 'application/xml'));
end;

{ These tests belong to the live lists: document.links has all elements a and area with an address. }
function IsLinkElement(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsHTMLElement and (TElement(Node).HTMLTag in [THTMLTag.kATag, THTMLTag.kAreaTag]) and
    TElement(Node).HasAttribute(THTMLAttr.kHrefAttr);
end;

function IsAnchor(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsHTMLElement and (TElement(Node).HTMLTag = THTMLTag.kATag) and
    TElement(Node).HasAttribute(THTMLAttr.kNameAttr);
end;

function HasTag(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsHTMLElement and (TElement(Node).LocalName.Text = List.Name);
end;

function HasName(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsHTMLElement and (TElement(Node).GetAttribute(THTMLAttr.kNameAttr).Text = List.Name) and
    TElement(Node).HasAttribute(THTMLAttr.kNameAttr);
end;

{ There are no applets any more, but document.applets is still there and empty. }
function HasNothing(List: TLiveList; Node: TNode): Boolean;
begin
  Result := False;
end;

function DocumentList(C: TCall; const Part: UnicodeString; Interface_: LongInt; Test: Pointer): TScriptWrappable;
begin
  Result := LiveListOf(TDocument(C.This), Part, Interface_, TNodeTest(Test));
end;

{ document.images, forms, scripts and embeds: all elements of one name. }
procedure ReturnTags(C: TCall; const Tag: UnicodeString);
var
  List: TLiveList;
begin
  List := LiveListOf(TDocument(C.This), 'all ' + Tag, iHTMLCollection, HasTag);
  List.Name := Tag;
  C.Return(List);
end;

procedure GetImages(C: TCall); begin ReturnTags(C, 'img'); end;
procedure GetEmbeds(C: TCall); begin ReturnTags(C, 'embed'); end;
procedure GetForms(C: TCall); begin ReturnTags(C, 'form'); end;
procedure GetScripts(C: TCall); begin ReturnTags(C, 'script'); end;
procedure GetLinks(C: TCall); begin C.Return(DocumentList(C, 'links', iHTMLCollection, @IsLinkElement)); end;
procedure GetAnchors(C: TCall); begin C.Return(DocumentList(C, 'anchors', iHTMLCollection, @IsAnchor)); end;
procedure GetApplets(C: TCall); begin C.Return(DocumentList(C, 'applets', iHTMLCollection, @HasNothing)); end;

{ getElementsByName. }
procedure ByName(C: TCall);
var
  List: TLiveList;
begin
  List := LiveListOf(TDocument(C.This), 'name ' + C.Text(0), iNodeList, HasName);
  List.Name := C.Text(0);
  C.Return(List);
end;

procedure GetXMLEncoding(C: TCall);
begin
  C.ReturnTextOrNull(TDocument(C.This).XMLEncoding, TDocument(C.This).XMLEncoding = '');
end;

{ null for a page of HTML. }
procedure GetXMLVersion(C: TCall);
begin
  if not TDocument(C.This).IsXML then
    C.ReturnNull
  else if TDocument(C.This).XMLVersion = '' then
    C.ReturnText('1.0')
  else
    C.ReturnText(TDocument(C.This).XMLVersion);
end;

procedure SetXMLVersion(C: TCall);
begin
  if not TDocument(C.This).IsXML then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'This document does not support XML.')
  else if C.Text(0) <> '1.0' then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'This document does not support the XML version ''' + C.Text(0) +
      '''.')
  else
    TDocument(C.This).XMLVersion := C.Text(0);
end;

procedure GetXMLStandalone(C: TCall); begin C.ReturnFlag(TDocument(C.This).XMLStandalone = 2); end;

procedure SetXMLStandalone(C: TCall);
begin
  if not TDocument(C.This).IsXML then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'This document does not support XML.')
  else
    TDocument(C.This).XMLStandalone := 1 + Ord(C.Flag(0));
end;

{ document.bgColor and the like stand for attributes of the body. }
procedure ReturnBodyAttribute(C: TCall; Name: THTMLAttr);
var
  Body: TElement;
begin
  Body := TDocument(C.This).Body;
  if (Body = nil) or (Body.HTMLTag <> THTMLTag.kBodyTag) then
    C.ReturnText('')
  else
    C.ReturnText(Body.GetAttribute(Name));
end;

procedure SetBodyAttribute(C: TCall; Name: THTMLAttr);
var
  Body: TElement;
begin
  Body := TDocument(C.This).Body;
  if (Body <> nil) and (Body.HTMLTag = THTMLTag.kBodyTag) then
    SetText(Body, Name, C.Text(0));
end;

procedure GetFgColor(C: TCall); begin ReturnBodyAttribute(C, THTMLAttr.kTextAttr); end;
procedure SetFgColor(C: TCall); begin SetBodyAttribute(C, THTMLAttr.kTextAttr); end;
procedure GetBgColor(C: TCall); begin ReturnBodyAttribute(C, THTMLAttr.kBgcolorAttr); end;
procedure SetBgColor(C: TCall); begin SetBodyAttribute(C, THTMLAttr.kBgcolorAttr); end;
procedure GetLinkColor(C: TCall); begin ReturnBodyAttribute(C, THTMLAttr.kLinkAttr); end;
procedure SetLinkColor(C: TCall); begin SetBodyAttribute(C, THTMLAttr.kLinkAttr); end;
procedure GetVlinkColor(C: TCall); begin ReturnBodyAttribute(C, THTMLAttr.kVlinkAttr); end;
procedure SetVlinkColor(C: TCall); begin SetBodyAttribute(C, THTMLAttr.kVlinkAttr); end;
procedure GetAlinkColor(C: TCall); begin ReturnBodyAttribute(C, THTMLAttr.kAlinkAttr); end;
procedure SetAlinkColor(C: TCall); begin SetBodyAttribute(C, THTMLAttr.kAlinkAttr); end;
procedure DoNothing(C: TCall); begin end;

{ --- DOMImplementation, DOMParser and XMLSerializer --- }

procedure CreateDocumentType(C: TCall);
begin
  if not IsValidDoctypeName(C.Text(0)) then
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The provided doctype name (''' + C.Text(0) + ''') contains an ' +
      'invalid character.')
  else
    C.Return(TDocumentType.Create(TDOMImplementation(C.This).Document, C.Text(0), C.Text(1), C.Text(2)));
end;

{ Makes an XML document with a root element. The namespace decides which type it says it has. }
procedure CreateDocument(C: TCall);
var
  D: TDocument;
  Kind: UnicodeString;
  Name: TQualifiedName;
  Root: TElement;
begin
  Kind := 'application/xml';
  if NullableText(C) = kXHTMLNamespaceURI.Text then
    Kind := 'application/xhtml+xml'
  else if NullableText(C) = kSVGNamespaceURI.Text then
    Kind := 'image/svg+xml';
  D := NewDocument(TDOMImplementation(C.This).Document, iXMLDocument, Kind);
  Root := nil;
  if C.Text(1) <> '' then
  begin
    if not ParseQualifiedName(C, NullableText(C), C.Text(1), False, Name) then
      Exit;
    Root := CreateElementIn(D, Name);
  end;
  if C.Has(2) and not C.IsNull(2) then
    D.AppendChild(TNode(C.Obj(2)));
  if Root <> nil then
    D.AppendChild(Root);
  C.Return(D);
end;

{ A small complete page. }
procedure CreateHTMLDocument(C: TCall);
var
  D: TDocument;
  Title: TElement;
begin
  D := NewDocument(TDOMImplementation(C.This).Document, iHTMLDocument, 'text/html');
  ParseHTMLInto('<!doctype html><html><head></head><body></body></html>', D, False);
  if C.Has(0) then
  begin
    Title := D.CreateElement(THTMLTag.kTitleTag);
    D.Head.AppendChild(Title);
    Title.AppendChild(TText.Create(D, C.Text(0)));
  end;
  C.Return(D);
end;

procedure NewParser(C: TCall); begin C.Return(TDOMParser.Create); end;
procedure NewSerializer(C: TCall); begin C.Return(TXMLSerializer.Create); end;
procedure ParseFromString(C: TCall); begin C.Return(ParsePage(C.Realm, TextOf(C.Args[0]^), C.Text(1))); end;

{ Document.parseHTMLUnsafe(text): also makes shadow trees out of templates. The page has no address. }
procedure ParseUnsafe(C: TCall);
var
  Document: TDocument;
begin
  Document := ParsePage(C.Realm, TextOf(C.Args[0]^), 'text/html', True);
  Document.Url := 'about:blank';
  Document.BaseUrl := '';
  C.Return(Document);
end;

procedure SerializeToString(C: TCall); begin C.ReturnText(XMLOf(TNode(C.Obj(0)), False)); end;

{ Says which procedure stands behind which member. }
procedure RegisterDOMMethods;
begin
  Getter(Node_nodeType, GetNodeType);
  Getter(Node_nodeName, GetNodeName);
  Getter(Node_baseURI, GetBaseURI);
  Getter(Node_isConnected, GetIsConnected);
  Getter(Node_ownerDocument, GetOwnerDocument);
  Getter(Node_parentNode, GetParentNode);
  Getter(Node_parentElement, GetParentElement);
  Getter(Node_childNodes, GetChildNodes);
  Getter(Node_firstChild, GetFirstChild);
  Getter(Node_lastChild, GetLastChild);
  Getter(Node_previousSibling, GetPreviousSibling);
  Getter(Node_nextSibling, GetNextSibling);
  Attribute(Node_nodeValue, GetNodeValue, SetNodeValue);
  Attribute(Node_textContent, GetTextContent, SetTextContent);
  Method(Node_appendChild, AppendChild);
  Method(Node_cloneNode, CloneNode);
  Method(Node_compareDocumentPosition, Compare);
  Method(Node_contains, ContainsNode);
  Method(Node_getRootNode, GetRootNode);
  Method(Node_hasChildNodes, HasChildNodes);
  Method(Node_insertBefore, InsertBefore);
  Method(Node_isDefaultNamespace, IsDefaultNamespace);
  Method(Node_isEqualNode, IsEqual);
  Method(Node_isSameNode, IsSame);
  Method(Node_lookupNamespaceURI, LookupNamespaceURI);
  Method(Node_lookupPrefix, LookupPrefix);
  Method(Node_normalize, Normalize);
  Method(Node_removeChild, RemoveChild);
  Method(Node_replaceChild, ReplaceChild);

  Getter(ParentNode_children, GetChildren);
  Getter(ParentNode_firstElementChild, GetFirstElementChild);
  Getter(ParentNode_lastElementChild, GetLastElementChild);
  Getter(ParentNode_childElementCount, GetChildCount);
  Method(ParentNode_append, Append);
  Method(ParentNode_prepend, Prepend);
  Method(ParentNode_replaceChildren, ReplaceChildren);
  Method(ParentNode_moveBefore, MoveBefore);
  Method(ParentNode_querySelector, QuerySelector);
  Method(ParentNode_querySelectorAll, QuerySelectorAll);
  Method(ChildNode_before, Before);
  Method(ChildNode_after, After);
  Method(ChildNode_replaceWith, ReplaceWith);
  Method(ChildNode_remove, Remove);
  Getter(NonDocumentTypeChildNode_previousElementSibling, GetPreviousElement);
  Getter(NonDocumentTypeChildNode_nextElementSibling, GetNextElement);
  Method(NonElementParentNode_getElementById, GetElementById_);

  Getter(Element_namespaceURI, GetNamespaceURI);
  Getter(Element_prefix, GetPrefix);
  Getter(Element_localName, GetLocalName);
  Getter(Element_tagName, GetTagName);
  Attribute(Element_classList, GetClassList, nil);
  Attribute(Element_part, GetPartList, nil);
  Getter(Element_attributes, GetAttributes);
  Method(Element_hasAttributes, HasAttributes);
  Method(Element_getAttributeNames, GetAttributeNames);
  Method(Element_getAttribute, GetAttribute);
  Method(Element_getAttributeNS, GetAttributeNS);
  Method(Element_setAttribute, SetAttribute);
  Method(Element_setAttributeNS, SetAttributeNS);
  Method(Element_removeAttribute, RemoveAttribute);
  Method(Element_removeAttributeNS, RemoveAttributeNS);
  Method(Element_toggleAttribute, ToggleAttribute);
  Method(Element_hasAttribute, HasAttribute_);
  Method(Element_hasAttributeNS, HasAttributeNS);
  Method(Element_getAttributeNode, GetAttributeNode);
  Method(Element_getAttributeNodeNS, GetAttributeNodeNS);
  Method(Element_setAttributeNode, SetAttributeNode);
  Method(Element_setAttributeNodeNS, SetAttributeNode);
  Method(Element_removeAttributeNode, RemoveAttributeNode);
  Method(Element_closest, Closest);
  Method(Element_matches, MatchesSelector);
  Method(Element_webkitMatchesSelector, MatchesSelector);
  Method(Element_getElementsByTagName, ByTagName);
  Method(Element_getElementsByTagNameNS, ByTagNameNS);
  Method(Element_getElementsByClassName, ByClassName);
  Method(Element_insertAdjacentElement, InsertAdjacentElement);
  Method(Element_insertAdjacentText, InsertAdjacentText);
  Method(Element_insertAdjacentHTML, InsertAdjacentHTML);
  Attribute(Element_innerHTML, GetInnerHTML, SetInnerHTML);
  Attribute(Element_outerHTML, GetOuterHTML, SetOuterHTML);
  Method(Element_getHTML, GetHTML);
  Method(Element_setHTMLUnsafe, SetInnerHTML);
  Getter(Element_shadowRoot, GetShadowRoot);
  Getter(Element_assignedSlot, GetAssignedSlot);
  Getter(Element_customElementRegistry, GetRegistry);
  Method(Element_attachShadow, AttachShadow);

  Getter(Attr_namespaceURI, GetAttrNamespace);
  Getter(Attr_prefix, GetAttrPrefix);
  Getter(Attr_localName, GetAttrLocalName);
  Getter(Attr_name, GetAttrName);
  Attribute(Attr_value, GetAttrValue, SetAttrValue);
  Getter(Attr_ownerElement, GetAttrElement);
  Getter(Attr_specified, ReturnTrue);

  Attribute(CharacterData_data, GetData, SetData);
  Getter(CharacterData_length, GetDataLength);
  Method(CharacterData_substringData, SubstringData);
  Method(CharacterData_appendData, AppendData);
  Method(CharacterData_insertData, InsertData);
  Method(CharacterData_deleteData, DeleteData);
  Method(CharacterData_replaceData, ReplaceData);
  Getter(Text_wholeText, GetWholeText);
  Getter(Text_assignedSlot, GetAssignedSlot);
  Method(Text_splitText, SplitText);
  Method(Text_constructor, NewText_);
  Method(Comment_constructor, NewComment);
  Method(DocumentFragment_constructor, NewFragment);
  Getter(ProcessingInstruction_target, GetTarget);
  Getter(DocumentType_name, GetDoctypeName);
  Getter(DocumentType_publicId, GetPublicId);
  Getter(DocumentType_systemId, GetSystemId);
  Method(Range_createContextualFragment, CreateContextualFragment);

  Getter(ShadowRoot_mode, GetMode);
  Getter(ShadowRoot_host, GetHost);
  Getter(ShadowRoot_delegatesFocus, GetDelegatesFocus);
  Getter(ShadowRoot_slotAssignment, GetSlotAssignment);
  Getter(ShadowRoot_serializable, GetSerializable);
  Getter(ShadowRoot_clonable, GetClonable);
  Attribute(ShadowRoot_innerHTML, GetInnerHTML, SetInnerHTML);
  Method(ShadowRoot_getHTML, GetHTML);
  Method(ShadowRoot_setHTMLUnsafe, SetInnerHTML);
  Getter(DocumentOrShadowRoot_customElementRegistry, GetRegistry);
  Method(HTMLSlotElement_assign, AssignSlot);
  Method(HTMLSlotElement_assignedNodes, AssignedNodes_);
  Method(HTMLSlotElement_assignedElements, AssignedElements);

  Method(Document_constructor, NewDocument_);
  Getter(Document_implementation, GetImplementation);
  Getter(Document_URL, GetURL);
  Getter(Document_documentURI, GetURL);
  Getter(Document_compatMode, GetCompatMode);
  Getter(Document_characterSet, GetCharacterSet);
  Getter(Document_charset, GetCharacterSet);
  Getter(Document_inputEncoding, GetCharacterSet);
  Getter(Document_contentType, GetContentType);
  Getter(Document_doctype, GetDoctype);
  Getter(Document_documentElement, GetDocumentElement);
  Getter(Document_head, GetHead);
  Attribute(Document_body, GetBody, SetBody);
  Attribute(Document_title, GetTitle, SetTitle);
  Attribute(Document_dir, GetDir, SetDir);
  Method(Document_getElementsByTagName, ByTagName);
  Method(Document_getElementsByTagNameNS, ByTagNameNS);
  Method(Document_getElementsByClassName, ByClassName);
  Method(Document_getElementsByName, ByName);
  Method(Document_createElement, CreateElement);
  Method(Document_createElementNS, CreateElementNS);
  Method(Document_createDocumentFragment, CreateFragment);
  Method(Document_createTextNode, CreateText);
  Method(Document_createCDATASection, CreateCDATA);
  Method(Document_createComment, CreateComment);
  Method(Document_createProcessingInstruction, CreateInstruction);
  Method(Document_createAttribute, CreateAttribute);
  Method(Document_createAttributeNS, CreateAttributeNS);
  Method(Document_createEvent, CreateEvent);
  Method(Document_createRange, CreateRange);
  Method(Document_importNode, ImportNode);
  Method(Document_adoptNode, AdoptNode);
  Getter(Document_images, GetImages);
  Getter(Document_embeds, GetEmbeds);
  Getter(Document_plugins, GetEmbeds);
  Getter(Document_links, GetLinks);
  Getter(Document_forms, GetForms);
  Getter(Document_scripts, GetScripts);
  Getter(Document_anchors, GetAnchors);
  Getter(Document_applets, GetApplets);
  Getter(Document_xmlEncoding, GetXMLEncoding);
  Attribute(Document_xmlVersion, GetXMLVersion, SetXMLVersion);
  Attribute(Document_xmlStandalone, GetXMLStandalone, SetXMLStandalone);
  Attribute(Document_fgColor, GetFgColor, SetFgColor);
  Attribute(Document_bgColor, GetBgColor, SetBgColor);
  Attribute(Document_linkColor, GetLinkColor, SetLinkColor);
  Attribute(Document_vlinkColor, GetVlinkColor, SetVlinkColor);
  Attribute(Document_alinkColor, GetAlinkColor, SetAlinkColor);
  Method(Document_clear, DoNothing);
  Method(Document_captureEvents, DoNothing);
  Method(Document_releaseEvents, DoNothing);
  Method(Document_parseHTMLUnsafe, ParseUnsafe);

  Method(DOMImplementation_createDocument, CreateDocument);
  Method(DOMImplementation_createDocumentType, CreateDocumentType);
  Method(DOMImplementation_createHTMLDocument, CreateHTMLDocument);
  Method(DOMImplementation_hasFeature, ReturnTrue);
  Method(DOMParser_constructor, NewParser);
  Method(DOMParser_parseFromString, ParseFromString);
  Method(XMLSerializer_constructor, NewSerializer);
  Method(XMLSerializer_serializeToString, SerializeToString);
end;

end.
