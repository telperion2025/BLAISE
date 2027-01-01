{ blink.range - parts of a tree from one place to another, which move as the tree changes. After core/dom/range.*,
  static_range.*, abstract_range.* and range_boundary_point.h of Blink, Chromium 150.0.7871.323. Copyright (C) 1999
  Lars Knoll, 2000 Gunnstein Lye, 2000 Frederik Holljen, 2001 Peter Kelly, 2003-2011 Apple Inc. and others. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: places are kept as the DOM standard has them, a node and a number, and not with the child
  that is before them. }
unit blink.range;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  { A place in a tree. In text, Offset counts characters; in other nodes it counts children, and says before which of
    them the place is. }
  TBoundary = record
    Node: TNode;
    Offset: LongInt;
  end;

  { What Range and StaticRange have in common: from First to Last. }
  TAbstractRange = class(TScriptWrappable)
  public
    First, Last: TBoundary;
    procedure Trace(Visitor: TVisitor); override;
    function IsCollapsed: Boolean;
  end;

  { One that stays as it is, even if the tree changes and it has no sense any more. }
  TStaticRange = class(TAbstractRange)
  public
    function IdlInterface: LongInt; override;
  end;

  { One that moves with the tree. For that, all of them are in a list that the hooks at the end of this unit go through.
    }
  TRange = class(TAbstractRange)
  private
    { The list of all ranges. }
    FNext, FPrevious: TRange;
  public
    { it is what somebody has selected: see blink.selection }
    OnChange: procedure(Range: TRange) of object;
    constructor Create(Document: TDocument);
    destructor Destroy; override;
    function IdlInterface: LongInt; override;
    { Both move the other end along if it would be on the wrong side or in another tree. }
    procedure SetStart(Node: TNode; Offset: LongInt);
    procedure SetEnd(Node: TNode; Offset: LongInt);
    procedure Collapse(ToStart: Boolean);
    { the nearest node that has both ends in it }
    function CommonAncestor: TNode;
    procedure SelectContents(Node: TNode);
    function Text: UnicodeString;
    { Takes all that is in the range out of the tree. }
    procedure DeleteContents;
    { False if C has an error }
    function InsertNode(C: TCall; Node: TNode): Boolean;
    { of the contents: takes them out, or copies them }
    function Process(C: TCall; Extracts: Boolean): TDocumentFragment;
  end;

{ how long a node is for offsets: characters or children }
function NodeLength(Node: TNode): LongInt;
{ -1 before, 0 the same, 1 behind. Both are in the same tree }
function CompareBoundaries(const A, B: TBoundary): LongInt;
function BoundaryOf(Node: TNode; Offset: LongInt): TBoundary;
var
  { iterators want to know it, too }
  IteratorsRemoving: procedure(Node: TNode);

{ for whatever can be inserted: tells the call why not }
function InsertChecked(C: TCall; Parent: TContainerNode; Node, Child: TNode): Boolean;
{ Can a range have an end there? Tells the script if not. }
function CheckPlace(C: TCall; Node: TNode; Offset: Int64): Boolean;
procedure RegisterRanges;

implementation

uses
  blink.idl;

var
  Ranges: TRange;

{ Short for the two fields. }
function BoundaryOf(Node: TNode; Offset: LongInt): TBoundary;
begin
  Result.Node := Node;
  Result.Offset := Offset;
end;

{ How long a node is for offsets: characters of text and comments, else children. A doctype has none. }
function NodeLength(Node: TNode): LongInt;
begin
  if Node is TCharacterData then
    Result := TCharacterData(Node).Length
  else if Node is TContainerNode then
    Result := TContainerNode(Node).CountChildren
  else
    Result := 0;
end;

{ The child behind a place, or nil if the place is at the end. For text this is always nil. }
function ChildAt(Node: TNode; Index: LongInt): TNode;
begin
  Result := Node.FirstChild;
  while (Result <> nil) and (Index > 0) do
  begin
    Result := Result.NextSibling;
    Dec(Index);
  end;
end;

{ -1 if A is before B, 0 if they are the same, 1 if A is behind B, by the steps of the DOM standard. Both have to be in
  the same tree. }
function CompareBoundaries(const A, B: TBoundary): LongInt;
var
  Child: TNode;
  Position: LongInt;
begin
  if A.Node = B.Node then
  begin
    if A.Offset = B.Offset then
      Exit(0);
    if A.Offset < B.Offset then
      Exit(-1);
    Exit(1);
  end;
  { 2 means that B's node is before that of A, and 8 that it is around it. }
  Position := A.Node.ComparePosition(B.Node);
  { B's node is before A's }
  if Position and 2 <> 0 then
  begin
    { Beside it and before it: then the offsets do not matter. }
    if Position and 8 = 0 then
      Exit(1);
    { Around it: the same question the other way round, which is answered below. }
    Exit(-CompareBoundaries(B, A));
  end;
  { A's node is around that of B: it depends on whether the child of A in which B is comes before the place A. }
  if A.Node.Contains(B.Node) then
  begin
    Child := B.Node;
    while Child.ParentNode <> A.Node do
      Child := Child.ParentNode;
    if Child.NodeIndex < A.Offset then
      Exit(1);
  end;
  Result := -1;
end;

{ --- TAbstractRange --- }

procedure TAbstractRange.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(First.Node);
  Visitor.Trace(Last.Node);
end;

{ Nothing is in it: it is only a place. }
function TAbstractRange.IsCollapsed: Boolean;
begin
  Result := (First.Node = Last.Node) and (First.Offset = Last.Offset);
end;

function TStaticRange.IdlInterface: LongInt;
begin
  Result := iStaticRange;
end;

{ --- TRange --- }

{ A new range is at the beginning of the document, and in the list of all. }
constructor TRange.Create(Document: TDocument);
begin
  First := BoundaryOf(Document, 0);
  Last := First;
  FNext := Ranges;
  if Ranges <> nil then
    Ranges.FPrevious := Self;
  Ranges := Self;
end;

{ The collector has found that nobody has it any more: it leaves the list. The list itself keeps nothing alive. }
destructor TRange.Destroy;
begin
  if FPrevious <> nil then
    FPrevious.FNext := FNext
  else
    Ranges := FNext;
  if FNext <> nil then
    FNext.FPrevious := FPrevious;
  inherited Destroy;
end;

function TRange.IdlInterface: LongInt;
begin
  Result := iRange;
end;

{ Tells the selection, if this is what somebody has selected. }
procedure Changed(Range: TRange);
begin
  if Assigned(Range.OnChange) then
    Range.OnChange(Range);
end;

{ See SetEnd: the end follows if it would be before the start. }
procedure TRange.SetStart(Node: TNode; Offset: LongInt);
begin
  First := BoundaryOf(Node, Offset);
  if (Last.Node.TreeRoot <> Node.TreeRoot) or (CompareBoundaries(First, Last) > 0) then
    Last := First;
  Changed(Self);
end;

{ And here the start follows if it would be behind the end. }
procedure TRange.SetEnd(Node: TNode; Offset: LongInt);
begin
  Last := BoundaryOf(Node, Offset);
  if (First.Node.TreeRoot <> Node.TreeRoot) or (CompareBoundaries(First, Last) > 0) then
    First := Last;
  Changed(Self);
end;

{ To the start or to the end. }
procedure TRange.Collapse(ToStart: Boolean);
begin
  if ToStart then
    Last := First
  else
    First := Last;
  Changed(Self);
end;

{ Goes up from the start until the end is in it, too. }
function TRange.CommonAncestor: TNode;
begin
  Result := First.Node;
  while not Result.Contains(Last.Node) do
    Result := Result.ParentNode;
end;

{ All that is in Node, but not Node itself. }
procedure TRange.SelectContents(Node: TNode);
begin
  First := BoundaryOf(Node, 0);
  Last := BoundaryOf(Node, NodeLength(Node));
  Changed(Self);
end;

{ Is all of it in the range, from before its first child to behind its last one? }
function ContainsNode(const R: TRange; Node: TNode): Boolean;
begin
  Result := (CompareBoundaries(BoundaryOf(Node, 0), R.First) > 0) and
    (CompareBoundaries(BoundaryOf(Node, NodeLength(Node)), R.Last) < 0);
end;

{ Only what is in text nodes: no line ends for blocks, unlike the text of a selection. }
function TRange.Text: UnicodeString;
var
  Node, Stop: TNode;
begin
  { All in one text. }
  if (First.Node = Last.Node) and (First.Node is TText) then
    Exit(Copy(TText(First.Node).Data, First.Offset + 1, Last.Offset - First.Offset));
  Result := '';
  { Of the first text, what is behind the start. }
  if First.Node is TText then
    Result := Copy(TText(First.Node).Data, First.Offset + 1, MaxInt);
  { From where to where it goes through the tree: Node is the first one that is wholly behind the start, Stop the first
    one that is not wholly before the end. }
  if First.Node is TCharacterData then
    Node := NextNode(First.Node)
  else
  begin
    Node := ChildAt(First.Node, First.Offset);
    if Node = nil then
      Node := NextNodeSkippingChildren(First.Node);
  end;
  if Last.Node is TCharacterData then
    Stop := Last.Node
  else
  begin
    Stop := ChildAt(Last.Node, Last.Offset);
    if Stop = nil then
      Stop := NextNodeSkippingChildren(Last.Node);
  end;
  { All the texts between them. }
  while (Node <> nil) and (Node <> Stop) do
  begin
    if Node is TText then
      Result := Result + TText(Node).Data;
    Node := NextNode(Node);
  end;
  { And of the last one, what is before the end. }
  if Last.Node is TText then
    Result := Result + Copy(TText(Last.Node).Data, 1, Last.Offset);
end;

{ By the steps of the standard. The places are copied first, as each step moves the range itself. }
procedure TRange.DeleteContents;
var
  A, B, New: TBoundary;
  Gone: TNodes;
  Node, Stop, Reference: TNode;
begin
  if IsCollapsed then
    Exit;
  A := First;
  B := Last;
  { Within one text: only characters go. The hook below moves the ends. }
  if (A.Node = B.Node) and (A.Node is TCharacterData) then
  begin
    TCharacterData(A.Node).ReplaceData(A.Offset, B.Offset - A.Offset, '');
    Exit;
  end;
  { all nodes in the range whose parent is not }
  Gone := nil;
  Node := A.Node;
  if not (Node is TCharacterData) and (ChildAt(Node, A.Offset) <> nil) then
    Node := ChildAt(Node, A.Offset)
  else
    Node := NextNodeSkippingChildren(Node);
  { The first one that stays. }
  Stop := ChildAt(B.Node, B.Offset);
  if Stop = nil then
    if B.Node is TCharacterData then
      Stop := B.Node
    else
      Stop := NextNodeSkippingChildren(B.Node);
  while (Node <> nil) and (Node <> Stop) do
    { If all of it goes, what is in it goes with it, and needs no entry of its own. }
    if ContainsNode(Self, Node) then
    begin
      Insert(Node, Gone, Length(Gone));
      Node := NextNodeSkippingChildren(Node);
    end
    else
      Node := NextNode(Node);
  { Where the range will be afterwards: at its start, or, if that is in a part of the tree that ends before B, behind
    that part. }
  if A.Node.Contains(B.Node) then
    New := A
  else
  begin
    Reference := A.Node;
    while (Reference.ParentNode <> nil) and not Reference.ParentNode.Contains(B.Node) do
      Reference := Reference.ParentNode;
    New := BoundaryOf(Reference.ParentNode, Reference.NodeIndex + 1);
  end;
  { Now the changes: the end of the first text, the nodes between, the beginning of the last text. }
  if A.Node is TCharacterData then
    TCharacterData(A.Node).ReplaceData(A.Offset, TCharacterData(A.Node).Length - A.Offset, '');
  for Node in Gone do
    Node.Remove;
  if B.Node is TCharacterData then
    TCharacterData(B.Node).ReplaceData(0, B.Offset, '');
  { And nothing is left in it. }
  First := New;
  Last := New;
  Changed(Self);
end;

{ For all functions that put a node somewhere: checks first, and tells the script why it cannot be. }
function InsertChecked(C: TCall; Parent: TContainerNode; Node, Child: TNode): Boolean;
var
  Error: TInsertionError;
begin
  Result := Parent.CheckInsertion(Node, Child, nil, Error);
  if Result then
    Parent.Insert(Node, Child)
  else
    C.Throw(Error.Code, Error.Message);
end;

{ A new range over part of the contents, that nobody else sees. }
function PartOf(Range: TRange; const A, B: TBoundary): TRange;
begin
  Result := TRange.Create(Range.First.Node.GetDocument);
  Result.First := A;
  Result.Last := B;
end;

{ extractContents and cloneContents: the same steps, but one takes the nodes out and the other copies them. A node that
  is only partly in the range is copied without its children in both cases, and those of its children that are in the
  range are then put into the copy. }
function TRange.Process(C: TCall; Extracts: Boolean): TDocumentFragment;
var
  A, B, New: TBoundary;
  Common, FirstPartial, LastPartial, Child, Copy_, Reference: TNode;
  Contained: TNodes;

  { At the end of the fragment that is given back. }
  procedure Append(Node: TNode);
  begin
    Result.Insert(Node, nil);
  end;

  { A part of a text: a copy of the node with only this part of it, which is gone from the original if it is taken out.
    }
  procedure CopyText(Node: TNode; Offset, Count: LongInt);
  begin
    Copy_ := Node.CloneNode(False);
    TCharacterData(Copy_).SetData(Copy(TCharacterData(Node).Data, Offset + 1, Count));
    Append(Copy_);
    if Extracts then
      TCharacterData(Node).ReplaceData(Offset, Count, '');
  end;

begin
  Result := TDocumentFragment.Create(First.Node.GetDocument);
  if IsCollapsed then
    Exit;
  A := First;
  B := Last;
  if (A.Node = B.Node) and (A.Node is TCharacterData) then
  begin
    CopyText(A.Node, A.Offset, B.Offset - A.Offset);
    Exit;
  end;
  { The two children of the common ancestor that the ends are in, if the ends are not in the ancestor itself. All
    between these two is wholly in the range. }
  Common := CommonAncestor;
  FirstPartial := nil;
  if not A.Node.Contains(B.Node) then
  begin
    FirstPartial := A.Node;
    while FirstPartial.ParentNode <> Common do
      FirstPartial := FirstPartial.ParentNode;
  end;
  LastPartial := nil;
  if not B.Node.Contains(A.Node) then
  begin
    LastPartial := B.Node;
    while LastPartial.ParentNode <> Common do
      LastPartial := LastPartial.ParentNode;
  end;
  { Those between. A doctype can be in no fragment, so the call fails before anything has been changed. }
  Contained := nil;
  Child := Common.FirstChild;
  while Child <> nil do
  begin
    if ContainsNode(Self, Child) then
    begin
      if Child is TDocumentType then
      begin
        C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The Range contains a doctype.');
        Exit(nil);
      end;
      Insert(Child, Contained, Length(Contained));
    end;
    Child := Child.NextSibling;
  end;
  { Where the range will be when all has been taken out: as in DeleteContents. }
  if A.Node.Contains(B.Node) then
    New := A
  else
  begin
    Reference := A.Node;
    while (Reference.ParentNode <> nil) and not Reference.ParentNode.Contains(B.Node) do
      Reference := Reference.ParentNode;
    New := BoundaryOf(Reference.ParentNode, Reference.NodeIndex + 1);
  end;
  { First the one in which the range starts. }
  if FirstPartial is TCharacterData then
    CopyText(A.Node, A.Offset, TCharacterData(A.Node).Length - A.Offset)
  else if FirstPartial <> nil then
  begin
    Copy_ := FirstPartial.CloneNode(False);
    Append(Copy_);
    { What is in it goes the same way, with a range that ends where this node does. }
    Child := PartOf(Self, A, BoundaryOf(FirstPartial, NodeLength(FirstPartial))).Process(C, Extracts);
    if Child = nil then
      Exit(nil);
    TContainerNode(Copy_).Insert(Child, nil);
  end;
  { Then all that is wholly in the range. }
  for Child in Contained do
    if Extracts then
      Append(Child)
    else
      Append(Child.CloneNode(True));
  { And last the one in which it ends. }
  if LastPartial is TCharacterData then
    CopyText(B.Node, 0, B.Offset)
  else if LastPartial <> nil then
  begin
    Copy_ := LastPartial.CloneNode(False);
    Append(Copy_);
    Child := PartOf(Self, BoundaryOf(LastPartial, 0), B).Process(C, Extracts);
    if Child = nil then
      Exit(nil);
    TContainerNode(Copy_).Insert(Child, nil);
  end;
  if Extracts then
  begin
    First := New;
    Last := New;
    Changed(Self);
  end;
end;

{ Puts a node at the start of the range. If this is in the middle of a text, that is split. }
function TRange.InsertNode(C: TCall; Node: TNode): Boolean;
var
  Reference: TNode;
  Parent: TContainerNode;
  Offset: LongInt;
  Error: TInsertionError;
begin
  { Nothing can be put there: these have no children, and a text without a parent cannot be split into two. }
  if (First.Node is TProcessingInstruction) or (First.Node is TComment) or ((First.Node is TText) and
    (First.Node.ParentNode = nil)) or (First.Node = Node) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The node cannot be inserted here.');
    Exit(False);
  end;
  { Reference is the node before which it goes, or nil for the end. }
  if First.Node is TText then
    Reference := First.Node
  else
    Reference := ChildAt(First.Node, First.Offset);
  if Reference = nil then
    Parent := TContainerNode(First.Node)
  else
    Parent := Reference.ParentNode;
  if not (Parent is TContainerNode) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'This node cannot have children.');
    Exit(False);
  end;
  { Before the text is split, so that nothing has changed if this fails. }
  if not Parent.CheckInsertion(Node, Reference, nil, Error) then
  begin
    C.Throw(Error.Code, Error.Message);
    Exit(False);
  end;
  if First.Node is TText then
    Reference := TText(First.Node).SplitText(First.Offset);
  { It may stand there already, and is taken out in the next step. }
  if Node = Reference then
    Reference := Reference.NextSibling;
  if Node.ParentNode <> nil then
    Node.Remove;
  { What the place behind the new node is, by the time that it is in. }
  if Reference = nil then
    Offset := NodeLength(Parent)
  else
    Offset := Reference.NodeIndex;
  if Node is TDocumentFragment then
    Inc(Offset, NodeLength(Node))
  else
    Inc(Offset);
  Parent.Insert(Node, Reference);
  { A range that was only a place now has the new node in it. }
  if IsCollapsed then
  begin
    Last := BoundaryOf(Parent, Offset);
    Changed(Self);
  end;
  Result := True;
end;

{ --- what the tree tells --- }

{ The five hooks. The tree calls them before or after it changes, and each goes through all ranges. Here: Count children
  have been put before the child Index, so places behind that move on. }
procedure Inserted(Parent: TContainerNode; Index, Count: LongInt);
var
  R: TRange;
begin
  R := Ranges;
  while R <> nil do
  begin
    if (R.First.Node = Parent) and (R.First.Offset > Index) then
      Inc(R.First.Offset, Count);
    if (R.Last.Node = Parent) and (R.Last.Offset > Index) then
      Inc(R.Last.Offset, Count);
    R := R.FNext;
  end;
end;

{ A node is about to be taken out. Ends in it are now where it was. }
procedure Removing(Node: TNode; Parent: TContainerNode);
var
  R: TRange;
  Index: LongInt;

  procedure Look(var B: TBoundary);
  begin
    if (B.Node = Parent) or Node.Contains(B.Node) then
    begin
      { Counting the index takes time, so only if any range needs it. }
      if Index < 0 then
        Index := Node.NodeIndex;
      if B.Node <> Parent then
        B := BoundaryOf(Parent, Index)
      else if B.Offset > Index then
        Dec(B.Offset);
    end;
  end;

begin
  Index := -1;
  R := Ranges;
  while R <> nil do
  begin
    Look(R.First);
    Look(R.Last);
    R := R.FNext;
  end;
  if Assigned(IteratorsRemoving) then
    IteratorsRemoving(Node);
end;

{ Characters of a text are other ones now. Ends within the part that was replaced go to its start, those behind it move
  by the difference. }
procedure DataReplaced(Node: TCharacterData; Offset, Count, NewCount: LongInt);
var
  R: TRange;

  procedure Look(var B: TBoundary);
  begin
    if (B.Node <> Node) or (B.Offset <= Offset) then
      Exit;
    if B.Offset <= Offset + Count then
      B.Offset := Offset
    else
      Inc(B.Offset, NewCount - Count);
  end;

begin
  R := Ranges;
  while R <> nil do
  begin
    Look(R.First);
    Look(R.Last);
    R := R.FNext;
  end;
end;

{ splitText: the part behind Offset is in a node of its own now, and so are the ends in it. }
procedure TextSplit(Old, New: TText; Offset: LongInt);
var
  R: TRange;
  Index: LongInt;

  procedure Look(var B: TBoundary);
  begin
    if (B.Node = Old) and (B.Offset > Offset) then
      B := BoundaryOf(New, B.Offset - Offset)
    else if (B.Node = Old.ParentNode) and (B.Offset = Index + 1) then
      Inc(B.Offset);
  end;

begin
  R := Ranges;
  if R = nil then
    Exit;
  Index := Old.NodeIndex;
  while R <> nil do
  begin
    Look(R.First);
    Look(R.Last);
    R := R.FNext;
  end;
end;

{ normalize: the text Child has been put behind that of Target, which had Length characters before, and goes away. }
procedure TextMerged(Target, Child: TText; Length: LongInt);
var
  R: TRange;
  Index: LongInt;

  procedure Look(var B: TBoundary);
  begin
    if B.Node = Child then
      B := BoundaryOf(Target, B.Offset + Length)
    else if (B.Node = Child.ParentNode) and (B.Offset = Index) then
      B := BoundaryOf(Target, Length);
  end;

begin
  R := Ranges;
  if R = nil then
    Exit;
  Index := Child.NodeIndex;
  while R <> nil do
  begin
    Look(R.First);
    Look(R.Last);
    R := R.FNext;
  end;
end;

{ --- what scripts call --- }

procedure GetStartContainer(C: TCall); begin C.Return(TAbstractRange(C.This).First.Node); end;
procedure GetStartOffset(C: TCall); begin C.ReturnInt(TAbstractRange(C.This).First.Offset); end;
procedure GetEndContainer(C: TCall); begin C.Return(TAbstractRange(C.This).Last.Node); end;
procedure GetEndOffset(C: TCall); begin C.ReturnInt(TAbstractRange(C.This).Last.Offset); end;
procedure GetCollapsed(C: TCall); begin C.ReturnFlag(TAbstractRange(C.This).IsCollapsed); end;
{ range.commonAncestorContainer }
procedure GetCommon(C: TCall); begin C.Return(TRange(C.This).CommonAncestor); end;
procedure Collapse_(C: TCall); begin TRange(C.This).Collapse(C.Flag(0)); end;
{ It did something once, and does nothing now, by the standard. }
procedure Detach(C: TCall); begin end;
procedure ToText(C: TCall); begin C.ReturnText(TRange(C.This).Text); end;
procedure Delete_(C: TCall); begin TRange(C.This).DeleteContents; end;

{ new Range() is in the document of the page. }
procedure NewRange(C: TCall);
begin
  C.Return(TRange.Create(DocumentOf(C.Realm)));
end;

{ Places in a StaticRange are not checked: they may be anywhere. }
procedure NewStaticRange(C: TCall);
var
  R: TStaticRange;
  D: PIdlValue;
begin
  D := C.Args[0];
  R := TStaticRange.Create;
  R.First := BoundaryOf(TNode(D.FieldObj('startContainer')), D.FieldInt('startOffset'));
  R.Last := BoundaryOf(TNode(D.FieldObj('endContainer')), D.FieldInt('endOffset'));
  if (R.First.Node is TDocumentType) or (R.First.Node is TAttr) or (R.Last.Node is TDocumentType) or
    (R.Last.Node is TAttr) then
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'Neither startContainer nor endContainer can be a DocumentType ' +
      'or Attr node.')
  else
    C.Return(R);
end;

{ Can a range have an end there? Tells the script if not. }
function CheckPlace(C: TCall; Node: TNode; Offset: Int64): Boolean;
begin
  if Node is TDocumentType then
  begin
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'The node provided is of type ''' + Node.NodeName + '''.');
    Exit(False);
  end;
  if Offset > NodeLength(Node) then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The offset is larger than the node''s length.');
    Exit(False);
  end;
  Result := True;
end;

{ setStartBefore and the like: the parent, or nil after an error. }
function ParentFor(C: TCall): TNode;
begin
  Result := TNode(C.Obj(0)).ParentNode;
  if Result = nil then
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'the given Node has no parent.');
end;

{ What scripts call, with its checks. C.Int(1) is the offset. }
procedure SetStart_(C: TCall);
begin
  if CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) then
    TRange(C.This).SetStart(TNode(C.Obj(0)), C.Int(1));
end;

procedure SetEnd_(C: TCall);
begin
  if CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) then
    TRange(C.This).SetEnd(TNode(C.Obj(0)), C.Int(1));
end;

{ The four that name a node and not a place. }
procedure SetStartBefore(C: TCall);
begin
  if ParentFor(C) <> nil then
    TRange(C.This).SetStart(ParentFor(C), TNode(C.Obj(0)).NodeIndex);
end;

procedure SetStartAfter(C: TCall);
begin
  if ParentFor(C) <> nil then
    TRange(C.This).SetStart(ParentFor(C), TNode(C.Obj(0)).NodeIndex + 1);
end;

procedure SetEndBefore(C: TCall);
begin
  if ParentFor(C) <> nil then
    TRange(C.This).SetEnd(ParentFor(C), TNode(C.Obj(0)).NodeIndex);
end;

procedure SetEndAfter(C: TCall);
begin
  if ParentFor(C) <> nil then
    TRange(C.This).SetEnd(ParentFor(C), TNode(C.Obj(0)).NodeIndex + 1);
end;

{ The node itself with all that is in it, so the ends are in its parent. }
procedure SelectNode(C: TCall);
var
  Parent: TNode;
  Index: LongInt;
begin
  Parent := ParentFor(C);
  if Parent = nil then
    Exit;
  Index := TNode(C.Obj(0)).NodeIndex;
  TRange(C.This).First := BoundaryOf(Parent, Index);
  TRange(C.This).Last := BoundaryOf(Parent, Index + 1);
  Changed(TRange(C.This));
end;

procedure SelectNodeContents(C: TCall);
begin
  if CheckPlace(C, TNode(C.Obj(0)), 0) then
    TRange(C.This).SelectContents(TNode(C.Obj(0)));
end;

{ The names of the constants are for the ends in the other order than one might think: START_TO_END compares the end of
  this range with the start of the other one. }
procedure CompareBoundaryPoints(C: TCall);
var
  A, B: TRange;
begin
  A := TRange(C.This);
  B := TRange(C.Obj(1));
  if C.Int(0) > 3 then
  begin
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'The comparison method provided must be one of ''START_TO_START'', ' +
      '''START_TO_END'', ''END_TO_END'', or ''END_TO_START''.');
    Exit;
  end;
  if A.First.Node.TreeRoot <> B.First.Node.TreeRoot then
  begin
    C.Throw(TDOMExceptionCode.kWrongDocumentError, 'The source range is in a different document than this range.');
    Exit;
  end;
  case C.Int(0) of
    0: C.ReturnInt(CompareBoundaries(A.First, B.First));
    1: C.ReturnInt(CompareBoundaries(A.Last, B.First));
    2: C.ReturnInt(CompareBoundaries(A.Last, B.Last));
  else
    C.ReturnInt(CompareBoundaries(A.First, B.Last));
  end;
end;

{ A place in another tree is simply not in it, and is not checked any further. }
procedure IsPointInRange(C: TCall);
var
  R: TRange;
  P: TBoundary;
begin
  R := TRange(C.This);
  if TNode(C.Obj(0)).TreeRoot <> R.First.Node.TreeRoot then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  if not CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) then
    Exit;
  P := BoundaryOf(TNode(C.Obj(0)), C.Int(1));
  C.ReturnFlag((CompareBoundaries(P, R.First) >= 0) and (CompareBoundaries(P, R.Last) <= 0));
end;

{ -1 if the place is before the range, 0 if it is in it, 1 if it is behind it. }
procedure ComparePoint(C: TCall);
var
  R: TRange;
  P: TBoundary;
begin
  R := TRange(C.This);
  if TNode(C.Obj(0)).TreeRoot <> R.First.Node.TreeRoot then
  begin
    C.Throw(TDOMExceptionCode.kWrongDocumentError, 'The node provided and the Range are not in the same tree.');
    Exit;
  end;
  if not CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) then
    Exit;
  P := BoundaryOf(TNode(C.Obj(0)), C.Int(1));
  if CompareBoundaries(P, R.First) < 0 then
    C.ReturnInt(-1)
  else if CompareBoundaries(P, R.Last) > 0 then
    C.ReturnInt(1)
  else
    C.ReturnInt(0);
end;

{ Is any of the node in the range? The root of a tree always is. }
procedure IntersectsNode(C: TCall);
var
  R: TRange;
  Node, Parent: TNode;
  Index: LongInt;
begin
  R := TRange(C.This);
  Node := TNode(C.Obj(0));
  if Node.TreeRoot <> R.First.Node.TreeRoot then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  Parent := Node.ParentNode;
  if Parent = nil then
  begin
    C.ReturnFlag(True);
    Exit;
  end;
  Index := Node.NodeIndex;
  C.ReturnFlag((CompareBoundaries(BoundaryOf(Parent, Index), R.Last) < 0) and
    (CompareBoundaries(BoundaryOf(Parent, Index + 1), R.First) > 0));
end;

{ extractContents }
procedure Extract(C: TCall);
begin
  C.Return(TRange(C.This).Process(C, True));
end;

{ cloneContents }
procedure CloneContents(C: TCall);
begin
  C.Return(TRange(C.This).Process(C, False));
end;

procedure InsertNode_(C: TCall);
begin
  TRange(C.This).InsertNode(C, TNode(C.Obj(0)));
end;

procedure CloneRange(C: TCall);
begin
  C.Return(PartOf(TRange(C.This), TRange(C.This).First, TRange(C.This).Last));
end;

{ surroundContents: takes out what is in the range, puts the new parent there, and the contents into that. }
procedure Surround(C: TCall);
var
  R: TRange;
  Parent, Common, Node: TNode;
  Fragment: TDocumentFragment;

  { The element that an end is in. Texts may be cut. }
  function Inside(Node, Common: TNode): TNode;
  begin
    if Node is TText then
      Node := Node.ParentNode;
    Result := Node;
  end;

begin
  R := TRange(C.This);
  Parent := TNode(C.Obj(0));
  Common := R.CommonAncestor;
  { nodes other than text that are only partly in it }
  if Inside(R.First.Node, Common) <> Inside(R.Last.Node, Common) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The Range has partially selected a non-Text node.');
    Exit;
  end;
  { These can be in no element. }
  if (Parent is TDocument) or (Parent is TDocumentType) or (Parent is TDocumentFragment) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'The node provided is of type ''' + Parent.NodeName + '''.');
    Exit;
  end;
  Fragment := R.Process(C, True);
  if Fragment = nil then
    Exit;
  { What the new parent had in it before goes. }
  if Parent is TContainerNode then
    while Parent.FirstChild <> nil do
    begin
      Node := Parent.FirstChild;
      Node.Remove;
    end;
  if not R.InsertNode(C, Parent) then
    Exit;
  if not (Parent is TContainerNode) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'This node type does not support this method.');
    Exit;
  end;
  if not InsertChecked(C, TContainerNode(Parent), Fragment, nil) then
    Exit;
  { The range now has the new parent in it, and nothing else. }
  R.First := BoundaryOf(Parent.ParentNode, Parent.NodeIndex);
  R.Last := BoundaryOf(Parent.ParentNode, R.First.Offset + 1);
  Changed(R);
end;

{ Hangs the hooks into the tree. }
procedure RegisterRanges;
begin
  DOMHooks.Inserted := Inserted;
  DOMHooks.Removing := Removing;
  DOMHooks.DataReplaced := DataReplaced;
  DOMHooks.TextSplit := TextSplit;
  DOMHooks.TextMerged := TextMerged;
  Getter(AbstractRange_startContainer, GetStartContainer);
  Getter(AbstractRange_startOffset, GetStartOffset);
  Getter(AbstractRange_endContainer, GetEndContainer);
  Getter(AbstractRange_endOffset, GetEndOffset);
  Getter(AbstractRange_collapsed, GetCollapsed);
  Method(StaticRange_constructor, NewStaticRange);
  Method(Range_constructor, NewRange);
  Getter(Range_commonAncestorContainer, GetCommon);
  Method(Range_setStart, SetStart_);
  Method(Range_setEnd, SetEnd_);
  Method(Range_setStartBefore, SetStartBefore);
  Method(Range_setStartAfter, SetStartAfter);
  Method(Range_setEndBefore, SetEndBefore);
  Method(Range_setEndAfter, SetEndAfter);
  Method(Range_collapse, Collapse_);
  Method(Range_selectNode, SelectNode);
  Method(Range_selectNodeContents, SelectNodeContents);
  Method(Range_compareBoundaryPoints, CompareBoundaryPoints);
  Method(Range_deleteContents, Delete_);
  Method(Range_extractContents, Extract);
  Method(Range_cloneContents, CloneContents);
  Method(Range_insertNode, InsertNode_);
  Method(Range_surroundContents, Surround);
  Method(Range_cloneRange, CloneRange);
  Method(Range_detach, Detach);
  Method(Range_isPointInRange, IsPointInRange);
  Method(Range_comparePoint, ComparePoint);
  Method(Range_intersectsNode, IntersectsNode);
  Method(Range_toString, ToText);
end;

end.
