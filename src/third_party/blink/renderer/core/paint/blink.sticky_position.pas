{ blink.sticky_position - how far a box with position: sticky is moved to stay within what can be seen. After Chromium
  150's third_party/blink/renderer/core/: page/scrolling/sticky_position_scrolling_constraints.* and
  layout/layout_box_model_object.cc. Copyright The Chromium Authors; 1999 Lars Knoll, Antti Koivisto, 2005-2010 Apple
  Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is
  different here:
  - Pages are drawn as if nothing had been scrolled yet.
  - Both directions belong to the same box that scrolls, as in Chromium without SingleAxisScrollContainers. }
unit blink.sticky_position;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.computed_style, blink.layout_geometry, blink.layout_object;

type
  { all from the corner within the border of the box that scrolls, as if it had not been scrolled }
  TStickyConstraints = record
    { it must stay in this one, and moves with that one }
    Holder, Scroller: TLayoutObject;
    Room, Box, Shown: TPhysicalRect;
  end;

{ position: sticky, and at least one side to stick to }
function HasStickyPosition(Style: TComputedStyle): Boolean;
{ finds it out and keeps it in what blink.paint_layer knows of the box. Those around it must have been asked before }
function ComputeStickyOffset(AnObject: TLayoutObject): TPhysicalOffset; overload;
{ the same if the box that scrolls has been scrolled so far }
function ComputeStickyOffset(AnObject: TLayoutObject; const Scrolled: TPhysicalOffset): TPhysicalOffset; overload;
{ the next box around it that scrolls }
function StickyScroller(AnObject: TLayoutObject): TLayoutObject;
{ False if it has not been laid out }
function StickyConstraintsOf(AnObject: TLayoutObject; out Constraints: TStickyConstraints): Boolean;
{ the next box around it, up to the one that Constraints name, that is sticky too.
  AnObject is the box itself or its holder }
function StickyBoxAround(AnObject: TLayoutObject; const Constraints: TStickyConstraints): TLayoutObject;

implementation

uses
  blink.css_value_keywords, blink.layout_result, blink.layout_style, blink.layout_unit, blink.length,
  blink.length_functions, blink.paint_layer, blink.scrollable_overflow, blink.writing_mode;

type
  Kw = TCSSValueID;

  { one direction }
  TRange = record
    Start, Size: TLayoutUnit;
    function Finish: TLayoutUnit; inline;
  end;

function TRange.Finish: TLayoutUnit;
begin
  Result := Start + Size;
end;

{ both axes work the same way }
function RangeOf(const R: TPhysicalRect; IsHorizontal: Boolean): TRange;
begin
  if IsHorizontal then
  begin
    Result.Start := R.Left;
    Result.Size := R.Width;
  end
  else
  begin
    Result.Start := R.Top;
    Result.Size := R.Height;
  end;
end;

{ without any side it is the same as relative }
function HasStickyPosition(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Position = Kw.kSticky)
    and not (Style.Left.IsAuto and Style.Right.IsAuto and Style.Top.IsAuto and Style.Bottom.IsAuto);
end;

{ where it has to stay: for cells and rows it is the table }
function StickyContainer(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject.ContainingBlock;
  if AnObject.IsTableCell or AnObject.IsTableRow then
    while (Result <> nil) and not Result.IsTable do
      Result := Result.ContainingBlock;
end;

{ the box that a place is counted from }
function LocationContainer(AnObject: TLayoutObject): TLayoutObject;
begin
  { it is not in the lines of an inline }
  if AnObject.IsOutOfFlow then
    Exit(AnObject.ContainingBlock);
  Result := AnObject.Container;
  while (Result <> nil) and Result.IsInline and not Result.IsBox do
    Result := Result.Container;
end;

{ from the corner of AnObject to that of Ancestor, as if nothing were scrolled, turned or sticky }
function OffsetIn(AnObject, Ancestor: TLayoutObject): TPhysicalOffset;
var
  Data: TObjectPaint;
begin
  Result := Default(TPhysicalOffset);
  { one box after the other adds its place }
  while (AnObject <> nil) and (AnObject <> Ancestor) do
  begin
    Data := PaintOf(AnObject);
    if Data <> nil then
      Result := Result + Data.Location;
    AnObject := LocationContainer(AnObject);
  end;
end;

{ the nearest one, from AnObject itself up to Below }
function FirstSticky(AnObject, Below: TLayoutObject): TObjectPaint;
begin
  while (AnObject <> nil) and (AnObject <> Below) do
  begin
    if HasStickyPosition(AnObject.Style) then
      Exit(PaintOf(AnObject));
    if AnObject.IsBox then
      AnObject := LocationContainer(AnObject)
    else
      AnObject := AnObject.Container;
  end;
  Result := nil;
end;

{ around all pieces of an inline }
function LinesBox(Data: TObjectPaint): TPhysicalRect;
var
  Item: TFragmentItem;
begin
  Result := Default(TPhysicalRect);
  if Data.Container <> nil then
    for Item in Data.Container.Items.Items do
      if Item.LayoutObject = Data.LayoutObject then
        Result.Unite(Item.Rect);
end;

{ Box: where it is. Room: it must not leave this. Shown: what can be seen }
function OffsetInAxis(Box, Room: TRange; const Shown: TRange; const AtStart, AtEnd: TLength; IsFlipped: Boolean;
  const BoxShift, RoomShift: TLayoutUnit): TLayoutUnit;
var
  First, Last, Rest, Delta, Free: TLayoutUnit;
begin
  { how far from each edge it must stay }
  First := MinimumValueForLength(AtStart, Shown.Size);
  Last := MinimumValueForLength(AtEnd, Shown.Size);
  { it is larger than the room between both: the side where the text starts counts }
  if not AtStart.IsAuto and not AtEnd.IsAuto then
  begin
    Rest := Shown.Size - Box.Size - First - Last;
    if Rest < 0 then
      if IsFlipped then
        First := First + Rest
      else
        Last := Last + Rest;
  end;
  { those around it have moved already }
  Box.Start := Box.Start + BoxShift + RoomShift;
  Room.Start := Room.Start + RoomShift;
  Result := LayoutUnit(0);
  { up or to the left, to come in at the far edge }
  if not AtEnd.IsAuto then
  begin
    { how far it would have to go }
    Delta := MinLayoutUnit(Shown.Finish - Last - Box.Finish, LayoutUnit(0));
    { and how far it may, until it is at the start of its room }
    Free := MinLayoutUnit(Room.Start - Box.Start, LayoutUnit(0));
    { both are negative, so the larger one is the shorter way }
    Result := Result + MaxLayoutUnit(Delta, Free);
  end;
  { the same at the near edge }
  if not AtStart.IsAuto then
  begin
    Delta := MaxLayoutUnit(Shown.Start + First - Box.Start, LayoutUnit(0));
    Free := MaxLayoutUnit(Room.Finish - Box.Finish, LayoutUnit(0));
    Result := Result + MinLayoutUnit(Delta, Free);
  end;
end;

{ the page if there is nothing else }
function StickyScroller(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject.ContainingBlock;
  while (Result <> nil) and not (Result is TLayoutView)
    and not ((Result is TLayoutBox) and TLayoutBox(Result).IsScrollContainer) do
    Result := Result.ContainingBlock;
end;

function FragmentOf(AnObject: TLayoutObject): TPhysicalBoxFragment;
begin
  Result := nil;
  if (AnObject <> nil) and (PaintOf(AnObject) <> nil) then
    Result := PaintOf(AnObject).Fragment;
end;

{ all three rectangles, from the same corner }
function StickyConstraintsOf(AnObject: TLayoutObject; out Constraints: TStickyConstraints): Boolean;
var
  Data: TObjectPaint;
  Location: TLayoutObject;
  Style: TComputedStyle;
  Holder, Scroller: TPhysicalBoxFragment;
  Border, Padding: TPhysicalBoxStrut;
  BorderOffset: TPhysicalOffset;
  Width: TLayoutUnit;
begin
  Constraints := Default(TStickyConstraints);
  Data := PaintOf(AnObject);
  Style := AnObject.Style;
  Constraints.Holder := StickyContainer(AnObject);
  { boxes that the layout added are not what the page means }
  while (Constraints.Holder <> nil) and Constraints.Holder.IsAnonymous and (Constraints.Holder.Parent <> nil)
    and not Constraints.Holder.Parent.IsFieldset do
    Constraints.Holder := Constraints.Holder.ContainingBlock;
  Constraints.Scroller := StickyScroller(AnObject);
  Holder := FragmentOf(Constraints.Holder);
  Scroller := FragmentOf(Constraints.Scroller);
  { there is nothing to measure }
  if (Data = nil) or (Holder = nil) or (Scroller = nil) or AnObject.IsBox and (Data.Fragment = nil) then
    Exit(False);
  Result := True;
  BorderOffset := Scroller.Border.Offset;

  Border := Holder.Border;
  Padding := Holder.Padding;
  { margins in percent are of the width of the holder, along its text }
  if Constraints.Holder.Style.IsHorizontalWritingMode then
    Width := Holder.Size.Width - Border.HorizontalSum - Padding.HorizontalSum
  else
    Width := Holder.Size.Height - Border.VerticalSum - Padding.VerticalSum;
  { it may go as far as can be scrolled }
  if Constraints.Holder = Constraints.Scroller then
    Constraints.Room := ScrollableOverflowOf(Holder)
  { or stay within the holder }
  else
  begin
    Constraints.Room := TPhysicalRect.Create(OffsetIn(Constraints.Holder, Constraints.Scroller), Holder.Size);
    Constraints.Room.Contract(Border);
  end;
  Constraints.Room.Offset := Constraints.Room.Offset - BorderOffset;
  { the margins of the box count, so it stops before the edge }
  Constraints.Room.Contract(Padding);
  Constraints.Room.Contract(TPhysicalBoxStrut.Create(MinimumValueForLength(Style.MarginTop, Width),
    MinimumValueForLength(Style.MarginRight, Width), MinimumValueForLength(Style.MarginBottom, Width),
    MinimumValueForLength(Style.MarginLeft, Width)));

  { an inline is as large as all of its pieces }
  if AnObject.IsBox then
    Constraints.Box := TPhysicalRect.Create(Data.Location, Data.Fragment.Size)
  else
    Constraints.Box := LinesBox(Data);
  Location := LocationContainer(AnObject);
  Constraints.Box.Offset := Constraints.Box.Offset + OffsetIn(Location, Constraints.Scroller) - BorderOffset;

  { the part that is seen, before anybody has scrolled }
  Constraints.Shown := TPhysicalRect.Create(Default(TPhysicalOffset), Scroller.Size);
  if Constraints.Scroller is TLayoutView then
    Constraints.Shown.Size := TPhysicalSize.Create(LayoutUnit(TLayoutView(Constraints.Scroller).WindowWidth),
      LayoutUnit(TLayoutView(Constraints.Scroller).WindowHeight));
  Constraints.Shown.Contract(Scroller.Border + Scroller.Padding);
  Constraints.Shown.Offset := Constraints.Shown.Offset - BorderOffset;
end;

{ their shift has to be added before this one is known }
function StickyBoxAround(AnObject: TLayoutObject; const Constraints: TStickyConstraints): TLayoutObject;
var
  Around: TObjectPaint;
begin
  if AnObject = Constraints.Holder then
    Around := FirstSticky(AnObject, Constraints.Scroller)
  else if AnObject.IsBox then
    Around := FirstSticky(LocationContainer(AnObject), Constraints.Holder)
  else
    Around := FirstSticky(AnObject.Container, Constraints.Holder);
  Result := nil;
  if Around <> nil then
    Result := Around.LayoutObject;
end;

{ the ones around it have been moved first, as the tree is walked from the top }
function ComputeStickyOffset(AnObject: TLayoutObject; const Scrolled: TPhysicalOffset): TPhysicalOffset;
var
  Constraints: TStickyConstraints;
  Data: TObjectPaint;
  Around: TLayoutObject;
  Style: TComputedStyle;
  BoxShift, RoomShift: TPhysicalOffset;
  Mode: TWritingDirectionMode;
begin
  Result := Default(TPhysicalOffset);
  if not StickyConstraintsOf(AnObject, Constraints) then
    Exit;
  Data := PaintOf(AnObject);
  Style := AnObject.Style;
  Constraints.Shown.Offset := Constraints.Shown.Offset + Scrolled;
  BoxShift := Default(TPhysicalOffset);
  RoomShift := Default(TPhysicalOffset);
  Around := StickyBoxAround(AnObject, Constraints);
  { boxes between it and its holder only move the box }
  if Around <> nil then
    BoxShift := PaintOf(Around).StickyBoxOffset;
  { those around the holder move the room as well }
  Around := StickyBoxAround(Constraints.Holder, Constraints);
  if Around <> nil then
    RoomShift := PaintOf(Around).StickyContainerOffset;
  { right to left matters if both sides cannot be kept }
  Mode := Constraints.Holder.Style.GetWritingDirection;
  if not (Style.Left.IsAuto and Style.Right.IsAuto) then
    Result.Left := OffsetInAxis(RangeOf(Constraints.Box, True), RangeOf(Constraints.Room, True),
      RangeOf(Constraints.Shown, True), Style.Left, Style.Right, Mode.IsFlippedX, BoxShift.Left, RoomShift.Left);
  if not (Style.Top.IsAuto and Style.Bottom.IsAuto) then
    Result.Top := OffsetInAxis(RangeOf(Constraints.Box, False), RangeOf(Constraints.Room, False),
      RangeOf(Constraints.Shown, False), Style.Top, Style.Bottom, Mode.IsFlippedY, BoxShift.Top, RoomShift.Top);
  { kept for the ones in it }
  Data.StickyBoxOffset := BoxShift + Result;
  Data.StickyContainerOffset := BoxShift + RoomShift + Result;
end;

function ComputeStickyOffset(AnObject: TLayoutObject): TPhysicalOffset;
begin
  Result := ComputeStickyOffset(AnObject, Default(TPhysicalOffset));
end;

end.
