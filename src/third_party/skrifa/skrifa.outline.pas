{ skrifa.outline - the lines and curves of which the glyphs in a glyf table are
  made. After skrifa 0.42.1's src/outline/glyf/mod.rs and src/outline/path.rs
  and read-fonts 0.39.2's src/tables/glyf.rs and loca.rs, which Chromium 150
  has, and after src/ports/fontations/src/verbs_points_pen.rs of its Skia.
  Copyright 2022-2025 the Fontations project, Copyright 2023 Google LLC. Pascal
  version copyright (c) 2026 telperion2025. MIT licence, see
  licences/fontations.txt; BSD licence for the last, see licences/skia.txt.

  What is different here:
  - The instructions in the font that move points to whole pixels do not run.
  - There are no variations yet, and no fonts with a CFF table. }
unit skrifa.outline;

{$mode delphi}{$H+}{$excessprecision off}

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
    procedure Close;
  end;

{ Size is that of an em in pixels. False if the font has no such glyph, or it is broken. A glyph such as the space has
  an empty path }
function GlyphOutline(Font: TSkrifaFont; Glyph: TGlyphID; Size: Single; out Path: TGlyphPath): Boolean;
{ what the table glyf has for it: the number of contours, its smallest x and y, its largest x and y... Empty if there is
  no outline }
function GlyphData(Font: TSkrifaFont; Glyph: TGlyphID): TFontData;

implementation

const
  kPhantomCount = 4;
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

type
  TOutlinePoint = record
    X, Y: TF26Dot6;
  end;

  TPhantoms = array[0..kPhantomCount - 1] of TOutlinePoint;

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
    function Load(Glyph: TGlyphID; Depth: LongInt): Boolean;
    function LoadSimple(const Data: TFontData; ContourCount: LongInt): Boolean;
    function LoadComposite(const Data: TFontData; Depth: LongInt): Boolean;
    function ToPath(var Path: TGlyphPath): Boolean;
  public
    constructor Create(Font: TSkrifaFont; Size: Single);
  end;

{ TGlyphPath }

procedure TGlyphPath.Add(Verb: TGlyphVerb);
begin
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

procedure TGlyphPath.Close;
begin
  if (VerbCount > 0) and (Verbs[VerbCount - 1] <> kClose) then Add(kClose);
end;

{ TGlyfScaler }

constructor TGlyfScaler.Create(Font: TSkrifaFont; Size: Single);
begin
  FFont := Font;
  FGlyf := Font.Table('glyf');
  FLoca := Font.Table('loca');
  FIsLong := Font.Head.I16(50) = 1;
  FScale := Font.FixedScale(Size);
end;

procedure TGlyfScaler.Reserve(Count: LongInt);
begin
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
    if not FLoca.Has(SizeInt(Glyph) * 4, 8) then Exit(False);
    First := FLoca.U32(SizeInt(Glyph) * 4);
    Last := FLoca.U32(SizeInt(Glyph) * 4 + 4);
  end
  else
  begin
    if not FLoca.Has(SizeInt(Glyph) * 2, 4) then Exit(False);
    First := SizeInt(FLoca.U16(SizeInt(Glyph) * 2)) * 2;
    Last := SizeInt(FLoca.U16(SizeInt(Glyph) * 2 + 2)) * 2;
  end;
  if First = Last then Exit(True);
  Data := FGlyf.Slice(First, Last - First);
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
  ContourCount := Data.I16(0);
  if Data.IsEmpty then
  begin
    ScalePhantoms;
    Result := True;
  end
  else if ContourCount >= 0 then Result := LoadSimple(Data, ContourCount)
  else Result := LoadComposite(Data, Depth);
end;

function TGlyfScaler.LoadSimple(const Data: TFontData; ContourCount: LongInt): Boolean;
var
  PointCount, Base, Last, I, Run: LongInt;
  Position, X, Y: SizeInt;
  Flags: array of Byte;
  Flag: Byte;
begin
  Result := False;
  Position := 10;
  if not Data.Has(Position, ContourCount * 2 + 2) then Exit;
  if FEndCount + ContourCount > Length(FEnds) then SetLength(FEnds, (FEndCount + ContourCount) * 2);
  Base := FPointCount;
  Last := 0;
  PointCount := 0;
  for I := 0 to ContourCount - 1 do
  begin
    Run := Data.U16(Position + I * 2);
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
  I := 0;
  while I < PointCount do
  begin
    { what is not there is 0 }
    Flag := Data.U8(Position);
    if not Data.Has(Position, 1) then Break;
    Inc(Position);
    Run := 1;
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
  X := 0;
  for I := 0 to PointCount - 1 do
  begin
    Flag := Flags[I];
    if Flag and kXShort <> 0 then
    begin
      if not Data.Has(Position, 1) then Exit;
      if Flag and kXSame <> 0 then Inc(X, Data.U8(Position)) else Dec(X, Data.U8(Position));
      Inc(Position);
    end
    else if Flag and kXSame = 0 then
    begin
      if not Data.Has(Position, 2) then Exit;
      Inc(X, Data.I16(Position));
      Inc(Position, 2);
    end;
    FPoints[Base + I].X := MulFixed(X, FScale);
  end;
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
    FPoints[Base + I].Y := MulFixed(Y, FScale);
    FOnCurve[Base + I] := Flag and kOnCurve <> 0;
  end;
  Inc(FPointCount, PointCount);
  ScalePhantoms;
  Result := True;
end;

{ about the length of a diagonal }
function Hypotenuse(A, B: TF26Dot6): TFixed;
begin
  A := Abs(A);
  B := Abs(B);
  if A > B then Result := A + (3 * B) shr 3 else Result := B + (3 * A) shr 3;
end;

function TGlyfScaler.LoadComposite(const Data: TFontData; Depth: LongInt): Boolean;
const kOne = $10000;
var
  Position: SizeInt;
  Base, First, Flags, Size, I, X, Y: LongInt;
  Glyph: TGlyphID;
  XX, YX, XY, YY: TF26Dot6;
  HasTransform: Boolean;
  Phantom: TPhantoms;
  Offset: TOutlinePoint;
begin
  ScalePhantoms;
  Base := FPointCount;
  Position := 10;
  repeat
    Flags := Data.U16(Position);
    Glyph := Data.U16(Position + 2);
    Size := 4 + 2 * (1 + Flags and kArgsAreWords);
    if Flags and kHasScale <> 0 then Inc(Size, 2)
    else if Flags and kHasXAndYScale <> 0 then Inc(Size, 4)
    else if Flags and kHasTwoByTwo <> 0 then Inc(Size, 8);
    if not Data.Has(Position, Size) then Break;
    Inc(Position, 4);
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
    Phantom := FPhantom;
    First := FPointCount;
    if not Load(Glyph, Depth + 1) then Exit(False);
    if Flags and kUseMyMetrics = 0 then FPhantom := Phantom;
    if HasTransform then
      for I := First to FPointCount - 1 do
      begin
        Offset := FPoints[I];
        FPoints[I].X := MulFixed(Offset.X, XX) + MulFixed(Offset.Y, XY);
        FPoints[I].Y := MulFixed(Offset.X, YX) + MulFixed(Offset.Y, YY);
      end;
    if Flags and kArgsAreXY <> 0 then
    begin
      if HasTransform and (Flags and (kScaledOffset or kUnscaledOffset) = kScaledOffset) then
      begin
        X := MulFixed(X, Hypotenuse(XX, XY));
        Y := MulFixed(Y, Hypotenuse(YY, YX));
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
      if (Base + X >= FPointCount) or (First + Y >= FPointCount) then Exit(False);
      Offset.X := FPoints[Base + X].X - FPoints[First + Y].X;
      Offset.Y := FPoints[Base + X].Y - FPoints[First + Y].Y;
    end;
    for I := First to FPointCount - 1 do
    begin
      Inc(FPoints[I].X, Offset.X);
      Inc(FPoints[I].Y, Offset.Y);
    end;
  until Flags and kMoreComponents = 0;
  Result := True;
end;

function TGlyfScaler.ToPath(var Path: TGlyphPath): Boolean;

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
    if (Last < First) or (Last >= FPointCount) then Exit(False);
    I := First;
    First := Last + 1;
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
    for I := I to Last do
    begin
      if FOnCurve[I] then
      begin
        if HasControl then Quad(Control, FPoints[I])
        else Path.LineTo(F26Dot6ToSingle(FPoints[I].X), F26Dot6ToSingle(FPoints[I].Y));
        HasControl := False;
        Continue;
      end;
      if HasControl then Quad(Control, Middle(Control, FPoints[I]));
      Control := FPoints[I];
      HasControl := True;
    end;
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
  Scaler := TGlyfScaler.Create(Font, Size);
  try
    if not Scaler.Load(Glyph, 0) then Exit(False);
    { the glyph is to begin at 0 }
    if Scaler.FPhantom[0].X <> 0 then
      for I := 0 to Scaler.FPointCount - 1 do Dec(Scaler.FPoints[I].X, Scaler.FPhantom[0].X);
    Result := Scaler.ToPath(Path);
    SetLength(Path.Verbs, Path.VerbCount);
    SetLength(Path.Points, Path.PointCount);
  finally
    Scaler.Free;
  end;
end;

end.
