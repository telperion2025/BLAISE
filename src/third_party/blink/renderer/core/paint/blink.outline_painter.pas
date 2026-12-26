{ blink.outline_painter - outlines around one or several rectangles, and the ring around what has the focus. After
  Chromium 150's core/paint/outline_painter.cc, core/paint/fragment_painter.cc and
  platform/graphics/platform_focus_ring.cc. Copyright The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.
  What is different here: corner-shape and border-shape are not taken into account. }
unit blink.outline_painter;

{$mode delphi}{$H+}{$excessprecision off}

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

function WidthOf(Style: TComputedStyle): LongInt;
begin
  Result := LayoutUnit(Style.OutlineWidth).ToInt;
end;

function OffsetOf(Style: TComputedStyle): LongInt;
begin
  Result := LayoutUnit(Style.OutlineOffset).ToInt;
end;

{ --- the ring around what has the focus: two lines, so that it is seen on every background }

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
  Result := OffsetOf(Style);
  Inside := AdjustBorderWidthByZoom(1, Style.EffectiveZoom);
  Borders := Style.UsedBorderWidths;
  if (Borders.Top.ToFloat >= Inside) and (Borders.Right.ToFloat >= Inside) and (Borders.Bottom.ToFloat >= Inside)
    and (Borders.Left.ToFloat >= Inside) then
    Result := Trunc(Result - Inside);
end;

function OutlineExtent(Style: TComputedStyle): LongInt;
begin
  if not Style.HasOutline then
    Result := 0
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

function TLine.IsUpright: Boolean;
begin
  Result := First.X = Last.X;
end;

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
  Result := SkBoundaryPath(Larger);
end;

function ContoursOf(const Path: TSkPath): TContours;
var
  Iter: TSkPathIter;
  Lines: TContour;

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
  Result := nil;
  Lines := nil;
  Iter := Path.Iter;
  while Iter.Next do
    case Iter.Verb of
      kSkLine: Add(Iter.Points[0], Iter.Points[1]);
      kSkClose:
        begin
          if (Iter.Points[0].X <> Iter.Points[1].X) or (Iter.Points[0].Y <> Iter.Points[1].Y) then
            Add(Iter.Points[0], Iter.Points[1]);
          if Length(Lines) >= 4 then
          begin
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
  if A.X = B.X then
  begin
    if A.Y < B.Y then
      X := -Inset;
    if B.X >= C.X then
      Y := -Inset;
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
    if Corner1 + Corner2 > Room then
    begin
      Scale := Room / Single(Corner1 + Corner2);
      Corner1 := Floor(Corner1 * Scale);
      Corner2 := Floor(Corner2 * Scale);
    end;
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
  Corner1 := RadiusAt(Convex, Concave, Previous, Line.First, Line.Last);
  Corner2 := RadiusAt(Convex, Concave, Line.First, Line.Last, Next);
  if Line.IsUpright then
    Shorten(Result.First.Y, Result.Last.Y, Corner1.Height, Corner2.Height)
  else
    Shorten(Result.First.X, Result.Last.X, Corner1.Width, Corner2.Width);
end;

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
    Lines := Contours[I];
    SetLength(Straight, Length(Lines));
    for J := 0 to High(Lines) do
      Straight[J] := StraightPartOf(Lines[J], Convex, Concave, Before(Lines, J).First, After(Lines, J).Last);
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
    FIter: TSkPathIter;
    FReach: LongInt;
    FIsNewContour: Boolean;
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
  if P.X = Other.X then
  begin
    if P.Y < Other.Y then
      Reach := -Reach;
    P.Y := P.Y + Reach;
  end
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

function TRoundedSides.SideBetween(const A, B: TCornerPoints): TSkPath;
var
  Side: TSkPathBuilder;
  First, Last: TSkPoint;
begin
  First := A[2];
  Last := B[0];
  if A[0] = First then
  begin
    ExtendAt(First, B[1], FReach);
    Side.MoveTo(First);
  end
  else
  begin
    First := A[0];
    ExtendAt(First, A[1], FReach);
    Side.MoveTo(First);
    Side.LineTo(A[0]);
    Side.ConicTo(A[1], A[2], kCornerWeight);
  end;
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

function TOutlinePainter.CenterPath(PrefersOuterHalf: Boolean): TSkPath;
var
  FromInside: LongInt;
begin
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
  P[0] := TSkPoint.Make(Side.First.X + First * (Side.First.Y - Bounds.Top), Bounds.Top);
  P[1] := TSkPoint.Make(Side.Last.X + Last * (Side.Last.Y - Bounds.Top), Bounds.Top);
  P[2] := TSkPoint.Make(Side.Last.X - Last * (Bounds.Bottom - Side.Last.Y), Bounds.Bottom);
  P[3] := TSkPoint.Make(Side.First.X - First * (Bounds.Bottom - Side.First.Y), Bounds.Bottom);
  Result := TSkPath.MakePolygon(@P[0], 4, True);
  if (First <> Last) and Side.IsUpright then
    Result.FillType := kSkInverseWinding;
end;

procedure TOutlinePainter.DrawStraightSide(Side: TLine; const AColor: TColor; Thickness: Single;
  Stroke: TStrokeStyle);
var
  P: TSkPoint;
  Reach: LongInt;
begin
  if (Side.First.X > Side.Last.X) or (Side.First.Y > Side.Last.Y) then
  begin
    P := Side.First;
    Side.First := Side.Last;
    Side.Last := P;
  end;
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
  Thickness := Width;
  if Odd(Width) then
    Thickness := Width + 2;
  if IsRounded then
  begin
    Rounded.Init(Center, (Width + 1) div 2);
    Contours := ContoursOf(OuterPath);
  end
  else
    Contours := ContoursOf(Center);
  for I := 0 to High(Contours) do
  begin
    Lines := Contours[I];
    for J := 0 to High(Lines) do
    begin
      if IsRounded then
        Side := Rounded.Next;
      if ((Lines[J].First.X < Lines[J].Last.X) or (Lines[J].First.Y > Lines[J].Last.Y)) <> TopAndLeft then
        Continue;
      Context.Save;
      Context.ClipPath(MiterClipPath(Before(Lines, J).First, Lines[J], After(Lines, J).Last), False);
      if IsRounded then
        Context.DrawPath(Side, MakeStrokeFlags(AColor, Thickness))
      else
        DrawStraightSide(Lines[J], AColor, Thickness, kSolidStroke);
      Context.Restore;
    end;
  end;
end;

procedure TOutlinePainter.DrawInsetOrOutset(const Center: TSkPath; IsInset: Boolean);
begin
  DrawSides(Center, not IsInset, Color);
  DrawSides(Center, IsInset, Color.Dark);
end;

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

procedure TOutlinePainter.DrawDouble;
var
  Third: LongInt;
  Inner, Outer: TSkPath;
  InnerRadii, OuterRadii: TCornerRadii;
begin
  Third := Trunc(Width / Double(3) + 0.5);
  Inner := ShrinkRightAnglePath(OuterPath, Width - Third);
  Outer := ShrinkRightAnglePath(OuterPath, Third);
  if IsRounded then
  begin
    InnerRadii := RadiiAt(Third);
    OuterRadii := RadiiAt(Width - Third);
    Inner := RoundCorners(Inner, InnerRadii, OuterRadii);
    Outer := RoundCorners(Outer, OuterRadii, InnerRadii);
  end;
  Context.FillPath(Inner, Color);
  Context.ClipPath(AllBut(Outer), True);
  Context.FillRect(ToRectF(OuterPath.Bounds), Color);
end;

procedure TOutlinePainter.Paint(const Rects: TPixelRects);
var
  Outer, Inner: TSkPath;
  InnerRadii, OuterRadii: TCornerRadii;
  UsesLayer: Boolean;
begin
  if (Width <= 2) and (Line = kDoubleBorder) then
    Line := kSolidBorder
  else if (Width = 1) and (Line in [kRidgeBorder, kGrooveBorder]) then
  begin
    Line := kSolidBorder;
    Color := TColor.FromColorMix(TColorSpace.kSRGB, Default(TColorHueMethod), Color, Color.Dark, 0.5, 1);
  end;
  OuterPath := RightAnglePath(Rects, Offset, Width);
  if OuterPath.IsEmpty then
    Exit;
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
    InnerRadii := RadiiAt(0);
    OuterRadii := RadiiAt(Width);
    Outer := RoundCorners(Outer, OuterRadii, InnerRadii);
    Inner := RoundCorners(Inner, InnerRadii, OuterRadii);
  end;
  Context.Save;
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

function FocusRingRadii(Style: TComputedStyle; const BorderRect: TPhysicalRect): TCornerRadii;
var
  Part: TNativeThemePart;
  Radius: Single;
  Corner: TSizeF;
begin
  Radius := FocusRingWidth(Style);
  if HasBorderRadius(Style) and (Style.HasAuthorBorderRadius
    or (Style.EffectiveAppearance = TAppearance.kBaseSelect)) then
  begin
    Result := RadiiOf(Style, BorderRect, OffsetOf(Style));
    Result.SetMinimumRadius(Radius);
    Exit;
  end;
  if not Style.HasAuthorBorder then
  begin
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

procedure PaintFocusRing(Context: TPaintRecorder; const Rects: TPixelRects; Style: TComputedStyle;
  const Radii: TCornerRadii);
var
  Ring, InnerRing: Single;

  procedure Draw(Offset: LongInt; const Color: TColor);
  var
    Path: TSkPath;
    R: TSkRect;
    Flags: TPaintFlags;
    IsUniform: Boolean;
  begin
    Path := RightAnglePath(Rects, Offset, 0);
    if Path.IsEmpty then
      Exit;
    Flags := MakeStrokeFlags(Color, Ring);
    if Path.IsRect(R) then
    begin
      Context.DrawRRect(TFloatRoundedRect.Create(ToRectF(R), Radii).ToSkRRect, Flags);
      Exit;
    end;
    IsUniform := (Radii.TopLeft.Width = Radii.TopLeft.Height) and (Radii.TopLeft = Radii.TopRight)
      and (Radii.TopLeft = Radii.BottomLeft) and (Radii.TopLeft = Radii.BottomRight);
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
  Outer := TColor.FromRGB(255, 255, 255);
  if Style.DarkColorScheme then
  begin
    Inner := Outer;
    Outer := TColor.FromRGB(16, 16, 16);
  end;
  InnerRing := FocusRingWidth(Style) / Single(3);
  Ring := InnerRing * 2;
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
  if Style.OutlineStyleIsAuto then
  begin
    PaintFocusRing(Context, Pixels, Style, FocusRingRadii(Style, Rects[0]));
    Exit;
  end;
  All := UnionOf(Pixels);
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
