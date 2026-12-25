{ base.containers.linked_list - a list whose nodes are the objects themselves,
  so that one can leave it at once, without being looked for. Ported from
  base/containers/linked_list.h, Chromium 150.0.7871.323. Copyright 2009 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

    TJob = class(TLinkNode) ... end;
    TJobs = TLinkedList<TJob>;
    Job := Jobs.Head;
    while Job <> nil do begin ...; Job := Jobs.Next(Job); end;

  What is different here: both ends are nil, and there is no moving of nodes. }
unit base.containers.linked_list;

{$mode delphi}{$H+}

interface

type
  TLinkNode = class
  private
    FPrevious, FNext: TLinkNode;
  public
    { This one must not be in a list, and the other must }
    procedure InsertBefore(Node: TLinkNode);
    procedure InsertAfter(Node: TLinkNode);
    { it must be in one }
    procedure RemoveFromList;
    function InList: Boolean; inline;
  end;

  { It does not own them. Those that are still in it when it is freed must not
    be removed any more }
  TLinkedList<T: TLinkNode> = class
  private
    { before the first and after the last }
    FRoot: TLinkNode;
    function OrNil(Node: TLinkNode): T; inline;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Append(Node: T);
    { nil if it is empty }
    function Head: T;
    function Tail: T;
    { nil at the end }
    function Next(Node: T): T;
    function Previous(Node: T): T;
    function Empty: Boolean;
  end;

implementation

uses base.strings.string_view;

procedure TLinkNode.InsertBefore(Node: TLinkNode);
begin
  CHECK((FNext = nil) and (Node.FNext <> nil));
  FNext := Node;
  FPrevious := Node.FPrevious;
  FPrevious.FNext := Self;
  Node.FPrevious := Self;
end;

procedure TLinkNode.InsertAfter(Node: TLinkNode);
begin
  CHECK((FNext = nil) and (Node.FNext <> nil));
  FNext := Node.FNext;
  FPrevious := Node;
  FNext.FPrevious := Self;
  Node.FNext := Self;
end;

procedure TLinkNode.RemoveFromList;
begin
  CHECK(FNext <> nil);
  FPrevious.FNext := FNext;
  FNext.FPrevious := FPrevious;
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
  if Node = FRoot then Result := nil else Result := T(Node);
end;

procedure TLinkedList<T>.Append(Node: T);
begin
  Node.InsertBefore(FRoot);
end;

function TLinkedList<T>.Head: T;
begin
  Result := OrNil(FRoot.FNext);
end;

function TLinkedList<T>.Tail: T;
begin
  Result := OrNil(FRoot.FPrevious);
end;

function TLinkedList<T>.Next(Node: T): T;
begin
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
