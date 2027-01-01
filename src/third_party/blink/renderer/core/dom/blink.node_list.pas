{ blink.node_list - lists of nodes that scripts see: NodeList, HTMLCollection, DOMTokenList, NamedNodeMap and
  DOMStringMap. After core/dom/live_node_list.*, static_node_list.h, child_node_list.*, dom_token_list.*,
  named_node_map.*, dataset_dom_string_map.* and core/html/html_collection.* of Blink, Chromium 150.0.7871.323.
  Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2003-2012 Apple Inc., 2010-2014 Google Inc. and others. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: a live list finds all its nodes at once, and again when any tree has changed since. }
unit blink.node_list;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  { One that never changes, such as that of querySelectorAll. The live ones descend from it. }
  TNodeList = class(TScriptWrappable)
  protected
    FNodes: TNodes;
    { before anybody looks }
    procedure Update; virtual;
    function GetItem(Index: LongInt): TNode;
  public
    constructor Create(const Nodes: TNodes);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Count: LongInt;
    property Items[Index: LongInt]: TNode read GetItem; default;
  end;

  TLiveList = class;
  { Does this node belong to the list? }
  TNodeTest = function(List: TLiveList; Node: TNode): Boolean;
  { For lists that do not follow the tree, such as the controls of a form: finds them all. }
  TNodeCollector = procedure(List: TLiveList; var Nodes: TNodes);

  { what is below Root and fits, always as it is now }
  TLiveList = class(TNodeList)
  private
    { What DOMVersion was when the nodes were found. }
    FVersion: QWord;
    FIsRead: Boolean;
    FInterface: LongInt;
  protected
    procedure Update; override;
  public
    Root: TContainerNode;
    Test: TNodeTest;
    { finds the nodes in another way }
    Collector: TNodeCollector;
    { only the children }
    IsFlat: Boolean;
    { what Test compares with }
    Name, LowerName, NamespaceURI: UnicodeString;
    Names: TNameArray;
    constructor Create(AInterface: LongInt; ARoot: TContainerNode; ATest: TNodeTest; AIsFlat: Boolean = False);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { by the id, or of elements of HTML by the name }
    function Named(const AName: UnicodeString): TElement;
    property Interface_: LongInt read FInterface;
  end;

  TDOMTokenList = class(TScriptWrappable)
  private
    { The attribute as it was when the tokens were read from it. If it is another one by now, they are read again. }
    FText: TAtomicString;
    FTokens: TNameArray;
    FIsRead: Boolean;
    function GetTokens: TNameArray;
  public
    Element: TElement;
    Attribute: TQualifiedName;
    { which of them the browser knows; nil if that has no sense here }
    Supported: function(const Token: UnicodeString): Boolean;
    constructor Create(AElement: TElement; const AAttribute: TQualifiedName);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Contains(const Token: UnicodeString): Boolean;
    procedure SetTokens(const Tokens: TNameArray);
    property Tokens: TNameArray read GetTokens;
  end;

  { element.attributes. It keeps nothing itself but asks the element. }
  TNamedNodeMap = class(TScriptWrappable)
  public
    Element: TElement;
    constructor Create(AElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { element.dataset, which is only another view on the attributes that begin with data-. }
  TDOMStringMap = class(TScriptWrappable)
  public
    Element: TElement;
    constructor Create(AElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

{ the live list that a node has under this name; made at first }
function LiveListOf(Root: TContainerNode; const Part: UnicodeString; Interface_: LongInt; Test: TNodeTest;
  IsFlat: Boolean = False): TLiveList;
function ElementsByTagName(Root: TContainerNode; const Name: UnicodeString): TLiveList;
function ElementsByTagNameNS(Root: TContainerNode; const NamespaceURI, LocalName: UnicodeString): TLiveList;
function ElementsByClassName(Root: TContainerNode; const Names: UnicodeString): TLiveList;
function ChildNodesOf(Node: TNode): TNodeList;
function ChildrenOf(Node: TContainerNode): TLiveList;
{ of class, rel and the like }
function TokenListOf(Element: TElement; const Attribute: TQualifiedName): TDOMTokenList;
{ words between spaces, each once }
function SplitTokens(const Text: UnicodeString): TNameArray;
{ setAttributeNode. It may throw }
procedure PutAttributeNode(C: TCall; Element: TElement; Attr: TAttr);
procedure RegisterNodeLists;

implementation

uses
  v8.objects, blink.idl, blink.string_functions, blink.attribute;

{ Words between spaces, each once and in the order in which they came. }
function SplitTokens(const Text: UnicodeString): TNameArray;
var
  I, First: LongInt;
  Token, Other: UnicodeString;
  IsNew: Boolean;
begin
  Result := nil;
  I := 1;
  while I <= Length(Text) do
  begin
    while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do
      Inc(I);
    First := I;
    while (I <= Length(Text)) and not IsHTMLSpace(Text[I]) do
      Inc(I);
    if I = First then
      Break;
    Token := Copy(Text, First, I - First);
    IsNew := True;
    for Other in Result do
      if Other = Token then
        IsNew := False;
    if IsNew then
      Insert(Token, Result, Length(Result));
  end;
end;

{ --- TNodeList --- }

{ Nodes are kept as they are given. }
constructor TNodeList.Create(const Nodes: TNodes);
begin
  FNodes := Nodes;
end;

procedure TNodeList.Trace(Visitor: TVisitor);
var
  Node: TNode;
begin
  inherited Trace(Visitor);
  for Node in FNodes do
    Visitor.Trace(Node);
end;

function TNodeList.IdlInterface: LongInt;
begin
  Result := iNodeList;
end;

{ Nothing to do for a list that never changes. }
procedure TNodeList.Update;
begin
end;

{ Asks for an update first, as any look at a live list does. }
function TNodeList.Count: LongInt;
begin
  Update;
  Result := Length(FNodes);
end;

{ nil if there is no such place. }
function TNodeList.GetItem(Index: LongInt): TNode;
begin
  Update;
  if (Index < 0) or (Index >= Length(FNodes)) then
    Exit(nil);
  Result := FNodes[Index];
end;

{ --- TLiveList --- }

{ Finds nothing yet: many lists are made and never looked at. }
constructor TLiveList.Create(AInterface: LongInt; ARoot: TContainerNode; ATest: TNodeTest; AIsFlat: Boolean);
begin
  FInterface := AInterface;
  Root := ARoot;
  Test := ATest;
  IsFlat := AIsFlat;
end;

{ The nodes that were found are traced by the ancestor. The root stays as long as the list, as scripts may keep only the
  list. }
procedure TLiveList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Root);
end;

{ NodeList, HTMLCollection, or one of those that descend from it. }
function TLiveList.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

{ Finds the nodes again if any tree has changed since the last time. Asking for one after the other in a loop that
  changes nothing goes through the tree only once. }
procedure TLiveList.Update;
var
  Node: TNode;
  Used: LongInt;
begin
  if FIsRead and (FVersion = DOMVersion) then
    Exit;
  FIsRead := True;
  FVersion := DOMVersion;
  { This list has its own way. }
  if Assigned(Collector) then
  begin
    FNodes := nil;
    Collector(Self, FNodes);
    Exit;
  end;
  FNodes := nil;
  Used := 0;
  { Else the children, or all that is below the root, with what the test lets pass. }
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if not Assigned(Test) or Test(Self, Node) then
    begin
      if Used = Length(FNodes) then
        SetLength(FNodes, Used * 2 + 8);
      FNodes[Used] := Node;
      Inc(Used);
    end;
    if IsFlat then
      Node := Node.NextSibling
    else
      Node := NextNode(Node, Root);
  end;
  SetLength(FNodes, Used);
end;

{ As the standard has it for collections: first by the id over all of them, and only then by the name. }
function TLiveList.Named(const AName: UnicodeString): TElement;
var
  Node: TNode;
begin
  Result := nil;
  if AName = '' then
    Exit;
  Update;
  for Node in FNodes do
    if TElement(Node).GetIdAttribute.Text = AName then
      Exit(TElement(Node));
  for Node in FNodes do
    if Node.IsHTMLElement and (TElement(Node).GetAttribute(THTMLAttr.kNameAttr).Text = AName) then
      Exit(TElement(Node));
end;

{ Lists are kept with the node, so a script that asks twice gets the same object, as it should. }
function LiveListOf(Root: TContainerNode; const Part: UnicodeString; Interface_: LongInt; Test: TNodeTest;
  IsFlat: Boolean): TLiveList;
begin
  Result := TLiveList(Root.Parts[Part]);
  if Result = nil then
  begin
    Result := TLiveList.Create(Interface_, Root, Test, IsFlat);
    Root.Parts[Part] := Result;
  end;
end;

{ The test of getElementsByTagName. In an HTML document, elements of HTML are compared with the name in small letters,
  and all others with the name as it was given. }
function HasQualifiedName(List: TLiveList; Node: TNode): Boolean;
var
  Name: UnicodeString;
begin
  if not Node.IsElementNode then
    Exit(False);
  if List.Name = '*' then
    Exit(True);
  { With the prefix, if it has one. }
  if TElement(Node).Prefix.IsEmpty then
    Name := TElement(Node).LocalName
  else
    Name := TElement(Node).TagQName.ToString;
  if Node.IsHTMLElement and not Node.GetDocument.IsXML then
    Result := Name = List.LowerName
  else
    Result := Name = List.Name;
end;

{ The test of getElementsByTagNameNS. An asterisk stands for any. }
function HasNameNS(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsElementNode and ((List.NamespaceURI = '*') or (List.NamespaceURI =
    TElement(Node).NamespaceURI.Text)) and ((List.Name = '*') or (List.Name = TElement(Node).LocalName.Text));
end;

{ The test of getElementsByClassName: it has to have all the names. In quirks mode capitals make no difference. }
function HasClasses(List: TLiveList; Node: TNode): Boolean;
var
  Name, Has: UnicodeString;
  I: LongInt;
  Found: Boolean;
begin
  if not Node.IsElementNode or (List.Names = nil) then
    Exit(False);
  for Name in List.Names do
  begin
    Found := False;
    for I := 0 to TElement(Node).ClassList^.Size - 1 do
    begin
      Has := TElement(Node).ClassNames[I].Text;
      if (Has = Name) or (Node.GetDocument.InQuirksMode and EqualIgnoringAsciiCase(Has, Name)) then
        Found := True;
    end;
    if not Found then
      Exit(False);
  end;
  Result := True;
end;

{ The test of children. }
function IsElement(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsElementNode;
end;

{ The name is part of the key under which the list is kept, so each name has its own list. }
function ElementsByTagName(Root: TContainerNode; const Name: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'tag ' + Name, iHTMLCollection, HasQualifiedName);
  Result.Name := Name;
  Result.LowerName := ToAsciiLowerString(Name);
end;

{ The name comes first in the key, as it has no spaces in it. }
function ElementsByTagNameNS(Root: TContainerNode; const NamespaceURI, LocalName: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'tagns ' + LocalName + ' ' + NamespaceURI, iHTMLCollection, HasNameNS);
  Result.Name := LocalName;
  Result.NamespaceURI := NamespaceURI;
end;

{ The names are split only once. }
function ElementsByClassName(Root: TContainerNode; const Names: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'class ' + Names, iHTMLCollection, HasClasses);
  if Result.Names = nil then
    Result.Names := SplitTokens(Names);
end;

{ Nodes that can have no children have an empty list, but always the same one. }
function ChildNodesOf(Node: TNode): TNodeList;
begin
  if Node is TContainerNode then
    Exit(LiveListOf(TContainerNode(Node), 'childNodes', iNodeList, nil, True));
  Result := TNodeList(Node.Parts['childNodes']);
  if Result = nil then
  begin
    Result := TNodeList.Create(nil);
    Node.Parts['childNodes'] := Result;
  end;
end;

{ Only the elements among the children. }
function ChildrenOf(Node: TContainerNode): TLiveList;
begin
  Result := LiveListOf(Node, 'children', iHTMLCollection, IsElement, True);
end;

{ For list.length and for loops of V8 over the list. }
function ListLength(Obj: TScriptWrappable): LongWord;
begin
  Result := TNodeList(Obj).Count;
end;

procedure GetLength(C: TCall); begin C.ReturnInt(TNodeList(C.This).Count); end;

{ list.item() and list[0] }
procedure GetListItem(C: TCall);
begin
  if C.Int(0) >= TNodeList(C.This).Count then
    C.ReturnNull
  else
    C.Return(TNodeList(C.This)[C.Int(0)]);
end;

{ The names under which a collection has its elements, each once, for Object.keys and the like. }
function CollectionNames(Obj: TScriptWrappable): TNameArray;
var
  I: LongInt;
  Element: TElement;

  procedure Add(const Name: UnicodeString);
  var
    Other: UnicodeString;
  begin
    if Name = '' then
      Exit;
    for Other in Result do
      if Other = Name then
        Exit;
    Insert(Name, Result, Length(Result));
  end;

begin
  Result := nil;
  for I := 0 to TNodeList(Obj).Count - 1 do
  begin
    Element := TElement(TNodeList(Obj)[I]);
    Add(Element.GetIdAttribute);
    if Element.IsHTMLElement then
      Add(Element.GetAttribute(THTMLAttr.kNameAttr));
  end;
end;

{ collection.namedItem() }
procedure NamedItem(C: TCall);
begin
  C.Return(TLiveList(C.This).Named(C.Text(0)));
end;

{ collection.foo. IsMissing lets V8 look on, at the prototype. }
procedure NamedGetter(C: TCall);
var
  E: TElement;
begin
  E := TLiveList(C.This).Named(C.Text(0));
  if E = nil then
    C.IsMissing := True
  else
    C.Return(E);
end;

{ --- TDOMTokenList --- }

{ It belongs to one attribute of one element. }
constructor TDOMTokenList.Create(AElement: TElement; const AAttribute: TQualifiedName);
begin
  Element := AElement;
  Attribute := AAttribute;
end;

procedure TDOMTokenList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

function TDOMTokenList.IdlInterface: LongInt;
begin
  Result := iDOMTokenList;
end;

{ Reads the attribute only if its text has changed. }
function TDOMTokenList.GetTokens: TNameArray;
var
  Text: TAtomicString;
begin
  Text := Element.GetAttribute(Attribute);
  if not FIsRead or (Text <> FText) then
  begin
    FIsRead := True;
    FText := Text;
    FTokens := SplitTokens(Text);
  end;
  Result := FTokens;
end;

{ Capitals count, as they do for classes. }
function TDOMTokenList.Contains(const Token: UnicodeString): Boolean;
var
  Other: UnicodeString;
begin
  for Other in Tokens do
    if Other = Token then
      Exit(True);
  Result := False;
end;

{ The update steps of the DOM standard: writes the attribute anew, with one space between the words. If there is none
  and it would be empty, it stays away. }
procedure TDOMTokenList.SetTokens(const Tokens: TNameArray);
var
  Text, Token: UnicodeString;
begin
  if (Tokens = nil) and not Element.HasAttribute(Attribute) then
    Exit;
  Text := '';
  for Token in Tokens do
    if Text = '' then
      Text := Token
    else
      Text := Text + ' ' + Token;
  Element.SetAttribute(Attribute, TAtomicString.Create(Text));
end;

{ Kept with the element, like the lists above. }
function TokenListOf(Element: TElement; const Attribute: TQualifiedName): TDOMTokenList;
var
  Part: UnicodeString;
begin
  Part := 'tokens ' + Attribute.LocalName.Text;
  Result := TDOMTokenList(Element.Parts[Part]);
  if Result = nil then
  begin
    Result := TDOMTokenList.Create(Element, Attribute);
    Element.Parts[Part] := Result;
  end;
end;

{ Are arguments From to To_ tokens? All are looked at for an empty one first, as this error counts for more. }
function CheckTokens(C: TCall; From, To_: LongInt): Boolean;
var
  I, J: LongInt;
begin
  for I := From to To_ do
    if C.Text(I) = '' then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The token provided must not be empty.');
      Exit(False);
    end;
  for I := From to To_ do
    for J := 1 to Length(C.Text(I)) do
      if IsHTMLSpace(C.Text(I)[J]) then
      begin
        C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The token provided (''' + C.Text(I) +
          ''') contains HTML space characters, which are not valid in tokens.');
        Exit(False);
      end;
  Result := True;
end;

{ Adds one that is not there yet. }
procedure Put(var Tokens: TNameArray; const Token: UnicodeString);
var
  Other: UnicodeString;
begin
  for Other in Tokens do
    if Other = Token then
      Exit;
  Insert(Token, Tokens, Length(Tokens));
end;

{ Removes one, if it is there. }
procedure Take(var Tokens: TNameArray; const Token: UnicodeString);
var
  I: LongInt;
begin
  for I := 0 to High(Tokens) do
    if Tokens[I] = Token then
    begin
      Delete(Tokens, I, 1);
      Exit;
    end;
end;

{ classList.add. It changes a copy and writes that, and even if nothing is new the attribute is written, which observers
  can see. }
procedure AddTokens(C: TCall);
var
  T: TNameArray;
  I: LongInt;
begin
  if not CheckTokens(C, 0, C.Count - 1) then
    Exit;
  T := Copy(TDOMTokenList(C.This).Tokens);
  for I := 0 to C.Count - 1 do
    Put(T, C.Text(I));
  TDOMTokenList(C.This).SetTokens(T);
end;

{ classList.remove }
procedure RemoveTokens(C: TCall);
var
  T: TNameArray;
  I: LongInt;
begin
  if not CheckTokens(C, 0, C.Count - 1) then
    Exit;
  T := Copy(TDOMTokenList(C.This).Tokens);
  for I := 0 to C.Count - 1 do
    Take(T, C.Text(I));
  TDOMTokenList(C.This).SetTokens(T);
end;

{ classList.toggle. The second argument says what it must be afterwards. It gives back whether the token is there then.
  }
procedure ToggleToken(C: TCall);
var
  List: TDOMTokenList;
  T: TNameArray;
begin
  if not CheckTokens(C, 0, 0) then
    Exit;
  List := TDOMTokenList(C.This);
  T := Copy(List.Tokens);
  if List.Contains(C.Text(0)) then
  begin
    if not C.Has(1) or not C.Flag(1) then
    begin
      Take(T, C.Text(0));
      List.SetTokens(T);
      C.ReturnFlag(False);
    end
    else
      C.ReturnFlag(True);
  end
  else if not C.Has(1) or C.Flag(1) then
  begin
    Put(T, C.Text(0));
    List.SetTokens(T);
    C.ReturnFlag(True);
  end
  else
    C.ReturnFlag(False);
end;

{ classList.replace. The new one takes the place of the first of both that is there, and the other one goes. }
procedure ReplaceToken(C: TCall);
var
  List: TDOMTokenList;
  T: TNameArray;
  I, Place: LongInt;
begin
  if not CheckTokens(C, 0, 1) then
    Exit;
  List := TDOMTokenList(C.This);
  if not List.Contains(C.Text(0)) then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  T := Copy(List.Tokens);
  Place := -1;
  I := 0;
  while I < Length(T) do
    if (T[I] = C.Text(0)) or (T[I] = C.Text(1)) then
    begin
      if Place < 0 then
        Place := I
      else
      begin
        Delete(T, I, 1);
        Continue;
      end;
      Inc(I);
    end
    else
      Inc(I);
  T[Place] := C.Text(1);
  List.SetTokens(T);
  C.ReturnFlag(True);
end;

{ Only lists such as link.relList know which words the browser understands. }
procedure SupportsToken(C: TCall);
begin
  if not Assigned(TDOMTokenList(C.This).Supported) then
    C.ThrowType('DOMTokenList has no supported tokens.')
  else
    C.ReturnFlag(TDOMTokenList(C.This).Supported(ToAsciiLowerString(C.Text(0))));
end;

procedure ContainsToken(C: TCall); begin C.ReturnFlag(TDOMTokenList(C.This).Contains(C.Text(0))); end;

function TokenCount(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TDOMTokenList(Obj).Tokens);
end;

procedure GetTokenCount(C: TCall); begin C.ReturnInt(TokenCount(C.This)); end;

procedure GetToken(C: TCall);
begin
  if C.Int(0) >= Length(TDOMTokenList(C.This).Tokens) then
    C.ReturnNull
  else
    C.ReturnText(TDOMTokenList(C.This).Tokens[C.Int(0)]);
end;

{ list.value and toString: the attribute as it is written. }
procedure GetTokenText(C: TCall);
begin
  C.ReturnText(TDOMTokenList(C.This).Element.GetAttribute(TDOMTokenList(C.This).Attribute));
end;

{ list.value = text }
procedure SetTokenText(C: TCall);
begin
  TDOMTokenList(C.This).Element.SetAttribute(TDOMTokenList(C.This).Attribute, TAtomicString.Create(C.Text(0)));
end;

{ --- TNamedNodeMap --- }

{ One for each element, made when a script asks for it. }
constructor TNamedNodeMap.Create(AElement: TElement);
begin
  Element := AElement;
end;

procedure TNamedNodeMap.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

function TNamedNodeMap.IdlInterface: LongInt;
begin
  Result := iNamedNodeMap;
end;

{ An Attr can belong to one element at a time. }
procedure PutAttributeNode(C: TCall; Element: TElement; Attr: TAttr);
begin
  if (Attr.Element <> nil) and (Attr.Element <> Element) then
    C.Throw(TDOMExceptionCode.kInUseAttributeError, 'The node provided is an attribute node that is already an ' +
      'attribute of another Element; attribute nodes must be explicitly cloned.')
  else
    C.Return(Element.SetAttrNode(Attr));
end;

function MapLength(Obj: TScriptWrappable): LongWord;
begin
  Result := TNamedNodeMap(Obj).Element.AttributeList^.Size;
end;

procedure GetMapLength(C: TCall); begin C.ReturnInt(MapLength(C.This)); end;

{ An Attr object is made only when somebody asks for one. }
procedure GetMapItem(C: TCall);
begin
  if C.Int(0) >= MapLength(C.This) then
    C.ReturnNull
  else
    C.Return(TNamedNodeMap(C.This).Element.AttrNode(TNamedNodeMap(C.This).Element.Attributes[C.Int(0)].Name));
end;

{ The attribute with the name that is the first argument, or nil. }
function NamedAttribute(C: TCall): TAttr;
var
  E: TElement;
  I: LongInt;
begin
  E := TNamedNodeMap(C.This).Element;
  I := E.AttributeIndex(C.Text(0));
  if I < 0 then
    Exit(nil);
  Result := E.AttrNode(E.Attributes[I].Name);
end;

{ The names of all attributes, but without those that an element of HTML could not find again: it looks for small
  letters only. }
function MapNames(Obj: TScriptWrappable): TNameArray;
var
  E: TElement;
  I: LongInt;
  Name: UnicodeString;
begin
  E := TNamedNodeMap(Obj).Element;
  Result := nil;
  for I := 0 to E.AttributeList^.Size - 1 do
  begin
    Name := E.Attributes[I].Name.ToString;
    if E.IsHTMLElement and not E.GetDocument.IsXML and HasAsciiUpper(Name) then
      Continue;
    Put(Result, Name);
  end;
end;

procedure GetNamedAttribute(C: TCall); begin C.Return(NamedAttribute(C)); end;

{ attributes.foo }
procedure NamedAttributeGetter(C: TCall);
begin
  C.Return(NamedAttribute(C));
  C.IsMissing := NamedAttribute(C) = nil;
end;

{ From the arguments namespace and local name. }
function NameNS(C: TCall): TQualifiedName;
begin
  Result := TQualifiedName.Create(NullAtom, TAtomicString.Create(C.Text(1)), TAtomicString.Create(C.Text(0)));
end;

procedure GetNamedNS(C: TCall);
begin
  C.Return(TNamedNodeMap(C.This).Element.AttrNode(NameNS(C)));
end;

procedure SetNamed(C: TCall);
begin
  PutAttributeNode(C, TNamedNodeMap(C.This).Element, TAttr(C.Obj(0)));
end;

{ Takes one away and gives it back. The error names what was asked for, which is the last argument. }
procedure RemoveNode(C: TCall; Attr: TAttr);
begin
  if Attr = nil then
  begin
    C.Throw(TDOMExceptionCode.kNotFoundError, 'No item with name ''' + C.Text(C.Count - 1) + ''' was found.');
    Exit;
  end;
  Attr.Element.RemoveAttribute(Attr.Name);
  C.Return(Attr);
end;

procedure RemoveNamed(C: TCall); begin RemoveNode(C, NamedAttribute(C)); end;
procedure RemoveNamedNS(C: TCall); begin RemoveNode(C, TNamedNodeMap(C.This).Element.AttrNode(NameNS(C))); end;

{ --- TDOMStringMap --- }

constructor TDOMStringMap.Create(AElement: TElement);
begin
  Element := AElement;
end;

procedure TDOMStringMap.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

function TDOMStringMap.IdlInterface: LongInt;
begin
  Result := iDOMStringMap;
end;

{ data-foo-bar is fooBar. False if the attribute is none of these. }
function NameOfAttribute(const Name: UnicodeString; out Key: UnicodeString): Boolean;
var
  I: LongInt;
begin
  Key := '';
  if not StartsWith(Name, 'data-') or HasAsciiUpper(Name) then
    Exit(False);
  I := 6;
  while I <= Length(Name) do
  begin
    if (Name[I] = '-') and (I < Length(Name)) and IsAsciiLower(Name[I + 1]) then
    begin
      Key := Key + ToAsciiUpper(Name[I + 1]);
      Inc(I);
    end
    else
      Key := Key + Name[I];
    Inc(I);
  end;
  Result := True;
end;

{ And back. False for a name that would not come back as it was: one with a small letter behind a hyphen. }
function AttributeOfName(const Key: UnicodeString; out Name: UnicodeString): Boolean;
var
  I: LongInt;
begin
  Name := 'data-';
  for I := 1 to Length(Key) do
    if IsAsciiUpper(Key[I]) then
      Name := Name + '-' + ToAsciiLower(Key[I])
    else
    begin
      if (Key[I] = '-') and (I < Length(Key)) and IsAsciiLower(Key[I + 1]) then
        Exit(False);
      Name := Name + Key[I];
    end;
  Result := True;
end;

{ All names in dataset, for Object.keys. }
function DataNames(Obj: TScriptWrappable): TNameArray;
var
  E: TElement;
  I: LongInt;
  Key: UnicodeString;
begin
  E := TDOMStringMap(Obj).Element;
  Result := nil;
  for I := 0 to E.AttributeList^.Size - 1 do
    if E.Attributes[I].NamespaceURI.IsEmpty and NameOfAttribute(E.Attributes[I].LocalName, Key) then
      Insert(Key, Result, Length(Result));
end;

{ dataset.foo }
procedure GetData(C: TCall);
var
  Name: UnicodeString;
  E: TElement;
begin
  E := TDOMStringMap(C.This).Element;
  if AttributeOfName(C.Text(0), Name) and E.HasAttribute(TQualifiedName.Create(TAtomicString.Create(Name))) then
    C.ReturnText(E.GetAttribute(TQualifiedName.Create(TAtomicString.Create(Name))))
  else
    C.IsMissing := True;
end;

{ Whether it can be the name of an attribute. }
function IsAttributeName(const Name: UnicodeString): Boolean;
var
  Ch: WideChar;
begin
  for Ch in Name do
    if IsHTMLSpace(Ch) or (Ch = #0) or (Ch = '/') or (Ch = '=') or (Ch = '>') then
      Exit(False);
  Result := Name <> '';
end;

{ dataset.foo = text }
procedure SetData(C: TCall);
var
  Name: UnicodeString;
begin
  if not AttributeOfName(C.Text(0), Name) then
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid property name.')
  else if not IsAttributeName(Name) then
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, '''' + Name + ''' is not a valid attribute name.')
  else
    TDOMStringMap(C.This).Element.SetAttribute(TQualifiedName.Create(TAtomicString.Create(Name)),
      TAtomicString.Create(C.Text(1)));
end;

{ delete dataset.foo is always fine, even if there was none. }
procedure DeleteData(C: TCall);
var
  Name: UnicodeString;
begin
  if AttributeOfName(C.Text(0), Name) then
    TDOMStringMap(C.This).Element.RemoveAttribute(TQualifiedName.Create(TAtomicString.Create(Name)));
  C.ReturnFlag(True);
end;

{ What V8 calls for list[0], list.name, setting, deleting and listing names: the special handlers of these interfaces. }
procedure RegisterNodeLists;
var
  H: PSpecialHandlers;
begin
  Getter(NodeList_length, GetLength);
  Method(NodeList_item, GetListItem);
  H := SpecialHandlers(iNodeList);
  H.Length := ListLength;
  H.Item := GetListItem;
  Getter(HTMLCollection_length, GetLength);
  Method(HTMLCollection_item, GetListItem);
  Method(HTMLCollection_namedItem, NamedItem);
  H := SpecialHandlers(iHTMLCollection);
  H.Length := ListLength;
  H.Item := GetListItem;
  H.Named := NamedGetter;
  H.Names := CollectionNames;

  Getter(DOMTokenList_length, GetTokenCount);
  Attribute(DOMTokenList_value, GetTokenText, SetTokenText);
  Method(DOMTokenList_item, GetToken);
  Method(DOMTokenList_contains, ContainsToken);
  Method(DOMTokenList_add, AddTokens);
  Method(DOMTokenList_remove, RemoveTokens);
  Method(DOMTokenList_toggle, ToggleToken);
  Method(DOMTokenList_replace, ReplaceToken);
  Method(DOMTokenList_supports, SupportsToken);
  H := SpecialHandlers(iDOMTokenList);
  H.Length := TokenCount;
  H.Item := GetToken;

  Getter(NamedNodeMap_length, GetMapLength);
  Method(NamedNodeMap_item, GetMapItem);
  Method(NamedNodeMap_getNamedItem, GetNamedAttribute);
  Method(NamedNodeMap_getNamedItemNS, GetNamedNS);
  Method(NamedNodeMap_setNamedItem, SetNamed);
  Method(NamedNodeMap_setNamedItemNS, SetNamed);
  Method(NamedNodeMap_removeNamedItem, RemoveNamed);
  Method(NamedNodeMap_removeNamedItemNS, RemoveNamedNS);
  H := SpecialHandlers(iNamedNodeMap);
  H.Length := MapLength;
  H.Item := GetMapItem;
  H.Named := NamedAttributeGetter;
  H.Names := MapNames;

  H := SpecialHandlers(iDOMStringMap);
  H.Named := GetData;
  H.SetNamed := SetData;
  H.DeleteNamed := DeleteData;
  H.Names := DataNames;
end;

end.
