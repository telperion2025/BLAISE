{ skia.raster_clip - where may be drawn: a rectangle of whole pixels, or a clip of any form.
  And the filling of paths, rectangles and lines within it. After src/core/SkRasterClip.* and
  the parts of src/core/SkScan*.cpp that take a SkRasterClip, of the Skia that is in Chromium
  150. Copyright 2006, 2010 The Android Open Source Project. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - there are no regions. When whole pixels are left that are no rectangle they are kept as a
    clip of any form is, with all or nothing of each pixel;
  - what is drawn through a clip are its methods;
  - there is no shader to clip with. }
unit skia.raster_clip;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix, skia.rrect, skia.path, skia.blitter, skia.scan_hair, skia.aaclip;

type
  PSkRasterClip = ^TSkRasterClip;
  TSkRasterClip = record
  public type
    { what a blitter needs to draw only within a clip }
    TWrapper = record
      Blitter: TSkBlitter;
      Owned: TSkAAClipBlitter;
      procedure Done; inline;
    end;
  private
    FIsAA: Boolean;
    FRect: TSkIRect;
    FAA: TSkAAClip;
    procedure ConvertToAA;
    function Update: Boolean;
    { as Wrap, but Blitter as it is when all of R is within the clip. Bounds is then nil }
    function WrapUnlessWithin(const R: TSkIRect; Blitter: TSkBlitter; out ClipRect: PSkIRect): TWrapper;
  public
    class function Make(const R: TSkIRect): TSkRasterClip; static;
    function Bounds: TSkIRect; inline;
    function IsEmpty: Boolean; inline;
    { nothing but whole pixels }
    function IsRect: Boolean; inline;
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
    procedure FillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
    procedure AntiFillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
    procedure FillTriangle(P: PSkPoint; Blitter: TSkBlitter);
    procedure FillIRect(const R: TSkIRect; Blitter: TSkBlitter);
    procedure FillRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure AntiFillRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure FrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
    procedure AntiFrameRect(const R: TSkRect; const Stroke: TSkPoint; Blitter: TSkBlitter);
    procedure HairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
    procedure AntiHairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
    procedure HairPath(const Raw: TSkPathRaw; Blitter: TSkBlitter; Cap: TSkStrokeCap; AntiAlias: Boolean);
    procedure HairRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure AntiHairRect(const R: TSkRect; Blitter: TSkBlitter);
    procedure BlitMask(const Mask: TSkMask; Blitter: TSkBlitter);
  end;

implementation

uses skia.scan;

procedure TSkRasterClip.TWrapper.Done;
begin
  Owned.Free;
end;

class function TSkRasterClip.Make(const R: TSkIRect): TSkRasterClip;
begin
  Result.SetRect(R);
end;

function TSkRasterClip.Bounds: TSkIRect;
begin
  if FIsAA then
    Result := FAA.Bounds
  else
    Result := FRect;
end;

function TSkRasterClip.IsEmpty: Boolean;
begin
  if FIsAA then
    Result := FAA.IsEmpty
  else
    Result := FRect.IsEmpty;
end;

function TSkRasterClip.IsRect: Boolean;
begin
  Result := not FIsAA;
end;

function TSkRasterClip.AA: PSkAAClip;
begin
  Result := @FAA;
end;

function TSkRasterClip.SetEmpty: Boolean;
begin
  FIsAA := False;
  FAA.SetEmpty;
  FRect.SetEmpty;
  Result := False;
end;

function TSkRasterClip.SetRect(const R: TSkIRect): Boolean;
begin
  FIsAA := False;
  FAA.SetEmpty;
  if R.IsEmpty then
    FRect.SetEmpty
  else
    FRect := R;
  Result := not FRect.IsEmpty;
end;

procedure TSkRasterClip.ConvertToAA;
begin
  FAA.SetRect(FRect);
  FIsAA := True;
end;

function TSkRasterClip.Update: Boolean;
begin
  if FIsAA then
  begin
    if FAA.IsEmpty then
      SetEmpty
    else if FAA.IsRect then
      SetRect(FAA.Bounds);
  end;
  Result := not IsEmpty;
end;

function TSkRasterClip.Op(const R: TSkIRect; AOp: TSkClipOp): Boolean;
begin
  if not FIsAA then
  begin
    if AOp = kSkClipIntersect then
    begin
      if not FRect.Intersect(R) then
        SetEmpty;
      Exit(not FRect.IsEmpty);
    end;
    if not TSkIRect.Intersects(FRect, R) then
      Exit(not FRect.IsEmpty);
    ConvertToAA;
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
  if not M.IsScaleTranslate then
    Exit(Op(TSkPath.MakeRect(R), M, AOp, AntiAlias));
  Device := M.MapRect(R);
  if not FIsAA then
  begin
    if AntiAlias and NearlyIntegral(Device.Left) and NearlyIntegral(Device.Top)
      and NearlyIntegral(Device.Right) and NearlyIntegral(Device.Bottom) then
      AntiAlias := False;
    if not AntiAlias then
      Exit(Op(Device.Round, AOp));
    if FRect.IsEmpty then
      Exit(False);
    ConvertToAA;
  end;
  FAA.Op(Device, AOp, AntiAlias);
  Result := Update;
end;

function TSkRasterClip.Op(const R: TSkRRect; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
begin
  Result := Op(TSkPath.MakeRRect(R), M, AOp, AntiAlias);
end;

function TSkRasterClip.Op(const Path: TSkPath; const M: TSkMatrix; AOp: TSkClipOp; AntiAlias: Boolean): Boolean;
var
  Device: TSkPath;
  Other: TSkAAClip;
begin
  if IsEmpty then
    Exit(False);
  Device := Path.Transform(M);
  if not FIsAA and (AOp = kSkClipIntersect) then
  begin
    FIsAA := True;
    FAA.SetPath(Device, FRect, AntiAlias);
  end
  else
  begin
    Other.SetPath(Device, Bounds, AntiAlias);
    if not FIsAA then
      ConvertToAA;
    FAA.Op(Other, AOp);
  end;
  Result := Update;
end;

procedure TSkRasterClip.Translate(DX, DY: LongInt);
begin
  if FIsAA then
  begin
    FAA.Translate(DX, DY);
    Update;
  end
  else if not FRect.IsEmpty then
    FRect.Offset(DX, DY);
end;

function TSkRasterClip.QuickContains(const R: TSkIRect): Boolean;
begin
  if FIsAA then
    Result := FAA.QuickContains(R)
  else
    Result := FRect.Contains(R);
end;

function TSkRasterClip.QuickReject(const R: TSkIRect): Boolean;
begin
  Result := not TSkIRect.Intersects(Bounds, R);
end;

{ ---- drawing ----------------------------------------------------------------------- }

function TSkRasterClip.Wrap(Blitter: TSkBlitter): TWrapper;
begin
  Result.Owned := nil;
  Result.Blitter := Blitter;
  if FIsAA then
  begin
    Result.Owned := TSkAAClipBlitter.Create(Blitter, @FAA);
    Result.Blitter := Result.Owned;
  end;
end;

function TSkRasterClip.WrapUnlessWithin(const R: TSkIRect; Blitter: TSkBlitter; out ClipRect: PSkIRect): TWrapper;
begin
  if QuickContains(R) then
  begin
    ClipRect := nil;
    Result.Owned := nil;
    Result.Blitter := Blitter;
    Exit;
  end;
  Result := Wrap(Blitter);
  if FIsAA then
    ClipRect := @FAA.Bounds
  else
    ClipRect := @FRect;
end;

procedure TSkRasterClip.FillPath(const Raw: TSkPathRaw; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
  if IsEmpty then
    Exit;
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
  SkFillIRect(R, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.FillRect(const R: TSkRect; Blitter: TSkBlitter);
begin
  if not R.IsEmpty then
    FillIRect(R.Round, Blitter);
end;

procedure TSkRasterClip.AntiFillRect(const R: TSkRect; Blitter: TSkBlitter);
var
  W: TWrapper;
begin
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
  W := WrapUnlessWithin(TSkRect.BoundsOrEmpty(P, Count).MakeOutset(0.5, 0.5).RoundOut, Blitter, R);
  SkHairLine(P, Count, R, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiHairLine(P: PSkPoint; Count: LongInt; Blitter: TSkBlitter);
var
  W: TWrapper;
  R: PSkIRect;
begin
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
  if Raw.IsEmpty then
    Exit;
  { how far a line can reach, with what is added at its ends }
  if Cap = kSkButtCap then
    Reach := 1
  else
    Reach := 2;
  Around := Raw.Bounds.RoundOut.MakeOutset(Reach, Reach);
  if QuickReject(Around) then
    Exit;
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
  SkHairRect(R, Bounds, W.Blitter);
  W.Done;
end;

procedure TSkRasterClip.AntiHairRect(const R: TSkRect; Blitter: TSkBlitter);
var
  P: array[0..4] of TSkPoint;
begin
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
  R := Mask.Bounds;
  if not R.Intersect(Bounds) then
    Exit;
  W := Wrap(Blitter);
  W.Blitter.BlitMask(Mask, R);
  W.Done;
end;

end.
