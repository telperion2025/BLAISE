{ blink.text_finder - looks for a word in a page and marks it. After Chromium 150's third_party/blink/renderer/core/
  editing/finder/text_finder.cc and find_buffer.cc. Copyright (C) 2009 Google Inc. and 2018-2025 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Capital letters and accents do not count: "uber" finds "Über". Neither does it matter how the text is divided into
  elements, but nothing is found that goes from one block into the next.

  What is different here:
  - all of the page is looked through at once, and what is found is counted each time;
  - only the one that is looked at is marked, and that is the selection of the page;
  - what is in fields, in frames and in shadow trees is not looked through. }
unit blink.text_finder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.local_frame;

type
  TFindWay = (
    { the first one from where the mark is. For a word that is still being typed }
    kFindHere,
    kFindNext, kFindPrevious);

{ Marks the text and scrolls to it. Behind the last one comes the first again. Count is how often it is in the page, and
  Index which of them is marked, from 1 on. False if it is not there; then nothing is marked. }
function FindText(Window: TDOMWindow; const Text: UnicodeString; Way: TFindWay; out Index, Count: LongInt): Boolean;

implementation

uses
  icu.normalizer2, icu.ucase, blink.computed_style, blink.css_value_keywords, blink.dom, blink.element_geometry,
  blink.layout_object, blink.page_layout, blink.range, blink.selection, blink.text_places, gfx.geometry;

type
  { The text of the page as it is compared, and where each of its characters is from. }
  TFindBuffer = record
    Text: UnicodeString;
    Count: LongInt;
    { one for each character: which of the nodes, and where in it }
    Places: array of record
      Node, Offset: LongInt;
    end;
    Nodes: array of TNode;
    NodeCount: LongInt;
    procedure Add(C: WideChar; Offset: LongInt);
    procedure AddText(Node: TNode);
  end;

{ The letter without its accent, and as a small one. #0 for an accent that stands by itself. }
function Folded(C: WideChar): WideChar;
var
  A, B: LongWord;
  Small: LongInt;
  S: PWideChar;
  First, Second: LongInt;
begin
  case C of
    'A'..'Z': Exit(WideChar(Ord(C) + 32));
    #$00A0: Exit(' ');
    { the quotation marks and dashes of a book are found by those of a keyboard }
    #$2018, #$2019: Exit('''');
    #$201C, #$201D: Exit('"');
    #$2010, #$2011: Exit('-');
  end;
  if C < #$00C0 then Exit(C);
  A := Ord(C);
  if (A and $F800) = $D800 then Exit(C);
  if GetCombiningClass(A) <> 0 then Exit(#0);
  while GetRawDecomposition(A, First, Second) do
  begin
    B := Second;
    if (First <= 0) or (First > $FFFF) or (B = 0) or (GetCombiningClass(B) = 0) then Break;
    A := First;
  end;
  S := nil;
  Small := ucase_toFullFolding(A, S);
  { ß would be two letters, and stays as it is }
  if (Small > UCASE_MAX_STRING_LENGTH) and (Small <= $FFFF) then A := Small;
  Result := WideChar(A);
end;

procedure TFindBuffer.Add(C: WideChar; Offset: LongInt);
begin
  if Count = Length(Text) then
  begin
    SetLength(Text, Count * 2 + 4096);
    SetLength(Places, Length(Text));
  end;
  Places[Count].Node := NodeCount - 1;
  Places[Count].Offset := Offset;
  Inc(Count);
  Text[Count] := C;
end;

{ Spaces and line ends in a row are seen as one space, and so they are here. }
procedure TFindBuffer.AddText(Node: TNode);
var
  Data: UnicodeString;
  I: LongInt;
  C: WideChar;
begin
  if NodeCount = Length(Nodes) then SetLength(Nodes, NodeCount * 2 + 256);
  Nodes[NodeCount] := Node;
  Inc(NodeCount);
  Data := TCharacterData(Node).Data;
  for I := 1 to Length(Data) do
  begin
    C := Data[I];
    if (C = #9) or (C = #10) or (C = #13) then C := ' ';
    if C = #$00AD then Continue;
    C := Folded(C);
    if C = #0 then Continue;
    if (C = ' ') and (Count > 0) and (Text[Count] = ' ') then Continue;
    Add(C, I - 1);
  end;
end;

{ the block around the box of a text }
function BlockAround(Box: TLayoutObject): TLayoutObject;
begin
  Result := Box;
  while (Result <> nil) and Result.IsInline do Result := Result.Parent;
end;

function FindText(Window: TDOMWindow; const Text: UnicodeString; Way: TFindWay; out Index, Count: LongInt): Boolean;
var
  Buffer: TFindBuffer;
  Wanted: UnicodeString;
  Selection: TDOMSelection;
  Mark: TBoundary;
  Node: TNode;
  Block, Last: TLayoutObject;
  I, At, From, Chosen, First: LongInt;
  C: WideChar;
  Around: TNode;
  Caret: TRectF;
begin
  Index := 0;
  Count := 0;
  Result := False;
  if (Window.Document = nil) or (LaidOut(Window.Document) = nil) then Exit;
  Wanted := '';
  for I := 1 to Length(Text) do
  begin
    C := Folded(Text[I]);
    if C <> #0 then Wanted := Wanted + C;
  end;
  Selection := SelectionOf(Window);
  if Wanted = '' then
  begin
    Selection.Clear;
    Exit;
  end;
  Mark := Default(TBoundary);
  if Selection.Focus.Node <> nil then Mark := Selection.Range.First;
  { where the mark is in the text. -1: nowhere }
  From := -1;
  Buffer := Default(TFindBuffer);
  Last := nil;
  Node := NextNode(Window.Document);
  while Node <> nil do
  begin
    if Node.IsTextNode and (LayoutObjectOf(Node) <> nil) and
      (LayoutObjectOf(Node).Style.Visibility = TCSSValueID.kVisible) then
    begin
      Block := BlockAround(LayoutObjectOf(Node));
      { nothing goes over this }
      if (Block <> Last) and (Buffer.Count > 0) then Buffer.Add(#0, 0);
      Last := Block;
      At := Buffer.Count;
      Buffer.AddText(Node);
      if Node = Mark.Node then
      begin
        From := At;
        while (From < Buffer.Count) and (Buffer.Places[From].Offset < Mark.Offset) do Inc(From);
      end;
    end
    { a line that was ended by hand divides nothing, but there is a space }
    else if (Node is TElement) and (LayoutObjectOf(Node) <> nil) and LayoutObjectOf(Node).IsBR and
      (Buffer.Count > 0) and
      (Buffer.Text[Buffer.Count] <> ' ') then Buffer.Add(' ', 0);
    Node := NextNode(Node);
  end;
  SetLength(Buffer.Text, Buffer.Count);
  { all of them are counted, and on the way the right one is found }
  Chosen := 0;
  First := 0;
  At := Pos(Wanted, Buffer.Text);
  while At > 0 do
  begin
    Inc(Count);
    if First = 0 then First := At;
    case Way of
      kFindHere: if (Index = 0) and (At - 1 >= From) then Chosen := At;
      kFindNext: if (Index = 0) and (At - 1 > From) then Chosen := At;
      { the last one before the mark, or the last of all }
      kFindPrevious: if (At - 1 < From) or (From < 0) then Chosen := At;
    end;
    if Way = kFindPrevious then
    begin
      if Chosen = At then Index := Count;
    end
    else if (Index = 0) and (Chosen > 0) then Index := Count;
    I := At;
    At := Pos(Wanted, Buffer.Text, At + Length(Wanted));
    { round from the other end }
    if (At = 0) and (Chosen = 0) then
      if Way = kFindPrevious then
      begin
        Chosen := I;
        Index := Count;
      end
      else
      begin
        Chosen := First;
        Index := 1;
      end;
  end;
  if Count = 0 then
  begin
    Selection.Clear;
    Exit;
  end;
  Result := True;
  Dec(Chosen);
  Mark := BoundaryOf(Buffer.Nodes[Buffer.Places[Chosen].Node], Buffer.Places[Chosen].Offset);
  Inc(Chosen, Length(Wanted) - 1);
  Node := Buffer.Nodes[Buffer.Places[Chosen].Node];
  Selection.SetEnds(Mark, BoundaryOf(Node, Buffer.Places[Chosen].Offset + 1));
  Around := Mark.Node.ParentNode;
  { only if it is not to be seen already }
  if CaretRectOf(LaidOut(Mark.Node), Mark, Caret) and (Caret.Y >= 0) and
    (Caret.Bottom <= LaidOut(Mark.Node).Size.Height) then Exit;
  if Around is TElement then ScrollIntoView(TElement(Around), 'center', 'nearest');
end;

end.
