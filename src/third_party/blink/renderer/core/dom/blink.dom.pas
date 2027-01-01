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
  - What scripts call is in blink.dom_bindings. What only follows a change,
    as ranges and observers do, has a hook in DOMHooks.
  - The shadow trees of the browser itself, such as what is inside a text
    field, are built just before the page is shown. Who builds one gives each
    slot its nodes. Those of scripts find out by themselves which slot shows
    which node, as soon as something changes.
  - Attributes are always kept in the element. The original also has them as
    properties of the style and of animated SVG, and shares them.
  - An error that the original throws is a result False here. }
unit blink.dom;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses v8.objects, blink.heap, blink.vector, blink.atomic_string, blink.qualified_name, blink.attribute,
  blink.script_wrappable,
  blink.event, blink.idl, blink.v8_binding;

type
  TNodeType = (kNoNode, kElementNode, kAttributeNode, kTextNode, kCdataSectionNode, kEntityReferenceNode,
    kEntityNode, kProcessingInstructionNode, kCommentNode, kDocumentNode, kDocumentTypeNode,
    kDocumentFragmentNode);

  TCompatibilityMode = (kQuirksMode, kLimitedQuirksMode, kNoQuirksMode);

  { Facts about a node that are asked for so often that they are kept as bits. }
  TNodeFlag = (kIsContainerFlag, kIsConnectedFlag, kIsFinishedParsingChildrenFlag, kIsLinkFlag,
    kCreatedByParserFlag, kHasDuplicateAttributesFlag, kIsInShadowTreeFlag, kNeedsSlotEventFlag,
    kIsModalFlag, kIsPopoverShownFlag,
    { A selector has asked whether the mouse is over it, whether it is pressed, whether the focus is within it, or
      whether it is empty. }
    kAffectedByHoverFlag, kAffectedByActiveFlag, kAffectedByFocusFlag, kAffectedByEmptyFlag,
    { of a parent: the style of one of its children depends on what stands before or behind it }
    kChildrenAffectedBySiblingsFlag,
    { A selector with :has() asked for something in this element, or for something that follows it. The third is for the
      parent of one that was asked the second way. }
    kAskedForHasFlag, kAskedForFollowingFlag, kChildAskedForFollowingFlag,
    { only while styles are worked out: it needs a new one }
    kNeedsStyleFlag,
    { Since the boxes of the page were made, the element has got another style, or something in it has come, gone or
      changed: its box has to be made anew. The second says the same of something further down in it. }
    kNeedsBoxFlag, kNeedsBoxWithinFlag,
    { it, or a pseudo-element of it, has animations or transitions }
    kHasAnimationsFlag,
    { it is a TElement. That is asked very often, and to look through the classes takes longer }
    kIsElementFlag,
    { the same for THTMLElement }
    kIsHTMLElementFlag);
  TNodeFlags = set of TNodeFlag;

  TContainerNode = class;
  TElement = class;
  TDocument = class;
  TDocumentType = class;
  TDocumentFragment = class;
  TShadowRoot = class;
  TSlotElement = class;
  TAttr = class;
  TNode = class;
  TNodes = array of TNode;

  TShadowRootMode = (kUserAgentMode, kOpenMode, kClosedMode);
  TCustomElementState = (kUncustomized, kUndefinedElement, kPrecustomized, kCustomElement, kFailedElement);

  { What has happened to a node since the styles were last worked out. Everything that is not one of these may matter for
    the whole page. }
  TStyleChangeKind = (
    { its attribute Name was Old and is New now }
    kAttributeChanged,
    { Other has come into Node, or has left it }
    kNodeInserted, kNodeRemoved,
    { the text of Node is another one }
    kTextChanged,
    { it is an element that one of these pseudo-classes was asked for }
    kHoverChanged, kActiveChanged, kFocusChanged,
    { it is a control and has another value }
    kValueChanged,
    { only what is seen within the element, such as the picture of an img }
    kContentChanged,
    { an animation of it, or of a pseudo-element of it, has come to another value }
    kAnimationChanged,
    { it has a shadow tree now, or other nodes are in the slots of that; or the style sheets in there are others }
    kSlotsChanged, kShadowSheetsChanged);

  TStyleChange = record
    Kind: TStyleChangeKind;
    Node, Other: TNode;
    Name: TQualifiedName;
    Old, New: TAtomicString;
  end;
  TStyleChanges = array of TStyleChange;

  { what few nodes have }
  TNodeExtras = class(TGarbageCollected)
  private
    FNames: array of UnicodeString;
    FObjects: array of TScriptWrappable;
  public
    { see blink.mutation_observer }
    Observers: array of TGarbageCollected;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { One node of the tree. It knows its document, its parent and its neighbours. All that only few nodes have lies in
    Extras, because a page can have a million nodes. }
  TNode = class(TEventTarget)
  private
    FFlags: TNodeFlags;
    FDocument: TDocument;
    FParent: TContainerNode;
    FPrevious, FNext: TNode;
    FAssignedSlot: TSlotElement;
    FLayoutObject: TGarbageCollected;
    FExtras: TNodeExtras;
    function GetPart(const Name: UnicodeString): TScriptWrappable;
    procedure SetPart(const Name: UnicodeString; Value: TScriptWrappable);
  protected
    { this node, or one above it, is now below InsertionPoint; and no longer }
    procedure InsertedInto(InsertionPoint: TContainerNode); virtual;
    procedure RemovedFrom(InsertionPoint: TContainerNode); virtual;
    procedure DidMoveToNewDocument(OldDocument: TDocument); virtual;
    { all that was inserted with it is in its place, and a script may run }
    procedure DidInsertSubtree; virtual;
    { the copy has its attributes, but no children yet }
    procedure CopyStateTo(Copy: TNode); virtual;
    { what belongs to it but is not among its children, if those are copied too }
    procedure CopyContentTo(Copy: TNode); virtual;
  public
    constructor Create(ADocument: TDocument);
    procedure Trace(Visitor: TVisitor); override;
    { --- of an event target --- }
    function EventParent(Event: TEvent): TEventTarget; override;
    function Retargeted(Other: TEventTarget): TEventTarget; override;
    function IsSlotted: Boolean; override;
    function IsInShadow: Boolean; override;
    function IsInClosedShadow: Boolean; override;
    function RootIncludes(Other: TEventTarget): Boolean; override;
    function EventRealm: TRealm; override;
    { --- as a node --- }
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
    { something of it is another one now. Pages in which it stands have to be looked at again }
    procedure NoteChange;
    { The same if it is only one of these, which cannot reach far. Whoever is not sure uses NoteChange }
    procedure NoteStyleChange(Kind: TStyleChangeKind);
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
    { a new node like this one, without a parent; Deep: with all that is below it. Not for shadow roots. It belongs to
      Document_, or if that is nil to the same one }
    function CloneNode(Deep: Boolean; Document_: TDocument = nil): TNode;
    { the number of children before it }
    function NodeIndex: LongInt;
    { of a document the element, and of others what stands for them; or nil }
    function ParentOrShadowHost: TNode;
    { the root above the shadow trees }
    function ShadowIncludingRoot: TNode;
    { nil if it is in none }
    function ContainingShadowRoot: TShadowRoot;
    function ShadowIncludes(Other: TNode): Boolean;
    function IsEqualNode(Other: TNode): Boolean;
    { the bits of compareDocumentPosition }
    function ComparePosition(Other: TNode): LongInt;
    { nodes that can have a slot: elements and text }
    function IsSlottable: Boolean;
    { a list of its children, or whatever else there is once for a node. nil if nobody has asked yet }
    property Parts[const Name: UnicodeString]: TScriptWrappable read GetPart write SetPart;
    function EnsureExtras: TNodeExtras;
    property Extras: TNodeExtras read FExtras;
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

  { why a node may not be where somebody wants it }
  TInsertionError = record
    Code: TDOMExceptionCode;
    Message: UnicodeString;
  end;

  { A node that can have children: elements, documents and fragments. The children form a chain, of which this node
    knows both ends. }
  TContainerNode = class(TNode)
  private
    FFirstChild, FLastChild: TNode;
    procedure InsertAll(const Nodes: TNodes; NextChild: TNode);
    procedure RemoveBetween(Previous, Next, OldChild: TNode);
    procedure InsertBeforeCommon(NextChild, NewChild: TNode);
    procedure AppendChildCommon(Child: TNode);
    procedure Take(NewChild: TNode);
    procedure NotifyNodeInserted(Root: TNode);
    procedure NotifyNodeRemoved(Root: TNode);
  protected
    { a child has come or gone, or its text has changed }
    procedure ChildrenChanged; virtual;
    { a script has put something into it, and all of it is there }
    procedure ChildrenInserted; virtual;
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
    { whether the DOM standard allows it. Replaced: the child that goes for it }
    function CheckInsertion(NewChild, NextChild, Replaced: TNode; out Error: TInsertionError): Boolean;
    { these trust that it was checked, and tell observers }
    procedure Insert(NewChild, NextChild: TNode);
    procedure Replace(OldChild, NewChild: TNode);
    { NewChild, or nothing if it is nil, in place of all children }
    procedure ReplaceAll(NewChild: TNode);
    procedure RemoveTold(OldChild: TNode);
    procedure SetTextContent(const Text: UnicodeString);
    procedure Normalize;
    function CountChildren: LongInt;
    function GetElementById(const Id: TAtomicString): TElement;
    function FirstElementChild: TElement;
    { the first one below, in the order of the document, or nil }
    function FirstDescendantWithTag(const Name: TQualifiedName): TElement;
  end;

  { What has text in place of children. }
  TCharacterData = class(TNode)
  private
    FData: UnicodeString;
  public
    constructor Create(ADocument: TDocument; const Text: UnicodeString);
    function NodeValue: UnicodeString; override;
    procedure SetData(const Text: UnicodeString);
    { tells ranges and observers }
    procedure ReplaceData(Offset, Count: LongInt; const Text: UnicodeString);
    procedure ParserAppendData(const Text: UnicodeString);
    function Length: SizeInt; inline;
    property Data: UnicodeString read FData write SetData;
  end;

  TText = class(TCharacterData)
  public
    function IdlInterface: LongInt; override;
  public const
    { the parser makes no longer ones }
    kDefaultLengthLimit = 1 shl 16;
  public
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    function ContainsOnlyWhitespace: Boolean;
    { this one keeps what is before Offset }
    function SplitText(Offset: LongInt): TText;
    function WholeText: UnicodeString;
  end;

  TCDATASection = class(TText)
  public
    function IdlInterface: LongInt; override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  TComment = class(TCharacterData)
  public
    function IdlInterface: LongInt; override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  TProcessingInstruction = class(TCharacterData)
  private
    FTarget: UnicodeString;
  protected
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
  public
    constructor Create(ADocument: TDocument; const ATarget, Text: UnicodeString);
    function IdlInterface: LongInt; override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    property Target: UnicodeString read FTarget;
  end;

  TDocumentType = class(TNode)
  private
    FName, FPublicId, FSystemId: UnicodeString;
  public
    constructor Create(ADocument: TDocument; const AName, APublicId, ASystemId: UnicodeString);
    function IdlInterface: LongInt; override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    property Name: UnicodeString read FName;
    property PublicId: UnicodeString read FPublicId;
    property SystemId: UnicodeString read FSystemId;
  end;

  { an attribute that a script has as a node. Without an element it has the value itself }
  TAttr = class(TNode)
  private
    FElement: TElement;
    FName: TQualifiedName;
    FValue: UnicodeString;
    function GetValue: UnicodeString;
    procedure SetValue(const Text: UnicodeString);
  public
    constructor Create(ADocument: TDocument; const AName: TQualifiedName; const AValue: UnicodeString);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
    function NodeValue: UnicodeString; override;
    property Element: TElement read FElement;
    property Name: TQualifiedName read FName;
    property Value: UnicodeString read GetValue write SetValue;
  end;

  TDocumentFragment = class(TContainerNode)
  private
    FTemplateHost: TElement;
  public
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { of what is in a template }
    property TemplateHost: TElement read FTemplateHost write FTemplateHost;
    function GetNodeType: TNodeType; override;
    function NodeName: UnicodeString; override;
  end;

  { the root of what an element shows in place of its children. It has no parent }
  TShadowRoot = class(TDocumentFragment)
  private
    FHost: TElement;
    FSlotCount: LongInt;
    function SlotFor(Child: TNode): TSlotElement;
  public
    Mode: TShadowRootMode;
    DelegatesFocus, HasManualSlots, IsClonable, IsSerializable, IsDeclarative, KeepsRegistryNull: Boolean;
    { a TCustomElementRegistry, if it is not that of the document }
    Registry: TGarbageCollected;
    constructor Create(AHost: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventParent(Event: TEvent): TEventTarget; override;
    function IsClosedRoot: Boolean; override;
    { finds the slot of each child of the host }
    procedure AssignSlots;
    property Host: TElement read FHost;
  end;

  TClassNames = TVector<TAtomicString>;
  PClassNames = ^TClassNames;

  { An element of any language. Its attributes are a list, since there are seldom more than a few. }
  TElement = class(TContainerNode)
  private
    FTagName: TQualifiedName;
    FAttributes: TAttributes;
    FClassNames: TClassNames;
    FIdForStyleResolution: TAtomicString;
    FStyle: TGarbageCollected;
    FShadowRoot: TShadowRoot;
    FShadowPseudoId: TAtomicString;
    FAttrs: array of TAttr;
    function GetShown(Flag: TNodeFlag): Boolean;
    procedure SetShown(Flag: TNodeFlag; Value: Boolean);
    function FindAttr(const Name: TQualifiedName): TAttr;
    procedure WillChangeAttribute(const Name: TQualifiedName; const Old, New: TAtomicString; WasNull, IsNull: Boolean);
    procedure DetachAttr(const Name: TQualifiedName; const Value: TAtomicString);
  protected
    { an attribute is new, has another value, or (Null) is gone }
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); virtual;
  public
    { of a class that a script made, or nil: see blink.custom_element }
    CustomDefinition: TGarbageCollected;
    CustomState: TCustomElementState;
    CustomQueue: TGarbageCollected;
    { of <button is="x-button">, whether there is such an attribute or not. Empty if there was none }
    IsValue: TAtomicString;
    constructor Create(const Name: TQualifiedName; ADocument: TDocument); virtual;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function CompileHandler(Listener: TEventListener): TTagged; override;
    { the attribute as a node. nil if there is none }
    function AttrNode(const Name: TQualifiedName): TAttr;
    { takes the place of one with the same name, which comes back }
    function SetAttrNode(Attr: TAttr): TAttr;
    { the place in Attributes of the one that getAttribute() finds, or -1 }
    function AttributeIndex(const Name: UnicodeString): LongInt;
    { the text of its own children that are text }
    function OwnText: UnicodeString;
    { the root that scripts gave it, or nil }
    function AuthorShadowRoot: TShadowRoot;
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
    { a dialog that all others wait for }
    property IsModal: Boolean index kIsModalFlag read GetShown write SetShown;
    property IsPopoverShown: Boolean index kIsPopoverShownFlag read GetShown write SetShown;
    { of a form, to which it may belong }
    function IsFormAssociated: Boolean; virtual;
    procedure AssociateWithForm(Form: TElement); virtual;
    property TagQName: TQualifiedName read FTagName;
    property Attributes: TAttributes read FAttributes;
    { to compare with selectors: in quirks mode in small letters }
    property ClassNames: TClassNames read FClassNames;
    property IdForStyleResolution: TAtomicString read FIdForStyleResolution;
    { The same as Attributes and ClassNames, but only a place to look at. The compiler makes a copy of a property each
      time that a method of it is called, which counts all the texts in it; so whoever is in a hurry uses these }
    function AttributeList: PAttributes; inline;
    function ClassList: PClassNames; inline;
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
  { Which class an element gets is looked up by its name: see HTMLElementClasses. }
  TElementClass = class of TElement;

  THTMLElement = class(TElement)
  end;

  { the place in a shadow tree where children of the host are shown }
  TSlotElement = class(THTMLElement)
  private
    FAssigned: TVector<TNode>;
  protected
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    { what assign() was given }
    ManuallyAssigned: TNodes;
    procedure Trace(Visitor: TVisitor); override;
    { with Flatten what is in slots that are shown here, too, and if nothing is its own children }
    function AssignedNodes(Flatten: Boolean): TNodes;
    procedure Assign(Node: TNode);
  end;

  TSVGElement = class(TElement)
  end;

  TMathMLElement = class(TElement)
  end;

  { A whole page, or one that a script has made and that nobody sees. }
  TDocument = class(TContainerNode)
  private
    FCompatibilityMode: TCompatibilityMode;
    FTemplateDocument, FTemplateDocumentHost: TDocument;
    FParsing, FIsXML: Boolean;
    FCSSTarget, FFocusedElement, FHoverElement, FActiveElement: TElement;
    FIsDesignMode, FHidesFocus: Boolean;
    FInterface: LongInt;
    FVersion: QWord;
    { of the last change that may matter for the whole page, and of the last time that all styles were worked out }
    FWideVersion, FStyledVersion: QWord;
    { the others since then }
    FStyleChanges: TStyleChanges;
    FStyleChangeCount: SizeInt;
    FBaseVersion: QWord;
    FBase: TElement;
    procedure Mark(var Field: TElement; Value: TElement);
    procedure MarkChain(var Field: TElement; Value: TElement; Flag: TNodeFlag; Kind: TStyleChangeKind);
    procedure SetCSSTarget(Value: TElement);
    procedure SetFocusedElement(Value: TElement);
    procedure SetHoverElement(Value: TElement);
    procedure SetActiveElement(Value: TElement);
    procedure SetHidesFocus(Value: Boolean);
  protected
    function CanAcceptChild(NewChild, NextChild: TNode): Boolean; override;
  public
    { may templates that its parser reads declare shadow trees? }
    ReadsShadowRoots: Boolean;
    { more than 0 while the parser makes a custom element: then nobody may write into it }
    WriteBans: LongInt;
    { where its scripts run. nil if it has none }
    Realm: TRealm;
    { What CSS.registerProperty() has made known, a TPropertyRegistry. nil if nothing }
    ScriptProperties: TGarbageCollected;
    { that shows it, or nil }
    Window: TEventTarget;
    { a TCustomElementRegistry, if it is not that of the window }
    Registry: TGarbageCollected;
    { its address, and the encoding that it was read in }
    Url, ContentType, CharacterSet: UnicodeString;
    { of about:blank and about:srcdoc: where it comes from }
    BaseUrl: UnicodeString;
    { of <?xml ... ?>, if it has that. XMLStandalone is 0 if that does not say, 1 for no and 2 for yes }
    HasXMLDeclaration: Boolean;
    XMLVersion, XMLEncoding: UnicodeString;
    XMLStandalone: Byte;
    { of documents that come after it: for createHTMLDocument and the like }
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function EventParent(Event: TEvent): TEventTarget; override;
    function IdlInterface: LongInt; override;
    property DocumentInterface: LongInt read FInterface write FInterface;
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
    { the first base with an address, or nil }
    function FirstBase: TElement;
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
    property CSSTarget: TElement read FCSSTarget write SetCSSTarget;
    { what is typed goes there. nil if to none }
    property FocusedElement: TElement read FFocusedElement write SetFocusedElement;
    { the innermost element that the mouse is over, and the one where it went down. nil if none }
    property HoverElement: TElement read FHoverElement write SetHoverElement;
    property ActiveElement: TElement read FActiveElement write SetActiveElement;
    { the focus came with the mouse, and is not to be seen }
    { What DOMVersion was after the last change of something that stands in it. It may be put back by who makes changes
      that nobody is to know of }
    property Version: QWord read FVersion write FVersion;
    { What blink.page_layout needs to work out only the styles that can have changed: all of them if WideVersion is
      later than StyledVersion, and else those that StyleChanges reach }
    property WideVersion: QWord read FWideVersion write FWideVersion;
    property StyledVersion: QWord read FStyledVersion write FStyledVersion;
    property StyleChanges: TStyleChanges read FStyleChanges;
    property StyleChangeCount: SizeInt read FStyleChangeCount write FStyleChangeCount;
    property HidesFocus: Boolean read FHidesFocus write SetHidesFocus;
    { all of it can be written into }
    property IsDesignMode: Boolean read FIsDesignMode write FIsDesignMode;
  end;

  { whoever wants to know that something changes in a tree, or did }
  TDOMHooks = record
    { ranges and iterators. Index is the place before which something comes }
    Inserted: procedure(Parent: TContainerNode; Index, Count: LongInt);
    Removing: procedure(Node: TNode; Parent: TContainerNode);
    DataReplaced: procedure(Node: TCharacterData; Offset, Count, NewCount: LongInt);
    TextSplit: procedure(Old, New: TText; Offset: LongInt);
    { Child, which is text, becomes the end of Target and goes }
    TextMerged: procedure(Target, Child: TText; Length: LongInt);
    { observers. nil if there are none }
    ChildListChanged: procedure(Target: TNode; const Added, Removed: TNodes; Previous, Next: TNode);
    AttributeWillChange: procedure(Target: TElement; const Name: TQualifiedName; const Old: UnicodeString;
      WasNull: Boolean);
    DataWillChange: procedure(Target: TNode; const Old: UnicodeString);
    SlotChanged: procedure(Slot: TSlotElement);
    { of elements that a script has a class for, or may have }
    Connected, Disconnected: procedure(Element: TElement);
    Adopted: procedure(Element: TElement; Old: TDocument);
    { of those that are to have the focus as soon as they are there }
    AutofocusArrived: procedure(Element: TElement);
    CustomAttribute: procedure(Element: TElement; const Name: TQualifiedName; const Old, New: TAtomicString; WasNull,
      IsNull: Boolean);
  end;

var
  { a processing instruction came to a document, or went }
  InstructionMoved: procedure(Node: TProcessingInstruction; IsThere: Boolean);
  DOMHooks: TDOMHooks;
  { what the parser puts in right now. A script is not run before its end tag }
  JustParsed: TNode;
  { nodes are put into it one after the other, and not all of them are there }
  IsTaking: TContainerNode;
  { the focused element of a document is about to go }
  FocusGoes: procedure(Document: TDocument);
  { Node is about to go from the page, and what is shown on top may be in it }
  TopLayerGoes: procedure(Node: TNode);
  { of an element that is shown as one }
  PopoverChanged: procedure(Element: TElement);
  { a node is about to go from its parent: who looks at the tree goes on looking at it for a while }
  KeepObserving: procedure(Node: TNode; Parent: TContainerNode);
  { how the text of an attribute such as onclick becomes a function; and there is a new text, or none }
  CompileAttribute: function(Element: TEventTarget; Listener: TEventListener): TTagged;
  HandlerAttributeChanged: procedure(Element: TElement; const EventType, Value: UnicodeString; IsNull: Boolean);
  { what a window shows }
  DocumentOf: function(Realm: TRealm): TDocument;
  { goes up with every change of any tree }
  DOMVersion: QWord;
  { what DOMVersion was after the last change that may be about any document }
  SharedVersion: QWord;
  { the classes of elements that have one of their own }
  HTMLElementClasses: array[THTMLTag] of TElementClass;
  SVGElementClasses: array[TSVGTag] of TElementClass;
  MathMLElementClasses: array[TMathMLTag] of TElementClass;

{ what scripts see of elements }
{$I blink.element_interfaces.inc}

{ --- walking, in the order of the document. nil after the last --- }

{ StayWithin: only the nodes below that one. nil is for no limit }
function NextNode(Node: TNode; StayWithin: TNode = nil): TNode;
function NextNodeSkippingChildren(Node: TNode; StayWithin: TNode = nil): TNode;
function NextElement(Node: TNode; StayWithin: TNode = nil): TElement;
function NextElementSibling(Node: TNode): TElement;
function PreviousElementSibling(Node: TNode): TElement;

{ the last one below }
function PreviousNode(Node: TNode; StayWithin: TNode = nil): TNode;
{ also into shadow trees }
function NextNodeInShadow(Node: TNode; StayWithin: TNode): TNode;

{ --- the tree as it is shown: with the shadow trees, and without the children of a host that no slot shows --- }

function FlatFirstChild(Node: TNode): TNode;
function FlatNextSibling(Node: TNode): TNode;
{ nil also for what is not shown }
function FlatParentElement(Node: TNode): TElement;

{ something has changed that any page may show }
procedure NoteSharedChange;
{ goes up when something in that document has changed, or something that any page may show }
function VersionOf(Document: TDocument): QWord;

var
  { Has there been an <audio> or <video> in any page? Their controls are looked after with each layout, and most pages
    have none. }
  HasSeenMedia: Boolean;

implementation

uses v8.roots, blink.string_functions, blink.names;

{ --- walking --- }

var
  { has there been a <base> in any page? Most have none, and then nobody has to look for it }
  HasSeenBase: Boolean;

{ False also for nil }
function IsElement(Node: TNode): Boolean; inline;
begin
  Result := (Node <> nil) and (kIsElementFlag in Node.FFlags);
end;

{ The next node that is not below Node: its neighbour, or that of the nearest parent that has one. }
function NextNodeSkippingChildren(Node, StayWithin: TNode): TNode;
begin
  while (Node <> nil) and (Node <> StayWithin) do
  begin
    if Node.FNext <> nil then Exit(Node.FNext);
    Node := Node.FParent;
  end;
  Result := nil;
end;

{ In the order of the document a node comes before its children, and these before its neighbours. }
function NextNode(Node, StayWithin: TNode): TNode;
begin
  Result := Node.FirstChild;
  if Result = nil then Result := NextNodeSkippingChildren(Node, StayWithin);
end;

function NextElement(Node, StayWithin: TNode): TElement;
begin
  repeat
    Node := NextNode(Node, StayWithin);
  until (Node = nil) or IsElement(Node);
  Result := TElement(Node);
end;

function NextElementSibling(Node: TNode): TElement;
begin
  repeat
    Node := Node.FNext;
  until (Node = nil) or IsElement(Node);
  Result := TElement(Node);
end;

function PreviousElementSibling(Node: TNode): TElement;
begin
  repeat
    Node := Node.FPrevious;
  until (Node = nil) or IsElement(Node);
  Result := TElement(Node);
end;

{ For a host this is the first child of its shadow tree, and for a slot the first node that it shows. }
function FlatFirstChild(Node: TNode): TNode;
begin
  if not IsElement(Node) then Exit(Node.FirstChild);
  if TElement(Node).FShadowRoot <> nil then Result := TElement(Node).FShadowRoot.FirstChild
  else if (Node is TSlotElement) and (TSlotElement(Node).FAssigned.Size > 0) then
    Result := TSlotElement(Node).FAssigned[0]
  else Result := Node.FirstChild;
end;

{ For a node in a slot, the next one is the next in that slot. }
function FlatNextSibling(Node: TNode): TNode;
var Index: SizeInt;
begin
  if Node.FAssignedSlot = nil then Exit(Node.FNext);
  { mostly the next is just the next; what is left out are comments }
  Result := Node.FNext;
  while (Result <> nil) and (Result.FAssignedSlot = nil) and not IsElement(Result) and not (Result is TText) do
    Result := Result.FNext;
  if (Result <> nil) and (Result.FAssignedSlot = Node.FAssignedSlot) then Exit;
  Index := Node.FAssignedSlot.FAssigned.Find(Node) + 1;
  if Index < Node.FAssignedSlot.FAssigned.Size then Result := Node.FAssignedSlot.FAssigned[Index] else Result := nil;
end;

{ The other way up. }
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

{ The last node below the neighbour before it, or its parent. }
function PreviousNode(Node, StayWithin: TNode): TNode;
begin
  if Node = StayWithin then Exit(nil);
  if Node.FPrevious = nil then Exit(Node.FParent);
  Result := Node.FPrevious;
  while Result.LastChild <> nil do Result := Result.LastChild;
end;

{ A shadow tree comes right behind its host, and before the children of the host. }
function NextNodeInShadow(Node, StayWithin: TNode): TNode;
begin
  if IsElement(Node) and (TElement(Node).FShadowRoot <> nil) then Exit(TElement(Node).FShadowRoot);
  Result := Node.FirstChild;
  while (Result = nil) and (Node <> StayWithin) do
  begin
    { behind a shadow tree come the children of its host }
    if Node is TShadowRoot then
    begin
      Node := TShadowRoot(Node).FHost;
      Result := Node.FirstChild;
      if Result <> nil then Exit;
      if Node = StayWithin then Exit;
    end;
    Result := Node.FNext;
    if Result = nil then Node := Node.FParent;
    if Node = nil then Exit;
  end;
end;

{ --- TNode --- }

procedure TNodeExtras.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FObjects) do Visitor.Trace(FObjects[I]);
  for I := 0 to High(Observers) do Visitor.Trace(Observers[I]);
end;

{ Made when something has to be put there. }
function TNode.EnsureExtras: TNodeExtras;
begin
  if FExtras = nil then FExtras := TNodeExtras.Create;
  Result := FExtras;
end;

{ A few names in a list: a table would be slower and larger. }
function TNode.GetPart(const Name: UnicodeString): TScriptWrappable;
var I: SizeInt;
begin
  if FExtras <> nil then
    for I := 0 to High(FExtras.FNames) do
      if FExtras.FNames[I] = Name then Exit(FExtras.FObjects[I]);
  Result := nil;
end;

procedure TNode.SetPart(const Name: UnicodeString; Value: TScriptWrappable);
var I: SizeInt;
begin
  EnsureExtras;
  for I := 0 to High(FExtras.FNames) do
    if FExtras.FNames[I] = Name then
    begin
      FExtras.FObjects[I] := Value;
      Exit;
    end;
  Insert(Name, FExtras.FNames, 0);
  Insert(Value, FExtras.FObjects, 0);
end;

{ --- a node that gets events --- }

{ From a node that a slot shows, an event goes to that slot. Shadow roots, documents and windows go on in their own way.
  }
function TNode.EventParent(Event: TEvent): TEventTarget;
begin
  if FAssignedSlot <> nil then Result := FAssignedSlot else Result := FParent;
end;

function TNode.IsSlotted: Boolean;
begin
  Result := FAssignedSlot <> nil;
end;

function TNode.IsInShadow: Boolean;
begin
  Result := IsInShadowTree;
end;

function TNode.IsInClosedShadow: Boolean;
var Root: TShadowRoot;
begin
  Root := ContainingShadowRoot;
  Result := (Root <> nil) and (Root.Mode <> kOpenMode);
end;

function TNode.RootIncludes(Other: TEventTarget): Boolean;
begin
  Result := (Other is TNode) and TreeRoot.ShadowIncludes(TNode(Other));
end;

{ What Other may know of this node. If it is in a shadow tree that Other is not in, that is the host of the tree, and so
  on outwards. }
function TNode.Retargeted(Other: TEventTarget): TEventTarget;
var Root: TShadowRoot; Node: TNode;
begin
  Node := Self;
  repeat
    Root := Node.ContainingShadowRoot;
    if (Root = nil) or ((Other is TNode) and Root.ShadowIncludes(TNode(Other))) then Exit(Node);
    Node := Root.FHost;
  until False;
end;

function TNode.EventRealm: TRealm;
begin
  Result := FDocument.Realm;
end;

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
  Visitor.Trace(FExtras);
end;

function TNode.NodeValue: UnicodeString;
begin
  Result := '';
end;

{ All text below it, joined. }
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

{ See TNodeFlag. }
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
  Result := kIsElementFlag in FFlags;
end;

function TNode.IsHTMLElement: Boolean;
begin
  Result := kIsHTMLElementFlag in FFlags;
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
  Result := IsElement(Self) and TElement(Self).FTagName.Matches(Name);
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
  if IsElement(FParent) then Result := TElement(FParent) else Result := nil;
end;

function TNode.IsInShadowTree: Boolean;
begin
  Result := kIsInShadowTreeFlag in FFlags;
end;

{ The flag spares most nodes the way up to the root. }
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
  { what is on show, and in no shadow tree, is in the document }
  if (FParent <> nil) and (FFlags * [kIsConnectedFlag, kIsInShadowTreeFlag] = [kIsConnectedFlag]) then
    Exit(GetDocument);
  Result := Self;
  while Result.FParent <> nil do Result := Result.FParent;
end;

function TNode.NodeIndex: LongInt;
var Node: TNode;
begin
  Result := 0;
  Node := FPrevious;
  while Node <> nil do
  begin
    Inc(Result);
    Node := Node.FPrevious;
  end;
end;

function TNode.ParentOrShadowHost: TNode;
begin
  if Self is TShadowRoot then Result := TShadowRoot(Self).FHost else Result := FParent;
end;

function TNode.ContainingShadowRoot: TShadowRoot;
var Root: TNode;
begin
  if not IsInShadowTree then Exit(nil);
  Root := TreeRoot;
  if Root is TShadowRoot then Result := TShadowRoot(Root) else Result := nil;
end;

function TNode.ShadowIncludingRoot: TNode;
begin
  Result := TreeRoot;
  while Result is TShadowRoot do Result := TShadowRoot(Result).FHost.TreeRoot;
end;

function TNode.ShadowIncludes(Other: TNode): Boolean;
begin
  while (Other <> nil) and (Other <> Self) do Other := Other.ParentOrShadowHost;
  Result := Other <> nil;
end;

function TNode.IsSlottable: Boolean;
begin
  Result := IsElement(Self) or (Self is TText);
end;

{ Same kind, same name, same attributes in any order, and the same children. }
function TNode.IsEqualNode(Other: TNode): Boolean;
var A, B: TNode; Attribute: TAttribute; I: SizeInt;
begin
  if Other = nil then Exit(False);
  if Other = Self then Exit(True);
  if GetNodeType <> Other.GetNodeType then Exit(False);
  case GetNodeType of
    kDocumentTypeNode:
      if (TDocumentType(Self).Name <> TDocumentType(Other).Name) or
         (TDocumentType(Self).PublicId <> TDocumentType(Other).PublicId) or
         (TDocumentType(Self).SystemId <> TDocumentType(Other).SystemId) then Exit(False);
    kElementNode:
      begin
        if (TElement(Self).TagQName <> TElement(Other).TagQName) or
           (TElement(Self).Attributes.Size <> TElement(Other).Attributes.Size) then Exit(False);
        for Attribute in TElement(Self).Attributes do
        begin
          I := FindAttributeIndex(TElement(Other).FAttributes, Attribute.Name);
          if (I = kNotFound) or (TElement(Other).FAttributes[I].Value <> Attribute.Value) then Exit(False);
        end;
      end;
    kAttributeNode:
      if not TAttr(Self).FName.Matches(TAttr(Other).FName) or (TAttr(Self).Value <> TAttr(Other).Value) then
        Exit(False);
  else
    if (NodeName <> Other.NodeName) or (NodeValue <> Other.NodeValue) then Exit(False);
  end;
  A := FirstChild;
  B := Other.FirstChild;
  while (A <> nil) and (B <> nil) do
  begin
    if not A.IsEqualNode(B) then Exit(False);
    A := A.FNext;
    B := B.FNext;
  end;
  Result := A = B;
end;

{ Which of the two comes first, and is one within the other? Attributes count as if they came right behind their
  element. }
function TNode.ComparePosition(Other: TNode): LongInt;
const
  kDisconnected = 1;
  kPreceding = 2;
  kFollowing = 4;
  kContains = 8;
  kContainedBy = 16;
  kSpecific = 32;
var
  Mine, Its, Node: TNode;
  MyAttr, ItsAttr: TAttr;
  MyDepth, ItsDepth, I: LongInt;
  Attribute: TAttribute;

  { Nodes of different trees have no order. The standard wants one that stays the same, for which their addresses do. }
  function Apart: LongInt;
  begin
    if PtrUInt(Pointer(Self)) > PtrUInt(Pointer(Other)) then Result := kPreceding else Result := kFollowing;
    Result := Result or kDisconnected or kSpecific;
  end;

begin
  if Other = Self then Exit(0);
  MyAttr := nil;
  ItsAttr := nil;
  Mine := Self;
  Its := Other;
  if Self is TAttr then
  begin
    MyAttr := TAttr(Self);
    Mine := MyAttr.FElement;
  end;
  if Other is TAttr then
  begin
    ItsAttr := TAttr(Other);
    Its := ItsAttr.FElement;
  end;
  if (Mine = nil) or (Its = nil) then Exit(Apart);
  if (MyAttr <> nil) and (ItsAttr <> nil) and (Mine = Its) then
    for Attribute in TElement(Mine).Attributes do
    begin
      if Attribute.Name = ItsAttr.FName then Exit(kSpecific or kPreceding);
      if Attribute.Name = MyAttr.FName then Exit(kSpecific or kFollowing);
    end;
  if Mine.TreeRoot <> Its.TreeRoot then Exit(Apart);
  if ((ItsAttr = nil) and (Its <> Mine) and Its.Contains(Mine)) or ((MyAttr <> nil) and (Mine = Its)) then
    Exit(kContains or kPreceding);
  if ((MyAttr = nil) and (Its <> Mine) and Mine.Contains(Its)) or ((ItsAttr <> nil) and (Mine = Its)) then
    Exit(kContainedBy or kFollowing);
  { Neither is above the other. So both are followed up until they have the same parent, and there it is seen which
    comes first. }
  MyDepth := 0;
  Node := Mine;
  while Node.FParent <> nil do
  begin
    Inc(MyDepth);
    Node := Node.FParent;
  end;
  ItsDepth := 0;
  Node := Its;
  while Node.FParent <> nil do
  begin
    Inc(ItsDepth);
    Node := Node.FParent;
  end;
  { with an attribute, one may be above the other }
  if Its.Contains(Mine) then Exit(kPreceding);
  if Mine.Contains(Its) then Exit(kFollowing);
  for I := ItsDepth to MyDepth - 1 do Mine := Mine.FParent;
  for I := MyDepth to ItsDepth - 1 do Its := Its.FParent;
  while Mine.FParent <> Its.FParent do
  begin
    Mine := Mine.FParent;
    Its := Its.FParent;
  end;
  Node := Mine;
  while (Node <> nil) and (Node <> Its) do Node := Node.FNext;
  if Node <> nil then Result := kFollowing else Result := kPreceding;
end;

procedure TNode.DidInsertSubtree;
begin
end;

procedure TNode.CopyStateTo(Copy: TNode);
begin
end;

procedure TNode.CopyContentTo(Copy: TNode);
begin
end;

{ Makes a node of the same class with the same state. Listeners are not copied, nor is anything that scripts have put on
  the object. }
function TNode.CloneNode(Deep: Boolean; Document_: TDocument): TNode;
var
  Child, Copy_: TNode;
  Attribute: TAttribute;
  Doc: TDocument;
  Root, Old: TShadowRoot;
begin
  Doc := Document_;
  if Doc = nil then Doc := FDocument;
  if IsElement(Self) then
  begin
    Result := Doc.CreateElement(TElement(Self).TagQName);
    TElement(Result).IsValue := TElement(Self).IsValue;
    if not TElement(Self).IsValue.IsEmpty then TElement(Result).CustomState := kUndefinedElement;
    for Attribute in TElement(Self).Attributes do
    begin
      TElement(Result).FAttributes.PushBack(Attribute);
      TElement(Result).AttributeChanged(Attribute.Name, Attribute.Value, False);
    end;
  end
  else if Self is TDocument then
  begin
    Result := TDocument.Create;
    Doc := TDocument(Result);
    Doc.Realm := TDocument(Self).Realm;
    Doc.FInterface := TDocument(Self).FInterface;
    Doc.FIsXML := TDocument(Self).FIsXML;
    Doc.FCompatibilityMode := TDocument(Self).FCompatibilityMode;
    Doc.Url := TDocument(Self).Url;
    Doc.ContentType := TDocument(Self).ContentType;
    Doc.CharacterSet := TDocument(Self).CharacterSet;
    Doc.ReadsShadowRoots := TDocument(Self).ReadsShadowRoots;
  end
  else if Self is TDocumentFragment then Result := TDocumentFragment.Create(Doc)
  else if Self is TAttr then Result := TAttr.Create(Doc, TAttr(Self).FName, TAttr(Self).Value)
  else if Self is TDocumentType then
    Result := TDocumentType.Create(Doc, TDocumentType(Self).Name, TDocumentType(Self).PublicId,
      TDocumentType(Self).SystemId)
  else if Self is TCDATASection then Result := TCDATASection.Create(Doc, TText(Self).Data)
  else if Self is TText then Result := TText.Create(Doc, TText(Self).Data)
  else if Self is TComment then Result := TComment.Create(Doc, TComment(Self).Data)
  else if Self is TProcessingInstruction then
    Result := TProcessingInstruction.Create(Doc, TProcessingInstruction(Self).Target, TCharacterData(Self).Data)
  else Exit(nil);
  CopyStateTo(Result);
  if IsElement(Self) then
  begin
    Old := TElement(Self).AuthorShadowRoot;
    { The shadow tree is only copied if whoever made it has allowed that. }
    if (Old <> nil) and Old.IsClonable then
    begin
      Root := TElement(Result).AttachShadow;
      Root.Mode := Old.Mode;
      Root.DelegatesFocus := Old.DelegatesFocus;
      Root.HasManualSlots := Old.HasManualSlots;
      Root.IsClonable := True;
      Root.IsSerializable := Old.IsSerializable;
      Root.IsDeclarative := Old.IsDeclarative;
      Child := Old.FirstChild;
      while Child <> nil do
      begin
        Root.ParserAppendChild(Child.CloneNode(True, Doc));
        Child := Child.NextSibling;
      end;
      Root.AssignSlots;
    end;
  end;
  if not Deep or not IsContainerNode then Exit;
  CopyContentTo(Result);
  Child := FirstChild;
  while Child <> nil do
  begin
    Copy_ := Child.CloneNode(True, Doc);
    TContainerNode(Result).ParserAppendChild(Copy_);
    Child := Child.NextSibling;
  end;
end;

procedure TNode.Remove;
begin
  if FParent <> nil then FParent.RemoveTold(Self);
end;

{ Takes over from the parent whether it is in a page, and in a shadow tree. }
procedure TNode.InsertedInto(InsertionPoint: TContainerNode);
begin
  if InsertionPoint.IsConnected then SetFlag(kIsConnectedFlag);
  if InsertionPoint.IsInShadowTree then SetFlag(kIsInShadowTreeFlag);
end;

{ A node that is still below a shadow root stays in a shadow tree, even if that has left the page. }
procedure TNode.RemovedFrom(InsertionPoint: TContainerNode);
begin
  SetFlag(kIsConnectedFlag, False);
  if IsInShadowTree and not (TreeRoot is TShadowRoot) then SetFlag(kIsInShadowTreeFlag, False);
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

procedure TContainerNode.ChildrenInserted;
begin
end;

{ Only documents have further rules. }
function TContainerNode.CanAcceptChild(NewChild, NextChild: TNode): Boolean;
begin
  Result := not (NewChild is TDocument) and not (NewChild is TDocumentType);
end;

{ Takes a child out of the chain. }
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

{ Puts a child into the chain before another. }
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

{ And at its end. }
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

procedure NoteSharedChange;
begin
  Inc(DOMVersion);
  SharedVersion := DOMVersion;
end;

function VersionOf(Document: TDocument): QWord;
begin
  Result := Document.FVersion;
  if SharedVersion > Result then Result := SharedVersion;
end;

{ What is in no page changes nothing that is to be seen. }
procedure TNode.NoteChange;
begin
  Inc(DOMVersion);
  if not IsConnected or (GetDocument = nil) then Exit;
  GetDocument.FVersion := DOMVersion;
  GetDocument.FWideVersion := DOMVersion;
  { all of them are part of this now }
  GetDocument.FStyleChangeCount := 0;
end;

{ Kept for blink.style_engine. If there are very many, looking at the whole page is no more work. }
procedure AddStyleChange(Node, Other: TNode; Kind: TStyleChangeKind; const Name: TQualifiedName; const Old,
  New: TAtomicString);
const
  kMost = 20000;
var
  Document: TDocument;
begin
  Inc(DOMVersion);
  Document := Node.GetDocument;
  if not Node.IsConnected or (Document = nil) then Exit;
  Document.FVersion := DOMVersion;
  { something that reaches further is noted already }
  if Document.FWideVersion > Document.FStyledVersion then Exit;
  if Document.FStyleChangeCount = kMost then
  begin
    Document.FWideVersion := DOMVersion;
    Document.FStyleChangeCount := 0;
    Exit;
  end;
  if Document.FStyleChangeCount = System.Length(Document.FStyleChanges) then
    SetLength(Document.FStyleChanges, Document.FStyleChangeCount * 2 + 16);
  Document.FStyleChanges[Document.FStyleChangeCount].Kind := Kind;
  Document.FStyleChanges[Document.FStyleChangeCount].Node := Node;
  Document.FStyleChanges[Document.FStyleChangeCount].Other := Other;
  Document.FStyleChanges[Document.FStyleChangeCount].Name := Name;
  Document.FStyleChanges[Document.FStyleChangeCount].Old := Old;
  Document.FStyleChanges[Document.FStyleChangeCount].New := New;
  Inc(Document.FStyleChangeCount);
end;

procedure TNode.NoteStyleChange(Kind: TStyleChangeKind);
begin
  AddStyleChange(Self, nil, Kind, Default(TQualifiedName), Default(TAtomicString), Default(TAtomicString));
end;

{ Tells all nodes of the new part that they have come here. No script runs in here, but what has to run is noted. }
procedure TContainerNode.NotifyNodeInserted(Root: TNode);
var Node: TNode;
begin
  AddStyleChange(Self, Root, kNodeInserted, Default(TQualifiedName), Default(TAtomicString), Default(TAtomicString));
  Node := Root;
  while Node <> nil do
  begin
    Node.InsertedInto(Self);
    if IsElement(Node) and (TElement(Node).CustomState > kUncustomized) and Node.IsConnected and
      Assigned(DOMHooks.Connected) then
      DOMHooks.Connected(TElement(Node));
    if IsElement(Node) and Node.IsConnected and Assigned(DOMHooks.AutofocusArrived) and
      TElement(Node).HasAttribute(kAutofocusAttr) then
      DOMHooks.AutofocusArrived(TElement(Node));
    Node := NextNodeInShadow(Node, Root);
  end;
  ChildrenChanged;
  if IsElement(Self) and (TElement(Self).FShadowRoot <> nil) then TElement(Self).FShadowRoot.AssignSlots;
end;

{ Tells them that they have gone. If the document has kept one of them as the focused one or the like, it forgets it. }
procedure TContainerNode.NotifyNodeRemoved(Root: TNode);
var Node: TNode; WasConnected: Boolean;
begin
  AddStyleChange(Self, Root, kNodeRemoved, Default(TQualifiedName), Default(TAtomicString), Default(TAtomicString));
  WasConnected := Root.IsConnected;
  Root.FAssignedSlot := nil;
  Node := Root;
  while Node <> nil do
  begin
    Node.RemovedFrom(Self);
    if WasConnected then
    begin
      { all around it no longer has the focus or the mouse in it }
      if (Node = FDocument.FFocusedElement) or (Node = FDocument.FHoverElement) or
        (Node = FDocument.FActiveElement) then NoteChange;
      if Node = FDocument.FFocusedElement then FDocument.FFocusedElement := nil;
      if Node = FDocument.FHoverElement then FDocument.FHoverElement := nil;
      if Node = FDocument.FActiveElement then FDocument.FActiveElement := nil;
      if IsElement(Node) and (TElement(Node).CustomDefinition <> nil) then DOMHooks.Disconnected(TElement(Node));
    end;
    Node := NextNodeInShadow(Node, Root);
  end;
  ChildrenChanged;
  if IsElement(Self) and (TElement(Self).FShadowRoot <> nil) then TElement(Self).FShadowRoot.AssignSlots;
end;

{ makes the node one that belongs nowhere, but to this document }
procedure TContainerNode.Take(NewChild: TNode);
begin
  if NewChild.FParent <> nil then NewChild.FParent.ParserRemoveChild(NewChild);
  if NewChild.FDocument <> FDocument then FDocument.AdoptNode(NewChild);
end;

{ all elements of these trees, which are in the page now, may do what they do there: load or run something }
procedure TellInserted(const Nodes: array of TNode);
var All: TNodes; I, Count: LongInt; Node: TNode;
begin
  { what these do may change the tree }
  All := nil;
  Count := 0;
  for I := 0 to High(Nodes) do
  begin
    Node := Nodes[I];
    while Node <> nil do
    begin
      if IsElement(Node) then
      begin
        if Count = System.Length(All) then SetLength(All, Count * 2 + 4);
        All[Count] := Node;
        Inc(Count);
      end;
      Node := NextNodeInShadow(Node, Nodes[I]);
    end;
  end;
  for I := 0 to Count - 1 do All[I].DidInsertSubtree;
end;

{ What the parser uses: observers are told by it and not by us, since it puts many nodes in at once. }
procedure TContainerNode.ParserAppendChild(NewChild: TNode);
begin
  { A second doctype and the like are dropped. }
  if (Self is TDocument) and not CanAcceptChild(NewChild, nil) then Exit;
  Take(NewChild);
  AppendChildCommon(NewChild);
  NotifyNodeInserted(NewChild);
  if IsConnected and IsElement(NewChild) then
  begin
    JustParsed := NewChild;
    TellInserted([NewChild]);
    JustParsed := nil;
  end;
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
  if IsConnected and IsElement(NewChild) then
  begin
    JustParsed := NewChild;
    TellInserted([NewChild]);
    JustParsed := nil;
  end;
end;

{ Ranges are told before, while the node still has its place. }
procedure TContainerNode.ParserRemoveChild(OldChild: TNode);
begin
  if OldChild.FParent <> Self then Exit;
  if Assigned(DOMHooks.Removing) then DOMHooks.Removing(OldChild, Self);
  if Assigned(KeepObserving) then KeepObserving(OldChild, Self);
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

{ For the code of the browser, which does not want exceptions. Of a fragment the children go in, one by one. }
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

{ --- the same as scripts have it --- }

{ What the DOM standard calls "ensure pre-insert validity", with the messages of Chromium. }
function TContainerNode.CheckInsertion(NewChild, NextChild, Replaced: TNode; out Error: TInsertionError): Boolean;

  function Fail(Code: TDOMExceptionCode; const Message: UnicodeString): Boolean;
  begin
    Error.Code := Code;
    Error.Message := Message;
    Result := False;
  end;

  { Would the node become its own ancestor? This also looks through shadow roots and templates to their hosts. }
  function HostIncludes: Boolean;
  var Node, Root: TNode;
  begin
    Node := Self;
    repeat
      if NewChild.Contains(Node) then Exit(True);
      Root := Node.TreeRoot;
      if Root is TShadowRoot then Node := TShadowRoot(Root).FHost
      else if Root is TDocumentFragment then Node := TDocumentFragment(Root).FTemplateHost
      else Node := nil;
    until Node = nil;
    Result := False;
  end;

  { Is there a child of this kind from First up to Last, other than the one that goes? }
  function HasOther(NodeType: TNodeType; First, Last: TNode): Boolean;
  begin
    while (First <> nil) and (First <> Last) do
    begin
      if (First.GetNodeType = NodeType) and (First <> Replaced) then Exit(True);
      First := First.FNext;
    end;
    Result := False;
  end;

const
  kOrder = TDOMExceptionCode.kHierarchyRequestError;
var
  Node: TNode;
  Count: LongInt;
begin
  { mostly it is this }
  if IsElement(Self) and IsElement(NewChild) and (NewChild.FirstChild = nil) and (NewChild <> Self) and
     (TElement(NewChild).FShadowRoot = nil) and ((NextChild = nil) or (NextChild.FParent = Self)) and
     ((Replaced = nil) or (Replaced.FParent = Self)) and not HostIncludes then Exit(True);
  if HostIncludes then Exit(Fail(kOrder, 'The new child element contains the parent.'));
  if (NextChild <> nil) and (NextChild.FParent <> Self) then
    Exit(Fail(TDOMExceptionCode.kNotFoundError,
      'The node before which the new node is to be inserted is not a child of this node.'));
  if (Replaced <> nil) and (Replaced.FParent <> Self) then
    Exit(Fail(TDOMExceptionCode.kNotFoundError, 'The node to be replaced is not a child of this node.'));
  if (NewChild is TDocument) or (NewChild is TShadowRoot) or (NewChild is TAttr) then
    Exit(Fail(kOrder, 'Nodes of type ''' + NewChild.NodeName + ''' may not be inserted inside nodes of type ''' +
      NodeName + '''.'));
  { From here on only documents: one doctype, then one element, and no text. }
  if not (Self is TDocument) then
  begin
    if NewChild is TDocumentType then
      Exit(Fail(kOrder, 'Nodes of type ''' + NewChild.NodeName + ''' may not be inserted inside nodes of type ''' +
        NodeName + '''.'));
    Exit(True);
  end;
  if Replaced <> nil then NextChild := Replaced;
  if NewChild is TText then
    Exit(Fail(kOrder, 'Nodes of type ''#text'' may not be inserted inside nodes of type ''#document''.'));
  if NewChild is TDocumentFragment then
  begin
    Count := 0;
    Node := NewChild.FirstChild;
    while Node <> nil do
    begin
      if Node is TText then
        Exit(Fail(kOrder, 'Nodes of type ''#text'' may not be inserted inside nodes of type ''#document''.'));
      if IsElement(Node) then Inc(Count);
      Node := Node.FNext;
    end;
    if Count = 0 then Exit(True);
    if Count > 1 then Exit(Fail(kOrder, 'Only one element on document allowed.'));
  end;
  if IsElement(NewChild) or (NewChild is TDocumentFragment) then
  begin
    if HasOther(kElementNode, FFirstChild, nil) then Exit(Fail(kOrder, 'Only one element on document allowed.'));
    if (NextChild <> nil) and HasOther(kDocumentTypeNode, NextChild, nil) then
      Exit(Fail(kOrder, 'Cannot insert an element before a doctype.'));
  end
  else if NewChild is TDocumentType then
  begin
    if HasOther(kDocumentTypeNode, FFirstChild, nil) then Exit(Fail(kOrder, 'Only one doctype on document allowed.'));
    if HasOther(kElementNode, FFirstChild, NextChild) then
      Exit(Fail(kOrder, 'Cannot insert a doctype after the root element.'));
  end;
  Result := True;
end;

{ As an array, which stays the same while the tree changes. }
function ChildrenOf(Node: TNode): TNodes;
var Child: TNode; Count: SizeInt;
begin
  Result := nil;
  Count := 0;
  Child := Node.FirstChild;
  while Child <> nil do
  begin
    if Count = System.Length(Result) then SetLength(Result, Count * 2 + 4);
    Result[Count] := Child;
    Inc(Count);
    Child := Child.NextSibling;
  end;
  SetLength(Result, Count);
end;

{ All nodes get their places first, and only then may scripts run, as the standard has it. }
procedure TContainerNode.InsertAll(const Nodes: TNodes; NextChild: TNode);
var I: SizeInt; Before: TContainerNode;
begin
  Before := IsTaking;
  IsTaking := Self;
  if (NextChild <> nil) and Assigned(DOMHooks.Inserted) then
    DOMHooks.Inserted(Self, NextChild.NodeIndex, System.Length(Nodes));
  for I := 0 to High(Nodes) do
  begin
    if Nodes[I].FDocument <> FDocument then FDocument.AdoptNode(Nodes[I]);
    if NextChild <> nil then InsertBeforeCommon(NextChild, Nodes[I]) else AppendChildCommon(Nodes[I]);
    NotifyNodeInserted(Nodes[I]);
  end;
  IsTaking := Before;
  if IsConnected then TellInserted(Nodes);
  ChildrenInserted;
end;

{ For insertBefore and appendChild. The node leaves its old place, then observers are told, and then it goes in. }
procedure TContainerNode.Insert(NewChild, NextChild: TNode);
var Nodes: TNodes; Previous, Child: TNode;
begin
  if NextChild = NewChild then NextChild := NewChild.FNext;
  if NewChild is TDocumentFragment then
  begin
    Nodes := ChildrenOf(NewChild);
    if Nodes = nil then Exit;
    for Child in Nodes do TContainerNode(NewChild).ParserRemoveChild(Child);
    if Assigned(DOMHooks.ChildListChanged) then DOMHooks.ChildListChanged(NewChild, nil, Nodes, nil, nil);
  end
  else
  begin
    if NewChild.FParent <> nil then NewChild.FParent.RemoveTold(NewChild);
    SetLength(Nodes, 1);
    Nodes[0] := NewChild;
  end;
  if NextChild <> nil then Previous := NextChild.FPrevious else Previous := FLastChild;
  if Assigned(DOMHooks.ChildListChanged) then DOMHooks.ChildListChanged(Self, Nodes, nil, Previous, NextChild);
  InsertAll(Nodes, NextChild);
end;

{ For replaceChild. Observers hear of both changes at once. }
procedure TContainerNode.Replace(OldChild, NewChild: TNode);
var Nodes, Gone: TNodes; Previous, Next, Child: TNode;
begin
  { Where the new nodes go: before what comes next, unless that is the new node itself. }
  Next := OldChild.FNext;
  if Next = NewChild then Next := NewChild.FNext;
  Previous := OldChild.FPrevious;
  Gone := nil;
  if NewChild is TDocumentFragment then
  begin
    Nodes := ChildrenOf(NewChild);
    for Child in Nodes do TContainerNode(NewChild).ParserRemoveChild(Child);
    if (Nodes <> nil) and Assigned(DOMHooks.ChildListChanged) then
      DOMHooks.ChildListChanged(NewChild, nil, Nodes, nil, nil);
  end
  else
  begin
    if NewChild = Previous then Previous := NewChild.FPrevious;
    if (NewChild.FParent <> nil) and (NewChild <> OldChild) then NewChild.FParent.RemoveTold(NewChild);
    SetLength(Nodes, 1);
    Nodes[0] := NewChild;
  end;
  if OldChild.FParent = Self then
  begin
    SetLength(Gone, 1);
    Gone[0] := OldChild;
    ParserRemoveChild(OldChild);
  end;
  if Assigned(DOMHooks.ChildListChanged) then DOMHooks.ChildListChanged(Self, Nodes, Gone, Previous, Next);
  if Nodes <> nil then InsertAll(Nodes, Next);
end;

{ For textContent, innerHTML and replaceChildren. }
procedure TContainerNode.ReplaceAll(NewChild: TNode);
var Nodes, Gone: TNodes; Child: TNode;
begin
  Gone := ChildrenOf(Self);
  Nodes := nil;
  if NewChild is TDocumentFragment then
  begin
    Nodes := ChildrenOf(NewChild);
    for Child in Nodes do TContainerNode(NewChild).ParserRemoveChild(Child);
    if (Nodes <> nil) and Assigned(DOMHooks.ChildListChanged) then
      DOMHooks.ChildListChanged(NewChild, nil, Nodes, nil, nil);
  end
  else if NewChild <> nil then
  begin
    SetLength(Nodes, 1);
    Nodes[0] := NewChild;
  end;
  for Child in Gone do ParserRemoveChild(Child);
  if ((Gone <> nil) or (Nodes <> nil)) and Assigned(DOMHooks.ChildListChanged) then
    DOMHooks.ChildListChanged(Self, Nodes, Gone, nil, nil);
  if Nodes <> nil then InsertAll(Nodes, nil);
end;

{ For removeChild and remove(). Before that, the focus and what is shown on top have to leave the part that goes. This
  can run scripts, and so the node may be somewhere else afterwards. }
procedure TContainerNode.RemoveTold(OldChild: TNode);
var Gone: TNodes; Previous, Next: TNode;
begin
  if (FDocument.FFocusedElement <> nil) and IsConnected and Assigned(FocusGoes) and
    OldChild.ShadowIncludes(FDocument.FFocusedElement) then
  begin
    FocusGoes(FDocument);
    if OldChild.FParent <> Self then Exit;
  end;
  if IsConnected and Assigned(TopLayerGoes) then
  begin
    TopLayerGoes(OldChild);
    if OldChild.FParent <> Self then Exit;
  end;
  if Assigned(DOMHooks.ChildListChanged) then
  begin
    SetLength(Gone, 1);
    Gone[0] := OldChild;
    Previous := OldChild.FPrevious;
    Next := OldChild.FNext;
    DOMHooks.ChildListChanged(Self, nil, Gone, Previous, Next);
  end;
  ParserRemoveChild(OldChild);
end;

procedure TContainerNode.SetTextContent(const Text: UnicodeString);
begin
  if Text = '' then ReplaceAll(nil) else ReplaceAll(TText.Create(FDocument, Text));
end;

{ Joins neighbouring texts into one, and removes empty ones. Ranges move along with their text. }
procedure TContainerNode.Normalize;
var Node, Next: TNode; Text: TText; Size: LongInt;
begin
  Node := NextNode(Self, Self);
  while Node <> nil do
  begin
    if (Node is TText) and not (Node is TCDATASection) then
    begin
      Text := TText(Node);
      if Text.FData = '' then
      begin
        Node := NextNode(Text, Self);
        Text.Remove;
        Continue;
      end;
      Next := Text.FNext;
      Size := System.Length(Text.FData);
      while (Next is TText) and not (Next is TCDATASection) do
      begin
        Text.ReplaceData(System.Length(Text.FData), 0, TText(Next).FData);
        Next := Next.FNext;
      end;
      while (Text.FNext is TText) and not (Text.FNext is TCDATASection) do
      begin
        if Assigned(DOMHooks.TextMerged) then DOMHooks.TextMerged(Text, TText(Text.FNext), Size);
        Inc(Size, System.Length(TText(Text.FNext).FData));
        Text.FNext.Remove;
      end;
    end;
    Node := NextNode(Node, Self);
  end;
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

{ Goes through the tree. Chromium keeps a table of all ids. }
function TContainerNode.GetElementById(const Id: TAtomicString): TElement;
begin
  if Id.IsEmpty then Exit(nil);
  Result := NextElement(Self, Self);
  { in quirks mode that field has the id in small letters }
  if GetDocument.InQuirksMode then
    while (Result <> nil) and (Result.GetIdAttribute <> Id) do Result := NextElement(Result, Self)
  else
    while (Result <> nil) and (Result.FIdForStyleResolution <> Id) do Result := NextElement(Result, Self);
end;

function TContainerNode.FirstElementChild: TElement;
begin
  if (FFirstChild = nil) or IsElement(FFirstChild) then Result := TElement(FFirstChild)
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

{ Whoever has to tell observers uses ReplaceData. }
procedure TCharacterData.SetData(const Text: UnicodeString);
begin
  FData := Text;
  NoteStyleChange(kTextChanged);
  if ParentNode <> nil then ParentNode.ChildrenChanged;
end;

{ Every change that a script makes to a text comes through here. }
procedure TCharacterData.ReplaceData(Offset, Count: LongInt; const Text: UnicodeString);
var New: UnicodeString;
begin
  if Count > System.Length(FData) - Offset then Count := System.Length(FData) - Offset;
  if Assigned(DOMHooks.DataWillChange) then DOMHooks.DataWillChange(Self, FData);
  New := Copy(FData, 1, Offset) + Text + Copy(FData, Offset + Count + 1, MaxInt);
  if Assigned(DOMHooks.DataReplaced) then DOMHooks.DataReplaced(Self, Offset, Count, System.Length(Text));
  SetData(New);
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

{ The new node gets what is behind Offset. Ranges are told after it is in its place, and before the text here gets
  shorter. }
function TText.SplitText(Offset: LongInt): TText;
var Text: UnicodeString;
begin
  Text := Copy(FData, Offset + 1, MaxInt);
  if Self is TCDATASection then Result := TCDATASection.Create(FDocument, Text)
  else Result := TText.Create(FDocument, Text);
  if FParent <> nil then
  begin
    FParent.Insert(Result, FNext);
    if Assigned(DOMHooks.TextSplit) then DOMHooks.TextSplit(Self, Result, Offset);
  end;
  ReplaceData(Offset, System.Length(Text), '');
end;

{ With the text of all neighbours that are text too. }
function TText.WholeText: UnicodeString;
var Node: TNode;
begin
  Node := Self;
  while Node.FPrevious is TText do Node := Node.FPrevious;
  Result := '';
  while Node is TText do
  begin
    Result := Result + TText(Node).FData;
    Node := Node.FNext;
  end;
end;

function TText.IdlInterface: LongInt;
begin
  Result := iText;
end;

function TCDATASection.IdlInterface: LongInt;
begin
  Result := iCDATASection;
end;

function TComment.IdlInterface: LongInt;
begin
  Result := iComment;
end;

function TProcessingInstruction.IdlInterface: LongInt;
begin
  Result := iProcessingInstruction;
end;

function TDocumentType.IdlInterface: LongInt;
begin
  Result := iDocumentType;
end;

function TDocumentFragment.IdlInterface: LongInt;
begin
  Result := iDocumentFragment;
end;

procedure TDocumentFragment.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTemplateHost);
end;

{ --- TAttr --- }

constructor TAttr.Create(ADocument: TDocument; const AName: TQualifiedName; const AValue: UnicodeString);
begin
  inherited Create(ADocument);
  FName := AName;
  FValue := AValue;
end;

procedure TAttr.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FElement);
end;

function TAttr.IdlInterface: LongInt;
begin
  Result := iAttr;
end;

function TAttr.GetNodeType: TNodeType;
begin
  Result := kAttributeNode;
end;

function TAttr.NodeName: UnicodeString;
begin
  Result := FName.ToString;
end;

function TAttr.NodeValue: UnicodeString;
begin
  Result := GetValue;
end;

{ As long as it belongs to an element, that has the value. }
function TAttr.GetValue: UnicodeString;
begin
  if FElement <> nil then Result := FElement.GetAttribute(FName) else Result := FValue;
end;

procedure TAttr.SetValue(const Text: UnicodeString);
begin
  if FElement <> nil then FElement.SetAttribute(FName, TAtomicString.Create(Text)) else FValue := Text;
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

procedure TProcessingInstruction.InsertedInto(InsertionPoint: TContainerNode);
begin
  inherited InsertedInto(InsertionPoint);
  if (ParentNode is TDocument) and Assigned(InstructionMoved) then
    InstructionMoved(Self, True);
end;

procedure TProcessingInstruction.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if Assigned(InstructionMoved) then
    InstructionMoved(Self, False);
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
  case Name.Impl^.HTMLTag of
    kBaseTag: HasSeenBase := True;
    kAudioTag, kVideoTag: HasSeenMedia := True;
  end;
  SetFlag(kIsElementFlag);
  SetFlag(kIsHTMLElementFlag, Self is THTMLElement);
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

{ In capital letters for HTML, because that is what browsers have always done. }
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
  Result := FTagName.Impl^.LocalName = Name;
end;

function TElement.HTMLTag: THTMLTag;
begin
  Result := FTagName.Impl^.HTMLTag;
end;

procedure TElement.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited;
  Visitor.Trace(FStyle);
  Visitor.Trace(FShadowRoot);
  Visitor.Trace(CustomDefinition);
  Visitor.Trace(CustomQueue);
  for I := 0 to High(FAttrs) do Visitor.Trace(FAttrs[I]);
end;

{ An element with a dash in its name, which may get a class of its own, is a plain HTMLElement and not an unknown one. }
function TElement.IdlInterface: LongInt;
begin
  if Self is THTMLElement then
    if (HTMLTag = kUnknownTag) and (CustomState in [kUndefinedElement, kPrecustomized, kCustomElement]) then
      Result := iHTMLElement
    else
      Result := kHTMLInterfaces[HTMLTag]
  else if Self is TSVGElement then
    Result := kSVGInterfaces[FTagName.Impl^.SVGTag]
  else if Self is TMathMLElement then
    Result := iMathMLElement
  else
    Result := iElement;
end;

function TElement.OwnText: UnicodeString;
var Child: TNode;
begin
  Result := '';
  Child := FirstChild;
  while Child <> nil do
  begin
    if Child is TText then Result := Result + TText(Child).Data;
    Child := Child.NextSibling;
  end;
end;

function TElement.AuthorShadowRoot: TShadowRoot;
begin
  Result := FShadowRoot;
  if (Result <> nil) and (Result.Mode = kUserAgentMode) then Result := nil;
end;

{ In HTML the letters of the name can be small or capital. }
function TElement.AttributeIndex(const Name: UnicodeString): LongInt;
var Wanted: UnicodeString;
begin
  if (Self is THTMLElement) and not GetDocument.IsXML then Wanted := ToAsciiLowerString(Name) else Wanted := Name;
  for Result := 0 to FAttributes.Size - 1 do
    if FAttributes[Result].Name.ToString = Wanted then Exit;
  Result := -1;
end;

{ Only attributes that a script has asked for as nodes have one. }
function TElement.FindAttr(const Name: TQualifiedName): TAttr;
begin
  for Result in FAttrs do
    if Result.FName.Matches(Name) then Exit;
  Result := nil;
end;

{ Makes the node of an attribute when it is asked for, and gives the same one from then on. }
function TElement.AttrNode(const Name: TQualifiedName): TAttr;
var I: SizeInt;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I = kNotFound then Exit(nil);
  Result := FindAttr(Name);
  if Result <> nil then Exit;
  Result := TAttr.Create(GetDocument, FAttributes[I].Name, '');
  Result.FElement := Self;
  System.Insert(Result, FAttrs, 0);
end;

{ the node of an attribute that goes keeps its value }
procedure TElement.DetachAttr(const Name: TQualifiedName; const Value: TAtomicString);
var I: SizeInt;
begin
  for I := 0 to High(FAttrs) do
    if FAttrs[I].FName.Matches(Name) then
    begin
      FAttrs[I].FElement := nil;
      FAttrs[I].FValue := Value;
      Delete(FAttrs, I, 1);
      Exit;
    end;
end;

{ For setAttributeNode. If the element has such an attribute, that one goes and its node comes back. }
function TElement.SetAttrNode(Attr: TAttr): TAttr;
var I: SizeInt; Old: TAtomicString; New: TAtomicString;
begin
  if Attr.FElement = Self then Exit(Attr);
  New := TAtomicString.Create(Attr.FValue);
  I := FindAttributeIndex(FAttributes, Attr.FName);
  Result := nil;
  if I <> kNotFound then
  begin
    Result := AttrNode(Attr.FName);
    Old := FAttributes[I].Value;
    WillChangeAttribute(Attr.FName, Old, New, False, False);
    DetachAttr(Attr.FName, Old);
    FAttributes.At(I)^.Value := New;
    FAttributes.At(I)^.Name := Attr.FName;
  end
  else
  begin
    WillChangeAttribute(Attr.FName, NullAtom, New, True, False);
    FAttributes.PushBack(TAttribute.Create(Attr.FName, New));
  end;
  Attr.FElement := Self;
  System.Insert(Attr, FAttrs, 0);
  if Attr.FDocument <> FDocument then FDocument.AdoptNode(Attr);
  AttributeChanged(Attr.FName, New, False);
end;

{ Must come before every change: observers want to know the old value. }
procedure TElement.WillChangeAttribute(const Name: TQualifiedName; const Old, New: TAtomicString; WasNull,
  IsNull: Boolean);
begin
  { a script that sets what is there already changes nothing that is to be seen }
  if (WasNull <> IsNull) or (Old <> New) then AddStyleChange(Self, nil, kAttributeChanged, Name, Old, New);
  { An attribute like popovertarget can also be set to an element by a script. Setting its text ends that. }
  if (FExtras <> nil) and (FExtras.FNames <> nil) then Parts['elements ' + Name.LocalName.Text] := nil;
  if Assigned(DOMHooks.AttributeWillChange) then DOMHooks.AttributeWillChange(Self, Name, Old, WasNull);
  if (CustomDefinition <> nil) and Assigned(DOMHooks.CustomAttribute) then
    DOMHooks.CustomAttribute(Self, Name, Old, New, WasNull, IsNull);
end;

{ The children of the host are not shown any more unless there is a slot for them. }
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

{ It has no parent, so it takes over from its host if it is in a page. }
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
  Visitor.Trace(Registry);
end;

function TShadowRoot.IdlInterface: LongInt;
begin
  Result := iShadowRoot;
end;

{ On its way out of the shadow tree an event goes to the host. }
function TShadowRoot.EventParent(Event: TEvent): TEventTarget;
begin
  Result := FHost;
  { an event that is not composed stays in the tree where it began }
  if (Event <> nil) and not Event.Composed and (Event.Path <> nil) and
     (TNode(Event.Path[0].Target).TreeRoot = Self) then Result := nil;
end;

function TShadowRoot.IsClosedRoot: Boolean;
begin
  Result := Mode <> kOpenMode;
end;

{ The first slot in the tree with the name that the child wants; or, if they are given out by hand, the one that has it.
  }
function TShadowRoot.SlotFor(Child: TNode): TSlotElement;
var Name: UnicodeString; Element: TElement; Node: TNode;
begin
  if not Child.IsSlottable then Exit(nil);
  Name := '';
  if IsElement(Child) then Name := TElement(Child).GetAttribute(TQualifiedName(kSlotAttr));
  Element := NextElement(Self, Self);
  while Element <> nil do
  begin
    if Element is TSlotElement then
      if HasManualSlots then
      begin
        for Node in TSlotElement(Element).ManuallyAssigned do
          if Node = Child then Exit(TSlotElement(Element));
      end
      else if Element.GetAttribute(TQualifiedName(kNameAttr)).Text = Name then Exit(TSlotElement(Element));
    Element := NextElement(Element, Self);
  end;
  Result := nil;
end;

{ Works out anew which slot shows which child of the host. Only slots where something has changed are told, with the
  event slotchange. }
procedure TShadowRoot.AssignSlots;
var
  Child: TNode;
  Element: TElement;
  Slot: TSlotElement;
  Slots: array of TSlotElement;
  News: array of TNodes;
  I, J: SizeInt;
  IsSame: Boolean;
begin
  { The shadow trees of the browser are filled by whoever builds them. }
  if Mode = kUserAgentMode then Exit;
  Slots := nil;
  Element := NextElement(Self, Self);
  while Element <> nil do
  begin
    if Element is TSlotElement then System.Insert(TSlotElement(Element), Slots, System.Length(Slots));
    Element := NextElement(Element, Self);
  end;
  News := nil;
  SetLength(News, System.Length(Slots));
  if HasManualSlots then
  begin
    Child := FHost.FirstChild;
    while Child <> nil do
    begin
      Child.FAssignedSlot := SlotFor(Child);
      Child := Child.FNext;
    end;
    for I := 0 to High(Slots) do
      for Child in Slots[I].ManuallyAssigned do
        if (Child.FParent = FHost) and (Child.FAssignedSlot = Slots[I]) then
          System.Insert(Child, News[I], System.Length(News[I]));
  end
  else
  begin
    Child := FHost.FirstChild;
    while Child <> nil do
    begin
      Child.FAssignedSlot := SlotFor(Child);
      if Child.FAssignedSlot <> nil then
        for I := 0 to High(Slots) do
          if Slots[I] = Child.FAssignedSlot then System.Insert(Child, News[I], System.Length(News[I]));
      Child := Child.FNext;
    end;
  end;
  for I := 0 to High(Slots) do
  begin
    Slot := Slots[I];
    IsSame := Slot.FAssigned.Size = System.Length(News[I]);
    if IsSame then
      for J := 0 to High(News[I]) do
        if Slot.FAssigned[J] <> News[I][J] then IsSame := False;
    if IsSame then Continue;
    Slot.FAssigned.Clear;
    for Child in News[I] do Slot.FAssigned.PushBack(Child);
    FHost.NoteStyleChange(kSlotsChanged);
    if Assigned(DOMHooks.SlotChanged) then DOMHooks.SlotChanged(Slot);
  end;
end;

{ A new slot can take children from one that comes after it. }
procedure TSlotElement.InsertedInto(InsertionPoint: TContainerNode);
var Root: TShadowRoot;
begin
  inherited InsertedInto(InsertionPoint);
  Root := ContainingShadowRoot;
  if (Root = nil) or (Root.Mode = kUserAgentMode) then Exit;
  Inc(Root.FSlotCount);
  Root.AssignSlots;
end;

{ If it has left its tree, its nodes look for another slot. }
procedure TSlotElement.RemovedFrom(InsertionPoint: TContainerNode);
var Root: TShadowRoot; HadNodes: Boolean; I: SizeInt;
begin
  inherited RemovedFrom(InsertionPoint);
  if ContainingShadowRoot <> nil then Exit;
  HadNodes := FAssigned.Size > 0;
  for I := 0 to FAssigned.Size - 1 do
    if FAssigned[I].FAssignedSlot = Self then FAssigned[I].FAssignedSlot := nil;
  FAssigned.Clear;
  Root := InsertionPoint.ContainingShadowRoot;
  if (Root = nil) or (Root.Mode = kUserAgentMode) then Exit;
  if HadNodes and Assigned(DOMHooks.SlotChanged) then DOMHooks.SlotChanged(Self);
  Root.AssignSlots;
end;

procedure TSlotElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
var Root: TShadowRoot;
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name <> kNameAttr then Exit;
  Root := ContainingShadowRoot;
  if Root <> nil then Root.AssignSlots;
end;

{ What the slot shows. A slot can show another slot; with Flatten that one is replaced by what it shows. }
function TSlotElement.AssignedNodes(Flatten: Boolean): TNodes;

  procedure Add(Node: TNode);
  var Inner: TNode; Root: TShadowRoot;
  begin
    if Flatten and (Node is TSlotElement) then
    begin
      Root := Node.ContainingShadowRoot;
      if (Root <> nil) and (Root.Mode <> kUserAgentMode) then
      begin
        for Inner in TSlotElement(Node).AssignedNodes(True) do System.Insert(Inner, Result, System.Length(Result));
        Exit;
      end;
    end;
    System.Insert(Node, Result, System.Length(Result));
  end;

var I: SizeInt; Child: TNode;
begin
  Result := nil;
  if Flatten and (ContainingShadowRoot = nil) then Exit;
  for I := 0 to FAssigned.Size - 1 do Add(FAssigned[I]);
  if not Flatten or (FAssigned.Size > 0) then Exit;
  Child := FirstChild;
  while Child <> nil do
  begin
    if Child.IsSlottable then Add(Child);
    Child := Child.FNext;
  end;
end;

procedure TSlotElement.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(ManuallyAssigned) do Visitor.Trace(ManuallyAssigned[I]);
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

{ What every element does with its attributes. Classes for certain elements add to this. }
procedure TElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
var Text: UnicodeString;

  { The class names one by one, for the selectors. }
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
  else if (Name = kXLinkHrefAttr) and (TagQName = kSVGATag) then SetFlag(kIsLinkFlag, not IsNull)
  else if (Name = kPopoverAttr) and IsPopoverShown then PopoverChanged(Self)
  { onclick and the like: the text becomes a listener. }
  else if Assigned(HandlerAttributeChanged) and Name.NamespaceURI.IsEmpty then
  begin
    Text := Name.LocalName;
    if (System.Length(Text) > 2) and (Text[1] = 'o') and (Text[2] = 'n') then
      HandlerAttributeChanged(Self, System.Copy(Text, 3, MaxInt), Value, IsNull);
  end;
end;

function TElement.AttributeList: PAttributes;
begin
  Result := @FAttributes;
end;

function TElement.ClassList: PClassNames;
begin
  Result := @FClassNames;
end;

function TElement.CompileHandler(Listener: TEventListener): TTagged;
begin
  if not Assigned(CompileAttribute) then Exit(NullValue);
  Result := CompileAttribute(Self, Listener);
end;

function TElement.GetShown(Flag: TNodeFlag): Boolean;
begin
  Result := GetFlag(Flag);
end;

{ The styles depend on this, therefore the new version. }
procedure TElement.SetShown(Flag: TNodeFlag; Value: Boolean);
begin
  SetFlag(Flag, Value);
  NoteChange;
end;

function TElement.IsLink: Boolean;
begin
  Result := GetFlag(kIsLinkFlag);
end;

{ All attributes are there before the first is told, since some look at others. }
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

{ A change of the attribute slot can move the element to another slot of its parent. }
procedure TElement.SetAttribute(const Name: TQualifiedName; const Value: TAtomicString);
var I: SizeInt; Host: TElement;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I <> kNotFound then
  begin
    WillChangeAttribute(Name, FAttributes[I].Value, Value, False, False);
    FAttributes.At(I)^.Value := Value;
  end
  else
  begin
    WillChangeAttribute(Name, NullAtom, Value, True, False);
    FAttributes.PushBack(TAttribute.Create(Name, Value));
  end;
  AttributeChanged(Name, Value, False);
  Host := ParentElement;
  if (Host <> nil) and (Host.FShadowRoot <> nil) and (Name = kSlotAttr) then Host.FShadowRoot.AssignSlots;
end;

{ Its node, if there is one, lives on without the element. }
procedure TElement.RemoveAttribute(const Name: TQualifiedName);
var I: SizeInt; Old: TAtomicString; Host: TElement;
begin
  I := FindAttributeIndex(FAttributes, Name);
  if I = kNotFound then Exit;
  Old := FAttributes[I].Value;
  WillChangeAttribute(Name, Old, NullAtom, False, True);
  DetachAttr(Name, Old);
  I := FindAttributeIndex(FAttributes, Name);
  FAttributes.EraseAt(I);
  AttributeChanged(Name, NullAtom, True);
  Host := ParentElement;
  if (Host <> nil) and (Host.FShadowRoot <> nil) and (Name = kSlotAttr) then Host.FShadowRoot.AssignSlots;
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

{ Selectors such as :focus and :hover ask which element it is. So the styles have to be looked at again. }
procedure TDocument.Mark(var Field: TElement; Value: TElement);
begin
  if Field = Value then
    Exit;
  Field := Value;
  NoteChange;
end;

{ The same for those that count for all elements around them, too. The mouse moves all the time, so this only is a change
  for those elements that a selector has asked about, and of them only for those that are around one of the two and not
  around the other. }
procedure TDocument.MarkChain(var Field: TElement; Value: TElement; Flag: TNodeFlag; Kind: TStyleChangeKind);

  { all from Element outwards that are not around Other }
  procedure Note(Element, Other: TElement);
  var
    Around: TElement;
  begin
    while Element <> nil do
    begin
      if Element.GetFlag(Flag) then
      begin
        Around := Other;
        while (Around <> nil) and (Around <> Element) do Around := FlatParentElement(Around);
        { all further out are around both of them }
        if Around <> nil then Exit;
        Element.NoteStyleChange(Kind);
      end;
      Element := FlatParentElement(Element);
    end;
  end;

var
  Before: TElement;
begin
  if Field = Value then Exit;
  Before := Field;
  Field := Value;
  Note(Before, Value);
  Note(Value, Before);
end;

procedure TDocument.SetCSSTarget(Value: TElement);
begin
  Mark(FCSSTarget, Value);
end;

{ :focus is true for this element, and for the hosts of the shadow trees that it is in. }
procedure NoteFocus(Element: TElement);
var
  Root: TNode;
begin
  while Element <> nil do
  begin
    Element.NoteStyleChange(kFocusChanged);
    Root := Element.TreeRoot;
    if Root is TShadowRoot then Element := TShadowRoot(Root).Host else Element := nil;
  end;
end;

procedure TDocument.SetFocusedElement(Value: TElement);
begin
  if Value = FFocusedElement then Exit;
  NoteFocus(FFocusedElement);
  NoteFocus(Value);
  { and for :focus-within }
  MarkChain(FFocusedElement, Value, kAffectedByFocusFlag, kFocusChanged);
end;

procedure TDocument.SetHoverElement(Value: TElement);
begin
  MarkChain(FHoverElement, Value, kAffectedByHoverFlag, kHoverChanged);
end;

procedure TDocument.SetActiveElement(Value: TElement);
begin
  MarkChain(FActiveElement, Value, kAffectedByActiveFlag, kActiveChanged);
end;

{ This decides about :focus-visible, which draws the ring around the element. }
procedure TDocument.SetHidesFocus(Value: Boolean);
begin
  if FHidesFocus = Value then
    Exit;
  FHidesFocus := Value;
  NoteFocus(FFocusedElement);
end;

{ As about:blank. Whoever loads something sets the rest. }
constructor TDocument.Create;
begin
  inherited Create(Self);
  FInterface := iHTMLDocument;
  ContentType := 'text/html';
  CharacterSet := 'UTF-8';
  Url := 'about:blank';
  FCompatibilityMode := kNoQuirksMode;
  SetFlag(kIsConnectedFlag);
end;

procedure TDocument.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTemplateDocument);
  Visitor.Trace(FTemplateDocumentHost);
  Visitor.Trace(FCSSTarget);
  for I := 0 to FStyleChangeCount - 1 do
  begin
    Visitor.Trace(FStyleChanges[I].Node);
    Visitor.Trace(FStyleChanges[I].Other);
  end;
  Visitor.Trace(ScriptProperties);
  Visitor.Trace(FFocusedElement);
  Visitor.Trace(FHoverElement);
  Visitor.Trace(FActiveElement);
  Visitor.Trace(Realm);
  Visitor.Trace(Window);
  Visitor.Trace(Registry);
  Visitor.Trace(FBase);
end;

{ Events go on to the window, except load, which would make the window think that the page has loaded. }
function TDocument.EventParent(Event: TEvent): TEventTarget;
begin
  Result := Window;
  if (Event <> nil) and (Event.EventType = 'load') then Result := nil;
end;

function TDocument.IdlInterface: LongInt;
begin
  Result := FInterface;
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
    else if IsElement(Child) then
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

{ The class is found by namespace and name. }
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
  if (Found = THTMLElement) and (Pos('-', Name.LocalName.Text) > 1) and IsValidCustomElementName(Name.LocalName) then
    Result.CustomState := kUndefinedElement;
end;

{ Every node knows its document. If one moves to another, all below it do too, with their shadow trees and attributes. }
procedure TDocument.AdoptNode(Node: TNode);
var Next: TNode; OldDocument: TDocument; Attr: TAttr;
begin
  if Node.FParent <> nil then Node.FParent.RemoveTold(Node);
  Next := Node;
  while Next <> nil do
  begin
    OldDocument := Next.FDocument;
    if OldDocument <> Self then
    begin
      Next.FDocument := Self;
      Next.DidMoveToNewDocument(OldDocument);
      if IsElement(Next) then
      begin
        for Attr in TElement(Next).FAttrs do Attr.FDocument := Self;
        if TElement(Next).CustomDefinition <> nil then DOMHooks.Adopted(TElement(Next), OldDocument);
      end;
    end;
    Next := NextNodeInShadow(Next, Node);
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

{ Every relative address asks for this, so it is only looked for again after a change. }
function TDocument.FirstBase: TElement;
begin
  if not HasSeenBase then Exit(nil);
  if FBaseVersion <> DOMVersion then
  begin
    FBaseVersion := DOMVersion;
    FBase := NextElement(Self, Self);
    while (FBase <> nil) and not ((FBase.HTMLTag = kBaseTag) and FBase.HasAttribute(kHrefAttr)) do
      FBase := NextElement(FBase, Self);
  end;
  Result := FBase;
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

{ What is in a template belongs to a document without a window, so that pictures are not loaded and scripts do not run.
  }
function TDocument.EnsureTemplateDocument: TDocument;
begin
  if IsTemplateDocument then Exit(Self);
  if FTemplateDocument = nil then
  begin
    FTemplateDocument := TDocument.Create;
    FTemplateDocument.FTemplateDocumentHost := Self;
    FTemplateDocument.FInterface := FInterface;
    FTemplateDocument.FIsXML := FIsXML;
    FTemplateDocument.ContentType := ContentType;
    FTemplateDocument.Realm := Realm;
  end;
  Result := FTemplateDocument;
end;

procedure TDocument.FinishedParsing;
begin
  FParsing := False;
end;

end.
