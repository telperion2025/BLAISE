{ blink.html_element_stack - the elements that are open while HTML is read, and
  those that format text and are opened again where they were cut off. Ported
  from core/html/parser/html_stack_item.h, html_element_stack.h, .cc and
  html_formatting_element_list.h, .cc of Blink, Chromium 150.0.7871.323.
  Copyright (C) 2010 Google, Inc. and 2011 Apple Inc.; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here:

  - The list of formatting elements holds the items themselves, and nil for a
    marker. A bookmark is a number, not a pointer. }
unit blink.html_element_stack;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.vector, blink.atomic_string, blink.qualified_name, blink.attribute, blink.dom,
  blink.atomic_html_token;

const
  { how many of the same elements may be opened again: "Noah's Ark" }
  kNoahsArkCapacity = 3;

type
  THTMLStackItem = class(TGarbageCollected)
  private
    FNode: TContainerNode;
    FNextItemInStack: THTMLStackItem;
    FTokenName: THTMLTokenName;
    FNamespaceUri: TAtomicString;
    FAttributes: TAttributes;
    FIsDocumentFragmentNode: Boolean;
  public
    constructor CreateForDocumentFragment(DocumentFragment: TDocumentFragment);
    constructor CreateForContextElement(ContextElement: TElement);
    constructor Create(Node: TContainerNode; Token: PAtomicHTMLToken); overload;
    constructor Create(Node: TContainerNode; Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString); overload;
    function GetElement: TElement;
    function GetNode: TContainerNode;
    function IsDocumentFragmentNode: Boolean;
    function IsElementNode: Boolean;
    function NamespaceURI: TAtomicString;
    function LocalName: TAtomicString;
    function GetTokenName: THTMLTokenName;
    function GetAttributeItem(const AttributeName: TQualifiedName): PAttribute;
    function GetHTMLTag: THTMLTag;
    function HasLocalName(const Name: TAtomicString): Boolean;
    function HasTagName(const Name: TQualifiedName): Boolean;
    function IsHTMLNamespace: Boolean;
    function MatchesHTMLTag(const Name: THTMLTokenName): Boolean; overload;
    function MatchesHTMLTag(const Name: TAtomicString): Boolean; overload;
    function MatchesHTMLTag(Tag: THTMLTag): Boolean; overload;
    function CausesFosterParenting: Boolean;
    function IsInHTMLNamespace: Boolean;
    function IsNumberedHeaderElement: Boolean;
    function IsTableBodyContextElement: Boolean;
    function IsSpecialNode: Boolean;
    function NextItemInStack: THTMLStackItem;
    function IsAboveItemInStack(Item: THTMLStackItem): Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure SetNextItemInStack(Item: THTMLStackItem);
    function ReleaseNextItemInStack: THTMLStackItem;
    property Attributes: TAttributes read FAttributes;
  end;

  THTMLElementStack = record
  private
    FTop: THTMLStackItem;
    { this node is a ContainerNode instead of an Element, as it may be the
      fragment that is read into }
    FRootNode: TContainerNode;
    FHeadElement, FBodyElement: TElement;
    FStackDepth: LongInt;
  public
    procedure Init;
    function HasOnlyOneElement: Boolean;
    function SecondElementIsHTMLBodyElement: Boolean;
    procedure PopHTMLHeadElement;
    procedure PopHTMLBodyElement;
    procedure PopAll;
    procedure Pop;
    procedure PopUntil(Tag: THTMLTag); overload;
    procedure PopUntilPopped(Tag: THTMLTag); overload;
    procedure PopUntilNumberedHeaderElementPopped;
    procedure PopUntil(Element: TElement); overload;
    procedure PopUntilPopped(Element: TElement); overload;
    procedure PopUntilTableScopeMarker;
    procedure PopUntilTableBodyScopeMarker;
    procedure PopUntilTableRowScopeMarker;
    class function IsMathMLTextIntegrationPoint(Item: THTMLStackItem): Boolean; static;
    class function IsHTMLIntegrationPoint(Item: THTMLStackItem): Boolean; static;
    procedure PopUntilForeignContentScopeMarker;
    procedure PushRootNode(RootItem: THTMLStackItem);
    procedure PushHTMLHtmlElement(Item: THTMLStackItem);
    procedure PushRootNodeCommon(RootItem: THTMLStackItem);
    procedure PushHTMLHeadElement(Item: THTMLStackItem);
    procedure PushHTMLBodyElement(Item: THTMLStackItem);
    procedure Push(Item: THTMLStackItem);
    procedure InsertAbove(Item, ItemBelow: THTMLStackItem);
    function OneBelowTop: THTMLStackItem;
    procedure RemoveHTMLHeadElement(Element: TElement);
    procedure Remove(Element: TElement);
    function Find(Element: TElement): THTMLStackItem;
    function Topmost(Tag: THTMLTag): THTMLStackItem;
    function Contains(Element: TElement): Boolean;
    function HasNumberedHeaderElementInScope: Boolean;
    function InScope(TargetElement: TElement): Boolean; overload;
    function InScope(Tag: THTMLTag): Boolean; overload;
    function InListItemScope(Tag: THTMLTag): Boolean;
    function InTableScope(Tag: THTMLTag): Boolean;
    function InButtonScope(Tag: THTMLTag): Boolean;
    function HasTemplateInHTMLScope: Boolean;
    function HtmlElement: TElement;
    function HeadElement: TElement;
    function BodyElement: TElement;
    function RootNode: TContainerNode;
    procedure PushCommon(Item: THTMLStackItem);
    procedure PopCommon;
    procedure RemoveNonTopCommon(Element: TElement);
    function FurthestBlockForFormattingElement(FormattingElement: TElement): THTMLStackItem;
    procedure Replace(OldItem, NewItem: THTMLStackItem);
    procedure Trace(Visitor: TVisitor);
    function StackDepth: LongWord;
    function Top: TElement;
    function TopNode: TContainerNode;
    function TopStackItem: THTMLStackItem;
  end;
  PHTMLElementStack = ^THTMLElementStack;

  THTMLFormattingBookmark = record
    HasBeenMoved: Boolean;
    { the place in the list }
    Mark: SizeInt;
  end;

  THTMLFormattingElementList = record
  private
    FEntries: TVector<THTMLStackItem>;
  public
    function IsEmpty: Boolean;
    function Size: SizeInt;
    function GetEntry(Index: SizeInt): THTMLStackItem;
    procedure SetEntry(Index: SizeInt; Item: THTMLStackItem);
    function Find(Element: TElement): SizeInt;
    function Contains(Element: TElement): Boolean;
    function ClosestElementInScopeWithName(const TargetName: TAtomicString): TElement;
    function BookmarkFor(Element: TElement): THTMLFormattingBookmark;
    procedure SwapTo(OldElement: TElement; NewItem: THTMLStackItem; const Bookmark: THTMLFormattingBookmark);
    procedure Remove(Element: TElement);
    procedure AppendMarker;
    procedure Trace(Visitor: TVisitor);
    procedure Append(Item: THTMLStackItem);
    procedure ClearToLastMarker;
    procedure TryToEnsureNoahsArkConditionQuickly(NewItem: THTMLStackItem; var RemainingCandidates:
      TVector<THTMLStackItem>);
    procedure EnsureNoahsArkCondition(NewItem: THTMLStackItem);
    { nil for a marker }
    property At[Index: SizeInt]: THTMLStackItem read GetEntry write SetEntry;
  end;
  PHTMLFormattingElementList = ^THTMLFormattingElementList;

implementation

uses blink.string_functions;

type
  TIsMarker = function(Item: THTMLStackItem): Boolean;

{ --- THTMLStackItem --- }

{ For innerHTML and the like, where the new elements go into a fragment. }
constructor THTMLStackItem.CreateForDocumentFragment(DocumentFragment: TDocumentFragment);
begin
  FNode := DocumentFragment;
  FTokenName := THTMLTokenName.Create(kUnknownTag);
  FIsDocumentFragmentNode := True;
end;

{ For the element whose innerHTML is being set. It is not a parent of what is parsed, but the rules ask what it is. }
constructor THTMLStackItem.CreateForContextElement(ContextElement: TElement);
begin
  FNode := ContextElement;
  FTokenName := THTMLTokenName.FromLocalName(ContextElement.LocalName);
  FNamespaceUri := ContextElement.NamespaceURI;
  FAttributes := ContextElement.Attributes;
end;

constructor THTMLStackItem.Create(Node: TContainerNode; Token: PAtomicHTMLToken);
begin
  Create(Node, Token, kXHTMLNamespaceURI);
end;

constructor THTMLStackItem.Create(Node: TContainerNode; Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString);
begin
  FNode := Node;
  FTokenName := Token.TokenName;
  FNamespaceUri := NamespaceUri;
  FAttributes := Token.Attributes;
end;

function THTMLStackItem.GetElement: TElement;
begin
  Result := TElement(FNode);
end;

function THTMLStackItem.GetNode: TContainerNode;
begin
  Result := FNode;
end;

function THTMLStackItem.IsDocumentFragmentNode: Boolean;
begin
  Result := FIsDocumentFragmentNode;
end;

function THTMLStackItem.IsElementNode: Boolean;
begin
  Result := not FIsDocumentFragmentNode;
end;

function THTMLStackItem.NamespaceURI: TAtomicString;
begin
  Result := FNamespaceUri;
end;

function THTMLStackItem.LocalName: TAtomicString;
begin
  Result := FTokenName.LocalName;
end;

function THTMLStackItem.GetTokenName: THTMLTokenName;
begin
  Result := FTokenName;
end;

function THTMLStackItem.GetAttributeItem(const AttributeName: TQualifiedName): PAttribute;
begin
  Result := FindAttribute(FAttributes, AttributeName);
end;

function THTMLStackItem.GetHTMLTag: THTMLTag;
begin
  Result := FTokenName.Tag;
end;

function THTMLStackItem.HasLocalName(const Name: TAtomicString): Boolean;
begin
  Result := FTokenName.LocalName = Name;
end;

function THTMLStackItem.HasTagName(const Name: TQualifiedName): Boolean;
begin
  Result := (FTokenName.LocalName = Name.LocalName) and (FNamespaceUri = Name.NamespaceURI);
end;

function THTMLStackItem.IsHTMLNamespace: Boolean;
begin
  Result := FNamespaceUri = kXHTMLNamespaceURI;
end;

function THTMLStackItem.MatchesHTMLTag(const Name: THTMLTokenName): Boolean;
begin
  Result := (Name = FTokenName) and IsHTMLNamespace;
end;

function THTMLStackItem.MatchesHTMLTag(const Name: TAtomicString): Boolean;
begin
  Result := HasLocalName(Name) and IsHTMLNamespace;
end;

function THTMLStackItem.MatchesHTMLTag(Tag: THTMLTag): Boolean;
begin
  Result := (Tag = GetHTMLTag) and IsHTMLNamespace;
end;

{ Text cannot be right within these. The parser moves it in front of the table. }
function THTMLStackItem.CausesFosterParenting: Boolean;
begin
  case GetHTMLTag of
    kTableTag, kTbodyTag, kTfootTag, kTheadTag, kTrTag: Exit(FNamespaceUri = kXHTMLNamespaceURI);
  else
    Exit(False);
  end;
end;

function THTMLStackItem.IsInHTMLNamespace: Boolean;
begin
  Result := (FNamespaceUri = kXHTMLNamespaceURI) or IsDocumentFragmentNode;
end;

function THTMLStackItem.IsNumberedHeaderElement: Boolean;
begin
  case GetHTMLTag of
    kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag, kH6Tag: Exit(FNamespaceUri = kXHTMLNamespaceURI);
  else
    Exit(False);
  end;
end;

function THTMLStackItem.IsTableBodyContextElement: Boolean;
begin
  case GetHTMLTag of
    kTbodyTag, kTfootTag, kTheadTag: Exit(FNamespaceUri = kXHTMLNamespaceURI);
  else
    Exit(False);
  end;
end;

{ The elements that the specification calls special. An end tag that fits nothing does not look beyond them. }
function THTMLStackItem.IsSpecialNode: Boolean;
begin
  if IsDocumentFragmentNode then Exit(True);
  if IsInHTMLNamespace then
    case GetHTMLTag of
      kAddressTag, kAreaTag, kAppletTag, kArticleTag, kAsideTag, kBaseTag, kBasefontTag, kBgsoundTag,
      kBlockquoteTag, kBodyTag, kBrTag, kButtonTag, kCaptionTag, kCenterTag, kColTag, kColgroupTag,
      kDdTag, kDetailsTag, kDirTag, kDivTag, kDlTag, kDtTag, kEmbedTag, kFieldsetTag, kFigcaptionTag,
      kFigureTag, kFooterTag, kFormTag, kFrameTag, kFramesetTag, kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag,
      kH6Tag, kHeadTag, kHeaderTag, kHgroupTag, kHrTag, kHTMLTag, kIFrameTag, kImgTag, kInputTag, kLiTag,
      kLinkTag, kListingTag, kMainTag, kMarqueeTag, kMenuTag, kMetaTag, kNavTag, kNoembedTag,
      kNoframesTag, kNoscriptTag, kObjectTag, kOlTag, kPTag, kParamTag, kPlaintextTag, kPreTag,
      kScriptTag, kSectionTag, kSelectTag, kStyleTag, kSummaryTag, kTableTag, kTbodyTag, kTfootTag,
      kTheadTag, kTdTag, kTemplateTag, kTextareaTag, kThTag, kTitleTag, kTrTag, kUlTag, kWbrTag, kXmpTag:
        Exit(True);
    else
      Exit(False);
    end;
  if HasTagName(kMathMLMiTag) or HasTagName(kMathMLMoTag) or HasTagName(kMathMLMnTag) or HasTagName(kMathMLMsTag) or
     HasTagName(kMathMLMtextTag) or HasTagName(kMathMLAnnotationXmlTag) or HasTagName(kSVGForeignObjectTag) or
       HasTagName(kSVGDescTag) or HasTagName(kSVGTitleTag) then
    Exit(True);
  Result := False;
end;

function THTMLStackItem.NextItemInStack: THTMLStackItem;
begin
  Result := FNextItemInStack;
end;

{ Is Item an element further out than this one? }
function THTMLStackItem.IsAboveItemInStack(Item: THTMLStackItem): Boolean;
var Below: THTMLStackItem;
begin
  Below := FNextItemInStack;
  while Below <> nil do
  begin
    if Below = Item then Exit(True);
    Below := Below.NextItemInStack;
  end;
  Result := False;
end;

procedure THTMLStackItem.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FNode);
  Visitor.Trace(FNextItemInStack);
end;

procedure THTMLStackItem.SetNextItemInStack(Item: THTMLStackItem);
begin
  FNextItemInStack := Item;
end;

{ Takes the item out of the chain and hands over what was below it. }
function THTMLStackItem.ReleaseNextItemInStack: THTMLStackItem;
begin
  Result := FNextItemInStack;
  FNextItemInStack := nil;
end;

{ --- THTMLElementStack --- }

{ An end tag closes only elements that are "in scope", that is not hidden behind one of these. So </p> in a table cell
  does not close a paragraph around the table. }
function IsScopeMarkerTag(Tag: THTMLTag): Boolean;
begin
  Result := Tag in [kCaptionTag, kAppletTag, kHTMLTag, kMarqueeTag, kObjectTag, kTableTag, kTdTag, kTemplateTag,
    kThTag, kSelectTag];
end;

function IsRootNode(Item: THTMLStackItem): Boolean;
begin
  Result := Item.IsDocumentFragmentNode or Item.HasTagName(kHTMLTag);
end;

function IsScopeMarkerNonHTML(Item: THTMLStackItem): Boolean;
begin
  Result := Item.IsDocumentFragmentNode or Item.HasTagName(kMathMLMiTag) or Item.HasTagName(kMathMLMoTag) or
    Item.HasTagName(kMathMLMnTag) or Item.HasTagName(kMathMLMsTag) or Item.HasTagName(kMathMLMtextTag) or
      Item.HasTagName(kMathMLAnnotationXmlTag) or Item.HasTagName(kSVGForeignObjectTag) or
        Item.HasTagName(kSVGDescTag) or Item.HasTagName(kSVGTitleTag);
end;

function IsScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace then Exit(IsScopeMarkerTag(Item.GetHTMLTag) or Item.IsDocumentFragmentNode);
  Result := IsScopeMarkerNonHTML(Item);
end;

{ The scopes that follow have the same purpose, but each its own list of markers. }
function IsListItemScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace then
    Exit(IsScopeMarkerTag(Item.GetHTMLTag) or Item.IsDocumentFragmentNode or (Item.GetHTMLTag = kOlTag) or
      (Item.GetHTMLTag = kUlTag));
  Result := IsScopeMarkerNonHTML(Item);
end;

function IsTableScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace and (Item.GetHTMLTag in [kHTMLTag, kTableTag, kTemplateTag]) then Exit(True);
  Result := Item.IsDocumentFragmentNode;
end;

function IsTableBodyScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace and (Item.GetHTMLTag in [kHTMLTag, kTbodyTag, kTfootTag, kTheadTag, kTemplateTag]) then
    Exit(True);
  Result := Item.IsDocumentFragmentNode;
end;

function IsTableRowScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace and (Item.GetHTMLTag in [kHTMLTag, kTrTag, kTemplateTag]) then Exit(True);
  Result := Item.IsDocumentFragmentNode;
end;

function IsForeignContentScopeMarker(Item: THTMLStackItem): Boolean;
begin
  Result := Item.IsInHTMLNamespace or THTMLElementStack.IsMathMLTextIntegrationPoint(Item) or
    THTMLElementStack.IsHTMLIntegrationPoint(Item);
end;

function IsButtonScopeMarker(Item: THTMLStackItem): Boolean;
begin
  if Item.IsHTMLNamespace then
    Exit(IsScopeMarkerTag(Item.GetHTMLTag) or Item.IsDocumentFragmentNode or (Item.GetHTMLTag = kButtonTag));
  Result := IsScopeMarkerNonHTML(Item);
end;

{ Goes outwards until it finds the element or a marker. }
function InScopeCommon(Top: THTMLStackItem; IsMarker: TIsMarker; Tag: THTMLTag): Boolean;
var Item: THTMLStackItem;
begin
  Item := Top;
  while Item <> nil do
  begin
    if (Tag = Item.GetHTMLTag) and Item.IsHTMLNamespace then Exit(True);
    if IsMarker(Item) then Exit(False);
    Item := Item.NextItemInStack;
  end;
  Result := False;
end;

procedure THTMLElementStack.Init;
begin
  FTop := nil;
  FRootNode := nil;
  FHeadElement := nil;
  FBodyElement := nil;
  FStackDepth := 0;
end;

function THTMLElementStack.HasOnlyOneElement: Boolean;
begin
  Result := TopStackItem.NextItemInStack = nil;
end;

function THTMLElementStack.SecondElementIsHTMLBodyElement: Boolean;
begin
  Result := not (FBodyElement = nil);
end;

procedure THTMLElementStack.PopHTMLHeadElement;
begin
  FHeadElement := nil;
  PopCommon;
end;

procedure THTMLElementStack.PopHTMLBodyElement;
begin
  FBodyElement := nil;
  PopCommon;
end;

{ The end of the page: all elements that are still open are closed. }
procedure THTMLElementStack.PopAll;
begin
  FRootNode := nil;
  FHeadElement := nil;
  FBodyElement := nil;
  FStackDepth := 0;
  while FTop <> nil do
  begin
    if FTop.IsElementNode then Top.FinishParsingChildren;
    FTop := FTop.ReleaseNextItemInStack;
  end;
end;

procedure THTMLElementStack.Pop;
begin
  PopCommon;
end;

{ Closes all elements within the innermost one with this tag. It must be there. }
procedure THTMLElementStack.PopUntil(Tag: THTMLTag);
begin
  while not TopStackItem.IsHTMLNamespace or (TopStackItem.GetHTMLTag <> Tag) do Pop;
end;

procedure THTMLElementStack.PopUntilPopped(Tag: THTMLTag);
begin
  PopUntil(Tag);
  Pop;
end;

procedure THTMLElementStack.PopUntilNumberedHeaderElementPopped;
begin
  while not TopStackItem.IsNumberedHeaderElement do Pop;
  Pop;
end;

procedure THTMLElementStack.PopUntil(Element: TElement);
begin
  while Top <> Element do Pop;
end;

procedure THTMLElementStack.PopUntilPopped(Element: TElement);
begin
  PopUntil(Element);
  Pop;
end;

procedure THTMLElementStack.PopUntilTableScopeMarker;
begin
  while not IsTableScopeMarker(TopStackItem) do Pop;
end;

procedure THTMLElementStack.PopUntilTableBodyScopeMarker;
begin
  while not IsTableBodyScopeMarker(TopStackItem) do Pop;
end;

procedure THTMLElementStack.PopUntilTableRowScopeMarker;
begin
  while not IsTableRowScopeMarker(TopStackItem) do Pop;
end;

{ Elements of MathML that contain text, and with it HTML. }
class function THTMLElementStack.IsMathMLTextIntegrationPoint(Item: THTMLStackItem): Boolean;
begin
  if not Item.IsElementNode then Exit(False);
  Result := Item.HasTagName(kMathMLMiTag) or Item.HasTagName(kMathMLMoTag) or Item.HasTagName(kMathMLMnTag) or
    Item.HasTagName(kMathMLMsTag) or Item.HasTagName(kMathMLMtextTag);
end;

{ Elements of SVG and MathML that contain HTML again. }
class function THTMLElementStack.IsHTMLIntegrationPoint(Item: THTMLStackItem): Boolean;
var Encoding: PAttribute;
begin
  if not Item.IsElementNode then Exit(False);
  if Item.HasTagName(kMathMLAnnotationXmlTag) then
  begin
    Encoding := Item.GetAttributeItem(kMathMLEncodingAttr);
    Exit((Encoding <> nil) and (EqualIgnoringAsciiCase(Encoding.Value, 'text/html') or
      EqualIgnoringAsciiCase(Encoding.Value, 'application/xhtml+xml')));
  end;
  Result := Item.HasTagName(kSVGForeignObjectTag) or Item.HasTagName(kSVGDescTag) or Item.HasTagName(kSVGTitleTag);
end;

procedure THTMLElementStack.PopUntilForeignContentScopeMarker;
begin
  while not IsForeignContentScopeMarker(TopStackItem) do Pop;
end;

procedure THTMLElementStack.PushRootNode(RootItem: THTMLStackItem);
begin
  PushRootNodeCommon(RootItem);
end;

procedure THTMLElementStack.PushHTMLHtmlElement(Item: THTMLStackItem);
begin
  PushRootNodeCommon(Item);
end;

procedure THTMLElementStack.PushRootNodeCommon(RootItem: THTMLStackItem);
begin
  FRootNode := RootItem.GetNode;
  PushCommon(RootItem);
end;

procedure THTMLElementStack.PushHTMLHeadElement(Item: THTMLStackItem);
begin
  FHeadElement := Item.GetElement;
  PushCommon(Item);
end;

procedure THTMLElementStack.PushHTMLBodyElement(Item: THTMLStackItem);
begin
  FBodyElement := Item.GetElement;
  PushCommon(Item);
end;

procedure THTMLElementStack.Push(Item: THTMLStackItem);
begin
  PushCommon(Item);
end;

{ Puts Item just inside of ItemBelow. }
procedure THTMLElementStack.InsertAbove(Item, ItemBelow: THTMLStackItem);
var ItemAbove: THTMLStackItem;
begin
  if ItemBelow = FTop then
  begin
    Push(Item);
    Exit;
  end;
  ItemAbove := FTop;
  while ItemAbove <> nil do
  begin
    if ItemAbove.NextItemInStack = ItemBelow then
    begin
      Inc(FStackDepth);
      Item.SetNextItemInStack(ItemBelow);
      ItemAbove.SetNextItemInStack(Item);
      Item.GetElement.BeginParsingChildren;
      Exit;
    end;
    ItemAbove := ItemAbove.NextItemInStack;
  end;
end;

function THTMLElementStack.OneBelowTop: THTMLStackItem;
begin
  Result := FTop.NextItemInStack;
  if not Result.IsElementNode then Result := nil;
end;

procedure THTMLElementStack.RemoveHTMLHeadElement(Element: TElement);
begin
  if FTop.GetElement = Element then
  begin
    PopHTMLHeadElement;
    Exit;
  end;
  FHeadElement := nil;
  RemoveNonTopCommon(Element);
end;

procedure THTMLElementStack.Remove(Element: TElement);
begin
  if FTop.GetElement = Element then
  begin
    Pop;
    Exit;
  end;
  RemoveNonTopCommon(Element);
end;

function THTMLElementStack.Find(Element: TElement): THTMLStackItem;
var Item: THTMLStackItem;
begin
  Item := FTop;
  while Item <> nil do
  begin
    if Item.GetNode = Element then Exit(Item);
    Item := Item.NextItemInStack;
  end;
  Result := nil;
end;

function THTMLElementStack.Topmost(Tag: THTMLTag): THTMLStackItem;
var Item: THTMLStackItem;
begin
  Item := FTop;
  while Item <> nil do
  begin
    if Item.IsHTMLNamespace and (Tag = Item.GetHTMLTag) then Exit(Item);
    Item := Item.NextItemInStack;
  end;
  Result := nil;
end;

function THTMLElementStack.Contains(Element: TElement): Boolean;
begin
  Result := not (Find(Element) = nil);
end;

function THTMLElementStack.HasNumberedHeaderElementInScope: Boolean;
var Item: THTMLStackItem;
begin
  Item := FTop;
  while Item <> nil do
  begin
    if Item.IsNumberedHeaderElement then Exit(True);
    if IsScopeMarker(Item) then Exit(False);
    Item := Item.NextItemInStack;
  end;
  Result := False;
end;

function THTMLElementStack.InScope(TargetElement: TElement): Boolean;
var Item: THTMLStackItem;
begin
  Item := FTop;
  while Item <> nil do
  begin
    if Item.GetNode = TargetElement then Exit(True);
    if IsScopeMarker(Item) then Exit(False);
    Item := Item.NextItemInStack;
  end;
  Result := False;
end;

function THTMLElementStack.InScope(Tag: THTMLTag): Boolean;
begin
  Result := InScopeCommon(FTop, @IsScopeMarker, Tag);
end;

function THTMLElementStack.InListItemScope(Tag: THTMLTag): Boolean;
begin
  Result := InScopeCommon(FTop, @IsListItemScopeMarker, Tag);
end;

function THTMLElementStack.InTableScope(Tag: THTMLTag): Boolean;
begin
  Result := InScopeCommon(FTop, @IsTableScopeMarker, Tag);
end;

function THTMLElementStack.InButtonScope(Tag: THTMLTag): Boolean;
begin
  Result := InScopeCommon(FTop, @IsButtonScopeMarker, Tag);
end;

function THTMLElementStack.HasTemplateInHTMLScope: Boolean;
begin
  Result := InScopeCommon(FTop, @IsRootNode, kTemplateTag);
end;

function THTMLElementStack.HtmlElement: TElement;
begin
  Result := TElement(FRootNode);
end;

function THTMLElementStack.HeadElement: TElement;
begin
  Result := FHeadElement;
end;

function THTMLElementStack.BodyElement: TElement;
begin
  Result := FBodyElement;
end;

function THTMLElementStack.RootNode: TContainerNode;
begin
  Result := FRootNode;
end;

procedure THTMLElementStack.PushCommon(Item: THTMLStackItem);
begin
  Inc(FStackDepth);
  Item.SetNextItemInStack(FTop);
  FTop := Item;
end;

procedure THTMLElementStack.PopCommon;
begin
  Top.FinishParsingChildren;
  FTop := FTop.ReleaseNextItemInStack;
  Dec(FStackDepth);
end;

{ Takes an element out of the middle, which happens only with tags that are not nested properly. }
procedure THTMLElementStack.RemoveNonTopCommon(Element: TElement);
var Item: THTMLStackItem;
begin
  Item := FTop;
  while Item.NextItemInStack <> nil do
  begin
    if Item.NextItemInStack.GetElement = Element then
    begin
      Element.FinishParsingChildren;
      Item.SetNextItemInStack(Item.ReleaseNextItemInStack.ReleaseNextItemInStack);
      Dec(FStackDepth);
      Exit;
    end;
    Item := Item.NextItemInStack;
  end;
end;

{ For the "adoption agency", which sorts out <b><p></b></p>: the outermost special element within FormattingElement. If
  there is none, FormattingElement can just be closed. }
function THTMLElementStack.FurthestBlockForFormattingElement(FormattingElement: TElement): THTMLStackItem;
var FurthestBlock, Item: THTMLStackItem;
begin
  FurthestBlock := nil;
  Item := FTop;
  while Item <> nil do
  begin
    if Item.GetElement = FormattingElement then Exit(FurthestBlock);
    if Item.IsSpecialNode then FurthestBlock := Item;
    Item := Item.NextItemInStack;
  end;
  Result := nil;
end;

{ Puts NewItem in the place of OldItem. }
procedure THTMLElementStack.Replace(OldItem, NewItem: THTMLStackItem);
var PreviousItem, Item: THTMLStackItem;
begin
  PreviousItem := nil;
  Item := FTop;
  while Item <> nil do
  begin
    if Item = OldItem then
    begin
      if PreviousItem <> nil then
      begin
        PreviousItem.ReleaseNextItemInStack;
        PreviousItem.SetNextItemInStack(NewItem);
      end;
      NewItem.SetNextItemInStack(OldItem.ReleaseNextItemInStack);
      Exit;
    end;
    PreviousItem := Item;
    Item := Item.NextItemInStack;
  end;
end;

procedure THTMLElementStack.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FTop);
  Visitor.Trace(FRootNode);
  Visitor.Trace(FHeadElement);
  Visitor.Trace(FBodyElement);
end;

function THTMLElementStack.StackDepth: LongWord;
begin
  Result := FStackDepth;
end;

function THTMLElementStack.Top: TElement;
begin
  Result := FTop.GetElement;
end;

function THTMLElementStack.TopNode: TContainerNode;
begin
  Result := FTop.GetNode;
end;

function THTMLElementStack.TopStackItem: THTMLStackItem;
begin
  Result := FTop;
end;

{ --- THTMLFormattingElementList --- }

function THTMLFormattingElementList.IsEmpty: Boolean;
begin
  Result := FEntries.IsEmpty;
end;

function THTMLFormattingElementList.Size: SizeInt;
begin
  Result := FEntries.Size;
end;

function THTMLFormattingElementList.GetEntry(Index: SizeInt): THTMLStackItem;
begin
  Result := FEntries[Index];
end;

procedure THTMLFormattingElementList.SetEntry(Index: SizeInt; Item: THTMLStackItem);
begin
  FEntries[Index] := Item;
end;

function THTMLFormattingElementList.Find(Element: TElement): SizeInt;
begin
  Result := FEntries.Size - 1;
  while (Result >= 0) and ((FEntries[Result] = nil) or (FEntries[Result].GetElement <> Element)) do Dec(Result);
end;

function THTMLFormattingElementList.Contains(Element: TElement): Boolean;
begin
  Result := Find(Element) <> kNotFound;
end;

{ The last one with this name since the last marker. }
function THTMLFormattingElementList.ClosestElementInScopeWithName(const TargetName: TAtomicString): TElement;
var I: SizeInt;
begin
  for I := FEntries.Size - 1 downto 0 do
  begin
    if FEntries[I] = nil then Exit(nil);
    if FEntries[I].MatchesHTMLTag(TargetName) then Exit(FEntries[I].GetElement);
  end;
  Result := nil;
end;

{ Remembers the place of an element, to put a copy there later. }
function THTMLFormattingElementList.BookmarkFor(Element: TElement): THTMLFormattingBookmark;
begin
  Result.HasBeenMoved := False;
  Result.Mark := Find(Element);
end;

{ Puts the copy where the bookmark is, and takes the old element out. }
procedure THTMLFormattingElementList.SwapTo(OldElement: TElement; NewItem: THTMLStackItem;
  const Bookmark: THTMLFormattingBookmark);
begin
  if not Bookmark.HasBeenMoved then
  begin
    FEntries[Bookmark.Mark] := NewItem;
    Exit;
  end;
  FEntries.Insert(Bookmark.Mark + 1, NewItem);
  Remove(OldElement);
end;

procedure THTMLFormattingElementList.Remove(Element: TElement);
var Index: SizeInt;
begin
  Index := Find(Element);
  if Index <> kNotFound then FEntries.EraseAt(Index);
end;

{ Nil is a marker. It is set at a table cell or the like, so that <b> from outside does not reach in twice. }
procedure THTMLFormattingElementList.AppendMarker;
begin
  FEntries.PushBack(nil);
end;

procedure THTMLFormattingElementList.Trace(Visitor: TVisitor);
begin
  TraceVector<THTMLStackItem>(Visitor, FEntries);
end;

{ Adds an element. Of those that are entirely the same at most three are kept, which the specification calls the "Noah's
  Ark clause". }
procedure THTMLFormattingElementList.Append(Item: THTMLStackItem);
begin
  EnsureNoahsArkCondition(Item);
  FEntries.PushBack(Item);
end;

procedure THTMLFormattingElementList.ClearToLastMarker;
var ShouldStop: Boolean;
begin
  while FEntries.Size <> 0 do
  begin
    ShouldStop := FEntries.Back = nil;
    FEntries.PopBack;
    if ShouldStop then Break;
  end;
end;

procedure THTMLFormattingElementList.TryToEnsureNoahsArkConditionQuickly(NewItem: THTMLStackItem;
  var RemainingCandidates: TVector<THTMLStackItem>);
var
  Candidates: TVector<THTMLStackItem>; NewItemAttributeCount, I: SizeInt; Candidate: THTMLStackItem;
begin
  if FEntries.Size < kNoahsArkCapacity then Exit;
  NewItemAttributeCount := NewItem.FAttributes.Size;
  I := FEntries.Size;
  while I <> 0 do
  begin
    Dec(I);
    Candidate := FEntries[I];
    if Candidate = nil then Break;
    if (NewItem.LocalName <> Candidate.LocalName) or (NewItem.NamespaceURI <> Candidate.NamespaceURI) then
      Continue;
    if Candidate.FAttributes.Size <> NewItemAttributeCount then Continue;
    Candidates.PushBack(Candidate);
  end;
  if Candidates.Size < kNoahsArkCapacity then Exit;
  RemainingCandidates.AppendVector(Candidates);
end;

procedure THTMLFormattingElementList.EnsureNoahsArkCondition(NewItem: THTMLStackItem);
var
  Candidates, RemainingCandidates: TVector<THTMLStackItem>; Attribute: TAttribute; Candidate: THTMLStackItem;
  CandidateAttribute: PAttribute; I: SizeInt;
begin
  TryToEnsureNoahsArkConditionQuickly(NewItem, Candidates);
  if Candidates.IsEmpty then Exit;
  RemainingCandidates.Reserve(Candidates.Size);
  for Attribute in NewItem.FAttributes do
  begin
    for Candidate in Candidates do
    begin
      CandidateAttribute := Candidate.GetAttributeItem(Attribute.Name);
      if (CandidateAttribute <> nil) and (CandidateAttribute.Value = Attribute.Value) then
        RemainingCandidates.PushBack(Candidate);
    end;
    if RemainingCandidates.Size < kNoahsArkCapacity then Exit;
    Candidates.Swap(RemainingCandidates);
    RemainingCandidates.Clear;
  end;
  for I := kNoahsArkCapacity - 1 to Candidates.Size - 1 do Remove(Candidates[I].GetElement);
end;

end.
