{ base.containers.lru_cache - keeps what was used last, and forgets what was
  not used for the longest time. Ported from base/containers/lru_cache.h,
  Chromium 150.0.7871.323. Copyright 2011 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

    Cache := TLRUCache<string, IImage>.Create(100);
    Image := Cache.Get(Name);
    if Image = nil then Cache.Put(Name, Load(Name));

  What is different here:
  - It looks keys up in a TFlatMap, so the key type must have the operator <,
    and it is meant for some thousands at most. HashingLRUCache is not here.
  - Get, Peek and Put give a pointer to the value, or nil, not an iterator.
  - Objects are not freed when they are forgotten; for that make V an interface
    or a scoped_refptr.
  - In place of LRUCacheSet use the key as the value as well. }
unit base.containers.lru_cache;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.containers.flat_tree, base.containers.linked_list;

const
  { for MaxSize: as many as come }
  NO_AUTO_EVICT = -1;

type
  TLRUCache<K, V> = class
  public type
    PV = ^V;

    { one value in the list, with its key, by which it is found again when it is
      forgotten }
    TNode = class(TLinkNode)
      Key: K;
      Value: V;
    end;

    { from what was used last }
    TEnumerator = record
    private
      FCache: TLRUCache<K, V>;
      FNode: TNode;
      FStarted: Boolean;
    public
      function MoveNext: Boolean;
      { with its Key and its Value }
      property Current: TNode read FNode;
    end;
  private
    { by the time of use: the head is the oldest, the tail the newest }
    FOrdering: TLinkedList<TNode>;
    { the same nodes by their keys }
    FIndex: TFlatMap<K, TNode>;
    { how many there may be, or NO_AUTO_EVICT }
    FMaxSize: SizeInt;
    { nil if it is not there. Does not count as use }
    function NodeOf(const Key: K): TNode;
    procedure EraseNode(Node: TNode);
  public
    { with NO_AUTO_EVICT it forgets nothing by itself }
    constructor Create(MaxSize: SizeInt);
    destructor Destroy; override;
    { makes it the last used, in place of what the key had. nil if MaxSize is 0 }
    function Put(const Key: K; const Value: V): PV;
    { These pointers are good until the value is erased or replaced. }
    { nil if it is not there; otherwise it is the last used now }
    function Get(const Key: K): PV;
    { without counting as use }
    function Peek(const Key: K): PV;
    { was it there? }
    function Erase(const Key: K): Boolean;
    { forgets the oldest, until there are not more than that }
    procedure ShrinkToSize(NewSize: SizeInt);
    { a smaller one forgets some at once }
    procedure UpdateMaxSize(NewMaxSize: SizeInt);
    procedure Clear;
    function Size: SizeInt;
    function Empty: Boolean;
    { nil if there is none }
    function Newest: TNode;
    function Oldest: TNode;
    function GetEnumerator: TEnumerator;
    property MaxSize: SizeInt read FMaxSize;
  end;

implementation

function TLRUCache<K, V>.TEnumerator.MoveNext: Boolean;
begin
  { the newest is at the end of the list, so it goes from there to the
    beginning }
  if FStarted then FNode := FCache.FOrdering.Previous(FNode) else FNode := FCache.Newest;
  FStarted := True;
  Result := FNode <> nil;
end;

constructor TLRUCache<K, V>.Create(MaxSize: SizeInt);
begin
  inherited Create;
  FMaxSize := MaxSize;
  FOrdering := TLinkedList<TNode>.Create;
end;

destructor TLRUCache<K, V>.Destroy;
begin
  Clear;
  FOrdering.Free;
  inherited;
end;

function TLRUCache<K, V>.NodeOf(const Key: K): TNode;
var Index: SizeInt;
begin
  if FIndex.Search(Key, Index) then Result := FIndex.Items[Index].Value else Result := nil;
end;

procedure TLRUCache<K, V>.EraseNode(Node: TNode);
begin
  FIndex.Erase(Node.Key);
  Node.RemoveFromList;
  Node.Free;
end;

function TLRUCache<K, V>.Put(const Key: K; const Value: V): PV;
var Node, Old: TNode;
begin
  Old := NodeOf(Key);
  { a cache without room keeps nothing }
  if (Old = nil) and (FMaxSize = 0) then Exit(nil);
  { made first, since Key and Value may be those of the old one }
  Node := TNode.Create;
  Node.Key := Key;
  Node.Value := Value;
  { the old value makes room for the new one; only another key needs a place
    that has to be freed }
  if Old <> nil then EraseNode(Old)
  else if FMaxSize > 0 then ShrinkToSize(FMaxSize - 1);
  { the last of the list is the newest }
  FOrdering.Append(Node);
  FIndex.Insert(Node.Key, Node);
  Result := @Node.Value;
end;

function TLRUCache<K, V>.Get(const Key: K): PV;
var Node: TNode;
begin
  Node := NodeOf(Key);
  if Node = nil then Exit(nil);
  { take it out and put it in again at the end, where the newest are }
  Node.RemoveFromList;
  FOrdering.Append(Node);
  Result := @Node.Value;
end;

function TLRUCache<K, V>.Peek(const Key: K): PV;
var Node: TNode;
begin
  Node := NodeOf(Key);
  if Node = nil then Result := nil else Result := @Node.Value;
end;

function TLRUCache<K, V>.Erase(const Key: K): Boolean;
var Node: TNode;
begin
  Node := NodeOf(Key);
  Result := Node <> nil;
  if Result then EraseNode(Node);
end;

procedure TLRUCache<K, V>.ShrinkToSize(NewSize: SizeInt);
begin
  { the one at the head was not used for the longest time }
  while Size > NewSize do EraseNode(Oldest);
end;

procedure TLRUCache<K, V>.UpdateMaxSize(NewMaxSize: SizeInt);
begin
  FMaxSize := NewMaxSize;
  if NewMaxSize <> NO_AUTO_EVICT then ShrinkToSize(NewMaxSize);
end;

procedure TLRUCache<K, V>.Clear;
var Node: TNode;
begin
  { the nodes are only freed below, and the index does not look at them any
    more }
  FIndex.Clear;
  while not FOrdering.Empty do
  begin
    Node := FOrdering.Head;
    Node.RemoveFromList;
    Node.Free;
  end;
end;

function TLRUCache<K, V>.Size: SizeInt;
begin
  Result := FIndex.Size;
end;

function TLRUCache<K, V>.Empty: Boolean;
begin
  Result := FIndex.Empty;
end;

function TLRUCache<K, V>.Newest: TNode;
begin
  Result := FOrdering.Tail;
end;

function TLRUCache<K, V>.Oldest: TNode;
begin
  Result := FOrdering.Head;
end;

function TLRUCache<K, V>.GetEnumerator: TEnumerator;
begin
  Result.FCache := Self;
  Result.FNode := nil;
  Result.FStarted := False;
end;

end.
