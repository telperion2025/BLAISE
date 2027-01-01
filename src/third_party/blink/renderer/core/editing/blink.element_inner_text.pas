{ blink.element_inner_text - the text of an element as it is seen. After Chromium 150's
  third_party/blink/renderer/core/editing/element_inner_text.cc. Copyright 2018 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.element_inner_text;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom, blink.range;

{ like textContent if it is not shown at all }
function SeenText(Element: TElement): UnicodeString;
{ the same for what lies between two places, as somebody has marked it }
function SeenTextBetween(const First, Last: TBoundary): UnicodeString;

implementation

uses
  Math, blink.css_value_keywords, blink.element_geometry, blink.inline_item, blink.inline_node, blink.layout_object,
  blink.layout_style, blink.computed_style, blink.page_layout, blink.qualified_name,
  blink.string_functions, blink.style_engine, blink.text_places;

type
  Kw = TCSSValueID;

  { Goes through the boxes of an element and writes down what somebody would see. }
  TCollector = record
    Text: UnicodeString;
    { line feeds that come only if something follows }
    Breaks: LongInt;
    { only what lies between the two }
    HasEnds: Boolean;
    First, Last: TBoundary;
    procedure Flush;
    procedure Add(const S: UnicodeString);
    procedure Break_(Count: LongInt);
    procedure AddText(Box: TLayoutObject);
    procedure AddOption(Option: TElement);
    procedure AddOptions(Around: TElement);
    procedure GoThrough(Node: TNode);
    procedure GoThroughChildren(Node: TNode);
    procedure GoThroughBlock(Node: TNode; Count: LongInt);
  end;

{ Something follows, so the line feeds before it count. }
procedure TCollector.Flush;
begin
  while Breaks > 0 do
  begin
    Text := Text + #10;
    Dec(Breaks);
  end;
end;

procedure TCollector.Add(const S: UnicodeString);
begin
  if S = '' then Exit;
  Flush;
  Text := Text + S;
end;

{ Wants at least this many line feeds here. Those of two boxes that meet are not added up, and there are none at the
  beginning. }
procedure TCollector.Break_(Count: LongInt);
begin
  if (Text <> '') and (Count > Breaks) then Breaks := Count;
end;

{ without the spaces that do not count }
procedure TCollector.AddText(Box: TLayoutObject);
var
  Block: TLayoutObject;
  Data: TInlineNodeData;
  I: SizeInt;
  Start, Stop: LongInt;
begin
  { Something that has room but is not seen. }
  if Box.Style.Visibility <> Kw.kVisible then Exit;
  { The text of a whole paragraph was made ready together, without the spaces that do not count. This finds the part
    that came from this box. }
  Block := Box.Parent;
  while (Block <> nil) and Block.IsLayoutInline do Block := Block.Parent;
  if not (Block is TLayoutBlockFlow) or (TLayoutBlockFlow(Block).InlineData = nil) then Exit;
  Data := InlineNodeDataOf(TLayoutBlockFlow(Block));
  Start := 0;
  Stop := MaxInt;
  { of a text in which an end lies only a part counts }
  if HasEnds and (Box.Node = First.Node) then Start := ToRow(TLayoutText(Box), First.Offset);
  if HasEnds and (Box.Node = Last.Node) then Stop := ToRow(TLayoutText(Box), Last.Offset);
  for I := 0 to High(Data.Items) do
    if (Data.Items[I].LayoutObject = Box) and not Data.Items[I].IsGeneratedForLineBreak then
      Add(Copy(Data.Text, Max(Start, Data.Items[I].StartOffset) + 1,
        Min(Stop, Data.Items[I].EndOffset) - Max(Start, Data.Items[I].StartOffset)));
end;

{ Each choice of a list is on a line of its own. }
procedure TCollector.AddOption(Option: TElement);
begin
  Break_(1);
  Add(SimplifyWhiteSpace(Option.TextContent));
  Break_(1);
end;

{ A list has no boxes for its choices, so the elements are looked through. }
procedure TCollector.AddOptions(Around: TElement);
var
  Node: TNode;
begin
  Node := NextNode(Around, Around);
  while Node <> nil do
  begin
    if not Node.IsElementNode or not (TElement(Node).HasTagName(kOptionTag) or
      TElement(Node).HasTagName(kOptgroupTag)) then
    begin
      Node := NextNode(Node, Around);
      Continue;
    end;
    if TElement(Node).HasTagName(kOptionTag) then AddOption(TElement(Node))
    else
    begin
      Break_(1);
      AddOptions(TElement(Node));
      Break_(1);
    end;
    Node := NextNodeSkippingChildren(Node, Around);
  end;
end;

procedure TCollector.GoThroughChildren(Node: TNode);
begin
  Node := Node.FirstChild;
  while Node <> nil do
  begin
    GoThrough(Node);
    Node := Node.NextSibling;
  end;
end;

{ A block begins and ends a line. }
procedure TCollector.GoThroughBlock(Node: TNode; Count: LongInt);
begin
  Break_(Count);
  GoThroughChildren(Node);
  Break_(Count);
end;

{ is there another row in the table behind this one? }
function HasRowBehind(Row: TLayoutObject): Boolean;
var
  Section: TLayoutObject;
begin
  if Row.NextSibling <> nil then Exit(True);
  Section := Row.Parent;
  if (Section = nil) or not Section.IsTableSection then Exit(False);
  Section := Section.NextSibling;
  while Section <> nil do
  begin
    if Section.IsTableSection and (Section.FirstChild <> nil) then Exit(True);
    Section := Section.NextSibling;
  end;
  Result := False;
end;

{ Is the node in a slot whose content is not shown? That is so in a closed details element. The walk goes through the
  children as they are in the document, and does not meet the slot. }
function IsInHiddenSlot(Node: TNode): Boolean;
var
  Around: TElement;
begin
  Around := FlatParentElement(Node);
  while (Around <> nil) and (Around <> Node.ParentNode) do
  begin
    if (StyleOf(Around) <> nil) and (StyleOf(Around).ContentVisibility = Kw.kHidden) then Exit(True);
    Around := FlatParentElement(Around);
  end;
  Result := False;
end;

{ Adds what a node shows. How it is separated from its neighbours depends on its box. }
procedure TCollector.GoThrough(Node: TNode);
var
  Box: TLayoutObject;
  Element: TElement;
begin
  if HasEnds and ((CompareBoundaries(BoundaryOf(Node, NodeLength(Node)), First) < 0) or
    (CompareBoundaries(BoundaryOf(Node, 0), Last) > 0)) then Exit;
  if IsInHiddenSlot(Node) then Exit;
  Box := LayoutObjectOf(Node);
  if Node.IsTextNode then
  begin
    if Box <> nil then AddText(Box);
    Exit;
  end;
  if not Node.IsElementNode then Exit;
  Element := TElement(Node);
  { Not seen itself, but something in it may be. }
  if (Box = nil) or (Box.Style.Visibility <> Kw.kVisible) then
  begin
    GoThroughChildren(Node);
    Exit;
  end;
  if Box.Style.ContentVisibility = Kw.kHidden then Exit;
  if Element.HasTagName(kSelectTag) then AddOptions(Element)
  else if Element.HasTagName(kOptionTag) then AddOption(Element)
  else if Element.HasTagName(kBrTag) then
  begin
    GoThroughChildren(Node);
    Flush;
    Text := Text + #10;
  end
  { Tabs between cells, and line feeds between rows. }
  else if Box.Style.Display = TDisplay.kTableCell then
  begin
    GoThroughChildren(Node);
    if Box.IsTableCell and (Box.NextSibling <> nil) then Add(#9);
  end
  else if Box.Style.Display = TDisplay.kTableRow then
  begin
    GoThroughChildren(Node);
    if Box.IsTableRow and HasRowBehind(Box) then Add(#10);
  end
  { A paragraph has an empty line around it. }
  else if Element.HasTagName(kPTag) then GoThroughBlock(Node, 2)
  else if not Box.IsInline and not Box.IsTableSection then GoThroughBlock(Node, 1)
  else GoThroughChildren(Node);
end;

{ What innerText and outerText give. }
function SeenText(Element: TElement): UnicodeString;
var
  Collector: TCollector;
  Around: TElement;
begin
  { Not shown at all: all of its text, as it is written. }
  if BoxOf(Element) = nil then
    if not Element.IsConnected or (StyleOf(Element) = nil) or
      (StyleOf(Element).Display <> TDisplay.kContents) then
      Exit(Element.TextContent);
  { Nothing in a part of the page that is hidden this way counts. }
  Around := Element;
  while Around <> nil do
  begin
    if (StyleOf(Around) <> nil) and (StyleOf(Around).ContentVisibility = Kw.kHidden) then Exit('');
    Around := FlatParentElement(Around);
  end;
  Collector := Default(TCollector);
  if Element.HasTagName(kSelectTag) then Collector.AddOptions(Element)
  else if Element.HasTagName(kOptionTag) then Collector.AddOption(Element)
  else Collector.GoThroughChildren(Element);
  Result := Collector.Text;
end;

{ What somebody gets who copies it. }
function SeenTextBetween(const First, Last: TBoundary): UnicodeString;
var
  Collector: TCollector;
  Around: TNode;
begin
  if LaidOut(First.Node) = nil then Exit('');
  Collector := Default(TCollector);
  Collector.HasEnds := True;
  Collector.First := First;
  Collector.Last := Last;
  { the nearest node with both in it }
  Around := First.Node;
  while (Around <> nil) and not Around.Contains(Last.Node) do Around := Around.ParentNode;
  if Around = nil then Exit('');
  if Around.IsTextNode then Collector.GoThrough(Around) else Collector.GoThroughChildren(Around);
  Result := Collector.Text;
end;

end.
