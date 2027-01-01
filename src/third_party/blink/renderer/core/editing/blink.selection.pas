{ blink.selection - what somebody has marked in a page: with the mouse, with the keys or by a script. After Chromium
  150's third_party/blink/renderer/core/editing/dom_selection.cc, frame_selection.cc, selection_controller.cc,
  selection_modifier.cc and visible_units_word.cc. Copyright (C) 2004-2012 Apple Inc., 2012-2020 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  Every window has one selection. It is a Range, and which of its two ends moves: that end is called the focus, and the
  other one the anchor. A text field has one of its own, which TTextControl keeps as two numbers; the mouse works on
  either of them here, and FieldPlace says where in the shadow tree of the field a number is.

  What is different here:
  - the selection has no granularity that scripts could set, and no gravity;
  - up and down go by the place on the screen, but nothing goes by sentences or paragraphs;
  - only text can be marked, not a picture by itself. }
unit blink.selection;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.script_wrappable, blink.heap, blink.dom, blink.local_frame, blink.range, blink.layout_result,
  blink.form_state, blink.layout_object;

type
  TDOMSelection = class(TScriptWrappable)
  private
    { the event selectionchange is on its way }
    FIsTelling: Boolean;
    procedure RangeChanged(Changed: TRange);
    function IsUsable: Boolean;
  public
    Window: TDOMWindow;
    { nil if nothing is marked. If both ends are the same, it is only a place }
    Range: TRange;
    { the end that moves is the first one }
    IsBackward: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Anchor: TBoundary;
    function Focus: TBoundary;
    procedure SetEnds(const AnAnchor, AFocus: TBoundary);
    procedure Clear;
    { as it is seen }
    function Text: UnicodeString;
    { the event for the page, and the picture }
    procedure Changed;
  end;

  { how far a key goes }
  TCaretStep = (kCharacter, kWord, kLine, kLineEnd, kAll);

{ never nil }
function SelectionOf(Window: TDOMWindow): TDOMSelection;
{ which part of the item at Index is marked, as places in the row of its block. False if none is }
function MarkedPart(Items: TFragmentItems; Index: LongInt; out Start, Stop: LongInt): Boolean;
{ the place in the shadow tree of a text field for a place in its value }
function FieldPlace(Field: TTextControl; Offset: LongInt): TBoundary;
{ where the caret of a text field is, in its value }
function CaretOffset(Field: TTextControl): LongInt;
{ all of the page, or of the field that has the focus }
procedure SelectAll(Window: TDOMWindow);
{ what is marked in the window or in the field that has the focus, for the clipboard }
function MarkedText(Window: TDOMWindow): UnicodeString;
{ scrolls the inside of a text field so that its caret can be seen }
procedure RevealCaret(Field: TTextControl);
{ the same for a place in Host, a part of the page that somebody writes in }
procedure RevealPlace(const Place: TBoundary; Host: TElement);
{ the place one step on }
function StepFrom(const Place: TBoundary; Step: TCaretStep; IsForward: Boolean): TBoundary;

{ The start of the next word, or that of the one before the place. }
function WordStep(const Text: UnicodeString; Offset: LongInt; IsForward: Boolean): LongInt;

{ --- parts of a page that can be written in: blink.page_editing does the writing --- }

{ The outermost element around the node into which one may write just as well, or nil. With designMode it is the body. }
function EditingHostOf(Node: TNode): TElement;
{ the one that the keyboard writes into, or nil }
function HostWithKeyboard(Window: TDOMWindow): TElement;
{ Where the caret is in it: the end of the selection that moves, or the beginning of the host if the selection is
  elsewhere. False if the keyboard writes into nothing of that kind. }
function CaretInPage(Window: TDOMWindow; out Place: TBoundary): Boolean;
{ The same for drawing it. Box is the block with the caret in it. False too if something is marked. }
function SeenCaret(Window: TDOMWindow; out Place: TBoundary; out Box: TLayoutObject): Boolean;

procedure RegisterSelection;

implementation

uses
  SysUtils, Math, gfx.transform, base.strings.string_view, icu.brkiter, blink.computed_style, blink.css_value_keywords,
  blink.dom_geometry, blink.element_geometry, blink.element_inner_text, blink.focus_controller, blink.event,
  blink.event_handler,
  blink.event_loop, blink.html_methods, blink.idl, blink.keyboard_event_manager, blink.page_layout,
  blink.qualified_name, blink.shadow_elements, blink.text_painter, blink.text_places, blink.v8_binding;

type
  Kw = TCSSValueID;

  { tells the document that something else is marked now }
  TSelectionTask = class(TTask)
  public
    Selection: TDOMSelection;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { What the mouse is marking: whole letters, words or paragraphs. What the first click has marked stays marked
    whichever way the mouse goes from there. }
  TMarking = class(TGarbageCollected)
  public
    { it began on something that cannot be marked }
    IsOff: Boolean;
    { nil if it is in the page }
    Field: TTextControl;
    Unit_: (kLetters, kWords, kBlocks);
    { in the page }
    First, Last: TBoundary;
    { in the field }
    Start, Stop: LongInt;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Marking: TPersistent<TMarking>;
  Words: TBreakIterator;

{ --- the object --- }

function SelectionOf(Window: TDOMWindow): TDOMSelection;
begin
  Result := TDOMSelection(Window.Parts['selection']);
  if Result <> nil then Exit;
  Result := TDOMSelection.Create;
  Result.Window := Window;
  Window.Parts['selection'] := Result;
end;

procedure TDOMSelection.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Range);
end;

function TDOMSelection.IdlInterface: LongInt;
begin
  Result := iSelection;
end;

{ What was marked may have been taken out of the page. }
function TDOMSelection.IsUsable: Boolean;
begin
  Result := (Range <> nil) and (Range.First.Node.TreeRoot is TDocument) and Range.First.Node.IsConnected and
    (Range.First.Node.GetDocument = Window.Document);
end;

function TDOMSelection.Anchor: TBoundary;
begin
  if not IsUsable then Result := Default(TBoundary)
  else if IsBackward then Result := Range.Last
  else Result := Range.First;
end;

function TDOMSelection.Focus: TBoundary;
begin
  if not IsUsable then Result := Default(TBoundary)
  else if IsBackward then Result := Range.First
  else Result := Range.Last;
end;

{ A script has the range and has moved it. }
procedure TDOMSelection.RangeChanged(Changed: TRange);
begin
  if Changed = Range then Self.Changed;
end;

{ A new range each time: a script that has asked for the old one keeps that as it was. }
procedure TDOMSelection.SetEnds(const AnAnchor, AFocus: TBoundary);
var
  New_: TRange;
begin
  New_ := TRange.Create(Window.Document);
  IsBackward := CompareBoundaries(AFocus, AnAnchor) < 0;
  if IsBackward then
  begin
    New_.First := AFocus;
    New_.Last := AnAnchor;
  end
  else
  begin
    New_.First := AnAnchor;
    New_.Last := AFocus;
  end;
  if (Range <> nil) and (CompareBoundaries(New_.First, Range.First) = 0) and
    (CompareBoundaries(New_.Last, Range.Last) = 0) then Exit;
  if Range <> nil then Range.OnChange := nil;
  Range := New_;
  Range.OnChange := RangeChanged;
  Changed;
end;

procedure TDOMSelection.Clear;
begin
  if Range = nil then Exit;
  Range.OnChange := nil;
  Range := nil;
  IsBackward := False;
  Changed;
end;

procedure TDOMSelection.Changed;
var
  Task: TSelectionTask;
begin
  Inc(Window.MarkVersion);
  if FIsTelling then Exit;
  FIsTelling := True;
  Task := TSelectionTask.Create;
  Task.Selection := Self;
  PostTask(Task);
end;

function TDOMSelection.Text: UnicodeString;
begin
  if not IsUsable or Range.IsCollapsed then Exit('');
  Result := SeenTextBetween(Range.First, Range.Last);
end;

procedure TSelectionTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Selection);
end;

procedure TSelectionTask.Run;
begin
  Selection.FIsTelling := False;
  if Selection.Window.Document <> nil then Selection.Window.Document.Fire('selectionchange');
end;

procedure TMarking.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Field);
  Visitor.Trace(First.Node);
  Visitor.Trace(Last.Node);
end;

{ --- text fields --- }

{ In the shadow tree each line is a text of its own, and there is a <br> between them. }
function FieldPlace(Field: TTextControl; Offset: LongInt): TBoundary;
var
  Editor: TElement;
  Node: TNode;
  Index: LongInt;
begin
  Result := Default(TBoundary);
  Editor := InnerEditorOf(Field);
  if Editor = nil then Exit;
  Node := Editor.FirstChild;
  Index := 0;
  while Node <> nil do
  begin
    if Node.IsTextNode then
    begin
      if Offset <= NodeLength(Node) then Exit(BoundaryOf(Node, Offset));
      Offset := Offset - NodeLength(Node);
    end
    else
    begin
      if Offset = 0 then Exit(BoundaryOf(Editor, Index));
      Dec(Offset);
    end;
    Node := Node.NextSibling;
    Inc(Index);
  end;
  Result := BoundaryOf(Editor, Index);
end;

{ and back }
function FieldOffset(Field: TTextControl; const Place: TBoundary): LongInt;
var
  Editor: TElement;
  Node: TNode;
  Index: LongInt;
begin
  Result := 0;
  Editor := InnerEditorOf(Field);
  if (Editor = nil) or (Place.Node = nil) then Exit;
  Node := Editor.FirstChild;
  Index := 0;
  while (Node <> nil) and not ((Place.Node = Editor) and (Index = Place.Offset)) do
  begin
    if Node = Place.Node then Exit(Result + Place.Offset);
    if Node.IsTextNode then Result := Result + NodeLength(Node) else Inc(Result);
    Node := Node.NextSibling;
    Inc(Index);
  end;
  Result := Min(Result, Length(Field.Value));
end;

function CaretOffset(Field: TTextControl): LongInt;
begin
  if Field.Direction = kBackwardDirection then Result := Field.SelectionStart else Result := Field.SelectionEnd;
end;

procedure RevealCaret(Field: TTextControl);
var
  Page: TPageLayout;
  Editor: TElement;
  Caret, Room: TRectF;
  Now_: TPointF;
  X, Y: Double;

  { how far something from A to B must move to be within From and To_ }
  function Missing(A, B, From, To_: Double): Double;
  begin
    if B > To_ then Result := B - To_ else Result := 0;
    if A - Result < From then Result := A - From;
  end;

begin
  Editor := InnerEditorOf(Field);
  Page := LaidOut(Field);
  if (Page = nil) or (Editor = nil) then Exit;
  { making the layout may have made a new shadow tree }
  Editor := InnerEditorOf(Field);
  if not CaretRectOf(Page, FieldPlace(Field, CaretOffset(Field)), Caret) then Exit;
  { of a field with one line its inner part scrolls, and of the others the field itself }
  if Field.HTMLTag = kTextareaTag then Editor := Field;
  Room := BoundingClientRect(Editor);
  X := Missing(Caret.X, Caret.X + 1, Room.X, Room.Right);
  Y := Missing(Caret.Y, Caret.Bottom, Room.Y, Room.Bottom);
  if (X <> 0) or (Y <> 0) then
  begin
    Now_ := ScrollPositionOf(Editor);
    if ScrollNodeTo(Editor, Now_.X + X, Now_.Y + Y) then
    begin
      Page := LaidOut(Field);
      if not CaretRectOf(Page, FieldPlace(Field, CaretOffset(Field)), Caret) then Exit;
    end;
  end;
  { and the page, if the field is larger than the window or has been scrolled away }
  ScrollPartIntoView(Field, Caret);
end;

procedure RevealPlace(const Place: TBoundary; Host: TElement);
var
  Page: TPageLayout;
  Caret: TRectF;
  Node: TNode;
begin
  Page := LaidOut(Host);
  if (Page = nil) or not CaretRectOf(Page, Place, Caret) then Exit;
  { the innermost element that has a box of its own }
  Node := Place.Node;
  while (Node <> Host) and (Node <> nil) and not (Node.IsElementNode and (LayoutObjectOf(Node) is TLayoutBox)) do
    Node := Node.ParentNode;
  if Node <> nil then ScrollPartIntoView(TElement(Node), Caret);
end;

{ The place in the line above or below that is nearest to the caret. Beyond the first and the last line it is the
  beginning or the end of the text. }
function LineInField(Field: TTextControl; Offset: LongInt; IsForward: Boolean): LongInt;
var
  Page: TPageLayout;
  Caret: TRectF;
  Y: Double;
  Place: TBoundary;
  IsInside: Boolean;
begin
  Page := LaidOut(Field);
  if (Page = nil) or (InnerEditorOf(Field) = nil) or not CaretRectOf(Page, FieldPlace(Field, Offset), Caret) then
    Exit(-1);
  if IsForward then Y := Caret.Bottom + Caret.Height / 2 else Y := Caret.Y - Caret.Height / 2;
  Place := PlaceNear(Page, InnerEditorOf(Field), Caret.X, Y, IsInside);
  if IsInside then Exit(FieldOffset(Field, Place));
  if IsForward then Result := Length(Field.Value) else Result := 0;
end;

{ --- what is marked --- }

{ the field in whose shadow tree a node is, or nil }
function FieldOf(Node: TNode): TTextControl;
var
  Root: TNode;
begin
  Result := nil;
  Root := Node.TreeRoot;
  if not (Root is TShadowRoot) or not (TShadowRoot(Root).Host is TTextControl) then Exit;
  if InnerEditorOf(TShadowRoot(Root).Host).Contains(Node) then Result := TTextControl(TShadowRoot(Root).Host);
end;

function MarkedPart(Items: TFragmentItems; Index: LongInt; out Start, Stop: LongInt): Boolean;
var
  Node: TNode;
  Field: TTextControl;
  Selection: TDOMSelection;
  Window: TDOMWindow;
begin
  Start := 0;
  Stop := 0;
  Result := False;
  Node := Items.Items[Index].LayoutObject.Node;
  if Node = nil then Exit;
  Window := WindowOf(Node);
  if Window = nil then Exit;
  if Node.TreeRoot is TShadowRoot then
  begin
    Field := FieldOf(Node);
    if (Field = nil) or (Field.GetDocument.FocusedElement <> Field) or (Field.SelectionStart = Field.SelectionEnd) then
      Exit;
    Exit(PartOfItem(Items, Index, FieldPlace(Field, Field.SelectionStart), FieldPlace(Field, Field.SelectionEnd), Start,
      Stop));
  end;
  Selection := TDOMSelection(Window.Parts['selection']);
  if (Selection = nil) or not Selection.IsUsable or Selection.Range.IsCollapsed then Exit;
  if Items.Items[Index].Style.UserSelect = Kw.kNone then Exit;
  Result := PartOfItem(Items, Index, Selection.Range.First, Selection.Range.Last, Start, Stop);
end;

{ the field with the focus, or nil }
function FocusedField(Window: TDOMWindow): TTextControl;
begin
  Result := nil;
  if (Window.Document.FocusedElement is TTextControl) and (InnerEditorOf(Window.Document.FocusedElement) <> nil) then
    Result := TTextControl(Window.Document.FocusedElement);
end;

procedure SelectAll(Window: TDOMWindow);
var
  Field: TTextControl;
begin
  Field := FocusedField(Window);
  if Field <> nil then Field.Select(0, MaxInt)
  else if Window.Document.Body <> nil then
    SelectionOf(Window).SetEnds(BoundaryOf(Window.Document.Body, 0),
      BoundaryOf(Window.Document.Body, NodeLength(Window.Document.Body)));
end;

function MarkedText(Window: TDOMWindow): UnicodeString;
var
  Field: TTextControl;
begin
  Field := FocusedField(Window);
  if Field = nil then Exit(SelectionOf(Window).Text);
  { what is in a password stays there }
  if Field.HasAttribute(kTypeAttr) and (GetInputType(Field) = kPassword) then Exit('');
  Result := Copy(Field.Value, Field.SelectionStart + 1, Field.SelectionEnd - Field.SelectionStart);
end;

{ --- words --- }

{ The word around a place in a text, or the spaces if it is in them. A place at the end of a word belongs to what is
  behind it, unless there is nothing. }
procedure WordAround(const Text: UnicodeString; Offset: LongInt; out Start, Stop: LongInt);
begin
  Start := 0;
  Stop := Length(Text);
  if Text = '' then Exit;
  if Words = nil then Words := TBreakIterator.Create(TBreakRules.Word);
  Words.SetText(SV(Text));
  if Offset >= Length(Text) then Offset := Length(Text) - 1;
  Start := 0;
  Stop := Words.Next;
  while (Stop >= 0) and (Stop <= Offset) do
  begin
    Start := Stop;
    Stop := Words.Next;
  end;
  if Stop < 0 then Stop := Length(Text);
end;

{ is there a letter or a number in it? }
function IsWordPart(const Text: UnicodeString; Start, Stop: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := True;
  for I := Start + 1 to Stop do
    case Text[I] of
      '0'..'9', 'A'..'Z', 'a'..'z', '_', #$00AA..#$1FFF, #$2C00..#$2DFF, #$3040..#$FEFF: Exit;
    end;
  Result := False;
end;

function WordStep(const Text: UnicodeString; Offset: LongInt; IsForward: Boolean): LongInt;
var
  Start, Stop: LongInt;
begin
  if IsForward then
  begin
    { over the word, and over what is behind it }
    while Offset < Length(Text) do
    begin
      WordAround(Text, Offset, Start, Stop);
      Offset := Stop;
      if Offset >= Length(Text) then Break;
      WordAround(Text, Offset, Start, Stop);
      if IsWordPart(Text, Start, Stop) then Break;
    end;
    Exit(Offset);
  end;
  while Offset > 0 do
  begin
    WordAround(Text, Offset - 1, Start, Stop);
    Offset := Start;
    if IsWordPart(Text, Start, Stop) then Break;
  end;
  Result := Offset;
end;

{ --- steps --- }

function IsLineBreak(Node: TNode): Boolean; inline;
begin
  Result := (Node is TElement) and (TElement(Node).HTMLTag = kBrTag);
end;

{ the nearest block around a node }
function BlockOf(Node: TNode): TNode;
var
  Box: TLayoutObject;
begin
  Box := LayoutObjectOf(Node);
  while (Box <> nil) and (Box.IsInline or (Box.Node = nil)) do Box := Box.Parent;
  if Box = nil then Result := Node.GetDocument.Body else Result := Box.Node;
end;

{ the next text or line break that is seen, in that direction }
function LeafBeside(Node: TNode; IsForward: Boolean): TNode;
begin
  Result := Node;
  repeat
    if IsForward then Result := NextNode(Result) else Result := PreviousNode(Result);
  until (Result = nil) or (LayoutObjectOf(Result) <> nil) and (Result.IsTextNode or IsLineBreak(Result));
end;

{ From the edge of a text, or from an empty line, to the next place where a caret looks different. An empty line has only
  a line break in it, and the caret stands before that. False: the next letter follows in the same line, in the text
  Next. }
function StepOverEdge(const Place: TBoundary; IsForward: Boolean; out Next: TBoundary): Boolean;
var
  Node, Leaf: TNode;
  Index: LongInt;
begin
  Next := Place;
  Result := True;
  Node := Place.Node;
  if not Node.IsTextNode then
  begin
    Node := Node.FirstChild;
    for Index := 1 to Place.Offset do
      if Node <> nil then Node := Node.NextSibling;
    { somewhere else: all goes on from the nearest text }
    if not IsLineBreak(Node) then
    begin
      Next := InText(Place, IsForward);
      Exit(not Next.Node.IsTextNode or (BlockOf(Next.Node) <> BlockOf(Place.Node)));
    end;
  end;
  Leaf := LeafBeside(Node, IsForward);
  if Leaf = nil then Exit;
  if Leaf.IsTextNode then
  begin
    if IsForward then Next := BoundaryOf(Leaf, 0) else Next := BoundaryOf(Leaf, NodeLength(Leaf));
    { behind a line break a line begins, as in another block }
    Exit((BlockOf(Leaf) <> BlockOf(Node)) or IsForward and IsLineBreak(Node));
  end;
  { a line break that ends the line of the text is passed over at once }
  if IsForward and Node.IsTextNode and (BlockOf(Leaf) = BlockOf(Node)) then
  begin
    Node := Leaf;
    Leaf := LeafBeside(Node, True);
    { nothing is behind it, and so there is no line }
    if Leaf = nil then Exit;
    if Leaf.IsTextNode then
    begin
      Next := BoundaryOf(Leaf, 0);
      Exit;
    end;
  end
  else if not IsForward then
  begin
    { the end of the line before }
    Node := LeafBeside(Leaf, False);
    if (Node <> nil) and Node.IsTextNode and (BlockOf(Node) = BlockOf(Leaf)) then
    begin
      Next := BoundaryOf(Node, NodeLength(Node));
      Exit;
    end;
  end;
  Next := BoundaryOf(Leaf.ParentNode, Leaf.NodeIndex);
end;

function StepFrom(const Place: TBoundary; Step: TCaretStep; IsForward: Boolean): TBoundary;
var
  Text: UnicodeString;
  Page: TPageLayout;
  Caret: TRectF;
  Y, Way: Double;
  Tries: LongInt;
  IsInside: Boolean;
  Other: TBoundary;
begin
  Page := LaidOut(Place.Node);
  Result := Place;
  if (Page = nil) or (Place.Node = nil) then Exit;
  if (Step = kCharacter) and not (Place.Node.IsTextNode and
    (IsForward and (Place.Offset < NodeLength(Place.Node)) or not IsForward and (Place.Offset > 0))) then
  begin
    if StepOverEdge(Place, IsForward, Result) then Exit;
  end
  else Result := InText(Place, IsForward);
  case Step of
    kCharacter, kWord:
      begin
        if not Result.Node.IsTextNode then Exit;
        Text := TCharacterData(Result.Node).Data;
        { over to the next text }
        if IsForward and (Result.Offset >= Length(Text)) then
          Other := InText(BoundaryOf(Result.Node.ParentNode, Result.Node.NodeIndex + 1), True)
        else if not IsForward and (Result.Offset = 0) then
          Other := InText(BoundaryOf(Result.Node.ParentNode, Result.Node.NodeIndex), False)
        else Other := Result;
        if not Other.Node.IsTextNode then Exit;
        Result := Other;
        Text := TCharacterData(Result.Node).Data;
        if Step = kWord then Result.Offset := WordStep(Text, Result.Offset, IsForward)
        else if IsForward and (Result.Offset < Length(Text)) then
        begin
          Inc(Result.Offset);
          { a letter of two halves }
          if (Result.Offset < Length(Text)) and (Ord(Text[Result.Offset + 1]) and $FC00 = $DC00) then
            Inc(Result.Offset);
        end
        else if not IsForward and (Result.Offset > 0) then
        begin
          Dec(Result.Offset);
          if (Result.Offset > 0) and (Ord(Text[Result.Offset + 1]) and $FC00 = $DC00) then Dec(Result.Offset);
        end;
      end;
    kLine:
      begin
        if not CaretRectOf(Page, Result, Caret) then Exit;
        Way := Max(Caret.Height, 4);
        if not IsForward then Way := -Way;
        Y := Caret.Y + Caret.Height / 2;
        { the gap between two paragraphs may be larger than a line }
        for Tries := 1 to 20 do
        begin
          Y := Y + Way;
          Other := PlaceNear(Page, Place.Node.TreeRoot, Caret.X, Y, IsInside);
          if (Other.Node <> nil) and IsInside and (CompareBoundaries(Other, Place) <> 0) then Exit(Other);
        end;
      end;
    kLineEnd:
      begin
        if not CaretRectOf(Page, Result, Caret) then Exit;
        if IsForward then Way := 1.0e6 else Way := -1.0e6;
        Other := PlaceNear(Page, BlockOf(Result.Node), Way, Caret.Y + Caret.Height / 2, IsInside);
        if Other.Node <> nil then Result := Other;
      end;
    kAll:
      if IsForward then Result := BoundaryOf(Place.Node.GetDocument.Body, NodeLength(Place.Node.GetDocument.Body))
      else Result := BoundaryOf(Place.Node.GetDocument.Body, 0);
  end;
end;

{ --- parts of a page that can be written in --- }

function EditingHostOf(Node: TNode): TElement;
var
  E: TElement;
begin
  Result := nil;
  if (Node <> nil) and not (Node is TElement) then Node := Node.ParentNode;
  if not (Node is TElement) then Exit;
  E := TElement(Node);
  { what is written into a field belongs to the field }
  if (E.HTMLTag in [kInputTag, kTextareaTag, kSelectTag, kButtonTag]) or not IsContentEditable(E) then Exit;
  Result := E;
  while (Result.ParentElement <> nil) and IsContentEditable(Result.ParentElement) do Result := Result.ParentElement;
  if (Result.HTMLTag = kHtmlTag) and (Result.GetDocument.Body <> nil) then Result := Result.GetDocument.Body;
end;

function HostWithKeyboard(Window: TDOMWindow): TElement;
var
  Document: TDocument;
begin
  Result := nil;
  if Window = nil then Exit;
  Document := Window.Document;
  if Document = nil then Exit;
  if Document.FocusedElement <> nil then Result := EditingHostOf(Document.FocusedElement)
  else if Document.IsDesignMode then Result := EditingHostOf(Document.Body);
end;

function CaretInPage(Window: TDOMWindow; out Place: TBoundary): Boolean;
var
  Host: TElement;
  Inside: TBoundary;
begin
  Place := Default(TBoundary);
  Host := HostWithKeyboard(Window);
  Result := Host <> nil;
  if not Result then Exit;
  Place := SelectionOf(Window).Focus;
  if (Place.Node <> nil) and Host.Contains(Place.Node) then Exit;
  { it has the focus only since a moment ago, and nobody has clicked in it }
  Place := BoundaryOf(Host, 0);
  if LaidOut(Host) = nil then Exit;
  Inside := InText(Place, True);
  if Inside.Node.IsTextNode and Host.Contains(Inside.Node) then Place := Inside;
end;

function SeenCaret(Window: TDOMWindow; out Place: TBoundary; out Box: TLayoutObject): Boolean;
var
  Node: TNode;
  Selection: TDOMSelection;
  Index: LongInt;
begin
  Box := nil;
  Result := CaretInPage(Window, Place);
  if not Result then Exit;
  Selection := SelectionOf(Window);
  if (Selection.Focus.Node <> nil) and not Selection.Range.IsCollapsed then Exit(False);
  { the child that it is before, or the last one }
  Node := Place.Node;
  if not Node.IsTextNode and (Node.FirstChild <> nil) then
  begin
    Node := Node.FirstChild;
    for Index := 1 to Place.Offset do
      if Node.NextSibling <> nil then Node := Node.NextSibling;
    if LayoutObjectOf(Node) = nil then Node := Place.Node;
  end;
  Box := LayoutObjectOf(Node);
  while (Box <> nil) and Box.IsInline do Box := Box.Parent;
  Result := Box <> nil;
end;

{ --- the mouse --- }

{ makes a place larger, to the word or the block around it }
procedure Widen(const Place: TBoundary; out First, Last: TBoundary);
var
  Start, Stop: LongInt;
begin
  First := Place;
  Last := Place;
  if Place.Node = nil then Exit;
  case Marking.Obj.Unit_ of
    kWords:
      if Place.Node.IsTextNode then
      begin
        WordAround(TCharacterData(Place.Node).Data, Place.Offset, Start, Stop);
        First.Offset := Start;
        Last.Offset := Stop;
      end;
    kBlocks:
      begin
        First := BoundaryOf(BlockOf(Place.Node), 0);
        Last := BoundaryOf(First.Node, NodeLength(First.Node));
      end;
  end;
end;

{ The same in the text of a field. }
procedure WidenInField(Offset: LongInt; out Start, Stop: LongInt);
var
  Text: UnicodeString;
begin
  Text := Marking.Obj.Field.Value;
  Start := Offset;
  Stop := Offset;
  case Marking.Obj.Unit_ of
    kWords: WordAround(Text, Offset, Start, Stop);
    kBlocks:
      begin
        { one line }
        while (Start > 0) and (Text[Start] <> #10) do Dec(Start);
        while (Stop < Length(Text)) and (Text[Stop + 1] <> #10) do Inc(Stop);
      end;
  end;
end;

{ Where in the text of the field a point of the window is. }
function OffsetNear(Field: TTextControl; X, Y: Double): LongInt;
var
  Page: TPageLayout;
  IsInside: Boolean;
begin
  Page := LaidOut(Field);
  if (Page = nil) or (InnerEditorOf(Field) = nil) then Exit(0);
  Result := FieldOffset(Field, PlaceNear(Page, InnerEditorOf(Field), X, Y, IsInside));
end;

{ The place in the page that is nearest. What is around the element that was hit is looked through step by step, so that
  a click beside a paragraph does not go to the column next to it. }
function PlaceInPage(Target: TElement; X, Y: Double): TBoundary;
var
  Page: TPageLayout;
  Around: TNode;
  Host: TElement;
  IsInside: Boolean;
begin
  Result := Default(TBoundary);
  Page := LaidOut(Target);
  if Page = nil then Exit;
  { a click into a part that can be written in stays in it, also if there is no text yet }
  Host := EditingHostOf(Target);
  if Host <> nil then
  begin
    Result := PlaceNear(Page, Host, X, Y, IsInside);
    if Result.Node = nil then Result := BoundaryOf(Target, 0);
    Exit;
  end;
  Around := Target;
  while Around <> nil do
  begin
    Result := PlaceNear(Page, Around, X, Y, IsInside);
    if Result.Node <> nil then Exit;
    Around := Around.ParentNode;
  end;
end;

procedure MarkInField(X, Y: Double; Count: LongInt; Modifiers: TModifiers);
var
  Field: TTextControl;
  Start, Stop: LongInt;
begin
  Field := Marking.Obj.Field;
  WidenInField(OffsetNear(Field, X, Y), Start, Stop);
  if (Count > 0) and not (TModifier.kShift in Modifiers) then
  begin
    Marking.Obj.Start := Start;
    Marking.Obj.Stop := Stop;
  end
  else if Count > 0 then
  begin
    { from where the caret has been }
    Marking.Obj.Start := Field.SelectionStart + Field.SelectionEnd - CaretOffset(Field);
    Marking.Obj.Stop := Marking.Obj.Start;
  end;
  if Start < Marking.Obj.Start then Field.Select(Start, Marking.Obj.Stop, kBackwardDirection)
  else Field.Select(Marking.Obj.Start, Max(Stop, Marking.Obj.Stop));
  RevealCaret(Field);
end;

{ The hook of blink.event_handler. }
procedure Mark(Target: TElement; X, Y: Double; Count: LongInt; Modifiers: TModifiers);
var
  Place, First, Last: TBoundary;
  Selection: TDOMSelection;
  E: TEvent;
  Around: TElement;
begin
  if Marking.Obj = nil then Marking.Obj := TMarking.Create;
  if Count > 0 then
  begin
    { the text on a button is not marked, however often somebody presses it }
    Marking.Obj.IsOff := False;
    Around := Target;
    while (Around <> nil) and not Marking.Obj.IsOff do
    begin
      Marking.Obj.IsOff := (Around.HTMLTag in [kButtonTag, kSelectTag]) or
        (Around.HTMLTag = kInputTag) and not IsTextControl(Around);
      Around := FlatParentElement(Around);
    end;
    Marking.Obj.First := Default(TBoundary);
    case Count of
      1: Marking.Obj.Unit_ := kLetters;
      2: Marking.Obj.Unit_ := kWords;
    else
      Marking.Obj.Unit_ := kBlocks;
    end;
    Marking.Obj.Field := nil;
    if (Target is TTextControl) and (InnerEditorOf(Target) <> nil) then Marking.Obj.Field := TTextControl(Target);
  end;
  if Marking.Obj.IsOff then Exit;
  if Marking.Obj.Field <> nil then
  begin
    if Marking.Obj.Field.IsConnected then MarkInField(X, Y, Count, Modifiers);
    Exit;
  end;
  if (Count = 0) and (Marking.Obj.First.Node = nil) then Exit;
  if (Count > 0) and (LaidOut(Target) <> nil) and (LayoutObjectOf(Target) <> nil) and
    (LayoutObjectOf(Target).Style.UserSelect = Kw.kNone) then Exit;
  Place := PlaceInPage(Target, X, Y);
  if (Place.Node = nil) or (Count = 0) and (Place.Node.TreeRoot <> Marking.Obj.First.Node.TreeRoot) then Exit;
  Selection := SelectionOf(WindowOf(Target));
  Widen(Place, First, Last);
  if Count > 0 then
  begin
    { a script may not want it }
    E := TEvent.Create('selectstart', True, True);
    E.IsTrusted := True;
    if not Target.DispatchEvent(E) then Exit;
    if (TModifier.kShift in Modifiers) and (Selection.Anchor.Node <> nil) then
    begin
      Marking.Obj.First := Selection.Anchor;
      Marking.Obj.Last := Selection.Anchor;
    end
    else
    begin
      Marking.Obj.First := First;
      Marking.Obj.Last := Last;
    end;
  end;
  if CompareBoundaries(First, Marking.Obj.First) < 0 then Selection.SetEnds(Marking.Obj.Last, First)
  else if CompareBoundaries(Last, Marking.Obj.Last) > 0 then Selection.SetEnds(Marking.Obj.First, Last)
  else Selection.SetEnds(Marking.Obj.First, Marking.Obj.Last);
end;

{ --- the keys --- }

{ Shift and an arrow make what is marked in the page larger or smaller. Without shift the arrows scroll, unless there is
  a caret that can be written at: then that moves. }
function MoveFocus(Target: TNode; const GivenKey: UnicodeString; Modifiers: TModifiers): Boolean;
var
  Selection: TDOMSelection;
  Step: TCaretStep;
  IsForward: Boolean;
  Host: TElement;
  Place, Next: TBoundary;
  Key: UnicodeString;
begin
  Result := False;
  Key := GivenKey;
  FromMac(Key, Modifiers);
  if WindowOf(Target) = nil then Exit;
  Selection := SelectionOf(WindowOf(Target));
  Host := HostWithKeyboard(WindowOf(Target));
  if Host = nil then
  begin
    if not (TModifier.kShift in Modifiers) then Exit;
    if (Selection.Focus.Node = nil) or Selection.Range.IsCollapsed then Exit;
  end;
  IsForward := (Key = 'ArrowRight') or (Key = 'ArrowDown') or (Key = 'End');
  if (Key = 'ArrowLeft') or (Key = 'ArrowRight') then Step := kCharacter
  else if (Key = 'ArrowUp') or (Key = 'ArrowDown') then Step := kLine
  else if (Key = 'Home') or (Key = 'End') then Step := kLineEnd
  else Exit;
  if TModifier.kControl in Modifiers then
    if Step = kCharacter then Step := kWord else if Step = kLineEnd then Step := kAll;
  Result := True;
  if Host = nil then
  begin
    Selection.SetEnds(Selection.Anchor, StepFrom(Selection.Focus, Step, IsForward));
    Exit;
  end;
  if not CaretInPage(WindowOf(Target), Place) then Exit;
  if (Selection.Focus.Node = nil) or not Host.Contains(Selection.Focus.Node) then Selection.SetEnds(Place, Place);
  { an arrow without shift first goes to the end of what is marked on that side }
  if not (TModifier.kShift in Modifiers) and not Selection.Range.IsCollapsed and (Step = kCharacter) then
  begin
    if IsForward then Next := Selection.Range.Last else Next := Selection.Range.First;
  end
  else if Step = kAll then
  begin
    if IsForward then Next := InText(BoundaryOf(Host, NodeLength(Host)), False)
    else Next := InText(BoundaryOf(Host, 0), True);
  end
  else Next := StepFrom(Place, Step, IsForward);
  { it does not leave the part that can be written in }
  if (Next.Node = nil) or not Host.Contains(Next.Node) then Exit;
  if TModifier.kShift in Modifiers then Selection.SetEnds(Selection.Anchor, Next)
  else Selection.SetEnds(Next, Next);
  RevealPlace(Next, Host);
end;

{ Whoever goes through a form with the tabulator key sees where they are. }
procedure ShowFocused(Element: TElement);
var
  Place: TBoundary;
begin
  if LaidOut(Element) = nil then Exit;
  if IsTextField(Element) then RevealCaret(TTextControl(Element))
  else if IsEditingHost(Element) and CaretInPage(WindowOf(Element), Place) and Element.Contains(Place.Node) then
    RevealPlace(Place, Element)
  { the page in a frame does it for itself }
  else if not (Element.HTMLTag in [kIFrameTag, kFrameTag]) then ScrollIntoView(Element, 'if-needed', 'if-hidden',
    TScrollWay.kAsStyled);
end;

{ --- for scripts --- }

function Own(C: TCall): TDOMSelection; inline;
begin
  Result := TDOMSelection(C.This);
end;

procedure GetSelection(C: TCall);
begin
  if C.This is TDOMWindow then C.Return(SelectionOf(TDOMWindow(C.This)))
  else if WindowOf(TNode(C.This)) = nil then C.ReturnNull
  else C.Return(SelectionOf(WindowOf(TNode(C.This))));
end;

procedure GetEndNode(C: TCall);
var
  Place: TBoundary;
begin
  case C.Member.Code of
    Selection_anchorNode, Selection_baseNode: Place := Own(C).Anchor;
  else
    Place := Own(C).Focus;
  end;
  if Place.Node = nil then C.ReturnNull else C.Return(Place.Node);
end;

procedure GetEndOffset(C: TCall);
begin
  case C.Member.Code of
    Selection_anchorOffset, Selection_baseOffset: C.ReturnInt(Own(C).Anchor.Offset);
  else
    C.ReturnInt(Own(C).Focus.Offset);
  end;
end;

procedure GetIsCollapsed(C: TCall);
begin
  C.ReturnFlag(not Own(C).IsUsable or Own(C).Range.IsCollapsed);
end;

procedure GetRangeCount(C: TCall);
begin
  C.ReturnInt(Ord(Own(C).IsUsable));
end;

procedure GetType(C: TCall);
begin
  if not Own(C).IsUsable then C.ReturnText('None')
  else if Own(C).Range.IsCollapsed then C.ReturnText('Caret')
  else C.ReturnText('Range');
end;

procedure GetDirection(C: TCall);
begin
  if not Own(C).IsUsable or Own(C).Range.IsCollapsed then C.ReturnText('none')
  else if Own(C).IsBackward then C.ReturnText('backward')
  else C.ReturnText('forward');
end;

procedure GetRangeAt(C: TCall);
begin
  if (C.Int(0) <> 0) or not Own(C).IsUsable then
    C.Throw(TDOMExceptionCode.kIndexSizeError, UnicodeString(IntToStr(C.Int(0))) + ' is not a valid index.')
  else C.Return(Own(C).Range);
end;

{ Only the first range counts, and only one of this document. The range itself is taken, so that moving it moves what is
  marked. }
procedure AddRange(C: TCall);
var
  Range: TRange;
begin
  Range := TRange(C.Obj(0));
  if Own(C).IsUsable or (Range.First.Node.TreeRoot <> Own(C).Window.Document) then Exit;
  Own(C).Range := Range;
  Own(C).IsBackward := False;
  Range.OnChange := Own(C).RangeChanged;
  Own(C).Changed;
end;

procedure RemoveRange(C: TCall);
begin
  if Own(C).IsUsable and (Own(C).Range = C.Obj(0)) then Own(C).Clear
  else C.Throw(TDOMExceptionCode.kNotFoundError, 'The given range isn''t in document.');
end;

procedure RemoveAllRanges(C: TCall);
begin
  Own(C).Clear;
end;

{ collapse and setPosition. }
procedure Collapse(C: TCall);
begin
  if C.IsNull(0) then Own(C).Clear
  else if CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) and (TNode(C.Obj(0)).TreeRoot = Own(C).Window.Document) then
    Own(C).SetEnds(BoundaryOf(TNode(C.Obj(0)), C.Int(1)), BoundaryOf(TNode(C.Obj(0)), C.Int(1)));
end;

procedure CollapseTo(C: TCall);
var
  Place: TBoundary;
begin
  if not Own(C).IsUsable then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'there is no selection.');
    Exit;
  end;
  if C.Member.Code = Selection_collapseToStart then Place := Own(C).Range.First else Place := Own(C).Range.Last;
  Own(C).SetEnds(Place, Place);
end;

procedure Extend(C: TCall);
begin
  if TNode(C.Obj(0)).TreeRoot <> Own(C).Window.Document then Exit;
  if not Own(C).IsUsable then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'This Selection object doesn''t have any Ranges.')
  else if CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) then
    Own(C).SetEnds(Own(C).Anchor, BoundaryOf(TNode(C.Obj(0)), C.Int(1)));
end;

procedure SetBaseAndExtent(C: TCall);
begin
  if C.IsNull(0) or C.IsNull(2) then
  begin
    Own(C).Clear;
    Exit;
  end;
  if not CheckPlace(C, TNode(C.Obj(0)), C.Int(1)) or not CheckPlace(C, TNode(C.Obj(2)), C.Int(3)) then Exit;
  if (TNode(C.Obj(0)).TreeRoot = Own(C).Window.Document) and (TNode(C.Obj(2)).TreeRoot = Own(C).Window.Document) then
    Own(C).SetEnds(BoundaryOf(TNode(C.Obj(0)), C.Int(1)), BoundaryOf(TNode(C.Obj(2)), C.Int(3)));
end;

procedure SelectAllChildren(C: TCall);
begin
  if CheckPlace(C, TNode(C.Obj(0)), 0) and (TNode(C.Obj(0)).TreeRoot = Own(C).Window.Document) then
    Own(C).SetEnds(BoundaryOf(TNode(C.Obj(0)), 0), BoundaryOf(TNode(C.Obj(0)), NodeLength(TNode(C.Obj(0)))));
end;

procedure DeleteFromDocument(C: TCall);
begin
  if Own(C).IsUsable then Own(C).Range.DeleteContents;
end;

procedure ContainsNode(C: TCall);
var
  Node: TNode;
  Before, Behind: TBoundary;
begin
  Node := TNode(C.Obj(0));
  if not Own(C).IsUsable or (Node.TreeRoot <> Own(C).Window.Document) or (Node.ParentNode = nil) then
  begin
    C.ReturnFlag(Own(C).IsUsable and (Node = Own(C).Window.Document) and C.Flag(1));
    Exit;
  end;
  Before := BoundaryOf(Node.ParentNode, Node.NodeIndex);
  Behind := BoundaryOf(Node.ParentNode, Before.Offset + 1);
  if C.Flag(1) then
    C.ReturnFlag((CompareBoundaries(Before, Own(C).Range.Last) < 0) and
      (CompareBoundaries(Behind, Own(C).Range.First) > 0))
  else
    C.ReturnFlag((CompareBoundaries(Before, Own(C).Range.First) >= 0) and
      (CompareBoundaries(Behind, Own(C).Range.Last) <= 0));
end;

procedure ToText(C: TCall);
begin
  C.ReturnText(Own(C).Text);
end;

procedure GetComposedRanges(C: TCall);
var
  Range: TStaticRange;
begin
  if not Own(C).IsUsable then
  begin
    C.ReturnObjects([]);
    Exit;
  end;
  Range := TStaticRange.Create;
  Range.First := Own(C).Range.First;
  Range.Last := Own(C).Range.Last;
  C.ReturnObjects([Range]);
end;

{ modify('move' or 'extend', a direction, a unit). Unknown words do nothing. }
procedure Modify(C: TCall);
var
  Way, Unit_: UnicodeString;
  Step: TCaretStep;
  Place: TBoundary;
begin
  if not Own(C).IsUsable or (C.Text(0) <> 'move') and (C.Text(0) <> 'extend') then Exit;
  Way := C.Text(1);
  Unit_ := C.Text(2);
  if (Way <> 'forward') and (Way <> 'right') and (Way <> 'backward') and (Way <> 'left') then Exit;
  if Unit_ = 'character' then Step := kCharacter
  else if Unit_ = 'word' then Step := kWord
  else if Unit_ = 'line' then Step := kLine
  else if Unit_ = 'lineboundary' then Step := kLineEnd
  else if Unit_ = 'documentboundary' then Step := kAll
  else Exit;
  Place := StepFrom(Own(C).Focus, Step, (Way = 'forward') or (Way = 'right'));
  if C.Text(0) = 'move' then Own(C).SetEnds(Place, Place) else Own(C).SetEnds(Own(C).Anchor, Place);
end;

{ --- Range --- }

{ Of all that lies in the range as a whole, and of the parts of texts. }
procedure RangeRects(C: TCall);
var
  Rects: TDOMRectList;
  Quads: TArray<TQuadF>;
  Page: TPageLayout;
  Range: TRange;
  Bounds: TRectF;
  I: SizeInt;
begin
  Range := TRange(C.This);
  Quads := nil;
  Page := nil;
  if Range.First.Node.IsConnected then Page := LaidOut(Range.First.Node);
  if Page <> nil then Quads := QuadsBetween(Page, Range.First, Range.Last, True);
  if C.Member.Code = Range_getBoundingClientRect then
  begin
    Bounds := Default(TRectF);
    for I := 0 to High(Quads) do
      if I = 0 then Bounds := BoundsOfQuad(Quads[I]) else Bounds.Union(BoundsOfQuad(Quads[I]));
    C.Return(TDOMRect.Create(Bounds));
    Exit;
  end;
  Rects := TDOMRectList.Create;
  SetLength(Rects.Rects, Length(Quads));
  for I := 0 to High(Quads) do Rects.Rects[I] := TDOMRect.Create(BoundsOfQuad(Quads[I]));
  C.Return(Rects);
end;

procedure RegisterSelection;
begin
  MarksText := Mark;
  blink.text_painter.MarkedPart := MarkedPart;
  MovesCaret := MoveFocus;
  CaretHasMoved := RevealCaret;
  LineBeside := LineInField;
  ShowsFocus := ShowFocused;
  Method(Window_getSelection, GetSelection);
  Method(DocumentOrShadowRoot_getSelection, GetSelection);
  Getter(Selection_anchorNode, GetEndNode);
  Getter(Selection_focusNode, GetEndNode);
  Getter(Selection_baseNode, GetEndNode);
  Getter(Selection_extentNode, GetEndNode);
  Getter(Selection_anchorOffset, GetEndOffset);
  Getter(Selection_focusOffset, GetEndOffset);
  Getter(Selection_baseOffset, GetEndOffset);
  Getter(Selection_extentOffset, GetEndOffset);
  Getter(Selection_isCollapsed, GetIsCollapsed);
  Getter(Selection_rangeCount, GetRangeCount);
  Getter(Selection_type, GetType);
  Getter(Selection_direction, GetDirection);
  Method(Selection_getRangeAt, GetRangeAt);
  Method(Selection_addRange, AddRange);
  Method(Selection_removeRange, RemoveRange);
  Method(Selection_removeAllRanges, RemoveAllRanges);
  Method(Selection_empty, RemoveAllRanges);
  Method(Selection_collapse, Collapse);
  Method(Selection_setPosition, Collapse);
  Method(Selection_collapseToStart, CollapseTo);
  Method(Selection_collapseToEnd, CollapseTo);
  Method(Selection_extend, Extend);
  Method(Selection_setBaseAndExtent, SetBaseAndExtent);
  Method(Selection_selectAllChildren, SelectAllChildren);
  Method(Selection_deleteFromDocument, DeleteFromDocument);
  Method(Selection_containsNode, ContainsNode);
  Method(Selection_toString, ToText);
  Method(Selection_getComposedRanges, GetComposedRanges);
  Method(Selection_modify, Modify);
  Method(Range_getClientRects, RangeRects);
  Method(Range_getBoundingClientRect, RangeRects);
end;

initialization

finalization
  Words.Free;
end.
