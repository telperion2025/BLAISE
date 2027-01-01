{ linked_list_unittest - tests of base.containers.linked_list. Ported from
  base/containers/linked_list_unittest.cc, Chromium 150.0.7871.323. Copyright
  2009 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is not here: MultipleInheritanceNode, NodeMoveConstructor and
  LinkedListMoveConstructor, which Pascal has no use for. }
unit linked_list_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.containers.linked_list, base.strings.string_number_conversions, blaise.testing;

type
  TNode = class(TLinkNode)
    Id: LongInt;
  end;

  TNodeList = TLinkedList<TNode>;

  { a list, and nodes with the numbers from 1 to 5 }
  TListAndNodes = record
    List: TNodeList;
    N: array[1..5] of TNode;
    procedure Make;
    procedure Done;
    { in both directions }
    procedure Check(const Ids: string);
  end;

procedure TListAndNodes.Make;
var I: LongInt;
begin
  List := TNodeList.Create;
  for I := 1 to 5 do
  begin
    N[I] := TNode.Create;
    N[I].Id := I;
  end;
end;

procedure TListAndNodes.Done;
var I: LongInt;
begin
  List.Free;
  for I := 1 to 5 do N[I].Free;
end;

procedure TListAndNodes.Check(const Ids: string);
var Forward, Backward: string; Node: TNode;
begin
  { the numbers of the nodes, one after the other }
  Forward := '';
  Node := List.Head;
  while Node <> nil do
  begin
    Forward := Forward + NumberToString(Node.Id);
    Node := List.Next(Node);
  end;
  Backward := '';
  Node := List.Tail;
  while Node <> nil do
  begin
    Backward := NumberToString(Node.Id) + Backward;
    Node := List.Previous(Node);
  end;
  EXPECT_EQ(Ids, Forward, 'from head to tail');
  EXPECT_EQ(Ids, Backward, 'from tail to head');
end;

procedure Empty;
var L: TListAndNodes;
begin
  L.Make;
  EXPECT_TRUE(L.List.Head = nil);
  EXPECT_TRUE(L.List.Tail = nil);
  EXPECT_TRUE(L.List.Empty);
  L.Check('');
  L.Done;
end;

{ at the end }
procedure Append;
var L: TListAndNodes;
begin
  L.Make;
  L.List.Append(L.N[1]);
  EXPECT_FALSE(L.List.Empty);
  EXPECT_TRUE(L.List.Head = L.N[1]);
  EXPECT_TRUE(L.List.Tail = L.N[1]);
  L.Check('1');
  L.List.Append(L.N[2]);
  L.Check('12');
  L.List.Append(L.N[3]);
  EXPECT_TRUE(L.List.Head = L.N[1]);
  EXPECT_TRUE(L.List.Tail = L.N[3]);
  L.Check('123');
  L.Done;
end;

{ with EmptiedListIsEmptyAgain and RemovedNodeHasNullNextPrevious }
procedure RemoveFromList;
var L: TListAndNodes; I: LongInt;
begin
  L.Make;
  for I := 1 to 5 do L.List.Append(L.N[I]);
  L.Check('12345');
  { from the middle, then the last one, then the first one }
  L.N[3].RemoveFromList;
  EXPECT_FALSE(L.N[3].InList);
  L.Check('1245');
  L.N[5].RemoveFromList;
  L.Check('124');
  L.N[1].RemoveFromList;
  L.Check('24');
  L.N[2].RemoveFromList;
  L.N[4].RemoveFromList;
  L.Check('');
  EXPECT_TRUE(L.List.Empty);
  { they can be put in again }
  for I := 1 to 5 do L.List.Append(L.N[I]);
  L.Check('12345');
  L.Done;
end;

{ in the middle, and before the first one }
procedure InsertBefore;
var L: TListAndNodes;
begin
  L.Make;
  L.List.Append(L.N[1]);
  L.List.Append(L.N[2]);
  L.N[3].InsertBefore(L.N[2]);
  L.Check('132');
  L.N[4].InsertBefore(L.N[1]);
  L.Check('4132');
  L.Done;
end;

{ after the last one, and in the middle }
procedure InsertAfter;
var L: TListAndNodes;
begin
  L.Make;
  L.List.Append(L.N[1]);
  L.List.Append(L.N[2]);
  L.N[3].InsertAfter(L.N[2]);
  L.Check('123');
  L.N[4].InsertAfter(L.N[1]);
  L.Check('1423');
  L.Done;
end;

{ a node that was taken out may go into another list }
procedure NodesCanBeReused;
var L: TListAndNodes; Other: TNodeList;
begin
  L.Make;
  Other := TNodeList.Create;
  L.List.Append(L.N[1]);
  L.N[1].RemoveFromList;
  Other.Append(L.N[1]);
  EXPECT_TRUE(Other.Head = L.N[1]);
  Other.Free;
  L.Done;
end;

procedure RegisterTests;
begin
  TEST('LinkedList', 'Empty', Empty);
  TEST('LinkedList', 'Append', Append);
  TEST('LinkedList', 'RemoveFromList', RemoveFromList);
  TEST('LinkedList', 'InsertBefore', InsertBefore);
  TEST('LinkedList', 'InsertAfter', InsertAfter);
  TEST('LinkedList', 'NodesCanBeReused', NodesCanBeReused);
end;

end.
