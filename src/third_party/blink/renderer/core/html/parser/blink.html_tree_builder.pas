{ blink.html_tree_builder - makes a document of tokens, by the rules for that
  which HTML has. Ported from core/html/parser/html_tree_builder.h, .cc of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2010 Google, Inc. and 2011, 2014
  Apple Inc.; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt.

  What is different here:

  - Where the original goes from one insertion mode into the next one within a
    case, here the token is processed again, which then is in that mode.
  - Scripts do not run, and errors in the page are not reported. }
unit blink.html_tree_builder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.vector, blink.literal_buffer, blink.atomic_string, blink.qualified_name, blink.attribute,
  blink.dom, blink.html_tokenizer, blink.atomic_html_token, blink.html_element_stack, blink.html_construction_site;

type
  { "insertion mode": what is expected next }
  TInsertionMode = (kInitialMode, kBeforeHTMLMode, kBeforeHeadMode, kInHeadMode, kInHeadNoscriptMode,
    kAfterHeadMode, kTemplateContentsMode, kInBodyMode, kTextMode, kInTableMode, kInTableTextMode, kInCaptionMode,
    kInColumnGroupMode, kInTableBodyMode, kInRowMode, kInCellMode, kAfterBodyMode, kInFramesetMode,
    kAfterFramesetMode, kAfterAfterBodyMode, kAfterAfterFramesetMode);

  THTMLTags = set of THTMLTag;

  THTMLTreeBuilder = class(TGarbageCollected)
  private
    { a script that has just ended }
    FScriptToProcess: TElement;
    { whose state depends on what the last tag was. It belongs to the parser }
    FTokenizer: THTMLTokenizer;
    FOptions: THTMLParserOptions;
    FTree: THTMLConstructionSite;
    { these two are nil for a whole document }
    FFragmentTarget: TDocumentFragment;
    FContextElementStackItem: THTMLStackItem;
    FInsertionMode: TInsertionMode;
    { where the modes for text and for text in tables go back to }
    FOriginalInsertionMode: TInsertionMode;
    FTemplateInsertionModes: TVector<TInsertionMode>;
    FPendingTableCharacters: TLiteralBuffer;
    { the first line feed in elements such as pre is not a part of them }
    FShouldSkipLeadingNewline: Boolean;
    { may a frameset still take the place of the body? }
    FFramesetOk: Boolean;
  public
    constructor Create(Tokenizer: THTMLTokenizer; Document: TDocument; const Options: THTMLParserOptions;
      FragmentTarget: TDocumentFragment; ContextElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    { a script that has just ended, once; or nil }
    function TakeScript: TElement;
    function OpenElements: PHTMLElementStack;
    function IsParsingFragment: Boolean;
    procedure ConstructTree(Token: PAtomicHTMLToken);
    procedure Flush;
    procedure ProcessCloseWhenNestedTag(Token: PAtomicHTMLToken; const ShouldClose: THTMLTags);
    procedure ProcessTemplateStartTag(Token: PAtomicHTMLToken);
    function ProcessTemplateEndTag(Token: PAtomicHTMLToken): Boolean;
    procedure CallTheAdoptionAgency(Token: PAtomicHTMLToken);
    procedure DefaultForInTableText;
    function IsParsingTemplateContents: Boolean;
    function IsParsingFragmentOrTemplateContents: Boolean;
    procedure ProcessToken(Token: PAtomicHTMLToken);
    procedure ProcessProcessingInstruction(Token: PAtomicHTMLToken);
    procedure ProcessDoctypeToken(Token: PAtomicHTMLToken);
    procedure ProcessFakeStartTag(Tag: THTMLTag);
    procedure ProcessFakeEndTag(Tag: THTMLTag); overload;
    procedure ProcessFakeEndTag(StackItem: THTMLStackItem); overload;
    procedure ProcessFakePEndTagIfPInButtonScope;
    procedure ProcessStartTagForInBody(Token: PAtomicHTMLToken);
    function ProcessEndOfFileForInTemplateContents(Token: PAtomicHTMLToken): Boolean;
    function ProcessColgroupEndTagForInColumnGroup: Boolean;
    function AdjustedCurrentStackItem: THTMLStackItem;
    procedure CloseTheCell;
    procedure ProcessStartTagForInTable(Token: PAtomicHTMLToken);
    procedure ProcessStartTag(Token: PAtomicHTMLToken);
    function ProcessPlainStartTag(Token: PAtomicHTMLToken): Boolean;
    procedure ProcessStartTagInMode(Token: PAtomicHTMLToken);
    procedure ProcessHtmlStartTagForInBody(Token: PAtomicHTMLToken);
    function ProcessBodyEndTagForInBody(Token: PAtomicHTMLToken): Boolean;
    procedure ProcessAnyOtherEndTagForInBody(Token: PAtomicHTMLToken);
    procedure ResetInsertionModeAppropriately;
    procedure ProcessEndTagForInTableBody(Token: PAtomicHTMLToken);
    procedure ProcessEndTagForInRow(Token: PAtomicHTMLToken);
    procedure ProcessEndTagForInCell(Token: PAtomicHTMLToken);
    procedure ProcessEndTagForInBody(Token: PAtomicHTMLToken);
    function ProcessCaptionEndTagForInCaption: Boolean;
    function ProcessTrEndTagForInRow: Boolean;
    function ProcessTableEndTagForInTable: Boolean;
    procedure ProcessEndTagForInTable(Token: PAtomicHTMLToken);
    procedure ProcessEndTag(Token: PAtomicHTMLToken);
    function ProcessPlainEndTag(Token: PAtomicHTMLToken): Boolean;
    procedure ProcessEndTagInMode(Token: PAtomicHTMLToken);
    procedure ProcessComment(Token: PAtomicHTMLToken);
    procedure ProcessCharacterBuffer(const Text: UnicodeString);
    procedure ProcessCharacterBufferForInBody(const Text: UnicodeString);
    procedure ProcessEndOfFile(Token: PAtomicHTMLToken);
    procedure DefaultForInitial;
    procedure DefaultForBeforeHTML;
    procedure DefaultForBeforeHead;
    procedure DefaultForInHead;
    procedure DefaultForInHeadNoscript;
    procedure DefaultForAfterHead;
    function ProcessStartTagForInHead(Token: PAtomicHTMLToken): Boolean;
    procedure ProcessGenericRCDATAStartTag(Token: PAtomicHTMLToken);
    procedure ProcessGenericRawTextStartTag(Token: PAtomicHTMLToken);
    procedure ProcessScriptStartTag(Token: PAtomicHTMLToken);
    function ShouldProcessTokenInForeignContent(Token: PAtomicHTMLToken): Boolean;
    procedure ProcessTokenInForeignContent(Token: PAtomicHTMLToken);
    procedure Finished;
    property InsertionMode: TInsertionMode read FInsertionMode;
    property Tree: THTMLConstructionSite read FTree;
  end;

implementation

uses blink.string_functions, blink.hash_map;

{ --- the names that are not as they are written: the tokenizer makes all of
  them small, and SVG and MathML have some that are not --- }

type
  TNameMap = THashMap<TAtomicString, TQualifiedName>;

var
  SVGTagCases, SVGAttributeCases, MathMLAttributeCases, ForeignAttributes: TNameMap;

{ Notes how a name is really written, under the way the tokenizer gives it: "lineargradient" stands for linearGradient.
  }
procedure AddLoweredName(var Map: TNameMap; const Name: TQualifiedName);
var Lowered: TAtomicString;
begin
  Lowered := Name.LocalName.ToAsciiLower;
  if Lowered <> Name.LocalName then Map.Insert(Lowered, Name);
end;

procedure AddManualLocalName(var Map: TNameMap; const Name: UnicodeString);
begin
  AddLoweredName(Map, TQualifiedName.Create(TAtomicString.Create(Name)));
end;

{ "xlink:href" is one name for the tokenizer, but a prefix and a name for SVG. }
procedure AddNameWithPrefix(const Prefix: TAtomicString; const Name: TQualifiedName);
begin
  ForeignAttributes.Insert(TAtomicString.Create(Prefix.Text + ':' + Name.LocalName.Text),
    TQualifiedName.Create(Prefix, Name.LocalName, Name.NamespaceURI));
end;

{ Made once, when the first page is read. }
procedure MakeNameMaps;
var SVGTag: TSVGTag; SVGAttr: TSVGAttr; MathMLAttr: TMathMLAttr; XLinkAttr: TXLinkAttr;
begin
  for SVGTag := Succ(Low(TSVGTag)) to High(TSVGTag) do AddLoweredName(SVGTagCases, SVGTags[SVGTag]);
  { names that SVG no longer has, but the rules for reading HTML do }
  AddManualLocalName(SVGTagCases, 'altGlyph');
  AddManualLocalName(SVGTagCases, 'altGlyphDef');
  AddManualLocalName(SVGTagCases, 'altGlyphItem');
  AddManualLocalName(SVGTagCases, 'glyphRef');
  for SVGAttr := Succ(Low(TSVGAttr)) to High(TSVGAttr) do AddLoweredName(SVGAttributeCases, SVGAttrs[SVGAttr]);
  AddManualLocalName(SVGAttributeCases, 'viewTarget');
  for MathMLAttr := Succ(Low(TMathMLAttr)) to High(TMathMLAttr) do
    AddLoweredName(MathMLAttributeCases, MathMLAttrs[MathMLAttr]);
  for XLinkAttr := Succ(Low(TXLinkAttr)) to High(TXLinkAttr) do
    AddNameWithPrefix(XLinkAtom, XLinkAttrs[XLinkAttr]);
  AddNameWithPrefix(XMLAtom, kXMLLangAttr);
  AddNameWithPrefix(XMLAtom, kXMLSpaceAttr);
  ForeignAttributes.Insert(XMLNSAtom, kXMLNSXmlnsAttr);
  ForeignAttributes.Insert(TAtomicString.Create('xmlns:xlink'),
    TQualifiedName.Create(XMLNSAtom, XLinkAtom, kXMLNSNamespaceURI));
end;

{ Gives an element of SVG its right name back. }
procedure AdjustSVGTagNameCase(Token: PAtomicHTMLToken);
var Found: TNameMap.PEntry;
begin
  Found := SVGTagCases.Find(Token.Name);
  if Found <> nil then Token.TokenName := THTMLTokenName.FromLocalName(Found.Value.LocalName);
end;

{ The same for all attributes of a tag. }
procedure AdjustAttributes(Token: PAtomicHTMLToken; var Map: TNameMap);
var I: SizeInt; Found: TNameMap.PEntry;
begin
  for I := 0 to Token.Attributes.Size - 1 do
  begin
    Found := Map.Find(Token.Attributes[I].LocalName);
    if Found <> nil then Token.Attributes.At(I).Name := Found.Value;
  end;
end;

procedure AdjustSVGAttributes(Token: PAtomicHTMLToken);
begin
  AdjustAttributes(Token, SVGAttributeCases);
end;

procedure AdjustMathMLAttributes(Token: PAtomicHTMLToken);
begin
  AdjustAttributes(Token, MathMLAttributeCases);
end;

procedure AdjustForeignAttributes(Token: PAtomicHTMLToken);
begin
  AdjustAttributes(Token, ForeignAttributes);
end;

{ Within SVG a NUL has become U+FFFD, and does not count as text. }
function IsAllWhitespaceOrReplacementCharacters(const Text: UnicodeString): Boolean;
var C: WideChar;
begin
  for C in Text do
    if not IsHTMLSpace(C) and (C <> kReplacementCharacter) then Exit(False);
  Result := True;
end;

{ --- THTMLTreeBuilder --- }

{ Makes a tree out of what the tokenizer finds, exactly as the standard lays down in its part on tree construction. That
  part names 23 insertion modes, and FInsertionMode is the one it is in now. Every page can be read, however wrong it is
  written, and all browsers make the same tree of it. }
constructor THTMLTreeBuilder.Create(Tokenizer: THTMLTokenizer; Document: TDocument;
  const Options: THTMLParserOptions; FragmentTarget: TDocumentFragment; ContextElement: TElement);
begin
  FTokenizer := Tokenizer;
  FOptions := Options;
  FFramesetOk := True;
  FInsertionMode := kInitialMode;
  FOriginalInsertionMode := kInitialMode;
  FTree := THTMLConstructionSite.Create(Document, FragmentTarget, ContextElement);
  { For innerHTML the tree does not begin with <html>, but as though it were already within the context element. }
  if FragmentTarget = nil then Exit;
  FFragmentTarget := FragmentTarget;
  FContextElementStackItem := THTMLStackItem.CreateForContextElement(ContextElement);
  OpenElements.PushRootNode(THTMLStackItem.CreateForDocumentFragment(FragmentTarget));
  if ContextElement.HasTagName(kTemplateTag) then FTemplateInsertionModes.PushBack(kTemplateContentsMode);
  ResetInsertionModeAppropriately;
end;

procedure THTMLTreeBuilder.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FTree);
  Visitor.Trace(FFragmentTarget);
  Visitor.Trace(FScriptToProcess);
  Visitor.Trace(FContextElementStackItem);
end;

{ A script that has just come to its end. The parser stops until it has run. }
function THTMLTreeBuilder.TakeScript: TElement;
begin
  Result := FScriptToProcess;
  FScriptToProcess := nil;
end;

function THTMLTreeBuilder.OpenElements: PHTMLElementStack;
begin
  Result := FTree.OpenElements;
end;

function THTMLTreeBuilder.IsParsingFragment: Boolean;
begin
  Result := FFragmentTarget <> nil;
end;

{ Takes one tag, one comment or one piece of text. }
procedure THTMLTreeBuilder.ConstructTree(Token: PAtomicHTMLToken);
var InForeignContent: Boolean; Current: THTMLStackItem;
begin
  if ShouldProcessTokenInForeignContent(Token) then ProcessTokenInForeignContent(Token)
  else ProcessToken(Token);
  { The tokenizer has to know whether it is in SVG or MathML, since <![CDATA[ is only allowed there. }
  InForeignContent := False;
  if not FTree.IsEmpty then
  begin
    Current := AdjustedCurrentStackItem;
    InForeignContent := not Current.IsInHTMLNamespace and not THTMLElementStack.IsHTMLIntegrationPoint(Current) and
      not THTMLElementStack.IsMathMLTextIntegrationPoint(Current);
  end;
  FTokenizer.ForceNullCharacterReplacement := (FInsertionMode = kTextMode) or InForeignContent;
  FTokenizer.ShouldAllowCDATA := InForeignContent;
  FTree.ExecuteQueuedTasks;
  { a run of text is kept back until something else comes, or until Flush }
end;

procedure THTMLTreeBuilder.Flush;
begin
  FTree.Flush;
end;

{  }
procedure THTMLTreeBuilder.ProcessCloseWhenNestedTag(Token: PAtomicHTMLToken; const ShouldClose: THTMLTags);
var Item: THTMLStackItem;
begin
  FFramesetOk := False;
  Item := OpenElements.TopStackItem;
  while True do
  begin
    if Item.IsHTMLNamespace and (Item.GetHTMLTag in ShouldClose) then
    begin
      ProcessFakeEndTag(Item);
      Break;
    end;
    { A list within the item keeps its items to itself, so the search ends there. }
    if Item.IsSpecialNode and not Item.MatchesHTMLTag(kAddressTag) and not Item.MatchesHTMLTag(kDivTag) and
       not Item.MatchesHTMLTag(kPTag) then Break;
    Item := Item.NextItemInStack;
  end;
  ProcessFakePEndTagIfPInButtonScope;
  FTree.InsertHTMLElement(Token);
end;

{ With shadowrootmode it is no template, but the shadow tree of the element that it stands in. }
procedure THTMLTreeBuilder.ProcessTemplateStartTag(Token: PAtomicHTMLToken);
var Mode: PAttribute;
begin
  FTree.ActiveFormattingElements.AppendMarker;
  Mode := nil;
  if FOptions.ReadsShadowRoots then
    Mode := Token.GetAttributeItem(kShadowrootmodeAttr);
  if Mode <> nil then
    FTree.InsertHTMLTemplateElement(Token, Mode.Value.Text)
  else
    FTree.InsertHTMLTemplateElement(Token, '');
  FFramesetOk := False;
  { Templates can stand in one another, and each has a mode of its own. }
  FTemplateInsertionModes.PushBack(kTemplateContentsMode);
  FInsertionMode := kTemplateContentsMode;
end;

{ False if no template is open. }
function THTMLTreeBuilder.ProcessTemplateEndTag(Token: PAtomicHTMLToken): Boolean;
begin
  if not OpenElements.HasTemplateInHTMLScope then Exit(False);
  FTree.GenerateImpliedEndTags;
  OpenElements.PopUntilPopped(kTemplateTag);
  FTree.ActiveFormattingElements.ClearToLastMarker;
  FTemplateInsertionModes.PopBack;
  ResetInsertionModeAppropriately;
  Result := True;
end;

{  }
procedure THTMLTreeBuilder.CallTheAdoptionAgency(Token: PAtomicHTMLToken);
const
  { as the rules for HTML have them }
  kOuterIterationLimit = 8;
  kInnerIterationLimit = 3;
var
  I, InnerLoopCounter: LongInt; FormattingElement: TElement; List: PHTMLFormattingElementList; NodeEntry: SizeInt;
  FormattingElementItem, FurthestBlock, CommonAncestor, Node, NextNode, LastNode, NewItem: THTMLStackItem;
  Bookmark: THTMLFormattingBookmark; InList: Boolean;
begin
  { The standard numbers these steps, and calls all this by the same funny name. The limits keep a page from making it
    slow on purpose. }
  List := FTree.ActiveFormattingElements;
  if not FTree.IsEmpty and FTree.CurrentStackItem.IsElementNode and
     FTree.CurrentElement.HasLocalName(Token.Name) and not List.Contains(FTree.CurrentElement) then
  begin
    OpenElements.Pop;
    Exit;
  end;
  for I := 1 to kOuterIterationLimit do
  begin
    FormattingElement := List.ClosestElementInScopeWithName(Token.Name);
    if FormattingElement = nil then
    begin
      ProcessAnyOtherEndTagForInBody(Token);
      Exit;
    end;
    FormattingElementItem := OpenElements.Find(FormattingElement);
    if FormattingElementItem = nil then
    begin
      List.Remove(FormattingElement);
      Exit;
    end;
    if not OpenElements.InScope(FormattingElement) then Exit;
    { The easy case: nothing in it but text and other such elements, so it simply ends. }
    FurthestBlock := OpenElements.FurthestBlockForFormattingElement(FormattingElement);
    if FurthestBlock = nil then
    begin
      OpenElements.PopUntilPopped(FormattingElement);
      List.Remove(FormattingElement);
      Exit;
    end;
    CommonAncestor := FormattingElementItem.NextItemInStack;
    Bookmark := List.BookmarkFor(FormattingElement);
    NextNode := FurthestBlock.NextItemInStack;
    LastNode := FurthestBlock;
    InnerLoopCounter := 0;
    { Now upwards from that block to the element that ends: each formatting element between them gets a copy of itself.
      }
    while True do
    begin
      Inc(InnerLoopCounter);
      Node := NextNode;
      NextNode := Node.NextItemInStack;
      if Node = FormattingElementItem then Break;
      NodeEntry := List.Find(Node.GetElement);
      InList := NodeEntry <> kNotFound;
      if (InnerLoopCounter > kInnerIterationLimit) and InList then
      begin
        List.Remove(Node.GetElement);
        { all behind it are now one place further to the front }
        if Bookmark.Mark > NodeEntry then Dec(Bookmark.Mark);
        InList := False;
      end;
      if not InList then
      begin
        OpenElements.Remove(Node.GetElement);
        Continue;
      end;
      NewItem := FTree.CreateElementFromSavedToken(Node);
      List.At[NodeEntry] := NewItem;
      OpenElements.Replace(Node, NewItem);
      if LastNode = FurthestBlock then
      begin
        Bookmark.HasBeenMoved := True;
        Bookmark.Mark := NodeEntry;
      end;
      FTree.Reparent(NewItem, LastNode);
      LastNode := NewItem;
    end;
    FTree.InsertAlreadyParsedChild(CommonAncestor, LastNode);
    { And at last the element itself: a copy goes into the block, and takes all that was in there. }
    NewItem := FTree.CreateElementFromSavedToken(FormattingElementItem);
    FTree.TakeAllChildren(NewItem, FurthestBlock);
    FTree.Reparent(FurthestBlock, NewItem);
    List.SwapTo(FormattingElement, NewItem, Bookmark);
    OpenElements.Remove(FormattingElement);
    OpenElements.InsertAbove(NewItem, FurthestBlock);
  end;
end;

{ the end of a run of text that is in a table: if it is more than spaces, it
  goes before the table }
procedure THTMLTreeBuilder.DefaultForInTableText;
var Characters: UnicodeString; WasRedirecting: Boolean;
begin
  Characters := FPendingTableCharacters.AsString;
  FPendingTableCharacters.Clear;
  if IsAllHTMLSpaces(Characters) then FTree.InsertTextNode(Characters)
  else
  begin
    WasRedirecting := FTree.RedirectAttachToFosterParent;
    FTree.RedirectAttachToFosterParent := True;
    FTree.ReconstructTheActiveFormattingElements;
    FTree.InsertTextNode(Characters);
    FFramesetOk := False;
    FTree.RedirectAttachToFosterParent := WasRedirecting;
  end;
  FInsertionMode := FOriginalInsertionMode;
end;

function THTMLTreeBuilder.IsParsingTemplateContents: Boolean;
begin
  Result := OpenElements.HasTemplateInHTMLScope;
end;

function THTMLTreeBuilder.IsParsingFragmentOrTemplateContents: Boolean;
begin
  Result := IsParsingFragment or IsParsingTemplateContents;
end;

{  }
procedure THTMLTreeBuilder.ProcessToken(Token: PAtomicHTMLToken);
begin
  if Token.TokenType = kCharacter then
  begin
    ProcessCharacterBuffer(Token.Data);
    Exit;
  end;
  { Text comes in pieces, and is only put into the tree when something else follows it. }
  FTree.Flush;
  FShouldSkipLeadingNewline := False;
  case Token.TokenType of
    kUninitialized, kCharacter: ;
    kDOCTYPE: ProcessDoctypeToken(Token);
    kStartTag: ProcessStartTag(Token);
    kEndTag: ProcessEndTag(Token);
    kComment: ProcessComment(Token);
    kEndOfFile: ProcessEndOfFile(Token);
    kProcessingInstruction: ProcessProcessingInstruction(Token);
  end;
end;

{ Where it goes depends on how much of the document is already closed, as with a comment. }
procedure THTMLTreeBuilder.ProcessProcessingInstruction(Token: PAtomicHTMLToken);
begin
  if (FInsertionMode = kInitialMode) or (FInsertionMode = kBeforeHTMLMode) or
     (FInsertionMode = kAfterAfterBodyMode) or (FInsertionMode = kAfterAfterFramesetMode) then
  begin
    FTree.InsertProcessingInstructionOnDocument(Token);
    Exit;
  end;
  if FInsertionMode = kAfterBodyMode then
  begin
    FTree.InsertProcessingInstructionOnHTMLHtmlElement(Token);
    Exit;
  end;
  if FInsertionMode = kInTableTextMode then
  begin
    DefaultForInTableText;
    ProcessProcessingInstruction(Token);
    Exit;
  end;
  FTree.InsertProcessingInstruction(Token);
end;

{ Only at the very beginning; anywhere else it means nothing. }
procedure THTMLTreeBuilder.ProcessDoctypeToken(Token: PAtomicHTMLToken);
begin
  if FInsertionMode = kInitialMode then
  begin
    FTree.InsertDoctype(Token);
    FInsertionMode := kBeforeHTMLMode;
    Exit;
  end;
  if FInsertionMode = kInTableTextMode then
  begin
    DefaultForInTableText;
    ProcessDoctypeToken(Token);
    Exit;
  end;
end;

{ As though the page had this tag here. The standard speaks of acting as if it had been seen. }
procedure THTMLTreeBuilder.ProcessFakeStartTag(Tag: THTMLTag);
var FakeToken: TAtomicHTMLToken;
begin
  FakeToken := TAtomicHTMLToken.Create(kStartTag, Tag);
  ProcessStartTag(@FakeToken);
end;

procedure THTMLTreeBuilder.ProcessFakeEndTag(Tag: THTMLTag);
var FakeToken: TAtomicHTMLToken;
begin
  FakeToken := TAtomicHTMLToken.Create(kEndTag, Tag);
  ProcessEndTag(@FakeToken);
end;

procedure THTMLTreeBuilder.ProcessFakeEndTag(StackItem: THTMLStackItem);
var FakeToken: TAtomicHTMLToken;
begin
  FakeToken := TAtomicHTMLToken.Create(kEndTag, StackItem.GetTokenName);
  ProcessEndTag(@FakeToken);
end;

{ A block ends a paragraph that is still open, which is why many pages never write </p>. }
procedure THTMLTreeBuilder.ProcessFakePEndTagIfPInButtonScope;
var EndP: TAtomicHTMLToken;
begin
  if not OpenElements.InButtonScope(kPTag) then Exit;
  EndP := TAtomicHTMLToken.Create(kEndTag, kPTag);
  ProcessEndTag(@EndP);
end;

{ This is where nearly all of a page goes through. }
procedure THTMLTreeBuilder.ProcessStartTagForInBody(Token: PAtomicHTMLToken);
var
  DisableFrameset, LIsParsingTemplateContents: Boolean; TypeAttribute: PAttribute; ActiveATag: TElement;
  EndOption: TAtomicHTMLToken;
begin
  case Token.HTMLTag of
    { FFramesetOk is True as long as nothing was there that could be seen; only then may a <frameset> still take the
      place of the body. }
    kHTMLTag: ProcessHtmlStartTagForInBody(Token);
    kBaseTag, kBasefontTag, kBgsoundTag, kLinkTag, kMetaTag, kNoframesTag, kScriptTag, kStyleTag,
    kTitleTag, kTemplateTag: ProcessStartTagForInHead(Token);
    kBodyTag:
      begin
        if not OpenElements.SecondElementIsHTMLBodyElement or OpenElements.HasOnlyOneElement or
           OpenElements.HasTemplateInHTMLScope then
          Exit;
        FFramesetOk := False;
        FTree.InsertHTMLBodyStartTagInBody(Token);
      end;
    kFramesetTag:
      begin
        if not OpenElements.SecondElementIsHTMLBodyElement or OpenElements.HasOnlyOneElement then Exit;
        if not FFramesetOk then Exit;
        OpenElements.BodyElement.Remove;
        OpenElements.PopUntil(OpenElements.BodyElement);
        OpenElements.PopHTMLBodyElement;
        FTree.InsertHTMLElement(Token);
        FInsertionMode := kInFramesetMode;
      end;
    kAddressTag, kArticleTag, kAsideTag, kBlockquoteTag, kCenterTag, kDetailsTag, kDialogTag, kDirTag,
    kDivTag, kDlTag, kFieldsetTag, kFigcaptionTag, kFigureTag, kFooterTag, kHeaderTag, kHgroupTag,
    kMainTag, kMenuTag, kNavTag, kOlTag, kPTag, kSearchTag, kSectionTag, kSummaryTag, kUlTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        FTree.InsertHTMLElement(Token);
      end;
    kLiTag: ProcessCloseWhenNestedTag(Token, [kLiTag]);
    kInputTag:
      begin
        if OpenElements.InScope(kSelectTag) then ProcessFakeEndTag(kSelectTag);
        TypeAttribute := Token.GetAttributeItem(kTypeAttr);
        DisableFrameset := (TypeAttribute = nil) or not EqualIgnoringAsciiCase(TypeAttribute.Value, 'hidden');
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
        if DisableFrameset then FFramesetOk := False;
      end;
    kButtonTag:
      begin
        if OpenElements.InScope(kButtonTag) then
        begin
          ProcessFakeEndTag(kButtonTag);
          ProcessStartTag(Token);
          Exit;
        end;
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
        FFramesetOk := False;
      end;
    kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag, kH6Tag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        if FTree.CurrentStackItem.IsNumberedHeaderElement then OpenElements.Pop;
        FTree.InsertHTMLElement(Token);
      end;
    { A line break right after <pre> is not part of the text. }
    kListingTag, kPreTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        FTree.InsertHTMLElement(Token);
        FShouldSkipLeadingNewline := True;
        FFramesetOk := False;
      end;
    { A form cannot be in another one, so the second tag is dropped. }
    kFormTag:
      begin
        LIsParsingTemplateContents := IsParsingTemplateContents;
        if FTree.IsFormElementPointerNonNull and not LIsParsingTemplateContents then Exit;
        ProcessFakePEndTagIfPInButtonScope;
        FTree.InsertHTMLFormElement(Token, False, LIsParsingTemplateContents);
      end;
    kDdTag, kDtTag: ProcessCloseWhenNestedTag(Token, [kDdTag, kDtTag]);
    kPlaintextTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        FTree.InsertHTMLElement(Token);
        FTokenizer.State := kPLAINTEXTState;
      end;
    { A link cannot be in another one either, and the first one ends. }
    kATag:
      begin
        ActiveATag := FTree.ActiveFormattingElements.ClosestElementInScopeWithName(Token.Name);
        if ActiveATag <> nil then
        begin
          ProcessFakeEndTag(kATag);
          FTree.ActiveFormattingElements.Remove(ActiveATag);
          if OpenElements.Contains(ActiveATag) then OpenElements.Remove(ActiveATag);
        end;
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertFormattingElement(Token);
      end;
    kBTag, kBigTag, kCodeTag, kEmTag, kFontTag, kITag, kSTag, kSmallTag, kStrikeTag, kStrongTag, kTtTag,
    kUTag:
      begin
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertFormattingElement(Token);
      end;
    kNobrTag:
      begin
        FTree.ReconstructTheActiveFormattingElements;
        if OpenElements.InScope(kNobrTag) then
        begin
          ProcessFakeEndTag(kNobrTag);
          FTree.ReconstructTheActiveFormattingElements;
        end;
        FTree.InsertFormattingElement(Token);
      end;
    kAppletTag, kObjectTag, kMarqueeTag:
      begin
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
        FTree.ActiveFormattingElements.AppendMarker;
        FFramesetOk := False;
      end;
    kTableTag:
      begin
        if not FTree.InQuirksMode and OpenElements.InButtonScope(kPTag) then ProcessFakeEndTag(kPTag);
        FTree.InsertHTMLElement(Token);
        FFramesetOk := False;
        FInsertionMode := kInTableMode;
      end;
    kImageTag, kAreaTag, kBrTag, kEmbedTag, kImgTag, kKeygenTag, kWbrTag:
      begin
        if Token.HTMLTag = kImageTag then Token.TokenName := THTMLTokenName.Create(kImgTag);
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
        FFramesetOk := False;
      end;
    kParamTag, kSourceTag, kTrackTag: FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
    kHrTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        if OpenElements.InScope(kSelectTag) then FTree.GenerateImpliedEndTags;
        FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
        FFramesetOk := False;
      end;
    { Nothing in it is a tag, up to its end tag, and the tokenizer has to know that. }
    kTextareaTag:
      begin
        FTree.InsertHTMLElement(Token);
        FShouldSkipLeadingNewline := True;
        FTokenizer.State := kRCDATAState;
        FOriginalInsertionMode := FInsertionMode;
        FFramesetOk := False;
        FInsertionMode := kTextMode;
      end;
    kXmpTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        FTree.ReconstructTheActiveFormattingElements;
        FFramesetOk := False;
        ProcessGenericRawTextStartTag(Token);
      end;
    { What stands between the tags is only text here. }
    kIFrameTag:
      begin
        FFramesetOk := False;
        ProcessGenericRawTextStartTag(Token);
      end;
    kNoembedTag: ProcessGenericRawTextStartTag(Token);
    kNoscriptTag:
      if FOptions.ScriptingFlag then ProcessGenericRawTextStartTag(Token)
      else
      begin
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
      end;
    kSelectTag:
      begin
        if IsParsingFragment and FContextElementStackItem.GetElement.HasTagName(kSelectTag) then Exit;
        if OpenElements.InScope(kSelectTag) then
        begin
          ProcessFakeEndTag(kSelectTag);
          Exit;
        end;
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
        FFramesetOk := False;
      end;
    kOptgroupTag:
      begin
        if OpenElements.InScope(kSelectTag) then FTree.GenerateImpliedEndTags
        else if FTree.CurrentStackItem.MatchesHTMLTag(kOptionTag) then
        begin
          EndOption := TAtomicHTMLToken.Create(kEndTag, kOptionTag);
          ProcessEndTag(@EndOption);
        end;
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
      end;
    kOptionTag:
      begin
        if OpenElements.InScope(kSelectTag) then
          FTree.GenerateImpliedEndTagsWithExclusion(THTMLTokenName.Create(kOptgroupTag))
        else if FTree.CurrentStackItem.MatchesHTMLTag(kOptionTag) then
        begin
          EndOption := TAtomicHTMLToken.Create(kEndTag, kOptionTag);
          ProcessEndTag(@EndOption);
        end;
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertHTMLElement(Token);
      end;
    kRbTag, kRTCTag:
      begin
        if OpenElements.InScope(kRubyTag) then FTree.GenerateImpliedEndTags;
        FTree.InsertHTMLElement(Token);
      end;
    kRtTag, kRpTag:
      begin
        if OpenElements.InScope(kRubyTag) then
          FTree.GenerateImpliedEndTagsWithExclusion(THTMLTokenName.Create(kRTCTag));
        FTree.InsertHTMLElement(Token);
      end;
    kCaptionTag, kColTag, kColgroupTag, kFrameTag, kHeadTag, kTbodyTag, kTfootTag, kTheadTag, kThTag,
    kTdTag, kTrTag: ;
  else
    if Token.Name = TQualifiedName(kMathMLMathTag).LocalName then
    begin
      FTree.ReconstructTheActiveFormattingElements;
      AdjustMathMLAttributes(Token);
      AdjustForeignAttributes(Token);
      FTree.InsertForeignElement(Token, kMathMLNamespaceURI);
    end
    else if Token.Name = TQualifiedName(kSVGSVGTag).LocalName then
    begin
      FTree.ReconstructTheActiveFormattingElements;
      AdjustSVGAttributes(Token);
      AdjustForeignAttributes(Token);
      FTree.InsertForeignElement(Token, kSVGNamespaceURI);
    end
    else
    begin
      FTree.ReconstructTheActiveFormattingElements;
      FTree.Flush;
      FTree.InsertHTMLElement(Token);
    end;
  end;
end;

{ Closes the template, and tries again: there may be one around it. }
function THTMLTreeBuilder.ProcessEndOfFileForInTemplateContents(Token: PAtomicHTMLToken): Boolean;
var EndTemplate: TAtomicHTMLToken;
begin
  EndTemplate := TAtomicHTMLToken.Create(kEndTag, kTemplateTag);
  if not ProcessTemplateEndTag(@EndTemplate) then Exit(False);
  ProcessEndOfFile(Token);
  Result := True;
end;

function THTMLTreeBuilder.ProcessColgroupEndTagForInColumnGroup: Boolean;
begin
  if FTree.CurrentIsRootNode or (FTree.CurrentNode.HasTagName(kTemplateTag)) then Exit(False);
  OpenElements.Pop;
  FInsertionMode := kInTableMode;
  Result := True;
end;

{ For innerHTML the outermost element is not on the stack, but it counts. }
function THTMLTreeBuilder.AdjustedCurrentStackItem: THTMLStackItem;
begin
  if IsParsingFragment and OpenElements.HasOnlyOneElement then
    Exit(FContextElementStackItem);
  Result := FTree.CurrentStackItem;
end;

procedure THTMLTreeBuilder.CloseTheCell;
begin
  if OpenElements.InTableScope(kTdTag) then
  begin
    ProcessFakeEndTag(kTdTag);
    Exit;
  end;
  ProcessFakeEndTag(kThTag);
end;

{ Parts that are left out are put in: a <td> right in a <table> gets a <tbody> and a <tr> around it. }
procedure THTMLTreeBuilder.ProcessStartTagForInTable(Token: PAtomicHTMLToken);
var
  TypeAttribute: PAttribute; LIsParsingTemplateContents: Boolean;
  WasRedirecting: Boolean;
begin
  case Token.HTMLTag of
    kCaptionTag:
      begin
        OpenElements.PopUntilTableScopeMarker;
        FTree.ActiveFormattingElements.AppendMarker;
        FTree.InsertHTMLElement(Token);
        FInsertionMode := kInCaptionMode;
        Exit;
      end;
    kColgroupTag:
      begin
        OpenElements.PopUntilTableScopeMarker;
        FTree.InsertHTMLElement(Token);
        FInsertionMode := kInColumnGroupMode;
        Exit;
      end;
    kColTag:
      begin
        ProcessFakeStartTag(kColgroupTag);
        ProcessStartTag(Token);
        Exit;
      end;
    kTbodyTag, kTfootTag, kTheadTag:
      begin
        OpenElements.PopUntilTableScopeMarker;
        FTree.InsertHTMLElement(Token);
        FInsertionMode := kInTableBodyMode;
        Exit;
      end;
    kTdTag, kThTag, kTrTag:
      begin
        ProcessFakeStartTag(kTbodyTag);
        ProcessStartTag(Token);
        Exit;
      end;
    kTableTag:
      begin
        if not ProcessTableEndTagForInTable then Exit;
        ProcessStartTag(Token);
        Exit;
      end;
    kStyleTag, kScriptTag:
      begin
        ProcessStartTagForInHead(Token);
        Exit;
      end;
    kInputTag:
      begin
        TypeAttribute := Token.GetAttributeItem(kTypeAttr);
        if (TypeAttribute <> nil) and EqualIgnoringAsciiCase(TypeAttribute.Value, 'hidden') then
        begin
          FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
          Exit;
        end;
      end;
    kFormTag:
      begin
        LIsParsingTemplateContents := IsParsingTemplateContents;
        if FTree.IsFormElementPointerNonNull and not LIsParsingTemplateContents then Exit;
        FTree.InsertHTMLFormElement(Token, True, LIsParsingTemplateContents);
        OpenElements.Pop;
        Exit;
      end;
    kTemplateTag:
      begin
        ProcessTemplateStartTag(Token);
        Exit;
      end;
  end;
  { All that does not belong into a table goes before it, to what the standard calls the foster parent. }
  WasRedirecting := FTree.RedirectAttachToFosterParent;
  FTree.RedirectAttachToFosterParent := True;
  ProcessStartTagForInBody(Token);
  FTree.RedirectAttachToFosterParent := WasRedirecting;
end;

{ Each mode either deals with the tag itself, or puts in what is missing, changes the mode, and gives the tag to that
  one. }
{ Nearly all tags of a page are in its body. The long procedures have to prepare and clean up all the variables that any of
  their cases needs, so what is most common is done here, and gives the same as there. }
function THTMLTreeBuilder.ProcessPlainStartTag(Token: PAtomicHTMLToken): Boolean;
begin
  Result := True;
  case Token.HTMLTag of
    kArticleTag, kAsideTag, kBlockquoteTag, kDivTag, kDlTag, kFieldsetTag, kFigcaptionTag, kFigureTag, kFooterTag,
    kHeaderTag, kMainTag, kMenuTag, kNavTag, kOlTag, kPTag, kSectionTag, kUlTag:
      begin
        ProcessFakePEndTagIfPInButtonScope;
        FTree.InsertHTMLElement(Token);
      end;
    kLiTag: ProcessCloseWhenNestedTag(Token, [kLiTag]);
    kBTag, kCodeTag, kEmTag, kITag, kSmallTag, kStrongTag, kUTag:
      begin
        FTree.ReconstructTheActiveFormattingElements;
        FTree.InsertFormattingElement(Token);
      end;
    kLabelTag, kSpanTag:
      begin
        FTree.ReconstructTheActiveFormattingElements;
        FTree.Flush;
        FTree.InsertHTMLElement(Token);
      end;
  else
    Result := False;
  end;
end;

procedure THTMLTreeBuilder.ProcessStartTag(Token: PAtomicHTMLToken);
begin
  if FInsertionMode <> kInBodyMode then ProcessStartTagInMode(Token)
  else if not ProcessPlainStartTag(Token) then ProcessStartTagForInBody(Token);
end;

procedure THTMLTreeBuilder.ProcessStartTagInMode(Token: PAtomicHTMLToken);
var Tag: THTMLTag; InsertionMode: TInsertionMode;
begin
  Tag := Token.HTMLTag;
  case FInsertionMode of
    kInitialMode:
      begin
        DefaultForInitial;
        ProcessStartTag(Token);
      end;
    kBeforeHTMLMode:
      begin
        if Tag = kHTMLTag then
        begin
          FTree.InsertHTMLHtmlStartTagBeforeHTML(Token);
          FInsertionMode := kBeforeHeadMode;
          Exit;
        end;
        DefaultForBeforeHTML;
        ProcessStartTag(Token);
      end;
    kBeforeHeadMode:
      begin
        if Tag = kHTMLTag then
        begin
          ProcessHtmlStartTagForInBody(Token);
          Exit;
        end;
        if Tag = kHeadTag then
        begin
          FTree.InsertHTMLHeadElement(Token);
          FInsertionMode := kInHeadMode;
          Exit;
        end;
        DefaultForBeforeHead;
        ProcessStartTag(Token);
      end;
    kInHeadMode:
      begin
        if ProcessStartTagForInHead(Token) then Exit;
        DefaultForInHead;
        ProcessStartTag(Token);
      end;
    kAfterHeadMode:
      begin
        case Tag of
          kHTMLTag:
            begin
              ProcessHtmlStartTagForInBody(Token);
              Exit;
            end;
          kBodyTag:
            begin
              FFramesetOk := False;
              FTree.InsertHTMLBodyElement(Token);
              FInsertionMode := kInBodyMode;
              Exit;
            end;
          kFramesetTag:
            begin
              FTree.InsertHTMLElement(Token);
              FInsertionMode := kInFramesetMode;
              Exit;
            end;
          kBaseTag, kBasefontTag, kBgsoundTag, kLinkTag, kMetaTag, kNoframesTag, kScriptTag, kStyleTag,
          kTemplateTag, kTitleTag:
            begin
              OpenElements.PushHTMLHeadElement(FTree.HeadStackItem);
              ProcessStartTagForInHead(Token);
              OpenElements.RemoveHTMLHeadElement(FTree.Head);
              Exit;
            end;
          kHeadTag: Exit;
        end;
        DefaultForAfterHead;
        ProcessStartTag(Token);
      end;
    kInBodyMode: ProcessStartTagForInBody(Token);
    kInTableMode: ProcessStartTagForInTable(Token);
    kInCaptionMode:
      begin
        case Tag of
          kCaptionTag, kColTag, kColgroupTag, kTbodyTag, kTfootTag, kTheadTag, kThTag, kTdTag, kTrTag:
            begin
              if not ProcessCaptionEndTagForInCaption then Exit;
              ProcessStartTag(Token);
              Exit;
            end;
        end;
        ProcessStartTagForInBody(Token);
      end;
    kInColumnGroupMode:
      begin
        case Tag of
          kHTMLTag:
            begin
              ProcessHtmlStartTagForInBody(Token);
              Exit;
            end;
          kColTag:
            begin
              FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
              Exit;
            end;
          kTemplateTag:
            begin
              ProcessTemplateStartTag(Token);
              Exit;
            end;
        end;
        if not ProcessColgroupEndTagForInColumnGroup then Exit;
        ProcessStartTag(Token);
      end;
    kInTableBodyMode:
      begin
        case Tag of
          kTrTag:
            begin
              OpenElements.PopUntilTableBodyScopeMarker;
              FTree.InsertHTMLElement(Token);
              FInsertionMode := kInRowMode;
              Exit;
            end;
          kThTag, kTdTag:
            begin
              ProcessFakeStartTag(kTrTag);
              ProcessStartTag(Token);
              Exit;
            end;
          kCaptionTag, kColTag, kColgroupTag, kTbodyTag, kTfootTag, kTheadTag:
            begin
              if not OpenElements.InTableScope(kTbodyTag) and
                 not OpenElements.InTableScope(kTheadTag) and
                   not OpenElements.InTableScope(kTfootTag) then
                Exit;
              OpenElements.PopUntilTableBodyScopeMarker;
              ProcessFakeEndTag(FTree.CurrentStackItem);
              ProcessStartTag(Token);
              Exit;
            end;
        end;
        ProcessStartTagForInTable(Token);
      end;
    kInRowMode:
      begin
        case Tag of
          kThTag, kTdTag:
            begin
              OpenElements.PopUntilTableRowScopeMarker;
              FTree.InsertHTMLElement(Token);
              FInsertionMode := kInCellMode;
              FTree.ActiveFormattingElements.AppendMarker;
              Exit;
            end;
          kTrTag, kCaptionTag, kColTag, kColgroupTag, kTbodyTag, kTfootTag, kTheadTag:
            begin
              if not ProcessTrEndTagForInRow then Exit;
              ProcessStartTag(Token);
              Exit;
            end;
        end;
        ProcessStartTagForInTable(Token);
      end;
    kInCellMode:
      begin
        case Tag of
          kCaptionTag, kColTag, kColgroupTag, kThTag, kTdTag, kTrTag, kTbodyTag, kTfootTag, kTheadTag:
            begin
              if not OpenElements.InTableScope(kTdTag) and not OpenElements.InTableScope(kThTag) then
                 Exit;
              CloseTheCell;
              ProcessStartTag(Token);
              Exit;
            end;
        end;
        ProcessStartTagForInBody(Token);
      end;
    kAfterBodyMode, kAfterAfterBodyMode:
      begin
        if Tag = kHTMLTag then
        begin
          ProcessHtmlStartTagForInBody(Token);
          Exit;
        end;
        FInsertionMode := kInBodyMode;
        ProcessStartTag(Token);
      end;
    kInHeadNoscriptMode:
      begin
        case Tag of
          kHTMLTag:
            begin
              ProcessHtmlStartTagForInBody(Token);
              Exit;
            end;
          kBasefontTag, kBgsoundTag, kLinkTag, kMetaTag, kNoframesTag, kStyleTag:
            begin
              ProcessStartTagForInHead(Token);
              Exit;
            end;
          kNoscriptTag: Exit;
        end;
        DefaultForInHeadNoscript;
        ProcessToken(Token);
      end;
    kInFramesetMode:
      case Tag of
        kHTMLTag:
          begin
            ProcessHtmlStartTagForInBody(Token);
            Exit;
          end;
        kFramesetTag:
          begin
            FTree.InsertHTMLElement(Token);
            Exit;
          end;
        kFrameTag:
          begin
            FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
            Exit;
          end;
        kNoframesTag:
          begin
            ProcessStartTagForInHead(Token);
            Exit;
          end;
      end;
    kAfterFramesetMode, kAfterAfterFramesetMode:
      begin
        if Tag = kHTMLTag then
        begin
          ProcessHtmlStartTagForInBody(Token);
          Exit;
        end;
        if Tag = kNoframesTag then
        begin
          ProcessStartTagForInHead(Token);
          Exit;
        end;
      end;
    kInTableTextMode:
      begin
        DefaultForInTableText;
        ProcessStartTag(Token);
      end;
    kTextMode: ;
    kTemplateContentsMode:
      begin
        case Tag of
          kTemplateTag:
            begin
              ProcessTemplateStartTag(Token);
              Exit;
            end;
          kLinkTag, kScriptTag, kStyleTag, kMetaTag:
            begin
              ProcessStartTagForInHead(Token);
              Exit;
            end;
        end;
        InsertionMode := kTemplateContentsMode;
        case Tag of
          kColTag: InsertionMode := kInColumnGroupMode;
          kCaptionTag, kColgroupTag, kTbodyTag, kTfootTag, kTheadTag: InsertionMode := kInTableMode;
          kTrTag: InsertionMode := kInTableBodyMode;
          kThTag, kTdTag: InsertionMode := kInRowMode;
        else
          InsertionMode := kInBodyMode;
        end;
        FTemplateInsertionModes.Back := InsertionMode;
        FInsertionMode := InsertionMode;
        ProcessStartTag(Token);
      end;
  end;
end;

{ A second <html> only gives the first one the attributes that it does not have yet. }
procedure THTMLTreeBuilder.ProcessHtmlStartTagForInBody(Token: PAtomicHTMLToken);
begin
  if OpenElements.HasTemplateInHTMLScope then Exit;
  FTree.InsertHTMLHtmlStartTagInBody(Token);
end;

function THTMLTreeBuilder.ProcessBodyEndTagForInBody(Token: PAtomicHTMLToken): Boolean;
begin
  if not OpenElements.InScope(kBodyTag) then Exit(False);
  FInsertionMode := kAfterBodyMode;
  Result := True;
end;

{ Looks outwards for the element to be closed, but not further than the next block. If it is not there, the tag is
  dropped. }
procedure THTMLTreeBuilder.ProcessAnyOtherEndTagForInBody(Token: PAtomicHTMLToken);
var Item: THTMLStackItem;
begin
  Item := OpenElements.TopStackItem;
  while True do
  begin
    if Item.MatchesHTMLTag(Token.TokenName) then
    begin
      FTree.GenerateImpliedEndTagsWithExclusion(Token.TokenName);
      OpenElements.PopUntilPopped(Item.GetElement);
      Exit;
    end;
    if Item.IsSpecialNode then Exit;
    Item := Item.NextItemInStack;
  end;
end;

{ Finds the mode from the elements that are open. It is needed after a table or template, and for innerHTML. }
procedure THTMLTreeBuilder.ResetInsertionModeAppropriately;
var Last: Boolean; Item: THTMLStackItem; Tag: THTMLTag;
begin
  Last := False;
  Item := OpenElements.TopStackItem;
  while True do
  begin
    if Item.GetNode = OpenElements.RootNode then
    begin
      Last := True;
      if IsParsingFragment then Item := FContextElementStackItem;
    end;
    Tag := Item.GetHTMLTag;
    if Item.IsHTMLNamespace then
      case Tag of
        kTemplateTag:
          begin
            FInsertionMode := FTemplateInsertionModes.Back;
            Exit;
          end;
        kTdTag, kThTag:
          begin
            FInsertionMode := kInCellMode;
            Exit;
          end;
        kTrTag:
          begin
            FInsertionMode := kInRowMode;
            Exit;
          end;
        kTbodyTag, kTheadTag, kTfootTag:
          begin
            FInsertionMode := kInTableBodyMode;
            Exit;
          end;
        kCaptionTag:
          begin
            FInsertionMode := kInCaptionMode;
            Exit;
          end;
        kColgroupTag:
          begin
            FInsertionMode := kInColumnGroupMode;
            Exit;
          end;
        kTableTag:
          begin
            FInsertionMode := kInTableMode;
            Exit;
          end;
        kHeadTag:
          begin
            if (not IsParsingFragment) or (FContextElementStackItem.GetElement <> Item.GetNode) then
            begin
              FInsertionMode := kInHeadMode;
              Exit;
            end;
            FInsertionMode := kInBodyMode;
            Exit;
          end;
        kBodyTag:
          begin
            FInsertionMode := kInBodyMode;
            Exit;
          end;
        kFramesetTag:
          begin
            FInsertionMode := kInFramesetMode;
            Exit;
          end;
        kHTMLTag:
          begin
            if FTree.HeadStackItem <> nil then
            begin
              FInsertionMode := kAfterHeadMode;
              Exit;
            end;
            FInsertionMode := kBeforeHeadMode;
            Exit;
          end;
      end;
    if Last then
    begin
      FInsertionMode := kInBodyMode;
      Exit;
    end;
    Item := Item.NextItemInStack;
  end;
end;

{ In the three that follow, the end of something further outside closes all that is within it first. }
procedure THTMLTreeBuilder.ProcessEndTagForInTableBody(Token: PAtomicHTMLToken);
var Tag: THTMLTag;
begin
  Tag := Token.HTMLTag;
  case Tag of
    kTbodyTag, kTfootTag, kTheadTag:
      begin
        if not OpenElements.InTableScope(Tag) then Exit;
        OpenElements.PopUntilTableBodyScopeMarker;
        OpenElements.Pop;
        FInsertionMode := kInTableMode;
        Exit;
      end;
    kTableTag:
      begin
        if not OpenElements.InTableScope(kTbodyTag) and not OpenElements.InTableScope(kTheadTag) and
           not OpenElements.InTableScope(kTfootTag) then
          Exit;
        OpenElements.PopUntilTableBodyScopeMarker;
        ProcessFakeEndTag(FTree.CurrentStackItem);
        ProcessEndTag(Token);
        Exit;
      end;
    kBodyTag, kCaptionTag, kColTag, kColgroupTag, kHTMLTag, kThTag, kTdTag, kTrTag: Exit;
  end;
  ProcessEndTagForInTable(Token);
end;

procedure THTMLTreeBuilder.ProcessEndTagForInRow(Token: PAtomicHTMLToken);
var Tag: THTMLTag;
begin
  Tag := Token.HTMLTag;
  case Tag of
    kTrTag:
      begin
        ProcessTrEndTagForInRow;
        Exit;
      end;
    kTableTag:
      begin
        if not ProcessTrEndTagForInRow then Exit;
        ProcessEndTag(Token);
        Exit;
      end;
    kTbodyTag, kTfootTag, kTheadTag:
      begin
        if not OpenElements.InTableScope(Tag) then Exit;
        ProcessFakeEndTag(kTrTag);
        ProcessEndTag(Token);
        Exit;
      end;
    kBodyTag, kCaptionTag, kColTag, kColgroupTag, kHTMLTag, kThTag, kTdTag: Exit;
  end;
  ProcessEndTagForInTable(Token);
end;

procedure THTMLTreeBuilder.ProcessEndTagForInCell(Token: PAtomicHTMLToken);
var Tag: THTMLTag;
begin
  Tag := Token.HTMLTag;
  case Tag of
    kThTag, kTdTag:
      begin
        if not OpenElements.InTableScope(Tag) then Exit;
        FTree.GenerateImpliedEndTags;
        OpenElements.PopUntilPopped(Tag);
        FTree.ActiveFormattingElements.ClearToLastMarker;
        FInsertionMode := kInRowMode;
        Exit;
      end;
    kBodyTag, kCaptionTag, kColTag, kColgroupTag, kHTMLTag: Exit;
    kTableTag, kTrTag, kTbodyTag, kTfootTag, kTheadTag:
      begin
        if not OpenElements.InTableScope(Tag) then Exit;
        CloseTheCell;
        ProcessEndTag(Token);
        Exit;
      end;
  end;
  ProcessEndTagForInBody(Token);
end;

{ Three groups: blocks, which need one of their name to be open; elements that format text, which go to the adoption
  agency; and all others. }
procedure THTMLTreeBuilder.ProcessEndTagForInBody(Token: PAtomicHTMLToken);
var Tag: THTMLTag; EndBody: TAtomicHTMLToken; Node: TElement;
begin
  Tag := Token.HTMLTag;
  case Tag of
    kBodyTag:
      begin
        ProcessBodyEndTagForInBody(Token);
        Exit;
      end;
    kHTMLTag:
      begin
        EndBody := TAtomicHTMLToken.Create(kEndTag, kBodyTag);
        if ProcessBodyEndTagForInBody(@EndBody) then ProcessEndTag(Token);
        Exit;
      end;
    kAddressTag, kArticleTag, kAsideTag, kBlockquoteTag, kButtonTag, kCenterTag, kDetailsTag,
    kDialogTag, kDirTag, kDivTag, kDlTag, kFieldsetTag, kFigcaptionTag, kFigureTag, kFooterTag,
    kHeaderTag, kHgroupTag, kListingTag, kMainTag, kMenuTag, kNavTag, kOlTag, kPreTag, kSearchTag,
    kSectionTag, kSummaryTag, kSelectTag, kUlTag:
      begin
        if not OpenElements.InScope(Tag) then Exit;
        FTree.GenerateImpliedEndTags;
        OpenElements.PopUntilPopped(Tag);
        Exit;
      end;
    kFormTag:
      if not IsParsingTemplateContents then
      begin
        Node := FTree.TakeForm;
        if (Node = nil) or not OpenElements.InScope(Node) then Exit;
        FTree.GenerateImpliedEndTags;
        OpenElements.Remove(Node);
      end;
    kPTag:
      begin
        if not OpenElements.InButtonScope(Tag) then
        begin
          ProcessFakeStartTag(kPTag);
          ProcessEndTag(Token);
          Exit;
        end;
        FTree.GenerateImpliedEndTagsWithExclusion(Token.TokenName);
        OpenElements.PopUntilPopped(Tag);
        Exit;
      end;
    kLiTag:
      begin
        if not OpenElements.InListItemScope(Tag) then Exit;
        FTree.GenerateImpliedEndTagsWithExclusion(Token.TokenName);
        OpenElements.PopUntilPopped(Tag);
        Exit;
      end;
    kDdTag, kDtTag:
      begin
        if not OpenElements.InScope(Tag) then Exit;
        FTree.GenerateImpliedEndTagsWithExclusion(Token.TokenName);
        OpenElements.PopUntilPopped(Tag);
        Exit;
      end;
    kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag, kH6Tag:
      begin
        if not OpenElements.HasNumberedHeaderElementInScope then Exit;
        FTree.GenerateImpliedEndTags;
        OpenElements.PopUntilNumberedHeaderElementPopped;
        Exit;
      end;
    kATag, kNobrTag, kBTag, kBigTag, kCodeTag, kEmTag, kFontTag, kITag, kSTag, kSmallTag, kStrikeTag,
    kStrongTag, kTtTag, kUTag:
      begin
        CallTheAdoptionAgency(Token);
        Exit;
      end;
    kAppletTag, kMarqueeTag, kObjectTag:
      begin
        if not OpenElements.InScope(Tag) then Exit;
        FTree.GenerateImpliedEndTags;
        OpenElements.PopUntilPopped(Tag);
        FTree.ActiveFormattingElements.ClearToLastMarker;
        Exit;
      end;
    kBrTag:
      begin
        ProcessFakeStartTag(kBrTag);
        Exit;
      end;
    kTemplateTag:
      begin
        ProcessTemplateEndTag(Token);
        Exit;
      end;
  end;
  ProcessAnyOtherEndTagForInBody(Token);
end;

function THTMLTreeBuilder.ProcessCaptionEndTagForInCaption: Boolean;
begin
  if not OpenElements.InTableScope(kCaptionTag) then Exit(False);
  FTree.GenerateImpliedEndTags;
  OpenElements.PopUntilPopped(kCaptionTag);
  FTree.ActiveFormattingElements.ClearToLastMarker;
  FInsertionMode := kInTableMode;
  Result := True;
end;

function THTMLTreeBuilder.ProcessTrEndTagForInRow: Boolean;
begin
  if not OpenElements.InTableScope(kTrTag) then Exit(False);
  OpenElements.PopUntilTableRowScopeMarker;
  OpenElements.Pop;
  FInsertionMode := kInTableBodyMode;
  Result := True;
end;

{ False if no table is open, as it may be with innerHTML. }
function THTMLTreeBuilder.ProcessTableEndTagForInTable: Boolean;
begin
  if not OpenElements.InTableScope(kTableTag) then Exit(False);
  OpenElements.PopUntilPopped(kTableTag);
  ResetInsertionModeAppropriately;
  Result := True;
end;

procedure THTMLTreeBuilder.ProcessEndTagForInTable(Token: PAtomicHTMLToken);
var WasRedirecting: Boolean;
begin
  case Token.HTMLTag of
    kTableTag:
      begin
        ProcessTableEndTagForInTable;
        Exit;
      end;
    kBodyTag, kCaptionTag, kColTag, kColgroupTag, kHTMLTag, kTbodyTag, kTfootTag, kTheadTag, kThTag,
    kTdTag, kTrTag: Exit;
  end;
  WasRedirecting := FTree.RedirectAttachToFosterParent;
  FTree.RedirectAttachToFosterParent := True;
  ProcessEndTagForInBody(Token);
  FTree.RedirectAttachToFosterParent := WasRedirecting;
end;

{ The counterpart of ProcessStartTag, with the same modes. }
{ the same for end tags }
function THTMLTreeBuilder.ProcessPlainEndTag(Token: PAtomicHTMLToken): Boolean;
var
  Tag: THTMLTag;
begin
  Tag := Token.HTMLTag;
  Result := True;
  case Tag of
    kArticleTag, kAsideTag, kBlockquoteTag, kButtonTag, kDivTag, kDlTag, kFieldsetTag, kFigcaptionTag, kFigureTag,
    kFooterTag, kHeaderTag, kMainTag, kMenuTag, kNavTag, kOlTag, kSectionTag, kUlTag:
      if OpenElements.InScope(Tag) then
      begin
        FTree.GenerateImpliedEndTags;
        OpenElements.PopUntilPopped(Tag);
      end;
    kLiTag:
      if OpenElements.InListItemScope(Tag) then
      begin
        FTree.GenerateImpliedEndTagsWithExclusion(Token.TokenName);
        OpenElements.PopUntilPopped(Tag);
      end;
  else
    Result := False;
  end;
end;

procedure THTMLTreeBuilder.ProcessEndTag(Token: PAtomicHTMLToken);
begin
  if FInsertionMode <> kInBodyMode then ProcessEndTagInMode(Token)
  else if not ProcessPlainEndTag(Token) then ProcessEndTagForInBody(Token);
end;

procedure THTMLTreeBuilder.ProcessEndTagInMode(Token: PAtomicHTMLToken);
var Tag: THTMLTag; IgnoreFramesetForFragmentParsing: Boolean;
begin
  Tag := Token.HTMLTag;
  case FInsertionMode of
    kInitialMode:
      begin
        DefaultForInitial;
        ProcessEndTag(Token);
      end;
    kBeforeHTMLMode:
      begin
        if not (Tag in [kHeadTag, kBodyTag, kHTMLTag, kBrTag]) then Exit;
        DefaultForBeforeHTML;
        ProcessEndTag(Token);
      end;
    kBeforeHeadMode:
      begin
        if not (Tag in [kHeadTag, kBodyTag, kHTMLTag, kBrTag]) then Exit;
        DefaultForBeforeHead;
        ProcessEndTag(Token);
      end;
    kInHeadMode:
      begin
        case Tag of
          kTemplateTag:
            begin
              ProcessTemplateEndTag(Token);
              Exit;
            end;
          kHeadTag:
            begin
              OpenElements.PopHTMLHeadElement;
              FInsertionMode := kAfterHeadMode;
              Exit;
            end;
          kBodyTag, kHTMLTag, kBrTag: ;
        else
          Exit;
        end;
        DefaultForInHead;
        ProcessEndTag(Token);
      end;
    kAfterHeadMode:
      begin
        if not (Tag in [kBodyTag, kHTMLTag, kBrTag]) then Exit;
        DefaultForAfterHead;
        ProcessEndTag(Token);
      end;
    kInBodyMode: ProcessEndTagForInBody(Token);
    kInTableMode: ProcessEndTagForInTable(Token);
    kInCaptionMode:
      begin
        case Tag of
          kCaptionTag:
            begin
              ProcessCaptionEndTagForInCaption;
              Exit;
            end;
          kTableTag:
            begin
              if not ProcessCaptionEndTagForInCaption then Exit;
              ProcessEndTag(Token);
              Exit;
            end;
          kBodyTag, kColTag, kColgroupTag, kHTMLTag, kTbodyTag, kTfootTag, kTheadTag, kThTag, kTdTag, kTrTag:
            Exit;
        end;
        ProcessEndTagForInBody(Token);
      end;
    kInColumnGroupMode:
      begin
        case Tag of
          kColgroupTag:
            begin
              ProcessColgroupEndTagForInColumnGroup;
              Exit;
            end;
          kColTag: Exit;
          kTemplateTag:
            begin
              ProcessTemplateEndTag(Token);
              Exit;
            end;
        end;
        if not ProcessColgroupEndTagForInColumnGroup then Exit;
        ProcessEndTag(Token);
      end;
    kInRowMode: ProcessEndTagForInRow(Token);
    kInCellMode: ProcessEndTagForInCell(Token);
    kInTableBodyMode: ProcessEndTagForInTableBody(Token);
    kAfterBodyMode:
      begin
        if Tag = kHTMLTag then
        begin
          if IsParsingFragment then Exit;
          FInsertionMode := kAfterAfterBodyMode;
          Exit;
        end;
        FInsertionMode := kInBodyMode;
        ProcessEndTag(Token);
      end;
    kAfterAfterBodyMode:
      begin
        FInsertionMode := kInBodyMode;
        ProcessEndTag(Token);
      end;
    kInHeadNoscriptMode:
      begin
        if Tag = kNoscriptTag then
        begin
          OpenElements.Pop;
          FInsertionMode := kInHeadMode;
          Exit;
        end;
        if Tag <> kBrTag then Exit;
        DefaultForInHeadNoscript;
        ProcessToken(Token);
      end;
    kTextMode:
      begin
        if (Tag = kScriptTag) and FTree.CurrentStackItem.MatchesHTMLTag(kScriptTag) then
        begin
          FTokenizer.State := kDataState;
          FScriptToProcess := FTree.CurrentElement;
        end;
        OpenElements.Pop;
        FInsertionMode := FOriginalInsertionMode;
      end;
    kInFramesetMode:
      if Tag = kFramesetTag then
      begin
        IgnoreFramesetForFragmentParsing := FTree.CurrentIsRootNode;
        IgnoreFramesetForFragmentParsing :=
          IgnoreFramesetForFragmentParsing or OpenElements.HasTemplateInHTMLScope;
        if IgnoreFramesetForFragmentParsing then Exit;
        OpenElements.Pop;
        if not IsParsingFragment and not FTree.CurrentStackItem.MatchesHTMLTag(kFramesetTag) then
          FInsertionMode := kAfterFramesetMode;
        Exit;
      end;
    kAfterFramesetMode: if Tag = kHTMLTag then FInsertionMode := kAfterAfterFramesetMode;
    kAfterAfterFramesetMode: ;
    kInTableTextMode:
      begin
        DefaultForInTableText;
        ProcessEndTag(Token);
      end;
    kTemplateContentsMode:
      if Tag = kTemplateTag then
      begin
        ProcessTemplateEndTag(Token);
        Exit;
      end;
  end;
end;

procedure THTMLTreeBuilder.ProcessComment(Token: PAtomicHTMLToken);
begin
  if (FInsertionMode = kInitialMode) or (FInsertionMode = kBeforeHTMLMode) or
     (FInsertionMode = kAfterAfterBodyMode) or (FInsertionMode = kAfterAfterFramesetMode) then
  begin
    FTree.InsertCommentOnDocument(Token);
    Exit;
  end;
  if FInsertionMode = kAfterBodyMode then
  begin
    FTree.InsertCommentOnHTMLHtmlElement(Token);
    Exit;
  end;
  if FInsertionMode = kInTableTextMode then
  begin
    DefaultForInTableText;
    ProcessComment(Token);
    Exit;
  end;
  FTree.InsertComment(Token);
end;

{ Next is where the rest of the text begins. False if there is none }
function SkipWhitespace(const Text: UnicodeString; var Next: SizeInt): Boolean;
begin
  while (Next <= Length(Text)) and IsHTMLSpace(Text[Next]) do Inc(Next);
  Result := Next <= Length(Text);
end;

{ Spaces before the head or between the parts of a table are treated differently from words, so the text is cut where
  the first word begins. }
procedure THTMLTreeBuilder.ProcessCharacterBuffer(const Text: UnicodeString);
var Next, I: SizeInt; WasRedirecting: Boolean; Mode: TInsertionMode; Spaces: UnicodeString;

  { puts the spaces at the front into the document. False if that was all }
  function TakeLeadingWhitespace: Boolean;
  var Start: SizeInt;
  begin
    Start := Next;
    Result := SkipWhitespace(Text, Next);
    if Next > Start then FTree.InsertTextNode(Copy(Text, Start, Next - Start));
  end;

begin
  Next := 1;
  if FShouldSkipLeadingNewline then
  begin
    FShouldSkipLeadingNewline := False;
    if (Text <> '') and (Text[1] = #10) then Inc(Next);
  end;
  while Next <= Length(Text) do
    case FInsertionMode of
      kInitialMode: if SkipWhitespace(Text, Next) then DefaultForInitial;
      kBeforeHTMLMode: if SkipWhitespace(Text, Next) then DefaultForBeforeHTML;
      kBeforeHeadMode: if SkipWhitespace(Text, Next) then DefaultForBeforeHead;
      kInHeadMode: if TakeLeadingWhitespace then DefaultForInHead;
      kAfterHeadMode: if TakeLeadingWhitespace then DefaultForAfterHead;
      kInHeadNoscriptMode: if TakeLeadingWhitespace then DefaultForInHeadNoscript;
      kInBodyMode, kInCaptionMode, kTemplateContentsMode, kInCellMode:
        begin
          ProcessCharacterBufferForInBody(Copy(Text, Next, Length(Text)));
          Exit;
        end;
      kInTableMode, kInTableBodyMode, kInRowMode:
        if FTree.CurrentStackItem.IsElementNode and FTree.CurrentStackItem.IsHTMLNamespace and
           (FTree.CurrentStackItem.GetHTMLTag in [kTableTag, kTbodyTag, kTfootTag, kTheadTag, kTrTag]) then
        begin
          FOriginalInsertionMode := FInsertionMode;
          FInsertionMode := kInTableTextMode;
        end
        else
        begin
          WasRedirecting := FTree.RedirectAttachToFosterParent;
          FTree.RedirectAttachToFosterParent := True;
          ProcessCharacterBufferForInBody(Copy(Text, Next, Length(Text)));
          FTree.RedirectAttachToFosterParent := WasRedirecting;
          Exit;
        end;
      kInTableTextMode:
        begin
          FPendingTableCharacters.Append(Copy(Text, Next, Length(Text)));
          Exit;
        end;
      kInColumnGroupMode:
        if TakeLeadingWhitespace and not ProcessColgroupEndTagForInColumnGroup then
          { what is no space is left out }
          while (Next <= Length(Text)) and not IsHTMLSpace(Text[Next]) do Inc(Next);
      kAfterBodyMode, kAfterAfterBodyMode:
        begin
          Mode := FInsertionMode;
          FInsertionMode := kInBodyMode;
          if not TakeLeadingWhitespace then FInsertionMode := Mode;
        end;
      kTextMode:
        begin
          FTree.InsertTextNode(Copy(Text, Next, Length(Text)));
          Exit;
        end;
      kInFramesetMode, kAfterFramesetMode, kAfterAfterFramesetMode:
        begin
          Spaces := '';
          for I := Next to Length(Text) do
            if IsHTMLSpace(Text[I]) then Spaces := Spaces + Text[I];
          if Spaces <> '' then
          begin
            if FInsertionMode = kAfterAfterFramesetMode then FTree.ReconstructTheActiveFormattingElements;
            FTree.InsertTextNode(Spaces);
          end;
          Exit;
        end;
    end;
end;

{ Elements that format text and were cut off by a block are opened again here, so that "<b><p>a</p>b" stays bold. }
procedure THTMLTreeBuilder.ProcessCharacterBufferForInBody(const Text: UnicodeString);
begin
  FTree.ReconstructTheActiveFormattingElements;
  FTree.InsertTextNode(Text);
  if FFramesetOk and not IsAllWhitespaceOrReplacementCharacters(Text) then FFramesetOk := False;
end;

{ Every page has a head and a body in the end, even an empty one. }
procedure THTMLTreeBuilder.ProcessEndOfFile(Token: PAtomicHTMLToken);
begin
  case FInsertionMode of
    kInitialMode:
      begin
        DefaultForInitial;
        ProcessEndOfFile(Token);
      end;
    kBeforeHTMLMode:
      begin
        DefaultForBeforeHTML;
        ProcessEndOfFile(Token);
      end;
    kBeforeHeadMode:
      begin
        DefaultForBeforeHead;
        ProcessEndOfFile(Token);
      end;
    kInHeadMode:
      begin
        DefaultForInHead;
        ProcessEndOfFile(Token);
      end;
    kAfterHeadMode:
      begin
        DefaultForAfterHead;
        ProcessEndOfFile(Token);
      end;
    kInBodyMode, kInCellMode, kInCaptionMode, kInRowMode:
      if not FTemplateInsertionModes.IsEmpty and ProcessEndOfFileForInTemplateContents(Token) then Exit;
    kAfterBodyMode, kAfterAfterBodyMode: ;
    kInHeadNoscriptMode:
      begin
        DefaultForInHeadNoscript;
        ProcessEndOfFile(Token);
        Exit;
      end;
    kAfterFramesetMode, kAfterAfterFramesetMode: ;
    kInColumnGroupMode:
      begin
        if FTree.CurrentIsRootNode then Exit;
        ProcessColgroupEndTagForInColumnGroup;
        if not FTemplateInsertionModes.IsEmpty and ProcessEndOfFileForInTemplateContents(Token) then Exit;
      end;
    kInFramesetMode, kInTableMode, kInTableBodyMode:
      if not FTemplateInsertionModes.IsEmpty and ProcessEndOfFileForInTemplateContents(Token) then Exit;
    kInTableTextMode:
      begin
        DefaultForInTableText;
        ProcessEndOfFile(Token);
        Exit;
      end;
    kTextMode:
      begin
        OpenElements.Pop;
        FInsertionMode := FOriginalInsertionMode;
        ProcessEndOfFile(Token);
        Exit;
      end;
    kTemplateContentsMode: if ProcessEndOfFileForInTemplateContents(Token) then Exit;
  end;
  FTree.ProcessEndOfFile;
end;

{ A page without a doctype is laid out as very old browsers did it: that is the quirks mode. }
procedure THTMLTreeBuilder.DefaultForInitial;
begin
  FTree.SetDefaultCompatibilityMode;
  FInsertionMode := kBeforeHTMLMode;
end;

{ This and the next ones do what a mode does with something that does not concern it: they act as if the tag for the
  next mode had come. }
procedure THTMLTreeBuilder.DefaultForBeforeHTML;
var StartHtml: TAtomicHTMLToken;
begin
  StartHtml := TAtomicHTMLToken.Create(kStartTag, kHTMLTag);
  FTree.InsertHTMLHtmlStartTagBeforeHTML(@StartHtml);
  FInsertionMode := kBeforeHeadMode;
end;

procedure THTMLTreeBuilder.DefaultForBeforeHead;
var StartHead: TAtomicHTMLToken;
begin
  StartHead := TAtomicHTMLToken.Create(kStartTag, kHeadTag);
  ProcessStartTag(@StartHead);
end;

procedure THTMLTreeBuilder.DefaultForInHead;
var EndHead: TAtomicHTMLToken;
begin
  EndHead := TAtomicHTMLToken.Create(kEndTag, kHeadTag);
  ProcessEndTag(@EndHead);
end;

procedure THTMLTreeBuilder.DefaultForInHeadNoscript;
var EndNoscript: TAtomicHTMLToken;
begin
  EndNoscript := TAtomicHTMLToken.Create(kEndTag, kNoscriptTag);
  ProcessEndTag(@EndNoscript);
end;

procedure THTMLTreeBuilder.DefaultForAfterHead;
var StartBody: TAtomicHTMLToken;
begin
  StartBody := TAtomicHTMLToken.Create(kStartTag, kBodyTag);
  ProcessStartTag(@StartBody);
  FFramesetOk := True;
end;

{ False for tags that do not belong there. They end the head. }
function THTMLTreeBuilder.ProcessStartTagForInHead(Token: PAtomicHTMLToken): Boolean;
begin
  case Token.HTMLTag of
    kHTMLTag:
      begin
        ProcessHtmlStartTagForInBody(Token);
        Exit(True);
      end;
    kBaseTag, kBasefontTag, kBgsoundTag, kLinkTag, kMetaTag:
      begin
        FTree.InsertSelfClosingHTMLElementDestroyingToken(Token);
        Exit(True);
      end;
    kTitleTag:
      begin
        ProcessGenericRCDATAStartTag(Token);
        Exit(True);
      end;
    kNoscriptTag:
      begin
        if FOptions.ScriptingFlag then
        begin
          ProcessGenericRawTextStartTag(Token);
          Exit(True);
        end;
        FTree.InsertHTMLElement(Token);
        FInsertionMode := kInHeadNoscriptMode;
        Exit(True);
      end;
    kNoframesTag, kStyleTag:
      begin
        ProcessGenericRawTextStartTag(Token);
        Exit(True);
      end;
    kScriptTag:
      begin
        ProcessScriptStartTag(Token);
        Exit(True);
      end;
    kTemplateTag:
      begin
        ProcessTemplateStartTag(Token);
        Exit(True);
      end;
    kHeadTag: Exit(True);
  else
    Exit(False);
  end;
end;

{ For <title> and <textarea>: no tags in there, but &amp; is still an ampersand. }
procedure THTMLTreeBuilder.ProcessGenericRCDATAStartTag(Token: PAtomicHTMLToken);
begin
  FTree.InsertHTMLElement(Token);
  FTokenizer.State := kRCDATAState;
  FOriginalInsertionMode := FInsertionMode;
  FInsertionMode := kTextMode;
end;

{ For <style> and others: neither tags nor character references. }
procedure THTMLTreeBuilder.ProcessGenericRawTextStartTag(Token: PAtomicHTMLToken);
begin
  FTree.InsertHTMLElement(Token);
  FTokenizer.State := kRAWTEXTState;
  FOriginalInsertionMode := FInsertionMode;
  FInsertionMode := kTextMode;
end;

{ The tokenizer has a mode of its own for scripts, because of the comments that pages used to put around them. }
procedure THTMLTreeBuilder.ProcessScriptStartTag(Token: PAtomicHTMLToken);
begin
  FTree.InsertScriptElement(Token);
  FTokenizer.State := kScriptDataState;
  FOriginalInsertionMode := FInsertionMode;
  FInsertionMode := kTextMode;
end;

{ Is this within SVG or MathML, and not in one of the places in there that hold HTML again, such as a <foreignObject>? }
function THTMLTreeBuilder.ShouldProcessTokenInForeignContent(Token: PAtomicHTMLToken): Boolean;
var AdjustedCurrentNode: THTMLStackItem;
begin
  if FTree.IsEmpty then Exit(False);
  AdjustedCurrentNode := AdjustedCurrentStackItem;
  if AdjustedCurrentNode.IsInHTMLNamespace then Exit(False);
  if THTMLElementStack.IsMathMLTextIntegrationPoint(AdjustedCurrentNode) then
  begin
    if (Token.TokenType = kStartTag) and (Token.Name <> TQualifiedName(kMathMLMglyphTag).LocalName) and
       (Token.Name <> TQualifiedName(kMathMLMalignmarkTag).LocalName) then
      Exit(False);
    if Token.TokenType = kCharacter then Exit(False);
  end;
  if AdjustedCurrentNode.HasTagName(kMathMLAnnotationXmlTag) and (Token.TokenType = kStartTag) and
     (Token.Name = TQualifiedName(kSVGSVGTag).LocalName) then
    Exit(False);
  if THTMLElementStack.IsHTMLIntegrationPoint(AdjustedCurrentNode) then
  begin
    if Token.TokenType = kStartTag then Exit(False);
    if Token.TokenType = kCharacter then Exit(False);
  end;
  if Token.TokenType = kEndOfFile then Exit(False);
  Result := True;
end;

{ A tag such as <div> or <p> ends all SVG and MathML around it, since somebody has probably forgotten to close it. }
procedure THTMLTreeBuilder.ProcessTokenInForeignContent(Token: PAtomicHTMLToken);
var
  Characters: UnicodeString; AdjustedCurrentNode, Item: THTMLStackItem; Tag: THTMLTag;
  CurrentNamespace: TAtomicString; FakeToken: TAtomicHTMLToken;
begin
  if Token.TokenType = kCharacter then
  begin
    Characters := Token.Data;
    FTree.InsertTextNode(Characters);
    if FFramesetOk and not IsAllWhitespaceOrReplacementCharacters(Characters) then FFramesetOk := False;
    Exit;
  end;
  FTree.Flush;
  AdjustedCurrentNode := AdjustedCurrentStackItem;
  case Token.TokenType of
    kUninitialized: ;
    kDOCTYPE: ;
    kProcessingInstruction: FTree.InsertProcessingInstruction(Token);
    kStartTag:
      begin
        Tag := Token.HTMLTag;
        case Tag of
          kFontTag:
            if (Token.GetAttributeItem(kColorAttr) <> nil) or (Token.GetAttributeItem(kFaceAttr) <> nil) or
               (Token.GetAttributeItem(kSizeAttr) <> nil) then
            begin
              OpenElements.PopUntilForeignContentScopeMarker;
              ProcessStartTag(Token);
              Exit;
            end;
          kBTag, kBigTag, kBlockquoteTag, kBodyTag, kBrTag, kCenterTag, kCodeTag, kDdTag, kDivTag, kDlTag,
          kDtTag, kEmTag, kEmbedTag, kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag, kH6Tag, kHeadTag, kHrTag, kITag,
          kImgTag, kLiTag, kListingTag, kMenuTag, kMetaTag, kNobrTag, kOlTag, kPTag, kPreTag, kRubyTag, kSTag,
          kSmallTag, kSpanTag, kStrongTag, kStrikeTag, kSubTag, kSupTag, kTableTag, kTtTag, kUTag, kUlTag,
          kVarTag:
            begin
              OpenElements.PopUntilForeignContentScopeMarker;
              ProcessStartTag(Token);
              Exit;
            end;
        end;
        CurrentNamespace := AdjustedCurrentNode.NamespaceURI;
        if CurrentNamespace = kMathMLNamespaceURI then AdjustMathMLAttributes(Token);
        if CurrentNamespace = kSVGNamespaceURI then
        begin
          AdjustSVGTagNameCase(Token);
          AdjustSVGAttributes(Token);
        end;
        AdjustForeignAttributes(Token);
        if (Tag = kScriptTag) and Token.SelfClosing and (CurrentNamespace = kSVGNamespaceURI) then
        begin
          Token.SelfClosing := False;
          FTree.InsertForeignElement(Token, CurrentNamespace);
          FakeToken := TAtomicHTMLToken.Create(kEndTag, kScriptTag);
          ProcessTokenInForeignContent(@FakeToken);
          Exit;
        end;
        FTree.InsertForeignElement(Token, CurrentNamespace);
      end;
    kEndTag:
      begin
        if AdjustedCurrentNode.NamespaceURI = kSVGNamespaceURI then AdjustSVGTagNameCase(Token);
        if (Token.Name = TQualifiedName(kSVGScriptTag).LocalName) and
          FTree.CurrentStackItem.HasTagName(kSVGScriptTag) then
        begin
          FScriptToProcess := FTree.CurrentElement;
          OpenElements.Pop;
          Exit;
        end;
        Tag := Token.HTMLTag;
        if (Tag = kBrTag) or (Tag = kPTag) then
        begin
          OpenElements.PopUntilForeignContentScopeMarker;
          ProcessEndTag(Token);
          Exit;
        end;
        if not FTree.CurrentStackItem.IsInHTMLNamespace then
        begin
          Item := OpenElements.TopStackItem;
          while True do
          begin
            if Item.HasLocalName(Token.Name) then
            begin
              OpenElements.PopUntilPopped(Item.GetElement);
              Exit;
            end;
            Item := Item.NextItemInStack;
            if Item.IsInHTMLNamespace then Break;
          end;
        end;
        ProcessEndTag(Token);
      end;
    kComment: FTree.InsertComment(Token);
    kCharacter, kEndOfFile: ;
  end;
end;

procedure THTMLTreeBuilder.Finished;
begin
  if IsParsingFragment then Exit;
  FTree.FinishedParsing;
end;

initialization
  MakeNameMaps;
end.
