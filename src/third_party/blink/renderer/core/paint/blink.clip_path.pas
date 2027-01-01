{ blink.clip_path - what the property clip-path leaves of a box, or of something in an svg: as a path, or as a picture
  to mask it with. After Chromium 150's third_party/blink/renderer/core/paint/clip_path_clipper.cc,
  core/paint/geometry_box_utils.cc, core/style/basic_shapes.cc, core/css/basic_shape_functions.cc and
  core/layout/svg/layout_svg_resource_clipper.cc. Copyright The Chromium Authors, Copyright (C) 2012 Adobe Systems
  Incorporated, Copyright (C) 2004-2007 Nikolas Zimmermann, Rob Buis, Eric Seidel, Copyright (C) 2008 Dirk Schulze and
  others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt, and for the first
  four BSD licence, see LICENSE. What is different here:
  - Paths are not joined or cut with each other: a clipPath with several shapes, or with a clip-path of its own, is
    always a mask.
  - No path(), shape() or animations. }
unit blink.clip_path;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.path, blink.affine_transform, blink.float_rounded_rect, blink.layout_object;

{ the clipPath that it names, or nil }
function ClipperOf(AnObject: TLayoutObject): TLayoutObject;
{ the box that the clip-path of AnObject is relative to, in its own space: that of a box starts at its corner }
function ClipReferenceBox(AnObject: TLayoutObject): TRectF;
{ all that is left is in Bounds. False: nothing is cut off }
function ClipPathBounds(AnObject: TLayoutObject; out Bounds: TRectF): Boolean;
{ False: only a mask can do it }
function PathOfClip(AnObject: TLayoutObject; const Offset: TVector2dF; out Path: TSkPath): Boolean;
{ the same for the clip-path of Clipper itself, which cuts Owner with the box Box }
function PathOfNestedClip(Clipper: TLayoutObject; const Box: TRectF; Owner: TLayoutObject; out Path: TSkPath): Boolean;
{ from what is in Clipper to the one that it cuts, which has the box Box }
function ClipContentTransform(Clipper: TLayoutObject; const Box: TRectF; Owner: TLayoutObject): TAffineTransform;
{ does this child of a clipPath count? }
function ContributesToClip(Child: TLayoutObject): Boolean;
{ is it only a rectangle, perhaps with round corners? }
function PathToRoundedRect(const Path: TSkPath; out R: TFloatRoundedRect): Boolean;

implementation

uses
  Math, skia.geometry, skia.rect, skia.rrect, blink.box_border_painter, blink.computed_style,
  blink.css_basic_shape_values, blink.css_image_values, blink.css_path_values, blink.css_primitive_value,
  blink.css_value, blink.css_value_keywords,
  blink.layout_geometry, blink.layout_result, blink.layout_style, blink.layout_unit, blink.length,
  blink.length_functions, blink.math_functions, blink.paint_layer, blink.qualified_name, blink.svg_layout,
  blink.svg_layout_data, blink.svg_path;

type
  Kw = TCSSValueID;

  TClipSource = record
    { one of the three }
    Shape: TCSSValue;
    IsUrl, IsBoxOnly: Boolean;
    Box: TCSSValueID;
  end;

{ is it in an svg? The svg itself is not }
function IsSVGChild(AnObject: TLayoutObject): Boolean;
begin
  Result := (AnObject.SVG <> nil) and (AnObject.SVG.Kind <> TSVGKind.kRoot);
end;

{ a foreignObject holds ordinary boxes, so it is zoomed as they are }
function UsesZoomedBox(AnObject: TLayoutObject): Boolean;
begin
  Result := not IsSVGChild(AnObject) or (AnObject.SVG.Kind = TSVGKind.kForeignObject);
end;

{ which of the three ways the clip-path is written in }
function SourceOf(AnObject: TLayoutObject): TClipSource;
var
  Value: TCSSValue;
begin
  Result.Shape := nil;
  Result.IsUrl := False;
  Result.IsBoxOnly := False;
  Result.Box := Kw.kBorderBox;
  Value := AnObject.Style.ClipPath;
  { a polygon is a list of numbers too, but not one of a shape and a box }
  if (Value is TCSSValueList) and not (Value is TCSSBasicShapePolygonValue) then
  begin
    { the box comes after the shape }
    if TCSSValueList(Value).Count > 1 then
      Result.Box := TCSSIdentifierValue(TCSSValueList(Value)[1]).ValueID;
    Value := TCSSValueList(Value)[0];
  end;
  { only the name of a box: its own edge is the shape }
  if Value is TCSSIdentifierValue then
  begin
    Result.IsBoxOnly := True;
    Result.Box := TCSSIdentifierValue(Value).ValueID;
  end
  else if Value is TCSSURIValue then
    Result.IsUrl := True
  else
    Result.Shape := Value;
end;

function ClipperOf(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := ResourceOf(AnObject.Style.ClipPath, AnObject, TSVGKind.kClipper);
end;

{ --- boxes --- }

{ the box with what is around it, and its three frames }
function BorderBoxOf(AnObject: TLayoutObject; out Border, Padding, Margins: TPhysicalBoxStrut): TPhysicalRect;
var
  Data: TObjectPaint;
  Fragment: TPhysicalBoxFragment;
  Item: TFragmentItem;
begin
  Result := Default(TPhysicalRect);
  Border := Default(TPhysicalBoxStrut);
  Padding := Border;
  Margins := Border;
  Data := PaintOf(AnObject);
  if Data = nil then
    { it was never laid out }
    Exit;
  Fragment := Data.Fragment;
  { one in a line has no fragment of its own, but one of the items }
  if (Fragment = nil) and (Data.Container <> nil) then
    for Item in Data.Container.Items.Items do
      { the first piece counts }
      if (Item.LayoutObject = AnObject) and (Item.Box <> nil) then
      begin
        Fragment := Item.Box;
        Result.Offset := Item.Rect.Offset;
        Break;
      end;
  if Fragment = nil then
    Exit;
  Result.Size := Fragment.Size;
  Border := Fragment.Border;
  Padding := Fragment.Padding;
  Margins := Fragment.Margins;
end;

{ how far each of the boxes goes beyond the border box }
function OutsetsOf(Box: TCSSValueID; const Border, Padding, Margins: TPhysicalBoxStrut): TPhysicalBoxStrut;
begin
  Result := Default(TPhysicalBoxStrut);
  case Box of
    Kw.kPaddingBox: Result := -Border;
    Kw.kContentBox, Kw.kFillBox: Result := -(Border + Padding);
    Kw.kMarginBox: Result := Margins;
    { half way between the two edges of the border }
    Kw.kHalfBorderBox: Result := TPhysicalBoxStrut.Create(-Border.Top / 2, -Border.Right / 2, -Border.Bottom / 2,
      -Border.Left / 2);
  end;
end;

function ClipReferenceBox(AnObject: TLayoutObject): TRectF;
var
  Source: TClipSource;
  Border, Padding, Margins: TPhysicalBoxStrut;
  Box: TPhysicalRect;
  Zoom: Single;
begin
  Source := SourceOf(AnObject);
  if not IsSVGChild(AnObject) then
  begin
    Box := BorderBoxOf(AnObject, Border, Padding, Margins);
    Box.Expand(OutsetsOf(Source.Box, Border, Padding, Margins));
    Exit(Box.ToRectF);
  end;
  { a clipPath is always relative to the shape without its line }
  if Source.IsUrl then
    Source.Box := Kw.kFillBox;
  { an svg is measured without zoom, and only its view port is given with it }
  Zoom := AnObject.Style.EffectiveZoom;
  case Source.Box of
    Kw.kPaddingBox, Kw.kContentBox, Kw.kFillBox: Result := ReferenceBoxOf(AnObject);
    Kw.kViewBox:
      begin
        Result := TRectF.Create(TPointF.Create(0, 0), ViewportOf(AnObject));
        if UsesZoomedBox(AnObject) then
          Result.Scale(Zoom);
      end;
  else
    { every other box means the one with the line, as in the original }
    Result := StrokeBoxOf(AnObject);
  end;
end;

{ the box with the round corners that border-radius gives it }
function RoundedReferenceBox(AnObject: TLayoutObject; Box: TCSSValueID): TFloatRoundedRect;
var
  Border, Padding, Margins, Outsets: TPhysicalBoxStrut;
  Whole: TPhysicalRect;
  By: TOutsetsF;
begin
  { nothing in an svg has round corners of this kind }
  if IsSVGChild(AnObject) then
    Exit(TFloatRoundedRect.Create(ClipReferenceBox(AnObject)));
  Whole := BorderBoxOf(AnObject, Border, Padding, Margins);
  Result := RoundedBorder(AnObject.Style, Whole);
  Outsets := OutsetsOf(Box, Border, Padding, Margins);
  By := TOutsetsF.TLBR(Outsets.Top.ToFloat, Outsets.Left.ToFloat, Outsets.Bottom.ToFloat, Outsets.Right.ToFloat);
  { grown outwards, corners that are nearly square must stay so }
  if Box = Kw.kMarginBox then
    Result.OutsetWithCornerCorrection(By)
  else
    Result.Outset(By);
end;

{ --- shapes --- }

type
  TShapeMaker = record
    Style: TComputedStyle;
    { all numbers are in this box }
    Box: TRectF;
    { what the finished path is multiplied by }
    Scale: Single;
    function LengthOf(Value: TCSSValue): TLength;
    function Along(Value: TCSSValue; Whole: Single): Single;
    function CenterAlong(Value: TCSSValue; Whole: Single): Single;
    function CornerSize(Value: TCSSValuePair): TSizeF;
    function EllipsePath(Value: TCSSBasicShapeEllipseValue): TSkPath;
    function PolygonPath(Value: TCSSBasicShapePolygonValue): TSkPath;
    function BoxPath(Value: TCSSBasicShapeBoxValue): TSkPath;
    { of path() and shape(): to the box from the origin }
    function Placed(const Path: TSkPath; Zoom: Single): TSkPath;
    function CommandsPath(Value: TCSSShapeValue): TSkPath;
    function PathOf(Value: TCSSValue): TSkPath;
  end;

function TShapeMaker.LengthOf(Value: TCSSValue): TLength;
begin
  Result := ComputedLength(Value, Style.EffectiveZoom);
end;

function TShapeMaker.Along(Value: TCSSValue; Whole: Single): Single;
begin
  Result := FloatValueForLength(LengthOf(Value), Whole);
end;

{ a place along one side, as in the position of a background }
function TShapeMaker.CenterAlong(Value: TCSSValue; Whole: Single): Single;
var
  Word: TCSSValueID;
  Offset: TLength;
begin
  Word := Kw.kTop;
  Offset := TLength.FromPercent(0);
  { nothing said: the middle }
  if Value = nil then
    Word := Kw.kCenter
  else if Value is TCSSIdentifierValue then
    Word := TCSSIdentifierValue(Value).ValueID
  { a side, and how far from it }
  else if Value is TCSSValuePair then
  begin
    Word := TCSSIdentifierValue(TCSSValuePair(Value).First).ValueID;
    Offset := LengthOf(TCSSValuePair(Value).Second);
  end
  else
    Offset := LengthOf(Value);
  { what is counted from the far side is turned round }
  case Word of
    Kw.kRight, Kw.kBottom: Offset := Offset.SubtractFromOneHundredPercent;
    Kw.kCenter: Offset := TLength.FromPercent(50);
  end;
  Result := FloatValueForLength(Offset, Whole);
end;

function Hypotenuse(X, Y: Single): Single;
begin
  Result := Sqrt(Double(X) * X + Double(Y) * Y);
end;

{ to the nearest or the farthest of the four corners }
function RadiusToCorner(const Center: TPointF; const Size: TSizeF; Closest: Boolean): Single;
var
  X, Y: Single;
begin
  X := Size.Width - Center.X;
  Y := Size.Height - Center.Y;
  if Closest then
    Result := Hypotenuse(Min(Center.X, X), Min(Center.Y, Y))
  else
    Result := Hypotenuse(Max(Center.X, X), Max(Center.Y, Y));
end;

{ circle() and ellipse() }
function TShapeMaker.EllipsePath(Value: TCSSBasicShapeEllipseValue): TSkPath;
var
  Center, Middle: TPointF;
  RadiusX, RadiusY, Rest, RestY: Single;
  Builder: TSkPathBuilder;

  { without a radius it goes to the closest side }
  function WordOf(Radius: TCSSValue): TCSSValueID;
  begin
    if Radius = nil then
      Result := Kw.kClosestSide
    else if Radius is TCSSIdentifierValue then
      Result := TCSSIdentifierValue(Radius).ValueID
    else
      Result := Kw.kInvalid;
  end;

  { a radius of an ellipse only looks at the sides along its own axis }
  function OneRadius(Radius: TCSSValue; At, Whole: Single): Single;
  begin
    case WordOf(Radius) of
      Kw.kClosestSide: Result := Min(Abs(At), Abs(Single(Whole - At)));
      Kw.kFarthestSide: Result := Max(At, Abs(Single(Whole - At)));
      Kw.kClosestCorner: Result := RadiusToCorner(Center, Box.Size, True);
      Kw.kFarthestCorner: Result := RadiusToCorner(Center, Box.Size, False);
    else
      Result := Along(Radius, Whole);
    end;
  end;

begin
  Center := TPointF.Create(CenterAlong(Value.CenterX, Box.Width), CenterAlong(Value.CenterY, Box.Height));
  { a circle has one radius for both, so all four sides count }
  if Value.IsCircle then
  begin
    Rest := Abs(Single(Box.Width - Center.X));
    RestY := Abs(Single(Box.Height - Center.Y));
    case WordOf(Value.RadiusX) of
      Kw.kClosestSide: RadiusX := Min(Min(Abs(Center.X), Rest), Min(Abs(Center.Y), RestY));
      Kw.kFarthestSide: RadiusX := Max(Max(Center.X, Rest), Max(Center.Y, RestY));
      Kw.kClosestCorner: RadiusX := RadiusToCorner(Center, Box.Size, True);
      Kw.kFarthestCorner: RadiusX := RadiusToCorner(Center, Box.Size, False);
    else
      { a percentage is of the diagonal, divided by the root of two }
      RadiusX := Along(Value.RadiusX, Hypotenuse(Box.Width, Box.Height) / Single(Sqrt(2)));
    end;
    RadiusY := RadiusX;
  end
  else
  begin
    RadiusX := OneRadius(Value.RadiusX, Center.X, Box.Width);
    RadiusY := OneRadius(Value.RadiusY, Center.Y, Box.Height);
  end;
  { from the corner of the box to the origin, and scaled last }
  Middle := TPointF.Create((Center.X + Box.X) * Scale, (Center.Y + Box.Y) * Scale);
  RadiusX := RadiusX * Scale;
  RadiusY := RadiusY * Scale;
  Builder.AddOval(TSkRect.MakeLTRB(Middle.X - RadiusX, Middle.Y - RadiusY, Middle.X + RadiusX, Middle.Y + RadiusY),
    kSkPathCW, 1);
  Result := Builder.Detach;
end;

const
  { shorter than this nothing is made round }
  kLeastRounding: Single = 0.5;
  { from 1 to the next Double }
  DoubleEpsilon = 2.220446049250313e-16;

{ how round the corner between the lines from Before to Corner and from there to After can be }
function CornerRadius(const Before, Corner, After: TPointF; Wanted: Single): Single;
var
  InX, InY, OutX, OutY, InLength, OutLength: Single;
  Angle, HalfTan, Radius: Double;
begin
  Result := 0;
  { the two lines as vectors }
  InX := Corner.X - Before.X;
  InY := Corner.Y - Before.Y;
  OutX := After.X - Corner.X;
  OutY := After.Y - Corner.Y;
  InLength := Hypotenuse(InX, InY);
  OutLength := Hypotenuse(OutX, OutY);
  if (Wanted <= 0) or (InLength <= kLeastRounding) or (OutLength <= kLeastRounding) then
    Exit;
  { both with the length 1, so that their product is the cosine of the angle }
  InX := InX / InLength;
  InY := InY / InLength;
  OutX := OutX / OutLength;
  OutY := OutY / OutLength;
  { kept within -1 and 1, or a rounding error would make it no number }
  Angle := ArcCos(EnsureRange(-(Double(InX) * OutX + Double(InY) * OutY), -1, 1));
  { the lines go on straight, or come straight back: there is nothing to round }
  if (Angle <= DoubleEpsilon) or (Abs(Angle - Pi) <= DoubleEpsilon) then
    Exit;
  HalfTan := Tan(Angle / 2);
  if HalfTan <= DoubleEpsilon then
    Exit;
  { the round part takes at most half of each line, so the next corner has the other half }
  Radius := Min(Double(Wanted), Min(HalfTan * InLength * 0.5, HalfTan * OutLength * 0.5));
  if Radius > DoubleEpsilon then
    Result := Radius;
end;

function TShapeMaker.PolygonPath(Value: TCSSBasicShapePolygonValue): TSkPath;
var
  Builder: TSkPathBuilder;
  Points: array of TPointF;
  Radius, Own: Single;
  I, Count: LongInt;
  Before, After: TPointF;
begin
  if Value.IsEvenOdd then
    Builder.FillType := kSkEvenOdd;
  { two numbers to a point }
  Count := Value.Count div 2;
  if Count = 0 then
    Exit(Builder.Detach);
  SetLength(Points, Count);
  for I := 0 to Count - 1 do
    Points[I] := TPointF.Create(Single(Along(Value[2 * I], Box.Width) + Box.X) * Scale,
      Single(Along(Value[2 * I + 1], Box.Height) + Box.Y) * Scale);
  Radius := 0;
  if Value.RoundingRadius <> nil then
    Radius := Along(Value.RoundingRadius, 0) * Scale;
  { with sharp corners it is enough to join the points }
  if (Radius <= kLeastRounding) or (Count < 3) then
  begin
    Builder.MoveTo(Points[0].X, Points[0].Y);
    for I := 1 to Count - 1 do
      Builder.LineTo(Points[I].X, Points[I].Y);
  end
  else
  begin
    { it starts in the middle of the last line, so that the first corner can be round too }
    Before := Points[Count - 1];
    Builder.MoveTo(Single(0.5) * Before.X + Single(0.5) * Points[0].X, Single(0.5) * Before.Y
      + Single(0.5) * Points[0].Y);
    for I := 0 to Count - 1 do
    begin
      { the point after the last one is the first }
      After := Points[(I + 1) mod Count];
      Own := CornerRadius(Before, Points[I], After, Radius);
      if Own > 0 then
        Builder.ArcTo(TSkPoint.Make(Points[I].X, Points[I].Y), TSkPoint.Make(After.X, After.Y), Own)
      else
        Builder.LineTo(Points[I].X, Points[I].Y);
      Before := Points[I];
    end;
  end;
  Builder.Close;
  Result := Builder.Detach;
end;

{ the two radii of one corner }
function TShapeMaker.CornerSize(Value: TCSSValuePair): TSizeF;
begin
  if Value = nil then
    Exit(TSizeF.Create(0, 0));
  Result := TSizeF.Create(Along(Value.First, Box.Width) * Scale, Along(Value.Second, Box.Height) * Scale);
end;

{ from the right or the bottom, for a place counted from the other side }
function FromOtherSide(const Length: TLength; Whole: Single): Single;
begin
  Result := FloatValueForLength(Length.SubtractFromOneHundredPercent, Whole);
end;

{ inset(), rect() and xywh(): all become four distances from the sides }
function TShapeMaker.BoxPath(Value: TCSSBasicShapeBoxValue): TSkPath;
var
  Left, Top, Right, Bottom: Single;
  Inset: TCSSBasicShapeInsetValue;
  Rect: TCSSBasicShapeRectValue;
  XYWH: TCSSBasicShapeXYWHValue;
  R: TRectF;
  Rounded: TFloatRoundedRect;
  Builder: TSkPathBuilder;

  { auto is the side of the box itself }
  function IsAuto(Side: TCSSValue): Boolean;
  begin
    Result := Side is TCSSIdentifierValue;
  end;

  { from the left or the top }
  function Near(Side: TCSSValue; Whole: Single): Single;
  begin
    Result := 0;
    if not IsAuto(Side) then
      Result := Along(Side, Whole);
  end;

  { from the right or the bottom, though it is written from the other side }
  function Far(Side: TCSSValue; Whole: Single): Single;
  begin
    Result := 0;
    if not IsAuto(Side) then
      Result := FromOtherSide(LengthOf(Side), Whole);
  end;

begin
  if Value is TCSSBasicShapeInsetValue then
  begin
    Inset := TCSSBasicShapeInsetValue(Value);
    Left := Along(Inset.Left, Box.Width);
    Top := Along(Inset.Top, Box.Height);
    Right := Along(Inset.Right, Box.Width);
    Bottom := Along(Inset.Bottom, Box.Height);
  end
  else if Value is TCSSBasicShapeRectValue then
  begin
    Rect := TCSSBasicShapeRectValue(Value);
    Left := Near(Rect.Left, Box.Width);
    Top := Near(Rect.Top, Box.Height);
    Right := Far(Rect.Right, Box.Width);
    Bottom := Far(Rect.Bottom, Box.Height);
  end
  else
  begin
    { a corner and a size: what is left over is on the far sides }
    XYWH := TCSSBasicShapeXYWHValue(Value);
    Left := Along(XYWH.X, Box.Width);
    Top := Along(XYWH.Y, Box.Height);
    Right := Box.Width - Single(Left + Along(XYWH.Width, Box.Width));
    Bottom := Box.Height - Single(Top + Along(XYWH.Height, Box.Height));
  end;
  { never less than nothing, even if the sides cross }
  R := TRectF.Create(Single(Left + Box.X) * Scale, Single(Top + Box.Y) * Scale,
    Max(Single(Single(Box.Width - Left) - Right), Single(0)) * Scale,
    Max(Single(Single(Box.Height - Top) - Bottom), Single(0)) * Scale);
  Rounded := TFloatRoundedRect.Create(R, TCornerRadii.Create(CornerSize(Value.TopLeftRadius),
    CornerSize(Value.TopRightRadius), CornerSize(Value.BottomLeftRadius), CornerSize(Value.BottomRightRadius)));
  { the corners must fit beside each other }
  Rounded.ConstrainRadii;
  Builder.AddRRect(Rounded.ToSkRRect, kSkPathCW, 0);
  Result := Builder.Detach;
end;

function TShapeMaker.Placed(const Path: TSkPath; Zoom: Single): TSkPath;
var
  Transform: TAffineTransform;
begin
  Transform := TAffineTransform.Translation(Box.X, Box.Y);
  Transform.Scale(Zoom * Scale);
  Result := Path;
  if not Transform.IsIdentity then
    Result := Path.Transform(Transform.ToSkMatrix);
end;

{ shape(): commands as in an svg path, but with lengths of CSS }
function TShapeMaker.CommandsPath(Value: TCSSShapeValue): TSkPath;
var
  Segments: TSVGPathSegments;
  Current, SubPath: TPointF;
  Command: TCSSShapeCommand;
  Radius: Single;
  I: SizeInt;

  { a point is written like the position of a background }
  function PointOf(Place: TCSSValue): TPointF;
  begin
    Result := TPointF.Create(CenterAlong(TCSSValuePair(Place).First, Box.Width),
      CenterAlong(TCSSValuePair(Place).Second, Box.Height));
  end;

  { a control point may count from the start or the end of its curve }
  function ControlPoint(Place: TCSSValue; Origin: TCSSValueID; const Target: TPointF): TPointF;
  begin
    Result := PointOf(Place);
    if Origin = Kw.kStart then
      Result := Result + Current
    else if Origin = Kw.kEnd then
      Result := Result + Target;
  end;

  { where the command goes to }
  procedure SetTarget(var Segment: TSVGPathSegment);
  begin
    case Segment.Command of
      { it goes back to the start, wherever that is }
      TSVGPathSegType.kClosePath: ;
      TSVGPathSegType.kLineToHorizontalAbs, TSVGPathSegType.kLineToHorizontalRel:
        Segment.TargetPoint.X := CenterAlong(Command.EndPoint, Box.Width);
      TSVGPathSegType.kLineToVerticalAbs, TSVGPathSegType.kLineToVerticalRel:
        Segment.TargetPoint.Y := CenterAlong(Command.EndPoint, Box.Height);
    else
      Segment.TargetPoint := PointOf(Command.EndPoint);
    end;
    { those of a curve may count from its end, so it has to be known }
    if Command.Control1 = nil then
      Exit;
    { the odd ones are relative: made absolute here }
    if Odd(Ord(Segment.Command)) then
    begin
      Segment.TargetPoint := Segment.TargetPoint + Current;
      Dec(Segment.Command);
    end;
    Segment.Point1 := ControlPoint(Command.Control1, Command.Origin1, Segment.TargetPoint);
    if Command.Control2 <> nil then
      Segment.Point2 := ControlPoint(Command.Control2, Command.Origin2, Segment.TargetPoint)
    { a curve with one control point has it twice }
    else
      Segment.Point2 := Segment.Point1;
  end;

begin
  Segments := nil;
  { one more, for the point where it starts }
  SetLength(Segments, Length(Value.Commands) + 1);
  Segments[0].Command := TSVGPathSegType.kMoveToAbs;
  Segments[0].TargetPoint := PointOf(Value.Origin);
  Current := Segments[0].TargetPoint;
  SubPath := Current;
  { the others in turn, for each may count from the last point }
  for I := 1 to High(Segments) do
  begin
    Command := Value.Commands[I - 1];
    Segments[I].Command := Command.Command;
    SetTarget(Segments[I]);
    { only an arc has one }
    if Command.Radius <> nil then
    begin
      if Command.Radius is TCSSValuePair then
        Segments[I].Point1 := PointOf(Command.Radius)
      { one number is for both axes }
      else
      begin
        Radius := Along(Command.Radius, Hypotenuse(Box.Width, Box.Height) / Double(Sqrt(2)));
        Segments[I].Point1 := TPointF.Create(Radius, Radius);
      end;
      Segments[I].Point2.X := TCSSPrimitiveValue(Command.Angle).ComputeDegrees(nil);
      Segments[I].ArcLarge := Command.IsLarge;
      Segments[I].ArcSweep := Command.IsClockwise;
    end;
    { where the next one starts }
    Current := Absolute(Segments[I], Current, SubPath).TargetPoint;
    { a new part: closing it comes back to here }
    if Segments[I].Command in [TSVGPathSegType.kMoveToAbs, TSVGPathSegType.kMoveToRel] then
      SubPath := Current;
  end;
  Result := Placed(BuildPath(Segments, Value.IsEvenOdd), 1);
end;

function TShapeMaker.PathOf(Value: TCSSValue): TSkPath;
begin
  { path() is in pixels, which are zoomed }
  if Value is TCSSPathValue then
    Exit(Placed(BuildPath(TCSSPathValue(Value).Segments, TCSSPathValue(Value).IsEvenOdd), Style.EffectiveZoom));
  if Value is TCSSShapeValue then
    Exit(CommandsPath(TCSSShapeValue(Value)));
  { the others are measured in the box and need no transform }
  if Value is TCSSBasicShapeEllipseValue then
    Result := EllipsePath(TCSSBasicShapeEllipseValue(Value))
  else if Value is TCSSBasicShapePolygonValue then
    Result := PolygonPath(TCSSBasicShapePolygonValue(Value))
  else if Value is TCSSBasicShapeBoxValue then
    Result := BoxPath(TCSSBasicShapeBoxValue(Value))
  else
    Result := Default(TSkPath);
end;

{ in the space of Owner }
function PathOfShape(Shape: TCSSValue; Style: TComputedStyle; const Box: TRectF; Owner: TLayoutObject): TSkPath;
var
  Maker: TShapeMaker;
begin
  Maker.Style := Style;
  Maker.Box := Box;
  Maker.Scale := 1;
  { what is in an svg is zoomed later with all of it, so here the zoom is taken out again }
  if not UsesZoomedBox(Owner) then
  begin
    Maker.Box.Scale(Owner.Style.EffectiveZoom);
    Maker.Scale := Single(1) / Owner.Style.EffectiveZoom;
  end;
  Result := Maker.PathOf(Shape);
end;

{ --- clipPath --- }

type
  TClipStrategy = (kNoClip, kMaskClip, kPathClip);

{ a use element stands for something else }
function IsUse(AnObject: TLayoutObject): Boolean;
begin
  Result := (AnObject.Element <> nil) and AnObject.Element.IsSVGElement
    and (AnObject.Element.TagQName.Impl.SVGTag = kSVGUseTag);
end;

{ how a child of a clipPath can be used }
function StrategyFor(Child: TLayoutObject): TClipStrategy;
begin
  Result := kNoClip;
  if Child.SVG = nil then
    Exit;
  if IsUse(Child) then
  begin
    { only if it stands for a shape or a text itself }
    if (Child.FirstChild <> nil) and not IsUse(Child.FirstChild) then
      Result := StrategyFor(Child.FirstChild);
  end
  { one that is hidden cuts nothing out }
  else if Child.Style.Visibility = Kw.kVisible then
    case Child.SVG.Kind of
      TSVGKind.kShape: Result := kPathClip;
      { letters can only be drawn, not joined to a path }
      TSVGKind.kText: Result := kMaskClip;
    end;
  { cut itself, it needs a mask }
  if (Result = kPathClip) and HasClipPath(Child.Style) then
    Result := kMaskClip;
end;

function ContributesToClip(Child: TLayoutObject): Boolean;
begin
  Result := StrategyFor(Child) <> kNoClip;
end;

{ its shape in the space of the clipPath }
function PathOfChild(Child: TLayoutObject): TSkPath;
begin
  if IsUse(Child) then
    Result := PathOfChild(Child.FirstChild)
  else
  begin
    Result := Child.SVG.Path;
    { which parts are inside is said by clip-rule here, not by fill-rule }
    if Child.Style.ClipRule = Kw.kEvenodd then
      Result.FillType := kSkEvenOdd
    else
      Result.FillType := kSkWinding;
  end;
  Result := Result.Transform(Child.SVG.LocalTransform.ToSkMatrix);
end;

{ all that is in it, as one path }
function ContentPath(Clipper: TLayoutObject; out Path: TSkPath): Boolean;
var
  Child: TLayoutObject;
begin
  Path := Default(TSkPath);
  Result := False;
  Child := Clipper.FirstChild;
  while Child <> nil do
  begin
    case StrategyFor(Child) of
      { one of them needs a mask, so all do }
      kMaskClip: Exit;
      kPathClip:
        { only one shape with something in it can be used without joining paths }
        if Path.IsEmpty then
          Path := PathOfChild(Child)
        else if not PathOfChild(Child).IsEmpty then
          Exit;
    end;
    Child := Child.NextSibling;
  end;
  Result := True;
end;

{ are its numbers parts of the box, and not lengths? }
function IsOfBox(Clipper: TLayoutObject): Boolean;
begin
  Result := SVGAttribute(Clipper.Element, kSVGClipPathUnitsAttr) = 'objectBoundingBox';
end;

function OwnTransform(Clipper: TLayoutObject; const Box: TRectF): TAffineTransform;
begin
  Result := Clipper.SVG.LocalTransform;
  { from 0 to 1 becomes from side to side }
  if IsOfBox(Clipper) then
  begin
    Result.Translate(Box.X, Box.Y);
    Result.Scale(Box.Width, Box.Height);
  end;
end;

function ClipContentTransform(Clipper: TLayoutObject; const Box: TRectF; Owner: TLayoutObject): TAffineTransform;
begin
  Result := TAffineTransform.Identity;
  { lengths of the svg are not zoomed, but the box is }
  if not IsOfBox(Clipper) and UsesZoomedBox(Owner) then
  begin
    if not IsSVGChild(Owner) then
      Result.Translate(Box.X, Box.Y);
    Result.Scale(Owner.Style.EffectiveZoom);
  end;
  Result.PreConcat(OwnTransform(Clipper, Box));
end;

{ clipping to one of these is much faster than to a path }
function PathToRoundedRect(const Path: TSkPath; out R: TFloatRoundedRect): Boolean;
var
  Rect: TSkRect;
  Rounded: TSkRRect;
begin
  Result := True;
  if Path.IsRect(Rect) then
    R := TFloatRoundedRect.Create(ToRectF(Rect))
  else if Path.IsRRect(Rounded) then
    R := TFloatRoundedRect.Create(Rounded)
  else if Path.IsOval(Rect) then
    R := TFloatRoundedRect.Create(TSkRRect.MakeOval(Rect))
  else
    Result := False;
end;

{ what the clip-path of Asker leaves of Owner }
function PathFor(Asker, Owner: TLayoutObject; const Reference: TRectF; const Offset: TVector2dF; out Path: TSkPath):
  Boolean;
var
  Source: TClipSource;
  Clipper: TLayoutObject;
  Box: TFloatRoundedRect;
  Builder: TSkPathBuilder;
  M: TAffineTransform;
begin
  { a shape of CSS is always a path }
  Result := True;
  Source := SourceOf(Asker);
  if Source.Shape <> nil then
  begin
    Path := PathOfShape(Source.Shape, Owner.Style, Reference, Owner);
    if not Offset.IsZero then
      Path := Path.Offset(Offset.X, Offset.Y);
    Exit;
  end;
  { the edge of the box, with its corners }
  if Source.IsBoxOnly then
  begin
    Box := RoundedReferenceBox(Owner, Source.Box);
    Box.Move(Offset);
    Builder.AddRRect(Box.ToSkRRect, kSkPathCW, 0);
    Path := Builder.Detach;
    Exit;
  end;
  { a clipPath: only if its content is one path }
  Clipper := ClipperOf(Asker);
  if (Clipper = nil) or HasClipPath(Clipper.Style) or not ContentPath(Clipper, Path) then
    Exit(False);
  M := TAffineTransform.Translation(Offset.X, Offset.Y)
    * ClipContentTransform(Clipper, Reference, Owner);
  if not M.IsIdentity then
    Path := Path.Transform(M.ToSkMatrix);
end;

{ on its own box }
function PathOfClip(AnObject: TLayoutObject; const Offset: TVector2dF; out Path: TSkPath): Boolean;
begin
  Result := PathFor(AnObject, AnObject, ClipReferenceBox(AnObject), Offset, Path);
end;

function PathOfNestedClip(Clipper: TLayoutObject; const Box: TRectF; Owner: TLayoutObject; out Path: TSkPath): Boolean;
begin
  Result := PathFor(Clipper, Owner, Box, TVector2dF.Create(0, 0), Path);
end;

function ClipPathBounds(AnObject: TLayoutObject; out Bounds: TRectF): Boolean;
var
  Source: TClipSource;
  Box: TRectF;
  Clipper, Child: TLayoutObject;
begin
  Result := False;
  if not HasClipPath(AnObject.Style) then
    Exit;
  Source := SourceOf(AnObject);
  Box := ClipReferenceBox(AnObject);
  { the boxes of all children together }
  if Source.IsUrl then
  begin
    Clipper := ClipperOf(AnObject);
    if Clipper = nil then
      Exit;
    Bounds := TRectF.Create(0, 0, 0, 0);
    Child := Clipper.FirstChild;
    while Child <> nil do
    begin
      if ContributesToClip(Child) then
        Bounds.Union(Child.SVG.ToParent.MapRect(Child.SVG.DecoratedBox));
      Child := Child.NextSibling;
    end;
    { from the clipPath to the box, as when it is drawn }
    Bounds := OwnTransform(Clipper, Box).MapRect(Bounds);
    if UsesZoomedBox(AnObject) and not IsOfBox(Clipper) then
    begin
      Bounds.Scale(AnObject.Style.EffectiveZoom);
      if not IsSVGChild(AnObject) then
        Bounds.Offset(Box.X, Box.Y);
    end;
  end
  else if Source.IsBoxOnly then
    Bounds := Box
  else
    Bounds := ToRectF(PathOfShape(Source.Shape, AnObject.Style, Box, AnObject).Bounds);
  { no larger than numbers on the screen can be }
  Bounds.Intersect(TRectF.Create(InfiniteIntRect));
  Result := True;
end;

end.
