{ blink.page_editing - writing into the parts of a page that have contenteditable, or into all of it with designMode. After
  Chromium 150's third_party/blink/renderer/core/editing/commands/{typing_command,insert_text_command,
  insert_line_break_command,insert_paragraph_separator_command,delete_selection_command,replace_selection_command,
  composite_edit_command}.cc and core/editing/editing_utilities.cc. Copyright (C) 2005-2013 Apple Inc., 2005-2020 Google
  Inc. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  All of it is done on the tree of the document. The place where something is written, the caret, is a node and
    an offset
  in it. A line that is empty has a <br> in it, or it would have no height and nobody could get into it; such a <br> is
  called a filler here.

  What is different here:
  - of what the clipboard has only the text is taken, without its looks;
  - execCommand has no commands that change how a text looks: editors on the web have long done that by themselves;
  - in a table each line stays within its cell, but whole rows are never taken out. }
unit blink.page_editing;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom;

{ Does what InputType says at the caret of the window of Target, or with what is marked there. The names are those of
  InputEvent: insertText, insertFromPaste, insertParagraph, insertLineBreak, deleteContentBackward and so on. False if
  nobody may write there. }
function EditPage(Target: TNode; const InputType, Data: UnicodeString): Boolean;

procedure RegisterPageEditing;

implementation

uses
  gfx.geometry, blink.atomic_string, blink.computed_style, blink.css_value_keywords, blink.custom_element,
  blink.element_geometry, blink.keyboard_event_manager, blink.layout_object, blink.local_frame, blink.page_layout,
  blink.qualified_name, blink.range, blink.selection, blink.text_places, blink.undo_stack,
  blink.layout_style;

type
  Kw = TCSSValueID;

const
  kNoBreakSpace = #$00A0;

type
  { One thing that somebody does. It lives on the stack, so the collector finds what it points at. }
  TEditing = record
  private
    { all that may be changed is in there }
    Host: TElement;
    { where it happens, and where the caret is afterwards }
    Place: TBoundary;
    function BlockAround(Node: TNode): TElement;
    function Leaf(IsForward: Boolean): TNode;
    function LeafInBlock(Block: TElement; IsForward: Boolean): TNode;
    function KeepsSpaces: Boolean;
    function NewElement(Tag: THTMLTag): TElement;
    procedure Settle;
    procedure Fill(Block: TElement);
    procedure DropFiller;
    procedure Join(First, Second: TElement);
    procedure DeleteBetween(First, Last: TBoundary);
    procedure DeleteOne(Step: TCaretStep; IsForward: Boolean);
    procedure SplitTo(Block: TElement);
    procedure FixSpaces;
    procedure InsertText(const Text: UnicodeString);
    procedure InsertLineBreak;
    procedure InsertParagraph;
    procedure InsertLines(const Text: UnicodeString);
    function LeaveList(Item: TElement): Boolean;
  end;

{ --- looking around --- }

{ A line break, a picture, a field and so on: something that is seen without having children that could be written in. }
function IsThing(Node: TNode): Boolean;
begin
  Result := (Node is TElement) and TElement(Node).IsHTMLElement and (TElement(Node).HTMLTag in [kBrTag, kHrTag, kImgTag,
    kInputTag, kButtonTag, kSelectTag, kTextareaTag, kIframeTag, kVideoTag, kAudioTag, kCanvasTag, kObjectTag,
    kEmbedTag, kMeterTag, kProgressTag]);
end;

function IsBreak(Node: TNode): Boolean; inline;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kBrTag);
end;

function IsSpace(C: WideChar): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

{ Has it a box that does not stand in a line? What was only just made has none yet, but that is always a block. }
function IsBlock(Node: TNode): Boolean;
begin
  if not (Node is TElement) then Exit(False);
  if LayoutObjectOf(Node) = nil then
    Exit(TElement(Node).IsHTMLElement and (TElement(Node).HTMLTag in [kDivTag, kPTag, kLiTag]));
  Result := not LayoutObjectOf(Node).IsInline;
end;

{ The innermost block with the node in it, but never one around the host. }
function TEditing.BlockAround(Node: TNode): TElement;
begin
  while (Node <> nil) and (Node <> Host) and not IsBlock(Node) do Node := Node.ParentNode;
  if Node is TElement then Result := TElement(Node) else Result := Host;
end;

{ The next thing or text that is seen before or behind the place, anywhere in the host. Nil at its end. }
function TEditing.Leaf(IsForward: Boolean): TNode;
var
  Node, Child: TNode;
  Index: LongInt;
begin
  if Place.Node.IsTextNode then Node := Place.Node
  else
  begin
    { the child behind the place }
    Child := Place.Node.FirstChild;
    Index := Place.Offset;
    while (Child <> nil) and (Index > 0) do
    begin
      Child := Child.NextSibling;
      Dec(Index);
    end;
    if IsForward then
    begin
      Node := Child;
      if (Node <> nil) and (IsThing(Node) or Node.IsTextNode and (LayoutObjectOf(Node) <> nil)) then Exit(Node);
      { before all that follows the element }
      if Node = nil then
      begin
        Node := Place.Node;
        while Node.LastChild <> nil do Node := Node.LastChild;
        if Node = Place.Node then
        begin
          Node := NextNodeSkippingChildren(Node, Host);
          if Node = nil then Exit(nil);
          if IsThing(Node) or Node.IsTextNode and (LayoutObjectOf(Node) <> nil) then Exit(Node);
        end;
      end;
    end
    else if Child <> nil then Node := Child
    else
    begin
      { the last one within the element }
      Node := Place.Node;
      while (Node.LastChild <> nil) and not IsThing(Node) do Node := Node.LastChild;
      if (Node <> Place.Node) and (IsThing(Node) or Node.IsTextNode and (LayoutObjectOf(Node) <> nil)) then
        Exit(Node);
    end;
  end;
  if Node = Host then Exit(nil);
  repeat
    if not IsForward then Node := PreviousNode(Node, Host)
    { what is in a button is not looked at }
    else if IsThing(Node) then Node := NextNodeSkippingChildren(Node, Host)
    else Node := NextNode(Node, Host);
    if (Node = nil) or (Node = Host) or not Host.Contains(Node) then Exit(nil);
  until IsThing(Node) or Node.IsTextNode and (LayoutObjectOf(Node) <> nil);
  Result := Node;
end;

{ The same, but only if it is in that block and in none within it. }
function TEditing.LeafInBlock(Block: TElement; IsForward: Boolean): TNode;
begin
  Result := Leaf(IsForward);
  if (Result <> nil) and (BlockAround(Result.ParentNode) <> Block) then Result := nil;
end;

{ Is each space and each line end seen there as it is in the text? }
function TEditing.KeepsSpaces: Boolean;
var
  E: TNode;
begin
  E := Place.Node;
  if not (E is TElement) then E := E.ParentNode;
  Result := (E is TElement) and (TElement(E).Style <> nil) and
    TComputedStyle(TElement(E).Style).ShouldPreserveWhiteSpaces;
end;

function TEditing.NewElement(Tag: THTMLTag): TElement;
begin
  Result := CreateElementIn(Host.GetDocument, HTMLTags[Tag]);
end;

{ --- small changes --- }

{ Puts the place into a text if there is one beside it, so that what is written gets no text of its own each time. }
procedure TEditing.Settle;
var
  Child, Before: TNode;
  Index: LongInt;
begin
  if Place.Node.IsTextNode then Exit;
  Before := nil;
  Child := Place.Node.FirstChild;
  Index := Place.Offset;
  while (Child <> nil) and (Index > 0) do
  begin
    Before := Child;
    Child := Child.NextSibling;
    Dec(Index);
  end;
  if (Before <> nil) and Before.IsTextNode then Place := BoundaryOf(Before, NodeLength(Before))
  else if (Child <> nil) and Child.IsTextNode then Place := BoundaryOf(Child, 0);
end;

{ An empty block gets a filler, and the caret stands before it. }
procedure TEditing.Fill(Block: TElement);
var
  Node: TNode;
begin
  Node := NextNode(Block, Block);
  while Node <> nil do
  begin
    if IsThing(Node) or IsBlock(Node) then Exit;
    if Node.IsTextNode and (NodeLength(Node) > 0) then Exit;
    Node := NextNode(Node, Block);
  end;
  Block.Insert(NewElement(kBrTag), nil);
  if Block.Contains(Place.Node) then Place := BoundaryOf(Block, Block.LastChild.NodeIndex);
end;

{ Something is about to be written: a <br> that only held an empty line open is not needed any more. It is one if it is
  the last of its block and there is nothing before it in the line. }
procedure TEditing.DropFiller;
var
  Block: TElement;
  Break_, Before: TNode;
  Old: TBoundary;
  IsFiller: Boolean;
begin
  Block := BlockAround(Place.Node);
  Break_ := LeafInBlock(Block, True);
  if not IsBreak(Break_) then Exit;
  Before := LeafInBlock(Block, False);
  if (Before <> nil) and not IsBreak(Before) then Exit;
  Old := Place;
  Place := BoundaryOf(Break_.ParentNode, Break_.NodeIndex + 1);
  IsFiller := LeafInBlock(Block, True) = nil;
  Place := Old;
  if IsFiller then Break_.Remove;
end;

{ Spaces at the ends of a block, and those beside each other, would not be seen. As in Chromium each second one, and
  those at the ends, become spaces that are always seen. Those typed before become ordinary ones as soon as a letter
  stands behind them, so that lines can still be divided there. }
procedure TEditing.FixSpaces;
var
  Node: TCharacterData;
  Text: UnicodeString;
  First, Last, I: LongInt;
  Block: TElement;
  IsAtStart, IsAtEnd, WasSpace, IsNeeded: Boolean;
  Wanted: WideChar;
  Old: TBoundary;

  function IsBlank(C: WideChar): Boolean;
  begin
    Result := (C = ' ') or (C = kNoBreakSpace);
  end;

  { Changes the run of spaces from First to Last. }
  procedure FixRun;
  var
    K: LongInt;
  begin
    WasSpace := False;
    for K := First to Last do
    begin
      IsNeeded := WasSpace or (K = 1) and IsAtStart or (K = Length(Text)) and IsAtEnd;
      if IsNeeded then Wanted := kNoBreakSpace else Wanted := ' ';
      WasSpace := not IsNeeded;
      if Text[K] <> Wanted then Node.ReplaceData(K - 1, 1, Wanted);
    end;
  end;

begin
  if not Place.Node.IsTextNode or KeepsSpaces then Exit;
  Node := TCharacterData(Place.Node);
  Text := Node.Data;
  Old := Place;
  Block := BlockAround(Node);
  Place := BoundaryOf(Node, 0);
  IsAtStart := LeafInBlock(Block, False) = nil;
  Place := BoundaryOf(Node, Length(Text));
  IsAtEnd := LeafInBlock(Block, True) = nil;
  { the run at the caret, and the one before the last letter that was typed }
  I := Old.Offset;
  if (I > 0) and not IsBlank(Text[I]) then Dec(I);
  First := I + 1;
  Last := I;
  while (First > 1) and IsBlank(Text[First - 1]) do Dec(First);
  while (Last < Length(Text)) and IsBlank(Text[Last + 1]) do Inc(Last);
  FixRun;
  if I < Old.Offset then
  begin
    First := Old.Offset + 1;
    Last := Old.Offset;
    while (Last < Length(Text)) and IsBlank(Text[Last + 1]) do Inc(Last);
    FixRun;
  end;
  Place := Old;
end;

{ --- taking out --- }

{ Two blocks become one: what is in the second one goes to the end of the first, up to the next block or line break. }
procedure TEditing.Join(First, Second: TElement);
var
  Moving: array of TNode;
  Node, Next: TNode;
  Around: TContainerNode;
  Target: TContainerNode;
  Before: TNode;
  I: LongInt;
begin
  { a filler at the end of the first one is over }
  Node := First.LastChild;
  if IsBreak(Node) and not First.Contains(Second) then
  begin
    if (Place.Node = First) and (Place.Offset > Node.NodeIndex) then Place.Offset := Node.NodeIndex;
    Node.Remove;
  end;
  { where it goes: into the first block, before the second one if that is in it }
  Target := First;
  Before := nil;
  if First.Contains(Second) then
  begin
    Before := Second;
    while Before.ParentNode <> First do Before := Before.ParentNode;
  end;
  { what goes: if the first is in the second, then what comes behind it }
  if Second.Contains(First) then
  begin
    Node := First;
    while Node.ParentNode <> Second do Node := Node.ParentNode;
    Node := Node.NextSibling;
  end
  else Node := Second.FirstChild;
  Moving := nil;
  while (Node <> nil) and not IsBlock(Node) do
  begin
    Next := Node.NextSibling;
    Insert(Node, Moving, Length(Moving));
    if IsBreak(Node) then Break;
    Node := Next;
  end;
  if not Place.Node.IsConnected then Place := BoundaryOf(First, NodeLength(First));
  for I := 0 to High(Moving) do
    { the line break that ended the line is over, unless it is all there is }
    if IsBreak(Moving[I]) and (I > 0) then Moving[I].Remove
    else Target.Insert(Moving[I], Before);
  { what is empty now goes, with all that it was alone in }
  Node := Second;
  while (Node <> Host) and (Node.FirstChild = nil) and not Node.Contains(First) do
  begin
    Around := TContainerNode(Node.ParentNode);
    Node.Remove;
    Node := Around;
  end;
  Fill(First);
end;

procedure TEditing.DeleteBetween(First, Last: TBoundary);
var
  Range: TRange;
  Upper, Lower: TElement;
  Node: TNode;
begin
  Upper := BlockAround(First.Node);
  Lower := BlockAround(Last.Node);
  Range := TRange.Create(Host.GetDocument);
  Range.First := First;
  Range.Last := Last;
  Range.DeleteContents;
  { the text in which it began is still there, and there the caret stays }
  if First.Node.IsConnected and (First.Offset <= NodeLength(First.Node)) then Place := First
  else Place := Range.First;
  { a text with nothing in it is of no use }
  Node := Place.Node;
  if Node.IsTextNode and (NodeLength(Node) = 0) then
  begin
    Place := BoundaryOf(Node.ParentNode, Node.NodeIndex);
    Node.Remove;
  end;
  if (Lower <> Upper) and Lower.IsConnected and Upper.IsConnected then
  begin
    LaidOut(Host);
    Join(Upper, Lower);
  end;
  LaidOut(Host);
  Fill(BlockAround(Place.Node));
  Settle;
  FixSpaces;
end;

{ Nothing is marked: takes out what is before or behind the caret. At the edge of a block that joins two of them. }
procedure TEditing.DeleteOne(Step: TCaretStep; IsForward: Boolean);
var
  Block, Other: TElement;
  Node: TNode;
  Text: UnicodeString;
  Start, Stop: LongInt;
  Old: TBoundary;
begin
  Settle;
  Block := BlockAround(Place.Node);
  if Place.Node.IsTextNode then
  begin
    Text := TCharacterData(Place.Node).Data;
    Start := Place.Offset;
    Stop := Place.Offset;
    if Step = kWord then
    begin
      if IsForward then Stop := WordStep(Text, Stop, True) else Start := WordStep(Text, Start, False);
    end
    else if IsForward then
    begin
      if Stop < Length(Text) then
      begin
        Inc(Stop);
        { several spaces in the file are one in the page }
        if IsSpace(Text[Stop]) and not KeepsSpaces then
          while (Stop < Length(Text)) and IsSpace(Text[Stop + 1]) do Inc(Stop)
        { a letter of two halves }
        else if (Stop < Length(Text)) and (Ord(Text[Stop + 1]) and $FC00 = $DC00) then Inc(Stop);
      end;
    end
    else if Start > 0 then
    begin
      Dec(Start);
      if IsSpace(Text[Start + 1]) and not KeepsSpaces then
        while (Start > 0) and IsSpace(Text[Start]) do Dec(Start)
      else if (Start > 0) and (Ord(Text[Start + 1]) and $FC00 = $DC00) then Dec(Start);
    end;
    { Spaces at the beginning or at the end of a block are not seen. Then the caret is at its edge. }
    if (Start < Stop) and not KeepsSpaces and (Start = 0) and not IsForward and IsSpace(Text[1]) then
    begin
      Old := Place;
      Place.Offset := 0;
      if LeafInBlock(Block, False) = nil then Start := Stop else Place := Old;
    end
    else if (Start < Stop) and not KeepsSpaces and (Stop = Length(Text)) and IsForward and IsSpace(Text[Stop]) then
    begin
      Old := Place;
      Place.Offset := Stop;
      if LeafInBlock(Block, True) = nil then Start := Stop else Place := Old;
    end;
    if Start < Stop then
    begin
      DeleteBetween(BoundaryOf(Place.Node, Start), BoundaryOf(Place.Node, Stop));
      Exit;
    end;
  end;
  Node := LeafInBlock(Block, IsForward);
  { behind the last line there is a filler, which is not seen }
  if IsForward and IsBreak(Node) then
  begin
    Old := Place;
    Place := BoundaryOf(Node.ParentNode, Node.NodeIndex + 1);
    if LeafInBlock(Block, True) = nil then Node := nil else Place := Old;
  end;
  if Node <> nil then
  begin
    if Node.IsTextNode then
    begin
      { it goes on in the text beside this one }
      if IsForward then Place := BoundaryOf(Node, 0) else Place := BoundaryOf(Node, NodeLength(Node));
      if NodeLength(Node) > 0 then DeleteOne(Step, IsForward);
      Exit;
    end;
    DeleteBetween(BoundaryOf(Node.ParentNode, Node.NodeIndex), BoundaryOf(Node.ParentNode, Node.NodeIndex + 1));
    Exit;
  end;
  { the edge of the block }
  Node := Leaf(IsForward);
  if Node = nil then
  begin
    { an empty heading or list at the very beginning at least becomes an ordinary line }
    if not IsForward and (Block <> Host) and (Block.HTMLTag = kLiTag) then LeaveList(Block);
    Exit;
  end;
  Other := BlockAround(Node.ParentNode);
  { each cell of a table stays as it is }
  if (Other.HTMLTag in [kTdTag, kThTag]) or (Block.HTMLTag in [kTdTag, kThTag]) then Exit;
  { a line across the page is a block by itself }
  if IsThing(Node) and IsBlock(Node) then
  begin
    Node.Remove;
    Exit;
  end;
  if IsForward then Join(Block, Other)
  else
  begin
    if Node.IsTextNode then Place := BoundaryOf(Node, NodeLength(Node))
    else Place := BoundaryOf(Node.ParentNode, Node.NodeIndex + Ord(not IsBreak(Node)));
    Join(Other, Block);
  end;
  LaidOut(Host);
  Settle;
  FixSpaces;
end;

{ --- writing --- }

procedure TEditing.InsertText(const Text: UnicodeString);
var
  Node: TText;
  Next: TNode;
  Index: LongInt;
begin
  if Text = '' then Exit;
  DropFiller;
  Settle;
  if Place.Node.IsTextNode then
  begin
    TCharacterData(Place.Node).ReplaceData(Place.Offset, 0, Text);
    Inc(Place.Offset, Length(Text));
  end
  else
  begin
    Node := TText.Create(Host.GetDocument, Text);
    Next := Place.Node.FirstChild;
    for Index := 1 to Place.Offset do
      if Next <> nil then Next := Next.NextSibling;
    TContainerNode(Place.Node).Insert(Node, Next);
    Place := BoundaryOf(Node, Length(Text));
  end;
  LaidOut(Host);
  FixSpaces;
end;

{ Divides all that is between the place and the block, so that the place is directly in the block. }
procedure TEditing.SplitTo(Block: TElement);
var
  Node, Child, Next, Second: TNode;
  Index: LongInt;
begin
  if Place.Node.IsTextNode then
  begin
    Node := Place.Node;
    if Place.Offset = 0 then Place := BoundaryOf(Node.ParentNode, Node.NodeIndex)
    else
    begin
      if Place.Offset < NodeLength(Node) then TText(Node).SplitText(Place.Offset);
      Place := BoundaryOf(Node.ParentNode, Node.NodeIndex + 1);
    end;
  end;
  while Place.Node <> Block do
  begin
    Node := Place.Node;
    { at one of its ends it stays whole }
    if Place.Offset = 0 then
    begin
      Place := BoundaryOf(Node.ParentNode, Node.NodeIndex);
      Continue;
    end;
    if Place.Offset < NodeLength(Node) then
    begin
      Second := Node.CloneNode(False);
      Child := Node.FirstChild;
      for Index := 1 to Place.Offset do Child := Child.NextSibling;
      while Child <> nil do
      begin
        Next := Child.NextSibling;
        TContainerNode(Second).Insert(Child, nil);
        Child := Next;
      end;
      TContainerNode(Node.ParentNode).Insert(Second, Node.NextSibling);
    end;
    Place := BoundaryOf(Node.ParentNode, Node.NodeIndex + 1);
  end;
end;

procedure TEditing.InsertLineBreak;
var
  Block: TElement;
  Node, Next: TNode;
  Around: TContainerNode;
  Index: LongInt;
begin
  Block := BlockAround(Place.Node);
  if KeepsSpaces then
  begin
    { There a line end in the text is enough. One at the very end is not seen, so it needs a second one. }
    Settle;
    if LeafInBlock(Block, True) = nil then
      if not Place.Node.IsTextNode or (Place.Offset = NodeLength(Place.Node)) and
        (TCharacterData(Place.Node).Data[Place.Offset] <> #10) then
      begin
        InsertText(#10#10);
        Dec(Place.Offset);
        Exit;
      end;
    InsertText(#10);
    Exit;
  end;
  DropFiller;
  { The break stands beside the text, in the same element. }
  if Place.Node.IsTextNode then SplitTo(TElement(Place.Node.ParentNode));
  Around := TContainerNode(Place.Node);
  Next := Around.FirstChild;
  for Index := 1 to Place.Offset do
    if Next <> nil then Next := Next.NextSibling;
  Node := NewElement(kBrTag);
  Around.Insert(Node, Next);
  Place := BoundaryOf(Around, Node.NodeIndex + 1);
  LaidOut(Host);
  { behind the last break a line begins only if there is something in it }
  if LeafInBlock(Block, True) = nil then Around.Insert(NewElement(kBrTag), Node.NextSibling);
end;

{ Enter in an empty item ends the list: the item becomes an ordinary line behind it. An item in the middle divides the
  list in two. }
function TEditing.LeaveList(Item: TElement): Boolean;
var
  List, Rest, Line: TElement;
  Next, After: TNode;
begin
  Result := (Item.ParentNode is TElement) and (TElement(Item.ParentNode).HTMLTag in [kUlTag, kOlTag]) and
    (Item.ParentNode <> Host);
  if not Result then Exit;
  List := TElement(Item.ParentNode);
  { in a list within a list it goes on with the outer one }
  if (List.ParentNode is TElement) and (TElement(List.ParentNode).HTMLTag in [kUlTag, kOlTag]) then
    Line := NewElement(kLiTag)
  else Line := NewElement(kDivTag);
  while Item.FirstChild <> nil do Line.Insert(Item.FirstChild, nil);
  if Item.NextSibling <> nil then
  begin
    { what follows is a list of its own }
    Rest := TElement(List.CloneNode(False));
    Next := Item.NextSibling;
    while Next <> nil do
    begin
      After := Next.NextSibling;
      Rest.Insert(Next, nil);
      Next := After;
    end;
    if NextElement(Rest, Rest) <> nil then
      TContainerNode(List.ParentNode).Insert(Rest, List.NextSibling);
  end;
  TContainerNode(List.ParentNode).Insert(Line, List.NextSibling);
  Item.Remove;
  if NextElement(List, List) = nil then List.Remove;
  Place := BoundaryOf(Line, 0);
  Fill(Line);
end;

{ A new block like the one with the caret in it, with all that was behind the caret. }
procedure TEditing.InsertParagraph;
var
  Block, New_: TElement;
  Node, Next: TNode;
  Index: LongInt;
  IsAtEnd, IsEmpty: Boolean;
begin
  Settle;
  Block := BlockAround(Place.Node);
  { where only text is wanted, and in a cell of a table, there are no paragraphs }
  if KeepsSpaces or (Block.HTMLTag in [kTdTag, kThTag, kCaptionTag, kSummaryTag]) then
  begin
    InsertLineBreak;
    Exit;
  end;
  Node := LeafInBlock(Block, True);
  IsAtEnd := (not Place.Node.IsTextNode or (Place.Offset = NodeLength(Place.Node))) and
    ((Node = nil) or IsBreak(Node) and (Node.NextSibling = nil));
  IsEmpty := IsAtEnd and (LeafInBlock(Block, False) = nil) and
    (not Place.Node.IsTextNode or (Place.Offset = 0));
  if IsEmpty and (Block.HTMLTag = kLiTag) and LeaveList(Block) then Exit;
  { Behind a heading comes ordinary text. In the host itself the lines get blocks of their own. }
  if (Block = Host) or IsAtEnd and (Block.HTMLTag in [kH1Tag, kH2Tag, kH3Tag, kH4Tag, kH5Tag, kH6Tag]) then
    New_ := NewElement(kDivTag)
  else
  begin
    New_ := TElement(Block.CloneNode(False));
    { two elements must not have the same name }
    New_.RemoveAttribute(TQualifiedName(kIdAttr));
  end;
  SplitTo(Block);
  Node := Block.FirstChild;
  for Index := 1 to Place.Offset do Node := Node.NextSibling;
  while (Node <> nil) and not ((Block = Host) and IsBlock(Node)) do
  begin
    Next := Node.NextSibling;
    New_.Insert(Node, nil);
    { in the host only this line belongs to it }
    if (Block = Host) and IsBreak(Node) then
    begin
      Node := Next;
      Break;
    end;
    Node := Next;
  end;
  if Block = Host then Block.Insert(New_, Node)
  else TContainerNode(Block.ParentNode).Insert(New_, Block.NextSibling);
  Fill(Block);
  Place := BoundaryOf(New_, 0);
  Fill(New_);
  LaidOut(Host);
  Node := LeafInBlock(New_, True);
  if (Node <> nil) and Node.IsTextNode then Place := BoundaryOf(Node, 0);
  FixSpaces;
end;

{ from the clipboard: each line becomes one of the page }
procedure TEditing.InsertLines(const Text: UnicodeString);
var
  Start, I: LongInt;
begin
  if KeepsSpaces then
  begin
    InsertText(Text);
    Exit;
  end;
  Start := 1;
  for I := 1 to Length(Text) + 1 do
    if (I > Length(Text)) or (Text[I] = #10) then
    begin
      InsertText(Copy(Text, Start, I - Start));
      if I <= Length(Text) then InsertParagraph;
      Start := I + 1;
    end;
end;

{ --- the whole --- }

{ Scrolls the page if the caret is outside of the window now. }
procedure Reveal(const Place: TBoundary; Host: TElement);
var
  Page: TPageLayout;
  Caret: TRectF;
  Node: TNode;
begin
  Page := LaidOut(Host);
  if (Page = nil) or not CaretRectOf(Page, Place, Caret) then Exit;
  if (Caret.Y >= 0) and (Caret.Bottom <= Page.Size.Height) then Exit;
  Node := Place.Node;
  while (Node <> Host) and not IsBlock(Node) do Node := Node.ParentNode;
  ScrollIntoView(TElement(Node), 'nearest', 'nearest');
end;

function EditPage(Target: TNode; const InputType, Data: UnicodeString): Boolean;
var
  Editing: TEditing;
  Window: TDOMWindow;
  Selection: TDOMSelection;
  HasData, IsMarked: Boolean;
  Before: TBoundary;
begin
  Result := False;
  Window := WindowOf(Target);
  if Window = nil then Exit;
  Editing := Default(TEditing);
  Editing.Host := HostWithKeyboard(Window);
  if (Editing.Host = nil) or not CaretInPage(Window, Editing.Place) then Exit;
  Selection := SelectionOf(Window);
  HasData := (InputType = 'insertText') or (InputType = 'insertFromPaste');
  if not AskBeforeInput(Editing.Host, InputType, Data, HasData) then Exit(True);
  { a script has heard of it, and may have changed everything }
  if (HostWithKeyboard(Window) <> Editing.Host) or not CaretInPage(Window, Editing.Place) or
    (LaidOut(Editing.Host) = nil) then Exit(True);
  IsMarked := (Selection.Focus.Node <> nil) and not Selection.Range.IsCollapsed and
    Editing.Host.Contains(Selection.Range.First.Node) and Editing.Host.Contains(Selection.Range.Last.Node);
  if not IsMarked and (InputType = 'deleteByCut') then Exit;
  Before := Editing.Place;
  BeginStep;
  if IsMarked then Editing.DeleteBetween(Selection.Range.First, Selection.Range.Last);
  if InputType = 'insertText' then Editing.InsertText(Data)
  else if InputType = 'insertFromPaste' then Editing.InsertLines(Data)
  else if InputType = 'insertParagraph' then Editing.InsertParagraph
  else if InputType = 'insertLineBreak' then Editing.InsertLineBreak
  else if IsMarked then
  else if InputType = 'deleteContentBackward' then Editing.DeleteOne(kCharacter, False)
  else if InputType = 'deleteContentForward' then Editing.DeleteOne(kCharacter, True)
  else if InputType = 'deleteWordBackward' then Editing.DeleteOne(kWord, False)
  else if InputType = 'deleteWordForward' then Editing.DeleteOne(kWord, True);
  FinishStep(Editing.Host, InputType, Before, Editing.Place);
  if Editing.Place.Node.IsConnected then
  begin
    Selection.SetEnds(Editing.Place, Editing.Place);
    Reveal(Editing.Place, Editing.Host);
  end;
  SendInput('input', Editing.Host, InputType, Data, HasData);
  Result := True;
end;

procedure RegisterPageEditing;
begin
  EditsPage := EditPage;
end;

end.
