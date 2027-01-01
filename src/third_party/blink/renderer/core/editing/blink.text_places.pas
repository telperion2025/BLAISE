{ blink.text_places - where the letters of a text are: from a place in the document to a place on the screen, and back.
  The caret, marked text and Range.getClientRects() need it. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/offset_mapping.cc, inline_caret_position.cc and fragment_item.cc, and
  core/editing/local_caret_rect.cc and visible_units.cc. Copyright (C) 2004-2010 Apple Inc., 2014-2020 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  A block has the text of all its lines in one row, without the spaces that do not count. What is called a "place in the
  row" here is a number of characters in it.

  What is different here: the original writes down while it takes the spaces out which character went where. Here the two
  texts are compared afterwards, which finds the same as long as text-transform makes no letter longer. The first letter
  of ::first-letter cannot be marked by itself. }
unit blink.text_places;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, gfx.transform, blink.dom, blink.layout_object, blink.layout_result, blink.layout_unit,
    blink.page_layout, blink.range;

{ The place in the document that is nearest to a point of the window, among all text within Around. Node is nil if there
  is no text. IsInside: the point is on a line of text and not only near it. }
function PlaceNear(Page: TPageLayout; Around: TNode; X, Y: Double; out IsInside: Boolean): TBoundary;
{ Which item shows the letter behind a place, and how far from the left (or upper) end of the item the place is. False
  if none of the items has to do with it. }
function FindCaretItem(Items: TFragmentItems; const Place: TBoundary; out Index: LongInt; out Distance: Single): Boolean;
{ Where a caret at that place would be, in the window. It has no width. }
function CaretRectOf(Page: TPageLayout; const Place: TBoundary; out Rect: TRectF): Boolean;
{ What there is to be seen between two places: one piece for each item of text. Boxes that lie between them as a whole
  are there too if WithBoxes is True. }
function QuadsBetween(Page: TPageLayout; const First, Last: TBoundary; WithBoxes: Boolean): TArray<TQuadF>;
{ Which part of an item of text lies between two places, as places in the row. False if none does. }
function PartOfItem(Items: TFragmentItems; Index: LongInt; const First, Last: TBoundary; out Start, Stop: LongInt):
  Boolean;
{ How far from the left end of an item a place in the row is. }
function DistanceInItem(Items: TFragmentItems; Index, Place: LongInt): Single;
{ The place in the row for one in the text of a node, and the other way round. }
function ToRow(Box: TLayoutText; Offset: LongInt): LongInt;
function FromRow(Box: TLayoutText; Place: LongInt): LongInt;
{ Any place in the document as one in a text, if there is a text at it. IsForward: rather the text behind it. }
function InText(const Place: TBoundary; IsForward: Boolean): TBoundary;

implementation

uses
  base.strings.string_view, blink.computed_style, blink.inline_item, blink.inline_node, blink.layout_geometry,
    blink.layout_style, blink.shape_result,
  blink.writing_mode;

{ --- the row --- }

type
  { For each character of the text of a node, and for its end, the place in the row. }
  TTextMap = array of LongInt;

var
  { The one that was asked for last: a long text is asked for once for each of its lines. The pointers are only
    compared. }
  LastBox, LastData: Pointer;
  LastVersion: QWord;
  LastMap: TTextMap;

{ the block with the row in which the text is, or nil }
function RowOf(Box: TLayoutObject): TInlineNodeData;
var
  Block: TLayoutObject;
begin
  Block := Box.Parent;
  while (Block <> nil) and Block.IsLayoutInline do Block := Block.Parent;
  if not (Block is TLayoutBlockFlow) or (TLayoutBlockFlow(Block).InlineData = nil) then Exit(nil);
  Result := InlineNodeDataOf(TLayoutBlockFlow(Block));
end;

function IsSpace(C: WideChar): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13) or (C = #12);
end;

{ Compares the text of the page with the row. }
function MapOf(Box: TLayoutText): TTextMap;
var
  Data: TInlineNodeData;
  { the places in the row that belong to this text }
  Places: array of LongInt;
  Text: UnicodeString;
  I, J, Count, At: LongInt;
  Version: QWord;
begin
  Data := RowOf(Box);
  if Data = nil then Exit(nil);
  Version := SharedVersion;
  if Box.Node <> nil then Version := Version + Box.Node.GetDocument.Version;
  if (Pointer(Box) = LastBox) and (Pointer(Data) = LastData) and (Version = LastVersion) then Exit(LastMap);
  Places := nil;
  Count := 0;
  At := 0;
  for I := 0 to High(Data.Items) do
    if (Data.Items[I].LayoutObject = Box) and not Data.Items[I].IsGeneratedForLineBreak then
    begin
      if Count = 0 then At := Data.Items[I].StartOffset;
      if Count + Data.Items[I].Length > Length(Places) then SetLength(Places, 2 * (Count + Data.Items[I].Length));
      for J := Data.Items[I].StartOffset to Data.Items[I].EndOffset - 1 do
      begin
        Places[Count] := J;
        Inc(Count);
      end;
    end;
  Text := Box.OriginalText;
  Result := nil;
  SetLength(Result, Length(Text) + 1);
  J := 0;
  for I := 1 to Length(Text) do
  begin
    { something that was put in, such as a place where a word may be divided }
    if Length(Text) <> Count then
      while (J < Count) and not IsSpace(Text[I]) and (Data.Text[Places[J] + 1] <> Text[I]) and
        (IsSpace(Data.Text[Places[J] + 1]) or (Data.Text[Places[J] + 1] = #$200B)) do Inc(J);
    if J < Count then At := Places[J];
    Result[I - 1] := At;
    if J >= Count then Continue;
    { a space that was taken out has no place of its own }
    if (Length(Text) <> Count) and IsSpace(Text[I]) and not IsSpace(Data.Text[Places[J] + 1]) then Continue;
    Inc(J);
    At := Places[J - 1] + 1;
  end;
  Result[Length(Text)] := At;
  LastBox := Box;
  LastData := Data;
  LastVersion := Version;
  LastMap := Result;
end;

{ How much of the text of the node belongs to ::first-letter, which has a box of its own. }
function LeftOut(Box: TLayoutText): LongInt;
begin
  Result := 0;
  if Box.Node is TCharacterData then Result := TCharacterData(Box.Node).Length - Length(Box.OriginalText);
  if Result < 0 then Result := 0;
end;

function ToRow(Box: TLayoutText; Offset: LongInt): LongInt;
var
  Map: TTextMap;
begin
  Map := MapOf(Box);
  if Map = nil then Exit(0);
  Offset := Offset - LeftOut(Box);
  if Offset < 0 then Offset := 0;
  if Offset > High(Map) then Offset := High(Map);
  Result := Map[Offset];
end;

function FromRow(Box: TLayoutText; Place: LongInt): LongInt;
var
  Map: TTextMap;
  Low_, High_, Middle: LongInt;
begin
  Map := MapOf(Box);
  if Map = nil then Exit(0);
  { the first character that is not before the place. The numbers never go down }
  Low_ := 0;
  High_ := High(Map);
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_) div 2;
    if Map[Middle] < Place then Low_ := Middle + 1 else High_ := Middle;
  end;
  Result := Low_ + LeftOut(Box);
end;

{ --- items --- }

{ of the page, and not a hyphen or the mark of a list }
function IsTextItem(Item: TFragmentItem): Boolean;
begin
  Result := (Item.ItemType = TFragmentItemType.kText) and not Item.IsGeneratedText and
    (Item.LayoutObject is TLayoutText) and (Item.LayoutObject.Node <> nil);
end;

function TextOfItem(Items: TFragmentItems; Item: TFragmentItem): TStringView16;
begin
  Result := SV(PWideChar(Items.TextContent) + Item.StartOffset, Item.EndOffset - Item.StartOffset);
end;

function DistanceInItem(Items: TFragmentItems; Index, Place: LongInt): Single;
var
  Item: TFragmentItem;
begin
  Item := Items.Items[Index];
  { a line feed has no width }
  if Item.ShapeResult = nil then Exit(0);
  Result := Item.ShapeResult.CreateShapeResult.CaretPositionForOffset(Place - Item.StartOffset, TextOfItem(Items,
    Item));
end;

function PlaceAtDistance(Items: TFragmentItems; Index: LongInt; Distance: Single): LongInt;
var
  Item: TFragmentItem;
begin
  Item := Items.Items[Index];
  Result := Item.StartOffset;
  if Item.ShapeResult = nil then Exit;
  Result := Result + Item.ShapeResult.CreateShapeResult.CaretOffsetForHitTest(Distance, TextOfItem(Items, Item));
  if Result > Item.EndOffset then Result := Item.EndOffset;
end;

{ the box that shows the text at a place. AtEnd: the place is behind it }
function BoxAt(const Place: TBoundary; out AtEnd: Boolean): TLayoutObject;
var
  Child: TNode;
  Index: LongInt;
begin
  AtEnd := False;
  if Place.Node is TCharacterData then Exit(LayoutObjectOf(Place.Node));
  Child := Place.Node.FirstChild;
  Index := Place.Offset;
  while (Child <> nil) and (Index > 0) and (Child.NextSibling <> nil) do
  begin
    Child := Child.NextSibling;
    Dec(Index);
  end;
  AtEnd := Index > 0;
  if Child = nil then Result := nil else Result := LayoutObjectOf(Child);
end;

function FindCaretItem(Items: TFragmentItems; const Place: TBoundary; out Index: LongInt; out Distance: Single): Boolean;
var
  Box: TLayoutObject;
  AtEnd: Boolean;
  Wanted, I: LongInt;
begin
  Index := -1;
  Distance := 0;
  Result := False;
  Box := BoxAt(Place, AtEnd);
  if not (Box is TLayoutText) then Exit;
  Wanted := -1;
  if Place.Node is TCharacterData then Wanted := ToRow(TLayoutText(Box), Place.Offset);
  for I := 0 to High(Items.Items) do
    if (Items.Items[I].LayoutObject = Box) and IsTextItem(Items.Items[I]) then
    begin
      { before the first letter or behind the last one }
      if Wanted < 0 then
      begin
        Index := I;
        if not AtEnd then Break;
        Continue;
      end;
      if Items.Items[I].StartOffset > Wanted then
      begin
        { it was in what is left out between the lines }
        if Index < 0 then Index := I;
        Break;
      end;
      Index := I;
      if Items.Items[I].EndOffset > Wanted then Break;
    end;
  if Index < 0 then Exit;
  if Wanted < 0 then
    if AtEnd then Wanted := Items.Items[Index].EndOffset else Wanted := Items.Items[Index].StartOffset;
  if Wanted < Items.Items[Index].StartOffset then Wanted := Items.Items[Index].StartOffset;
  if Wanted > Items.Items[Index].EndOffset then Wanted := Items.Items[Index].EndOffset;
  Distance := DistanceInItem(Items, Index, Wanted);
  Result := True;
end;

{ --- the window --- }

{ from one corner of a piece to another, by a part of the way }
function Between(const A, B: TPointF; Part: Double): TPointF;
begin
  Result := TPointF.Create(A.X + (B.X - A.X) * Part, A.Y + (B.Y - A.Y) * Part);
end;

{ the part of a piece from one distance to another }
function Slice(const Piece: TShownPiece; From, To_: Single): TQuadF;
var
  Long_: Double;
begin
  Result := Piece.Quad;
  if IsHorizontalWritingMode(Piece.LayoutObject.Style.GetWritingMode) then
  begin
    Long_ := Piece.Size.Width.ToDouble;
    if Long_ <= 0 then Exit;
    Result[0] := Between(Piece.Quad[0], Piece.Quad[1], From / Long_);
    Result[1] := Between(Piece.Quad[0], Piece.Quad[1], To_ / Long_);
    Result[2] := Between(Piece.Quad[3], Piece.Quad[2], To_ / Long_);
    Result[3] := Between(Piece.Quad[3], Piece.Quad[2], From / Long_);
  end
  else
  begin
    Long_ := Piece.Size.Height.ToDouble;
    if Long_ <= 0 then Exit;
    Result[0] := Between(Piece.Quad[0], Piece.Quad[3], From / Long_);
    Result[1] := Between(Piece.Quad[1], Piece.Quad[2], From / Long_);
    Result[2] := Between(Piece.Quad[1], Piece.Quad[2], To_ / Long_);
    Result[3] := Between(Piece.Quad[0], Piece.Quad[3], To_ / Long_);
  end;
end;

{ How far along its line a point is from the beginning of a piece, whichever way that was turned. }
function DistanceAlong(const Piece: TShownPiece; X, Y: Double): Single;
var
  Start, End_: TPointF;
  Long_, Square: Double;
begin
  Start := Piece.Quad[0];
  if IsHorizontalWritingMode(Piece.LayoutObject.Style.GetWritingMode) then
  begin
    End_ := Piece.Quad[1];
    Long_ := Piece.Size.Width.ToDouble;
  end
  else
  begin
    End_ := Piece.Quad[3];
    Long_ := Piece.Size.Height.ToDouble;
  end;
  Square := Sqr(End_.X - Start.X) + Sqr(End_.Y - Start.Y);
  if Square = 0 then Exit(0);
  Result := ((X - Start.X) * (End_.X - Start.X) + (Y - Start.Y) * (End_.Y - Start.Y)) / Square * Long_;
end;

function PlaceNear(Page: TPageLayout; Around: TNode; X, Y: Double; out IsInside: Boolean): TBoundary;
var
  I, Best, Index: LongInt;
  Bounds: TRectF;
  Cost, BestCost, Aside, Across: Double;
  Piece: TShownPiece;
  Item: TFragmentItem;
begin
  Result := Default(TBoundary);
  IsInside := False;
  Best := -1;
  BestCost := 0;
  for I := 0 to Page.PieceCount - 1 do
  begin
    Piece := Page.Piece(I);
    if (Piece.Items = nil) or not IsTextItem(Piece.Items.Items[Piece.ItemIndex]) then Continue;
    if (Around <> nil) and not Around.Contains(Piece.LayoutObject.Node) then Continue;
    Bounds := BoundsOfQuad(Piece.Quad);
    Aside := 0;
    if X < Bounds.X then Aside := Bounds.X - X
    else if X > Bounds.Right then Aside := X - Bounds.Right;
    Across := 0;
    if Y < Bounds.Y then Across := Bounds.Y - Y
    else if Y >= Bounds.Bottom then Across := Y - Bounds.Bottom + 0.01;
    { The right line counts before the right letter. }
    if IsHorizontalWritingMode(Piece.LayoutObject.Style.GetWritingMode) then Cost := Across * 10000 + Aside
    else Cost := Aside * 10000 + Across;
    if (Best >= 0) and (Cost >= BestCost) then Continue;
    Best := I;
    BestCost := Cost;
  end;
  if Best < 0 then Exit;
  Piece := Page.Piece(Best);
  IsInside := BestCost < 10000;
  Item := Piece.Items.Items[Piece.ItemIndex];
  Index := PlaceAtDistance(Piece.Items, Piece.ItemIndex, DistanceAlong(Piece, X, Y));
  if Item.LayoutObject.Node is TCharacterData then
  begin
    Result.Node := Item.LayoutObject.Node;
    Result.Offset := FromRow(TLayoutText(Item.LayoutObject), Index);
  end
  { a line break is an element: the place is before it }
  else Result := BoundaryOf(Item.LayoutObject.Node.ParentNode, Item.LayoutObject.Node.NodeIndex);
end;

function CaretRectOf(Page: TPageLayout; const Place: TBoundary; out Rect: TRectF): Boolean;
var
  Box: TLayoutObject;
  AtEnd: Boolean;
  Index, I: LongInt;
  Distance: Single;
  Piece: TShownPiece;
begin
  Rect := Default(TRectF);
  Result := False;
  if Place.Node = nil then Exit;
  Box := BoxAt(Place, AtEnd);
  if Box = nil then Exit;
  I := Page.FirstPiece(Box);
  while I >= 0 do
  begin
    Piece := Page.Piece(I);
    if Piece.Items <> nil then
    begin
      if not FindCaretItem(Piece.Items, Place, Index, Distance) then
      begin
        { beside a picture or a box }
        Rect := BoundsOfQuad(Piece.Quad);
        if AtEnd then Rect := TRectF.Create(Rect.Right, Rect.Y, 0, Rect.Height)
        else Rect := TRectF.Create(Rect.X, Rect.Y, 0, Rect.Height);
        Exit(True);
      end;
      if Index = Piece.ItemIndex then
      begin
        Rect := BoundsOfQuad(Slice(Piece, Distance, Distance));
        Exit(True);
      end;
    end;
    I := Piece.Next;
  end;
end;

{ --- from one place to another --- }

function PartOfItem(Items: TFragmentItems; Index: LongInt; const First, Last: TBoundary; out Start, Stop: LongInt):
  Boolean;
var
  Item: TFragmentItem;
  Node: TNode;
  Box: TLayoutText;
  Size: LongInt;
begin
  Start := 0;
  Stop := 0;
  Result := False;
  Item := Items.Items[Index];
  if not IsTextItem(Item) then Exit;
  Node := Item.LayoutObject.Node;
  if Node.TreeRoot <> First.Node.TreeRoot then Exit;
  Box := TLayoutText(Item.LayoutObject);
  Start := Item.StartOffset;
  Stop := Item.EndOffset;
  Size := NodeLength(Node);
  { most items lie between the two as a whole, or not at all }
  if (Node <> First.Node) and (CompareBoundaries(BoundaryOf(Node, 0), First) < 0) or
    (Node <> Last.Node) and (CompareBoundaries(BoundaryOf(Node, Size), Last) > 0) then Exit;
  if Node = First.Node then
    if ToRow(Box, First.Offset) > Start then Start := ToRow(Box, First.Offset);
  if Node = Last.Node then
    if ToRow(Box, Last.Offset) < Stop then Stop := ToRow(Box, Last.Offset);
  Result := Start < Stop;
end;

function QuadsBetween(Page: TPageLayout; const First, Last: TBoundary; WithBoxes: Boolean): TArray<TQuadF>;
var
  I, Start, Stop, Count: LongInt;
  From, To_, Swap: Single;
  Piece: TShownPiece;
  Node: TNode;

  procedure Add(const Quad: TQuadF);
  begin
    if Count = Length(Result) then SetLength(Result, 8 + 2 * Count);
    Result[Count] := Quad;
    Inc(Count);
  end;

begin
  Result := nil;
  Count := 0;
  for I := 0 to Page.PieceCount - 1 do
  begin
    Piece := Page.Piece(I);
    Node := Piece.LayoutObject.Node;
    if (Node = nil) or Piece.IsOfContent then Continue;
    if (Piece.Items <> nil) and (Piece.Items.Items[Piece.ItemIndex].ItemType = TFragmentItemType.kText) then
    begin
      if not PartOfItem(Piece.Items, Piece.ItemIndex, First, Last, Start, Stop) then
      begin
        { a place in a text is a rectangle without a width }
        if (Node <> First.Node) or (Node <> Last.Node) or (First.Offset <> Last.Offset) then Continue;
        Start := ToRow(TLayoutText(Piece.LayoutObject), First.Offset);
        Stop := Start;
        if (Start < Piece.Items.Items[Piece.ItemIndex].StartOffset) or (Count > 0) or
          (Start > Piece.Items.Items[Piece.ItemIndex].EndOffset) then Continue;
      end;
      From := DistanceInItem(Piece.Items, Piece.ItemIndex, Start);
      To_ := DistanceInItem(Piece.Items, Piece.ItemIndex, Stop);
      { from right to left }
      if From > To_ then
      begin
        Swap := From;
        From := To_;
        To_ := Swap;
      end;
      Add(Slice(Piece, From, To_));
    end
    else if WithBoxes and Node.IsElementNode and (Node.TreeRoot = First.Node.TreeRoot) and (Node.ParentNode <> nil) and
      (CompareBoundaries(BoundaryOf(Node.ParentNode, Node.NodeIndex), First) >= 0) and
      (CompareBoundaries(BoundaryOf(Node.ParentNode, Node.NodeIndex + 1), Last) <= 0) then
      Add(Piece.Quad);
  end;
  SetLength(Result, Count);
end;

{ --- texts --- }

function InText(const Place: TBoundary; IsForward: Boolean): TBoundary;
var
  Node: TNode;
  Index: LongInt;
begin
  Result := Place;
  if (Place.Node = nil) or Place.Node.IsTextNode then Exit;
  { the node behind the place }
  Node := Place.Node.FirstChild;
  Index := Place.Offset;
  while (Node <> nil) and (Index > 0) do
  begin
    Node := Node.NextSibling;
    Dec(Index);
  end;
  if IsForward then
  begin
    if Node = nil then Node := NextNodeSkippingChildren(Place.Node, nil);
    while (Node <> nil) and not (Node.IsTextNode and (LayoutObjectOf(Node) <> nil)) do Node := NextNode(Node, nil);
    if Node <> nil then Result := BoundaryOf(Node, 0);
    Exit;
  end;
  if Node = nil then
  begin
    Node := Place.Node;
    while Node.LastChild <> nil do Node := Node.LastChild;
  end
  else Node := PreviousNode(Node);
  while (Node <> nil) and not (Node.IsTextNode and (LayoutObjectOf(Node) <> nil)) do Node := PreviousNode(Node);
  if Node <> nil then Result := BoundaryOf(Node, NodeLength(Node));
end;

end.
