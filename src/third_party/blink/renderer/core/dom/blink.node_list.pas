{ blink.node_list - lists of nodes that scripts see: NodeList, HTMLCollection, DOMTokenList, NamedNodeMap and
  DOMStringMap. After core/dom/live_node_list.*, static_node_list.h, child_node_list.*, dom_token_list.*,
  named_node_map.*, dataset_dom_string_map.* and core/html/html_collection.* of Blink, Chromium 150.0.7871.323.
  Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2003-2012 Apple Inc., 2010-2014 Google Inc. and others. Pascal
  version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: a live list finds all its nodes at once, and again when any tree has changed since. }
unit blink.node_list;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable, blink.v8_binding, blink.dom;

type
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
  TNodeTest = function(List: TLiveList; Node: TNode): Boolean;
  TNodeCollector = procedure(List: TLiveList; var Nodes: TNodes);

  { what is below Root and fits, always as it is now }
  TLiveList = class(TNodeList)
  private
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

  TNamedNodeMap = class(TScriptWrappable)
  public
    Element: TElement;
    constructor Create(AElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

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

procedure TNodeList.Update;
begin
end;

function TNodeList.Count: LongInt;
begin
  Update;
  Result := Length(FNodes);
end;

function TNodeList.GetItem(Index: LongInt): TNode;
begin
  Update;
  if (Index < 0) or (Index >= Length(FNodes)) then
    Exit(nil);
  Result := FNodes[Index];
end;

{ --- TLiveList --- }

constructor TLiveList.Create(AInterface: LongInt; ARoot: TContainerNode; ATest: TNodeTest; AIsFlat: Boolean);
begin
  FInterface := AInterface;
  Root := ARoot;
  Test := ATest;
  IsFlat := AIsFlat;
end;

procedure TLiveList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Root);
end;

function TLiveList.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

procedure TLiveList.Update;
var
  Node: TNode;
  Used: LongInt;
begin
  if FIsRead and (FVersion = DOMVersion) then
    Exit;
  FIsRead := True;
  FVersion := DOMVersion;
  if Assigned(Collector) then
  begin
    FNodes := nil;
    Collector(Self, FNodes);
    Exit;
  end;
  FNodes := nil;
  Used := 0;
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

function HasQualifiedName(List: TLiveList; Node: TNode): Boolean;
var
  Name: UnicodeString;
begin
  if not Node.IsElementNode then
    Exit(False);
  if List.Name = '*' then
    Exit(True);
  if TElement(Node).Prefix.IsEmpty then
    Name := TElement(Node).LocalName
  else
    Name := TElement(Node).TagQName.ToString;
  if Node.IsHTMLElement and not Node.GetDocument.IsXML then
    Result := Name = List.LowerName
  else
    Result := Name = List.Name;
end;

function HasNameNS(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsElementNode and ((List.NamespaceURI = '*') or (List.NamespaceURI =
    TElement(Node).NamespaceURI.Text)) and ((List.Name = '*') or (List.Name = TElement(Node).LocalName.Text));
end;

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
    for I := 0 to TElement(Node).ClassNames.Size - 1 do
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

function IsElement(List: TLiveList; Node: TNode): Boolean;
begin
  Result := Node.IsElementNode;
end;

function ElementsByTagName(Root: TContainerNode; const Name: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'tag ' + Name, iHTMLCollection, HasQualifiedName);
  Result.Name := Name;
  Result.LowerName := ToAsciiLowerString(Name);
end;

function ElementsByTagNameNS(Root: TContainerNode; const NamespaceURI, LocalName: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'tagns ' + LocalName + ' ' + NamespaceURI, iHTMLCollection, HasNameNS);
  Result.Name := LocalName;
  Result.NamespaceURI := NamespaceURI;
end;

function ElementsByClassName(Root: TContainerNode; const Names: UnicodeString): TLiveList;
begin
  Result := LiveListOf(Root, 'class ' + Names, iHTMLCollection, HasClasses);
  if Result.Names = nil then
    Result.Names := SplitTokens(Names);
end;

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

function ChildrenOf(Node: TContainerNode): TLiveList;
begin
  Result := LiveListOf(Node, 'children', iHTMLCollection, IsElement, True);
end;

function ListLength(Obj: TScriptWrappable): LongWord;
begin
  Result := TNodeList(Obj).Count;
end;

procedure GetLength(C: TCall); begin C.ReturnInt(TNodeList(C.This).Count); end;

procedure GetListItem(C: TCall);
begin
  if C.Int(0) >= TNodeList(C.This).Count then
    C.ReturnNull
  else
    C.Return(TNodeList(C.This)[C.Int(0)]);
end;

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

procedure NamedItem(C: TCall);
begin
  C.Return(TLiveList(C.This).Named(C.Text(0)));
end;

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

function TDOMTokenList.Contains(const Token: UnicodeString): Boolean;
var
  Other: UnicodeString;
begin
  for Other in Tokens do
    if Other = Token then
      Exit(True);
  Result := False;
end;

{ the update steps of the DOM standard }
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

{ arguments From to To_ are tokens }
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

procedure Put(var Tokens: TNameArray; const Token: UnicodeString);
var
  Other: UnicodeString;
begin
  for Other in Tokens do
    if Other = Token then
      Exit;
  Insert(Token, Tokens, Length(Tokens));
end;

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

procedure GetTokenText(C: TCall);
begin
  C.ReturnText(TDOMTokenList(C.This).Element.GetAttribute(TDOMTokenList(C.This).Attribute));
end;

procedure SetTokenText(C: TCall);
begin
  TDOMTokenList(C.This).Element.SetAttribute(TDOMTokenList(C.This).Attribute, TAtomicString.Create(C.Text(0)));
end;

{ --- TNamedNodeMap --- }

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
  Result := TNamedNodeMap(Obj).Element.Attributes.Size;
end;

procedure GetMapLength(C: TCall); begin C.ReturnInt(MapLength(C.This)); end;

procedure GetMapItem(C: TCall);
begin
  if C.Int(0) >= MapLength(C.This) then
    C.ReturnNull
  else
    C.Return(TNamedNodeMap(C.This).Element.AttrNode(TNamedNodeMap(C.This).Element.Attributes[C.Int(0)].Name));
end;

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

function MapNames(Obj: TScriptWrappable): TNameArray;
var
  E: TElement;
  I: LongInt;
  Name: UnicodeString;
begin
  E := TNamedNodeMap(Obj).Element;
  Result := nil;
  for I := 0 to E.Attributes.Size - 1 do
  begin
    Name := E.Attributes[I].Name.ToString;
    if E.IsHTMLElement and not E.GetDocument.IsXML and HasAsciiUpper(Name) then
      Continue;
    Put(Result, Name);
  end;
end;

procedure GetNamedAttribute(C: TCall); begin C.Return(NamedAttribute(C)); end;

procedure NamedAttributeGetter(C: TCall);
begin
  C.Return(NamedAttribute(C));
  C.IsMissing := NamedAttribute(C) = nil;
end;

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

{ data-foo-bar is fooBar }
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

function DataNames(Obj: TScriptWrappable): TNameArray;
var
  E: TElement;
  I: LongInt;
  Key: UnicodeString;
begin
  E := TDOMStringMap(Obj).Element;
  Result := nil;
  for I := 0 to E.Attributes.Size - 1 do
    if E.Attributes[I].NamespaceURI.IsEmpty and NameOfAttribute(E.Attributes[I].LocalName, Key) then
      Insert(Key, Result, Length(Result));
end;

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

{ whether it can be the name of an attribute }
function IsAttributeName(const Name: UnicodeString): Boolean;
var
  Ch: WideChar;
begin
  for Ch in Name do
    if IsHTMLSpace(Ch) or (Ch = #0) or (Ch = '/') or (Ch = '=') or (Ch = '>') then
      Exit(False);
  Result := Name <> '';
end;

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

procedure DeleteData(C: TCall);
var
  Name: UnicodeString;
begin
  if AttributeOfName(C.Text(0), Name) then
    TDOMStringMap(C.This).Element.RemoveAttribute(TQualifiedName.Create(TAtomicString.Create(Name)));
  C.ReturnFlag(True);
end;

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
