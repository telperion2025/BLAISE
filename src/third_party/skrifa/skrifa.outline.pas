{ skrifa.outline - the lines and curves of which the glyphs in a glyf table are
  made. After skrifa 0.42.1's src/outline/glyf/mod.rs and src/outline/path.rs
  and read-fonts 0.39.2's src/tables/glyf.rs and loca.rs, which Chromium 150
  has, and after src/ports/fontations/src/verbs_points_pen.rs of its Skia.
  Copyright 2022-2025 the Fontations project, Copyright 2023 Google LLC. Pascal
  version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/fontations.txt; BSD licence for the last, see licences/skia.txt.

  What is different here:
  - The instructions in the font that move points to whole pixels do not run. }
unit skrifa.outline;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses skrifa.font_data, skrifa.font;

type
  { as Skia counts them }
  TGlyphVerb = (kMoveTo, kLineTo, kQuadTo, kConicTo, kCubicTo, kClose);

  TGlyphPoint = record
    X, Y: Single;
  end;

  { y goes down }
  TGlyphPath = record
    Verbs: array of TGlyphVerb;
    Points: array of TGlyphPoint;
    VerbCount, PointCount: LongInt;
    IsStarted: Boolean;
    Current: TGlyphPoint;
    procedure GoTo_(const Point: TGlyphPoint);
    procedure Add(Verb: TGlyphVerb);
    procedure AddPoint(const Point: TGlyphPoint);
    { these take y going up }
    procedure MoveTo(X, Y: Single);
    procedure LineTo(X, Y: Single);
    procedure QuadTo(X1, Y1, X, Y: Single);
    procedure CubicTo(X1, Y1, X2, Y2, X, Y: Single);
    procedure Close;
  end;

{ Size is that of an em in pixels. False if the font has no such glyph, or it is broken. A glyph such as the space has
  an empty path }
function GlyphOutline(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Path: TGlyphPath): Boolean;
{ what the table glyf has for it: the number of contours, its smallest x and y, its largest x and y... Empty if there is
  no outline }
function GlyphData(Font: TSkrifaFont; Glyph: TGlyphID): TFontData;
{ by how much the settings of a variable font move where the glyph begins, and widen it: for fonts that have no table
  for that }
procedure GlyphSizeDeltas(Font: TSkrifaFont; Glyph: TGlyphID; out Bearing, Advance: LongInt);

implementation

uses skrifa.variations, skrifa.cff;

const
  { four points stand for the sizes of a glyph: its left and right side, its top
    and its bottom }
  kPhantomCount = 4;
  { how deep glyphs may be put together of others }
  kRecursionLimit = 32;
  { of the flags of a point }
  kOnCurve = 1;
  kXShort = 2;
  kYShort = 4;
  kRepeat = 8;
  kXSame = 16;
  kYSame = 32;
  { of those of a component }
  kArgsAreWords = 1;
  kArgsAreXY = 2;
  kHasScale = 8;
  kMoreComponents = 32;
  kHasXAndYScale = 64;
  kHasTwoByTwo = 128;
  kUseMyMetrics = 512;
  kScaledOffset = 2048;
  kUnscaledOffset = 4096;
  kMetricsRecursionLimit = 64;

type
  TOutlinePoint = record
    X, Y: TF26Dot6;
  end;

  TPhantoms = array[0..kPhantomCount - 1] of TOutlinePoint;

  { reads one glyph, with all the glyphs it is made of, into one list of
    points }
  TGlyfScaler = class
  private
    FFont: TSkrifaFont;
    FGlyf, FLoca: TFontData;
    FIsLong: Boolean;
    FScale: TF26Dot6;
    FPoints: array of TOutlinePoint;
    FOnCurve: array of Boolean;
    { the last point of each contour }
    FEnds: array of LongInt;
    FPointCount, FEndCount: LongInt;
    FPhantom: TPhantoms;
    procedure Reserve(Count: LongInt);
    function DataOf(Glyph: TGlyphID; out Data: TFontData): Boolean;
    procedure ScalePhantoms;
    function IsVaried: Boolean;
    function Load(Glyph: TGlyphID; Depth: LongInt): Boolean;
    function LoadSimple(Glyph: TGlyphID; const Data: TFontData; ContourCount: LongInt): Boolean;
    procedure ScaleVaried(Glyph: TGlyphID; First, ContourCount: LongInt);
    function LoadComposite(Glyph: TGlyphID; const Data: TFontData; Depth: LongInt): Boolean;
    procedure LoadEmpty(Glyph: TGlyphID);
    function ToPath(var Path: TGlyphPath): Boolean;
  public
    constructor Create(Font: TSkrifaFont; Size: Single);
  end;

{ TGlyphPath }

procedure TGlyphPath.Add(Verb: TGlyphVerb);
begin
  { the lists grow by more than is needed, so that this happens seldom }
  if VerbCount = Length(Verbs) then SetLength(Verbs, VerbCount * 2 + 16);
  Verbs[VerbCount] := Verb;
  Inc(VerbCount);
end;

procedure TGlyphPath.AddPoint(const Point: TGlyphPoint);
begin
  if PointCount = Length(Points) then SetLength(Points, PointCount * 2 + 32);
  Points[PointCount] := Point;
  Inc(PointCount);
end;

procedure TGlyphPath.GoTo_(const Point: TGlyphPoint);
begin
  { a contour is begun only when something is drawn in it }
  if not IsStarted then
  begin
    IsStarted := True;
    Add(kMoveTo);
    AddPoint(Current);
  end;
  Current := Point;
end;

procedure TGlyphPath.MoveTo(X, Y: Single);
begin
  { the contour before is closed }
  if IsStarted then
  begin
    Close;
    IsStarted := False;
  end;
  Current.X := X;
  Current.Y := -Y;
end;

procedure TGlyphPath.LineTo(X, Y: Single);
var Point: TGlyphPoint;
begin
  Point.X := X;
  Point.Y := -Y;
  { a line without length is left out, and so is a curve without any }
  if (Current.X = Point.X) and (Current.Y = Point.Y) then Exit;
  GoTo_(Point);
  Add(kLineTo);
  AddPoint(Point);
end;

procedure TGlyphPath.QuadTo(X1, Y1, X, Y: Single);
var Control, Point: TGlyphPoint;
begin
  Control.X := X1;
  Control.Y := -Y1;
  Point.X := X;
  Point.Y := -Y;
  if (Current.X = Point.X) and (Current.Y = Point.Y) and (Current.X = Control.X) and (Current.Y = Control.Y) then Exit;
  GoTo_(Point);
  Add(kQuadTo);
  AddPoint(Control);
  AddPoint(Point);
end;

procedure TGlyphPath.CubicTo(X1, Y1, X2, Y2, X, Y: Single);
var
  First, Second, Point: TGlyphPoint;

  function IsCurrent(const P: TGlyphPoint): Boolean;
  begin
    Result := (Current.X = P.X) and (Current.Y = P.Y);
  end;

begin
  First.X := X1;
  First.Y := -Y1;
  Second.X := X2;
  Second.Y := -Y2;
  Point.X := X;
  Point.Y := -Y;
  if IsCurrent(First) and IsCurrent(Second) and IsCurrent(Point) then Exit;
  GoTo_(Point);
  Add(kCubicTo);
  AddPoint(First);
  AddPoint(Second);
  AddPoint(Point);
end;

procedure TGlyphPath.Close;
begin
  { nothing is closed twice }
  if (VerbCount > 0) and (Verbs[VerbCount - 1] <> kClose) then Add(kClose);
end;

{ TGlyfScaler }

constructor TGlyfScaler.Create(Font: TSkrifaFont; Size: Single);
begin
  FFont := Font;
  FGlyf := Font.Table('glyf');
  FLoca := Font.Table('loca');
  { the header tells whether offsets have 4 bytes or 2 }
  FIsLong := Font.Head.I16(50) = 1;
  FScale := Font.FixedScale(Size);
end;

procedure TGlyfScaler.Reserve(Count: LongInt);
begin
  { room for twice as many, and for the flags as well }
  if FPointCount + Count <= Length(FPoints) then Exit;
  SetLength(FPoints, (FPointCount + Count) * 2);
  SetLength(FOnCurve, Length(FPoints));
end;

{ False if there is no such glyph. The data is empty if it has no outline }
function TGlyfScaler.DataOf(Glyph: TGlyphID; out Data: TFontData): Boolean;
var First, Last: SizeInt;
begin
  Data := TFontData.Create(nil, 0);
  if FIsLong then
  begin
    { where the glyph begins, and where the next does: between them are its
      data }
    if not FLoca.Has(SizeInt(Glyph) * 4, 8) then Exit(False);
    First := FLoca.U32(SizeInt(Glyph) * 4);
    Last := FLoca.U32(SizeInt(Glyph) * 4 + 4);
  end
  else
  begin
    if not FLoca.Has(SizeInt(Glyph) * 2, 4) then Exit(False);
    { short offsets are counted in pairs of bytes }
    First := SizeInt(FLoca.U16(SizeInt(Glyph) * 2)) * 2;
    Last := SizeInt(FLoca.U16(SizeInt(Glyph) * 2 + 2)) * 2;
  end;
  { it begins where the next does: there is no outline, as for the space }
  if First = Last then Exit(True);
  Data := FGlyf.Slice(First, Last - First);
  { the header of a glyph has 10 bytes }
  Result := Data.Has(0, 10);
end;

function GlyphData(Font: TSkrifaFont; Glyph: TGlyphID): TFontData;
var Scaler: TGlyfScaler;
begin
  Scaler := TGlyfScaler.Create(Font, 0);
  if not Scaler.DataOf(Glyph, Result) then Result := TFontData.Create(nil, 0);
  Scaler.Free;
end;

procedure TGlyfScaler.ScalePhantoms;
var I: LongInt;
begin
  { from units of the font to pixels }
  for I := 0 to kPhantomCount - 1 do
  begin
    FPhantom[I].X := MulFixed(FPhantom[I].X, FScale);
    FPhantom[I].Y := MulFixed(FPhantom[I].Y, FScale);
  end;
end;

function TGlyfScaler.Load(Glyph: TGlyphID; Depth: LongInt): Boolean;
var
  Data: TFontData;
  Ascent, Descent, ContourCount: LongInt;
begin
  if (Depth > kRecursionLimit) or not DataOf(Glyph, Data) then Exit(False);
  { points that stand for where the glyph begins and ends }
  Ascent := FFont.OS2.I16(68);
  Descent := FFont.OS2.I16(70);
  FPhantom := Default(TPhantoms);
  FPhantom[0].X := Data.I16(2) - FFont.LeftSideBearing(Glyph);
  FPhantom[1].X := FPhantom[0].X + FFont.AdvanceOf(Glyph);
  FPhantom[2].Y := Ascent;
  FPhantom[3].Y := Descent;
  { -1 contours stands for a glyph made of others }
  ContourCount := Data.I16(0);
  if Data.IsEmpty then
  begin
    LoadEmpty(Glyph);
    Result := True;
  end
  else if ContourCount >= 0 then Result := LoadSimple(Glyph, Data, ContourCount)
  else Result := LoadComposite(Glyph, Data, Depth);
end;

function TGlyfScaler.IsVaried: Boolean;
begin
  Result := (FFont.Coords <> nil) and (FFont.GlyphVariations <> nil);
end;

procedure TGlyfScaler.LoadEmpty(Glyph: TGlyphID);
var Moves: TDeltaPoints; I: LongInt;
begin
  { the space can get wider, too }
  if IsVaried and FFont.GlyphVariations.PhantomDeltas(Glyph, FFont.Coords, 0, Moves) then
    for I := 0 to 1 do
    begin
      Inc(FPhantom[I].X, FixedToInt(Moves[I].X));
      Inc(FPhantom[I].Y, FixedToInt(Moves[I].Y));
    end;
  ScalePhantoms;
end;

{ the points of the last glyph, from First on, are still in units of the font.
  Those of a broken font can be too large for this: they wrap around }
{$push}{$Q-}{$R-}
procedure TGlyfScaler.ScaleVaried(Glyph: TGlyphID; First, ContourCount: LongInt);
var Points, Moves: TDeltaPoints; Ends: array of LongInt; I, Count: LongInt;

  { V has 16 bits after the point, as has Move }
  function Scale(V, Move: TFixed): TF26Dot6;
  begin
    Result := SarLongInt(MulFixed(LongInt(SarLongInt(V, 10) + SarLongInt(Move + $200, 10)), FScale) + 32, 6);
  end;

begin
  { all points go into one list, the four for the sizes last }
  Count := FPointCount - First;
  Points := nil;
  SetLength(Points, Count + kPhantomCount);
  for I := 0 to Count - 1 do
  begin
    { 16 bits after the point, as the table of changes needs them }
    Points[I].X := FPoints[First + I].X * $10000;
    Points[I].Y := FPoints[First + I].Y * $10000;
  end;
  for I := 0 to kPhantomCount - 1 do
  begin
    Points[Count + I].X := FPhantom[I].X * $10000;
    Points[Count + I].Y := FPhantom[I].Y * $10000;
  end;
  Ends := nil;
  SetLength(Ends, ContourCount);
  { the last point of each contour, counted from the first of this glyph }
  for I := 0 to ContourCount - 1 do Ends[I] := FEnds[FEndCount - ContourCount + I] - First;
  { there are no changes that could be read: only the size matters }
  if not FFont.GlyphVariations.Deltas(Glyph, FFont.Coords, Points, Ends, Moves) then
  begin
    for I := First to FPointCount - 1 do
    begin
      FPoints[I].X := MulFixed(FPoints[I].X, FScale);
      FPoints[I].Y := MulFixed(FPoints[I].Y, FScale);
    end;
    ScalePhantoms;
    Exit;
  end;
  { the changes come first, and then the size }
  for I := 0 to Count - 1 do
  begin
    FPoints[First + I].X := Scale(Points[I].X, Moves[I].X);
    FPoints[First + I].Y := Scale(Points[I].Y, Moves[I].Y);
  end;
  for I := 0 to kPhantomCount - 1 do
  begin
    { FreeType rounds those in the table HVAR, and here it is as if they came from there }
    if FFont.HasWidthVariations then
    begin
      Moves[Count + I].X := FixedToInt(Moves[Count + I].X) * $10000;
      Moves[Count + I].Y := FixedToInt(Moves[Count + I].Y) * $10000;
    end;
    FPhantom[I].X := Scale(Points[Count + I].X, Moves[Count + I].X);
    FPhantom[I].Y := Scale(Points[Count + I].Y, Moves[Count + I].Y);
  end;
end;
{$pop}

function TGlyfScaler.LoadSimple(Glyph: TGlyphID; const Data: TFontData; ContourCount: LongInt): Boolean;
var
  PointCount, Base, Last, I, Run: LongInt;
  Position, X, Y: SizeInt;
  Flags: array of Byte;
  Flag: Byte;
  ScalesNow: Boolean;
begin
  Result := False;
  { with changes the size has to wait until they are known }
  ScalesNow := not IsVaried;
  { behind the header are the last points of the contours }
  Position := 10;
  if not Data.Has(Position, ContourCount * 2 + 2) then Exit;
  if FEndCount + ContourCount > Length(FEnds) then SetLength(FEnds, (FEndCount + ContourCount) * 2);
  Base := FPointCount;
  Last := 0;
  PointCount := 0;
  for I := 0 to ContourCount - 1 do
  begin
    Run := Data.U16(Position + I * 2);
    { they must go up }
    if Run < Last then Exit;
    Last := Run;
    FEnds[FEndCount + I] := Base + Run;
    PointCount := Run + 1;
  end;
  Inc(FEndCount, ContourCount);
  Inc(Position, ContourCount * 2);
  { after the instructions }
  Inc(Position, 2 + SizeInt(Data.U16(Position)));
  Reserve(PointCount);
  Flags := nil;
  SetLength(Flags, PointCount);
  { the flags, one for each point; some stand for several }
  I := 0;
  while I < PointCount do
  begin
    { what is not there is 0 }
    Flag := Data.U8(Position);
    if not Data.Has(Position, 1) then Break;
    Inc(Position);
    Run := 1;
    { the next byte says how often it is repeated }
    if Flag and kRepeat <> 0 then
    begin
      if not Data.Has(Position, 1) then Exit;
      Inc(Run, Data.U8(Position));
      Inc(Position);
    end;
    while (Run > 0) and (I < PointCount) do
    begin
      Flags[I] := Flag;
      Inc(I);
      Dec(Run);
    end;
  end;
  { all X, each as the distance from the one before }
  X := 0;
  for I := 0 to PointCount - 1 do
  begin
    Flag := Flags[I];
    { one byte, whose sign is in the flags }
    if Flag and kXShort <> 0 then
    begin
      if not Data.Has(Position, 1) then Exit;
      if Flag and kXSame <> 0 then Inc(X, Data.U8(Position)) else Dec(X, Data.U8(Position));
      Inc(Position);
    end
    { two bytes; or nothing, if it is the same as before }
    else if Flag and kXSame = 0 then
    begin
      if not Data.Has(Position, 2) then Exit;
      Inc(X, Data.I16(Position));
      Inc(Position, 2);
    end;
    if ScalesNow then FPoints[Base + I].X := MulFixed(X, FScale) else FPoints[Base + I].X := X;
  end;
  { and all Y in the same way }
  Y := 0;
  for I := 0 to PointCount - 1 do
  begin
    Flag := Flags[I];
    if Flag and kYShort <> 0 then
    begin
      if not Data.Has(Position, 1) then Exit;
      if Flag and kYSame <> 0 then Inc(Y, Data.U8(Position)) else Dec(Y, Data.U8(Position));
      Inc(Position);
    end
    else if Flag and kYSame = 0 then
    begin
      if not Data.Has(Position, 2) then Exit;
      Inc(Y, Data.I16(Position));
      Inc(Position, 2);
    end;
    if ScalesNow then FPoints[Base + I].Y := MulFixed(Y, FScale) else FPoints[Base + I].Y := Y;
    FOnCurve[Base + I] := Flag and kOnCurve <> 0;
  end;
  Inc(FPointCount, PointCount);
  if ScalesNow then ScalePhantoms else ScaleVaried(Glyph, Base, ContourCount);
  Result := True;
end;

{ about the length of a diagonal }
function Hypotenuse(A, B: TF26Dot6): TFixed;
begin
  A := Abs(A);
  B := Abs(B);
  if A > B then Result := A + (3 * B) shr 3 else Result := B + (3 * A) shr 3;
end;

{ the number of bytes of the component there, and its flags. 0: it is not there }
function ComponentSize(const Data: TFontData; Position: SizeInt; out Flags: LongInt): LongInt;
begin
  Flags := Data.U16(Position);
  { two arguments of one byte or two, and up to four numbers of a matrix }
  Result := 4 + 2 * (1 + Flags and kArgsAreWords);
  if Flags and kHasScale <> 0 then Inc(Result, 2)
  else if Flags and kHasXAndYScale <> 0 then Inc(Result, 4)
  else if Flags and kHasTwoByTwo <> 0 then Inc(Result, 8);
  if not Data.Has(Position, Result) then Result := 0;
end;

{ how many components there are. Of them, Metrics is the last one that also gives the glyph its width, if there is one }
function CountComponents(const Data: TFontData; out Metrics: LongInt): LongInt;
var Position: SizeInt; Flags, Size: LongInt;
begin
  Result := 0;
  Metrics := -1;
  Position := 10;
  repeat
    Size := ComponentSize(Data, Position, Flags);
    if Size = 0 then Break;
    { the glyph is as wide as this component }
    if Flags and kUseMyMetrics <> 0 then Metrics := Data.U16(Position + 2);
    Inc(Result);
    Inc(Position, Size);
  until Flags and kMoreComponents = 0;
end;

procedure GlyphSizeDeltas(Font: TSkrifaFont; Glyph: TGlyphID; out Bearing, Advance: LongInt);
var Scaler: TGlyfScaler; Data: TFontData; Count, Metrics, Depth, ContourCount: LongInt; Moves: TDeltaPoints;
begin
  Bearing := 0;
  Advance := 0;
  { without settings nothing moves }
  if (Font.Coords = nil) or (Font.GlyphVariations = nil) then Exit;
  Scaler := TGlyfScaler.Create(Font, 0);
  try
    Count := 0;
    { follows the components that give the glyph its width }
    for Depth := 0 to kMetricsRecursionLimit do
    begin
      Count := 0;
      if not Scaler.DataOf(Glyph, Data) then Exit;
      if Data.IsEmpty then Break;
      ContourCount := Data.I16(0);
      { a simple glyph has as many points as its last contour ends at }
      if ContourCount > 0 then Count := LongInt(Data.U16(8 + ContourCount * 2)) + 1;
      if ContourCount >= 0 then Break;
      { of one made of others the components count, and not the points }
      Count := CountComponents(Data, Metrics);
      if Metrics < 0 then Break;
      if Depth = kMetricsRecursionLimit then Exit;
      Glyph := Metrics;
    end;
    { only the points for the sizes are needed }
    if not Font.GlyphVariations.PhantomDeltas(Glyph, Font.Coords, Count, Moves) then Exit;
    Bearing := FixedToInt(Moves[0].X);
    Advance := FixedToInt(Moves[1].X - Moves[0].X);
  finally
    Scaler.Free;
  end;
end;

function TGlyfScaler.LoadComposite(Glyph: TGlyphID; const Data: TFontData; Depth: LongInt): Boolean;
const kOne = $10000;
var
  Position: SizeInt;
  Base, First, Flags, Component, Count, I, X, Y: LongInt;
  XX, YX, XY, YY: TF26Dot6;
  HasTransform: Boolean;
  Phantom: TPhantoms;
  Offset: TOutlinePoint;
  Origins, Moves: TDeltaPoints;
begin
  Moves := nil;
  { each component counts as one point that can move }
  if IsVaried then
  begin
    Count := CountComponents(Data, I);
    Origins := nil;
    SetLength(Origins, Count + kPhantomCount);
    if not FFont.GlyphVariations.Deltas(Glyph, FFont.Coords, Origins, [], Moves) then Moves := nil
    else
      for I := 0 to kPhantomCount - 1 do
      begin
        Inc(FPhantom[I].X, FixedToInt(Moves[Count + I].X));
        Inc(FPhantom[I].Y, FixedToInt(Moves[Count + I].Y));
      end;
  end;
  ScalePhantoms;
  Base := FPointCount;
  Position := 10;
  Component := -1;
  { one component each time }
  repeat
    if ComponentSize(Data, Position, Flags) = 0 then Break;
    Glyph := Data.U16(Position + 2);
    Inc(Component);
    Inc(Position, 4);
    { the arguments: how far it is moved, or two points that are to meet }
    if Flags and kArgsAreWords <> 0 then
    begin
      X := Data.I16(Position);
      Y := Data.I16(Position + 2);
      Inc(Position, 4);
    end
    else
    begin
      X := Data.I8(Position);
      Y := Data.I8(Position + 1);
      Inc(Position, 2);
    end;
    { the matrix, which is 1 if there is none. Its numbers have 14 bits after
      the point }
    XX := kOne;
    YX := 0;
    XY := 0;
    YY := kOne;
    HasTransform := Flags and (kHasScale or kHasXAndYScale or kHasTwoByTwo) <> 0;
    if Flags and kHasScale <> 0 then
    begin
      XX := Data.I16(Position) * 4;
      YY := XX;
      Inc(Position, 2);
    end
    else if Flags and kHasXAndYScale <> 0 then
    begin
      XX := Data.I16(Position) * 4;
      YY := Data.I16(Position + 2) * 4;
      Inc(Position, 4);
    end
    else if Flags and kHasTwoByTwo <> 0 then
    begin
      XX := Data.I16(Position) * 4;
      YX := Data.I16(Position + 2) * 4;
      XY := Data.I16(Position + 4) * 4;
      YY := Data.I16(Position + 6) * 4;
      Inc(Position, 8);
    end;
    { the component changes the sizes, but only if it is asked to do so are they
      kept }
    Phantom := FPhantom;
    First := FPointCount;
    if not Load(Glyph, Depth + 1) then Exit(False);
    if Flags and kUseMyMetrics = 0 then FPhantom := Phantom;
    { the points of the component are turned and made larger }
    if HasTransform then
      for I := First to FPointCount - 1 do
      begin
        Offset := FPoints[I];
        FPoints[I].X := MulFixed(Offset.X, XX) + MulFixed(Offset.Y, XY);
        FPoints[I].Y := MulFixed(Offset.X, YX) + MulFixed(Offset.Y, YY);
      end;
    if Flags and kArgsAreXY <> 0 then
    begin
      { some fonts want the distance to be made larger too }
      if HasTransform and (Flags and (kScaledOffset or kUnscaledOffset) = kScaledOffset) then
      begin
        X := MulFixed(X, Hypotenuse(XX, XY));
        Y := MulFixed(Y, Hypotenuse(YY, YX));
      end;
      { the settings move the whole component }
      if Moves <> nil then
      begin
        Inc(X, FixedToInt(Moves[Component].X));
        Inc(Y, FixedToInt(Moves[Component].Y));
      end;
      Offset.X := MulFixed(X, FScale);
      Offset.Y := MulFixed(Y, FScale);
    end
    else
    begin
      { one point of it is put onto one of those that are there already }
      if Flags and kArgsAreWords <> 0 then
      begin
        X := Word(X);
        Y := Word(Y);
      end
      else
      begin
        X := Byte(X);
        Y := Byte(Y);
      end;
      { a point that is not there }
      if (Base + X >= FPointCount) or (First + Y >= FPointCount) then Exit(False);
      Offset.X := FPoints[Base + X].X - FPoints[First + Y].X;
      Offset.Y := FPoints[Base + X].Y - FPoints[First + Y].Y;
    end;
    { all points of the component are moved }
    for I := First to FPointCount - 1 do
    begin
      Inc(FPoints[I].X, Offset.X);
      Inc(FPoints[I].Y, Offset.Y);
    end;
  until Flags and kMoreComponents = 0;
  Result := True;
end;

function TGlyfScaler.ToPath(var Path: TGlyphPath): Boolean;

  { between two control points the curve goes through the middle }
  function Middle(const A, B: TOutlinePoint): TOutlinePoint;
  begin
    Result.X := (A.X + B.X) div 2;
    Result.Y := (A.Y + B.Y) div 2;
  end;

  procedure Quad(const Control, Point: TOutlinePoint);
  begin
    Path.QuadTo(F26Dot6ToSingle(Control.X), F26Dot6ToSingle(Control.Y), F26Dot6ToSingle(Point.X),
      F26Dot6ToSingle(Point.Y));
  end;

var
  Contour, First, Last, I: LongInt;
  Start, Control: TOutlinePoint;
  HasControl: Boolean;
begin
  First := 0;
  for Contour := 0 to FEndCount - 1 do
  begin
    Last := FEnds[Contour];
    { the contours must lie within the points }
    if (Last < First) or (Last >= FPointCount) then Exit(False);
    I := First;
    First := Last + 1;
    { a contour begins with a point on the curve, first or last, or between two
      that are not }
    if FOnCurve[I] then
    begin
      Start := FPoints[I];
      Inc(I);
    end
    else if FOnCurve[Last] then
    begin
      Start := FPoints[Last];
      Dec(Last);
    end
    else Start := Middle(FPoints[Last], FPoints[I]);
    Path.MoveTo(F26Dot6ToSingle(Start.X), F26Dot6ToSingle(Start.Y));
    HasControl := False;
    { each point on the curve ends a line or a curve }
    for I := I to Last do
    begin
      if FOnCurve[I] then
      begin
        if HasControl then Quad(Control, FPoints[I])
        else Path.LineTo(F26Dot6ToSingle(FPoints[I].X), F26Dot6ToSingle(FPoints[I].Y));
        HasControl := False;
        Continue;
      end;
      { two control points in a row }
      if HasControl then Quad(Control, Middle(Control, FPoints[I]));
      Control := FPoints[I];
      HasControl := True;
    end;
    { the last curve goes back to the beginning }
    if HasControl then Quad(Control, Start);
    Path.Close;
  end;
  Result := True;
end;

function GlyphOutline(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Path: TGlyphPath): Boolean;
var
  Scaler: TGlyfScaler;
  I: LongInt;
begin
  Path := Default(TGlyphPath);
  { glyf may well be there and empty, if no glyph has an outline }
  if Font.Table('loca').IsEmpty or Font.Table('glyf').IsEmpty and
    not (Font.Table('CFF ').IsEmpty and Font.Table('CFF2').IsEmpty) then
  begin
    { these are read once, and stay with the font }
    if Font.Outlines = nil then Font.Outlines := TCffOutlines.Create(Font);
    Result := TCffOutlines(Font.Outlines).Draw(Glyph, Size, Path);
    if not Result then Path := Default(TGlyphPath);
    Exit;
  end;
  Scaler := TGlyfScaler.Create(Font, Size);
  try
    if not Scaler.Load(Glyph, 0) then Exit(False);
    { the glyph is to begin at 0 }
    if Scaler.FPhantom[0].X <> 0 then
      for I := 0 to Scaler.FPointCount - 1 do Dec(Scaler.FPoints[I].X, Scaler.FPhantom[0].X);
    Result := Scaler.ToPath(Path);
    { the lists get their true lengths }
    SetLength(Path.Verbs, Path.VerbCount);
    SetLength(Path.Points, Path.PointCount);
  finally
    Scaler.Free;
  end;
end;

end.
