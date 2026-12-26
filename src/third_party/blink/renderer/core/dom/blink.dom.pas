{ blink.dom - a document and the nodes that it is made of. Ported from
  core/dom/node.h, .cc, container_node.h, .cc, element.h, .cc, document.h, .cc,
  document_type.h, document_fragment.h, shadow_root.h, flat_tree_traversal.h, character_data.h, .cc, text.h, .cc,
  comment.h, processing_instruction.h, node_traversal.h and
  element_traversal.h of Blink, Chromium 150.0.7871.323. Copyright (C) 1999
  Lars Knoll, 1999 Antti Koivisto, 2001 Peter Kelly, 2001 Dirk Mueller, 2006
  Samuel Weinig, 2003-2014 Apple Inc., 2008, 2009 Torch Mobile Inc., 2010, 2011
  Google Inc. and others; Pascal version copyright (c) 2026 telperion2025.
  LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:

  - All these classes know each other, which in Pascal takes one unit.
  - It holds what reading and showing a page needs: no events, scripts,
    mutation observers or live collections yet.
  - The only shadow trees are those of the browser itself, such as what is
    inside a text field. Who builds one gives each slot its nodes.
  - Attributes are always kept in the element. The original also has them as
    properties of the style and of animated SVG, and shares them.
  - An error that the original throws is a result False here. }
unit blink.dom;

{$mode delphi}{$H+}

interface

uses blink.heap, blink.vector, blink.atomic_string, blink.qualified_name, blink.attribute;

type
  TNodeType = (kNoNode, kElementNode, kAttributeNode, kTextNode, kCdataSectionNode, kEntityReferenceNode,
    kEntityNode, kProcessingInstructionNode, kCommentNode, kDocumentNode, kDocumentTypeNode,
    kDocumentFragmentNode);

  TCompatibilityMode = (kQuirksMode, kLimitedQuirksMode, kNoQuirksMode);

  TNodeFlag = (kIsContainerFlag, kIsConnectedFlag, kIsFinishedParsingChildrenFlag, kIsLinkFlag,
    kCreatedByParserFlag, kHasDuplicateAttributesFlag, kIsInShadowTreeFlag);
  TNodeFlags = set of TNodeFlag;

  TContainerNode = class;
  TElement = class;
  TDocument = class;
  TDocumentType = class;
  TDocumentFragment = class;
  TShadowRoot = class;
  TSlotElement = class;

  TNode = class(TGarbageCollected)
  private
    FFlags: TNodeFlags;
    FDocument: TDocument;
    FParent: TContainerNode;
    FPrevious, FNext: TNode;
    FAssignedSlot: TSlotElement;
    FLayoutObject: TGarbageCollected;
  protected
    { this node, or one above it, is now below InsertionPoint; and no longer }
    procedure InsertedInto(InsertionPoint: TContainerNode); virtual;
    procedure RemovedFrom(InsertionPoint: TContainerNode); virtual;
    procedure DidMoveToNewDocument(OldDocument: TDocument); virtual;
  public
    constructor Create(ADocument: TDocument);
    procedure Trace(Visitor: TVisitor); override;
    function GetNodeType: TNodeType; virtual; abstract;
    function NodeName: UnicodeString; virtual; abstract;
    function NodeValue: UnicodeString; virtual;
    { the text of all that is in it }
    function TextContent: UnicodeString; virtual;
    function IsContainerNode: Boolean; inline;
    function IsElementNode: Boolean; inline;
    function IsHTMLElement: Boolean; inline;
    function IsSVGElement: Boolean; inline;
    function IsMathMLElement: Boolean; inline;
    function IsTextNode: Boolean; inline;
    function IsDocumentNode: Boolean; inline;
    function IsDocumentFragment: Boolean; inline;
    { False for a node that is no element }
    function HasTagName(const Name: TQualifiedName): Boolean; inline;
    function IsConnected: Boolean; inline;
    { nil if there is none, or if this is no container }
    function FirstChild: TNode; inline;
    function LastChild: TNode; inline;
    function HasChildren: Boolean; inline;
    function ParentElement: TElement;
    { in whose shadow tree it is, or nil }
    function ShadowHost: TElement;
    { is it part of a shadow tree of the browser? }
    function IsInShadowTree: Boolean; inline;
    { is Other this node, or below it? }
    function Contains(Other: TNode): Boolean;
    function IsDescendantOf(Other: TNode): Boolean;
    { the topmost }
    function TreeRoot: TNode;
    { takes it out of its parent }
    procedure Remove;
    { a new node like this one, without a parent; Deep: with all that is below it.
      Not for documents, fragments and the kinds of nodes that only stand beside a document }
    function CloneNode(Deep: Boolean): TNode;
    function GetFlag(Flag: TNodeFlag): Boolean; inline;
    procedure SetFlag(Flag: TNodeFlag; Value: Boolean = True); inline;
    property GetDocument: TDocument read FDocument;
    property ParentNode: TContainerNode read FParent;
    property PreviousSibling: TNode read FPrevious;
    property NextSibling: TNode read FNext;
    { a TLayoutObject, or nil: see LayoutObjectOf in blink.layout_object }
    property LayoutObject: TGarbageCollected read FLayoutObject write FLayoutObject;
    { which shows it, if its parent has a shadow tree; or nil }
    property AssignedSlot: TSlotElement read FAssignedSlot;
  end;

  TContainerNode = class(TNode)
  private
    FFirstChild, FLastChild: TNode;
    procedure RemoveBetween(Previous, Next, OldChild: TNode);
    procedure InsertBeforeCommon(NextChild, NewChild: TNode);
    procedure AppendChildCommon(Child: TNode);
    procedure Take(NewChild: TNode);
    procedure NotifyNodeInserted(Root: TNode);
    procedure NotifyNodeRemoved(Root: TNode);
  protected
    { a child has come or gone, or its text has changed }
    procedure ChildrenChanged; virtual;
    { may this child be added here? NextChild is nil for the end }
    function CanAcceptChild(NewChild, NextChild: TNode): Boolean; virtual;
  public
    constructor Create(ADocument: TDocument);
    procedure Trace(Visitor: TVisitor); override;
    { these do not insert what may not be there, and take the child from where
      it was. The parser's versions trust that there is no ring }
    procedure ParserAppendChild(NewChild: TNode);
    procedure ParserInsertBefore(NewChild, NextChild: TNode);
    procedure ParserRemoveChild(OldChild: TNode);
    procedure ParserTakeAllChildrenFrom(OldParent: TContainerNode);
    function AppendChild(NewChild: TNode): Boolean;
    { before NextChild, or at the end if it is nil }
    function InsertBefore(NewChild, NextChild: TNode): Boolean;
    function RemoveChild(OldChild: TNode): Boolean;
    procedure RemoveChildren;
    function CountChildren: LongInt;
    function GetElementById(const Id: TAtomicString): TElement;
    function FirstElementChild: TElement;
    { the first one below, in the order of the document, or nil }
    function FirstDescendantWithTag(const Name: TQualifiedName): TElement;
  end;

  TCharacterData = class(TNode)
  private
    FData: UnicodeString;
  public
    constructor Create(ADocument: TDocument; const Text: UnicodeString);
    function NodeValue: UnicodeString; override;
    procedure SetData(const Text: UnicodeString);
    procedure ParserAppendData(const Text: UnicodeString);
    function Length: SizeInt; inline;
    property Data: UnicodeString read FData write SetData;
  end;

  TText = class(TCharacterData)
  public const
    { the parser makes no longer ones }
    kDefaultLengthLimit = 1 shl 16;
  public
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    function ContainsOnlyWhitespace: Boolean;
  end;

  TCDATASection = class(TText)
  public
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  TComment = class(TCharacterData)
  public
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  TProcessingInstruction = class(TCharacterData)
  private
    FTarget: UnicodeString;
  public
    constructor Create(ADocument: TDocument; const ATarget, Text: UnicodeString);
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    property Target: UnicodeString read FTarget;
  end;

  TDocumentType = class(TNode)
  private
    FName, FPublicId, FSystemId: UnicodeString;
  public
    constructor Create(ADocument: TDocument; const AName, APublicId, ASystemId: UnicodeString);
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    property Name: UnicodeString read FName;
    property PublicId: UnicodeString read FPublicId;
    property SystemId: UnicodeString read FSystemId;
  end;

  TDocumentFragment = class(TContainerNode)
  public
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  { the root of what an element shows in place of its children. It has no parent }
  TShadowRoot = class(TDocumentFragment)
  private
    FHost: TElement;
  public
    constructor Create(AHost: TElement);
    procedure Trace(Visitor: TVisitor); override;
    property Host: TElement read FHost;
  end;

  TElement = class(TContainerNode)
  private
    FTagName: TQualifiedName;
    FAttributes: TAttributes;
    FClassNames: TVector<TAtomicString>;
    FIdForStyleResolution: TAtomicString;
    FStyle: TGarbageCollected;
    FShadowRoot: TShadowRoot;
    FShadowPseudoId: TAtomicString;
  protected
    { an attribute is new, has another value, or (Null) is gone }
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); virtual;
  public
    constructor Create(const Name: TQualifiedName; ADocument: TDocument); virtual;
    procedure Trace(Visitor: TVisitor); override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    { as a script sees it: in HTML with capital letters }
    function TagName: UnicodeString;
    function LocalName: TAtomicString; inline;
    function NamespaceURI: TAtomicString; inline;
    function Prefix: TAtomicString; inline;
    function HasLocalName(const Name: TAtomicString): Boolean; inline;
    { kUnknownTag if it is no element of HTML, or one that HTML does not have }
    function HTMLTag: THTMLTag; inline;
    { the parser has put the element into its place, and next come its
      children; and there are all of them }
    procedure BeginParsingChildren; virtual;
    procedure FinishParsingChildren; virtual;
    { for an element that has none yet }
    procedure ParserSetAttributes(const NewAttributes: TAttributes);
    function HasAttribute(const Name: TQualifiedName): Boolean;
    { empty if there is no such attribute }
    function GetAttribute(const Name: TQualifiedName): TAtomicString; overload;
    { by the name with its prefix, as getAttribute() does }
    function GetAttribute(const Name: UnicodeString): TAtomicString; overload;
    function AttributeItem(const Name: TQualifiedName): PAttribute; inline;
    procedure SetAttribute(const Name: TQualifiedName; const Value: TAtomicString);
    procedure RemoveAttribute(const Name: TQualifiedName);
    function GetIdAttribute: TAtomicString; inline;
    { a or area, or a of SVG, with an address }
    function IsLink: Boolean; inline;
    { of a form, to which it may belong }
    function IsFormAssociated: Boolean; virtual;
    procedure AssociateWithForm(Form: TElement); virtual;
    property TagQName: TQualifiedName read FTagName;
    property Attributes: TAttributes read FAttributes;
    { to compare with selectors: in quirks mode in small letters }
    property ClassNames: TVector<TAtomicString> read FClassNames;
    property IdForStyleResolution: TAtomicString read FIdForStyleResolution;
    { a TComputedStyle, or nil: see StyleOf in blink.style_engine }
    property Style: TGarbageCollected read FStyle write FStyle;
    { gives it a new shadow tree, which is empty; and takes that away }
    function AttachShadow: TShadowRoot;
    procedure DetachShadow;
    { nil if it has none }
    property ShadowRoot: TShadowRoot read FShadowRoot;
    { the name by which style sheets know a part of a shadow tree, such as -webkit-slider-thumb }
    property ShadowPseudoId: TAtomicString read FShadowPseudoId write FShadowPseudoId;
  end;
  TElementClass = class of TElement;

  THTMLElement = class(TElement)
  end;

  { the place in a shadow tree where children of the host are shown }
  TSlotElement = class(THTMLElement)
  private
    FAssigned: TVector<TNode>;
  public
    procedure Trace(Visitor: TVisitor); override;
    procedure Assign(Node: TNode);
  end;

  TSVGElement = class(TElement)
  end;

  TMathMLElement = class(TElement)
  end;

  TDocument = class(TContainerNode)
  private
    FCompatibilityMode: TCompatibilityMode;
    FTemplateDocument, FTemplateDocumentHost: TDocument;
    FParsing, FIsXML: Boolean;
    FCSSTarget, FFocusedElement: TElement;
  protected
    function CanAcceptChild(NewChild, NextChild: TNode): Boolean; override;
  public
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    { an element of the class for its name }
    function CreateElement(const Name: TQualifiedName): TElement;
    { gives the node, and all below it, to this document }
    procedure AdoptNode(Node: TNode);
    function Doctype: TDocumentType;
    function DocumentElement: TElement;
    { the body or the frameset, or nil }
    function Body: TElement;
    function Head: TElement;
    { from the element title, without the spaces around it }
    function Title: UnicodeString;
    function InQuirksMode: Boolean; inline;
    function InLimitedQuirksMode: Boolean; inline;
    function InNoQuirksMode: Boolean; inline;
    { the document that what is in templates belongs to }
    function EnsureTemplateDocument: TDocument;
    function IsTemplateDocument: Boolean; inline;
    procedure FinishedParsing;
    property CompatibilityMode: TCompatibilityMode read FCompatibilityMode write FCompatibilityMode;
    property Parsing: Boolean read FParsing write FParsing;
    { and not HTML: then capital and small letters are not the same }
    property IsXML: Boolean read FIsXML write FIsXML;
    { which the address names after its #, or nil }
    property CSSTarget: TElement read FCSSTarget write FCSSTarget;
    { what is typed goes there. nil if to none }
    property FocusedElement: TElement read FFocusedElement write FFocusedElement;
  end;

var
  { the classes of elements that have one of their own }
  HTMLElementClasses: array[THTMLTag] of TElementClass;
  SVGElementClasses: array[TSVGTag] of TElementClass;
  MathMLElementClasses: array[TMathMLTag] of TElementClass;

{ --- walking, in the order of the document. nil after the last --- }

{ StayWithin: only the nodes below that one. nil is for no limit }
function NextNode(Node: TNode; StayWithin: TNode = nil): TNode;
function NextNodeSkippingChildren(Node: TNode; StayWithin: TNode = nil): TNode;
function NextElement(Node: TNode; StayWithin: TNode = nil): TElement;
function NextElementSibling(Node: TNode): TElement;
function PreviousElementSibling(Node: TNode): TElement;

{ --- the tree as it is shown: with the shadow trees, and without the children of a host that no slot shows --- }

function FlatFirstChild(Node: TNode): TNode;
function FlatNextSibling(Node: TNode): TNode;
{ nil also for what is not shown }
function FlatParentElement(Node: TNode): TElement;

implementation

uses blink.string_functions;

{ --- walking --- }

function NextNodeSkippingChildren(Node, StayWithin: TNode): TNode;
begin
  while (Node <> nil) and (Node <> StayWithin) do
  begin
    if Node.FNext <> nil then Exit(Node.FNext);
    Node := Node.FParent;
  end;
  Result := nil;
end;

function NextNode(Node, StayWithin: TNode): TNode;
begin
  Result := Node.FirstChild;
  if Result = nil then Result := NextNodeSkippingChildren(Node, StayWithin);
end;

function NextElement(Node, StayWithin: TNode): TElement;
begin
  repeat
    Node := NextNode(Node, StayWithin);
  until (Node = nil) or (Node is TElement);
  Result := TElement(Node);
end;

function NextElementSibling(Node: TNode): TElement;
begin
  repeat
    Node := Node.FNext;
  until (Node = nil) or (Node is TElement);
  Result := TElement(Node);
end;

function PreviousElementSibling(Node: TNode): TElement;
begin
  repeat
    Node := Node.FPrevious;
  until (Node = nil) or (Node is TElement);
  Result := TElement(Node);
end;

function FlatFirstChild(Node: TNode): TNode;
begin
  if not (Node is TElement) then Exit(Node.FirstChild);
  if TElement(Node).FShadowRoot <> nil then Result := TElement(Node).FShadowRoot.FirstChild
  else if (Node is TSlotElement) and (TSlotElement(Node).FAssigned.Size > 0) then
    Result := TSlotElement(Node).FAssigned[0]
  else Result := Node.FirstChild;
end;

function FlatNextSibling(Node: TNode): TNode;
var Index: SizeInt;
begin
  if Node.FAssignedSlot = nil then Exit(Node.FNext);
  { mostly the next is just the next; what is left out are comments }
  Result := Node.FNext;
  while (Result <> nil) and (Result.FAssignedSlot = nil) and not (Result is TElement) and not (Result is TText) do
    Result := Result.FNext;
  if (Result <> nil) and (Result.FAssignedSlot = Node.FAssignedSlot) then Exit;
  Index := Node.FAssignedSlot.FAssigned.Find(Node) + 1;
  if Index < Node.FAssignedSlot.FAssigned.Size then Result := Node.FAssignedSlot.FAssigned[Index] else Result := nil;
end;

function FlatParentElement(Node: TNode): TElement;
begin
  if Node.FAssignedSlot <> nil then Result := Node.FAssignedSlot
  else if Node.FParent is TShadowRoot then Result := TShadowRoot(Node.FParent).FHost
  else
  begin
    Result := Node.ParentElement;
    if (Result <> nil) and (Result.FShadowRoot <> nil) then Result := nil;
  end;
end;

{ --- TNode --- }

constructor TNode.Create(ADocument: TDocument);
begin
  FDocument := ADocument;
end;

procedure TNode.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FDocument);
  Visitor.Trace(FParent);
  Visitor.Trace(FPrevious);
  Visitor.Trace(FNext);
  Visitor.Trace(FAssignedSlot);
  Visitor.Trace(FLayoutObject);
end;

function TNode.NodeValue: UnicodeString;
begin
  Result := '';
end;

function TNode.TextContent: UnicodeString;
var Node: TNode;
begin
  if not IsContainerNode then Exit(NodeValue);
  Result := '';
  Node := NextNode(Self, Self);
  while Node <> nil do
  begin
    if Node.IsTextNode then Result := Result + Node.NodeValue;
    Node := NextNode(Node, Self);
  end;
end;

function TNode.GetFlag(Flag: TNodeFlag): Boolean;
begin
  Result := Flag in FFlags;
end;

procedure TNode.SetFlag(Flag: TNodeFlag; Value: Boolean);
begin
  if Value then Include(FFlags, Flag) else Exclude(FFlags, Flag);
end;

function TNode.IsContainerNode: Boolean;
begin
  Result := kIsContainerFlag in FFlags;
end;

function TNode.IsElementNode: Boolean;
begin
  Result := Self is TElement;
end;

function TNode.IsHTMLElement: Boolean;
begin
  Result := Self is THTMLElement;
end;

function TNode.IsSVGElement: Boolean;
begin
  Result := Self is TSVGElement;
end;

function TNode.IsMathMLElement: Boolean;
begin
  Result := Self is TMathMLElement;
end;

function TNode.IsTextNode: Boolean;
begin
  Result := Self is TText;
end;

function TNode.IsDocumentNode: Boolean;
begin
  Result := Self is TDocument;
end;

function TNode.IsDocumentFragment: Boolean;
begin
  Result := Self is TDocumentFragment;
end;

function TNode.HasTagName(const Name: TQualifiedName): Boolean;
begin
  Result := (Self is TElement) and TElement(Self).FTagName.Matches(Name);
end;

function TNode.IsConnected: Boolean;
begin
  Result := kIsConnectedFlag in FFlags;
end;

function TNode.FirstChild: TNode;
begin
  if IsContainerNode then Result := TContainerNode(Self).FFirstChild else Result := nil;
end;

function TNode.LastChild: TNode;
begin
  if IsContainerNode then Result := TContainerNode(Self).FLastChild else Result := nil;
end;

function TNode.HasChildren: Boolean;
begin
  Result := FirstChild <> nil;
end;

function TNode.ParentElement: TElement;
begin
  if FParent is TElement then Result := TElement(FParent) else Result := nil;
end;

function TNode.IsInShadowTree: Boolean;
begin
  Result := kIsInShadowTreeFlag in FFlags;
end;

function TNode.ShadowHost: TElement;
var Root: TNode;
begin
  if not IsInShadowTree then Exit(nil);
  Root := TreeRoot;
  if Root is TShadowRoot then Result := TShadowRoot(Root).FHost else Result := nil;
end;

function TNode.Contains(Other: TNode): Boolean;
begin
  while (Other <> nil) and (Other <> Self) do Other := Other.FParent;
  Result := Other <> nil;
end;

function TNode.IsDescendantOf(Other: TNode): Boolean;
begin
  Result := (Other <> Self) and Other.Contains(Self);
end;

function TNode.TreeRoot: TNode;
begin
  Result := Self;
  while Result.FParent <> nil do Result := Result.FParent;
end;

function TNode.CloneNode(Deep: Boolean): TNode;
var
  Child: TNode;
  Attribute: TAttribute;
begin
  if Self is TElement then
  begin
    Result := FDocument.CreateElement(TElement(Self).TagQName);
    for Attribute in TElement(Self).Attributes do TElement(Result).SetAttribute(Attribute.Name, Attribute.Value);
  end
  else if Self is TCDATASection then Exit(TCDATASection.Create(FDocument, TText(Self).Data))
  else if Self is TText then Exit(TText.Create(FDocument, TText(Self).Data))
  else if Self is TComment then Exit(TComment.Create(FDocument, TComment(Self).Data))
  else if Self is TProcessingInstruction then
    Exit(TProcessingInstruction.Create(FDocument, TProcessingInstruction(Self).Target, TCharacterData(Self).Data))
  else Exit(nil);
  if not Deep then Exit;
  Child := FirstChild;
  while Child <> nil do
  begin
    TElement(Result).AppendChild(Child.CloneNode(True));
    Child := Child.NextSibling;
  end;
end;

procedure TNode.Remove;
begin
  if FParent <> nil then FParent.RemoveChild(Self);
end;

procedure TNode.InsertedInto(InsertionPoint: TContainerNode);
begin
  if InsertionPoint.IsConnected then SetFlag(kIsConnectedFlag);
  if InsertionPoint.IsInShadowTree then SetFlag(kIsInShadowTreeFlag);
end;

procedure TNode.RemovedFrom(InsertionPoint: TContainerNode);
begin
  SetFlag(kIsConnectedFlag, False);
  SetFlag(kIsInShadowTreeFlag, False);
end;

procedure TNode.DidMoveToNewDocument(OldDocument: TDocument);
begin
end;

{ --- TContainerNode --- }

constructor TContainerNode.Create(ADocument: TDocument);
begin
  inherited Create(ADocument);
  SetFlag(kIsContainerFlag);
end;

procedure TContainerNode.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FFirstChild);
  Visitor.Trace(FLastChild);
end;

procedure TContainerNode.ChildrenChanged;
begin
end;

function TContainerNode.CanAcceptChild(NewChild, NextChild: TNode): Boolean;
begin
  Result := not (NewChild is TDocument) and not (NewChild is TDocumentType);
end;

procedure TContainerNode.RemoveBetween(Previous, Next, OldChild: TNode);
begin
  if Next <> nil then Next.FPrevious := Previous;
  if Previous <> nil then Previous.FNext := Next;
  if FFirstChild = OldChild then FFirstChild := Next;
  if FLastChild = OldChild then FLastChild := Previous;
  OldChild.FPrevious := nil;
  OldChild.FNext := nil;
  OldChild.FParent := nil;
end;

procedure TContainerNode.InsertBeforeCommon(NextChild, NewChild: TNode);
var Previous: TNode;
begin
  Previous := NextChild.FPrevious;
  NextChild.FPrevious := NewChild;
  if Previous <> nil then Previous.FNext := NewChild else FFirstChild := NewChild;
  NewChild.FParent := Self;
  NewChild.FPrevious := Previous;
  NewChild.FNext := NextChild;
end;

procedure TContainerNode.AppendChildCommon(Child: TNode);
begin
  Child.FParent := Self;
  if FLastChild <> nil then
  begin
    Child.FPrevious := FLastChild;
    FLastChild.FNext := Child;
  end
  else FFirstChild := Child;
  FLastChild := Child;
end;

procedure TContainerNode.NotifyNodeInserted(Root: TNode);
var Node: TNode;
begin
  Node := Root;
  while Node <> nil do
  begin
    Node.InsertedInto(Self);
    Node := NextNode(Node, Root);
  end;
  ChildrenChanged;
end;

procedure TContainerNode.NotifyNodeRemoved(Root: TNode);
var Node: TNode;
begin
  Node := Root;
  while Node <> nil do
  begin
    Node.RemovedFrom(Self);
    Node := NextNode(Node, Root);
  end;
  ChildrenChanged;
end;

{ makes the node one that belongs nowhere, but to this document }
procedure TContainerNode.Take(NewChild: TNode);
begin
  if NewChild.FParent <> nil then NewChild.FParent.ParserRemoveChild(NewChild);
  if NewChild.FDocument <> FDocument then FDocument.AdoptNode(NewChild);
end;

procedure TContainerNode.ParserAppendChild(NewChild: TNode);
begin
  if (Self is TDocument) and not CanAcceptChild(NewChild, nil) then Exit;
  Take(NewChild);
  AppendChildCommon(NewChild);
  NotifyNodeInserted(NewChild);
end;

procedure TContainerNode.ParserInsertBefore(NewChild, NextChild: TNode);
begin
  if (NextChild.FPrevious = NewChild) or (NextChild = NewChild) then Exit;
  if (Self is TDocument) and not CanAcceptChild(NewChild, nil) then Exit;
  if NewChild.FParent <> nil then NewChild.FParent.ParserRemoveChild(NewChild);
  { if a table is moved into a template, NextChild may still be a child of the
    template itself }
  if NextChild.FParent <> Self then Exit;
  Take(NewChild);
  InsertBeforeCommon(NextChild, NewChild);
  NotifyNodeInserted(NewChild);
end;

procedure TContainerNode.ParserRemoveChild(OldChild: TNode);
begin
  if OldChild.FParent <> Self then Exit;
  RemoveBetween(OldChild.FPrevious, OldChild.FNext, OldChild);
  NotifyNodeRemoved(OldChild);
end;

procedure TContainerNode.ParserTakeAllChildrenFrom(OldParent: TContainerNode);
var Child: TNode;
begin
  while OldParent.FFirstChild <> nil do
  begin
    Child := OldParent.FFirstChild;
    { this is not left to ParserAppendChild, which may refuse the child }
    OldParent.ParserRemoveChild(Child);
    ParserAppendChild(Child);
  end;
end;

function TContainerNode.InsertBefore(NewChild, NextChild: TNode): Boolean;
var Child, Following: TNode;
begin
  if (NextChild <> nil) and (NextChild.FParent <> Self) then Exit(False);
  if NewChild.Contains(Self) then Exit(False);
  if NewChild = NextChild then Exit(True);
  if NewChild is TDocumentFragment then
  begin
    Child := NewChild.FirstChild;
    while Child <> nil do
    begin
      if not CanAcceptChild(Child, NextChild) then Exit(False);
      Child := Child.FNext;
    end;
    Child := NewChild.FirstChild;
    while Child <> nil do
    begin
      Following := Child.FNext;
      if not InsertBefore(Child, NextChild) then Exit(False);
      Child := Following;
    end;
    Exit(True);
  end;
  if not CanAcceptChild(NewChild, NextChild) then Exit(False);
  Take(NewChild);
  if NextChild <> nil then InsertBeforeCommon(NextChild, NewChild) else AppendChildCommon(NewChild);
  NotifyNodeInserted(NewChild);
  Result := True;
end;

function TContainerNode.AppendChild(NewChild: TNode): Boolean;
begin
  Result := InsertBefore(NewChild, nil);
end;

function TContainerNode.RemoveChild(OldChild: TNode): Boolean;
begin
  Result := OldChild.FParent = Self;
  if Result then ParserRemoveChild(OldChild);
end;

procedure TContainerNode.RemoveChildren;
begin
  while FFirstChild <> nil do ParserRemoveChild(FFirstChild);
end;

function TContainerNode.CountChildren: LongInt;
var Node: TNode;
begin
  Result := 0;
  Node := FFirstChild;
  while Node <> nil do
  begin
    Inc(Result);
    Node := Node.FNext;
  end;
end;

function TContainerNode.GetElementById(const Id: TAtomicString): TElement;
begin
  if Id.IsEmpty then Exit(nil);
  Result := NextElement(Self, Self);
  while (Result <> nil) and (Result.GetIdAttribute <> Id) do Result := NextElement(Result, Self);
end;

function TContainerNode.FirstElementChild: TElement;
begin
  if (FFirstChild = nil) or (FFirstChild is TElement) then Result := TElement(FFirstChild)
  else Result := NextElementSibling(FFirstChild);
end;

function TContainerNode.FirstDescendantWithTag(const Name: TQualifiedName): TElement;
begin
  Result := NextElement(Self, Self);
  while (Result <> nil) and not Result.HasTagName(Name) do Result := NextElement(Result, Self);
end;

{ --- text, comments and the like --- }

constructor TCharacterData.Create(ADocument: TDocument; const Text: UnicodeString);
begin
  inherited Create(ADocument);
  FData := Text;
end;

function TCharacterData.NodeValue: UnicodeString;
begin
  Result := FData;
end;

procedure TCharacterData.SetData(const Text: UnicodeString);
begin
  FData := Text;
  if ParentNode <> nil then ParentNode.ChildrenChanged;
end;

procedure TCharacterData.ParserAppendData(const Text: UnicodeString);
begin
  SetData(FData + Text);
end;

function TCharacterData.Length: SizeInt;
begin
  Result := System.Length(FData);
end;

function TText.GetNodeType: TNodeType;
begin
  Result := kTextNode;
end;

function TText.NodeName: UnicodeString;
begin
  Result := '#text';
end;

function TText.ContainsOnlyWhitespace: Boolean;
var C: WideChar;
begin
  for C in FData do
    if not IsHTMLSpace(C) then Exit(False);
  Result := True;
end;

function TCDATASection.GetNodeType: TNodeType;
begin
  Result := kCdataSectionNode;
end;

function TCDATASection.NodeName: UnicodeString;
begin
  Result := '#cdata-section';
end;

function TComment.GetNodeType: TNodeType;
begin
  Result := kCommentNode;
end;

function TComment.NodeName: UnicodeString;
begin
  Result := '#comment';
end;

constructor TProcessingInstruction.Create(ADocument: TDocument; const ATarget, Text: UnicodeString);
begin
  inherited Create(ADocument, Text);
  FTarget := ATarget;
end;

function TProcessingInstruction.GetNodeType: TNodeType;
begin
  Result := kProcessingInstructionNode;
end;

function TProcessingInstruction.NodeName: UnicodeString;
begin
  Result := FTarget;
end;

constructor TDocumentType.Create(ADocument: TDocument; const AName, APublicId, ASystemId: UnicodeString);
begin
  inherited Create(ADocument);
  FName := AName;
  FPublicId := APublicId;
  FSystemId := ASystemId;
end;

function TDocumentType.GetNodeType: TNodeType;
begin
  Result := kDocumentTypeNode;
end;

function TDocumentType.NodeName: UnicodeString;
begin
  Result := FName;
end;

function TDocumentFragment.GetNodeType: TNodeType;
begin
  Result := kDocumentFragmentNode;
end;

function TDocumentFragment.NodeName: UnicodeString;
begin
  Result := '#document-fragment';
end;

{ --- TElement --- }

constructor TElement.Create(const Name: TQualifiedName; ADocument: TDocument);
begin
  inherited Create(ADocument);
  FTagName := Name;
  SetFlag(kIsFinishedParsingChildrenFlag);
end;

function TElement.GetNodeType: TNodeType;
begin
  Result := kElementNode;
end;

function TElement.NodeName: UnicodeString;
begin
  Result := TagName;
end;

function TElement.TagName: UnicodeString;
begin
  if (Self is THTMLElement) and not FTagName.HasPrefix and not GetDocument.IsXML then Result := FTagName.LocalNameUpper
  else Result := FTagName.ToString;
end;

function TElement.LocalName: TAtomicString;
begin
  Result := FTagName.LocalName;
end;

function TElement.NamespaceURI: TAtomicString;
begin
  Result := FTagName.NamespaceURI;
end;

function TElement.Prefix: TAtomicString;
begin
  Result := FTagName.Prefix;
end;

function TElement.HasLocalName(const Name: TAtomicString): Boolean;
begin
  Result := FTagName.LocalName = Name;
end;

function TElement.HTMLTag: THTMLTag;
begin
  Result := FTagName.Impl^.HTMLTag;
end;

procedure TElement.Trace(Visitor: TVisitor);
begin
  inherited;
  Visitor.Trace(FStyle);
  Visitor.Trace(FShadowRoot);
end;

function TElement.AttachShadow: TShadowRoot;
begin
  DetachShadow;
  Result := TShadowRoot.Create(Self);
  FShadowRoot := Result;
end;

procedure TElement.DetachShadow;
var Child: TNode;
begin
  FShadowRoot := nil;
  Child := FirstChild;
  while Child <> nil do
  begin
    Child.FAssignedSlot := nil;
    Child := Child.FNext;
  end;
end;

{ --- shadow trees --- }

constructor TShadowRoot.Create(AHost: TElement);
begin
  inherited Create(AHost.GetDocument);
  FHost := AHost;
  SetFlag(kIsInShadowTreeFlag);
  SetFlag(kIsConnectedFlag, AHost.IsConnected);
end;

procedure TShadowRoot.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FHost);
end;

procedure TSlotElement.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to FAssigned.Size - 1 do Visitor.Trace(FAssigned[I]);
end;

procedure TSlotElement.Assign(Node: TNode);
begin
  FAssigned.PushBack(Node);
  Node.FAssignedSlot := Self;
end;

procedure TElement.BeginParsingChildren;
begin
  SetFlag(kIsFinishedParsingChildrenFlag, False);
end;

procedure TElement.FinishParsingChildren;
begin
  SetFlag(kIsFinishedParsingChildrenFlag);
end;

procedure TElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);

  procedure SplitClassNames;
  var
    Text: UnicodeString;
    I, First: SizeInt;
  begin
    Text := Value;
    if GetDocument.InQuirksMode then Text := ToAsciiLowerString(Text);
    FClassNames.Clear;
    I := 1;
    while I <= System.Length(Text) do
    begin
      while (I <= System.Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
      First := I;
      while (I <= System.Length(Text)) and not IsHTMLSpace(Text[I]) do Inc(I);
      if I > First then FClassNames.PushBack(TAtomicString.Create(@Text[First], I - First));
    end;
  end;

begin
  if Name = kClassAttr then SplitClassNames
  else if Name = kIdAttr then
  begin
    FIdForStyleResolution := Value;
    if GetDocument.InQuirksMode then FIdForStyleResolution := Value.ToAsciiLower;
  end
  else if Name = kHrefAttr then
  begin
    if (HTMLTag in [kATag, kAreaTag]) or (TagQName = kSVGATag) then SetFlag(kIsLinkFlag, not IsNull);
  end
  else if (Name = kXLinkHrefAttr) and (TagQName = kSVGATag) then SetFlag(kIsLinkFlag, not IsNull);
end;

function TElement.IsLink: Boolean;
begin
  Result := GetFlag(kIsLinkFlag);
end;

procedure TElement.ParserSetAttributes(const NewAttributes: TAttributes);
var I: SizeInt;
begin
  FAttributes := NewAttributes;
  for I := 0 to NewAttributes.Size - 1 do
    AttributeChanged(NewAttributes[I].Name, NewAttributes[I].Value, False);
end;

function TElement.AttributeItem(const Name: TQualifiedName): PAttribute;
begin
  Result := FindAttribute(FAttributes, Name);
end;

function TElement.HasAttribute(const Name: TQualifiedName): Boolean;
begin
  Result := FindAttributeIndex(FAttributes, Name) <> kNotFound;
end;

function TElement.GetAttribute(const Name: TQualifiedName): TAtomicString;
var I: SizeInt;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I = kNotFound then Result := NullAtom else Result := FAttributes[I].Value;
end;

function TElement.GetAttribute(const Name: UnicodeString): TAtomicString;
var Attribute: TAttribute; Wanted: UnicodeString;
begin
  if Self is THTMLElement then Wanted := ToAsciiLowerString(Name) else Wanted := Name;
  for Attribute in FAttributes do
    if Attribute.Name.ToString = Wanted then Exit(Attribute.Value);
  Result := NullAtom;
end;

procedure TElement.SetAttribute(const Name: TQualifiedName; const Value: TAtomicString);
var I: SizeInt;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I <> kNotFound then FAttributes.At(I)^.Value := Value else FAttributes.PushBack(TAttribute.Create(Name, Value));
  AttributeChanged(Name, Value, False);
end;

procedure TElement.RemoveAttribute(const Name: TQualifiedName);
var I: SizeInt;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I = kNotFound then Exit;
  FAttributes.EraseAt(I);
  AttributeChanged(Name, NullAtom, True);
end;

function TElement.GetIdAttribute: TAtomicString;
begin
  Result := GetAttribute(TQualifiedName(kIdAttr));
end;

function TElement.IsFormAssociated: Boolean;
begin
  Result := False;
end;

procedure TElement.AssociateWithForm(Form: TElement);
begin
end;

{ --- TDocument --- }

constructor TDocument.Create;
begin
  inherited Create(Self);
  FCompatibilityMode := kNoQuirksMode;
  SetFlag(kIsConnectedFlag);
end;

procedure TDocument.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTemplateDocument);
  Visitor.Trace(FTemplateDocumentHost);
  Visitor.Trace(FCSSTarget);
  Visitor.Trace(FFocusedElement);
end;

function TDocument.GetNodeType: TNodeType;
begin
  Result := kDocumentNode;
end;

function TDocument.NodeName: UnicodeString;
begin
  Result := '#document';
end;

{ one document type, then one element, and comments anywhere }
function TDocument.CanAcceptChild(NewChild, NextChild: TNode): Boolean;
var Child: TNode; HasDoctype, HasElement, DoctypeAfter, ElementAfter, After: Boolean;
begin
  HasDoctype := False;
  HasElement := False;
  DoctypeAfter := False;
  ElementAfter := False;
  After := False;
  Child := FirstChild;
  while Child <> nil do
  begin
    if Child = NextChild then After := True;
    if Child is TDocumentType then
    begin
      HasDoctype := True;
      DoctypeAfter := After;
    end
    else if Child is TElement then
    begin
      HasElement := True;
      ElementAfter := After;
    end;
    Child := Child.FNext;
  end;
  case NewChild.GetNodeType of
    kCommentNode, kProcessingInstructionNode: Result := True;
    kDocumentTypeNode: Result := not HasDoctype and (not HasElement or ElementAfter);
    kElementNode: Result := not HasElement and not DoctypeAfter;
  else
    Result := False;
  end;
end;

function TDocument.CreateElement(const Name: TQualifiedName): TElement;
var Found: TElementClass;
begin
  case NamespaceKindOf(Name.NamespaceURI) of
    kHTMLNamespace:
      begin
        Found := HTMLElementClasses[Name.Impl^.HTMLTag];
        if Found = nil then Found := THTMLElement;
      end;
    kSVGNamespace:
      begin
        Found := SVGElementClasses[Name.Impl^.SVGTag];
        if Found = nil then Found := TSVGElement;
      end;
    kMathMLNamespace:
      begin
        Found := MathMLElementClasses[Name.Impl^.MathMLTag];
        if Found = nil then Found := TMathMLElement;
      end;
  else
    Found := TElement;
  end;
  Result := Found.Create(Name, Self);
end;

procedure TDocument.AdoptNode(Node: TNode);
var Next: TNode; OldDocument: TDocument;
begin
  if Node.FParent <> nil then Node.FParent.RemoveChild(Node);
  Next := Node;
  while Next <> nil do
  begin
    OldDocument := Next.FDocument;
    if OldDocument <> Self then
    begin
      Next.FDocument := Self;
      Next.DidMoveToNewDocument(OldDocument);
    end;
    Next := NextNode(Next, Node);
  end;
end;

function TDocument.Doctype: TDocumentType;
var Child: TNode;
begin
  Child := FirstChild;
  while (Child <> nil) and not (Child is TDocumentType) do Child := Child.FNext;
  Result := TDocumentType(Child);
end;

function TDocument.DocumentElement: TElement;
begin
  Result := FirstElementChild;
end;

function TDocument.Body: TElement;
begin
  Result := DocumentElement;
  if (Result = nil) or not Result.HasTagName(kHTMLTag) then Exit(nil);
  Result := Result.FirstElementChild;
  while (Result <> nil) and not Result.HasTagName(kBodyTag) and not Result.HasTagName(kFramesetTag) do
    Result := NextElementSibling(Result);
end;

function TDocument.Head: TElement;
begin
  Result := DocumentElement;
  if (Result = nil) or not Result.HasTagName(kHTMLTag) then Exit(nil);
  Result := Result.FirstElementChild;
  while (Result <> nil) and not Result.HasTagName(kHeadTag) do Result := NextElementSibling(Result);
end;

function TDocument.Title: UnicodeString;
var Element: TElement; Child: TNode; Raw: UnicodeString; C: WideChar;
begin
  Result := '';
  Element := FirstDescendantWithTag(kTitleTag);
  if Element = nil then Exit;
  Raw := '';
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTextNode then Raw := Raw + Child.NodeValue;
    Child := Child.FNext;
  end;
  { spaces become one, and none at the ends }
  for C in Raw do
    if not IsHTMLSpace(C) then Result := Result + C
    else if (Result <> '') and (Result[Length(Result)] <> ' ') then Result := Result + ' ';
  if (Result <> '') and (Result[Length(Result)] = ' ') then SetLength(Result, Length(Result) - 1);
end;

function TDocument.InQuirksMode: Boolean;
begin
  Result := FCompatibilityMode = kQuirksMode;
end;

function TDocument.InLimitedQuirksMode: Boolean;
begin
  Result := FCompatibilityMode = kLimitedQuirksMode;
end;

function TDocument.InNoQuirksMode: Boolean;
begin
  Result := FCompatibilityMode = kNoQuirksMode;
end;

function TDocument.IsTemplateDocument: Boolean;
begin
  Result := FTemplateDocumentHost <> nil;
end;

function TDocument.EnsureTemplateDocument: TDocument;
begin
  if IsTemplateDocument then Exit(Self);
  if FTemplateDocument = nil then
  begin
    FTemplateDocument := TDocument.Create;
    FTemplateDocument.FTemplateDocumentHost := Self;
  end;
  Result := FTemplateDocument;
end;

procedure TDocument.FinishedParsing;
begin
  FParsing := False;
end;

end.
