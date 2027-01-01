{ blink.mutation_observer - tells scripts, a little later, what has changed in a tree. After core/dom/
  mutation_observer.*, mutation_observer_registration.*, mutation_record.* and mutation_observer_interest_group.* of
  Blink, Chromium 150.0.7871.323. Copyright (C) 2011 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit blink.mutation_observer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom, v8.objects;

type
  { What an observer wants to know, and how much of it. }
  TObserverOption = (kChildList, kAttributes, kCharacterData, kSubtree, kOldAttribute, kOldData, kHasFilter);
  TObserverOptions = set of TObserverOption;

  TMutationObserver = class;

  { An observer looks at a node with these options. It is kept with the node, so that a change finds it on the way up. }
  TRegistration = class(TGarbageCollected)
  public
    Observer: TMutationObserver;
    Node: TNode;
    Options: TObserverOptions;
    Filter: array of UnicodeString;
    { of a node that was taken out of a tree that is looked at: goes when the observer has been told }
    Source: TRegistration;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { One change. Which fields are filled depends on RecordType: childList, attributes or characterData. }
  TMutationRecord = class(TScriptWrappable)
  public
    RecordType: UnicodeString;
    Target: TNode;
    Added, Removed: TNodes;
    { TNodeList of blink.node_list, made when somebody looks }
    AddedList, RemovedList: TScriptWrappable;
    Previous, Next: TNode;
    AttributeName, AttributeNamespace, OldValue: UnicodeString;
    HasName, HasNamespace, HasOldValue: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TMutationRecords = array of TMutationRecord;

  TMutationObserver = class(TScriptWrappable)
  private
    { The nodes that it looks at, without keeping them alive. }
    FNodes: array of TNode;
    FRecords: TMutationRecords;
    { Observers are called in the order in which they were made. }
    FNumber: LongInt;
  public
    Realm: TRealm;
    Callback: TTagged;
    constructor Create(ARealm: TRealm; ACallback: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Observe(Node: TNode; Options: TObserverOptions; const Filter: array of UnicodeString);
    procedure Disconnect;
    function TakeRecords: TMutationRecords;
  end;

{ a slot shows other nodes: it gets an event together with the observers }
procedure EnqueueSlotChange(Slot: TSlotElement);
procedure RegisterMutationObservers;

implementation

uses
  blink.atomic_string, blink.event, blink.idl, blink.node_list, blink.qualified_name, v8.builtins, v8.install,
    v8.isolate, v8.js_objects,
  v8.promise, v8.roots;

type
  { Everything that the next microtask has to do. }
  TWaiting = class(TGarbageCollected)
    Observers: array of TMutationObserver;
    Slots: array of TSlotElement;
    IsQueued: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Waiting: TPersistent<TWaiting>;
  NotifyId, Created: LongInt;
  { As long as there are none, nothing is asked, so that pages without observers lose no time. }
  RegistrationCount: Int64;

procedure TWaiting.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Observers) do
    Visitor.Trace(Observers[I]);
  for I := 0 to High(Slots) do
    Visitor.Trace(Slots[I]);
end;

procedure TRegistration.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Observer);
  Visitor.Trace(Node);
  Visitor.Trace(Source);
end;

procedure TMutationRecord.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(AddedList);
  Visitor.Trace(RemovedList);
  Visitor.Trace(Previous);
  Visitor.Trace(Next);
  for I := 0 to High(Added) do
    Visitor.Trace(Added[I]);
  for I := 0 to High(Removed) do
    Visitor.Trace(Removed[I]);
end;

function TMutationRecord.IdlInterface: LongInt;
begin
  Result := iMutationRecord;
end;

{ Each gets the next number. }
constructor TMutationObserver.Create(ARealm: TRealm; ACallback: TTagged);
begin
  Realm := ARealm;
  Callback := ACallback;
  Inc(Created);
  FNumber := Created;
end;

procedure TMutationObserver.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Callback);
  Visitor.Trace(Realm);
  { the nodes keep the observer, but not the other way round }
  for I := High(FNodes) downto 0 do
    Visitor.TraceWeak(FNodes[I]);
  for I := 0 to High(FRecords) do
    Visitor.Trace(FRecords[I]);
end;

function TMutationObserver.IdlInterface: LongInt;
begin
  Result := iMutationObserver;
end;

{ Gives away what has not been told yet. }
function TMutationObserver.TakeRecords: TMutationRecords;
begin
  Result := FRecords;
  FRecords := nil;
end;

{ Takes out the registrations of the observer from a node; if OnlyTransient, only those that were added for a node that
  was taken out of the tree; with Source, only those that come from that one. }
procedure RemoveFrom(Node: TNode; Observer: TMutationObserver; OnlyTransient: Boolean; Source: TRegistration = nil);
var
  I: LongInt;
  R: TRegistration;
begin
  if Node.Extras = nil then
    Exit;
  for I := High(Node.Extras.Observers) downto 0 do
  begin
    R := TRegistration(Node.Extras.Observers[I]);
    if (R.Observer = Observer) and (not OnlyTransient or (R.Source <> nil)) and ((Source = nil) or
      (R.Source = Source)) then
    begin
      Delete(Node.Extras.Observers, I, 1);
      Dec(RegistrationCount);
    end;
  end;
end;

{ Looking at the same node twice only changes the options. Then those that came from the old ones go. }
procedure TMutationObserver.Observe(Node: TNode; Options: TObserverOptions; const Filter: array of UnicodeString);
var
  R: TRegistration;
  I: LongInt;
  Other: TNode;
begin
  R := nil;
  if Node.Extras <> nil then
    for I := 0 to High(Node.Extras.Observers) do
      if (TRegistration(Node.Extras.Observers[I]).Observer = Self) and
        (TRegistration(Node.Extras.Observers[I]).Source = nil) then
        R := TRegistration(Node.Extras.Observers[I]);
  if R = nil then
  begin
    R := TRegistration.Create;
    R.Observer := Self;
    R.Node := Node;
    Insert(TGarbageCollected(R), Node.EnsureExtras.Observers, Length(Node.Extras.Observers));
    Insert(Node, FNodes, Length(FNodes));
    Inc(RegistrationCount);
  end
  else
    for Other in FNodes do
      if Other <> nil then
        RemoveFrom(Other, Self, True, R);
  { In both cases these are the options from now on. }
  R.Options := Options;
  SetLength(R.Filter, Length(Filter));
  for I := 0 to High(Filter) do
    R.Filter[I] := Filter[I];
end;

{ It looks at nothing any more, and what it has not told yet is lost. }
procedure TMutationObserver.Disconnect;
var
  Node: TNode;
begin
  for Node in FNodes do
    if Node <> nil then
      RemoveFrom(Node, Self, False);
  FNodes := nil;
  FRecords := nil;
end;

{ Does the observer still look at this node? }
function HasRegistration(Node: TNode; Observer: TMutationObserver): Boolean;
var
  O: TGarbageCollected;
begin
  if Node.Extras <> nil then
    for O in Node.Extras.Observers do
      if TRegistration(O).Observer = Observer then
        Exit(True);
  Result := False;
end;

{ --- telling --- }

{ The microtask: calls all observers for which there is something, and then sends the events of slots. }
procedure Notify;
var
  Observers: array of TMutationObserver;
  Slots: array of TSlotElement;
  Records: TMutationRecords;
  O, Other: TMutationObserver;
  Slot: TSlotElement;
  Node: TNode;
  I, J: LongInt;
  List, This: TTagged;
  Objects: array of TScriptWrappable;
begin
  { All is taken off first, as those that are called may change the tree again and need a new microtask. }
  Waiting.Obj.IsQueued := False;
  Observers := Waiting.Obj.Observers;
  Waiting.Obj.Observers := nil;
  Slots := Waiting.Obj.Slots;
  Waiting.Obj.Slots := nil;
  for Slot in Slots do
    Slot.SetFlag(kNeedsSlotEventFlag, False);
  { in the order in which they were made }
  for I := 1 to High(Observers) do
  begin
    Other := Observers[I];
    J := I - 1;
    while (J >= 0) and (Observers[J].FNumber > Other.FNumber) do
    begin
      Observers[J + 1] := Observers[J];
      Dec(J);
    end;
    Observers[J + 1] := Other;
  end;
  for O in Observers do
  begin
    { What was added for nodes that were taken out has done its duty now. }
    Records := O.TakeRecords;
    for I := High(O.FNodes) downto 0 do
    begin
      Node := O.FNodes[I];
      if Node <> nil then
        RemoveFrom(Node, O, True);
      if (Node = nil) or not HasRegistration(Node, O) then
        Delete(O.FNodes, I, 1);
    end;
    if Records = nil then
      Continue;
    SetLength(Objects, Length(Records));
    for I := 0 to High(Records) do
      Objects[I] := Records[I];
    { The function gets the list and the observer, which is also its this. }
    List := ArrayOfObjects(O.Realm, Objects);
    This := O.Realm.Wrap(O);
    CallAndReport(O.Realm, O.Callback, This, [List, This]);
  end;
  for Slot in Slots do
    Slot.DispatchEvent(TEvent.Create('slotchange', True));
end;

{ What V8 calls as a function. }
function NotifyTask(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  Notify;
end;

{ One microtask is enough for all. }
procedure QueueTask(Realm: TRealm);
var
  Saved: TTagged;
begin
  if Waiting.Obj.IsQueued or (Realm = nil) then
    Exit;
  Waiting.Obj.IsQueued := True;
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  if NotifyId = 0 then
    NotifyId := RegisterBuiltin(NotifyTask);
  EnqueueMicrotask(NewBuiltinClosure(NotifyId, EmptyString, 0, 0));
  CurrentNativeContext := Saved;
end;

{ Only one event for a slot, however often it changed. }
procedure EnqueueSlotChange(Slot: TSlotElement);
begin
  if Slot.GetFlag(kNeedsSlotEventFlag) or (Slot.GetDocument.Realm = nil) then
    Exit;
  Slot.SetFlag(kNeedsSlotEventFlag);
  Insert(Slot, Waiting.Obj.Slots, Length(Waiting.Obj.Slots));
  QueueTask(Slot.GetDocument.Realm);
end;

{ Puts the observer on the list of the next microtask, once. }
procedure EnsureCalled(Observer: TMutationObserver);
var
  O: TMutationObserver;
begin
  QueueTask(Observer.Realm);
  for O in Waiting.Obj.Observers do
    if O = Observer then
      Exit;
  Insert(Observer, Waiting.Obj.Observers, Length(Waiting.Obj.Observers));
end;

{ One more change for this observer. }
procedure Enqueue(Observer: TMutationObserver; R: TMutationRecord);
begin
  Insert(R, Observer.FRecords, Length(Observer.FRecords));
  EnsureCalled(Observer);
end;

type
  TInterested = record
    Observer: TMutationObserver;
    WantsOld: Boolean;
  end;
  TInterestedList = array of TInterested;

{ Who wants to know of a change of this kind, at the node or above it. Each one once, with whether it also wants the old
  value. }
function Interested(Target: TNode; Kind, Old: TObserverOption; const Name: UnicodeString;
  HasNamespace: Boolean): TInterestedList;
var
  Node: TNode;
  O: TGarbageCollected;
  R: TRegistration;
  I: LongInt;
  Fits: Boolean;
  Wanted: UnicodeString;
begin
  Result := nil;
  Node := Target;
  while Node <> nil do
  begin
    if Node.Extras <> nil then
      for O in Node.Extras.Observers do
      begin
        R := TRegistration(O);
        { Above the node only those that look at all that is below them. }
        if not (Kind in R.Options) or ((Node <> Target) and not (TObserverOption.kSubtree in R.Options)) then
          Continue;
        { With a list of names, only these, and only those without a namespace. }
        if (Kind = TObserverOption.kAttributes) and (TObserverOption.kHasFilter in R.Options) then
        begin
          Fits := False;
          for Wanted in R.Filter do
            if (Wanted = Name) and not HasNamespace then
              Fits := True;
          if not Fits then
            Continue;
        end;
        I := 0;
        while (I < Length(Result)) and (Result[I].Observer <> R.Observer) do
          Inc(I);
        { The same observer may be found more than once on the way up. }
        if I = Length(Result) then
        begin
          SetLength(Result, I + 1);
          Result[I].Observer := R.Observer;
          Result[I].WantsOld := False;
        end;
        if Old in R.Options then
          Result[I].WantsOld := True;
      end;
    Node := Node.ParentNode;
  end;
end;

{ Children came or went. The tree calls this after it. }
procedure ChildListChanged(Target: TNode; const Added, Removed: TNodes; Previous, Next: TNode);
var
  List: TInterestedList;
  R: TMutationRecord;
  I: LongInt;
begin
  if RegistrationCount = 0 then
    Exit;
  List := Interested(Target, TObserverOption.kChildList, TObserverOption.kChildList, '', False);
  if List = nil then
    Exit;
  { one for all of them }
  R := TMutationRecord.Create;
  R.RecordType := 'childList';
  R.Target := Target;
  R.Added := Copy(Added);
  R.Removed := Copy(Removed);
  R.Previous := Previous;
  R.Next := Next;
  for I := 0 to High(List) do
    Enqueue(List[I].Observer, R);
end;

{ An attribute is about to change, so that Old is still there. Each observer gets a record of its own, as not all of
  them want the old value. }
procedure AttributeWillChange(Target: TElement; const Name: TQualifiedName; const Old: UnicodeString;
  WasNull: Boolean);
var
  List: TInterestedList;
  R: TMutationRecord;
  I: LongInt;
begin
  if RegistrationCount = 0 then
    Exit;
  List := Interested(Target, TObserverOption.kAttributes, TObserverOption.kOldAttribute, Name.LocalName.Text,
    not Name.NamespaceURI.IsEmpty);
  for I := 0 to High(List) do
  begin
    R := TMutationRecord.Create;
    R.RecordType := 'attributes';
    R.Target := Target;
    R.HasName := True;
    R.AttributeName := Name.LocalName;
    R.AttributeNamespace := Name.NamespaceURI;
    R.HasNamespace := R.AttributeNamespace <> '';
    if List[I].WantsOld and not WasNull then
    begin
      R.HasOldValue := True;
      R.OldValue := Old;
    end;
    Enqueue(List[I].Observer, R);
  end;
end;

{ The same for the text in a text or a comment. }
procedure DataWillChange(Target: TNode; const Old: UnicodeString);
var
  List: TInterestedList;
  R: TMutationRecord;
  I: LongInt;
begin
  if RegistrationCount = 0 then
    Exit;
  List := Interested(Target, TObserverOption.kCharacterData, TObserverOption.kOldData, '', False);
  for I := 0 to High(List) do
  begin
    R := TMutationRecord.Create;
    R.RecordType := 'characterData';
    R.Target := Target;
    R.HasOldValue := List[I].WantsOld;
    if List[I].WantsOld then
      R.OldValue := Old;
    Enqueue(List[I].Observer, R);
  end;
end;

{ A node is taken out of a tree that somebody looks at. Until the observers have been called, changes in it still count,
  so it gets registrations of its own that last until then. }
procedure KeepLooking(Node: TNode; Parent: TContainerNode);
var
  P: TNode;
  O, Added: TRegistration;
  Item: TGarbageCollected;
begin
  if RegistrationCount = 0 then
    Exit;
  P := Parent;
  while P <> nil do
  begin
    if P.Extras <> nil then
      for Item in Copy(P.Extras.Observers) do
      begin
        O := TRegistration(Item);
        if not (TObserverOption.kSubtree in O.Options) then
          Continue;
        Added := TRegistration.Create;
        Added.Observer := O.Observer;
        Added.Node := Node;
        Added.Options := O.Options;
        Added.Filter := Copy(O.Filter);
        { Those of a tree that was taken out before point to the first one. }
        Added.Source := O;
        if O.Source <> nil then
          Added.Source := O.Source;
        Insert(TGarbageCollected(Added), Node.EnsureExtras.Observers, Length(Node.Extras.Observers));
        Insert(Node, O.Observer.FNodes, Length(O.Observer.FNodes));
        Inc(RegistrationCount);
        { it goes when the observer is called next, even if nothing else has happened }
        if Waiting.Obj <> nil then
          EnsureCalled(O.Observer);
      end;
    P := P.ParentNode;
  end;
end;

{ --- for scripts --- }

{ new MutationObserver(function) }
procedure NewObserver(C: TCall);
begin
  C.Return(TMutationObserver.Create(C.Realm, C.Value(0)));
end;

{ observer.observe(node, options): reads the options and checks whether they make sense together. }
procedure Observe_(C: TCall);
var
  D, List: PIdlValue;
  Options: TObserverOptions;
  Filter: array of UnicodeString;
  I: LongInt;

  { what is not said follows from what is }
  function IsOn(Name: PAnsiChar; Fallback: Boolean): Boolean;
  begin
    if D.Field(Name) = nil then
      Exit(Fallback);
    Result := D.FieldFlag(Name);
  end;

begin
  D := C.Args[1];
  Options := [];
  Filter := nil;
  List := D.Field('attributeFilter');
  { Asking for old values or for some names means that one wants to know of attributes at all. }
  if IsOn('childList', False) then
    Include(Options, TObserverOption.kChildList);
  if IsOn('attributes', (D.Field('attributeOldValue') <> nil) or (List <> nil)) then
    Include(Options, TObserverOption.kAttributes);
  if IsOn('characterData', D.Field('characterDataOldValue') <> nil) then
    Include(Options, TObserverOption.kCharacterData);
  if IsOn('subtree', False) then
    Include(Options, TObserverOption.kSubtree);
  if IsOn('attributeOldValue', False) then
    Include(Options, TObserverOption.kOldAttribute);
  if IsOn('characterDataOldValue', False) then
    Include(Options, TObserverOption.kOldData);
  if List <> nil then
  begin
    Include(Options, TObserverOption.kHasFilter);
    SetLength(Filter, Length(List.Items));
    for I := 0 to High(Filter) do
      Filter[I] := List.Items[I].Text;
  end;
  if Options * [TObserverOption.kChildList, TObserverOption.kAttributes, TObserverOption.kCharacterData] = [] then
    C.ThrowType('The options object must set at least one of ''attributes'', ''characterData'', or ''childList'' ' +
      'to true.')
  else if not (TObserverOption.kAttributes in Options) and (TObserverOption.kOldAttribute in Options) then
    C.ThrowType('The options object may only set ''attributeOldValue'' to true when ''attributes'' is true or not ' +
      'present.')
  else if not (TObserverOption.kAttributes in Options) and (TObserverOption.kHasFilter in Options) then
    C.ThrowType('The options object may only set ''attributeFilter'' when ''attributes'' is true or not present.')
  else if not (TObserverOption.kCharacterData in Options) and (TObserverOption.kOldData in Options) then
    C.ThrowType('The options object may only set ''characterDataOldValue'' to true when ''characterData'' is true ' +
      'or not present.')
  else
    TMutationObserver(C.This).Observe(TNode(C.Obj(0)), Options, Filter);
end;

procedure Disconnect_(C: TCall);
begin
  TMutationObserver(C.This).Disconnect;
end;

{ observer.takeRecords() }
procedure TakeRecords_(C: TCall);
var
  Objects: array of TScriptWrappable;
  R: TMutationRecords;
  I: LongInt;
begin
  Objects := nil;
  R := TMutationObserver(C.This).TakeRecords;
  SetLength(Objects, Length(R));
  for I := 0 to High(R) do
    Objects[I] := R[I];
  C.ReturnObjects(Objects);
end;

procedure GetType(C: TCall);
begin
  C.ReturnText(TMutationRecord(C.This).RecordType);
end;

procedure GetTarget(C: TCall);
begin
  C.Return(TMutationRecord(C.This).Target);
end;

{ Always the same list for the same record. }
procedure GetAdded(C: TCall);
var
  R: TMutationRecord;
begin
  R := TMutationRecord(C.This);
  if R.AddedList = nil then
    R.AddedList := TNodeList.Create(R.Added);
  C.Return(R.AddedList);
end;

procedure GetRemoved(C: TCall);
var
  R: TMutationRecord;
begin
  R := TMutationRecord(C.This);
  if R.RemovedList = nil then
    R.RemovedList := TNodeList.Create(R.Removed);
  C.Return(R.RemovedList);
end;

procedure GetPrevious(C: TCall);
begin
  C.Return(TMutationRecord(C.This).Previous);
end;

procedure GetNext(C: TCall);
begin
  C.Return(TMutationRecord(C.This).Next);
end;

procedure GetName(C: TCall);
begin
  C.ReturnTextOrNull(TMutationRecord(C.This).AttributeName, not TMutationRecord(C.This).HasName);
end;

procedure GetNamespace(C: TCall);
begin
  C.ReturnTextOrNull(TMutationRecord(C.This).AttributeNamespace, not TMutationRecord(C.This).HasNamespace);
end;

procedure GetOldValue(C: TCall);
begin
  C.ReturnTextOrNull(TMutationRecord(C.This).OldValue, not TMutationRecord(C.This).HasOldValue);
end;

{ Hangs itself into the tree. }
procedure RegisterMutationObservers;
begin
  Waiting.Obj := TWaiting.Create;
  DOMHooks.ChildListChanged := ChildListChanged;
  DOMHooks.AttributeWillChange := AttributeWillChange;
  DOMHooks.DataWillChange := DataWillChange;
  DOMHooks.SlotChanged := EnqueueSlotChange;
  KeepObserving := KeepLooking;
  Method(MutationObserver_constructor, NewObserver);
  Method(MutationObserver_observe, Observe_);
  Method(MutationObserver_disconnect, Disconnect_);
  Method(MutationObserver_takeRecords, TakeRecords_);
  Getter(MutationRecord_type, GetType);
  Getter(MutationRecord_target, GetTarget);
  Getter(MutationRecord_addedNodes, GetAdded);
  Getter(MutationRecord_removedNodes, GetRemoved);
  Getter(MutationRecord_previousSibling, GetPrevious);
  Getter(MutationRecord_nextSibling, GetNext);
  Getter(MutationRecord_attributeName, GetName);
  Getter(MutationRecord_attributeNamespace, GetNamespace);
  Getter(MutationRecord_oldValue, GetOldValue);
end;

end.
