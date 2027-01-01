{ blink.visual_overflow - how far what is drawn of a box goes, with its shadows and outlines and with what is in it and
  does not fit. After Chromium 150's third_party/blink/renderer/core/: layout/ink_overflow.cc,
  layout/physical_box_fragment.cc, layout/inline/fragment_item.cc, layout/layout_inline.cc,
  layout/svg/layout_svg_root.cc and paint/paint_layer.cc. Copyright The Chromium Authors; Copyright (C) 1998-1999
  Netscape Communications Corporation, 1999 Lars Knoll, Antti Koivisto, 2003-2015 Apple Inc., Robert O'Callahan, David
  Baron and others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is
  different here:
  - Only filters ask for it, so it is found out each time and not kept.
  - Boxes are in one piece.
  - A filter: url() of something further inside counts for nothing, as in Chromium when it draws a page for the first
    time. }
unit blink.visual_overflow;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.layout_geometry, blink.layout_object, blink.layout_result, blink.outline_painter, blink.paint_layer;

{ from the corner of the box }
function VisualOverflowOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
{ of all that is drawn with a layer, and before its own filters. For an inline, from the corner of the box with its
  lines }
function VisualOverflowOfLayer(Layer: TPaintLayer): TPhysicalRect;

{ what an outline goes around. IsAuto: what is in it and does not fit into it counts too }
procedure AddOutlineRects(var Rects: TOutlineRects; Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset;
  IsAuto: Boolean);
{ the same for an inline: around all its pieces at once. Index is that of the first one }
function OutlineRectsOfInline(Container: TPhysicalBoxFragment; Index: LongInt;
  const Offset: TPhysicalOffset): TOutlineRects;
{ is there none before it? }
function IsFirstPiece(Container: TPhysicalBoxFragment; Index: LongInt): Boolean;

implementation

uses
  gfx.geometry, blink.computed_style, blink.css_value_keywords, blink.dom, blink.filter_effect_builder,
  blink.form_state, blink.layout_style, blink.layout_unit, blink.nine_piece_image_painter,
  blink.paint_property_builder, blink.qualified_name, blink.scrollable_overflow, blink.shadow, blink.svg_layout_data,
  blink.text_painter;

type
  Kw = TCSSValueID;

{ --- outlines }

{ a control shows nothing of what does not fit into it }
function HasControlClip(AnObject: TLayoutObject): Boolean;
var
  Element: TElement;
begin
  if not (AnObject.Node is TElement) then
    Exit(False);
  Element := TElement(AnObject.Node);
  Result := IsTextField(Element) or (AnObject.Style.EffectiveAppearance = TAppearance.kMenulist)
    or (Element.HTMLTag = kInputTag) and (GetInputType(Element) in [TInputType.kButton, TInputType.kSubmit,
    TInputType.kReset]);
end;

{ with nothing in it that is text, WithText is False }
procedure AddOutlineRectsOfItems(var Rects: TOutlineRects; Container: TPhysicalBoxFragment; First, Last: LongInt;
  const Offset: TPhysicalOffset; IsAuto: Boolean; WithText: Boolean = True); forward;

procedure AddOutlineRects(var Rects: TOutlineRects; Fragment: TPhysicalBoxFragment;
  const Offset: TPhysicalOffset; IsAuto: Boolean);
var
  I: LongInt;
  Child: TPhysicalFragment;
begin
  { a block that only the layout made is not outlined itself }
  if not Fragment.LayoutObject.IsAnonymousBlockFlow then
    Insert(TPhysicalRect.Create(Offset, Fragment.Size), Rects, Length(Rects));
  { what does not fit is cut off and need not be surrounded }
  if not IsAuto or (Fragment.Style.OverflowX <> Kw.kVisible) or (Fragment.Style.OverflowY <> Kw.kVisible)
    or HasControlClip(Fragment.LayoutObject) then
    Exit;
  { lines with their text, or blocks }
  if Fragment.Items <> nil then
  begin
    AddOutlineRectsOfItems(Rects, Fragment, 0, High(Fragment.Items.Items), Offset, True);
    Exit;
  end;
  for I := 0 to High(Fragment.Children) do
  begin
    Child := Fragment.Children[I].Fragment;
    { a box that is taken out of the flow is not part of it }
    if Child.IsBox and not Child.IsOutOfFlow and not Child.LayoutObject.IsListMarker then
      AddOutlineRects(Rects, TPhysicalBoxFragment(Child), Offset + Fragment.Children[I].Offset, True);
  end;
end;

{ not of inline boxes, but of what stands in them }
procedure AddOutlineRectsOfItems(var Rects: TOutlineRects; Container: TPhysicalBoxFragment; First, Last: LongInt;
  const Offset: TPhysicalOffset; IsAuto: Boolean; WithText: Boolean);
var
  I: LongInt;
  Item: TFragmentItem;
begin
  I := First;
  while I <= Last do
  begin
    Item := Container.Items.Items[I];
    Inc(I);
    { an inline box in another one: only what is no text }
    if (Item.Box <> nil) and (Item.Box.BoxType = TBoxType.kInlineBox) then
    begin
      { the item counts itself, so its content is one less }
      AddOutlineRectsOfItems(Rects, Container, I, I + Item.DescendantsCount - 2, Offset, IsAuto, False);
      I := I - 1 + Item.DescendantsCount;
    end
    { letters matter only for auto, such as the ring around a link }
    else if (Item.ItemType = TFragmentItemType.kText) and IsAuto and WithText then
      Insert(Item.Rect + Offset, Rects, Length(Rects))
    else if Item.Box <> nil then
    begin
      { the mark of a list stands beside the box }
      if not Item.LayoutObject.IsListMarker then
        AddOutlineRects(Rects, Item.Box, Offset + Item.Rect.Offset, IsAuto);
      { all in it is done with }
      I := I - 1 + Item.DescendantsCount;
    end;
  end;
end;

function IsFirstPiece(Container: TPhysicalBoxFragment; Index: LongInt): Boolean;
var
  I: LongInt;
begin
  { has the same inline been here before? }
  for I := 0 to Index - 1 do
    if (Container.Items.Items[I].LayoutObject = Container.Items.Items[Index].LayoutObject)
      and (Container.Items.Items[I].Box <> nil) then
      Exit(False);
  Result := True;
end;

function OutlineRectsOfInline(Container: TPhysicalBoxFragment; Index: LongInt;
  const Offset: TPhysicalOffset): TOutlineRects;
var
  Items: TArray<TFragmentItem>;
  I: LongInt;
begin
  Items := Container.Items.Items;
  Result := nil;
  { each of its pieces, on one line after the other }
  for I := Index to High(Items) do
  begin
    if (Items[I].LayoutObject <> Items[Index].LayoutObject) or (Items[I].Box = nil) then
      Continue;
    { pieces without a size are left out }
    if ((Items[I].Rect.Width <> 0) or (Items[I].Rect.Height <> 0)) and not Items[I].Box.IsOpaque then
      Insert(Items[I].Rect + Offset, Result, Length(Result));
    AddOutlineRectsOfItems(Result, Container, I + 1, I + Items[I].DescendantsCount - 1, Offset,
      Items[Index].Style.OutlineStyleIsAuto);
  end;
end;

{ --- boxes }

{ a box in its own space }
function LocalRect(const Size: TPhysicalSize): TPhysicalRect; inline;
begin
  Result := TPhysicalRect.Create(Default(TPhysicalOffset), Size);
end;

{ is it drawn by itself? }
function HasLayer(AnObject: TLayoutObject): Boolean;
begin
  Result := (AnObject <> nil) and (PaintOf(AnObject) <> nil) and (PaintOf(AnObject).Layer <> nil);
end;

{ a single rectangle around the outline }
procedure InflateByOutline(var Self_: TPhysicalRect; const Rects: TOutlineRects; Style: TComputedStyle);
var
  Around: TPhysicalRect;
  I: LongInt;
begin
  Around := Default(TPhysicalRect);
  for I := 0 to High(Rects) do
    Around.Unite(Rects[I]);
  Around.Inflate(LayoutUnit(OutlineExtent(Style)));
  Self_.Unite(Around);
end;

{ its shadows and its pictures; not its outline }
procedure ExpandByDecorations(var Self_: TPhysicalRect; Style: TComputedStyle);
var
  Outsets: TPhysicalBoxStrut;
  Around: TOutsetsF;
  Shadows: TShadows;
  I: LongInt;
begin
  Outsets := Default(TPhysicalBoxStrut);
  Shadows := ShadowsOf(Style.BoxShadow, Style);
  if Shadows <> nil then
  begin
    Around := TOutsetsF.Create(0);
    for I := 0 to High(Shadows) do
      { a shadow within the box makes it no larger }
      if not Shadows[I].IsInset then
        Around.SetToMax(Shadows[I].Outsets);
    Outsets := TPhysicalBoxStrut.Create(TLayoutUnit.FromFloatCeil(Around.Top),
      TLayoutUnit.FromFloatCeil(Around.Right), TLayoutUnit.FromFloatCeil(Around.Bottom),
      TLayoutUnit.FromFloatCeil(Around.Left));
  end;
  { the largest of them counts on each side }
  Outsets.Unite(BorderImageOutsets(Style));
  Outsets.Unite(MaskBoxImageOutsets(Style));
  Self_.Expand(Outsets);
end;

{ what is left of it. Contents: of what is in it }
function Combine(Fragment: TPhysicalBoxFragment; const Self_, Contents: TPhysicalRect): TPhysicalRect;
var
  ClipsX, ClipsY: Boolean;
  Margin: TPhysicalBoxStrut;
begin
  Result := Self_;
  { a mask lets nothing out of its box }
  if HasMask(Fragment.Style) then
    Exit;
  GetOverflowClipAxes(Fragment.LayoutObject, ClipsX, ClipsY);
  { cut off on both axes }
  if ClipsX and ClipsY then
  begin
    { overflow-clip-margin lets a part of the content out }
    if OverflowClipMarginOutsets(Fragment, Margin) and not Contents.IsEmpty then
    begin
      Result := LocalRect(Fragment.Size);
      Result.Contract(Fragment.Border);
      Result.Expand(Margin);
      Result.Intersect(Contents);
      Result.Unite(Self_);
    end;
    Exit;
  end;
  Result.Unite(Contents);
  { on one axis only the box itself counts }
  if ClipsX then
  begin
    Result.Left := Self_.Left;
    Result.Width := Self_.Width;
  end;
  if ClipsY then
  begin
    Result.Top := Self_.Top;
    Result.Height := Self_.Height;
  end;
end;

function OverflowOfItems(Container: TPhysicalBoxFragment; First, Finish: LongInt): TPhysicalRect; forward;

{ from its corner, and with what is in it }
function OverflowOfInlineBox(Container: TPhysicalBoxFragment; Index: LongInt): TPhysicalRect;
var
  Item: TFragmentItem;
  Contents, Self_: TPhysicalRect;
begin
  Item := Container.Items.Items[Index];
  Contents := OverflowOfItems(Container, Index + 1, Index + Item.DescendantsCount);
  { the items are placed in the block, so back to the piece }
  Contents.Offset := Contents.Offset - Item.Rect.Offset;
  Self_ := LocalRect(Item.Rect.Size);
  ExpandByDecorations(Self_, Item.Style);
  { only the first one has the outline of all }
  if Item.Style.HasOutline and IsFirstPiece(Container, Index) then
    InflateByOutline(Self_, OutlineRectsOfInline(Container, Index, -Item.Rect.Offset), Item.Style);
  if HasMask(Item.Style) then
    Exit(Self_);
  Result := Self_;
  Result.Unite(Contents);
end;

{ in the space of Container }
function OverflowOfItems(Container: TPhysicalBoxFragment; First, Finish: LongInt): TPhysicalRect;
var
  Item: TFragmentItem;
  Next: LongInt;
  Part: TPhysicalRect;
begin
  Result := Default(TPhysicalRect);
  while First < Finish do
  begin
    Item := Container.Items.Items[First];
    { letters have nothing in them, all others are skipped with their content }
    Next := First + 1;
    if Item.ItemType <> TFragmentItemType.kText then
      Next := First + Item.DescendantsCount;
    { what has a layer is counted with that }
    if (Item.ItemType = TFragmentItemType.kLine) or not HasLayer(Item.LayoutObject)
      or (Item.ItemType = TFragmentItemType.kText) then
    begin
      Part := LocalRect(Item.Rect.Size);
      case Item.ItemType of
        TFragmentItemType.kText:
          if Item.ShapeResult <> nil then
          begin
            { letters with their shadows and lines }
            Part := TextInkOverflow(Container, First, Item.Rect.Size);
            if not (Part = LocalRect(Item.Rect.Size)) then
              Part := Part.ExpandedToPixels;
          end;
        TFragmentItemType.kLine:
          begin
            { a line, and all that hangs out of it }
            Part := Item.Rect;
            Part.Unite(OverflowOfItems(Container, First + 1, Next));
            Part.Offset := Part.Offset - Item.Rect.Offset;
          end;
        TFragmentItemType.kBox:
          { an inline without a box draws nothing itself }
          if Item.Box = nil then
            Part := Default(TPhysicalRect)
          else if Item.Box.BoxType = TBoxType.kInlineBox then
            Part := OverflowOfInlineBox(Container, First)
          else
            Part := VisualOverflowOf(Item.Box);
      end;
      Result.Unite(Part + Item.Rect.Offset);
    end;
    First := Next;
  end;
end;

{ the box, and in it all that has no layer of its own }
function VisualOverflowOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
var
  Self_, Contents: TPhysicalRect;
  I: LongInt;
  Child: TPhysicalFragment;
  Rects: TOutlineRects;
  AnObject: TLayoutObject;
begin
  AnObject := Fragment.LayoutObject;
  Self_ := LocalRect(Fragment.Size);
  Contents := Default(TPhysicalRect);
  { an svg knows how large its content is }
  if (AnObject.SVG <> nil) and (AnObject.SVG.Kind = TSVGKind.kRoot) then
    Contents := TPhysicalRect.EnclosingRect(AnObject.SVG.ToParent.MapRect(AnObject.SVG.DecoratedBox))
  else
  begin
    if Fragment.Items <> nil then
      Contents := OverflowOfItems(Fragment, 0, Length(Fragment.Items.Items));
    { floats are children even if there are lines }
    if (Fragment.Items = nil) or Fragment.HasFloatingDescendantsForPaint then
      for I := 0 to High(Fragment.Children) do
      begin
        Child := Fragment.Children[I].Fragment;
        { a layer is added by VisualOverflowOfLayer }
        if Child.IsBox and not HasLayer(Child.LayoutObject) then
          Contents.Unite(VisualOverflowOf(TPhysicalBoxFragment(Child)) + Fragment.Children[I].Offset);
      end;
  end;
  { cells that go on in the next rows }
  if AnObject.IsTableRow then
    for I := 0 to High(Fragment.Children) do
    begin
      Child := Fragment.Children[I].Fragment;
      if Child.IsBox and (Child.LayoutObject is TLayoutTableCell)
        and (TLayoutTableCell(Child.LayoutObject).RowSpan <> 1) then
        Self_.Unite(VisualOverflowOf(TPhysicalBoxFragment(Child)) + Fragment.Children[I].Offset);
    end;
  { shadows and outline of the box itself }
  ExpandByDecorations(Self_, Fragment.Style);
  if Fragment.Style.HasOutline then
  begin
    Rects := nil;
    AddOutlineRects(Rects, Fragment, Default(TPhysicalOffset), Fragment.Style.OutlineStyleIsAuto);
    InflateByOutline(Self_, Rects, Fragment.Style);
  end;
  Result := Combine(Fragment, Self_, Contents);
end;

{ --- layers }

{ without the layers in it }
function OwnOverflowOf(Layer: TPaintLayer): TPhysicalRect;
var
  Data: TObjectPaint;
  I: LongInt;
  Item: TFragmentItem;
begin
  Data := PaintOf(Layer.LayoutObject);
  Result := Default(TPhysicalRect);
  if Data.Fragment <> nil then
    Result := VisualOverflowOf(Data.Fragment)
  { an inline: all its pieces }
  else if Data.Container <> nil then
    for I := 0 to High(Data.Container.Items.Items) do
    begin
      Item := Data.Container.Items.Items[I];
      if (Item.LayoutObject = Layer.LayoutObject) and (Item.Box <> nil) then
        Result.Unite(OverflowOfInlineBox(Data.Container, I) + Item.Rect.Offset);
    end;
  { the page is at least as large as the window }
  if Layer.Parent = nil then
    Result.Unite(TPhysicalRect.Create(Result.Left, Result.Top,
      LayoutUnit(TLayoutView(Layer.LayoutObject).WindowWidth),
      LayoutUnit(TLayoutView(Layer.LayoutObject).WindowHeight)));
end;

{ is all that is in it cut off at its padding box? }
function CutsOffAll(Layer: TPaintLayer): Boolean;
var
  ClipsX, ClipsY: Boolean;
  Margin: TPhysicalBoxStrut;
begin
  if (Layer.Parent = nil) or not Layer.LayoutObject.IsBox then
    Exit(False);
  GetOverflowClipAxes(Layer.LayoutObject, ClipsX, ClipsY);
  { a box in it that is placed against something outside is not cut off }
  Result := ClipsX and ClipsY and (Layer.AbsoluteContainer = nil) and (Layer.FixedContainer = nil)
    and not OverflowClipMarginOutsets(PaintOf(Layer.LayoutObject).Fragment, Margin);
end;

{ the box in whose space it is: itself, or the one with its lines }
function BoxOf(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject;
  if not AnObject.IsBox then
    Result := AnObject.ContainingBlock;
end;

{ between their corners, without transforms }
function OffsetBetween(Inner, Outer: TLayoutObject): TPhysicalOffset;
begin
  Result := Default(TPhysicalOffset);
  Inner := BoxOf(Inner);
  Outer := BoxOf(Outer);
  while (Inner <> nil) and (Inner <> Outer) do
  begin
    if PaintOf(Inner) <> nil then
      Result := Result + PaintOf(Inner).Location;
    Inner := Inner.ContainingBlock;
  end;
end;

{ its own boxes and all layers in it, each with its filters and its transform }
function VisualOverflowOfLayer(Layer: TPaintLayer): TPhysicalRect;

  procedure AddLayers(const Layers: TPaintLayers);
  var
    Child: TPaintLayer;
    R: TPhysicalRect;
  begin
    for Child in Layers do
    begin
      { one that was not laid out }
      if (PaintOf(Child.LayoutObject).Fragment = nil) and (PaintOf(Child.LayoutObject).Container = nil) then
        Continue;
      { filters can make it larger }
      R := MapRectForFilters(Child.LayoutObject.Style, VisualOverflowOfLayer(Child));
      if Child.LayoutObject.IsBox and Child.LayoutObject.Style.HasTransform then
        { in the space of the layer around it }
        R := TPhysicalRect.EnclosingRect(BoxTransformOf(PaintOf(Child.LayoutObject).Fragment).MapRect(R.ToRectF));
      VisualOverflowOfLayer.Unite(R + OffsetBetween(Child.LayoutObject, Layer.LayoutObject));
    end;
  end;

begin
  Result := OwnOverflowOf(Layer);
  if CutsOffAll(Layer) then
    Exit;
  AddLayers(Layer.Negative);
  AddLayers(Layer.NormalFlow);
  AddLayers(Layer.Positive);
end;

end.
