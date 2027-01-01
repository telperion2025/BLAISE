{ blink.custom_element - elements for which a script has a class. After core/html/custom/custom_element.*,
  custom_element_registry.*, custom_element_definition.*, script_custom_element_definition*.* and
  custom_element_reaction*.* and bindings/core/v8/v8_html_constructor.* of Blink, Chromium 150.0.7871.323. Copyright
  2015-2017 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: the elements that wait for a definition are searched in the documents, and not kept in a
    list. }
unit blink.custom_element;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.atomic_string, blink.qualified_name, blink.script_wrappable, blink.v8_binding,
  blink.dom;

type
  TCustomCallback = (kConnected, kDisconnected, kConnectedMove, kAdopted, kAttributeChanged, kFormAssociated,
    kFormReset, kFormDisabled, kFormStateRestore);

  { What customElements.define() was told: a name, a class, and what the class wants to hear of. }
  TCustomElementDefinition = class(TGarbageCollected)
  public
    Realm: TRealm;
    Name, LocalName: TAtomicString;
    { a class of a script }
    Constructor_: TTagged;
    { undefined for those that it does not have }
    Callbacks: array[TCustomCallback] of TTagged;
    Observed: TNameArray;
    IsFormAssociated, DisablesInternals, DisablesShadow: Boolean;
    { those that are made just now. nil for one that is }
    Stack: array of TElement;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { All definitions of a window, or those that a script keeps apart for some shadow trees. }
  TCustomElementRegistry = class(TScriptWrappable)
  private
    FDefinitions: array of TCustomElementDefinition;
    FWaitingNames: TNameArray;
    FWaitingPromises: array of TTagged;
    FIsDefining: Boolean;
  public
    Realm: TRealm;
    { made by a script for a part of the page }
    IsScoped: Boolean;
    Documents: array of TDocument;
    constructor Create(ARealm: TRealm; AIsScoped: Boolean);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Find(const Name: UnicodeString): TCustomElementDefinition;
    function FindFor(const Name, LocalName: UnicodeString): TCustomElementDefinition;
    function FindConstructor(Constructor_: TTagged): TCustomElementDefinition;
  end;

var
  { an element that belongs to forms is one now }
  FormAssociatedUpgrade: procedure(Element: TElement);

{ window.customElements }
function RegistryOfRealm(Realm: TRealm): TCustomElementRegistry;
{ which one a node goes by; nil if none }
function RegistryOfNode(Node: TNode): TCustomElementRegistry;
{ nil: none, even if the document has one }
procedure SetRegistryOfElement(Element: TElement; Registry: TCustomElementRegistry);
{ "create an element". IsNow: the constructor runs at once, and otherwise when the reactions do }
function CreateElementFor(Document: TDocument; const Name: TQualifiedName; const IsValue: UnicodeString;
  IsNow: Boolean; Registry: TCustomElementRegistry): TElement;
{ of the document }
function CreateElementIn(Document: TDocument; const Name: TQualifiedName): TElement;
procedure TryToUpgrade(Element: TElement);
procedure EnqueueCallback(Element: TElement; Kind: TCustomCallback; const Args: array of TTagged);
{ calls of a script between these have their reactions at the end }
procedure PushQueue;
procedure PopQueue;
{ Connects this unit with the tree (DOMHooks), the parser and the bindings. }
procedure RegisterCustomElements;

implementation

uses
  blink.attribute, blink.html_construction_site, blink.idl, blink.names, v8.builtins, v8.execution, v8.install,
    v8.isolate, v8.iterator, v8.js_objects, v8.object_,
  v8.promise, v8.roots, v8.string_;

type
  { Something that has to be called for an element: its constructor, or one of its callbacks. }
  TReaction = record
    { nil: it is called back }
    Upgrade: TCustomElementDefinition;
    Function_: TTagged;
    Args: array of TTagged;
  end;

  TReactionQueue = class(TGarbageCollected)
  public
    Reactions: array of TReaction;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TElementList = array of TElement;

  { the "custom element reactions stack" }
  TStack = class(TGarbageCollected)
  public
    Queues: array of TElementList;
    Backup: TElementList;
    { whose constructors run }
    Making: array of TCustomElementDefinition;
    { whose properties are asked for }
    Defining: array of TCustomElementDefinition;
    IsBackupQueued: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { says that an element has no registry }
  TNoRegistry = class(TScriptWrappable)
  end;

const
  kCallbackNames: array[TCustomCallback] of PAnsiChar = ('connectedCallback', 'disconnectedCallback',
    'connectedMoveCallback', 'adoptedCallback', 'attributeChangedCallback', 'formAssociatedCallback',
    'formResetCallback', 'formDisabledCallback', 'formStateRestoreCallback');

var
  Reactions: TPersistent<TStack>;
  BackupId: LongInt;

{ --- small ones --- }

constructor TCustomElementDefinition.Create;
var
  K: TCustomCallback;
begin
  Constructor_ := UndefinedValue;
  for K in TCustomCallback do
    Callbacks[K] := UndefinedValue;
end;

procedure TCustomElementDefinition.Trace(Visitor: TVisitor);
var
  E: TElement;
  K: TCustomCallback;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Constructor_);
  for K in TCustomCallback do
    Visitor.TraceValue(Callbacks[K]);
  for E in Stack do
    Visitor.Trace(E);
end;

procedure TReactionQueue.Trace(Visitor: TVisitor);
var
  I, J: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Reactions) do
  begin
    Visitor.Trace(Reactions[I].Upgrade);
    Visitor.TraceValue(Reactions[I].Function_);
    for J := 0 to High(Reactions[I].Args) do
      Visitor.TraceValue(Reactions[I].Args[J]);
  end;
end;

procedure TStack.Trace(Visitor: TVisitor);
var
  I: LongInt;
  E: TElement;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Queues) do
    for E in Queues[I] do
      Visitor.Trace(E);
  for E in Backup do
    Visitor.Trace(E);
  for I := 0 to High(Making) do
    Visitor.Trace(Making[I]);
  for I := 0 to High(Defining) do
    Visitor.Trace(Defining[I]);
end;

constructor TCustomElementRegistry.Create(ARealm: TRealm; AIsScoped: Boolean);
begin
  Realm := ARealm;
  IsScoped := AIsScoped;
end;

procedure TCustomElementRegistry.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  for I := 0 to High(FDefinitions) do
    Visitor.Trace(FDefinitions[I]);
  for I := 0 to High(FWaitingPromises) do
    Visitor.TraceValue(FWaitingPromises[I]);
  for I := 0 to High(Documents) do
    Visitor.Trace(Documents[I]);
end;

function TCustomElementRegistry.IdlInterface: LongInt;
begin
  Result := iCustomElementRegistry;
end;

{ By the name that was given to define(). There are seldom so many that a list would be slow. }
function TCustomElementRegistry.Find(const Name: UnicodeString): TCustomElementDefinition;
var
  D: TCustomElementDefinition;
begin
  for D in FDefinitions do
    if D.Name.Text = Name then
      Exit(D);
  Result := nil;
end;

{ For an element: by its own name, or by what its attribute is says. The definition must be meant for elements with this
  name. }
function TCustomElementRegistry.FindFor(const Name, LocalName: UnicodeString): TCustomElementDefinition;
begin
  if FDefinitions = nil then
    Exit(nil);
  Result := Find(LocalName);
  if (Result = nil) and (Name <> '') then
    Result := Find(Name);
  if (Result <> nil) and (Result.LocalName.Text <> LocalName) then
    Result := nil;
end;

function TCustomElementRegistry.FindConstructor(Constructor_: TTagged): TCustomElementDefinition;
var
  D: TCustomElementDefinition;
begin
  for D in FDefinitions do
    if D.Constructor_ = Constructor_ then
      Exit(D);
  Result := nil;
end;

{ Made when somebody first asks for it. }
function RegistryOfRealm(Realm: TRealm): TCustomElementRegistry;
begin
  if Realm.CustomElements = nil then
    Realm.CustomElements := TCustomElementRegistry.Create(Realm, False);
  Result := TCustomElementRegistry(Realm.CustomElements);
end;

{ A document without a window has none. }
function RegistryOfDocument(Document: TDocument): TCustomElementRegistry;
begin
  if Document.Registry <> nil then
    Result := TCustomElementRegistry(Document.Registry)
  else if (Document.Window <> nil) and (Document.Realm <> nil) then
    Result := RegistryOfRealm(Document.Realm)
  else
    Result := nil;
end;

{ First what the element itself was given, then what its shadow root has, and at last that of the document. }
function RegistryOfNode(Node: TNode): TCustomElementRegistry;
var
  Part: TScriptWrappable;
  Root: TShadowRoot;
begin
  if (Node is TElement) and (Node.Extras <> nil) then
  begin
    Part := Node.Parts['registry'];
    if Part is TNoRegistry then
      Exit(nil);
    if Part <> nil then
      Exit(TCustomElementRegistry(Part));
  end;
  if Node.IsInShadowTree or (Node is TShadowRoot) then
  begin
    if Node is TShadowRoot then
      Root := TShadowRoot(Node)
    else
      Root := Node.ContainingShadowRoot;
    if Root <> nil then
    begin
      if Root.KeepsRegistryNull then
        Exit(nil);
      if Root.Registry <> nil then
        Exit(TCustomElementRegistry(Root.Registry));
    end;
  end;
  Result := RegistryOfDocument(Node.GetDocument);
end;

procedure SetRegistryOfElement(Element: TElement; Registry: TCustomElementRegistry);
begin
  if Registry = nil then
    Element.Parts['registry'] := TNoRegistry.Create
  else
    Element.Parts['registry'] := Registry;
end;

{ --- the queues --- }

procedure RunReactions(Element: TElement); forward;

{ Reactions that do not belong to a call of a script, for example of what a person types, run as a microtask. }
function RunBackup(const A: TArguments): TTagged;
var
  S: TStack;
  I: LongInt;
begin
  S := Reactions.Obj;
  S.IsBackupQueued := False;
  I := 0;
  while I < Length(S.Backup) do
  begin
    RunReactions(S.Backup[I]);
    Inc(I);
  end;
  S.Backup := nil;
  Result := UndefinedValue;
end;

{ Before a method that can change the tree is called for a script. All reactions until PopQueue are gathered. }
procedure PushQueue;
begin
  SetLength(Reactions.Obj.Queues, Length(Reactions.Obj.Queues) + 1);
end;

{ At the end of that method, before it returns to the script: now they run. }
procedure PopQueue;
var
  S: TStack;
  I: LongInt;
begin
  S := Reactions.Obj;
  { what is running may add more }
  I := 0;
  while I < Length(S.Queues[High(S.Queues)]) do
  begin
    RunReactions(S.Queues[High(S.Queues)][I]);
    Inc(I);
  end;
  SetLength(S.Queues, High(S.Queues));
end;

{ Notes that an element has something to do: in the innermost queue, or without one in that for the microtask. }
procedure EnqueueElement(Element: TElement; Realm: TRealm);
var
  S: TStack;
  Saved: TTagged;
begin
  S := Reactions.Obj;
  if S.Queues <> nil then
  begin
    Insert(Element, S.Queues[High(S.Queues)], Length(S.Queues[High(S.Queues)]));
    Exit;
  end;
  Insert(Element, S.Backup, Length(S.Backup));
  if S.IsBackupQueued then
    Exit;
  S.IsBackupQueued := True;
  if BackupId = 0 then
    BackupId := RegisterBuiltin(RunBackup);
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  EnqueueMicrotask(NewBuiltinClosure(BackupId, EmptyString, 0, 0));
  CurrentNativeContext := Saved;
end;

function QueueOf(Element: TElement): TReactionQueue;
begin
  if Element.CustomQueue = nil then
    Element.CustomQueue := TReactionQueue.Create;
  Result := TReactionQueue(Element.CustomQueue);
end;

{ Nothing happens if the class does not have this callback. The function was looked up at define(), so that later
  changes to the class have no effect. }
procedure EnqueueCallback(Element: TElement; Kind: TCustomCallback; const Args: array of TTagged);
var
  D: TCustomElementDefinition;
  R: TReaction;
  I: LongInt;
begin
  D := TCustomElementDefinition(Element.CustomDefinition);
  if (D = nil) or (D.Callbacks[Kind] = UndefinedValue) then
    Exit;
  R.Upgrade := nil;
  R.Function_ := D.Callbacks[Kind];
  SetLength(R.Args, Length(Args));
  for I := 0 to High(Args) do
    R.Args[I] := Args[I];
  Insert(R, QueueOf(Element).Reactions, Length(QueueOf(Element).Reactions));
  EnqueueElement(Element, D.Realm);
end;

{ The element is to become one of the class. }
procedure EnqueueUpgrade(Element: TElement; D: TCustomElementDefinition);
var
  R: TReaction;
begin
  R.Upgrade := D;
  R.Function_ := UndefinedValue;
  R.Args := nil;
  Insert(R, QueueOf(Element).Reactions, Length(QueueOf(Element).Reactions));
  EnqueueElement(Element, D.Realm);
end;

function TextOrNull(const S: UnicodeString; IsNull: Boolean): TTagged;
begin
  if IsNull then
    Result := NullValue
  else
    Result := NewText(S);
end;

{ --- how an element becomes one of a class --- }

{ Runs new Class(). The list Making lets the constructor of HTMLElement find the definition. }
function Construct_(D: TCustomElementDefinition; out Made: TElement): Boolean;
var
  V: TTagged;

  procedure Go;
  begin
    V := Construct(D.Constructor_, []);
  end;

begin
  Made := nil;
  Insert(D, Reactions.Obj.Making, Length(Reactions.Obj.Making));
  Result := RunInRealm(D.Realm, Go);
  Delete(Reactions.Obj.Making, High(Reactions.Obj.Making), 1);
  if Result then
    Made := TElement(Unwrap(V, iElement));
end;

{ Only attributes in observedAttributes are told. }
function Interested(D: TCustomElementDefinition; const Name: TAtomicString): Boolean;
var
  Other: UnicodeString;
begin
  for Other in D.Observed do
    if Other = Name.Text then
      Exit(True);
  Result := False;
end;

{ Called before the change, but run after it. }
procedure AttributeChanged(Element: TElement; const Name: TQualifiedName; const Old, New: TAtomicString; WasNull,
  IsNull: Boolean);
var
  D: TCustomElementDefinition;
begin
  D := TCustomElementDefinition(Element.CustomDefinition);
  if (D.Callbacks[TCustomCallback.kAttributeChanged] <> UndefinedValue) and Interested(D, Name.LocalName) then
    EnqueueCallback(Element, TCustomCallback.kAttributeChanged, [NewText(Name.LocalName), TextOrNull(Old, WasNull),
      TextOrNull(New, IsNull), TextOrNull(Name.NamespaceURI, Name.NamespaceURI.IsEmpty)]);
end;

procedure ReportNow(Realm: TRealm);
begin
  if Assigned(ReportException) then
    ReportException(Realm);
end;

{ Makes an element that is there already one of a class. The constructor runs, and the constructor of HTMLElement in it
  gives this element instead of a new one: that is what D.Stack is for. }
procedure Upgrade(Element: TElement; D: TCustomElementDefinition);
var
  I: LongInt;
  IsGood: Boolean;
  Wrapper: TTagged;

  procedure Fail(const Message: UnicodeString; IsType: Boolean);
  begin
    if IsType then
      Throw(NewTypeError(Message))
    else
      Throw(NewDOMException(TDOMExceptionCode.kNotSupportedError, Message));
  end;

  procedure Go;
  var
    V: TTagged;
  begin
    if D.DisablesShadow and (Element.AuthorShadowRoot <> nil) then
      Fail('The element already has a ShadowRoot though it is disabled by disabledFeatures static field.', False);
    Element.CustomState := kPrecustomized;
    { A constructor can return anything it wants, but only this element is allowed. }
    V := Construct(D.Constructor_, []);
    Wrapper := D.Realm.Wrap(Element);
    if V <> Wrapper then
      Fail('The custom element constructor did not produce the element being upgraded.', True);
  end;

begin
  if not (Element.CustomState in [kUndefinedElement, kUncustomized]) then
    Exit;
  Element.CustomDefinition := D;
  Element.CustomState := kFailedElement;
  { What the element has now is told as if it had just come. These run after the constructor. }
  for I := 0 to Element.Attributes.Size - 1 do
    AttributeChanged(Element, Element.Attributes[I].Name, NullAtom, Element.Attributes[I].Value, True, False);
  if Element.IsConnected then
    EnqueueCallback(Element, TCustomCallback.kConnected, []);
  Insert(Element, D.Stack, Length(D.Stack));
  Insert(D, Reactions.Obj.Making, Length(Reactions.Obj.Making));
  IsGood := RunInRealm(D.Realm, Go);
  Delete(Reactions.Obj.Making, High(Reactions.Obj.Making), 1);
  Delete(D.Stack, High(D.Stack), 1);
  { The constructor has thrown. The element stays an ordinary one for ever. }
  if not IsGood then
  begin
    Element.CustomState := kFailedElement;
    Element.CustomDefinition := nil;
    Element.CustomQueue := nil;
    ReportNow(D.Realm);
    Exit;
  end;
  Element.CustomState := kCustomElement;
  if D.IsFormAssociated and Assigned(FormAssociatedUpgrade) then
    FormAssociatedUpgrade(Element);
end;

{ Everything that waits for this element, in order. New reactions can come while it runs. }
procedure RunReactions(Element: TElement);
var
  Q: TReactionQueue;
  R: TReaction;
begin
  Q := TReactionQueue(Element.CustomQueue);
  while (Q <> nil) and (Q.Reactions <> nil) do
  begin
    R := Q.Reactions[0];
    Delete(Q.Reactions, 0, 1);
    if R.Upgrade <> nil then
      Upgrade(Element, R.Upgrade)
    else
      CallAndReport(RealmOfValue(R.Function_), R.Function_, WrapObject(Element), R.Args);
    { it may have failed }
    if Element.CustomQueue <> Q then
      Break;
  end;
end;

{ If its class is known already. }
procedure TryToUpgrade(Element: TElement);
var
  Registry: TCustomElementRegistry;
  D: TCustomElementDefinition;
begin
  if Element.CustomState <> kUndefinedElement then
    Exit;
  Registry := RegistryOfNode(Element);
  if Registry = nil then
    Exit;
  D := Registry.FindFor(Element.IsValue, Element.LocalName);
  if D <> nil then
    EnqueueUpgrade(Element, D);
end;

{ There are three cases: a name of its own with a class (the constructor makes the element), an element of HTML that is
  extended (made first, and then upgraded), and one without a class. }
function CreateElementFor(Document: TDocument; const Name: TQualifiedName; const IsValue: UnicodeString;
  IsNow: Boolean; Registry: TCustomElementRegistry): TElement;
var
  D: TCustomElementDefinition;
  Made: TElement;
  Why: UnicodeString;
  IsKnown: Boolean;
begin
  D := nil;
  if (Registry <> nil) and (Name.NamespaceURI = kXHTMLNamespaceURI) then
    D := Registry.FindFor(IsValue, Name.LocalName);
  { The constructor makes it. What it gives must look as if it had just been made. }
  if (D <> nil) and (D.Name = D.LocalName) and IsNow then
  begin
    Why := '';
    IsKnown := Construct_(D, Made);
    if IsKnown then
    begin
      if not (Made is THTMLElement) then
        Why := '-'
      else if Made.Attributes.Size > 0 then
        Why := 'The result must not have attributes'
      else if Made.FirstChild <> nil then
        Why := 'The result must not have children'
      else if Made.ParentNode <> nil then
        Why := 'The result must not have a parent'
      else if Made.GetDocument <> Document then
        Why := 'The result must be in the same document'
      else if Made.LocalName <> Name.LocalName then
        Why := 'The result must have the same localName';
      if Why <> '' then
      begin
        if Why = '-' then
          CaughtException := NewTypeError('The result must implement HTMLElement interface')
        else
          CaughtException := NewDOMException(TDOMExceptionCode.kNotSupportedError, Why);
        IsKnown := False;
      end;
    end;
    if IsKnown then
      Exit(Made);
    { It has thrown: the script that wanted the element hears nothing of that, but the page does, and the element is an
      unknown one. }
    ReportNow(D.Realm);
    Result := Document.CreateElement(Name);
    Result.CustomState := kFailedElement;
    Exit;
  end;
  Result := Document.CreateElement(Name);
  Result.IsValue := TAtomicString.Create(IsValue);
  if (IsValue <> '') and Result.IsHTMLElement then
    Result.CustomState := kUndefinedElement;
  if Registry <> RegistryOfDocument(Document) then
    SetRegistryOfElement(Result, Registry);
  if D <> nil then
    if IsNow then
      Upgrade(Result, D)
    else
      EnqueueUpgrade(Result, D);
end;

function CreateElementIn(Document: TDocument; const Name: TQualifiedName): TElement;
begin
  Result := CreateElementFor(Document, Name, '', True, RegistryOfDocument(Document));
end;

{ Constructors run while the parser waits. They must not write into the page (WriteBans), and all that waits is run
  before. }
function ParsedElement(Document: TDocument; Parent: TContainerNode; const Name: TQualifiedName;
  const Attributes: TAttributes; IsFragment: Boolean): TElement;
var
  IsValue: UnicodeString;
  A: TAttribute;
  Registry: TCustomElementRegistry;
begin
  IsValue := '';
  for A in Attributes do
    if A.Name.Matches(kIsAttr) then
      IsValue := A.Value;
  Registry := RegistryOfNode(Parent);
  if IsFragment or (Document.Realm = nil) then
  begin
    Result := CreateElementFor(Document, Name, IsValue, False, Registry);
    Result.ParserSetAttributes(Attributes);
    Exit;
  end;
  CheckpointIfIdle;
  Inc(Document.WriteBans);
  PushQueue;
  Result := CreateElementFor(Document, Name, IsValue, True, Registry);
  { Its class hears of each attribute. }
  if Result.CustomState = kCustomElement then
    for A in Attributes do
      Result.SetAttribute(A.Name, A.Value)
  else
    Result.ParserSetAttributes(Attributes);
  PopQueue;
  Dec(Document.WriteBans);
end;

{ --- the constructor that all these classes come from --- }

{ super() in the constructor of a class leads here. NewTarget is the class that was called with new. }
procedure ConstructCustom(C: TCall);
var
  D: TCustomElementDefinition;
  Element: TElement;
  Prototype, Wrapper: TTagged;
  I: LongInt;
  IsSet: Boolean;

  procedure AskPrototype;
  begin
    Prototype := GetProperty(C.NewTarget, InternalizeAscii('prototype'));
  end;

  procedure SetPrototype;
  begin
    IsSet := SetPrototypeOf(Wrapper, Prototype, TShouldThrow.kDontThrow);
  end;

begin
  D := nil;
  { one of a scoped registry, which is being made }
  for I := High(Reactions.Obj.Making) downto 0 do
    if (D = nil) and (Reactions.Obj.Making[I].Constructor_ = C.NewTarget) then
      D := Reactions.Obj.Making[I];
  if D = nil then
    D := RegistryOfRealm(C.Realm).FindConstructor(C.NewTarget);
  { new HTMLElement() itself is not allowed. }
  if (D = nil) or (C.NewTarget = C.ThisValue) then
  begin
    C.ThrowType('Illegal constructor');
    Exit;
  end;
  { Does the class come from the right one? A button that is extended must come from HTMLButtonElement. }
  if D.Name = D.LocalName then
  begin
    if C.Interface_ <> iHTMLElement then
    begin
      C.ThrowType('Illegal constructor: autonomous custom elements must extend HTMLElement');
      Exit;
    end;
  end
  else if kHTMLInterfaces[LookupHTMLTag(D.LocalName)] <> C.Interface_ then
  begin
    C.ThrowType('Illegal constructor: localName does not match the HTML element interface');
    Exit;
  end;
  if not TryRun(AskPrototype) then
  begin
    C.ThrowValue(CaughtException);
    Exit;
  end;
  { A class whose prototype is no object gets that of the interface. }
  if not IsReceiver(Prototype) then
    Prototype := RealmOfValue(C.NewTarget).PrototypeOf(C.Interface_);
  { new Class() of a script: a new element. }
  if D.Stack = nil then
  begin
    Element := DocumentOf(C.Realm).CreateElement(TQualifiedName.Create(NullAtom, D.LocalName, kXHTMLNamespaceURI));
    Element.CustomState := kCustomElement;
    Element.CustomDefinition := D;
    if D.Name <> D.LocalName then
      Element.IsValue := D.Name;
    if D.IsFormAssociated and Assigned(FormAssociatedUpgrade) then
      FormAssociatedUpgrade(Element);
  end
  else
  begin
    { Otherwise the element that is being upgraded. It can only be given out once. }
    Element := D.Stack[High(D.Stack)];
    if Element = nil then
    begin
      C.ThrowType('This instance is already constructed');
      Exit;
    end;
    D.Stack[High(D.Stack)] := nil;
  end;
  Wrapper := C.Realm.Wrap(Element);
  IsSet := False;
  if not TryRun(SetPrototype) then
    C.ThrowValue(CaughtException)
  else if not IsSet then
    C.ThrowType('Unable to call SetPrototype on this element')
  else
    C.ReturnValue(Wrapper);
end;

{ --- the registry --- }

procedure NewRegistry(C: TCall);
begin
  C.Return(TCustomElementRegistry.Create(C.Realm, True));
end;

{ customElements.define(name, class, options). All that the class has is asked for once, here, and everything can throw.
  Then all elements that wait for it are upgraded, and at last the promises of whenDefined() are fulfilled. }
procedure Define(C: TCall);
var
  Registry: TCustomElementRegistry;
  D: TCustomElementDefinition;
  Name, Extends: UnicodeString;
  F: TTagged;
  Document: TDocument;
  IsGood: Boolean;

  { a list of strings }
  function Strings(const Key: AnsiString): TNameArray;
  var
    V, List: TTagged;
    I: LongInt;
  begin
    Result := nil;
    V := GetProperty(F, InternalizeAscii(PAnsiChar(Key)));
    if V = UndefinedValue then
      Exit;
    if not IsReceiver(V) then
      Throw(NewTypeError('The provided value cannot be converted to a sequence.'));
    List := IterableToList(V);
    for I := 0 to FixedArray(List).Length - 1 do
      Insert(ToUnicodeString(ToString(FixedArray(List).Items[I])), Result, Length(Result));
  end;

  { Reads the class, in the order of the standard, since a script can watch it. }
  procedure Ask;
  var
    Prototype, V: TTagged;
    K: TCustomCallback;
    Text: UnicodeString;
  begin
    Prototype := GetProperty(F, InternalizeAscii('prototype'));
    if not IsReceiver(Prototype) then
      Throw(NewTypeError('constructor prototype is not an object'));
    for K := TCustomCallback.kConnected to TCustomCallback.kAttributeChanged do
    begin
      V := GetProperty(Prototype, InternalizeAscii(kCallbackNames[K]));
      if (V <> UndefinedValue) and not IsCallable(V) then
        Throw(NewTypeError('"' + UnicodeString(AnsiString(kCallbackNames[K])) + '" is not a callable object'));
      D.Callbacks[K] := V;
    end;
    if D.Callbacks[TCustomCallback.kAttributeChanged] <> UndefinedValue then
      D.Observed := Strings('observedAttributes');
    for Text in Strings('disabledFeatures') do
      if Text = 'internals' then
        D.DisablesInternals := True
      else if Text = 'shadow' then
        D.DisablesShadow := True;
    D.IsFormAssociated := ToBoolean(GetProperty(F, InternalizeAscii('formAssociated')));
    if D.IsFormAssociated then
      for K := TCustomCallback.kFormAssociated to TCustomCallback.kFormStateRestore do
      begin
        V := GetProperty(Prototype, InternalizeAscii(kCallbackNames[K]));
        if (V <> UndefinedValue) and not IsCallable(V) then
          Throw(NewTypeError('"' + UnicodeString(AnsiString(kCallbackNames[K])) + '" is not a callable object'));
        D.Callbacks[K] := V;
      end;
  end;

  { Finds the elements that wait. }
  procedure UpgradeAll(Document: TDocument);
  var
    Node: TNode;
  begin
    if Document = nil then
      Exit;
    Node := Document;
    while Node <> nil do
    begin
      if (Node is TElement) and (TElement(Node).CustomState = kUndefinedElement) and
        (TElement(Node).LocalName = D.LocalName) and ((D.Name = D.LocalName) or (TElement(Node).IsValue = D.Name)) and
        (RegistryOfNode(Node) = Registry) then
        EnqueueUpgrade(TElement(Node), D);
      Node := NextNodeInShadow(Node, nil);
    end;
  end;

  { There is at most one promise for each name. }
  procedure ResolveWaiting;
  var
    I: LongInt;
    P: TTagged;
  begin
    for I := 0 to High(Registry.FWaitingNames) do
      if Registry.FWaitingNames[I] = Name then
      begin
        P := Registry.FWaitingPromises[I];
        Delete(Registry.FWaitingNames, I, 1);
        Delete(Registry.FWaitingPromises, I, 1);
        ResolvePromise(P, F);
        Break;
      end;
  end;

begin
  Registry := TCustomElementRegistry(C.This);
  Name := C.Text(0);
  F := C.Value(1);
  { From here on the checks, each with its own error. }
  if not IsConstructor(F) then
  begin
    C.ThrowType('Failed to execute ''define'' on ''CustomElementRegistry'': The referenced constructor is not a ' +
      'constructor.');
    Exit;
  end;
  if not IsValidCustomElementName(Name) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '"' + Name + '" is not a valid custom element name');
    Exit;
  end;
  if Registry.Find(Name) <> nil then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'the name "' + Name + '" has already been used with this registry');
    Exit;
  end;
  if Registry.FindConstructor(F) <> nil then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'this constructor has already been used with this registry');
    Exit;
  end;
  D := TCustomElementDefinition.Create;
  D.Realm := RealmOfValue(F);
  D.Name := TAtomicString.Create(Name);
  D.LocalName := D.Name;
  D.Constructor_ := F;
  if (C.Args[2].Field('extends') <> nil) and not C.Args[2].Field('extends').IsNull then
  begin
    Extends := C.Args[2].FieldText('extends');
    if IsValidCustomElementName(Extends) then
    begin
      C.Throw(TDOMExceptionCode.kNotSupportedError, '"' + Extends + '" is a valid custom element name');
      Exit;
    end;
    D.LocalName := TAtomicString.Create(Extends);
    if kHTMLInterfaces[LookupHTMLTag(D.LocalName)] = iHTMLUnknownElement then
    begin
      C.Throw(TDOMExceptionCode.kNotSupportedError, '"' + Extends + '" is an HTMLUnknownElement');
      Exit;
    end;
  end;
  if Registry.FIsDefining then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'an element definition is already being processed');
    Exit;
  end;
  Registry.FIsDefining := True;
  { nothing else has it, so it needs a place where the garbage collector finds it }
  Insert(D, Reactions.Obj.Defining, Length(Reactions.Obj.Defining));
  IsGood := TryRun(Ask);
  Delete(Reactions.Obj.Defining, High(Reactions.Obj.Defining), 1);
  Registry.FIsDefining := False;
  if not IsGood then
  begin
    C.ThrowValue(CaughtException);
    Exit;
  end;
  Insert(D, Registry.FDefinitions, Length(Registry.FDefinitions));
  UpgradeAll(DocumentOf(C.Realm));
  for Document in Registry.Documents do
    if Document <> DocumentOf(C.Realm) then
      UpgradeAll(Document);
  if not TryRun(ResolveWaiting) then
    C.ThrowValue(CaughtException);
end;

{ customElements.get(name). }
procedure GetDefined(C: TCall);
var
  D: TCustomElementDefinition;
begin
  D := TCustomElementRegistry(C.This).Find(C.Text(0));
  if D = nil then
    C.ReturnValue(UndefinedValue)
  else
    C.ReturnValue(D.Constructor_);
end;

{ customElements.getName(class). }
procedure GetName(C: TCall);
var
  D: TCustomElementDefinition;
begin
  D := TCustomElementRegistry(C.This).FindConstructor(C.Value(0));
  if D = nil then
    C.ReturnNull
  else
    C.ReturnText(D.Name);
end;

{ Everybody who waits for the same name gets the same promise. }
procedure WhenDefined(C: TCall);
var
  Registry: TCustomElementRegistry;
  Promise: TTagged;
  I: LongInt;
begin
  Registry := TCustomElementRegistry(C.This);
  if not IsValidCustomElementName(C.Text(0)) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '"' + C.Text(0) + '" is not a valid custom element name');
    Exit;
  end;
  for I := 0 to High(Registry.FWaitingNames) do
    if Registry.FWaitingNames[I] = C.Text(0) then
    begin
      C.ReturnValue(Registry.FWaitingPromises[I]);
      Exit;
    end;
  Promise := NewPromise;
  C.ReturnValue(Promise);
  if Registry.Find(C.Text(0)) <> nil then
    ResolvePromise(Promise, Registry.Find(C.Text(0)).Constructor_)
  else
  begin
    Insert(C.Text(0), Registry.FWaitingNames, Length(Registry.FWaitingNames));
    Insert(Promise, Registry.FWaitingPromises, Length(Registry.FWaitingPromises));
  end;
end;

{ customElements.upgrade(node): also elements that are not in the page. }
procedure UpgradeTree(C: TCall);
var
  Node: TNode;
begin
  Node := TNode(C.Obj(0));
  while Node <> nil do
  begin
    if (Node is TElement) and (TElement(Node).CustomState = kUndefinedElement) and
      (RegistryOfNode(Node) = TCustomElementRegistry(C.This)) then
      TryToUpgrade(TElement(Node));
    Node := NextNodeInShadow(Node, TNode(C.Obj(0)));
  end;
end;

{ Gives a registry to everything below a node that has none yet. }
procedure Initialize_(C: TCall);
var
  Registry: TCustomElementRegistry;
  Root, Node: TNode;
begin
  Registry := TCustomElementRegistry(C.This);
  Root := TNode(C.Obj(0));
  if not Registry.IsScoped and ((Root is TDocument) or (RegistryOfDocument(Root.GetDocument) <> Registry)) then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'The registry provided is a global registry from another document');
    Exit;
  end;
  if RegistryOfNode(Root) = nil then
    if Root is TDocument then
      TDocument(Root).Registry := Registry
    else if Root is TShadowRoot then
    begin
      TShadowRoot(Root).KeepsRegistryNull := False;
      TShadowRoot(Root).Registry := Registry;
    end;
  Insert(Root.GetDocument, Registry.Documents, Length(Registry.Documents));
  Node := Root;
  while Node <> nil do
  begin
    if Node is TElement then
    begin
      if RegistryOfNode(Node) = nil then
        SetRegistryOfElement(TElement(Node), Registry);
      if RegistryOfNode(Node) = Registry then
        TryToUpgrade(TElement(Node));
    end;
    Node := NextNode(Node, Root);
  end;
end;

{ --- what the tree tells --- }

{ An element that comes into the page may find its class there. }
procedure Connected(Element: TElement);
begin
  if Element.CustomState = kUndefinedElement then
    TryToUpgrade(Element)
  else if Element.CustomDefinition <> nil then
    EnqueueCallback(Element, TCustomCallback.kConnected, []);
end;

procedure Disconnected(Element: TElement);
begin
  EnqueueCallback(Element, TCustomCallback.kDisconnected, []);
end;

procedure Adopted(Element: TElement; Old: TDocument);
begin
  EnqueueCallback(Element, TCustomCallback.kAdopted, [WrapObject(Old), WrapObject(Element.GetDocument)]);
end;

procedure GetRegistry(C: TCall);
begin
  C.Return(RegistryOfRealm(C.Realm));
end;

procedure RegisterCustomElements;
begin
  Getter(Window_customElements, GetRegistry);
  Reactions.Obj := TStack.Create;
  CreateParsedElement := ParsedElement;
  PushReactions := PushQueue;
  PopReactions := PopQueue;
  ConstructElement := ConstructCustom;
  DOMHooks.Connected := Connected;
  DOMHooks.Disconnected := Disconnected;
  DOMHooks.Adopted := Adopted;
  DOMHooks.CustomAttribute := AttributeChanged;
  Method(CustomElementRegistry_constructor, NewRegistry);
  Method(CustomElementRegistry_define, Define);
  Method(CustomElementRegistry_get, GetDefined);
  Method(CustomElementRegistry_getName, GetName);
  Method(CustomElementRegistry_whenDefined, WhenDefined);
  Method(CustomElementRegistry_upgrade, UpgradeTree);
  Method(CustomElementRegistry_initialize, Initialize_);
end;

end.
