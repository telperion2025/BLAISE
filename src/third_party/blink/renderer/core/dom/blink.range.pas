{ blink.range - parts of a tree from one place to another, which move as the tree changes. After core/dom/range.*,
  static_range.*, abstract_range.* and range_boundary_point.h of Blink, Chromium 150.0.7871.323. Copyright (C) 1999
  Lars Knoll, 2000 Gunnstein Lye, 2000 Frederik Holljen, 2001 Peter Kelly, 2003-2011 Apple Inc. and others. Pascal
  version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: places are kept as the DOM standard has them, a node and a number, and not with the child
  that is before them. }
unit blink.range;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom;

type
  TBoundary = record
    Node: TNode;
    Offset: LongInt;
  end;

  TAbstractRange = class(TScriptWrappable)
  public
    First, Last: TBoundary;
    procedure Trace(Visitor: TVisitor); override;
    function IsCollapsed: Boolean;
  end;

  TStaticRange = class(TAbstractRange)
  public
    function IdlInterface: LongInt; override;
  end;

  TRange = class(TAbstractRange)
  private
    FNext, FPrevious: TRange;
  public
    { it is what somebody has selected: see blink.selection }
    OnChange: procedure(Range: TRange) of object;
    constructor Create(Document: TDocument);
    destructor Destroy; override;
    function IdlInterface: LongInt; override;
    procedure SetStart(Node: TNode; Offset: LongInt);
    procedure SetEnd(Node: TNode; Offset: LongInt);
    procedure Collapse(ToStart: Boolean);
    { the nearest node that has both ends in it }
    function CommonAncestor: TNode;
    procedure SelectContents(Node: TNode);
    function Text: UnicodeString;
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
procedure RegisterRanges;

implementation

uses
  blink.idl;

var
  Ranges: TRange;

function BoundaryOf(Node: TNode; Offset: LongInt): TBoundary;
begin
  Result.Node := Node;
  Result.Offset := Offset;
end;

function NodeLength(Node: TNode): LongInt;
begin
  if Node is TCharacterData then
    Result := TCharacterData(Node).Length
  else if Node is TContainerNode then
    Result := TContainerNode(Node).CountChildren
  else
    Result := 0;
end;

function ChildAt(Node: TNode; Index: LongInt): TNode;
begin
  Result := Node.FirstChild;
  while (Result <> nil) and (Index > 0) do
  begin
    Result := Result.NextSibling;
    Dec(Index);
  end;
end;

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
  Position := A.Node.ComparePosition(B.Node);
  { B's node is before A's }
  if Position and 2 <> 0 then
  begin
    if Position and 8 = 0 then
      Exit(1);
    Exit(-CompareBoundaries(B, A));
  end;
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

function TAbstractRange.IsCollapsed: Boolean;
begin
  Result := (First.Node = Last.Node) and (First.Offset = Last.Offset);
end;

function TStaticRange.IdlInterface: LongInt;
begin
  Result := iStaticRange;
end;

{ --- TRange --- }

constructor TRange.Create(Document: TDocument);
begin
  First := BoundaryOf(Document, 0);
  Last := First;
  FNext := Ranges;
  if Ranges <> nil then
    Ranges.FPrevious := Self;
  Ranges := Self;
end;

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

procedure Changed(Range: TRange);
begin
  if Assigned(Range.OnChange) then
    Range.OnChange(Range);
end;

procedure TRange.SetStart(Node: TNode; Offset: LongInt);
begin
  First := BoundaryOf(Node, Offset);
  if (Last.Node.TreeRoot <> Node.TreeRoot) or (CompareBoundaries(First, Last) > 0) then
    Last := First;
  Changed(Self);
end;

procedure TRange.SetEnd(Node: TNode; Offset: LongInt);
begin
  Last := BoundaryOf(Node, Offset);
  if (First.Node.TreeRoot <> Node.TreeRoot) or (CompareBoundaries(First, Last) > 0) then
    First := Last;
  Changed(Self);
end;

procedure TRange.Collapse(ToStart: Boolean);
begin
  if ToStart then
    Last := First
  else
    First := Last;
  Changed(Self);
end;

function TRange.CommonAncestor: TNode;
begin
  Result := First.Node;
  while not Result.Contains(Last.Node) do
    Result := Result.ParentNode;
end;

procedure TRange.SelectContents(Node: TNode);
begin
  First := BoundaryOf(Node, 0);
  Last := BoundaryOf(Node, NodeLength(Node));
  Changed(Self);
end;

{ is all of it in the range? }
function ContainsNode(const R: TRange; Node: TNode): Boolean;
begin
  Result := (CompareBoundaries(BoundaryOf(Node, 0), R.First) > 0) and
    (CompareBoundaries(BoundaryOf(Node, NodeLength(Node)), R.Last) < 0);
end;

function TRange.Text: UnicodeString;
var
  Node, Stop: TNode;
begin
  if (First.Node = Last.Node) and (First.Node is TText) then
    Exit(Copy(TText(First.Node).Data, First.Offset + 1, Last.Offset - First.Offset));
  Result := '';
  if First.Node is TText then
    Result := Copy(TText(First.Node).Data, First.Offset + 1, MaxInt);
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
  while (Node <> nil) and (Node <> Stop) do
  begin
    if Node is TText then
      Result := Result + TText(Node).Data;
    Node := NextNode(Node);
  end;
  if Last.Node is TText then
    Result := Result + Copy(TText(Last.Node).Data, 1, Last.Offset);
end;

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
  Stop := ChildAt(B.Node, B.Offset);
  if Stop = nil then
    if B.Node is TCharacterData then
      Stop := B.Node
    else
      Stop := NextNodeSkippingChildren(B.Node);
  while (Node <> nil) and (Node <> Stop) do
    if ContainsNode(Self, Node) then
    begin
      Insert(Node, Gone, Length(Gone));
      Node := NextNodeSkippingChildren(Node);
    end
    else
      Node := NextNode(Node);
  if A.Node.Contains(B.Node) then
    New := A
  else
  begin
    Reference := A.Node;
    while (Reference.ParentNode <> nil) and not Reference.ParentNode.Contains(B.Node) do
      Reference := Reference.ParentNode;
    New := BoundaryOf(Reference.ParentNode, Reference.NodeIndex + 1);
  end;
  if A.Node is TCharacterData then
    TCharacterData(A.Node).ReplaceData(A.Offset, TCharacterData(A.Node).Length - A.Offset, '');
  for Node in Gone do
    Node.Remove;
  if B.Node is TCharacterData then
    TCharacterData(B.Node).ReplaceData(0, B.Offset, '');
  First := New;
  Last := New;
  Changed(Self);
end;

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

{ a new range over part of the contents, that nobody else sees }
function PartOf(Range: TRange; const A, B: TBoundary): TRange;
begin
  Result := TRange.Create(Range.First.Node.GetDocument);
  Result.First := A;
  Result.Last := B;
end;

function TRange.Process(C: TCall; Extracts: Boolean): TDocumentFragment;
var
  A, B, New: TBoundary;
  Common, FirstPartial, LastPartial, Child, Copy_, Reference: TNode;
  Contained: TNodes;

  procedure Append(Node: TNode);
  begin
    Result.Insert(Node, nil);
  end;

  { of text: what goes }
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
  if A.Node.Contains(B.Node) then
    New := A
  else
  begin
    Reference := A.Node;
    while (Reference.ParentNode <> nil) and not Reference.ParentNode.Contains(B.Node) do
      Reference := Reference.ParentNode;
    New := BoundaryOf(Reference.ParentNode, Reference.NodeIndex + 1);
  end;
  if FirstPartial is TCharacterData then
    CopyText(A.Node, A.Offset, TCharacterData(A.Node).Length - A.Offset)
  else if FirstPartial <> nil then
  begin
    Copy_ := FirstPartial.CloneNode(False);
    Append(Copy_);
    Child := PartOf(Self, A, BoundaryOf(FirstPartial, NodeLength(FirstPartial))).Process(C, Extracts);
    if Child = nil then
      Exit(nil);
    TContainerNode(Copy_).Insert(Child, nil);
  end;
  for Child in Contained do
    if Extracts then
      Append(Child)
    else
      Append(Child.CloneNode(True));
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

function TRange.InsertNode(C: TCall; Node: TNode): Boolean;
var
  Reference: TNode;
  Parent: TContainerNode;
  Offset: LongInt;
  Error: TInsertionError;
begin
  if (First.Node is TProcessingInstruction) or (First.Node is TComment) or ((First.Node is TText) and
    (First.Node.ParentNode = nil)) or (First.Node = Node) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The node cannot be inserted here.');
    Exit(False);
  end;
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
  if not Parent.CheckInsertion(Node, Reference, nil, Error) then
  begin
    C.Throw(Error.Code, Error.Message);
    Exit(False);
  end;
  if First.Node is TText then
    Reference := TText(First.Node).SplitText(First.Offset);
  if Node = Reference then
    Reference := Reference.NextSibling;
  if Node.ParentNode <> nil then
    Node.Remove;
  if Reference = nil then
    Offset := NodeLength(Parent)
  else
    Offset := Reference.NodeIndex;
  if Node is TDocumentFragment then
    Inc(Offset, NodeLength(Node))
  else
    Inc(Offset);
  Parent.Insert(Node, Reference);
  if IsCollapsed then
  begin
    Last := BoundaryOf(Parent, Offset);
    Changed(Self);
  end;
  Result := True;
end;

{ --- what the tree tells --- }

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

procedure Removing(Node: TNode; Parent: TContainerNode);
var
  R: TRange;
  Index: LongInt;

  procedure Look(var B: TBoundary);
  begin
    if (B.Node = Parent) or Node.Contains(B.Node) then
    begin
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
procedure GetCommon(C: TCall); begin C.Return(TRange(C.This).CommonAncestor); end;
procedure Collapse_(C: TCall); begin TRange(C.This).Collapse(C.Flag(0)); end;
procedure Detach(C: TCall); begin end;
procedure ToText(C: TCall); begin C.ReturnText(TRange(C.This).Text); end;
procedure Delete_(C: TCall); begin TRange(C.This).DeleteContents; end;

procedure NewRange(C: TCall);
begin
  C.Return(TRange.Create(DocumentOf(C.Realm)));
end;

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

{ whether a place is one }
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

{ setStartBefore and the like: the parent, or nil }
function ParentFor(C: TCall): TNode;
begin
  Result := TNode(C.Obj(0)).ParentNode;
  if Result = nil then
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'the given Node has no parent.');
end;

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

procedure Extract(C: TCall);
begin
  C.Return(TRange(C.This).Process(C, True));
end;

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

procedure Surround(C: TCall);
var
  R: TRange;
  Parent, Common, Node: TNode;
  Fragment: TDocumentFragment;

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
  if (Parent is TDocument) or (Parent is TDocumentType) or (Parent is TDocumentFragment) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidNodeTypeError, 'The node provided is of type ''' + Parent.NodeName + '''.');
    Exit;
  end;
  Fragment := R.Process(C, True);
  if Fragment = nil then
    Exit;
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
  R.First := BoundaryOf(Parent.ParentNode, Parent.NodeIndex);
  R.Last := BoundaryOf(Parent.ParentNode, R.First.Offset + 1);
  Changed(R);
end;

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
