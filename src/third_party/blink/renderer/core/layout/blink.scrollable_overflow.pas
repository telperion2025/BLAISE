{ blink.scrollable_overflow - how far the content of a box goes: what could be scrolled to. After Chromium 150's
  third_party/blink/renderer/core/layout/: scrollable_overflow_calculator.*, transform_utils.cc and layout_box.cc, and
  core/paint/paint_layer_scrollable_area.cc. Copyright The Chromium Authors; 2005-2015 Apple Inc., Jan-Klaas Kollhof and
  others. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different
  here:
  - It is found out when somebody asks for it, and then kept in the fragment.
  - There are no scrollbars, and boxes are in one piece. }
unit blink.scrollable_overflow;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.transform, blink.layout_geometry, blink.layout_result;

{ from the corner of the box. At least what is within its borders }
function ScrollableOverflowOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
{ the same for a box that scrolls, but at least as large as its content box }
function ScrolledAreaOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
{ is it a box in which there is something to scroll? }
function ScrollsOverflow(Fragment: TPhysicalBoxFragment): Boolean;
{ does it start with its left or its top end, or with the other one? }
function HasLeftOverflow(Fragment: TPhysicalBoxFragment): Boolean;
function HasTopOverflow(Fragment: TPhysicalBoxFragment): Boolean;
{ transform and its kind, from the corner of the box }
function BoxTransformOf(Fragment: TPhysicalBoxFragment): TTransform;

implementation

uses
  gfx.geometry, blink.block_node, blink.computed_style, blink.css_value_keywords, blink.layout_object,
  blink.layout_style, blink.layout_unit, blink.paint_property_builder, blink.style_transform, blink.text_direction,
  blink.writing_mode;

type
  Kw = TCSSValueID;

  TOverflowCalculator = record
    Fragment: TPhysicalBoxFragment;
    { HasLeft and HasTop: the content goes on to the left or to the top }
    IsScrollContainer, HasLeft, HasTop: Boolean;
    { what is within the borders }
    Inside: TPhysicalRect;
    { all that has been added so far }
    Whole: TPhysicalRect;
    { leaves out what is on the side where one cannot scroll }
    function WithoutUnreachable(const R: TPhysicalRect): TPhysicalRect;
    function WithoutHanging(const Line: TPhysicalRect; const R: TPhysicalRect): TPhysicalRect;
    { a part that is to be seen }
    procedure Add(const R: TPhysicalRect);
    { what is in the lines }
    procedure AddItems;
    { a box in this one, with all that sticks out of it }
    procedure AddChild(Child: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
    procedure Calculate(AFragment: TPhysicalBoxFragment);
  end;

{ Lines go to the left in Hebrew, columns do in Japanese, and a flex box can be told to fill itself from its end, as
  the window of a chat does. }
function HasLeftOverflow(Fragment: TPhysicalBoxFragment): Boolean;
begin
  if Fragment.LayoutObject is TLayoutBox then
    Result := OverflowsTo(TLayoutBox(Fragment.LayoutObject), TPhysicalDirection.kLeft)
  else
    Result := Fragment.Style.GetWritingDirection.IsFlippedX;
end;

function HasTopOverflow(Fragment: TPhysicalBoxFragment): Boolean;
begin
  if Fragment.LayoutObject is TLayoutBox then
    Result := OverflowsTo(TLayoutBox(Fragment.LayoutObject), TPhysicalDirection.kUp)
  else
    Result := Fragment.Style.GetWritingDirection.IsFlippedY;
end;

function BoxTransformOf(Fragment: TPhysicalBoxFragment): TTransform;
var
  Style: TComputedStyle;
  Box: TPhysicalRect;
  Size: TSizeF;
  Origin: TPointF;
  Z: Single;
begin
  Style := Fragment.Style;
  { begins with no change at all }
  Result := TTransform.Translation(0, 0);
  Box := TPhysicalRect.Create(Default(TPhysicalOffset), Fragment.Size);
  { transform-box says which box percentages and the origin are of }
  if (Style.TransformBox = Kw.kContentBox) or (Style.TransformBox = Kw.kFillBox) then
    Box.Contract(Fragment.Border + Fragment.Padding);
  Size := Box.ToRectF.Size;
  { all turns are round this point: there first, and back at the end }
  Origin := TransformOriginOf(Style, Box.ToRectF, Z);
  Result.Translate3d(Origin.X, Origin.Y, Z);
  { the order is that of the specification: translate, rotate, scale, transform }
  ApplyTranslate(Style, Size, Result);
  ApplyRotate(Style, Result);
  ApplyScale(Style, Result);
  ApplyTransformList(Style, Size, Result);
  Result.Translate3d(-Origin.X, -Origin.Y, -Z);
end;

{ from the space of Child to that of Container, but for the place where it is }
function TransformInContainer(Child, Container: TPhysicalBoxFragment; out M: TTransform): Boolean;
var
  Origin: TPointF;
  Perspective: TTransform;
  HasPerspective: Boolean;
begin
  M := TTransform.Translation(0, 0);
  { perspective is only for children of the element that has it }
  HasPerspective := (Container.Style.Perspective <> nil) and not IsWordValue(Container.Style.Perspective, Kw.kNone)
    and (Child.LayoutObject.Parent = Container.LayoutObject);
  Result := HasPerspective or Child.LayoutObject.IsBox and Child.Style.HasTransform;
  if not Result then
    Exit;
  if Child.Style.HasTransform then
    M := BoxTransformOf(Child);
  { what the container does is seen after what the child does }
  if HasPerspective then
  begin
    Origin := PerspectiveOriginOf(Container.Style, TSizeF.Create(Container.Size.Width.ToFloat,
      Container.Size.Height.ToFloat));
    Perspective := TTransform.Translation(Origin.X, Origin.Y);
    Perspective.ApplyPerspectiveDepth(UsedPerspective(Container.Style));
    Perspective.Translate(-Origin.X, -Origin.Y);
    M := Perspective * M;
  end;
end;

{ how much of Child counts for the box that it is in, from its own corner }
function OverflowForContainer(Child, Container: TPhysicalBoxFragment): TPhysicalRect;
var
  ClipsX, ClipsY, HasMargin: Boolean;
  Inner, Limit: TPhysicalRect;
  Outsets: TPhysicalBoxStrut;
  M: TTransform;
begin
  if Child.IsHiddenForPaint then
    Exit(Default(TPhysicalRect));
  Result := TPhysicalRect.Create(Default(TPhysicalOffset), Child.Size);
  { what is in a box with contain: layout does not count outside }
  if (Child.BoxType <> TBoxType.kInlineBox) and not Child.LayoutObject.ShouldApplyLayoutContainment then
  begin
    { does it cut off, and on which sides? }
    GetOverflowClipAxes(Child.LayoutObject, ClipsX, ClipsY);
    HasMargin := OverflowClipMarginOutsets(Child, Outsets);
    if not (ClipsX and ClipsY) or HasMargin then
    begin
      Inner := ScrollableOverflowOf(Child);
      { overflow-clip-margin allows a little more than the box }
      if HasMargin then
      begin
        Limit := Result;
        Limit.Contract(Child.Border);
        Limit.Expand(Outsets);
        Inner.Intersect(Limit);
      end
      else
      begin
        { on a side that is cut off, only the box itself counts }
        if ClipsX then
        begin
          Inner.Left := LayoutUnit(0);
          Inner.Width := Child.Size.Width;
        end;
        if ClipsY then
        begin
          Inner.Top := LayoutUnit(0);
          Inner.Height := Child.Size.Height;
        end;
      end;
      Result.UniteEvenIfEmpty(Inner);
    end;
  end;
  { where it is seen, and not where it was laid out }
  if TransformInContainer(Child, Container, M) then
    Result := TPhysicalRect.EnclosingRect(M.MapRect(Result.ToRectF));
end;

{ TOverflowCalculator }

function MadeOf(const Left, Top, Right, Bottom: TLayoutUnit): TPhysicalRect;
begin
  Result := TPhysicalRect.Create(Left, Top, Right - Left, Bottom - Top);
end;

{ nothing can be scrolled to that is before the start }
function TOverflowCalculator.WithoutUnreachable(const R: TPhysicalRect): TPhysicalRect;
var
  Left, Top, Right, Bottom: TLayoutUnit;
begin
  if HasLeft then
  begin
    Left := MinLayoutUnit(Inside.Right, R.Left);
    Right := MinLayoutUnit(Inside.Right, R.Right);
  end
  else
  begin
    Left := MaxLayoutUnit(Inside.Left, R.Left);
    Right := MaxLayoutUnit(Inside.Left, R.Right);
  end;
  if HasTop then
  begin
    Top := MinLayoutUnit(Inside.Bottom, R.Top);
    Bottom := MinLayoutUnit(Inside.Bottom, R.Bottom);
  end
  else
  begin
    Top := MaxLayoutUnit(Inside.Top, R.Top);
    Bottom := MaxLayoutUnit(Inside.Top, R.Bottom);
  end;
  Result := MadeOf(Left, Top, Right, Bottom);
end;

{ spaces that hang out of a line do not count }
function TOverflowCalculator.WithoutHanging(const Line: TPhysicalRect; const R: TPhysicalRect): TPhysicalRect;
begin
  if Fragment.Style.IsHorizontalWritingMode then
    Result := MadeOf(MaxLayoutUnit(R.Left, Line.Left), R.Top, MinLayoutUnit(R.Right, Line.Right), R.Bottom)
  else
    Result := MadeOf(R.Left, MaxLayoutUnit(R.Top, Line.Top), R.Right, MinLayoutUnit(R.Bottom, Line.Bottom));
  if (Result.Width < 0) or (Result.Height < 0) then
    Result := Line;
end;

procedure TOverflowCalculator.Add(const R: TPhysicalRect);
var
  Part: TPhysicalRect;
begin
  Part := R;
  { only what scrolls has a side that cannot be reached }
  if IsScrollContainer then
    Part := WithoutUnreachable(R);
  if not Part.IsEmpty then
    Whole.UniteEvenIfEmpty(Part);
end;

procedure TOverflowCalculator.AddItems;
var
  Item: TFragmentItem;
  HasHanging: Boolean;
  Line, R: TPhysicalRect;
begin
  { those of the line that is being looked at }
  HasHanging := False;
  Line := Default(TPhysicalRect);
  for Item in Fragment.Items.Items do
  begin
    { what is hidden cannot be scrolled to }
    if Item.IsHiddenForPaint then
      Continue;
    case Item.ItemType of
      TFragmentItemType.kLine:
        begin
          HasHanging := (Item.Line <> nil) and Item.Line.HasHanging;
          Line := Item.Rect;
          { a line counts even if what is in it is empty }
          if not Line.IsEmpty then
            Whole.UniteEvenIfEmpty(Line);
        end;
      TFragmentItemType.kText:
        begin
          R := Item.Rect;
          if HasHanging then
            R := WithoutHanging(Line, R);
          Add(R);
        end;
      TFragmentItemType.kBox:
        { an inline box, or a box that stands in a line }
        if Item.Box <> nil then
        begin
          R := OverflowForContainer(Item.Box, Fragment) + Item.Rect.Offset;
          if HasHanging and (Item.Box.BoxType = TBoxType.kInlineBox) then
            R := WithoutHanging(Line, R);
          Add(R);
        end;
    end;
  end;
end;

procedure TOverflowCalculator.AddChild(Child: TPhysicalBoxFragment; const Offset: TPhysicalOffset);
begin
  { it stays with the window, so there is no scrolling to it }
  if (Fragment.LayoutObject is TLayoutView) and (Child.Style.Position = Kw.kFixed) then
    Exit;
  Add(OverflowForContainer(Child, Fragment) + Offset);
end;

procedure TOverflowCalculator.Calculate(AFragment: TPhysicalBoxFragment);
var
  I: LongInt;
  R: TPhysicalRect;
begin
  { what the style says of the box, once }
  Fragment := AFragment;
  IsScrollContainer := (Fragment.LayoutObject is TLayoutBox) and TLayoutBox(Fragment.LayoutObject).IsScrollContainer
    or (Fragment.LayoutObject is TLayoutView);
  HasLeft := HasLeftOverflow(Fragment);
  HasTop := HasTopOverflow(Fragment);
  { at the least it is what is within the borders }
  Inside := TPhysicalRect.Create(Fragment.Border.Left, Fragment.Border.Top,
    (Fragment.Size.Width - Fragment.Border.HorizontalSum).ClampNegativeToZero,
    (Fragment.Size.Height - Fragment.Border.VerticalSum).ClampNegativeToZero);
  Whole := Inside;
  { a picture has no children to look at }
  if Fragment.LayoutObject.IsReplaced and not (Fragment.LayoutObject is TLayoutMedia) then
    Exit;
  if Fragment.Items <> nil then
    AddItems;
  { blocks and floats. Those in lines have been looked at }
  for I := 0 to High(Fragment.Children) do
    if Fragment.Children[I].Fragment.IsBox then
      AddChild(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Fragment.Children[I].Offset);
  { shared borders stick out of the table }
  if Fragment.IsTable and Fragment.HasCollapsedBorders then
    Add(TPhysicalRect.Create(Default(TPhysicalOffset), Fragment.Size));
  { the padding at the end can be scrolled to as well }
  if Fragment.HasInflowBounds and IsScrollContainer then
  begin
    R := Fragment.InflowBounds;
    R.Expand(Fragment.Padding);
    Whole.UniteEvenIfEmpty(WithoutUnreachable(R));
  end;
end;

{ --- what others ask }

function ScrollableOverflowOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
var
  Calculator: TOverflowCalculator;
begin
  { asked for often, so it is kept }
  if not Fragment.HasScrollableOverflow then
  begin
    Calculator.Calculate(Fragment);
    Fragment.ScrollableOverflow := Calculator.Whole;
    Fragment.HasScrollableOverflow := True;
  end;
  Result := Fragment.ScrollableOverflow;
end;

function ScrolledAreaOf(Fragment: TPhysicalBoxFragment): TPhysicalRect;
var
  Content: TPhysicalRect;
begin
  Result := ScrollableOverflowOf(Fragment);
  Content := TPhysicalRect.Create(Default(TPhysicalOffset), Fragment.Size);
  Content.Contract(Fragment.Border + Fragment.Padding);
  Content.Width := Content.Width.ClampNegativeToZero;
  Content.Height := Content.Height.ClampNegativeToZero;
  Content.Offset := Result.Offset;
  Result.Unite(Content);
end;

function ScrollsOverflow(Fragment: TPhysicalBoxFragment): Boolean;
var
  Box: TLayoutObject;
  Style: TComputedStyle;
  Area: TPhysicalSize;

  { rounded, as less than a pixel is nothing to scroll }
  function Scrolls(Overflow: TCSSValueID; const Content, All, Border: TLayoutUnit): Boolean;
  begin
    Result := ((Overflow = Kw.kAuto) or (Overflow = Kw.kScroll))
      and (Content.Round > (All - Border).ClampNegativeToZero.Round);
  end;

begin
  Box := Fragment.LayoutObject;
  Style := Fragment.Style;
  { what is not seen does not scroll }
  Result := (Box is TLayoutBox) and TLayoutBox(Box).IsScrollContainer and (Style.Visibility = Kw.kVisible)
    and not Fragment.Size.IsEmpty;
  if not Result then
    Exit;
  Area := ScrolledAreaOf(Fragment).Size;
  Result := Scrolls(Style.OverflowX, Area.Width, Fragment.Size.Width, Fragment.Border.HorizontalSum)
    or Scrolls(Style.OverflowY, Area.Height, Fragment.Size.Height, Fragment.Border.VerticalSum);
end;

end.
