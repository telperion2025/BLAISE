{ skia.dash - lines with gaps. After include/effects/SkDashPathEffect.h, src/utils/SkDashPath.cpp
  and src/effects/SkDashPathEffect.cpp of the Skia that is in Chromium 150. Copyright 2006 The
  Android Open Source Project; 2014 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt. }
unit skia.dash;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses base.content_hash, skia.rect, skia.matrix, skia.geometry, skia.path, skia.path_measure, skia.scan_hair,
  skia.stroke;

type
  { dashes that are all alike, along an axis: where the middle of each is }
  TSkDashPoints = record
    Points: TSkPointArray;
    { half of what a dash measures each way }
    Size: TSkVector;
    { a first and a last one that are shorter; empty when there is none }
    First, Last: TSkPath;
  end;

  PSkDash = ^TSkDash;
  TSkDash = record
  private
    { the lengths of dashes and gaps in turn }
    FIntervals: array of Single;
    { where in them the line begins }
    FPhase, FInitialLength, FIntervalLength: Single;
    FInitialIndex: LongInt;
    { a very long line is cut, as most of its dashes would not be seen }
    function CullPath(const Src: TSkPath; const Rec: TSkStrokeRec; Cull: PSkRect;
      var Dst: TSkPathBuilder): Boolean;
    { the corner where a dashed rectangle begins and ends }
    procedure CloseCulledRect(const Src: TSkPath; ResScale: Single; var Dst: TSkPathBuilder);
  public
    { lengths of dashes and gaps in turn, and how far into them the line starts. False when there
      are no such dashes, and then the line has no gaps }
    function Init(const Intervals: array of Single; Phase: Single): Boolean;
    function IsNone: Boolean;
    procedure AddTo(var Hash: TContentHash);
    function IntervalCount: LongInt; inline;
    { False, and Dst is empty, when Src is to stay as it is. Where the dashes are outlines
      already, Rec becomes one that fills }
    function FilterPath(var Dst: TSkPathBuilder; const Src: TSkPath; var Rec: TSkStrokeRec;
      Cull: PSkRect): Boolean;
    function AsPoints(out Dst: TSkDashPoints; const Src: TSkPath; const Rec: TSkStrokeRec;
      const M: TSkMatrix; const Cull: TSkRect): Boolean;
  end;

implementation

uses blink.math_functions;

const
  { more would take very long and look no different }
  kMaxDashCount: Single = 1000000;

function Remainder(A, B: Single): Single; inline;
begin
  Result := Fmod(Double(A), Double(B));
end;

procedure OutsetForStroke(var R: TSkRect; const Rec: TSkStrokeRec);
var
  Radius: Single;
begin
  { how far a line reaches beyond its points }
  Radius := Rec.Width * Single(0.5);
  if Radius = 0 then
    Radius := 1;
  { pointed corners reach further }
  if Rec.Join = kSkMiterJoin then
    { by at most this much }
    Radius := Radius * Rec.MiterLimit;
  R.Outset(Radius, Radius);
end;

{ for lines that go the other way }
procedure SwapSingles(var A, B: Single);
var
  Kept: Single;
begin
  Kept := A;
  A := B;
  B := Kept;
end;

{ a line without length still gets its caps }
procedure AdjustZeroLength(var A, B: TSkPoint);
begin
  { just long enough to have a direction }
  B.X := B.X + SkMax(1.001, B.X) * kSkScalarNearlyZero;
end;

{ cuts a line along an axis to what can be seen, by whole rounds of dashes }
function ClipLine(var A, B: TSkPoint; const Bounds: TSkRect; IntervalLength, PriorPhase: Single): Boolean;
var
  Along: TSkVector;
  Vertical, Swapped: Boolean;
  Least, Most, Near, Far: Single;
begin
  { anything that is not along an axis stays whole }
  Along := B - A;
  if (Along.X <> 0) and (Along.Y <> 0) then
    Exit(False);
  { which of the two axes it goes along }
  Vertical := Along.Y <> 0;
  if Vertical then
  begin
    Least := A.Y;
    Most := B.Y;
    Near := Bounds.Top;
    Far := Bounds.Bottom;
  end
  else
  begin
    Least := A.X;
    Most := B.X;
    Near := Bounds.Left;
    Far := Bounds.Right;
  end;
  { in rising order, and turned back at the end }
  Swapped := Most < Least;
  if Swapped then
    SwapSingles(Least, Most);
  { nothing of it can be seen }
  if (Most < Near) or (Least > Far) then
    Exit(False);
  { cutting whole rounds leaves the dashes in the same places }
  if Least < Near then
  begin
    Least := Near - Remainder(Near - Least, IntervalLength);
    if not Swapped then
      Least := Least - PriorPhase;
  end;
  if Most > Far then
  begin
    Most := Far + Remainder(Most - Far, IntervalLength);
    if Swapped then
      Most := Most + PriorPhase;
  end;
  { back in the order in which they were }
  if Swapped then
    SwapSingles(Least, Most);
  if Vertical then
  begin
    A.Y := Least;
    B.Y := Most;
  end
  else
  begin
    A.X := Least;
    B.X := Most;
  end;
  { a line without length would not be drawn at all }
  if Least = Most then
    AdjustZeroLength(A, B);
  Result := True;
end;

function TSkDash.Init(const Intervals: array of Single; Phase: Single): Boolean;
var
  I: LongInt;
  Sum, Gap: Single;
begin
  FIntervals := nil;
  { always a dash and a gap }
  if (Length(Intervals) < 2) or Odd(Length(Intervals)) then
    Exit(False);
  Sum := 0;
  for I := 0 to High(Intervals) do
  begin
    if Intervals[I] < 0 then
      Exit(False);
    Sum := Sum + Intervals[I];
  end;
  { all lengths 0 make no dashes }
  if not (Sum > 0) or not SkIsFinite(Phase, Sum) then
    Exit(False);
  SetLength(FIntervals, Length(Intervals));
  Move(Intervals[0], FIntervals[0], Length(Intervals) * SizeOf(Single));
  FIntervalLength := Sum;
  { a start before the first dash is one from the end of a round }
  if Phase < 0 then
  begin
    Phase := -Phase;
    if Phase > Sum then
      Phase := Remainder(Phase, Sum);
    Phase := Sum - Phase;
    if Phase = Sum then
      Phase := 0;
  end
  else if Phase >= Sum then
    Phase := Remainder(Phase, Sum);
  { how much of which dash or gap comes first }
  FPhase := Phase;
  { rounding may leave more than there is: then it is the first }
  FInitialIndex := 0;
  FInitialLength := Intervals[0];
  { how much is left of the dash that the line begins in }
  for I := 0 to High(Intervals) do
  begin
    Gap := Intervals[I];
    if (Phase > Gap) or ((Phase = Gap) and (Gap <> 0)) then
      Phase := Phase - Gap
    else
    begin
      FInitialIndex := I;
      FInitialLength := Gap - Phase;
      Break;
    end;
  end;
  Result := True;
end;

{ the number of lengths }
function TSkDash.IntervalCount: LongInt;
begin
  Result := Length(FIntervals);
end;

{ a line without dashes }
function TSkDash.IsNone: Boolean;
begin
  Result := FIntervals = nil;
end;

{ False: the whole path is dashed }
function TSkDash.CullPath(const Src: TSkPath; const Rec: TSkStrokeRec; Cull: PSkRect;
  var Dst: TSkPathBuilder): Boolean;
var
  A, B, Along, Last: TSkPoint;
  Bounds, Unused: TSkRect;
  Iter: TSkPathIter;
  Sum: Double;

  { cuts one line }
  procedure AddLine(const P0, P1: TSkPoint);
  begin
    A := P0;
    B := P1;
    Along := P1 - P0;
    { how far the dashes are at this side, from all sides before }
    if ClipLine(A, B, Bounds, FIntervalLength, Fmod(Sum, FIntervalLength)) then
    begin
      { only a new contour if there is a gap }
      if not Dst.LastPoint(Last) or (Last <> A) then
        Dst.MoveTo(A);
      Dst.LineTo(B);
    end;
    Sum := Sum + Abs(Single(Along.X + Along.Y));
  end;

begin
  Result := False;
  { without a clip only a line that has no length needs something }
  if Cull = nil then
  begin
    if not Src.IsLine(A, B) or (A <> B) then
      Exit;
    AdjustZeroLength(A, B);
    Dst.MoveTo(A);
    Dst.LineTo(B);
    Exit(True);
  end;
  { thick lines are seen even if their middle is not }
  Bounds := Cull^;
  OutsetForStroke(Bounds, Rec);
  if Src.IsLine(A, B) then
  begin
    if not ClipLine(A, B, Bounds, FIntervalLength, 0) then
      Exit;
    Dst.MoveTo(A);
    Dst.LineTo(B);
    Exit(True);
  end;
  { of all other shapes only rectangles are cut }
  if not Src.IsRect(Unused) then
    Exit;
  Iter := Src.Iter;
  { the first verb only moves to the corner }
  Iter.Next;
  Sum := 0;
  while Iter.Next and (Iter.Verb = kSkLine) do
    AddLine(Iter.Points[0], Iter.Points[1]);
  { the fourth side may be the one that closes it }
  if (Iter.Verb = kSkClose) and (Iter.Points[0] <> Iter.Points[1]) then
    AddLine(Iter.Points[0], Iter.Points[1]);
  Result := not Dst.IsEmpty;
end;

{ a rectangle that was cut up has no corner any more where it started: if a dash runs through
  there, it gets one }
procedure TSkDash.CloseCulledRect(const Src: TSkPath; ResScale: Single; var Dst: TSkPathBuilder);
var
  Measure: TSkPathMeasure;
  EndPhase: Single;
  Index, Last, Next: LongInt;
  Corner, V: TSkPoint;
begin
  Measure.Init(Src, False, ResScale);
  { in which dash or gap the way around ends }
  EndPhase := Remainder(Measure.Length + FPhase, FIntervalLength);
  Index := 0;
  { through the lengths until the end is reached }
  while EndPhase > FIntervals[Index] do
  begin
    EndPhase := EndPhase - FIntervals[Index];
    Inc(Index);
    if Index = Length(FIntervals) then
    begin
      EndPhase := 0;
      Break;
    end;
  end;
  { it ends in a gap }
  if Odd(Index) = (EndPhase > 0) then
    Exit;
  Corner := Src.Points[0];
  Last := High(Src.Points);
  { the nearest points that are not the corner itself }
  while Corner = Src.Points[Last] do
    Dec(Last);
  Next := 1;
  while Corner = Src.Points[Next] do
    Inc(Next);
  { a tiny piece on either side is enough to draw the corner }
  V := (Corner - Src.Points[Last]) * kSkScalarNearlyZero;
  Dst.MoveTo(Corner - V);
  Dst.LineTo(Corner);
  V := (Corner - Src.Points[Next]) * kSkScalarNearlyZero;
  Dst.LineTo(Corner - V);
end;

{ makes each dash a piece of the path }
function TSkDash.FilterPath(var Dst: TSkPathBuilder; const Src: TSkPath; var Rec: TSkStrokeRec;
  Cull: PSkRect): Boolean;
var
  Culled: TSkPathBuilder;
  Path: TSkPath;
  Unused: TSkRect;
  Measure: TSkPathMeasure;
  A, B, Tangent, Normal: TSkPoint;
  LineLength, DashCount: Single;
  Special, SkipFirst, Added: Boolean;
  Count, Index: LongInt;
  Distance, DashLength: Double;

  { the outline of a dash of a straight line }
  procedure AddOutline(D0, D1: Single);
  var
    P: array[0..3] of TSkPoint;
    P0, P1: TSkPoint;
  begin
    { the last one ends with the line }
    if D1 > LineLength then
      D1 := LineLength;
    P0 := A + Tangent * D0;
    P1 := A + Tangent * D1;
    { a rectangle with four corners, two on each side }
    P[0] := P0 + Normal;
    P[1] := P1 + Normal;
    P[2] := P1 - Normal;
    P[3] := P0 - Normal;
    Dst.AddPolygon(@P[0], 4, False);
  end;

begin
  Dst.Reset;
  if Src.Points = nil then
    Exit(True);
  { what is filled has no line to cut }
  if Rec.IsFill or Rec.StrokeAndFill then
    Exit(False);
  Count := Length(FIntervals);
  DashCount := 0;
  Path := Src;
  { a long line is cut to what is seen before it gets dashes }
  if CullPath(Src, Rec, Cull, Culled) then
  begin
    if Src.IsRect(Unused) and Src.IsLastContourClosed and not Odd(FInitialIndex) then
      CloseCulledRect(Src, Rec.ResScale, Culled);
    Path := Culled.Detach;
  end;
  Special := False;
  Measure.Init(Path, False, Rec.ResScale);
  { dashes of a straight line are simple rectangles }
  if not Rec.IsHairline and (Rec.Cap = kSkButtCap) and Path.IsLine(A, B) then
  begin
    LineLength := SkDistance(A, B);
    Tangent := B - A;
    if not Tangent.IsZero then
    begin
      Tangent := Tangent * Single(Single(1) / LineLength);
      if Tangent.IsFinite and
        not SkIsNaN(LineLength * Single(Count shr 1) / FIntervalLength) then
      begin
        { half as wide as the line, across it }
        Normal := Tangent.RotatedCCW * Single(Rec.Width * Single(0.5));
        Rec.SetFill;
        Special := True;
      end;
    end;
  end;
  { each contour begins with the dashes from the start }
  repeat
    { in a closed one the first dash is put on at the end }
    SkipFirst := Measure.IsClosed;
    Added := False;
    Index := FInitialIndex;
    DashCount := DashCount + Measure.Length * Single(Count shr 1) / FIntervalLength;
    { so many that it would take too long }
    if DashCount > kMaxDashCount then
    begin
      Dst.Reset;
      Exit(False);
    end;
    Distance := 0;
    DashLength := FInitialLength;
    while Distance < Measure.Length do
    begin
      Added := False;
      { only the even ones are dashes, the odd ones are gaps }
      if not Odd(Index) and not SkipFirst then
      begin
        Added := True;
        { a rectangle or a piece of the path }
        if Special then
          AddOutline(Distance, Distance + DashLength)
        else
          Measure.Segment(Distance, Distance + DashLength, Dst, True);
      end;
      { the next dash or gap, and from the last one back to the first }
      Distance := Distance + DashLength;
      SkipFirst := False;
      Inc(Index);
      if Index = Count then
        Index := 0;
      DashLength := FIntervals[Index];
    end;
    { round the corner, together with the first }
    if Measure.IsClosed and not Odd(FInitialIndex) and (FInitialLength >= 0) then
      Measure.Segment(0, FInitialLength, Dst, not Added);
  until not Measure.NextContour;
  Result := True;
end;

{ many short dashes are faster to draw as small rectangles }
function TSkDash.AsPoints(out Dst: TSkDashPoints; const Src: TSkPath; const Rec: TSkStrokeRec;
  const M: TSkMatrix; const Cull: TSkRect): Boolean;
var
  A, B, Tangent, P: TSkPoint;
  Bounds: TSkRect;
  Inverse: TSkMatrix;
  LineLength, FirstLength, Left, Rounds, Distance, Dash, Rest: Single;
  Middle, Count, Index, I: LongInt;
  Horizontal, PartialLast: Boolean;

  { to what can be seen, by whole rounds of dashes }
  procedure CullAxis(var From, Till: Single; Near, Far: Single; out Done: Boolean);
  var
    Least, Most: Single;
  begin
    { the same as ClipLine, but one that is missed counts as not done }
    Least := SkMin(From, Till);
    Most := SkMax(From, Till);
    Done := not ((Most <= Near) or (Least >= Far));
    if not Done then
      Exit;
    if Least < Near then
      Least := Near - Remainder(Near - Least, FIntervalLength);
    if Most > Far then
      Most := Far + Remainder(Most - Far, FIntervalLength);
    { back in the direction of the line }
    if Till < From then
    begin
      From := Most;
      Till := Least;
    end
    else
    begin
      From := Least;
      Till := Most;
    end;
  end;

  { one that begins or ends within a dash }
  function ShortDash(const Center: TSkPoint; Size: Single): TSkPath;
  var
    HalfWidth, HalfHeight: Single;
  begin
    { as long as Size and as thick as the line }
    if Horizontal then
    begin
      HalfWidth := Size * Single(0.5);
      HalfHeight := Rec.Width * Single(0.5);
    end
    else
    begin
      HalfWidth := Rec.Width * Single(0.5);
      HalfHeight := Size * Single(0.5);
    end;
    Result := TSkPath.MakeRect(TSkRect.MakeLTRB(Center.X - HalfWidth, Center.Y - HalfHeight,
      Center.X + HalfWidth, Center.Y + HalfHeight));
  end;

begin
  Result := False;
  Dst := Default(TSkDashPoints);
  { a hairline goes the usual way }
  if Rec.Width <= 0 then
    Exit;
  { only for one dash and one gap of the same whole length }
  if (Length(FIntervals) <> 2) or not SkNearlyEqual(FIntervals[0], FIntervals[1]) or
    (FIntervals[0] <> SkFloor(FIntervals[0])) or (FIntervals[1] <> SkFloor(FIntervals[1])) then
    Exit;
  if not Src.IsLine(A, B) or (Rec.Cap <> kSkButtCap) or not M.RectStaysRect then
    Exit;
  { along one axis, and not both or none }
  Horizontal := A.X <> B.X;
  if Horizontal = (A.Y <> B.Y) then
    Exit;
  Bounds := Cull;
  OutsetForStroke(Bounds, Rec);
  { the clip is known in pixels, and the line is not }
  if not M.Invert(Inverse) then
    Exit;
  Bounds := Inverse.MapRect(Bounds);
  if Horizontal then
    CullAxis(A.X, B.X, Bounds.Left, Bounds.Right, Result)
  else
    CullAxis(A.Y, B.Y, Bounds.Top, Bounds.Bottom, Result);
  if not Result then
    Exit;
  Result := False;
  LineLength := SkDistance(B, A);
  Tangent := B - A;
  { it has no direction }
  if Tangent.IsZero then
    Exit;
  Tangent := Tangent * Single(Single(1) / LineLength);
  Dash := FIntervals[0];
  { half the width and half the height of each }
  if Horizontal then
    Dst.Size.SetXY(Dash * Single(0.5), Rec.Width * Single(0.5))
  else
    Dst.Size.SetXY(Rec.Width * Single(0.5), Dash * Single(0.5));
  { first how many there are, to know the size of the array }
  FirstLength := SkMin(LineLength, FInitialLength);
  Count := 0;
  Left := LineLength;
  if (FirstLength > 0) or (FInitialIndex = 0) then
    { it starts within a dash }
    if FInitialIndex = 0 then
    begin
      if FirstLength > 0 then
      begin
        { a whole one counts like all others }
        if FirstLength >= Dash then
          Inc(Count);
        Left := Left - FirstLength;
      end;
      Left := SkMax(Left - FIntervals[1], 0);
    end
    else
      { or within a gap }
      Left := Left - FirstLength;
  Rounds := Left / FIntervalLength;
  if not SkIsFinite(Rounds) or (Rounds > kMaxDashCount) then
    Exit;
  Middle := SkFloorToInt(Rounds);
  Left := Left - Single(Middle) * FIntervalLength;
  PartialLast := False;
  { a rest shorter than a dash is drawn by itself }
  if Left > 0 then
    if Left < Dash then
      PartialLast := True
    else
      Inc(Middle);
  SetLength(Dst.Points, Count + Middle);
  { the same again, but now the places are written down }
  Distance := 0;
  Index := 0;
  if (FirstLength > 0) or (FInitialIndex = 0) then
    if FInitialIndex = 0 then
    begin
      if FirstLength > 0 then
      begin
        { a dash is given by its middle }
        P := A + Tangent * Single(FirstLength * Single(0.5));
        if FirstLength < Dash then
          Dst.First := ShortDash(P, FirstLength)
        else
        begin
          Dst.Points[Index] := P;
          Inc(Index);
        end;
        Distance := Distance + FirstLength;
      end;
      Distance := Distance + FIntervals[1];
    end
    else
      Distance := Distance + FirstLength;
  if Middle <> 0 then
  begin
    { from the start of a dash to its middle and later back }
    Distance := Distance + Dash * Single(0.5);
    { all whole dashes have the same distance }
    for I := 1 to Middle do
    begin
      Dst.Points[Index] := A + Tangent * Distance;
      Inc(Index);
      Distance := Distance + FIntervalLength;
    end;
    Distance := Distance - Dash * Single(0.5);
  end;
  { the end of the line may cut one }
  if PartialLast then
  begin
    Rest := LineLength - Distance;
    Dst.Last := ShortDash(A + Tangent * Single(Distance + Rest * Single(0.5)), Rest);
  end;
  Result := True;
end;

procedure TSkDash.AddTo(var Hash: TContentHash);
begin
  Hash.AddBytes(Pointer(FIntervals), Length(FIntervals) * SizeOf(Single));
  if FIntervals <> nil then Hash.AddSingle(FPhase);
end;

end.
