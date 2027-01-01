{ skia.raster_clip - where may be drawn: a rectangle of whole pixels, or a clip of any form.
  And the filling of paths, rectangles and lines within it. After src/core/SkRasterClip.* and
  the parts of src/core/SkScan*.cpp that take a SkRasterClip, of the Skia that is in Chromium
  150. Copyright 2006, 2010 The Android Open Source Project. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - only what rectangles cut out of rectangles is kept as a region. What other forms leave of whole
    pixels is kept as a clip of any form is, with all or nothing of each pixel;
  - what is drawn through a clip are its methods;
  - there is no shader to clip with. }
unit skia.raster_clip;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix, skia.rrect, skia.path, skia.blitter, skia.region, skia.scan_hair, skia.aaclip;

type
  PSkRasterClip = ^TSkRasterClip;
  TSkRasterClip = record
  public type
    { what a blitter needs to draw only within a clip }
    TWrapper = record
      Blitter: TSkBlitter;
      Owned: TSkBlitter;
      procedure Done; inline;
    end;
  private
    FIsAA: Boolean;
    FRect: TSkIRect;
    { when whole pixels are left that are no rectangle: which. FRect is around them }
    FParts: TSkIRects;
    FAA: TSkAAClip;
    procedure ConvertToAA;
    function Update: Boolean;
    procedure SetParts(const Parts: TSkIRects);
    { as Wrap, but Blitter as it is when all of R is within the clip. Bounds is then nil }
    function WrapUnlessWithin(const R: TSkIRect; Blitter: TSkBlitter; out ClipRect: PSkIRect): TWrapper;
  public
    class function Make(const R: TSkIRect): TSkRasterClip; static;
    function Bounds: TSkIRect; inline;
    function IsEmpty: Boolean; inline;
    function IsRect: Boolean; inline;
    { nothing but whole pixels }
    function IsWhole: Boolean; inline;
    function AA: PSkAAClip; inline;
    { all of these: False when nothing is left }
    function SetEmpty: Boolean;
    function SetRect(const R: TSkIRect): Boolean;
    function Op(const R: TSkIRect; AOp: TSkClipOp): Boolean; overload;
    function Op(const R: TSkRect; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean; overload;
    function Op(const R: TSkRRect; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean; overload;
    function Op(const Path: TSkPath; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean; overload;
    procedure Translate(DX, DY: LongInt);
    { True is certain, False is not }
    function QuickContains(const R: TSkIRect): Boolean;
    function QuickReject(const R: TSkIRect): Boolean; inline;

    { Blitter, to be used within Bounds only, for what the clip has of that }
    function Wrap(Blitter: TSkBlitter): TWrapper;
    { all of these only draw what the clip lets through }
    procedure FillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
    procedure AntiFillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
    { three corners }
    procedure FillTriangle(P: PSkPoint; Blitter: TSkBlitter);
    { whole pixels, and then rectangles with fractions }
    procedure FillIRect(const R: TSkIRect; Blitter: TSkBlitter);
    procedure FillRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure AntiFillRect(const R: TSkRect; Blitter: TSkBlitter);
    { only a frame, whose sides may be of different width }
    procedure FrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
    procedure AntiFrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
    { lines without a width }
    procedure HairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
    procedure AntiHairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
    procedure HairPath(const Raw: TSkPathRaw; Blitter: TSkBlitter; Cap: TSkStrokeCap; AntiAlias: Boolean);
    { four such lines }
    procedure HairRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure AntiHairRect(const R: TSkRect; Blitter: TSkBlitter);
    { a shape that was drawn before }
    procedure BlitMask(const Mask: TSkMask; Blitter: TSkBlitter);
  end;

implementation

uses skia.scan;

{ ---- a blitter for several rectangles ---------------------------------------------- }

type
  TRegionBlitter = class(TSkBlitter)
  private
    { the one that does the work }
    FBlitter: TSkBlitter;
    { no two of them overlap }
    FParts: TSkIRects;
  public
    constructor Create(Blitter: TSkBlitter; const Parts: TSkIRects);
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

constructor TRegionBlitter.Create(Blitter: TSkBlitter; const Parts: TSkIRects);
begin
  FBlitter := Blitter;
  FParts := Parts;
end;

procedure TRegionBlitter.BlitH(X, Y, Width: LongInt);
var
  Part: TSkIRect;
begin
  { each rectangle gets what it has of the row }
  for Part in FParts do
    { only those that touch it }
    if (Y >= Part.Top) and (Y < Part.Bottom) and (X < Part.Right) and (X + Width > Part.Left) then
      FBlitter.BlitH(SkMax(X, Part.Left), Y, SkMin(X + Width, Part.Right) - SkMax(X, Part.Left));
end;

procedure TRegionBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Part: TSkIRect;
  Width, Left, Right, PreviousRight: LongInt;
begin
  Width := SkRunsWidth(Runs);
  { up to where the last part went }
  PreviousRight := X;
  for Part in FParts do
  begin
    if (Y < Part.Top) or (Y >= Part.Bottom) or (X >= Part.Right) or (X + Width <= Part.Left) then
      Continue;
    { what this part has of the row }
    Left := SkMax(X, Part.Left);
    Right := SkMin(X + Width, Part.Right);
    { cut, so that runs begin and end where the part does }
    TSkAlphaRuns.Break(Runs, Alpha, Left - X, Right - Left);
    { nothing between this part and the one before }
    if Left > PreviousRight then
    begin
      Alpha[PreviousRight - X] := 0;
      Runs[PreviousRight - X] := Left - PreviousRight;
    end;
    PreviousRight := Right;
  end;
  { something was left, and the row ends after the last part }
  if PreviousRight > X then
  begin
    { the row ends here now }
    Runs[PreviousRight - X] := 0;
    FBlitter.BlitAntiH(X, Y, Alpha, Runs);
  end;
end;

{ columns, rectangles and masks go to each part by themselves }
procedure TRegionBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Part, R: TSkIRect;
begin
  for Part in FParts do
  begin
    R := TSkIRect.MakeXYWH(X, Y, 1, Height);
    if R.Intersect(Part) then
      FBlitter.BlitV(X, R.Top, R.Height, Alpha);
  end;
end;

procedure TRegionBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  Part, R: TSkIRect;
begin
  for Part in FParts do
  begin
    R := TSkIRect.MakeXYWH(X, Y, Width, Height);
    if R.Intersect(Part) then
      { only what is in both }
      FBlitter.BlitRect(R.Left, R.Top, R.Width, R.Height);
  end;
end;

procedure TRegionBlitter.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
var
  Part, R: TSkIRect;
  A, B: Byte;
begin
  for Part in FParts do
  begin
    { a side lies on each side of Width }
    R := TSkIRect.MakeXYWH(X, Y, Width + 2, Height);
    if not R.Intersect(Part) then
      Continue;
    { a side that was cut away is somewhere inside, where all is covered }
    A := 255;
    if R.Left = X then
      A := LeftAlpha;
    B := 255;
    if R.Right = X + Width + 2 then
      B := RightAlpha;
    if (A = 255) and (B = 255) then
      FBlitter.BlitRect(R.Left, R.Top, R.Width, R.Height)
    { of a single column only one side is left }
    else if R.Width <> 1 then
      { both sides are still there }
      FBlitter.BlitAntiRect(R.Left, R.Top, R.Width - 2, R.Height, A, B)
    else if R.Left = X then
      FBlitter.BlitV(R.Left, R.Top, R.Height, A)
    else
      FBlitter.BlitV(R.Left, R.Top, R.Height, B);
  end;
end;

procedure TRegionBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  Part, R: TSkIRect;
begin
  for Part in FParts do
  begin
    { the mask is the same, and only the area gets smaller }
    R := Clip;
    if R.Intersect(Part) then
      FBlitter.BlitMask(Mask, R);
  end;
end;

{ ---- the clip ---------------------------------------------------------------------- }

procedure TSkRasterClip.TWrapper.Done;
begin
  { only what was made for this }
  Owned.Free;
end;

class function TSkRasterClip.Make(const R: TSkIRect): TSkRasterClip;
begin
  Result.SetRect(R);
end;

{ whatever kind of clip it is }
function TSkRasterClip.Bounds: TSkIRect;
begin
  if FIsAA then
    Result := FAA.Bounds
  else
    Result := FRect;
end;

{ nothing can be drawn at all }
function TSkRasterClip.IsEmpty: Boolean;
begin
  if FIsAA then
    Result := FAA.IsEmpty
  else
    Result := FRect.IsEmpty;
end;

{ one rectangle, and no smooth edges }
function TSkRasterClip.IsRect: Boolean;
begin
  Result := not FIsAA and (FParts = nil);
end;

{ whole pixels only }
function TSkRasterClip.IsWhole: Boolean;
begin
  Result := not FIsAA;
end;

function TSkRasterClip.AA: PSkAAClip;
begin
  Result := @FAA;
end;

{ False, as the others say whether something is left }
function TSkRasterClip.SetEmpty: Boolean;
begin
  FIsAA := False;
  FAA.SetEmpty;
  FRect.SetEmpty;
  FParts := nil;
  Result := False;
end;

function TSkRasterClip.SetRect(const R: TSkIRect): Boolean;
begin
  FIsAA := False;
  FAA.SetEmpty;
  FParts := nil;
  { a rectangle without pixels }
  if R.IsEmpty then
    FRect.SetEmpty
  else
    FRect := R;
  Result := not FRect.IsEmpty;
end;

procedure TSkRasterClip.SetParts(const Parts: TSkIRects);
var
  Part: TSkIRect;
begin
  { the simpler kinds, if it is one of them }
  if Parts = nil then
    SetEmpty
  else if Length(Parts) = 1 then
    SetRect(Parts[0])
  else
  begin
    FRect := Parts[0];
    { around all of them }
    for Part in Parts do
      FRect := TSkIRect.MakeLTRB(SkMin(FRect.Left, Part.Left), SkMin(FRect.Top, Part.Top),
        SkMax(FRect.Right, Part.Right), SkMax(FRect.Bottom, Part.Bottom));
    FParts := Parts;
  end;
end;

{ from rectangles to runs with alpha }
procedure TSkRasterClip.ConvertToAA;
var
  Holes: TSkIRects;
  R: TSkIRect;
begin
  { all of it first }
  FAA.SetRect(FRect);
  if FParts <> nil then
  begin
    { what is within the bounds but in none of the parts }
    Holes := [FRect];
    for R in FParts do
      Holes := SkRegionWithout(Holes, R);
    for R in Holes do
      FAA.Op(R, kSkClipDifference);
    FParts := nil;
  end;
  FIsAA := True;
end;

function TSkRasterClip.Update: Boolean;
begin
  { it may have become something simpler }
  if FIsAA then
  begin
    if FAA.IsEmpty then
      SetEmpty
    else if FAA.IsRect then
      SetRect(FAA.Bounds);
  end;
  Result := not IsEmpty;
end;

{ this clip and a rectangle in whole pixels }
function TSkRasterClip.Op(const R: TSkIRect; AOp: TSkClipOp): Boolean;
begin
  if not FIsAA then
  begin
    if FParts <> nil then
    begin
      { each part is cut by it }
      if AOp = kSkClipIntersect then
        SetParts(SkRegionWithin(FParts, R))
      else
        SetParts(SkRegionWithout(FParts, R));
    end
    else if AOp = kSkClipIntersect then
    begin
      { what two rectangles have in common is one as well }
      if not FRect.Intersect(R) then
        SetEmpty;
    end
    else if TSkIRect.Intersects(FRect, R) then
      { without touching nothing is taken away }
      SetParts(SkRegionWithout([FRect], R));
    Exit(not FRect.IsEmpty);
  end;
  FAA.Op(R, AOp);
  Result := Update;
end;

{ so near to whole pixels that smooth sides would only look dirty }
function NearlyIntegral(X: Single): Boolean; inline;
begin
  X := X + 0.125;
  Result := X - SkFloor(X) < 0.25;
end;

function TSkRasterClip.Op(const R: TSkRect; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
var
  Device: TSkRect;
begin
  { turned, so it is not a rectangle any more }
  if not M.IsScaleTranslate then
    Exit(Op(TSkPath.MakeRect(R), M, AOp, AntiAlias));
  Device := M.MapRect(R);
  if not FIsAA then
  begin
    { a smooth side could not be seen }
    if AntiAlias and NearlyIntegral(Device.Left) and NearlyIntegral(Device.Top)
      and NearlyIntegral(Device.Right) and NearlyIntegral(Device.Bottom) then
      AntiAlias := False;
    if not AntiAlias then
      Exit(Op(Device.Round, AOp));
    { nothing can come out of nothing }
    if FRect.IsEmpty then
      Exit(False);
    ConvertToAA;
  end;
  { smooth sides from here on }
  FAA.Op(Device, AOp, AntiAlias);
  Result := Update;
end;

{ a path does it as well }
function TSkRasterClip.Op(const R: TSkRRect; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
begin
  Result := Op(TSkPath.MakeRRect(R), M, AOp, AntiAlias);
end;

{ any shape }
function TSkRasterClip.Op(const Path: TSkPath; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
var
  Device: TSkPath;
  Other: TSkAAClip;
begin
  if IsEmpty then
    Exit(False);
  { in pixels }
  Device := Path.Transform(M);
  { all that is left comes from the path }
  if IsRect and (AOp = kSkClipIntersect) then
  begin
    FIsAA := True;
    { the bounds say how much of it is needed }
    FAA.SetPath(Device, FRect, AntiAlias);
  end
  else
  begin
    { one clip more, and then both together }
    Other.SetPath(Device, Bounds, AntiAlias);
    if not FIsAA then
      ConvertToAA;
    FAA.Op(Other, AOp);
  end;
  { it may be simple again }
  Result := Update;
end;

{ moves all of it }
procedure TSkRasterClip.Translate(DX, DY: LongInt);
var
  I: LongInt;
begin
  if FIsAA then
  begin
    FAA.Translate(DX, DY);
    { kept as it is, only at another place }
    Update;
  end
  else if not FRect.IsEmpty then
  begin
    FRect.Offset(DX, DY);
    { another clip may have the same list }
    FParts := Copy(FParts);
    for I := 0 to High(FParts) do
      FParts[I].Offset(DX, DY);
  end;
end;

{ True if it is certain that all of R can be drawn }
function TSkRasterClip.QuickContains(const R: TSkIRect): Boolean;
begin
  if FIsAA then
    Result := FAA.QuickContains(R)
  else
    Result := (FParts = nil) and FRect.Contains(R);
end;

{ True if it is certain that nothing of R can be }
function TSkRasterClip.QuickReject(const R: TSkIRect): Boolean;
begin
  Result := not TSkIRect.Intersects(Bounds, R);
end;

{ ---- drawing ----------------------------------------------------------------------- }

{ the blitter itself if it needs no help }
function TSkRasterClip.Wrap(Blitter: TSkBlitter): TWrapper;
begin
  Result.Owned := nil;
  Result.Blitter := Blitter;
  if FIsAA then
  begin
    { cuts everything by alpha }
    Result.Owned := TSkAAClipBlitter.Create(Blitter, @FAA);
    Result.Blitter := Result.Owned;
  end
  else if FParts <> nil then
  begin
    { cuts everything by rectangles }
    Result.Owned := TRegionBlitter.Create(Blitter, FParts);
    Result.Blitter := Result.Owned;
  end;
end;

{ often a shape is inside, and then nothing slows it down }
function TSkRasterClip.WrapUnlessWithin(const R: TSkIRect; Blitter: TSkBlitter; out ClipRect: PSkIRect): TWrapper;
begin
  { all of it is inside, so nothing has to be cut }
  if QuickContains(R) then
  begin
    ClipRect := nil;
    Result.Owned := nil;
    Result.Blitter := Blitter;
    Exit;
  end;
  Result := Wrap(Blitter);
  { a line can be cut before it is drawn }
  if FIsAA then
    ClipRect := @FAA.Bounds
  else
    ClipRect := @FRect;
end;

procedure TSkRasterClip.FillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  { there is nothing to draw on }
  if IsEmpty then
    Exit;
  { the same three steps in all that follow: wrap, draw, tidy up }
  W := Wrap(Blitter);
  SkFillPath(Raw, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiFillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty then
    Exit;
  W := Wrap(Blitter);
  { with smooth edges }
  SkAntiFillPath(Raw, Bounds, W.Blitter, FIsAA);
  W.Done;
end;

procedure TSkRasterClip.FillTriangle(P: PSkPoint; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty then
    Exit;
  W := Wrap(Blitter);
  SkFillTriangle(P, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.FillIRect(const R: TSkIRect; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty or R.IsEmpty then
    Exit;
  W := Wrap(Blitter);
  { no edges are needed for it }
  SkFillIRect(R, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.FillRect(const R: TSkRect; Blitter: TSkBlitter);
begin
  if not R.IsEmpty then
    { to whole pixels first }
    FillIRect(R.Round, Blitter);
end;

procedure TSkRasterClip.AntiFillRect(const R: TSkRect; Blitter: TSkBlitter);
var
  W: TWrapper;
  Part: TSkIRect;
begin
  { part by part, which matters where only some of a pixel's height is filled }
  for Part in FParts do
    SkAntiFillRect(R, Part, Blitter);
  if FParts <> nil then
    Exit;
  W := Wrap(Blitter);
  SkAntiFillRect(R, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.FrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty then
    Exit;
  W := Wrap(Blitter);
  { the four sides, but nothing in between }
  SkFrameRect(R, Stroke, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiFrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  W := Wrap(Blitter);
  SkAntiFrameRect(R, Stroke, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.HairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
var
  W: TWrapper;
  R: PSkIRect;
begin
  { half a pixel more for the width of the line }
  W := WrapUnlessWithin(TSkRect.BoundsOrEmpty(P, Count).MakeOutset(0.5, 0.5).RoundOut, Blitter, R);
  SkHairLine(P, Count, R, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiHairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
var
  W: TWrapper;
  R: PSkIRect;
begin
  { the lines are cut by the parts themselves }
  if FParts <> nil then
  begin
    { without a wrapper, as they know the parts }
    SkAntiHairLine(P, Count, @FRect, Blitter, FParts);
    Exit;
  end;
  { a line touches one pixel more on each side }
  W := WrapUnlessWithin(TSkRect.BoundsOrEmpty(P, Count).RoundOut.MakeOutset(1, 1), Blitter, R);
  SkAntiHairLine(P, Count, R, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.HairPath(const Raw: TSkPathRaw; Blitter: TSkBlitter; Cap: TSkStrokeCap;
  AntiAlias: Boolean);
var
  W: TWrapper;
  R: PSkIRect;
  Reach: LongInt;
  Around: TSkIRect;
begin
  { no line at all }
  if Raw.IsEmpty then
    Exit;
  { how far a line can reach, with what is added at its ends }
  if Cap = kSkButtCap then
    Reach := 1
  else
    Reach := 2;
  Around := Raw.Bounds.RoundOut.MakeOutset(Reach, Reach);
  { it is far away from everything }
  if QuickReject(Around) then
    Exit;
  if AntiAlias and (FParts <> nil) then
  begin
    { like the lines above }
    SkHairPath(Raw, @FRect, Blitter, Cap, True, FParts);
    Exit;
  end;
  W := WrapUnlessWithin(Around, Blitter, R);
  SkHairPath(Raw, R, W.Blitter, Cap, AntiAlias);
  W.Done;
end;

procedure TSkRasterClip.HairRect(const R: TSkRect; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty then
    Exit;
  W := Wrap(Blitter);
  { four lines of single pixels }
  SkHairRect(R, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiHairRect(const R: TSkRect; Blitter: TSkBlitter);
var
  P: array[0..4] of TSkPoint;
begin
  { round the rectangle, back to the start }
  P[0].SetXY(R.Left, R.Top);
  P[1].SetXY(R.Right, R.Top);
  P[2].SetXY(R.Right, R.Bottom);
  P[3].SetXY(R.Left, R.Bottom);
  P[4] := P[0];
  AntiHairLine(@P[0], 5, Blitter);
end;

procedure TSkRasterClip.BlitMask(const Mask: TSkMask; Blitter: TSkBlitter);
var
  R: TSkIRect;
  W: TWrapper;
begin
  { only the part that can be seen }
  R := Mask.Bounds;
  if not R.Intersect(Bounds) then
    Exit;
  W := Wrap(Blitter);
  W.Blitter.BlitMask(Mask, R);
  W.Done;
end;

end.
