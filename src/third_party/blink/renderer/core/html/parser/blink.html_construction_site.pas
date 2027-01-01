{ blink.html_construction_site - puts what the tree builder makes of a page into
  the document. Ported from core/html/parser/html_construction_site.h, .cc of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2010 Google, Inc., 2011, 2014
  Apple Inc.; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt.

  What is different here:

  - No templates that patch other elements, and no sanitizer yet.
  - It is an object of the heap, and not a part of the tree builder. }
unit blink.html_construction_site;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.vector, blink.atomic_string, blink.literal_buffer, blink.qualified_name, blink.attribute,
  blink.dom, blink.atomic_html_token, blink.html_element_stack;

const
  { deeper than this, elements become siblings }
  kMaximumHTMLParserDOMTreeDepth = 512;

type
  TConstructionOperation = (kInsert, kInsertText, kInsertAlreadyParsedChild, kReparent, kTakeAllChildren);

  { what is done to the document, once there is nothing else in the way }
  TConstructionTask = record
    Operation: TConstructionOperation;
    Parent: TContainerNode;
    { nil for the end }
    NextChild: TNode;
    { for kTakeAllChildren the one that they are taken from }
    Child: TNode;
    SelfClosing: Boolean;
  end;

  TInsertionLocation = record
    Parent: TContainerNode;
    NextChild: TNode;
  end;

  { text that comes in pieces }
  TPendingText = record
    Parent: TContainerNode;
    NextChild: TNode;
    Text: TLiteralBuffer;
    function IsEmpty: Boolean;
    procedure Discard;
  end;

  THTMLConstructionSite = class(TGarbageCollected)
  private
    FDocument: TDocument;
    { the document, or the fragment that is read into }
    FAttachmentRoot: TContainerNode;
    FHead: THTMLStackItem;
    FForm: TElement;
    FOpenElements: THTMLElementStack;
    FActiveFormattingElements: THTMLFormattingElementList;
    FTaskQueue: TVector<TConstructionTask>;
    FPendingText: TPendingText;
    FIsParsingFragment: Boolean;
    { "foster parenting": what may not be in a table goes before it }
    FRedirectAttachToFosterParent: Boolean;
    FInQuirksMode: Boolean;
  public
    procedure ExecuteTask(var Task: TConstructionTask);
    procedure ExecuteQueuedTasks;
    procedure QueueTask(const Task: TConstructionTask; ShouldFlushPendingText: Boolean);
    procedure FlushPendingText;
    procedure AttachLater(const Location: TInsertionLocation; Child: TNode; SelfClosing: Boolean = False); overload;
    procedure AttachLater(Parent: TContainerNode; Child: TNode); overload;
    constructor Create(Document: TDocument; FragmentTarget: TContainerNode; ContextElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function TakeForm: TElement;
    procedure ProcessEndOfFile;
    procedure SetAttributes(Element: TElement; Token: PAtomicHTMLToken);
    procedure InsertHTMLHtmlStartTagBeforeHTML(Token: PAtomicHTMLToken);
    procedure InsertHTMLBodyStartTagInBody(Token: PAtomicHTMLToken);
    procedure InsertDoctype(Token: PAtomicHTMLToken);
    procedure SetCompatibilityModeFromDoctype(Tag: THTMLTag; const PublicId, SystemId: UnicodeString);
    { Mode is that of the shadow tree that it declares, or nothing }
    procedure InsertHTMLTemplateElement(Token: PAtomicHTMLToken; const Mode: UnicodeString);
    procedure InsertScriptElement(Token: PAtomicHTMLToken);
    function CurrentInsertionLocation: TInsertionLocation;
    procedure InsertTextNode(const Text: UnicodeString);
    function OwnerDocumentForCurrentNode: TDocument;
    function CreateElement(Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString): TElement;
    procedure MergeAttributesFromTokenIntoElement(Token: PAtomicHTMLToken; Element: TElement);
    procedure InsertHTMLHtmlStartTagInBody(Token: PAtomicHTMLToken);
    procedure SetDefaultCompatibilityMode;
    procedure SetCompatibilityMode(const Mode: TCompatibilityMode);
    procedure FinishedParsing;
    procedure InsertProcessingInstruction(Token: PAtomicHTMLToken);
    procedure InsertProcessingInstructionOnDocument(Token: PAtomicHTMLToken);
    procedure InsertProcessingInstructionOnHTMLHtmlElement(Token: PAtomicHTMLToken);
    procedure InsertComment(Token: PAtomicHTMLToken);
    procedure InsertCommentOnDocument(Token: PAtomicHTMLToken);
    procedure InsertCommentOnHTMLHtmlElement(Token: PAtomicHTMLToken);
    procedure InsertHTMLHeadElement(Token: PAtomicHTMLToken);
    procedure InsertHTMLBodyElement(Token: PAtomicHTMLToken);
    procedure InsertHTMLFormElement(Token: PAtomicHTMLToken; IsDemoted, IsParsingTemplateContents: Boolean);
    procedure InsertHTMLElement(Token: PAtomicHTMLToken);
    procedure InsertSelfClosingHTMLElementDestroyingToken(Token: PAtomicHTMLToken);
    procedure InsertFormattingElement(Token: PAtomicHTMLToken);
    procedure InsertForeignElement(Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString);
    procedure Reparent(NewParent, Child: THTMLStackItem);
    procedure InsertAlreadyParsedChild(NewParent, Child: THTMLStackItem);
    procedure TakeAllChildren(NewParent, OldParent: THTMLStackItem);
    function CreateElementFromSavedToken(Item: THTMLStackItem): THTMLStackItem;
    function IndexOfFirstUnopenFormattingElement(var FirstUnopenElementIndex: LongInt): Boolean;
    procedure ReconstructTheActiveFormattingElements;
    procedure GenerateImpliedEndTagsWithExclusion(const Name: THTMLTokenName);
    procedure GenerateImpliedEndTags;
    function InQuirksMode: Boolean;
    procedure FindFosterSite(var Task: TConstructionTask);
    function ShouldFosterParent: Boolean;
    procedure FosterParent(Node: TNode);
    procedure Flush;
    function HasPendingTasks: Boolean;
    function IsEmpty: Boolean;
    function CurrentElement: TElement;
    function CurrentNode: TContainerNode;
    function CurrentStackItem: THTMLStackItem;
    function OneBelowTop: THTMLStackItem;
    function OpenElements: PHTMLElementStack;
    function ActiveFormattingElements: PHTMLFormattingElementList;
    function CurrentIsRootNode: Boolean;
    function Head: TElement;
    function HeadStackItem: THTMLStackItem;
    function IsFormElementPointerNonNull: Boolean;
    property RedirectAttachToFosterParent: Boolean read FRedirectAttachToFosterParent
      write FRedirectAttachToFosterParent;
  end;

var
  { of a name that a script may have a class for, with its attributes. nil if that is not so }
  CreateParsedElement: function(Document: TDocument; Parent: TContainerNode; const Name: TQualifiedName;
    const Attributes: TAttributes; IsFragment: Boolean): TElement;

implementation

uses blink.v8_binding, blink.string_functions, blink.dom_methods, blink.html_elements, blink.html_tokenizer,
  base.strings.string_view,
  icu.brkiter;

{ Records on the stack are not empty by themselves, and the lists of tasks are traced. }
function NewTask(Operation: TConstructionOperation): TConstructionTask;
begin
  Result.Operation := Operation;
  Result.Parent := nil;
  Result.NextChild := nil;
  Result.Child := nil;
  Result.SelfClosing := False;
end;

{ in these a long text stays in one piece }
function ShouldUseLengthLimit(Node: TContainerNode): Boolean;
begin
  Result := not (Node.HasTagName(kScriptTag) or Node.HasTagName(kStyleTag) or Node.HasTagName(kSVGScriptTag));
end;

procedure Insert(var Task: TConstructionTask);
begin
  { what is in a template goes into its content }
  if Task.Parent is THTMLTemplateElement then Task.Parent := THTMLTemplateElement(Task.Parent).InsertionTarget;
  if Task.NextChild <> nil then Task.Parent.ParserInsertBefore(Task.Child, Task.NextChild)
  else Task.Parent.ParserAppendChild(Task.Child);
end;

{ Elements whose end tag may be left out, as in <li>one<li>two. }
function HasImpliedEndTag(Item: THTMLStackItem): Boolean;
begin
  case Item.GetHTMLTag of
    kDdTag, kDtTag, kLiTag, kOptionTag, kOptgroupTag, kPTag, kRbTag, kRpTag, kRtTag, kRTCTag:
      Exit(Item.IsHTMLNamespace);
  else
    Exit(False);
  end;
end;

{ Puts an element or a comment into the tree. If it is one that a script has defined, the script hears about it at once.
  }
procedure ExecuteInsertTask(var Task: TConstructionTask);
var IsCustom: Boolean;
begin
  IsCustom := (Task.Child is TElement) and (TElement(Task.Child).CustomState <> kUncustomized) and
    Assigned(PushReactions);
  if IsCustom then PushReactions();
  Insert(Task);
  if IsCustom then PopReactions();
  if Task.Child is TElement then
  begin
    TElement(Task.Child).BeginParsingChildren;
    if Task.SelfClosing then TElement(Task.Child).FinishParsingChildren;
  end;
end;

{ Very long texts are cut into several nodes, as in Chromium, since some work grows with the length of a node. }
function TextFitsInContainer(Node: TContainerNode; Length: SizeInt): Boolean;
begin
  Result := (Length < TText.kDefaultLengthLimit) or not ShouldUseLengthLimit(Node);
end;

{ Text next to a text that is there already is added to that one: the parser never leaves two of them side by side. }
procedure ExecuteInsertTextTask(var Task: TConstructionTask);
var NewText: TText; PreviousChild: TNode;
begin
  NewText := TText(Task.Child);
  if Task.NextChild <> nil then PreviousChild := Task.NextChild.PreviousSibling
  else PreviousChild := Task.Parent.LastChild;
  if (PreviousChild is TText) and
     TextFitsInContainer(Task.Parent, TText(PreviousChild).Length + NewText.Length) then
  begin
    TText(PreviousChild).ParserAppendData(NewText.Data);
    Exit;
  end;
  Insert(Task);
end;

{ Only here the tree changes. }
procedure THTMLConstructionSite.ExecuteTask(var Task: TConstructionTask);
begin
  case Task.Operation of
    kInsert: ExecuteInsertTask(Task);
    kInsertText: ExecuteInsertTextTask(Task);
    kInsertAlreadyParsedChild: Insert(Task);
    kReparent: Task.Parent.ParserAppendChild(Task.Child);
    kTakeAllChildren: Task.Parent.ParserTakeAllChildrenFrom(TContainerNode(Task.Child));
  end;
end;

{ The queue is taken away first, because putting in an element can run a script, and that may write more into the page.
  }
procedure THTMLConstructionSite.ExecuteQueuedTasks;
var I: SizeInt; Queue: TVector<TConstructionTask>;
begin
  if FTaskQueue.IsEmpty then Exit;
  Queue.Swap(FTaskQueue);
  for I := 0 to Queue.Size - 1 do ExecuteTask(Queue.At(I)^);
end;

{ Text that came before must be put in before. }
procedure THTMLConstructionSite.QueueTask(const Task: TConstructionTask; ShouldFlushPendingText: Boolean);
begin
  if ShouldFlushPendingText then FlushPendingText;
  FTaskQueue.PushBack(Task);
end;

{ where a text may be cut that is to be cut at Proposed: not within a letter }
function FindBreakIndexBetween(const Text: UnicodeString; CurrentPosition, Proposed: SizeInt): SizeInt;
var Iterator: TBreakIterator; First, Count, Found: SizeInt;
begin
  if Proposed = Length(Text) then Exit(Proposed);
  First := CurrentPosition;
  Count := Proposed - CurrentPosition + 2;
  if Count > Length(Text) - CurrentPosition then Count := Length(Text) - CurrentPosition;
  Iterator := TBreakIterator.Create(TBreakRules.Character);
  Iterator.SetText(SV(PWideChar(Text) + First, Count));
  if Iterator.IsBoundary(Proposed - First) then Result := Proposed
  else
  begin
    Found := Iterator.Preceding(Proposed - First);
    if Found > 0 then Result := First + Found else Result := Length(Text);
  end;
  Iterator.Free;
end;

{ Makes nodes from the text that was gathered. }
procedure THTMLConstructionSite.FlushPendingText;
var Text: UnicodeString; Position, BreakIndex: SizeInt; Task: TConstructionTask;
begin
  if FPendingText.IsEmpty then Exit;
  Text := FPendingText.Text.AsString;
  Position := 0;
  while Position < Length(Text) do
  begin
    BreakIndex := Length(Text);
    if (BreakIndex - Position > TText.kDefaultLengthLimit) and ShouldUseLengthLimit(FPendingText.Parent) then
      BreakIndex := FindBreakIndexBetween(Text, Position, Position + TText.kDefaultLengthLimit);
    Task := NewTask(kInsertText);
    Task.Parent := FPendingText.Parent;
    Task.NextChild := FPendingText.NextChild;
    Task.Child := TText.Create(Task.Parent.GetDocument, Copy(Text, Position + 1, BreakIndex - Position));
    QueueTask(Task, False);
    Position := BreakIndex;
  end;
  FPendingText.Discard;
end;

procedure TPendingText.Discard;
begin
  Parent := nil;
  NextChild := nil;
  Text.Clear;
end;

{ Everything goes into the tree by way of the queue. It stays in the order in which it was read. }
procedure THTMLConstructionSite.AttachLater(const Location: TInsertionLocation; Child: TNode;
  SelfClosing: Boolean = False);
var Task: TConstructionTask;
begin
  { We are in a table where this may not be, as with <table><b>. It is placed in front of the table. }
  if ShouldFosterParent then
  begin
    FosterParent(Child);
    Exit;
  end;
  Task := NewTask(kInsert);
  Task.Parent := Location.Parent;
  Task.NextChild := Location.NextChild;
  Task.Child := Child;
  Task.SelfClosing := SelfClosing;
  { Trees that are far too deep would use up the stack wherever somebody goes through them. }
  if (FOpenElements.StackDepth > kMaximumHTMLParserDOMTreeDepth) and (Task.Parent.ParentNode <> nil) then
    Task.Parent := Task.Parent.ParentNode;
  QueueTask(Task, True);
end;

procedure THTMLConstructionSite.AttachLater(Parent: TContainerNode; Child: TNode);
var Location: TInsertionLocation;
begin
  Location.Parent := Parent;
  Location.NextChild := nil;
  AttachLater(Location, Child);
end;

{  }
constructor THTMLConstructionSite.Create(Document: TDocument; FragmentTarget: TContainerNode;
  ContextElement: TElement);
var Node: TNode;
begin
  FDocument := Document;
  if FragmentTarget <> nil then FAttachmentRoot := FragmentTarget else FAttachmentRoot := Document;
  FIsParsingFragment := FragmentTarget <> nil;
  FInQuirksMode := Document.InQuirksMode;
  FOpenElements.Init;
  if (FragmentTarget <> nil) and not ContextElement.GetDocument.IsTemplateDocument then
  begin
    { With innerHTML in a form, controls that are read belong to that form. }
    Node := ContextElement;
    while (Node <> nil) and not Node.HasTagName(kFormTag) do Node := Node.ParentNode;
    FForm := TElement(Node);
  end;
end;

procedure THTMLConstructionSite.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FDocument);
  Visitor.Trace(FAttachmentRoot);
  Visitor.Trace(FHead);
  Visitor.Trace(FForm);
  FOpenElements.Trace(Visitor);
  FActiveFormattingElements.Trace(Visitor);
  for I := 0 to FTaskQueue.Size - 1 do
  begin
    Visitor.Trace(FTaskQueue[I].Parent);
    Visitor.Trace(FTaskQueue[I].NextChild);
    Visitor.Trace(FTaskQueue[I].Child);
  end;
  Visitor.Trace(FPendingText.Parent);
  Visitor.Trace(FPendingText.NextChild);
end;

{ At the end tag of a form: from here on controls belong to none. }
function THTMLConstructionSite.TakeForm: TElement;
begin
  Result := FForm;
  FForm := nil;
end;

procedure THTMLConstructionSite.ProcessEndOfFile;
begin
  Flush;
  FOpenElements.PopAll;
end;

procedure THTMLConstructionSite.SetAttributes(Element: TElement; Token: PAtomicHTMLToken);
begin
  Element.ParserSetAttributes(Token.Attributes);
  if Token.HasDuplicateAttribute then Element.SetFlag(kHasDuplicateAttributesFlag);
end;

{ The first element of a document. }
procedure THTMLConstructionSite.InsertHTMLHtmlStartTagBeforeHTML(Token: PAtomicHTMLToken);
var Element: TElement;
begin
  Element := FDocument.CreateElement(kHTMLTag);
  SetAttributes(Element, Token);
  AttachLater(FAttachmentRoot, Element);
  FOpenElements.PushHTMLHtmlElement(THTMLStackItem.Create(Element, Token));
  ExecuteQueuedTasks;
end;

{ A second <body> makes no element, but its attributes are added to the first one. }
procedure THTMLConstructionSite.InsertHTMLBodyStartTagInBody(Token: PAtomicHTMLToken);
begin
  MergeAttributesFromTokenIntoElement(Token, FOpenElements.BodyElement);
end;

{ Besides its node, the document type decides how old the rules are by which the page is laid out. }
procedure THTMLConstructionSite.InsertDoctype(Token: PAtomicHTMLToken);
begin
  AttachLater(FAttachmentRoot, TDocumentType.Create(FDocument, Token.Name, Token.PublicIdentifier,
    Token.SystemIdentifier));
  if FIsParsingFragment then Exit;
  if Token.ForceQuirks then SetCompatibilityMode(kQuirksMode)
  else SetCompatibilityModeFromDoctype(Token.HTMLTag, Token.PublicIdentifier, Token.SystemIdentifier);
end;

{ The list of the HTML standard. Pages with one of these, or with none at all, were written for browsers of the
  nineties, and are laid out with their mistakes: quirks mode. A few others only get the one about pictures in table
  cells: limited quirks mode. }
procedure THTMLConstructionSite.SetCompatibilityModeFromDoctype(Tag: THTMLTag; const PublicId,
  SystemId: UnicodeString);
const
  { of these the beginning is enough }
  kQuirks: array[0..54] of UnicodeString = (
    '+//Silmaril//dtd html Pro v0r11 19970101//',
    '-//AdvaSoft Ltd//DTD HTML 3.0 asWedit + extensions//',
    '-//AS//DTD HTML 3.0 asWedit + extensions//',
    '-//IETF//DTD HTML 2.0 Level 1//',
    '-//IETF//DTD HTML 2.0 Level 2//',
    '-//IETF//DTD HTML 2.0 Strict Level 1//',
    '-//IETF//DTD HTML 2.0 Strict Level 2//',
    '-//IETF//DTD HTML 2.0 Strict//',
    '-//IETF//DTD HTML 2.0//',
    '-//IETF//DTD HTML 2.1E//',
    '-//IETF//DTD HTML 3.0//',
    '-//IETF//DTD HTML 3.2 Final//',
    '-//IETF//DTD HTML 3.2//',
    '-//IETF//DTD HTML 3//',
    '-//IETF//DTD HTML Level 0//',
    '-//IETF//DTD HTML Level 1//',
    '-//IETF//DTD HTML Level 2//',
    '-//IETF//DTD HTML Level 3//',
    '-//IETF//DTD HTML Strict Level 0//',
    '-//IETF//DTD HTML Strict Level 1//',
    '-//IETF//DTD HTML Strict Level 2//',
    '-//IETF//DTD HTML Strict Level 3//',
    '-//IETF//DTD HTML Strict//',
    '-//IETF//DTD HTML//',
    '-//Metrius//DTD Metrius Presentational//',
    '-//Microsoft//DTD Internet Explorer 2.0 HTML Strict//',
    '-//Microsoft//DTD Internet Explorer 2.0 HTML//',
    '-//Microsoft//DTD Internet Explorer 2.0 Tables//',
    '-//Microsoft//DTD Internet Explorer 3.0 HTML Strict//',
    '-//Microsoft//DTD Internet Explorer 3.0 HTML//',
    '-//Microsoft//DTD Internet Explorer 3.0 Tables//',
    '-//Netscape Comm. Corp.//DTD HTML//',
    '-//Netscape Comm. Corp.//DTD Strict HTML//',
    '-//O''Reilly and Associates//DTD HTML 2.0//',
    '-//O''Reilly and Associates//DTD HTML Extended 1.0//',
    '-//O''Reilly and Associates//DTD HTML Extended Relaxed 1.0//',
    '-//SoftQuad Software//DTD HoTMetaL PRO 6.0::19990601::extensions to HTML 4.0//',
    '-//SoftQuad//DTD HoTMetaL PRO 4.0::19971010::extensions to HTML 4.0//',
    '-//Spyglass//DTD HTML 2.0 Extended//',
    '-//SQ//DTD HTML 2.0 HoTMetaL + extensions//',
    '-//Sun Microsystems Corp.//DTD HotJava HTML//',
    '-//Sun Microsystems Corp.//DTD HotJava Strict HTML//',
    '-//W3C//DTD HTML 3 1995-03-24//',
    '-//W3C//DTD HTML 3.2 Draft//',
    '-//W3C//DTD HTML 3.2 Final//',
    '-//W3C//DTD HTML 3.2//',
    '-//W3C//DTD HTML 3.2S Draft//',
    '-//W3C//DTD HTML 4.0 Frameset//',
    '-//W3C//DTD HTML 4.0 Transitional//',
    '-//W3C//DTD HTML Experimental 19960712//',
    '-//W3C//DTD HTML Experimental 970421//',
    '-//W3C//DTD W3 HTML//',
    '-//W3O//DTD W3 HTML 3.0//',
    '-//WebTechs//DTD Mozilla HTML 2.0//',
    '-//WebTechs//DTD Mozilla HTML//');
var Quirks, Transitional: Boolean; I: LongInt;
begin
  Transitional := StartsWithIgnoringAsciiCase(PublicId, '-//W3C//DTD HTML 4.01 Frameset//') or
    StartsWithIgnoringAsciiCase(PublicId, '-//W3C//DTD HTML 4.01 Transitional//');
  Quirks := (Tag <> kHTMLTag) or (Transitional and (SystemId = '')) or
    EqualIgnoringAsciiCase(PublicId, '-//W3O//DTD W3 HTML Strict 3.0//EN//') or
    EqualIgnoringAsciiCase(PublicId, '-/W3C/DTD HTML 4.0 Transitional/EN') or
    EqualIgnoringAsciiCase(PublicId, 'HTML') or
    EqualIgnoringAsciiCase(SystemId, 'http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd');
  for I := 0 to High(kQuirks) do
    if StartsWithIgnoringAsciiCase(PublicId, kQuirks[I]) then Quirks := True;
  if Quirks then SetCompatibilityMode(kQuirksMode)
  else if Transitional or StartsWithIgnoringAsciiCase(PublicId, '-//W3C//DTD XHTML 1.0 Frameset//') or
     StartsWithIgnoringAsciiCase(PublicId, '-//W3C//DTD XHTML 1.0 Transitional//') then
    SetCompatibilityMode(kLimitedQuirksMode)
  else SetCompatibilityMode(kNoQuirksMode);
end;

{ a template gets a marker, and what is in it becomes its content; or it stays out of the page, and that becomes a
  shadow tree of the element around it }
procedure THTMLConstructionSite.InsertHTMLTemplateElement(Token: PAtomicHTMLToken; const Mode: UnicodeString);
var
  Template: TElement;
  Root: TShadowRoot;
  IsClosed: Boolean;
begin
  IsClosed := EqualIgnoringAsciiCase(Mode, 'closed');
  if not (CurrentNode is TElement) or not IsClosed and not EqualIgnoringAsciiCase(Mode, 'open') or
    (CurrentElement.AuthorShadowRoot <> nil) or (WhyNoShadow(CurrentElement) <> '') then
  begin
    InsertHTMLElement(Token);
    Exit;
  end;
  Template := CreateElement(Token, kXHTMLNamespaceURI);
  Root := CurrentElement.AttachShadow;
  Root.Mode := TShadowRootMode.kOpenMode;
  if IsClosed then
    Root.Mode := TShadowRootMode.kClosedMode;
  Root.DelegatesFocus := Template.HasAttribute(kShadowrootdelegatesfocusAttr);
  Root.IsSerializable := Template.HasAttribute(kShadowrootserializableAttr);
  Root.IsClonable := Template.HasAttribute(kShadowrootclonableAttr);
  Root.KeepsRegistryNull := Template.HasAttribute(kShadowrootcustomelementregistryAttr);
  Root.IsDeclarative := True;
  CurrentElement.NoteStyleChange(kShadowSheetsChanged);
  THTMLTemplateElement(Template).ParsedInto := Root;
  FOpenElements.Push(THTMLStackItem.Create(Template, Token));
end;

procedure THTMLConstructionSite.InsertScriptElement(Token: PAtomicHTMLToken);
begin
  InsertHTMLElement(Token);
end;

function THTMLConstructionSite.CurrentInsertionLocation: TInsertionLocation;
begin
  Result.Parent := CurrentNode;
  Result.NextChild := nil;
end;

{ Works out where the text goes now, but only gathers it. }
procedure THTMLConstructionSite.InsertTextNode(const Text: UnicodeString);
var Task: TConstructionTask;
begin
  Task := NewTask(kInsert);
  Task.Parent := CurrentNode;
  if ShouldFosterParent then FindFosterSite(Task);
  if Task.Parent is THTMLTemplateElement then Task.Parent := THTMLTemplateElement(Task.Parent).InsertionTarget;
  { text that goes elsewhere, such as before a table, is a text of its own }
  if not FPendingText.IsEmpty and
     ((FPendingText.Parent <> Task.Parent) or (FPendingText.NextChild <> Task.NextChild)) then FlushPendingText;
  FPendingText.Parent := Task.Parent;
  FPendingText.NextChild := Task.NextChild;
  FPendingText.Text.Append(Text);
end;

{ What is in a template belongs to a document of its own, in which no scripts run and no pictures load. }
function THTMLConstructionSite.OwnerDocumentForCurrentNode: TDocument;
begin
  if CurrentNode is THTMLTemplateElement then Result := THTMLTemplateElement(CurrentNode).InsertionTarget.GetDocument
  else Result := CurrentNode.GetDocument;
end;

{ Only these need to be looked up among the elements that scripts have defined: names with a -, and those with the
  attribute "is". }
function MayBeCustom(const Name: TQualifiedName; Token: PAtomicHTMLToken): Boolean;
var A: TAttribute;
begin
  if Pos('-', Name.LocalName.Text) > 0 then Exit(True);
  for A in Token.Attributes do
    if A.Name.LocalName.Text = 'is' then Exit(True);
  Result := False;
end;

{ Makes the element with its attributes. Those of custom elements must be there before the constructor is called, or
  come after it with callbacks; CreateParsedElement knows about that. }
function THTMLConstructionSite.CreateElement(Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString): TElement;
var TagName: TQualifiedName;
begin
  if Token.IsValidHTMLTag and (NamespaceUri = kXHTMLNamespaceURI) then TagName := Token.HTMLTag
  else TagName := TQualifiedName.Create(NullAtom, Token.Name, NamespaceUri);
  if Assigned(CreateParsedElement) and (NamespaceUri = kXHTMLNamespaceURI) and MayBeCustom(TagName, Token) then
  begin
    { its constructor may look at the tree }
    if not FIsParsingFragment then Flush;
    Result := CreateParsedElement(OwnerDocumentForCurrentNode, CurrentNode, TagName, Token.Attributes,
      FIsParsingFragment);
    if Result <> nil then
    begin
      Result.SetFlag(kCreatedByParserFlag);
      Exit;
    end;
  end;
  Result := OwnerDocumentForCurrentNode.CreateElement(TagName);
  Result.SetFlag(kCreatedByParserFlag);
  { The form that was opened last counts, even if the control is not inside it in the tree, as happens with forms in
    tables. }
  if Result.IsFormAssociated and (FForm <> nil) then Result.AssociateWithForm(FForm);
  SetAttributes(Result, Token);
end;

{ New in 2025: HTML has them as well. }
function CreateProcessingInstructionFromToken(Token: PAtomicHTMLToken; Document: TDocument): TProcessingInstruction;
begin
  Result := TProcessingInstruction.Create(Document, Token.ProcessingInstructionTarget, Token.Data);
end;

{ Those that are there already stay as they are. }
procedure THTMLConstructionSite.MergeAttributesFromTokenIntoElement(Token: PAtomicHTMLToken; Element: TElement);
var TokenAttribute: TAttribute;
begin
  if Token.Attributes.IsEmpty then Exit;
  for TokenAttribute in Token.Attributes do
  begin
    if not Element.HasAttribute(TokenAttribute.Name) then
      Element.SetAttribute(TokenAttribute.Name, TokenAttribute.Value);
  end;
end;

procedure THTMLConstructionSite.InsertHTMLHtmlStartTagInBody(Token: PAtomicHTMLToken);
begin
  if FIsParsingFragment then Exit;
  MergeAttributesFromTokenIntoElement(Token, FOpenElements.HtmlElement);
end;

{ Without a document type a page is an old one. }
procedure THTMLConstructionSite.SetDefaultCompatibilityMode;
begin
  if FIsParsingFragment then Exit;
  SetCompatibilityMode(kQuirksMode);
end;

procedure THTMLConstructionSite.SetCompatibilityMode(const Mode: TCompatibilityMode);
begin
  FInQuirksMode := Mode = kQuirksMode;
  FDocument.CompatibilityMode := Mode;
end;

procedure THTMLConstructionSite.FinishedParsing;
begin
  Flush;
  FDocument.FinishedParsing;
end;

procedure THTMLConstructionSite.InsertProcessingInstruction(Token: PAtomicHTMLToken);
begin
  AttachLater(CurrentInsertionLocation, CreateProcessingInstructionFromToken(Token, OwnerDocumentForCurrentNode));
end;

procedure THTMLConstructionSite.InsertProcessingInstructionOnDocument(Token: PAtomicHTMLToken);
begin
  AttachLater(FAttachmentRoot, CreateProcessingInstructionFromToken(Token, FDocument));
end;

procedure THTMLConstructionSite.InsertProcessingInstructionOnHTMLHtmlElement(Token: PAtomicHTMLToken);
begin
  AttachLater(FOpenElements.RootNode, CreateProcessingInstructionFromToken(Token, FDocument));
end;

procedure THTMLConstructionSite.InsertComment(Token: PAtomicHTMLToken);
begin
  AttachLater(CurrentInsertionLocation, TComment.Create(OwnerDocumentForCurrentNode, Token.Data));
end;

procedure THTMLConstructionSite.InsertCommentOnDocument(Token: PAtomicHTMLToken);
begin
  AttachLater(FAttachmentRoot, TComment.Create(FDocument, Token.Data));
end;

procedure THTMLConstructionSite.InsertCommentOnHTMLHtmlElement(Token: PAtomicHTMLToken);
var Parent: TContainerNode;
begin
  Parent := FOpenElements.RootNode;
  AttachLater(Parent, TComment.Create(Parent.GetDocument, Token.Data));
end;

procedure THTMLConstructionSite.InsertHTMLHeadElement(Token: PAtomicHTMLToken);
begin
  FHead := THTMLStackItem.Create(CreateElement(Token, kXHTMLNamespaceURI), Token);
  AttachLater(CurrentInsertionLocation, FHead.GetElement);
  FOpenElements.PushHTMLHeadElement(FHead);
end;

procedure THTMLConstructionSite.InsertHTMLBodyElement(Token: PAtomicHTMLToken);
var Body: TElement;
begin
  Body := CreateElement(Token, kXHTMLNamespaceURI);
  AttachLater(CurrentInsertionLocation, Body);
  FOpenElements.PushHTMLBodyElement(THTMLStackItem.Create(Body, Token));
end;

{ Forms cannot be nested, so the one that is open is remembered. In a template there may be several. }
procedure THTMLConstructionSite.InsertHTMLFormElement(Token: PAtomicHTMLToken; IsDemoted,
  IsParsingTemplateContents: Boolean);
var FormElement: TElement;
begin
  FormElement := CreateElement(Token, kXHTMLNamespaceURI);
  if not IsParsingTemplateContents then FForm := FormElement;
  AttachLater(CurrentInsertionLocation, FormElement);
  FOpenElements.Push(THTMLStackItem.Create(FormElement, Token));
end;

{ The usual case: a new element in the current one, which is the current one from now on. }
procedure THTMLConstructionSite.InsertHTMLElement(Token: PAtomicHTMLToken);
var Element: TElement;
begin
  Element := CreateElement(Token, kXHTMLNamespaceURI);
  AttachLater(CurrentInsertionLocation, Element);
  FOpenElements.Push(THTMLStackItem.Create(Element, Token));
end;

{ br, img and others that never have an end tag. Nothing can be in them, so they are not put on the stack. }
procedure THTMLConstructionSite.InsertSelfClosingHTMLElementDestroyingToken(Token: PAtomicHTMLToken);
begin
  AttachLater(CurrentInsertionLocation, CreateElement(Token, kXHTMLNamespaceURI), True);
end;

{ b, i, a, font and so on. They are remembered, because old pages close them in the wrong place: after <p><b>x</p>y the
  y is bold too. }
procedure THTMLConstructionSite.InsertFormattingElement(Token: PAtomicHTMLToken);
begin
  InsertHTMLElement(Token);
  if Token.GetAttributeItem(kIsAttr) <> nil then Exit;
  FActiveFormattingElements.Append(CurrentStackItem);
end;

{ Elements of SVG and MathML. Only there does the / of <path/> mean something. }
procedure THTMLConstructionSite.InsertForeignElement(Token: PAtomicHTMLToken; const NamespaceUri: TAtomicString);
var Element: TElement;
begin
  Element := CreateElement(Token, NamespaceUri);
  AttachLater(CurrentInsertionLocation, Element, Token.SelfClosing);
  if not Token.SelfClosing then FOpenElements.Push(THTMLStackItem.Create(Element, Token, NamespaceUri));
end;

{ For the "adoption agency", the rules by which </b> in the wrong place is sorted out. }
procedure THTMLConstructionSite.Reparent(NewParent, Child: THTMLStackItem);
var Task: TConstructionTask;
begin
  Task := NewTask(kReparent);
  Task.Parent := NewParent.GetNode;
  Task.Child := Child.GetNode;
  QueueTask(Task, True);
end;

procedure THTMLConstructionSite.InsertAlreadyParsedChild(NewParent, Child: THTMLStackItem);
var Task: TConstructionTask;
begin
  if NewParent.CausesFosterParenting then
  begin
    FosterParent(Child.GetNode);
    Exit;
  end;
  Task := NewTask(kInsertAlreadyParsedChild);
  Task.Parent := NewParent.GetNode;
  Task.Child := Child.GetNode;
  QueueTask(Task, True);
end;

procedure THTMLConstructionSite.TakeAllChildren(NewParent, OldParent: THTMLStackItem);
var Task: TConstructionTask;
begin
  Task := NewTask(kTakeAllChildren);
  Task.Parent := NewParent.GetNode;
  Task.Child := OldParent.GetNode;
  QueueTask(Task, True);
end;

{ One more like the one that was made before, with the same attributes. }
function THTMLConstructionSite.CreateElementFromSavedToken(Item: THTMLStackItem): THTMLStackItem;
var Element: TElement; FakeToken: TAtomicHTMLToken;
begin
  FakeToken := TAtomicHTMLToken.Create(kStartTag, Item.GetTokenName);
  FakeToken.Attributes := Item.Attributes;
  Element := CreateElement(@FakeToken, Item.NamespaceURI);
  Result := THTMLStackItem.Create(Element, @FakeToken, Item.NamespaceURI);
end;

{ Which of the remembered b, i and so on are no longer open? All after the last one that is still open, or after a
  marker, which is set at cells of tables and the like. }
function THTMLConstructionSite.IndexOfFirstUnopenFormattingElement(var FirstUnopenElementIndex: LongInt): Boolean;
var Index: LongInt; Entry: THTMLStackItem;
begin
  if FActiveFormattingElements.IsEmpty then Exit(False);
  Index := FActiveFormattingElements.Size;
  repeat
    Dec(Index);
    Entry := FActiveFormattingElements.At[Index];
    if (Entry = nil) or FOpenElements.Contains(Entry.GetElement) then
    begin
      FirstUnopenElementIndex := Index + 1;
      Exit(FirstUnopenElementIndex < FActiveFormattingElements.Size);
    end;
  until Index = 0;
  FirstUnopenElementIndex := Index;
  Result := True;
end;

{ Opens these once more. This is what keeps the y bold in the example above. }
procedure THTMLConstructionSite.ReconstructTheActiveFormattingElements;
var
  FirstUnopenElementIndex, UnopenEntryIndex: LongInt;
  Reconstructed: THTMLStackItem;
begin
  if not IndexOfFirstUnopenFormattingElement(FirstUnopenElementIndex) then Exit;
  UnopenEntryIndex := FirstUnopenElementIndex;
  while UnopenEntryIndex < FActiveFormattingElements.Size do
  begin
    Reconstructed := CreateElementFromSavedToken(FActiveFormattingElements.At[UnopenEntryIndex]);
    AttachLater(CurrentInsertionLocation, Reconstructed.GetNode);
    FOpenElements.Push(Reconstructed);
    FActiveFormattingElements.At[UnopenEntryIndex] := Reconstructed;
    Inc(UnopenEntryIndex);
  end;
end;

{ Closes elements whose end tag was left out, but not one of this name, whose end tag has just come. }
procedure THTMLConstructionSite.GenerateImpliedEndTagsWithExclusion(const Name: THTMLTokenName);
begin
  while HasImpliedEndTag(CurrentStackItem) and not CurrentStackItem.MatchesHTMLTag(Name) do
    FOpenElements.Pop;
end;

procedure THTMLConstructionSite.GenerateImpliedEndTags;
begin
  while HasImpliedEndTag(CurrentStackItem) do FOpenElements.Pop;
end;

function THTMLConstructionSite.InQuirksMode: Boolean;
begin
  Result := FInQuirksMode;
end;

{ In front of the last table that is open. If a script has taken the table out of the page, then into the element around
  it on the stack. }
procedure THTMLConstructionSite.FindFosterSite(var Task: TConstructionTask);
var LastTemplate, LastTable: THTMLStackItem; Parent: TContainerNode;
begin
  LastTemplate := FOpenElements.Topmost(kTemplateTag);
  LastTable := FOpenElements.Topmost(kTableTag);
  if (LastTemplate <> nil) and ((LastTable = nil) or LastTemplate.IsAboveItemInStack(LastTable)) then
  begin
    Task.Parent := LastTemplate.GetElement;
    Exit;
  end;
  if LastTable = nil then
  begin
    Task.Parent := FOpenElements.RootNode;
    Exit;
  end;
  Parent := LastTable.GetElement.ParentNode;
  if Parent <> nil then
  begin
    Task.Parent := Parent;
    Task.NextChild := LastTable.GetElement;
    Exit;
  end;
  Task.Parent := LastTable.NextItemInStack.GetNode;
end;

function THTMLConstructionSite.ShouldFosterParent: Boolean;
begin
  Result := FRedirectAttachToFosterParent and CurrentStackItem.IsElementNode and
    CurrentStackItem.CausesFosterParenting;
end;

procedure THTMLConstructionSite.FosterParent(Node: TNode);
var Task: TConstructionTask;
begin
  Task := NewTask(kInsert);
  FindFosterSite(Task);
  Task.Child := Node;
  QueueTask(Task, True);
end;

procedure THTMLConstructionSite.Flush;
begin
  if not HasPendingTasks then Exit;
  FlushPendingText;
  ExecuteQueuedTasks;
end;

function THTMLConstructionSite.HasPendingTasks: Boolean;
begin
  Result := not FPendingText.IsEmpty or not FTaskQueue.IsEmpty;
end;

function THTMLConstructionSite.IsEmpty: Boolean;
begin
  Result := FOpenElements.StackDepth = 0;
end;

function THTMLConstructionSite.CurrentElement: TElement;
begin
  Result := FOpenElements.Top;
end;

function THTMLConstructionSite.CurrentNode: TContainerNode;
begin
  Result := FOpenElements.TopNode;
end;

function THTMLConstructionSite.CurrentStackItem: THTMLStackItem;
begin
  Result := FOpenElements.TopStackItem;
end;

function THTMLConstructionSite.OneBelowTop: THTMLStackItem;
begin
  Result := FOpenElements.OneBelowTop;
end;

function THTMLConstructionSite.OpenElements: PHTMLElementStack;
begin
  Result := @FOpenElements;
end;

function THTMLConstructionSite.ActiveFormattingElements: PHTMLFormattingElementList;
begin
  Result := @FActiveFormattingElements;
end;

function THTMLConstructionSite.CurrentIsRootNode: Boolean;
begin
  Result := FOpenElements.TopNode = FOpenElements.RootNode;
end;

function THTMLConstructionSite.Head: TElement;
begin
  Result := FHead.GetElement;
end;

function THTMLConstructionSite.HeadStackItem: THTMLStackItem;
begin
  Result := FHead;
end;

function THTMLConstructionSite.IsFormElementPointerNonNull: Boolean;
begin
  Result := FForm <> nil;
end;

{ The tokenizer gives text in pieces, for example before and after an entity. They are gathered until something other
  than text comes. }
function TPendingText.IsEmpty: Boolean;
begin
  Result := Text.IsEmpty;
end;

end.
