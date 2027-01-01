{ base.containers.linked_list - a list whose nodes are the objects themselves,
  so that one can leave it at once, without being looked for. Ported from
  base/containers/linked_list.h, Chromium 150.0.7871.323. Copyright 2009 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

    TJob = class(TLinkNode) ... end;
    TJobs = TLinkedList<TJob>;
    Job := Jobs.Head;
    while Job <> nil do begin ...; Job := Jobs.Next(Job); end;

  What is different here: both ends are nil, and there is no moving of nodes. }
unit base.containers.linked_list;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  TLinkNode = class
  private
    { both nil as long as it is in no list }
    FPrevious, FNext: TLinkNode;
  public
    { This one must not be in a list, and the other must }
    procedure InsertBefore(Node: TLinkNode);
    procedure InsertAfter(Node: TLinkNode);
    { it must be in one }
    procedure RemoveFromList;
    { is it in any list? }
    function InList: Boolean; inline;
  end;

  { It does not own them. Those that are still in it when it is freed must not
    be removed any more }
  TLinkedList<T: TLinkNode> = class
  private
    { before the first and after the last }
    FRoot: TLinkNode;
    { the root stands for the end, which is nil for those who use the list }
    function OrNil(Node: TLinkNode): T; inline;
  public
    constructor Create;
    destructor Destroy; override;
    { at the end }
    procedure Append(Node: T);
    { nil if it is empty }
    function Head: T;
    function Tail: T;
    { nil at the end }
    function Next(Node: T): T;
    function Previous(Node: T): T;
    { is there nothing in it? }
    function Empty: Boolean;
  end;

implementation

uses base.strings.string_view;

procedure TLinkNode.InsertBefore(Node: TLinkNode);
begin
  { FNext tells whether a node is in a list, since the list is a ring and has no
    nil in it }
  CHECK((FNext = nil) and (Node.FNext <> nil));
  { this node's own pointers first, then those of the two beside it }
  FNext := Node;
  FPrevious := Node.FPrevious;
  FPrevious.FNext := Self;
  Node.FPrevious := Self;
end;

procedure TLinkNode.InsertAfter(Node: TLinkNode);
begin
  CHECK((FNext = nil) and (Node.FNext <> nil));
  { the same, seen from the other side }
  FNext := Node.FNext;
  FPrevious := Node;
  FNext.FPrevious := Self;
  Node.FNext := Self;
end;

procedure TLinkNode.RemoveFromList;
begin
  CHECK(FNext <> nil);
  { the two beside it are joined to each other }
  FPrevious.FNext := FNext;
  FNext.FPrevious := FPrevious;
  { so that InList is False, and it can go into another list }
  FNext := nil;
  FPrevious := nil;
end;

function TLinkNode.InList: Boolean;
begin
  Result := FNext <> nil;
end;

constructor TLinkedList<T>.Create;
begin
  inherited Create;
  FRoot := TLinkNode.Create;
  { an empty ring: the root is beside itself on both sides. So there are no
    special cases at the ends }
  FRoot.FNext := FRoot;
  FRoot.FPrevious := FRoot;
end;

destructor TLinkedList<T>.Destroy;
begin
  FRoot.Free;
  inherited;
end;

function TLinkedList<T>.OrNil(Node: TLinkNode): T;
begin
  { T(Node) is only a different name for it: nothing but T is ever put in }
  if Node = FRoot then Result := nil else Result := T(Node);
end;

procedure TLinkedList<T>.Append(Node: T);
begin
  { before the root is the end of the ring }
  Node.InsertBefore(FRoot);
end;

function TLinkedList<T>.Head: T;
begin
  { the root is before the first }
  Result := OrNil(FRoot.FNext);
end;

function TLinkedList<T>.Tail: T;
begin
  { and behind the last }
  Result := OrNil(FRoot.FPrevious);
end;

function TLinkedList<T>.Next(Node: T): T;
begin
  { TLinkNode(Node), as the private fields of the parent class cannot be seen
    through T }
  Result := OrNil(TLinkNode(Node).FNext);
end;

function TLinkedList<T>.Previous(Node: T): T;
begin
  Result := OrNil(TLinkNode(Node).FPrevious);
end;

function TLinkedList<T>.Empty: Boolean;
begin
  Result := FRoot.FNext = FRoot;
end;

end.
