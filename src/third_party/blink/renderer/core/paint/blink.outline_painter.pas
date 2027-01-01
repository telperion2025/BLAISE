{ blink.outline_painter - outlines around one or several rectangles, and the ring around what has the focus. After
  Chromium 150's core/paint/outline_painter.cc, core/paint/fragment_painter.cc and
  platform/graphics/platform_focus_ring.cc. Copyright The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.
  What is different here: corner-shape and border-shape are not taken into account. }
unit blink.outline_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.computed_style, blink.layout_geometry, cc.paint_op_buffer;

type
  TOutlineRects = array of TPhysicalRect;

{ how far it reaches out of the box, if at all }
function OutlineExtent(Style: TComputedStyle): LongInt;
{ nothing is drawn outside of this. False if there is nothing at all }
function OutlineVisualRect(const Rects: TOutlineRects; Style: TComputedStyle; out VisualRect: TRect): Boolean;
{ around all of them together. The first one is the box itself, whose corners may be round }
procedure PaintOutline(Context: TPaintRecorder; const Rects: TOutlineRects; Style: TComputedStyle);

implementation

uses
  Math, blink.box_border_painter, blink.color, blink.float_rounded_rect, blink.graphics_context, blink.layout_style,
  blink.layout_unit, blink.style_color, skia.corner_path, skia.geometry, skia.paint, skia.path, skia.path_measure,
  skia.rect, skia.region, ui.native_theme;

type
  TPixelRects = array of TRect;

  { of a way that only goes across or up and down }
  TLine = record
    First, Last: TSkPoint;
    function IsUpright: Boolean;
    { true if Next only makes this one longer }
    function Merge(const Next: TLine): Boolean;
  end;
  TContour = TArray<TLine>;
  TContours = TArray<TContour>;

const
  { a quarter of a circle }
  kCornerWeight: Single = 0.707106781187;

{ widths are in whole pixels }
function WidthOf(Style: TComputedStyle): LongInt;
begin
  Result := LayoutUnit(Style.OutlineWidth).ToInt;
end;

function OffsetOf(Style: TComputedStyle): LongInt;
begin
  Result := LayoutUnit(Style.OutlineOffset).ToInt;
end;

{ --- the ring around what has the focus: two lines, so that it is seen on every background }

{ one part is the inner line, two parts the outer one }
function FocusRingWidth(Style: TComputedStyle): Single;
const
  kWidth = 3;
begin
  Result := kWidth;
  if Style.EffectiveZoom >= 1 then
    Result := AdjustBorderWidthByZoom(kWidth, Style.EffectiveZoom);
end;

{ it covers the outer pixel of a border }
function FocusRingOffset(Style: TComputedStyle): LongInt;
var
  Inside: Single;
  Borders: TPhysicalBoxStrut;
begin
  { closer in only if there is a border on all four sides }
  Result := OffsetOf(Style);
  Inside := AdjustBorderWidthByZoom(1, Style.EffectiveZoom);
  Borders := Style.UsedBorderWidths;
  if (Borders.Top.ToFloat >= Inside) and (Borders.Right.ToFloat >= Inside) and (Borders.Bottom.ToFloat >= Inside)
    and (Borders.Left.ToFloat >= Inside) then
    Result := Trunc(Result - Inside);
end;

{ for what must be drawn again }
function OutlineExtent(Style: TComputedStyle): LongInt;
begin
  if not Style.HasOutline then
    Result := 0
  { the outer line is only half outside of its own middle }
  else if Style.OutlineStyleIsAuto then
    Result := FocusRingOffset(Style) + Ceil(FocusRingWidth(Style) / Single(3)) * 2
  else
    Result := Max(0, WidthOf(Style) + OffsetOf(Style));
end;

{ --- the rectangles, in whole pixels }

function PixelRectsOf(const Rects: TOutlineRects; Style: TComputedStyle): TPixelRects;
var
  I: LongInt;
  R: TRect;
begin
  Result := nil;
  for I := 0 to High(Rects) do
  begin
    R := ToPixelSnappedRect(Rects[I]);
    if not R.IsEmpty or not Style.OutlineStyleIsAuto then
      Insert(R, Result, Length(Result));
  end;
end;

function UnionOf(const Rects: TPixelRects): TRect;
var
  I: LongInt;
begin
  Result := Rects[0];
  for I := 1 to High(Rects) do
    Result.UnionEvenIfEmpty(Rects[I]);
end;

{ how much is touched by all that is drawn here }
function OutlineVisualRect(const Rects: TOutlineRects; Style: TComputedStyle; out VisualRect: TRect): Boolean;
var
  Pixels: TPixelRects;
begin
  Pixels := PixelRectsOf(Rects, Style);
  Result := Pixels <> nil;
  if not Result then
    Exit;
  VisualRect := UnionOf(Pixels);
  VisualRect.Outset(OutlineExtent(Style));
end;

{ inwards it goes to the middle at most }
function OutsetsOf(const R: TRect; Offset: LongInt): TOutsets;
var
  X, Y: LongInt;
begin
  X := Max(Offset, -R.Width div 2);
  Y := Max(Offset, -R.Height div 2);
  Result := TOutsets.TLBR(Y, X, Y, X);
end;

{ --- the way around them }

{ it only has right angles, so it is upright or level }
function TLine.IsUpright: Boolean;
begin
  Result := First.X = Last.X;
end;

{ the end moves on if the three points are on a line }
function TLine.Merge(const Next: TLine): Boolean;
begin
  Result := (First.X = Last.X) and (First.X = Next.Last.X) or (First.Y = Last.Y) and (First.Y = Next.Last.Y);
  if Result then
    Last := Next.Last;
end;

{ Outset: further out than Offset }
function RightAnglePath(const Rects: TPixelRects; Offset, Outset: LongInt): TSkPath;
var
  Larger: TPixelRects;
  I: LongInt;
begin
  SetLength(Larger, Length(Rects));
  for I := 0 to High(Rects) do
  begin
    Larger[I] := Rects[I];
    Larger[I].Outset(OutsetsOf(Rects[I], Offset));
    Larger[I].Outset(Outset);
  end;
  { rectangles that overlap or touch become one }
  Result := SkBoundaryPath(Larger);
end;

{ a path cut into its closed parts, and those into lines }
function ContoursOf(const Path: TSkPath): TContours;
var
  Iter: TSkPathIter;
  Lines: TContour;

  { longer ones come out of the region in pieces }
  procedure Add(const A, B: TSkPoint);
  var
    Line: TLine;
  begin
    Line.First := A;
    Line.Last := B;
    if (Lines = nil) or not Lines[High(Lines)].Merge(Line) then
      Insert(Line, Lines, Length(Lines));
  end;

begin
  { the points come one by one }
  Result := nil;
  Lines := nil;
  Iter := Path.Iter;
  while Iter.Next do
    case Iter.Verb of
      kSkLine: Add(Iter.Points[0], Iter.Points[1]);
      kSkClose:
        begin
          { the last line back to the start }
          if (Iter.Points[0].X <> Iter.Points[1].X) or (Iter.Points[0].Y <> Iter.Points[1].Y) then
            Add(Iter.Points[0], Iter.Points[1]);
          { less than a rectangle cannot go round anything }
          if Length(Lines) >= 4 then
          begin
            { the start can be in the middle of a line }
            if Lines[High(Lines)].Merge(Lines[0]) then
            begin
              Lines[0] := Lines[High(Lines)];
              SetLength(Lines, Length(Lines) - 1);
            end;
            if Length(Lines) >= 4 then
              Insert(Lines, Result, Length(Result));
          end;
          Lines := nil;
        end;
    end;
end;

{ the lines go round, so the first one follows the last }
function Before(const Lines: TContour; I: LongInt): TLine;
begin
  if I = 0 then
    I := Length(Lines);
  Result := Lines[I - 1];
end;

function After(const Lines: TContour; I: LongInt): TLine;
begin
  if I = High(Lines) then
    I := -1;
  Result := Lines[I + 1];
end;

{ where the corner at B between A and C goes to if everything gets narrower }
function ShrinkCorner(const A, B, C: TSkPoint; Inset: LongInt): TSkPoint;
var
  X, Y: LongInt;
begin
  X := Inset;
  Y := Inset;
  { it comes in upright and leaves level }
  if A.X = B.X then
  begin
    if A.Y < B.Y then
      X := -Inset;
    if B.X >= C.X then
      Y := -Inset;
  { it comes in level and leaves upright }
  end
  else
  begin
    if B.Y < C.Y then
      X := -Inset;
    if A.X >= B.X then
      Y := -Inset;
  end;
  Result := TSkPoint.Make(B.X + X, B.Y + Y);
end;

{ the same shape, narrower on all sides }
function ShrinkRightAnglePath(const Path: TSkPath; Inset: LongInt): TSkPath;
var
  Contours: TContours;
  I, J: LongInt;
  P: TSkPoint;
  Smaller: TSkPathBuilder;
begin
  Contours := ContoursOf(Path);
  for I := 0 to High(Contours) do
  begin
    for J := 0 to High(Contours[I]) do
    begin
      { each corner moves by itself, as all of them are square }
      P := ShrinkCorner(Before(Contours[I], J).First, Contours[I][J].First, Contours[I][J].Last, Inset);
      if J = 0 then
        Smaller.MoveTo(P)
      else
        Smaller.LineTo(P);
    end;
    Smaller.Close;
  end;
  Result := Smaller.Detach;
end;

{ --- with round corners }

{ how round the corner at B is }
function RadiusAt(const Convex, Concave: TCornerRadii; const A, B, C: TSkPoint): TSizeF;
begin
  Result := TSizeF.Create(0, 0);
  if A.X = B.X then
  begin
    { the way goes straight on }
    if (A.Y = B.Y) or (B.X = C.X) then
      Exit;
    if A.Y < B.Y then
      if B.X < C.X then
        Result := Concave.BottomLeft
      else
        Result := Convex.BottomRight
    else if B.X < C.X then
      Result := Convex.TopLeft
    else
      Result := Concave.TopRight;
    Exit;
  end;
  { not a corner either }
  if (B.X <> C.X) or (B.Y = C.Y) then
    Exit;
  if A.X < B.X then
    if B.Y < C.Y then
      Result := Convex.TopRight
    else
      Result := Concave.BottomRight
  else if B.Y < C.Y then
    Result := Concave.TopLeft
  else
    Result := Convex.BottomLeft;
end;

{ takes the corners off both ends }
function StraightPartOf(const Line: TLine; const Convex, Concave: TCornerRadii; const Previous, Next: TSkPoint): TLine;

  procedure Shorten(var First, Last: Single; Corner1, Corner2: Single);
  var
    Room, Scale: Single;
  begin
    Room := Abs(Last - First);
    { two corners that do not fit are both made smaller }
    if Corner1 + Corner2 > Room then
    begin
      Scale := Room / Single(Corner1 + Corner2);
      Corner1 := Floor(Corner1 * Scale);
      Corner2 := Floor(Corner2 * Scale);
    end;
    { it can run in either direction }
    if First < Last then
    begin
      First := First + Corner1;
      Last := Last - Corner2;
    end
    else
    begin
      First := First - Corner1;
      Last := Last + Corner2;
    end;
  end;

var
  Corner1, Corner2: TSizeF;
begin
  Result := Line;
  { the corner at the start belongs to the line before }
  Corner1 := RadiusAt(Convex, Concave, Previous, Line.First, Line.Last);
  Corner2 := RadiusAt(Convex, Concave, Line.First, Line.Last, Next);
  if Line.IsUpright then
    Shorten(Result.First.Y, Result.Last.Y, Corner1.Height, Corner2.Height)
  else
    Shorten(Result.First.X, Result.Last.X, Corner1.Width, Corner2.Width);
end;

{ each corner is a quarter of an ellipse, with its control point at the square corner }
function RoundCorners(const Path: TSkPath; const Convex, Concave: TCornerRadii): TSkPath;
var
  Contours: TContours;
  Lines, Straight: TContour;
  I, J: LongInt;
  Rounded: TSkPathBuilder;
begin
  Contours := ContoursOf(Path);
  for I := 0 to High(Contours) do
  begin
    { one closed part after the other }
    Lines := Contours[I];
    { all sides first, since a corner needs the end of one and the start of the next }
    SetLength(Straight, Length(Lines));
    for J := 0 to High(Lines) do
      Straight[J] := StraightPartOf(Lines[J], Convex, Concave, Before(Lines, J).First, After(Lines, J).Last);
    { it starts where the last side ends }
    Rounded.MoveTo(Straight[High(Straight)].Last);
    for J := 0 to High(Lines) do
    begin
      Rounded.ConicTo(Lines[J].First, Straight[J].First, kCornerWeight);
      Rounded.LineTo(Straight[J].Last);
    end;
    Rounded.Close;
  end;
  Result := Rounded.Detach;
end;

{ as those of the box, but as far out as the line }
function RadiiOf(Style: TComputedStyle; const BorderRect: TPhysicalRect; Offset: LongInt): TCornerRadii;
var
  Outset: TLayoutUnit;
begin
  Outset := LayoutUnit(Offset);
  Result := SnappedRoundedBorderWithOutsets(Style, BorderRect,
    TPhysicalBoxStrut.Create(Outset, Outset, Outset, Outset)).Radii;
end;

{ --- outlines that are not one rectangle }

type
  TCornerPoints = array[0..2] of TSkPoint;

  { goes along a way with round corners, one side after the other, each with the corners at both of its ends }
  TRoundedSides = record
  private
    { the path is made of corners, with lines in between }
    FIter: TSkPathIter;
    FReach: LongInt;
    FIsNewContour: Boolean;
    { the first corner is needed again to close the way }
    FFirst, FPrevious: TCornerPoints;
    function SideBetween(const A, B: TCornerPoints): TSkPath;
  public
    { Reach: further than the ends of the corners }
    procedure Init(const Path: TSkPath; Reach: LongInt);
    function Next: TSkPath;
  end;

  TOutlinePainter = record
  private
    Context: TPaintRecorder;
    Style: TComputedStyle;
    BorderRect: TPhysicalRect;
    Line: TBorderStyle;
    Offset, Width: LongInt;
    Color: TColor;
    IsRounded: Boolean;
    { the outer edge without round corners }
    OuterPath: TSkPath;
    function RadiiAt(Outset: LongInt): TCornerRadii;
    function CenterPath(PrefersOuterHalf: Boolean = False): TSkPath;
    function AllBut(const Path: TSkPath): TSkPath;
    function MiterClipPath(const Previous: TSkPoint; const Side: TLine; const Next: TSkPoint): TSkPath;
    procedure DrawStraightSide(Side: TLine; const AColor: TColor; Thickness: Single; Stroke: TStrokeStyle);
    procedure DrawSides(const Center: TSkPath; TopAndLeft: Boolean; const AColor: TColor);
    procedure DrawInsetOrOutset(const Center: TSkPath; IsInset: Boolean);
    procedure DrawGrooveOrRidge;
    procedure DrawDottedOrDashed;
    procedure DrawDouble;
  public
    procedure Paint(const Rects: TPixelRects);
  end;

{ makes the line longer at P }
procedure ExtendAt(var P: TSkPoint; const Other: TSkPoint; Reach: LongInt);
begin
  { upright lines move up or down }
  if P.X = Other.X then
  begin
    if P.Y < Other.Y then
      Reach := -Reach;
    P.Y := P.Y + Reach;
  end
  { the others left or right }
  else
  begin
    if P.X < Other.X then
      Reach := -Reach;
    P.X := P.X + Reach;
  end;
end;

procedure TRoundedSides.Init(const Path: TSkPath; Reach: LongInt);
begin
  FIter := Path.Iter;
  FReach := Reach;
  FIsNewContour := True;
end;

{ a corner, the line after it and the next corner }
function TRoundedSides.SideBetween(const A, B: TCornerPoints): TSkPath;
var
  Side: TSkPathBuilder;
  First, Last: TSkPoint;
begin
  { the end of the first corner and the start of the second }
  First := A[2];
  Last := B[0];
  { a corner with no size has all points in one place }
  if A[0] = First then
  begin
    ExtendAt(First, B[1], FReach);
    Side.MoveTo(First);
  end
  { a bit of line before the corner, then the corner }
  else
  begin
    First := A[0];
    ExtendAt(First, A[1], FReach);
    Side.MoveTo(First);
    Side.LineTo(A[0]);
    Side.ConicTo(A[1], A[2], kCornerWeight);
  end;
  { the same at the other end }
  if Last = B[2] then
  begin
    ExtendAt(Last, A[1], FReach);
    Side.LineTo(Last);
  end
  else
  begin
    Side.LineTo(Last);
    Last := B[2];
    Side.ConicTo(B[1], Last, kCornerWeight);
    ExtendAt(Last, B[1], FReach);
    Side.LineTo(Last);
  end;
  Result := Side.Detach;
end;

{ a side can only be made once the corner after it is known }
function TRoundedSides.Next: TSkPath;
var
  Corner: TCornerPoints;
  I: LongInt;
begin
  while FIter.Next do
    case FIter.Verb of
      kSkConic:
        begin
          for I := 0 to 2 do
            Corner[I] := FIter.Points[I];
          { the first corner of a part has no side before it }
          if not FIsNewContour then
          begin
            Result := SideBetween(FPrevious, Corner);
            FPrevious := Corner;
            Exit;
          end;
          FPrevious := Corner;
          FFirst := Corner;
          FIsNewContour := False;
        end;
      { the last side goes back to the first corner }
      kSkClose:
        begin
          FIsNewContour := True;
          Exit(SideBetween(FPrevious, FFirst));
        end;
    end;
  Result := TSkPath.Empty;
end;

function TOutlinePainter.RadiiAt(Outset: LongInt): TCornerRadii;
begin
  Result := RadiiOf(Style, BorderRect, Offset + Outset);
end;

{ the line along the middle, half way between the inner and the outer edge }
function TOutlinePainter.CenterPath(PrefersOuterHalf: Boolean): TSkPath;
var
  FromInside: LongInt;
begin
  { an odd width has no exact middle, so one half is larger }
  FromInside := (Width + 1) div 2;
  if PrefersOuterHalf then
    FromInside := Width div 2;
  Result := ShrinkRightAnglePath(OuterPath, Width - FromInside);
  if IsRounded then
    Result := RoundCorners(Result, RadiiAt(FromInside), RadiiAt(FromInside));
end;

{ as a hole }
function TOutlinePainter.AllBut(const Path: TSkPath): TSkPath;
var
  Builder: TSkPathBuilder;
begin
  Builder.AddPath(Path);
  Builder.AddRect(OuterPath.Bounds, kSkPathCCW);
  Result := Builder.Detach;
end;

{ what is seen of one side: the others begin where the line through the corner is }
function TOutlinePainter.MiterClipPath(const Previous: TSkPoint; const Side: TLine; const Next: TSkPoint): TSkPath;

  { does the line through the corner lean to the left or to the right? }
  function SlopeAt(const A, B, C: TSkPoint): LongInt;
  begin
    if A.X = B.X then
      Result := Ord((C.X > B.X) = (B.Y > A.Y))
    else
      Result := Ord((C.Y > B.Y) = (B.X > A.X));
    Result := Result * 2 - 1;
  end;

var
  Bounds: TSkRect;
  First, Last: LongInt;
  P: array[0..3] of TSkPoint;
begin
  Bounds := OuterPath.Bounds;
  First := SlopeAt(Previous, Side.First, Side.Last);
  Last := SlopeAt(Side.First, Side.Last, Next);
  { a figure with four corners, as high as the whole outline }
  P[0] := TSkPoint.Make(Side.First.X + First * (Side.First.Y - Bounds.Top), Bounds.Top);
  P[1] := TSkPoint.Make(Side.Last.X + Last * (Side.Last.Y - Bounds.Top), Bounds.Top);
  P[2] := TSkPoint.Make(Side.Last.X - Last * (Bounds.Bottom - Side.Last.Y), Bounds.Bottom);
  P[3] := TSkPoint.Make(Side.First.X - First * (Bounds.Bottom - Side.First.Y), Bounds.Bottom);
  Result := TSkPath.MakePolygon(@P[0], 4, True);
  { its two sides cross, so for an upright line the outside is meant }
  if (First <> Last) and Side.IsUpright then
    Result.FillType := kSkInverseWinding;
end;

procedure TOutlinePainter.DrawStraightSide(Side: TLine; const AColor: TColor; Thickness: Single;
  Stroke: TStrokeStyle);
var
  P: TSkPoint;
  Reach: LongInt;
begin
  { from the left to the right and from the top to the bottom, since dashes are counted from the start }
  if (Side.First.X > Side.Last.X) or (Side.First.Y > Side.Last.Y) then
  begin
    P := Side.First;
    Side.First := Side.Last;
    Side.Last := P;
  end;
  { half of the width on, to fill the corner }
  Reach := (Width + 1) div 2;
  ExtendAt(Side.First, Side.Last, Reach);
  ExtendAt(Side.Last, Side.First, Reach);
  DrawLineWithStyle(Context, ToRoundedPoint(TPointF.Create(Side.First.X, Side.First.Y)),
    ToRoundedPoint(TPointF.Create(Side.Last.X, Side.Last.Y)), AColor, Thickness, Stroke);
end;

{ the sides at the top and left, or the ones at the bottom and right }
procedure TOutlinePainter.DrawSides(const Center: TSkPath; TopAndLeft: Boolean; const AColor: TColor);
var
  Thickness: LongInt;
  Contours: TContours;
  Lines: TContour;
  Rounded: TRoundedSides;
  Side: TSkPath;
  I, J: LongInt;
begin
  { one pixel more on each side, which the clip cuts off }
  Thickness := Width;
  if Odd(Width) then
    Thickness := Width + 2;
  if IsRounded then
  begin
    Rounded.Init(Center, (Width + 1) div 2);
    { the way with round corners has the same sides as the one without }
    Contours := ContoursOf(OuterPath);
  end
  else
    Contours := ContoursOf(Center);
  for I := 0 to High(Contours) do
  begin
    Lines := Contours[I];
    for J := 0 to High(Lines) do
    begin
      { taken even for sides that are not drawn, to keep the two together }
      if IsRounded then
        Side := Rounded.Next;
      { which way does it go? To the right or up is the top and the left }
      if ((Lines[J].First.X < Lines[J].Last.X) or (Lines[J].First.Y > Lines[J].Last.Y)) <> TopAndLeft then
        Continue;
      Context.Save;
      { only up to the lines through both corners }
      Context.ClipPath(MiterClipPath(Before(Lines, J).First, Lines[J], After(Lines, J).Last), False);
      if IsRounded then
        Context.DrawPath(Side, MakeStrokeFlags(AColor, Thickness))
      else
        DrawStraightSide(Lines[J], AColor, Thickness, kSolidStroke);
      Context.Restore;
    end;
  end;
end;

{ light seems to come from the top left: pressed in, the top is dark }
procedure TOutlinePainter.DrawInsetOrOutset(const Center: TSkPath; IsInset: Boolean);
begin
  DrawSides(Center, not IsInset, Color);
  DrawSides(Center, IsInset, Color.Dark);
end;

{ two halves with their light from opposite sides }
procedure TOutlinePainter.DrawGrooveOrRidge;
var
  Center: TSkPath;
begin
  { all of it as if it were the outer half, then the inner half over it }
  Center := CenterPath;
  DrawInsetOrOutset(Center, Line = kGrooveBorder);
  Context.ClipPath(Center, True);
  DrawSides(Center, Line = kRidgeBorder, Color.Dark);
  { of an odd width the pixel in the middle is dark }
  if Odd(Width) then
    Context.ClipPath(CenterPath(True), True);
  DrawSides(Center, Line = kGrooveBorder, Color);
end;

{ the pattern goes on around round corners, but starts anew at each square one }
procedure TOutlinePainter.DrawDottedOrDashed;
var
  Stroke: TStrokeStyle;
  Thickness: LongInt;
  Center: TSkPath;
  Contours: TContours;
  I, J: LongInt;
  Flags: TPaintFlags;
  Measure: TSkPathMeasure;
  PathLength: Single;
begin
  Stroke := kDottedStroke;
  if Line = kDashedBorder then
    Stroke := kDashedStroke;
  { wider than needed, as the clip cuts it off }
  Thickness := Width;
  if Odd(Width) and ((Stroke = kDashedStroke) or (Width <= 3)) then
    Thickness := Width + 2;
  Center := CenterPath;
  if IsRounded then
  begin
    { how long it is decides how large the gaps are }
    PathLength := 0;
    Measure.Init(Center, False);
    repeat
      PathLength := PathLength + Measure.Length;
    until not Measure.NextContour;
    Flags := MakeStrokeFlags(Color, Thickness);
    SetupStroke(Flags, Thickness, Stroke, Trunc(PathLength), Width, True);
    Context.DrawPath(Center, Flags);
    Exit;
  end;
  Contours := ContoursOf(Center);
  for I := 0 to High(Contours) do
    for J := 0 to High(Contours[I]) do
      DrawStraightSide(Contours[I][J], Color, Thickness, Stroke);
end;

{ two lines with the same gap in between }
procedure TOutlinePainter.DrawDouble;
var
  Third: LongInt;
  Inner, Outer: TSkPath;
  InnerRadii, OuterRadii: TCornerRadii;
begin
  { a third, rounded }
  Third := Trunc(Width / Double(3) + 0.5);
  Inner := ShrinkRightAnglePath(OuterPath, Width - Third);
  Outer := ShrinkRightAnglePath(OuterPath, Third);
  if IsRounded then
  begin
    { what is convex for one edge is concave for the other }
    InnerRadii := RadiiAt(Third);
    OuterRadii := RadiiAt(Width - Third);
    Inner := RoundCorners(Inner, InnerRadii, OuterRadii);
    Outer := RoundCorners(Outer, OuterRadii, InnerRadii);
  end;
  { the inner line is all that is within it, as the clip has cut out the middle }
  Context.FillPath(Inner, Color);
  { the outer one is all except the rest }
  Context.ClipPath(AllBut(Outer), True);
  Context.FillRect(ToRectF(OuterPath.Bounds), Color);
end;

{ any outline that is not a single rectangle }
procedure TOutlinePainter.Paint(const Rects: TPixelRects);
var
  Outer, Inner: TSkPath;
  InnerRadii, OuterRadii: TCornerRadii;
  UsesLayer: Boolean;
begin
  { too thin for two lines }
  if (Width <= 2) and (Line = kDoubleBorder) then
    Line := kSolidBorder
  { too thin for two halves: one line with the colour between both }
  else if (Width = 1) and (Line in [kRidgeBorder, kGrooveBorder]) then
  begin
    Line := kSolidBorder;
    Color := TColor.FromColorMix(TColorSpace.kSRGB, Default(TColorHueMethod), Color, Color.Dark, 0.5, 1);
  end;
  OuterPath := RightAnglePath(Rects, Offset, Width);
  if OuterPath.IsEmpty then
    Exit;
  { sides that overlap at the corners must not get darker there }
  UsesLayer := not Color.IsOpaque and not (Line in [kSolidBorder, kDoubleBorder]);
  if UsesLayer then
  begin
    Context.BeginLayer(Color.Alpha);
    Color := Color.MakeOpaque;
  end;
  Outer := OuterPath;
  Inner := ShrinkRightAnglePath(OuterPath, Width);
  if IsRounded then
  begin
    { the inner edge is as the border of the box, the outer one is further out }
    InnerRadii := RadiiAt(0);
    OuterRadii := RadiiAt(Width);
    Outer := RoundCorners(Outer, OuterRadii, InnerRadii);
    Inner := RoundCorners(Inner, InnerRadii, OuterRadii);
  end;
  Context.Save;
  { the shape comes from the clips, so the drawing itself can be rough }
  Context.ClipPath(Outer, True);
  Context.ClipPath(AllBut(Inner), True);
  case Line of
    kSolidBorder: Context.FillRect(ToRectF(Outer.Bounds), Color);
    kDoubleBorder: DrawDouble;
    kDottedBorder, kDashedBorder: DrawDottedOrDashed;
    kGrooveBorder, kRidgeBorder: DrawGrooveOrRidge;
    kInsetBorder, kOutsetBorder: DrawInsetOrOutset(CenterPath, Line = kInsetBorder);
  end;
  if UsesLayer then
    Context.EndLayer;
  Context.Restore;
end;

{ --- focus rings }

{ as round as the box, or what is in it, looks }
function FocusRingRadii(Style: TComputedStyle; const BorderRect: TPhysicalRect): TCornerRadii;
var
  Part: TNativeThemePart;
  Radius: Single;
  Corner: TSizeF;
begin
  Radius := FocusRingWidth(Style);
  { the page has said how round it is }
  if HasBorderRadius(Style) and (Style.HasAuthorBorderRadius
    or (Style.EffectiveAppearance = TAppearance.kBaseSelect)) then
  begin
    Result := RadiiOf(Style, BorderRect, OffsetOf(Style));
    Result.SetMinimumRadius(Radius);
    Exit;
  end;
  { what the system draws has its own corners }
  if not Style.HasAuthorBorder then
  begin
    { stands for none of them }
    Part := kProgressBarPart;
    case Style.EffectiveAppearance of
      TAppearance.kCheckbox: Part := kCheckboxPart;
      TAppearance.kRadio: Part := kRadioPart;
      TAppearance.kPushButton, TAppearance.kSquareButton, TAppearance.kButton: Part := kPushButtonPart;
      TAppearance.kTextField, TAppearance.kTextArea, TAppearance.kSearchField: Part := kTextFieldPart;
    end;
    if Part <> kProgressBarPart then
      Radius := AdjustBorderRadiusByZoom(Part, BorderRadiusOf(Part, BorderRect.Width.ToFloat,
        BorderRect.Height.ToFloat), Style.EffectiveZoom);
  end;
  Corner := TSizeF.Create(Radius, Radius);
  Result := TCornerRadii.Create(Corner, Corner, Corner, Corner);
end;

{ Radii: of the ring if there is only one rectangle }
procedure PaintFocusRing(Context: TPaintRecorder; const Rects: TPixelRects; Style: TComputedStyle;
  const Radii: TCornerRadii);
var
  Ring, InnerRing: Single;

  { one of the two lines }
  procedure Draw(Offset: LongInt; const Color: TColor);
  var
    Path: TSkPath;
    R: TSkRect;
    Flags: TPaintFlags;
    IsUniform: Boolean;
  begin
    { around all rectangles }
    Path := RightAnglePath(Rects, Offset, 0);
    if Path.IsEmpty then
      Exit;
    Flags := MakeStrokeFlags(Color, Ring);
    { one rectangle can be drawn as such, which is faster }
    if Path.IsRect(R) then
    begin
      Context.DrawRRect(TFloatRoundedRect.Create(ToRectF(R), Radii).ToSkRRect, Flags);
      Exit;
    end;
    IsUniform := (Radii.TopLeft.Width = Radii.TopLeft.Height) and (Radii.TopLeft = Radii.TopRight)
      and (Radii.TopLeft = Radii.BottomLeft) and (Radii.TopLeft = Radii.BottomRight);
    { a path can be rounded as a whole only if all corners are the same }
    if IsUniform then
      Path := SkRoundCorners(Path, Radii.TopLeft.Width)
    else
      Path := RoundCorners(Path, Radii, Radii);
    Context.DrawPath(Path, Flags);
  end;

var
  Inner, Outer: TColor;
begin
  Inner := ResolveColor(Style.OutlineColor, Style.CurrentColor);
  { white outside, and the colour of the outline inside }
  Outer := TColor.FromRGB(255, 255, 255);
  { on a dark page it is the other way round }
  if Style.DarkColorScheme then
  begin
    Inner := Outer;
    Outer := TColor.FromRGB(16, 16, 16);
  end;
  { one third for the inner line, two for the outer }
  InnerRing := FocusRingWidth(Style) / Single(3);
  Ring := InnerRing * 2;
  { the outer one first, and the inner one half over it }
  Draw(FocusRingOffset(Style) + Ceil(InnerRing), Outer);
  Draw(FocusRingOffset(Style), Inner);
end;

procedure PaintOutline(Context: TPaintRecorder; const Rects: TOutlineRects; Style: TComputedStyle);
var
  Pixels: TPixelRects;
  All: TRect;
  Outsets: TOutsets;
  Painter: TOutlinePainter;
begin
  Pixels := PixelRectsOf(Rects, Style);
  if Pixels = nil then
    Exit;
  { a focus ring does not look at outline-style }
  if Style.OutlineStyleIsAuto then
  begin
    PaintFocusRing(Context, Pixels, Style, FocusRingRadii(Style, Rects[0]));
    Exit;
  end;
  All := UnionOf(Pixels);
  { the others are all within the first one, so it is an ordinary box }
  if All = Pixels[0] then
  begin
    Outsets := OutsetsOf(All, OffsetOf(Style));
    PaintBoxOutline(Context, Rects[0], Style, WidthOf(Style), TPhysicalBoxStrut.Create(LayoutUnit(Outsets.Top),
      LayoutUnit(Outsets.Right), LayoutUnit(Outsets.Bottom), LayoutUnit(Outsets.Left)));
    Exit;
  end;
  Painter.Context := Context;
  Painter.Style := Style;
  Painter.BorderRect := Rects[0];
  Painter.Line := BorderStyleOf(Style.OutlineStyle);
  Painter.Offset := OffsetOf(Style);
  Painter.Width := WidthOf(Style);
  Painter.Color := ResolveColor(Style.OutlineColor, Style.CurrentColor);
  Painter.IsRounded := HasBorderRadius(Style);
  Painter.Paint(Pixels);
end;

end.
