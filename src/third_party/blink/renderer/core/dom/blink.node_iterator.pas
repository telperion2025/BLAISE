{ blink.node_iterator - NodeIterator and TreeWalker, which show a script some of the nodes of a tree. After
  core/dom/node_iterator.*, node_iterator_base.* and tree_walker.* of Blink, Chromium 150.0.7871.323. Copyright (C)
  1999 Lars Knoll, 2000 Frederik Holljen, 2001 Peter Kelly, 2004-2009 Apple Inc. and others. Pascal version copyright
  (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.node_iterator;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  TFilterResult = (kFilterThrew, kFilterAccept, kFilterReject, kFilterSkip);

  TNodeTraversal = class(TScriptWrappable)
  private
    FIsActive: Boolean;
  public
    Root: TNode;
    WhatToShow: LongWord;
    { a function or an object of a script, or null }
    Filter: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function Accept(C: TCall; Node: TNode): TFilterResult;
  end;

  TNodeIterator = class(TNodeTraversal)
  private
    FNext, FPrevious: TNodeIterator;
    FReference: TNode;
    FIsBefore: Boolean;
    procedure Go(C: TCall; Forward: Boolean);
  public
    constructor Create(ARoot: TNode; AWhat: LongWord; AFilter: TTagged);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TTreeWalker = class(TNodeTraversal)
  public
    Current: TNode;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

procedure RegisterTraversals;

implementation

uses
  v8.builtins, v8.dictionary, v8.execution, v8.install, v8.isolate, v8.js_objects, v8.object_, v8.roots, v8.string_,
    blink.idl,
  blink.range;

var
  Iterators: TNodeIterator;

{ --- TNodeTraversal --- }

procedure TNodeTraversal.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Root);
  Visitor.TraceValue(Filter);
end;

function TNodeTraversal.Accept(C: TCall; Node: TNode): TFilterResult;
var
  F, This, V: TTagged;
  Answer: LongInt;

  procedure Convert;
  begin
    Answer := ToInt32(V) and $FFFF;
  end;

begin
  if FIsActive then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Filter function can''t be recursive');
    Exit(TFilterResult.kFilterThrew);
  end;
  if WhatToShow and (1 shl (Ord(Node.GetNodeType) - 1)) = 0 then
    Exit(TFilterResult.kFilterSkip);
  if not IsReceiver(Filter) then
    Exit(TFilterResult.kFilterAccept);
  FIsActive := True;
  if not CallbackFunction(RealmOfValue(Filter), Filter, 'acceptNode', F, This) or
    not CallScript(RealmOfValue(Filter), F, This, [WrapObject(Node)], V) or not TryRun(Convert) then
  begin
    FIsActive := False;
    C.ThrowValue(CaughtException);
    Exit(TFilterResult.kFilterThrew);
  end;
  FIsActive := False;
  if Answer = 1 then
    Result := TFilterResult.kFilterAccept
  else if Answer = 2 then
    Result := TFilterResult.kFilterReject
  else
    Result := TFilterResult.kFilterSkip;
end;

{ --- TNodeIterator --- }

constructor TNodeIterator.Create(ARoot: TNode; AWhat: LongWord; AFilter: TTagged);
begin
  Root := ARoot;
  WhatToShow := AWhat;
  Filter := AFilter;
  FReference := ARoot;
  FIsBefore := True;
  FNext := Iterators;
  if Iterators <> nil then
    Iterators.FPrevious := Self;
  Iterators := Self;
end;

destructor TNodeIterator.Destroy;
begin
  if FPrevious <> nil then
    FPrevious.FNext := FNext
  else
    Iterators := FNext;
  if FNext <> nil then
    FNext.FPrevious := FPrevious;
  inherited Destroy;
end;

procedure TNodeIterator.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FReference);
end;

function TNodeIterator.IdlInterface: LongInt;
begin
  Result := iNodeIterator;
end;

procedure TNodeIterator.Go(C: TCall; Forward: Boolean);
var
  Node: TNode;
  Before: Boolean;
begin
  Node := FReference;
  Before := FIsBefore;
  repeat
    if Forward = Before then
      Before := not Before
    else
    begin
      if Forward then
        Node := NextNode(Node, Root)
      else if Node = Root then
        Node := nil
      else
        Node := PreviousNode(Node);
      if Node = nil then
      begin
        C.ReturnNull;
        Exit;
      end;
    end;
    case Accept(C, Node) of
      TFilterResult.kFilterThrew:
        Exit;
      TFilterResult.kFilterAccept:
        Break;
    end;
  until False;
  FReference := Node;
  FIsBefore := Before;
  C.Return(Node);
end;

{ a node goes from the tree }
procedure Removing(Node: TNode);
var
  I: TNodeIterator;
  Next: TNode;
begin
  I := Iterators;
  while I <> nil do
  begin
    if Node.Contains(I.FReference) and not Node.Contains(I.Root) and I.Root.Contains(Node) then
    begin
      Next := nil;
      if I.FIsBefore then
      begin
        Next := NextNodeSkippingChildren(Node, I.Root);
        if Next = nil then
          I.FIsBefore := False;
      end;
      if Next = nil then
        Next := PreviousNode(Node);
      I.FReference := Next;
    end;
    I := I.FNext;
  end;
end;

procedure GetRoot(C: TCall); begin C.Return(TNodeTraversal(C.This).Root); end;
procedure GetWhat(C: TCall); begin C.ReturnNumber(TNodeTraversal(C.This).WhatToShow); end;
procedure GetReference(C: TCall); begin C.Return(TNodeIterator(C.This).FReference); end;
procedure GetBefore(C: TCall); begin C.ReturnFlag(TNodeIterator(C.This).FIsBefore); end;
procedure IteratorNext(C: TCall); begin TNodeIterator(C.This).Go(C, True); end;
procedure IteratorPrevious(C: TCall); begin TNodeIterator(C.This).Go(C, False); end;
procedure Detach(C: TCall); begin end;

procedure GetFilter(C: TCall);
begin
  if IsReceiver(TNodeTraversal(C.This).Filter) then
    C.ReturnValue(TNodeTraversal(C.This).Filter)
  else
    C.ReturnNull;
end;

{ --- TTreeWalker --- }

procedure TTreeWalker.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Current);
end;

function TTreeWalker.IdlInterface: LongInt;
begin
  Result := iTreeWalker;
end;

procedure GetCurrent(C: TCall); begin C.Return(TTreeWalker(C.This).Current); end;
procedure SetCurrent(C: TCall); begin TTreeWalker(C.This).Current := TNode(C.Obj(0)); end;

procedure Found(C: TCall; Node: TNode);
begin
  TTreeWalker(C.This).Current := Node;
  C.Return(Node);
end;

procedure WalkParent(C: TCall);
var
  W: TTreeWalker;
  Node: TNode;
begin
  C.ReturnNull;
  W := TTreeWalker(C.This);
  Node := W.Current;
  while (Node <> nil) and (Node <> W.Root) do
  begin
    Node := Node.ParentNode;
    if Node <> nil then
      case W.Accept(C, Node) of
        TFilterResult.kFilterThrew:
          Exit;
        TFilterResult.kFilterAccept:
          begin
            Found(C, Node);
            Exit;
          end;
      end;
  end;
end;

function Child(Node: TNode; First: Boolean): TNode;
begin
  if First then
    Result := Node.FirstChild
  else
    Result := Node.LastChild;
end;

function Sibling(Node: TNode; Next: Boolean): TNode;
begin
  if Next then
    Result := Node.NextSibling
  else
    Result := Node.PreviousSibling;
end;

procedure WalkChildren(C: TCall; First: Boolean);
var
  W: TTreeWalker;
  Node, Parent: TNode;
begin
  C.ReturnNull;
  W := TTreeWalker(C.This);
  Node := Child(W.Current, First);
  while Node <> nil do
  begin
    case W.Accept(C, Node) of
      TFilterResult.kFilterThrew:
        Exit;
      TFilterResult.kFilterAccept:
        begin
          Found(C, Node);
          Exit;
        end;
      TFilterResult.kFilterSkip:
        if Node.FirstChild <> nil then
        begin
          Node := Child(Node, First);
          Continue;
        end;
    end;
    while Node <> nil do
    begin
      if Sibling(Node, First) <> nil then
      begin
        Node := Sibling(Node, First);
        Break;
      end;
      Parent := Node.ParentNode;
      if (Parent = nil) or (Parent = W.Root) or (Parent = W.Current) then
        Exit;
      Node := Parent;
    end;
  end;
end;

procedure WalkSiblings(C: TCall; Next: Boolean);
var
  W: TTreeWalker;
  Node, Other: TNode;
  R: TFilterResult;
begin
  C.ReturnNull;
  W := TTreeWalker(C.This);
  Node := W.Current;
  if Node = W.Root then
    Exit;
  repeat
    Other := Sibling(Node, Next);
    while Other <> nil do
    begin
      Node := Other;
      R := W.Accept(C, Node);
      if R = TFilterResult.kFilterThrew then
        Exit;
      if R = TFilterResult.kFilterAccept then
      begin
        Found(C, Node);
        Exit;
      end;
      Other := Child(Node, Next);
      if (R = TFilterResult.kFilterReject) or (Other = nil) then
        Other := Sibling(Node, Next);
    end;
    Node := Node.ParentNode;
    if (Node = nil) or (Node = W.Root) then
      Exit;
    if W.Accept(C, Node) in [TFilterResult.kFilterAccept, TFilterResult.kFilterThrew] then
      Exit;
  until False;
end;

procedure WalkNext(C: TCall);
var
  W: TTreeWalker;
  Node, Other: TNode;
  R: TFilterResult;
begin
  C.ReturnNull;
  W := TTreeWalker(C.This);
  Node := W.Current;
  R := TFilterResult.kFilterAccept;
  repeat
    while (R <> TFilterResult.kFilterReject) and (Node.FirstChild <> nil) do
    begin
      Node := Node.FirstChild;
      R := W.Accept(C, Node);
      if R = TFilterResult.kFilterThrew then
        Exit;
      if R = TFilterResult.kFilterAccept then
      begin
        Found(C, Node);
        Exit;
      end;
    end;
    Other := nil;
    while Node <> nil do
    begin
      if Node = W.Root then
        Exit;
      Other := Node.NextSibling;
      if Other <> nil then
        Break;
      Node := Node.ParentNode;
    end;
    if Other = nil then
      Exit;
    Node := Other;
    R := W.Accept(C, Node);
    if R = TFilterResult.kFilterThrew then
      Exit;
    if R = TFilterResult.kFilterAccept then
    begin
      Found(C, Node);
      Exit;
    end;
  until False;
end;

procedure WalkPrevious(C: TCall);
var
  W: TTreeWalker;
  Node, Other: TNode;
  R: TFilterResult;
begin
  C.ReturnNull;
  W := TTreeWalker(C.This);
  Node := W.Current;
  while Node <> W.Root do
  begin
    Other := Node.PreviousSibling;
    while Other <> nil do
    begin
      Node := Other;
      R := W.Accept(C, Node);
      while (R <> TFilterResult.kFilterReject) and (R <> TFilterResult.kFilterThrew) and (Node.LastChild <> nil) do
      begin
        Node := Node.LastChild;
        R := W.Accept(C, Node);
      end;
      if R = TFilterResult.kFilterThrew then
        Exit;
      if R = TFilterResult.kFilterAccept then
      begin
        Found(C, Node);
        Exit;
      end;
      Other := Node.PreviousSibling;
    end;
    if (Node = W.Root) or (Node.ParentNode = nil) then
      Exit;
    Node := Node.ParentNode;
    case W.Accept(C, Node) of
      TFilterResult.kFilterThrew:
        Exit;
      TFilterResult.kFilterAccept:
        begin
          Found(C, Node);
          Exit;
        end;
    end;
  end;
end;

procedure WalkFirstChild(C: TCall); begin WalkChildren(C, True); end;
procedure WalkLastChild(C: TCall); begin WalkChildren(C, False); end;
procedure WalkNextSibling(C: TCall); begin WalkSiblings(C, True); end;
procedure WalkPreviousSibling(C: TCall); begin WalkSiblings(C, False); end;

procedure CreateNodeIterator(C: TCall);
begin
  C.Return(TNodeIterator.Create(TNode(C.Obj(0)), LongWord(C.Int(1)), C.Value(2)));
end;

procedure CreateTreeWalker(C: TCall);
var
  W: TTreeWalker;
begin
  W := TTreeWalker.Create;
  W.Root := TNode(C.Obj(0));
  W.Current := W.Root;
  W.WhatToShow := LongWord(C.Int(1));
  W.Filter := C.Value(2);
  C.Return(W);
end;

function CallNodeFilter(const Args: TArguments): TTagged;
begin
  Result := UndefinedValue;
  Throw(NewTypeError('Illegal constructor'));
end;

{ a callback interface is only a place for its constants }
procedure AddNodeFilter(Realm: TRealm; Global: TTagged);
const
  kNames: array[0..15] of PAnsiChar = ('FILTER_ACCEPT', 'FILTER_REJECT', 'FILTER_SKIP', 'SHOW_ALL', 'SHOW_ELEMENT',
    'SHOW_ATTRIBUTE', 'SHOW_TEXT', 'SHOW_CDATA_SECTION', 'SHOW_ENTITY_REFERENCE', 'SHOW_ENTITY',
    'SHOW_PROCESSING_INSTRUCTION', 'SHOW_COMMENT', 'SHOW_DOCUMENT', 'SHOW_DOCUMENT_TYPE', 'SHOW_DOCUMENT_FRAGMENT',
    'SHOW_NOTATION');
  kNumbers: array[0..15] of Int64 = (1, 2, 3, $FFFFFFFF, 1, 2, 4, 8, $10, $20, $40, $80, $100, $200, $400, $800);
var
  F: TTagged;
  I: LongInt;
begin
  F := NewBuiltinFunction(InternalizeAscii('NodeFilter'), CallNodeFilter, 0);
  for I := 0 to High(kNames) do
    AddProperty(F, KeyOfName(InternalizeAscii(kNames[I])), NewNumber(kNumbers[I]), kReadOnly or kDontDelete);
  AddProperty(Global, KeyOfName(InternalizeAscii('NodeFilter')), F, kDontEnum);
end;

procedure RegisterTraversals;
begin
  CompleteGlobal := AddNodeFilter;
  IteratorsRemoving := Removing;
  Method(Document_createNodeIterator, CreateNodeIterator);
  Method(Document_createTreeWalker, CreateTreeWalker);
  Getter(NodeIterator_root, GetRoot);
  Getter(NodeIterator_referenceNode, GetReference);
  Getter(NodeIterator_pointerBeforeReferenceNode, GetBefore);
  Getter(NodeIterator_whatToShow, GetWhat);
  Getter(NodeIterator_filter, GetFilter);
  Method(NodeIterator_nextNode, IteratorNext);
  Method(NodeIterator_previousNode, IteratorPrevious);
  Method(NodeIterator_detach, Detach);
  Getter(TreeWalker_root, GetRoot);
  Getter(TreeWalker_whatToShow, GetWhat);
  Getter(TreeWalker_filter, GetFilter);
  Attribute(TreeWalker_currentNode, GetCurrent, SetCurrent);
  Method(TreeWalker_parentNode, WalkParent);
  Method(TreeWalker_firstChild, WalkFirstChild);
  Method(TreeWalker_lastChild, WalkLastChild);
  Method(TreeWalker_previousSibling, WalkPreviousSibling);
  Method(TreeWalker_nextSibling, WalkNextSibling);
  Method(TreeWalker_previousNode, WalkPrevious);
  Method(TreeWalker_nextNode, WalkNext);
end;

end.
