{ skia.image_filter_types - what filters of pictures work with: how places in the filter, in the
  layer it is worked out in and on the device belong together, and the pictures that go from one
  filter to the next. After src/core/SkImageFilterTypes.h and .cpp, SkImageFilter_Base.h,
  SkSpecialImage.cpp and parts of SkRect.cpp and SkMatrixPriv.h of the Skia that is in
  Chromium 150. Copyright 2019 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/skia.txt.

  A result is a part of a bitmap and what is still to be done to it: a colour filter, a matrix,
  what is beside it, and the rectangle that is seen of it. That way most filters only change the
  description, and pixels are made as late as possible.

  What is different here:
  - rectangles and matrices do not say by their type which of the three spaces they are in;
  - pictures have four bytes for a pixel, and the only blur is that for these. It takes nothing
    but transparent pixels round a picture, so what Skia does to repeat smaller versions of a
    picture is left out;
  - no shader is worked out in the space of the filter, no magnifier. }
unit skia.image_filter_types;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  base.content_hash, skia.blend_mode, skia.color_filter, skia.draw, skia.image, skia.m44, skia.matrix, skia.pixmap,
  skia.raster_clip, skia.rect, skia.shader;

type
  { what the layer may have of the matrix: only that it is moved, also its size, or all }
  TSkMatrixCapability = (kSkCanTranslate, kSkCanScaleTranslate, kSkCanAll);

  { a rectangle, or all there is }
  TSkMaybeBounds = record
    IsKnown: Boolean;
    Rect: TSkIRect;
    class function Unbounded: TSkMaybeBounds; static;
    class function Of_(const R: TSkIRect): TSkMaybeBounds; static;
  end;

  { from the numbers of a filter to pixels of the layer, and on to those of the device }
  TSkFilterMapping = record
    LayerToDevice, DeviceToLayer, ParamToLayer: TSkM44;
    { False if there is no way back. Center is where the size is to be right }
    function DecomposeCTM(const CTM: TSkM44; Capability: TSkMatrixCapability; const Center: TSkPoint): Boolean;
    function AdjustLayerSpace(const M: TSkM44): Boolean;
    function RectToLayer(const R: TSkRect): TSkRect;
    function PointToLayer(const P: TSkPoint): TSkPoint;
    function VectorToLayer(X, Y: Single): TSkPoint;
    { width and height }
    function SizeToLayer(X, Y: Single): TSkPoint;
    function MatrixToLayer(const M: TSkMatrix): TSkMatrix;
    function DeviceRectToLayer(const R: TSkIRect): TSkIRect;
  end;

  { what is known of the pixels right beside those that are shown: nothing, that they are
    transparent, or that they are part of the picture }
  TSkPixelBoundary = (kSkBoundaryUnknown, kSkBoundaryTransparent, kSkBoundaryInitialized);

  TSkBoundsAnalysis = set of (kSkDstNotCovered, kSkFillsLayer, kSkNeedsLayerCrop, kSkNeedsShaderTiling,
    kSkNeedsDecalInLayer);
  TSkBoundsScope = (kSkScopeDeferred, kSkScopeCanDrawDirectly, kSkScopeShaderOnly, kSkScopeRescale);

  { in all of these Desired is what will be needed of it, in pixels of the layer }
  TSkFilterResult = record
  private
    FBacking: TSkBitmap;
    { the part of Backing that is the picture }
    FSubset: TSkIRect;
    FBoundary: TSkPixelBoundary;
    FSampling: TSkSampling;
    FTileMode: TSkTileMode;
    FTransform: TSkMatrix;
    FColorFilter: ISkColorFilter;
    FLayerBounds: TSkIRect;
    function Width: LongInt; inline;
    function Height: LongInt; inline;
    function IsClampedToTransparent(Analysis: TSkBoundsAnalysis): Boolean;
    function Analyze(const Extra: TSkMatrix; const Dst: TSkIRect; Scope: TSkBoundsScope): TSkBoundsAnalysis;
    { the picture as it is, or with so many more pixels on every side }
    function ImageOf(Outset: LongInt): ISkImage;
    function ShaderView(const Sampling: TSkSampling; Analysis: TSkBoundsAnalysis): ISkShader;
    function Subset(OriginX, OriginY: LongInt; const Bounds: TSkIRect; ClampIfDisjoint: Boolean): TSkFilterResult;
    function InsetByPixel: TSkFilterResult;
    procedure UpdateTileMode(Mode: TSkTileMode; const Desired: TSkIRect);
    procedure DrawOn(const Target: TSkDraw; KeepsState: Boolean; Mode: TSkBlendMode; HasMode: Boolean);
    function Rescale(const Desired: TSkIRect; ScaleX, ScaleY: Single): TSkFilterResult;
  public
    { the first pixel comes to Left and Top of the layer }
    class function Make(const Bitmap: TSkBitmap; Left, Top: LongInt): TSkFilterResult; static;
    { nothing is drawn }
    function IsEmpty: Boolean; inline;
    { without its first and last row and column, which are transparent }
    function InsetForSaveLayer: TSkFilterResult;
    { only within Crop, and round that as Mode says }
    function ApplyCrop(const Desired, Crop: TSkIRect; Mode: TSkTileMode): TSkFilterResult;
    function ApplyColorFilter(const Desired: TSkIRect; const Filter: ISkColorFilter): TSkFilterResult;
    function ApplyTransform(const Desired: TSkIRect; const M: TSkMatrix; const Sampling: TSkSampling): TSkFilterResult;
    { with pixels of its own }
    function Resolve(Bounds: TSkIRect; KeepsBounds: Boolean = False): TSkFilterResult;
    { Bounds are where the shader will be asked }
    function AsShader(const Extra: TSkSampling; IsNonTrivial, IsRepeated: Boolean; const Bounds: TSkIRect): ISkShader;
    function Blur(const Desired: TSkIRect; SigmaX, SigmaY: Single): TSkFilterResult;
    { on the device; the matrix of Target does not matter }
    procedure Draw(const Mapping: TSkFilterMapping; const Target: TSkDraw; Mode: TSkBlendMode);
    property LayerBounds: TSkIRect read FLayerBounds;
  end;
  TSkFilterResults = array of TSkFilterResult;

  { pixels to draw on, which become a result }
  TSkFilterSurface = class
  private
    FBitmap: TSkBitmap;
    FClip: TSkRasterClip;
    FBounds: TSkIRect;
    FBoundary: TSkPixelBoundary;
  public
    Draw: TSkDraw;
    { Bounds in pixels of the layer. nil if there is nothing in them }
    class function Make(const Bounds: TSkIRect; Boundary: TSkPixelBoundary; Layer: PSkMatrix = nil): TSkFilterSurface;
      static;
    { and frees this. It may be nil }
    function Snap: TSkFilterResult;
    { the pixels, to draw on them in another way. The first is at Left and Top of the layer }
    function Pixels(out Left, Top: LongInt): TSkPixmap;
  end;

  ISkImageFilter = interface;

  { results that were made already, for as long as one layer is drawn }
  TSkFilterCache = class
  private type
    TEntry = record
      { what was asked for, and of which source }
      Filter: Pointer;
      Desired: TSkIRect;
      Source: LongInt;
      Result_: TSkFilterResult;
    end;
  private
    FEntries: array of TEntry;
    FCount, FSources: LongInt;
  public
    function Find(Filter: Pointer; const Desired: TSkIRect; Source: LongInt; out R: TSkFilterResult): Boolean;
    procedure Add(Filter: Pointer; const Desired: TSkIRect; Source: LongInt; const R: TSkFilterResult);
  end;

  { what a filter is asked for }
  TSkFilterContext = record
    Mapping: TSkFilterMapping;
    Desired: TSkIRect;
    { what takes the place of a filter that is nil }
    Source: TSkFilterResult;
    SourceNumber: LongInt;
    Cache: TSkFilterCache;
    function WithDesired(const R: TSkIRect): TSkFilterContext;
    function WithSource(const R: TSkFilterResult): TSkFilterContext;
  end;

  { nil stands for the one that gives its source }
  ISkImageFilter = interface
    ['{5B8E7D31-3C5E-4E0B-8E57-2B7A3C1D9F45}']
    { what it does. Two that do the same add the same }
    procedure AddTo(var Hash: TContentHash);
    function FilterImage(const Context: TSkFilterContext): TSkFilterResult;
    { what has to be drawn before, to have Desired }
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect;
    { how far it can go, if Content is all there is }
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
    function Capability: TSkMatrixCapability;
    { not nil: it does only this to the colours of Input }
    function AsColorFilter(out Input: ISkImageFilter): ISkColorFilter;
  end;

{ on the desired place, and no more }
function SkFilterResultOfShader(const Context: TSkFilterContext; const Shader: ISkShader;
  Dither: Boolean): TSkFilterResult;
{ Shader is in pixels of the layer; nil gives nothing }
function SkDrawFilterShader(const Shader: ISkShader; const Bounds: TSkIRect): TSkFilterResult;
{ one over the other }
function SkMergeFilterResults(const Inputs: TSkFilterResults; const Desired: TSkIRect): TSkFilterResult;

function SkDefaultFilterSampling: TSkSampling;
{ a little less than a whole pixel does not count }
function SkFilterRoundOut(const R: TSkRect): TSkIRect;
function SkFilterRoundIn(const R: TSkRect): TSkIRect;
{ of the same kind, from sizes }
function SkFilterCeil(X: Single): LongInt;
function SkMapFilterRect(const R: TSkIRect; const M: TSkMatrix): TSkIRect;
{ False if there is no way back }
function SkInverseMapFilterRect(const M: TSkMatrix; const R: TSkIRect; out Mapped: TSkIRect): Boolean;
{ what of Src is needed for Dst, when it goes on round Src as Mode says }
function SkRelevantSubset(const Src, Dst: TSkIRect; Mode: TSkTileMode): TSkIRect;

implementation

uses skia.aaclip, skia.blur_engine, skia.color, skia.effect_shaders, skia.image_shader, skia.paint;

const
  kRoundEpsilon: Single = 1e-3;

type
  TFourFlags = array[0..3] of Boolean;

{ ---- rectangles -------------------------------------------------------------------- }

{ nothing is known about how far it goes }
class function TSkMaybeBounds.Unbounded: TSkMaybeBounds;
begin
  Result.IsKnown := False;
  Result.Rect.SetEmpty;
end;

class function TSkMaybeBounds.Of_(const R: TSkIRect): TSkMaybeBounds;
begin
  Result.IsKnown := True;
  Result.Rect := R;
end;

function SkDefaultFilterSampling: TSkSampling;
begin
  Result := TSkSampling.Make(kSkFilterLinear);
end;

function SkFilterRoundOut(const R: TSkRect): TSkIRect;
begin
  { a tiny part over a border does not need another pixel }
  Result := R.MakeInset(kRoundEpsilon, kRoundEpsilon).RoundOut;
end;

function SkFilterRoundIn(const R: TSkRect): TSkIRect;
begin
  { a side that is almost at a border counts as there }
  Result := R.MakeOutset(kRoundEpsilon, kRoundEpsilon).RoundIn;
end;

function SkFilterCeil(X: Single): LongInt;
begin
  Result := SkCeilToInt(X - kRoundEpsilon);
end;

{ L and R may be the wrong way round, and T and B }
function RoundOutward(L, T, R, B: Double): TSkIRect;
var
  Kept: Double;
begin
  { a mirrored rectangle has its sides the wrong way round }
  if L > R then
  begin
    Kept := L;
    L := R;
    R := Kept;
  end;
  if T > B then
  begin
    Kept := T;
    T := B;
    B := Kept;
  end;
  { a tiny bit beyond a whole number is not another pixel }
  Result := TSkIRect.MakeLTRB(DoubleSaturateToInt(SkFloor(Double(L + kRoundEpsilon))),
    DoubleSaturateToInt(SkFloor(Double(T + kRoundEpsilon))), DoubleSaturateToInt(SkCeil(Double(R - kRoundEpsilon))),
    DoubleSaturateToInt(SkCeil(Double(B - kRoundEpsilon))));
end;

function SkMapFilterRect(const R: TSkIRect; const M: TSkMatrix): TSkIRect;
begin
  { nothing stays nothing }
  if R.IsEmpty then
    Result := TSkIRect.MakeEmpty
  else if M.IsScaleTranslate then
    { with doubles, so that whole numbers stay whole }
    Result := RoundOutward(Double(M.ScaleX) * R.Left + M.TransX, Double(M.ScaleY) * R.Top + M.TransY,
      Double(M.ScaleX) * R.Right + M.TransX, Double(M.ScaleY) * R.Bottom + M.TransY)
  else
    Result := SkFilterRoundOut(M.MapRect(TSkRect.Make(R)));
end;

function MapRect(const R: TSkRect; const M: TSkMatrix): TSkRect;
begin
  if R.IsEmpty then
    Result := TSkRect.MakeEmpty
  else
    Result := M.MapRect(R);
end;

{ False if the matrix can't be undone }
function InverseMapRect(const M: TSkMatrix; const R: TSkRect; out Mapped: TSkRect): Boolean;
var
  Inverse: TSkMatrix;
  SX, SY: Single;
begin
  Mapped := TSkRect.MakeEmpty;
  { nothing stays nothing }
  if R.IsEmpty then
    Exit(True);
  if M.IsScaleTranslate then
  begin
    { made flat, so there is no way back }
    if (M.ScaleX = 0) or (M.ScaleY = 0) then
      Exit(False);
    { undone step by step, which is more exact than with a matrix }
    Mapped := TSkRect.MakeLTRB(R.Left - M.TransX, R.Top - M.TransY, R.Right - M.TransX, R.Bottom - M.TransY);
    if not M.IsTranslate then
    begin
      SX := Single(1) / M.ScaleX;
      SY := Single(1) / M.ScaleY;
      Mapped.SetLTRB(Mapped.Left * SX, Mapped.Top * SY, Mapped.Right * SX, Mapped.Bottom * SY);
      { mirrored }
      Mapped.Sort;
    end;
    Exit(True);
  end;
  Result := M.Invert(Inverse);
  if Result then
    Mapped := Inverse.MapRect(R);
end;

{ the same with whole pixels }
function SkInverseMapFilterRect(const M: TSkMatrix; const R: TSkIRect; out Mapped: TSkIRect): Boolean;
var
  F: TSkRect;
begin
  Mapped := TSkIRect.MakeEmpty;
  if R.IsEmpty then
    Exit(True);
  if M.IsScaleTranslate then
  begin
    if (M.ScaleX = 0) or (M.ScaleY = 0) then
      Exit(False);
    { with doubles, for the same reason as above }
    Mapped := RoundOutward((R.Left - Double(M.TransX)) / M.ScaleX, (R.Top - Double(M.TransY)) / M.ScaleY,
      (R.Right - Double(M.TransX)) / M.ScaleX, (R.Bottom - Double(M.TransY)) / M.ScaleY);
    Exit(True);
  end;
  Result := InverseMapRect(M, TSkRect.Make(R), F);
  if Result then
    Mapped := SkFilterRoundOut(F);
end;

{ the row or column of Src that is nearest to Dst, or the part of Src beside it }
function ClosestDisjointEdge(const Src, Dst: TSkIRect): TSkIRect;

  procedure Fit(var First, Last: LongInt; DstFirst, DstLast: LongInt);
  begin
    { before, after or partly within }
    if Last <= DstFirst then
      First := Last - 1
    else if First >= DstLast then
      Last := First + 1
    else
    begin
      First := SkPin(First, DstFirst, DstLast);
      Last := SkPin(Last, DstFirst, DstLast);
    end;
  end;

begin
  { the part of Src that Dst can show }
  if Src.IsEmpty or Dst.IsEmpty then
    Exit(TSkIRect.MakeEmpty);
  { for both directions }
  Result := Src;
  Fit(Result.Left, Result.Right, Dst.Left, Dst.Right);
  Fit(Result.Top, Result.Bottom, Dst.Top, Dst.Bottom);
end;

function SkRelevantSubset(const Src, Dst: TSkIRect; Mode: TSkTileMode): TSkIRect;
begin
  Result := Src;
  { what is not seen is left out, but the edge goes on if the mode says so }
  if (Mode in [kSkTileDecal, kSkTileClamp]) and not Result.Intersect(Dst) then
    if Mode = kSkTileDecal then
      Result := TSkIRect.MakeEmpty
    else
      Result := ClosestDisjointEdge(Src, Dst);
end;

{ of each side of what M makes of A, whether B is on the inner side: top, right, bottom, left }
function QuadContainsRectMask(const M: TSkMatrix; const A, B: TSkRect; Tolerance: Single): TFourFlags;
var
  X, Y, W: array[0..3] of Single;
  LA, LB, LC: array[0..3] of Single;
  I, J: LongInt;
  Sign: Single;
  Inner: TSkRect;

  function IsInside(PX, PY: Single): Boolean;
  begin
    { which side of the line the point is on }
    Result := Single(Sign * Single(Single(Single(LA[I] * PX) + Single(LB[I] * PY)) + LC[I])) >= 0;
  end;

begin
  for I := 0 to 3 do
    Result[I] := False;
  if A.IsEmpty then
    Exit;
  { the four corners, around the rectangle }
  X[0] := A.Left; X[1] := A.Right; X[2] := A.Right; X[3] := A.Left;
  Y[0] := A.Top; Y[1] := A.Top; Y[2] := A.Bottom; Y[3] := A.Bottom;
  J := 0;
  for I := 0 to 3 do
  begin
    { where they are, before the division by W }
    W[I] := Single(M[6] * X[I]) + Single(M[7] * Y[I]) + M[8];
    LA[I] := Single(M[0] * X[I]) + Single(M[1] * Y[I]) + M[2];
    Y[I] := Single(M[3] * X[I]) + Single(M[4] * Y[I]) + M[5];
    X[I] := LA[I];
    if W[I] < 0 then
      Inc(J);
  end;
  { all of it is behind }
  if J = 4 then
    Exit;
  for I := 0 to 3 do
  begin
    J := (I + 1) and 3;
    { the lines between each two corners }
    LA[I] := Single(Y[I] * W[J]) - Single(W[I] * Y[J]);
    LB[I] := Single(W[I] * X[J]) - Single(X[I] * W[J]);
    LC[I] := Single(X[I] * Y[J]) - Single(Y[I] * X[J]);
  end;
  { mirrored, so the inner side is the other one }
  if Single(LA[0] * LB[1]) - Single(LB[0] * LA[1]) < 0 then
    Sign := -1
  else
    Sign := 1;
  { a tiny part over the edge does not count }
  Inner := B.MakeInset(Tolerance, Tolerance);
  { each side is asked for by itself }
  for I := 0 to 3 do
    Result[I] := IsInside(Inner.Left, Inner.Top) and IsInside(Inner.Right, Inner.Top) and
      IsInside(Inner.Right, Inner.Bottom) and IsInside(Inner.Left, Inner.Bottom);
end;

{ whether all of B is within A }
function QuadContainsRect(const M: TSkMatrix; const A, B: TSkRect): Boolean;
var
  Sides: TFourFlags;
begin
  Sides := QuadContainsRectMask(M, A, B, kRoundEpsilon);
  Result := Sides[0] and Sides[1] and Sides[2] and Sides[3];
end;

{ ---- matrices ---------------------------------------------------------------------- }

{ along which axes it moves by whole pixels and does no more }
procedure FindAlignedAxes(const M: TSkMatrix; out AlongX, AlongY: Boolean; out X, Y: LongInt);
var
  Inverse, TX, TY: Single;

  function IsNear(A, B: Single): Boolean;
  begin
    Result := SkNearlyEqual(A, B, kRoundEpsilon);
  end;

begin
  AlongX := False;
  AlongY := False;
  X := 0;
  Y := 0;
  { the last number divides all others }
  Inverse := Single(1) / M[8];
  TX := SkRound(M[2] * Inverse);
  TY := SkRound(M[5] * Inverse);
  { with perspective it moves by a different amount everywhere }
  if not IsNear(M[6] * Inverse, 0) or not IsNear(M[7] * Inverse, 0) then
    Exit;
  { no scale, and a whole number of pixels }
  AlongX := IsNear(1, M[0] * Inverse) and IsNear(0, M[1] * Inverse) and IsNear(TX, M[2] * Inverse);
  AlongY := IsNear(0, M[3] * Inverse) and IsNear(1, M[4] * Inverse) and IsNear(TY, M[5] * Inverse);
  { only if both hold }
  if AlongX and AlongY then
  begin
    X := FloatSaturateToInt(TX);
    Y := FloatSaturateToInt(TY);
  end;
end;

function IsWholeTranslation(const M: TSkMatrix; out X, Y: LongInt): Boolean; overload;
var
  AlongX, AlongY: Boolean;
begin
  FindAlignedAxes(M, AlongX, AlongY, X, Y);
  Result := AlongX and AlongY;
end;

function IsWholeTranslation(const M: TSkMatrix): Boolean; overload;
var
  X, Y: LongInt;
begin
  Result := IsWholeTranslation(M, X, Y);
end;

{ how much larger an area becomes at P; less than 0 if that cannot be said }
function DifferentialAreaScale(const M: TSkMatrix; const P: TSkPoint): Single;
var
  Q: TSkPoint3;
  J: array[0..8] of Double;
  Denominator, Determinant: Double;
begin
  Q := TSkPoint3.Make(P.X, P.Y, 1);
  { how the place changes when P does, as a determinant }
  M.MapHomogeneousPoints(@Q, @Q, 1);
  { behind the eye }
  if Q.Z < kSkScalarNearlyZero then
    Exit(-1);
  J[0] := Q.X; J[1] := Q.Y; J[2] := Q.Z;
  J[3] := M[0]; J[4] := M[3]; J[5] := M[6];
  J[6] := M[1]; J[7] := M[4]; J[8] := M[7];
  Determinant := J[0] * (J[4] * J[8] - J[5] * J[7]) + J[1] * (J[5] * J[6] - J[3] * J[8]) +
    J[2] * (J[3] * J[7] - J[4] * J[6]);
  Denominator := 1.0 / Q.Z;
  Denominator := Denominator * Denominator * Denominator;
  Result := Abs(Single(Determinant * Denominator));
end;

{ M is Scaling and then PostScaling }
procedure DecomposeTransform(const M: TSkMatrix; const Center: TSkPoint; out PostScaling: TSkMatrix;
  out SX, SY: Single);
var
  Scale: Single;
begin
  { a scale and the rest, if that is possible }
  if M.DecomposeScale(SX, SY, PostScaling) then
    Exit;
  { or the same scale both ways, as large as it looks at that place }
  Scale := DifferentialAreaScale(M, Center);
  if (Scale >= 0) and SkIsFinite(Scale) and not SkNearlyZero(Scale) then
    Scale := Sqrt(Scale)
  else
    Scale := 1;
  { the scale is taken out of the matrix again }
  PostScaling := M;
  PostScaling.PreScale(Single(1) / Scale, Single(1) / Scale);
  SX := Scale;
  SY := Scale;
end;

{ ---- TSkFilterMapping -------------------------------------------------------------- }

function TSkFilterMapping.DecomposeCTM(const CTM: TSkM44; Capability: TSkMatrixCapability;
  const Center: TSkPoint): Boolean;
var
  Rest: TSkMatrix;
  SX, SY: Single;
  Flat: TSkMatrix;
begin
  { filters work on flat pictures }
  Flat := CTM.AsM33;
  LayerToDevice := TSkM44.Identity;
  ParamToLayer := TSkM44.Identity;
  { the filter can't do more than move, so all the rest is done afterwards }
  if Capability = kSkCanTranslate then
    LayerToDevice := CTM
  { it can do all of it }
  else if (Capability = kSkCanAll) or Flat.IsScaleTranslate then
    ParamToLayer := CTM
  else
  begin
    { only the scale is for the filter }
    DecomposeTransform(Flat, Center, Rest, SX, SY);
    ParamToLayer := TSkM44.Scale(SX, SY);
    LayerToDevice := CTM;
    LayerToDevice.PreScale(Single(1) / SX, Single(1) / SY);
  end;
  { false if it can't be undone }
  Result := LayerToDevice.Invert(DeviceToLayer);
end;

function TSkFilterMapping.AdjustLayerSpace(const M: TSkM44): Boolean;
var
  Inverse: TSkM44;
begin
  Result := M.Invert(Inverse);
  if not Result then
    Exit;
  { the layer changes, but both ends stay where they are }
  ParamToLayer.PostConcat(M);
  DeviceToLayer.PostConcat(M);
  LayerToDevice.PreConcat(Inverse);
end;

{ from the numbers of the page to the pixels of the layer }
function TSkFilterMapping.RectToLayer(const R: TSkRect): TSkRect;
begin
  Result := MapRect(R, ParamToLayer.AsM33);
end;

function TSkFilterMapping.PointToLayer(const P: TSkPoint): TSkPoint;
begin
  Result := ParamToLayer.AsM33.MapPoint(P);
end;

{ a direction has no place }
function TSkFilterMapping.VectorToLayer(X, Y: Single): TSkPoint;
begin
  Result := ParamToLayer.AsM33.MapVector(X, Y);
end;

{ how wide and high it gets }
function TSkFilterMapping.SizeToLayer(X, Y: Single): TSkPoint;
var
  M: TSkMatrix;
begin
  M := ParamToLayer.AsM33;
  if M.IsScaleTranslate then
  begin
    { as long as the sides are straight, each is just larger }
    Result := M.MapVector(X, Y);
    Result.SetXY(Abs(Result.X), Abs(Result.Y));
  end
  else
    { or else how long each has become }
    Result.SetXY(M.MapVector(X, 0).Length, M.MapVector(0, Y).Length);
end;

function TSkFilterMapping.MatrixToLayer(const M: TSkMatrix): TSkMatrix;
var
  Layer: TSkMatrix;
begin
  { back to the filter, then what is wanted, and to the layer again }
  Layer := ParamToLayer.AsM33;
  if not Layer.Invert(Result) then
    Result := TSkMatrix.Identity;
  Result.PostConcat(M);
  Result.PostConcat(Layer);
end;

function TSkFilterMapping.DeviceRectToLayer(const R: TSkIRect): TSkIRect;
begin
  Result := SkMapFilterRect(R, DeviceToLayer.AsM33);
end;

{ ---- TSkFilterSurface -------------------------------------------------------------- }

class function TSkFilterSurface.Make(const Bounds: TSkIRect; Boundary: TSkPixelBoundary;
  Layer: PSkMatrix): TSkFilterSurface;
var
  Padded: TSkIRect;
begin
  if Bounds.IsEmpty then
    Exit(nil);
  { one more pixel around it if something is known of the edge }
  Padded := Bounds;
  if Boundary <> kSkBoundaryUnknown then
  begin
    Padded.Outset(1, 1);
    { numbers too large to add one }
    if (Padded.Left >= Bounds.Left) or (Padded.Right <= Bounds.Right) or (Padded.Top >= Bounds.Top) or
      (Padded.Bottom <= Bounds.Bottom) then
      Exit(nil);
  end;
  Result := TSkFilterSurface.Create;
  Result.FBounds := Padded;
  Result.FBoundary := Boundary;
  Result.FBitmap.Allocate(Padded.Width, Padded.Height);
  { the edge is not drawn on, so it stays empty }
  if Boundary = kSkBoundaryTransparent then
    Result.FClip := TSkRasterClip.Make(Bounds.MakeOffset(-Padded.Left, -Padded.Top))
  else
    Result.FClip := TSkRasterClip.Make(Result.FBitmap.Pixmap.Bounds);
  Result.Draw.Dst := Result.FBitmap.Pixmap;
  Result.Draw.Clip := @Result.FClip;
  { places are those of the layer }
  Result.Draw.CTM := TSkMatrix.Translate(-Padded.Left, -Padded.Top);
  if Layer <> nil then
    Result.Draw.CTM.PreConcat(Layer^);
end;

function TSkFilterSurface.Snap: TSkFilterResult;
begin
  Result := Default(TSkFilterResult);
  if Self = nil then
    Exit;
  { the picture and where it is }
  Result := TSkFilterResult.Make(FBitmap, FBounds.Left, FBounds.Top);
  if FBoundary <> kSkBoundaryUnknown then
  begin
    { the edge does not belong to the picture, but it is known what it is }
    Result := Result.InsetByPixel;
    Result.FBoundary := FBoundary;
  end;
  Free;
end;

function TSkFilterSurface.Pixels(out Left, Top: LongInt): TSkPixmap;
begin
  Left := FBounds.Left;
  Top := FBounds.Top;
  Result := FBitmap.Pixmap;
end;

{ ---- TSkFilterResult --------------------------------------------------------------- }

class function TSkFilterResult.Make(const Bitmap: TSkBitmap; Left, Top: LongInt): TSkFilterResult;
begin
  { nothing is made of an empty picture }
  Result := Default(TSkFilterResult);
  if Bitmap.IsEmpty then
    Exit;
  Result.FBacking := Bitmap;
  Result.FSubset := Bitmap.Pixmap.Bounds;
  Result.FBoundary := kSkBoundaryUnknown;
  Result.FSampling := SkDefaultFilterSampling;
  { nothing around it }
  Result.FTileMode := kSkTileDecal;
  Result.FTransform := TSkMatrix.Translate(Left, Top);
  { so far it is the whole picture }
  Result.FLayerBounds := Result.FSubset.MakeOffset(Left, Top);
end;

function TSkFilterResult.IsEmpty: Boolean;
begin
  Result := FBacking.IsEmpty;
end;

function TSkFilterResult.Width: LongInt;
begin
  Result := FSubset.Right - FSubset.Left;
end;

function TSkFilterResult.Height: LongInt;
begin
  Result := FSubset.Bottom - FSubset.Top;
end;

{ without the row of pixels around it }
function TSkFilterResult.InsetByPixel: TSkFilterResult;
var
  X, Y: LongInt;
begin
  { the first pixel is moved by one as well }
  IsWholeTranslation(FTransform, X, Y);
  Result := Subset(X, Y, FLayerBounds.MakeOutset(-1, -1), False);
end;

function TSkFilterResult.InsetForSaveLayer: TSkFilterResult;
begin
  if IsEmpty then
    Exit(Self);
  { the edge was only there to be smooth }
  Result := InsetByPixel;
  Result.FBoundary := kSkBoundaryTransparent;
end;

function TSkFilterResult.IsClampedToTransparent(Analysis: TSkBoundsAnalysis): Boolean;
begin
  { the edge is there and transparent, so reading it is as good as nothing }
  Result := (FTileMode = kSkTileDecal) and (FBoundary = kSkBoundaryTransparent) and
    not (kSkNeedsDecalInLayer in Analysis);
end;

{ what has to be watched for when this is drawn into Dst }
function TSkFilterResult.Analyze(const Extra: TSkMatrix; const Dst: TSkIRect; Scope: TSkBoundsScope): TSkBoundsAnalysis;
var
  Fills, AlongX, AlongY, IsAligned, Leaks, IsPadded, NeedsCrop, IsLinear, HasScales, IsAsked: Boolean;
  Centers, Image, Safe: TSkRect;
  Net: TSkMatrix;
  Radius, Least, Most, Epsilon: Single;
  X, Y, I: LongInt;
  Sides, AtEdge: TFourFlags;

  function FindScales: Boolean;
  begin
    { only worked out if it is needed }
    if not IsAsked then
      HasScales := Net.MinMaxScales(Least, Most);
    IsAsked := True;
    Result := HasScales;
  end;

begin
  Result := [];
  IsAsked := False;
  HasScales := False;
  { is there something outside of the picture as well? }
  Fills := (FTileMode <> kSkTileDecal) or SkFilterAffectsTransparentBlack(FColorFilter);
  Centers := TSkRect.Make(Dst);
  { the bounds don't cover all that will be drawn }
  if not QuadContainsRect(Extra, TSkRect.Make(FLayerBounds), TSkRect.Make(Dst)) then
  begin
    NeedsCrop := Fills;
    if not Fills then
      { a picture that stays within the bounds need not be cut }
      NeedsCrop := not FLayerBounds.Contains(SkMapFilterRect(TSkIRect.MakeWH(Width, Height), FTransform));
    if NeedsCrop then
    begin
      Include(Result, kSkNeedsLayerCrop);
      Centers.Intersect(TSkRect.Make(SkMapFilterRect(FLayerBounds, Extra)));
    end;
  end;
  Image := TSkRect.MakeWH(Width, Height);
  { the picture on the device }
  Net := TSkMatrix.Concat(Extra, FTransform);
  FindAlignedAxes(Net, AlongX, AlongY, X, Y);
  IsAligned := AlongX and AlongY;
  { mixing at the edge would take pixels that do not belong to it }
  Leaks := (Scope <> kSkScopeRescale) and (FTileMode = kSkTileDecal) and not FSampling.IsNearest and not IsAligned;
  { how far around a place pixels are read }
  if FSampling.IsCubic then
    Radius := 1.5
  else
    Radius := 0.5;
  Safe := Image.MakeInset(Radius, Radius);
  IsLinear := FSampling = SkDefaultFilterSampling;
  { rounding may read a little more }
  if IsLinear and not IsAligned then
  begin
    Epsilon := kRoundEpsilon;
    if AlongX then
      Safe.Inset(0, Epsilon)
    else if AlongY then
      Safe.Inset(Epsilon, 0)
    else
      Safe.Inset(Epsilon, Epsilon);
  end;
  IsPadded := FBoundary <> kSkBoundaryUnknown;
  { does the picture cover all of it? }
  if Leaks then
    HasScales := QuadContainsRect(Net, Safe, Centers)
  else
    HasScales := QuadContainsRect(Net, Image, Centers);
  if not HasScales then
  begin
    { no, so what is beside it matters }
    Include(Result, kSkDstNotCovered);
    if Fills then
      Include(Result, kSkFillsLayer);
    { smooth edges are half a pixel wide in the picture; that is too much or too little if it is
      made larger or smaller }
    if Leaks and not (FindScales and SkNearlyEqual(Least, 1, Single(0.2)) and SkNearlyEqual(Most, 1, Single(0.2))) then
    begin
      Include(Result, kSkNeedsDecalInLayer);
      if FBoundary = kSkBoundaryTransparent then
        IsPadded := False;
    end;
  end;
  if Scope = kSkScopeDeferred then
    Exit;
  { often the picture can be drawn as it is }
  if (Scope = kSkScopeCanDrawDirectly) and not (kSkFillsLayer in Result) then
  begin
    if (IsLinear or FSampling.IsNearest) and IsAligned or IsPadded and IsClampedToTransparent(Result) and IsLinear then
      Exit;
    if IsPadded and (IsLinear or FSampling.IsNearest) and FindScales and (Least >= 1) and
      (Single(Width * Least) >= 1) and (Single(Height * Least) >= 1) then
      Exit;
  end;
  { the edge may be read too }
  if IsPadded then
    Safe.Outset(1, 1);
  { places are in the middle of pixels }
  Centers.Inset(0.5, 0.5);
  Sides := QuadContainsRectMask(Net, Safe, Centers, kRoundEpsilon);
  { beyond the end of the bitmap nothing else can be read }
  AtEdge[0] := FSubset.Top = 0;
  AtEdge[1] := FSubset.Right = FBacking.Pixmap.Width;
  AtEdge[2] := FSubset.Bottom = FBacking.Pixmap.Height;
  AtEdge[3] := FSubset.Left = 0;
  { a repeated picture goes on at the other side, so both have to be ends }
  if FTileMode in [kSkTileRepeat, kSkTileMirror] then
    for I := 0 to 1 do
    begin
      AtEdge[I] := AtEdge[I] and AtEdge[I + 2];
      AtEdge[I + 2] := AtEdge[I];
    end;
  { where something else could be read, the shader has to watch the edges }
  for I := 0 to 3 do
    if not Sides[I] and not AtEdge[I] then
      Include(Result, kSkNeedsShaderTiling);
end;

function TSkFilterResult.ImageOf(Outset: LongInt): ISkImage;
var
  Part: TSkBitmap;
begin
  Part := FBacking;
  { the same pixels, only another part of them }
  Part.Pixmap := Part.Pixmap.Subset(FSubset.MakeOutset(Outset, Outset));
  Result := SkMakeImage(Part);
end;

procedure TSkFilterResult.UpdateTileMode(Mode: TSkTileMode; const Desired: TSkIRect);
begin
  if IsEmpty then
    Exit;
  FTileMode := Mode;
  { what is repeated fills all that is wanted }
  if Mode <> kSkTileDecal then
    FLayerBounds := Desired;
end;

{ if all that is seen is one of the repetitions: how to come to it }
function FindPeriod(Mode: TSkTileMode; const Crop, Output: TSkIRect; out M: TSkMatrix): Boolean;
var
  Width, Height, L, T, R, B, TX, TY: Double;
  SX, SY: Single;
begin
  Result := False;
  if Mode in [kSkTileClamp, kSkTileDecal] then
    Exit;
  Width := Double(Crop.Right) - Crop.Left;
  Height := Double(Crop.Bottom) - Crop.Top;
  { which of the repetitions the output lies in }
  L := SkFloor(Double((Output.Left - Double(Crop.Left)) / Width));
  T := SkFloor(Double((Output.Top - Double(Crop.Top)) / Height));
  R := SkCeil(Double((Output.Right - Double(Crop.Left)) / Width));
  B := SkCeil(Double((Output.Bottom - Double(Crop.Top)) / Height));
  { more than one is seen }
  if (R - L > 1) or (B - T > 1) then
    Exit;
  SX := 1;
  SY := 1;
  TX := -Double(Crop.Left);
  TY := -Double(Crop.Top);
  { every other one is mirrored }
  if Mode = kSkTileMirror then
  begin
    { below 0 nothing is turned round: Skia looks for what is left over, and that is negative }
    if (L > 0) and (Frac(L / 2) <> 0) then
    begin
      SX := -1;
      TX := Width - TX;
    end;
    if (T > 0) and (Frac(T / 2) <> 0) then
    begin
      SY := -1;
      TY := Height - TY;
    end;
  end;
  { moved by so many whole pictures }
  TX := TX + L * Width + Crop.Left;
  TY := TY + T * Height + Crop.Top;
  { too large for a whole number }
  if (DoubleSaturateToInt(TX) <> TX) or (DoubleSaturateToInt(TY) <> TY) then
    Exit;
  M := TSkMatrix.ScaleTranslate(SX, SY, TX, TY);
  Result := True;
end;

function TSkFilterResult.ApplyCrop(const Desired, Crop: TSkIRect; Mode: TSkTileMode): TSkFilterResult;
var
  { Result may be the one that this is asked of }
  Made: TSkFilterResult;
  Content, Fitted: TSkIRect;
  M: TSkMatrix;
  HasTransparent, IsDoubleClamp: Boolean;
  X, Y: LongInt;
begin
  Made := Default(TSkFilterResult);
  if Crop.IsEmpty64 or Desired.IsEmpty64 or IsEmpty then
    Exit(Made);
  Content := Crop;
  { of the picture only what is in the crop is left }
  if not Content.Intersect(FLayerBounds) then
    Exit(Made);
  { of the crop only what matters for the output }
  Fitted := SkRelevantSubset(Crop, Desired, Mode);
  if not Content.Intersect(Fitted) then
    Exit(Made);
  { a single copy is seen, so moving it will do }
  if FindPeriod(Mode, Fitted, Desired, M) then
    Exit(ApplyTransform(Desired, M, SkDefaultFilterSampling));
  HasTransparent := False;
  { nothing around it, so the crop may be smaller }
  if Mode = kSkTileDecal then
    Fitted := Content
  else if Fitted.Contains(Desired) then
  begin
    { nothing outside is seen }
    Mode := kSkTileDecal;
    Fitted := Desired;
  end
  else if not Content.Contains(Fitted) then
  begin
    { transparent pixels are among those that are repeated }
    HasTransparent := True;
    { one transparent pixel around is enough, as that one goes on }
    if (FTileMode = kSkTileDecal) and (Mode = kSkTileClamp) then
    begin
      Content.Outset(1, 1);
      Fitted.Intersect(Content);
    end;
  end;
  IsDoubleClamp := (FTileMode = kSkTileClamp) and (Mode = kSkTileClamp);
  { only another part of the same pixels }
  if not HasTransparent and IsWholeTranslation(FTransform, X, Y) and (IsDoubleClamp or
    not (kSkFillsLayer in Analyze(TSkMatrix.Identity, Fitted, kSkScopeDeferred))) then
  begin
    Made := Subset(X, Y, Fitted, IsDoubleClamp);
    Made.UpdateTileMode(Mode, Desired);
    if (Made.FBoundary = kSkBoundaryInitialized) or (Mode <> kSkTileDecal) then
      Made.FBoundary := kSkBoundaryUnknown;
  end
  { the picture stays, and only less of it is shown }
  else if Mode = kSkTileDecal then
  begin
    Made := Self;
    Made.FLayerBounds := Fitted;
  end
  { pixels are needed to be repeated }
  else
  begin
    Made := Resolve(Fitted, True);
    Made.UpdateTileMode(Mode, Desired);
  end;
  Result := Made;
end;

function TSkFilterResult.ApplyColorFilter(const Desired: TSkIRect; const Filter: ISkColorFilter): TSkFilterResult;
var
  { Result may be the one that this is asked of }
  Made: TSkFilterResult;
  Bounds: TSkIRect;
  Surface: TSkFilterSurface;
  Paint: TSkPaint;
begin
  { none changes nothing }
  if Filter = nil then
    Exit(Self);
  Made := Default(TSkFilterResult);
  if Desired.IsEmpty64 then
    Exit(Made);
  Bounds := FLayerBounds;
  { colours come even where nothing was }
  if SkFilterAffectsTransparentBlack(Filter) then
  begin
    if IsEmpty or not Bounds.Intersect(Desired) then
    begin
      { the same colour everywhere }
      Surface := TSkFilterSurface.Make(TSkIRect.MakeXYWH(Desired.Left, Desired.Top, 1, 1), kSkBoundaryInitialized);
      if Surface <> nil then
      begin
        Paint.Color := TSkColor4f.Create(0, 0, 0, 0);
        Paint.ColorFilter := Filter;
        Paint.BlendMode := kSkBlendSrc;
        Surface.Draw.DrawPaint(Paint);
      end;
      Made := Surface.Snap;
      { the edge is repeated as far as needed }
      Made.UpdateTileMode(kSkTileClamp, Desired);
      Exit(Made);
    end;
    if kSkNeedsLayerCrop in Analyze(TSkMatrix.Identity, Desired, kSkScopeDeferred) then
    begin
      { with a transparent edge, which is what goes on outside }
      Bounds.Outset(1, 1);
      Bounds.Intersect(Desired);
      Made := Resolve(Bounds, True);
      Made.FColorFilter := Filter;
      Made.UpdateTileMode(kSkTileClamp, Desired);
      Exit(Made);
    end;
    { the bounds end nowhere now }
    Bounds := Desired;
  end
  { nothing of it is wanted }
  else if IsEmpty or not TSkIRect.Intersects(Bounds, Desired) then
    Exit(Made);
  { only remembered, and done when the picture is drawn }
  Made := Self;
  Made.FLayerBounds := Bounds;
  Made.FColorFilter := SkComposeColorFilters(Filter, FColorFilter);
  Result := Made;
end;

{ whether both can be done at once, and how }
function MergeSampling(const Current: TSkSampling; CurrentIsWhole: Boolean; var Next: TSkSampling;
  NextIsWhole: Boolean): Boolean;

  function IsLinear(const S: TSkSampling): Boolean;
  begin
    Result := not S.IsCubic and (S.Filter = kSkFilterLinear);
  end;

begin
  { the same curve, or one that is as smooth }
  if Current.IsCubic and (IsLinear(Next) or Next.IsCubic and (Current.B = Next.B) and (Current.C = Next.C)) then
  begin
    { the earlier curve does for both }
    Next := Current;
    Exit(True);
  end;
  if Next.IsCubic then
    Exit(IsLinear(Current));
  if Current.IsCubic then
    { a curve and then only a move by whole pixels }
    Exit(CurrentIsWhole);
  if IsLinear(Current) and IsLinear(Next) then
    Exit(True);
  { the second one does not mix, and the first one moved nothing by parts }
  if (Next.Filter = kSkFilterNearest) and CurrentIsWhole then
    Exit(True);
  Result := (Current.Filter = kSkFilterNearest) and NextIsWhole;
  if Result then
    Next := Current;
end;

function TSkFilterResult.ApplyTransform(const Desired: TSkIRect; const M: TSkMatrix;
  const Sampling: TSkSampling): TSkFilterResult;
var
  { Result may be the one that this is asked of }
  Made: TSkFilterResult;
  Unused: TSkMatrix;
  CurrentIsWhole, NextIsWhole, IsCropped: Boolean;
  Next: TSkSampling;
  Needed: TSkIRect;
begin
  Made := Default(TSkFilterResult);
  { nothing there, or made flat }
  if IsEmpty or Desired.IsEmpty64 or not M.Invert(Unused) then
    Exit(Made);
  CurrentIsWhole := IsWholeTranslation(FTransform);
  NextIsWhole := IsWholeTranslation(M);
  { moved by whole pixels nothing is mixed }
  if NextIsWhole then
    Next := SkDefaultFilterSampling
  else
    Next := Sampling;
  { cut before it is turned, the edge would not be straight }
  IsCropped := not NextIsWhole and (kSkNeedsLayerCrop in Analyze(M, Desired, kSkScopeDeferred));
  { both can be done at once later }
  if not IsCropped and MergeSampling(FSampling, CurrentIsWhole, Next, NextIsWhole) then
    Made := Self
  else
  begin
    { pixels are made now, and only those that will be needed }
    if SkInverseMapFilterRect(M, Desired, Needed) then
      Made := Resolve(Needed);
    if Made.IsEmpty then
      Exit(Default(TSkFilterResult));
  end;
  Made.FSampling := Next;
  Made.FTransform.PostConcat(M);
  Made.FLayerBounds := SkMapFilterRect(Made.FLayerBounds, M);
  { all of it has gone out of what is wanted }
  if not TSkIRect.Intersects(Made.FLayerBounds, Desired) then
    Made := Default(TSkFilterResult);
  Result := Made;
end;

function TSkFilterResult.Resolve(Bounds: TSkIRect; KeepsBounds: Boolean): TSkFilterResult;
var
  X, Y: LongInt;
  Surface: TSkFilterSurface;
begin
  if IsEmpty or not KeepsBounds and not Bounds.Intersect(FLayerBounds) then
    Exit(Default(TSkFilterResult));
  { a part of the same pixels will do }
  if (FColorFilter = nil) and (FTileMode = kSkTileDecal) and not KeepsBounds and
    IsWholeTranslation(FTransform, X, Y) then
    Exit(Subset(X, Y, Bounds, False));
  { the bounds have to stay exactly, so no edge is put around }
  if KeepsBounds then
    Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryUnknown)
  else
    Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryTransparent);
  if Surface <> nil then
    DrawOn(Surface.Draw, False, kSkBlendSrcOver, False);
  Result := Surface.Snap;
end;

function TSkFilterResult.Subset(OriginX, OriginY: LongInt; const Bounds: TSkIRect;
  ClampIfDisjoint: Boolean): TSkFilterResult;
var
  { Result may be the one that this is asked of }
  Made: TSkFilterResult;
  Image, Safe: TSkIRect;
begin
  { where the picture is, moved by whole pixels }
  Image := TSkIRect.MakeXYWH(OriginX, OriginY, Width, Height);
  if ClampIfDisjoint then
    Image := SkRelevantSubset(Image, Bounds, kSkTileClamp)
  else
    Image := SkRelevantSubset(Image, Bounds, kSkTileDecal);
  Made := Default(TSkFilterResult);
  if Image.IsEmpty64 then
    Exit(Made);
  Made.FBacking := FBacking;
  { the same place in the bitmap }
  Made.FSubset := Image.MakeOffset(FSubset.Left - OriginX, FSubset.Top - OriginY);
  Made.FSampling := SkDefaultFilterSampling;
  Made.FTileMode := kSkTileDecal;
  Made.FTransform := TSkMatrix.Translate(Image.Left, Image.Top);
  Made.FLayerBounds := Image;
  Made.FColorFilter := FColorFilter;
  Made.FBoundary := kSkBoundaryUnknown;
  { what was known of the edge is still true if the edge is the same }
  if Made.FSubset = FSubset then
    Made.FBoundary := FBoundary
  else
  begin
    { there are pixels of the picture all around the smaller part }
    Safe := FSubset;
    if FBoundary = kSkBoundaryUnknown then
      Safe.Outset(-1, -1);
    if not Safe.IsEmpty and Safe.Contains(Made.FSubset) then
      Made.FBoundary := kSkBoundaryInitialized;
  end;
  Result := Made;
end;

procedure TSkFilterResult.Draw(const Mapping: TSkFilterMapping; const Target: TSkDraw; Mode: TSkBlendMode);
var
  D: TSkDraw;
begin
  { a copy, so that the caller keeps its own }
  D := Target;
  { the canvas has its own matrix, which plays no part here }
  D.CTM := Mapping.LayerToDevice.AsM33;
  DrawOn(D, True, Mode, Mode <> kSkBlendSrcOver);
end;

{ draws with the matrix and the clip of Target }
procedure TSkFilterResult.DrawOn(const Target: TSkDraw; KeepsState: Boolean; Mode: TSkBlendMode; HasMode: Boolean);
var
  Paint: TSkPaint;
  Affects, IsAligned: Boolean;
  Scope: TSkBoundsScope;
  Analysis: TSkBoundsAnalysis;
  Bounds: TSkIRect;
  Clip: TSkRasterClip;
  D: TSkDraw;
  Sampling: TSkSampling;
  M: TSkMatrix;
begin
  { does drawing nothing change what is there? }
  Affects := HasMode and SkBlendAffectsTransparentBlack(Mode);
  if IsEmpty then
  begin
    { nothing, but that changes what is there }
    if Affects then
    begin
      Paint.Color := TSkColor4f.Create(0, 0, 0, 0);
      Paint.BlendMode := Mode;
      Target.DrawPaint(Paint);
    end;
    Exit;
  end;
  if Affects then
    Scope := kSkScopeShaderOnly
  else
    Scope := kSkScopeCanDrawDirectly;
  { decides how careful the drawing has to be }
  Analysis := Analyze(Target.CTM, Target.Clip^.Bounds, Scope);
  D := Target;
  if kSkNeedsLayerCrop in Analysis then
  begin
    if Affects then
    begin
      { the edge can't be cut by a clip, so pixels are made first }
      if SkInverseMapFilterRect(Target.CTM, Target.Clip^.Bounds, Bounds) then
        Resolve(Bounds).DrawOn(Target, KeepsState, Mode, HasMode);
      Exit;
    end;
    { the clip does the cutting }
    Clip := Target.Clip^;
    Clip.Op(TSkRect.Make(FLayerBounds), Target.CTM, kSkClipIntersect, True);
    D.Clip := @Clip;
  end;
  IsAligned := IsWholeTranslation(FTransform) and IsWholeTranslation(Target.CTM);
  Sampling := FSampling;
  { on whole pixels nothing has to be mixed }
  if (Sampling = SkDefaultFilterSampling) and IsAligned then
    Sampling := TSkSampling.Make(kSkFilterNearest);
  Paint.BlendMode := Mode;
  { all of the target changes, so the picture is drawn as a colour for everything }
  if (kSkFillsLayer in Analysis) or Affects and (kSkDstNotCovered in Analysis) then
  begin
    { the target was empty, so nothing needs to be mixed }
    if not KeepsState and not HasMode then
      Paint.BlendMode := kSkBlendSrc;
    Paint.Shader := ShaderView(Sampling, Analysis);
    D.DrawPaint(Paint);
    Exit;
  end;
  { the filter of colours is done while drawing }
  Paint.ColorFilter := FColorFilter;
  M := TSkMatrix.Concat(D.CTM, FTransform);
  if IsClampedToTransparent(Analysis) and (FSampling = SkDefaultFilterSampling) then
  begin
    { its transparent edge makes it smooth }
    if not KeepsState and not HasMode then
      Paint.BlendMode := kSkBlendSrc;
    M.PreTranslate(-1, -1);
    D.CTM := M;
    D.DrawBitmap(ImageOf(1), TSkMatrix.Identity, TSkRect.MakeWH(Width + 2, Height + 2), Sampling, Paint);
  end
  else
  begin
    { no edge of its own, so the drawing makes it smooth }
    Paint.AntiAlias := True;
    D.CTM := M;
    D.DrawBitmap(ImageOf(0), TSkMatrix.Identity, TSkRect.MakeWH(Width, Height), Sampling, Paint);
  end;
end;

{ the picture as something that others can draw with }
function TSkFilterResult.AsShader(const Extra: TSkSampling; IsNonTrivial, IsRepeated: Boolean;
  const Bounds: TSkIRect): ISkShader;
var
  CurrentIsWhole, NeedsResolve: Boolean;
  Analysis: TSkBoundsAnalysis;
  Sampling: TSkSampling;
  Mode: TSkBlendMode;
  Resolved: TSkFilterResult;
begin
  Result := nil;
  if IsEmpty then
    Exit;
  { the matrix only moves it }
  CurrentIsWhole := IsWholeTranslation(FTransform);
  Analysis := Analyze(TSkMatrix.Identity, Bounds, kSkScopeShaderOnly);
  Sampling := Extra;
  { the filter would be asked again for each time the shader is }
  NeedsResolve := IsRepeated and (FColorFilter <> nil) and (not FColorFilter.IsBlend(Mode) or (Mode > kSkBlendScreen));
  if not NeedsResolve then
    NeedsResolve := not MergeSampling(FSampling, CurrentIsWhole, Sampling, not IsNonTrivial) or
      (kSkNeedsLayerCrop in Analysis);
  { places in the middle of pixels need no mixing }
  if (Sampling = SkDefaultFilterSampling) and not IsNonTrivial and (NeedsResolve or CurrentIsWhole) then
    Sampling := TSkSampling.Make(kSkFilterNearest);
  if not NeedsResolve then
    Exit(ShaderView(Sampling, Analysis));
  { with pixels of its own there is less to watch for }
  Resolved := Resolve(Bounds);
  if not Resolved.IsEmpty then
  begin
    Analysis := Resolved.Analyze(TSkMatrix.Identity, Bounds, kSkScopeShaderOnly);
    Result := Resolved.ShaderView(Sampling, Analysis);
  end;
end;

{ the picture, its place, and its edges }
function TSkFilterResult.ShaderView(const Sampling: TSkSampling; Analysis: TSkBoundsAnalysis): ISkShader;
var
  PostDecal, PreDecal: TSkMatrix;
  SX, SY: Single;
  Mode: TSkTileMode;
  Image: TSkRect;
begin
  Image := TSkRect.MakeWH(Width, Height);
  PostDecal := TSkMatrix.Identity;
  PreDecal := FTransform;
  { the soft edge has to be as wide as a pixel of the layer }
  if not FTransform.RectStaysRect and (kSkNeedsDecalInLayer in Analysis) then
  begin
    DecomposeTransform(FTransform, TSkPoint.Make(Image.CenterX, Image.CenterY), PostDecal, SX, SY);
    PreDecal := TSkMatrix.Scale(SX, SY);
  end;
  Mode := FTileMode;
  if (kSkNeedsShaderTiling in Analysis) and IsClampedToTransparent(Analysis) then
  begin
    { the transparent edge goes on for ever }
    PreDecal.PreTranslate(-1, -1);
    Result := SkMakeImageShader(ImageOf(1), kSkTileClamp, kSkTileClamp, Sampling, PreDecal);
  end
  else
  begin
    { nothing outside is seen, or it is cut below }
    if not (kSkDstNotCovered in Analysis) or (kSkNeedsDecalInLayer in Analysis) then
      Mode := kSkTileClamp;
    if kSkNeedsShaderTiling in Analysis then
      Result := SkMakeImageShader(ImageOf(0), Mode, Mode, Sampling, PreDecal)
    else
      { the whole bitmap will do, as nothing beside the part is read }
      Result := SkMakeImageShader(SkMakeImage(FBacking), Mode, Mode, Sampling,
        TSkMatrix.Concat(PreDecal, TSkMatrix.Translate(-FSubset.Left, -FSubset.Top)));
  end;
  if kSkNeedsDecalInLayer in Analysis then
    Result := SkShaderWithLocalMatrix(SkMakeDecalShader(Result, PreDecal.MapRect(Image)), PostDecal);
  if FColorFilter <> nil then
    Result := SkMakeFilterShader(Result, 1, FColorFilter);
end;

{ ---- smaller, and soft ------------------------------------------------------------- }

{ how many times to halve, or nearly so }
function DownscaleSteps(Scale: Single): LongInt;
const
  kMultiPassLimit: Single = 0.9;
var
  Limit: Single;
  Steps: LongInt;
begin
  { how many times smaller, and how many halves make that }
  Steps := FloatSaturateToInt(SkCeil(Single(Single(1) / Scale)));
  Result := 0;
  while (Result < 31) and (Int64(1) shl Result < Steps) do
    Inc(Result);
  if Result = 0 then
    Exit;
  { a last step that is hardly smaller at all is left out }
  if Result = 1 then
    Limit := Single(1) - kRoundEpsilon
  else
    Limit := kMultiPassLimit;
  { so small that nobody sees it }
  if Single(Scale * (Int64(1) shl (Result - 1))) >= Limit then
    Dec(Result);
end;

function RectToRect(const Src, Dst: TSkRect): TSkMatrix;
begin
  Result := TSkM44.RectToRect(Src, Dst).AsM33;
end;

{ makes the picture smaller, for a wide blur }
function TSkFilterResult.Rescale(const Desired: TSkIRect; ScaleX, ScaleY: Single): TSkFilterResult;
var
  Visible, Src, DstPixels: TSkIRect;
  X, Y, StepsX, StepsY, NextX, NextY: LongInt;
  IsAligned, CanDefer: Boolean;
  Analysis: TSkBoundsAnalysis;
  Step, DstStep, Sampled: TSkRect;
  Net: TSkPoint;
  SX, SY, FinalX, FinalY: Single;
  Surface: TSkFilterSurface;
  M: TSkMatrix;
  Paint: TSkPaint;

  function Sized(const M: TSkMatrix): TSkPoint;
  var
    P: TSkPoint;
  begin
    { how large it will be in both directions }
    if M.IsScaleTranslate then
    begin
      P := M.MapVector(ScaleX, ScaleY);
      Exit(TSkPoint.Make(Abs(P.X), Abs(P.Y)));
    end;
    Result := TSkPoint.Make(M.MapVector(ScaleX, 0).Length, M.MapVector(0, ScaleY).Length);
  end;

  { around 0, so that all steps stay in the middle }
  function AboutCenter(const R: TSkRect): TSkRect;
  var
    CX, CY: Single;
  begin
    CX := 0;
    CY := 0;
    { only the direction that gets smaller is taken from its middle }
    if SX <> 1 then
      CX := Single(Single(0.5) * R.Left) + Single(Single(0.5) * R.Right);
    if SY <> 1 then
      CY := Single(Single(0.5) * R.Top) + Single(Single(0.5) * R.Bottom);
    Result := TSkRect.MakeLTRB(Single(R.Left - CX) * SX, Single(R.Top - CY) * SY, Single(R.Right - CX) * SX,
      Single(R.Bottom - CY) * SY);
  end;

begin
  Result := Default(TSkFilterResult);
  { only what will be seen }
  Visible := FLayerBounds;
  if IsEmpty or not Visible.Intersect(Desired) or (ScaleX <= 0) or (ScaleY <= 0) then
    Exit;
  IsAligned := IsWholeTranslation(FTransform, X, Y);
  Analysis := Analyze(TSkMatrix.Identity, Desired, kSkScopeRescale);
  CanDefer := IsAligned and (Analysis * [kSkNeedsLayerCrop, kSkFillsLayer] = []);
  { how often it is made half as large }
  StepsX := DownscaleSteps(ScaleX);
  StepsY := DownscaleSteps(ScaleY);
  { the same size, so nothing has to be drawn }
  if (StepsX = 0) and (StepsY = 0) and CanDefer and (FColorFilter = nil) then
    Exit(Subset(X, Y, Visible, False));
  Src := SkRelevantSubset(Visible, Desired, kSkTileDecal);
  Step := TSkRect.Make(Src);
  if Step.IsEmpty then
    Exit;
  Result := Self;
  if not IsAligned and ((StepsX > 0) or (StepsY > 0)) then
  begin
    { the matrix may make it smaller already }
    Net := Sized(FTransform);
    NextX := High(LongInt);
    NextY := High(LongInt);
    if SkIsFinite(Net.X) then
      NextX := DownscaleSteps(Net.X);
    if SkIsFinite(Net.Y) then
      NextY := DownscaleSteps(Net.Y);
    if (StepsX > 0) and (NextX > StepsX) or (StepsY > 0) and (NextY > StepsY) then
    begin
      { pixels are made first, or too many would be skipped at once }
      Result := Resolve(Src);
      if Result.IsEmpty then
        Exit;
    end;
  end;
  FinalX := 1;
  FinalY := 1;
  if StepsX > 0 then
    FinalX := ScaleX;
  if StepsY > 0 then
    FinalY := ScaleY;
  { half as large each time, and the last step by what is left }
  repeat
    { this direction is done }
    SX := 1;
    if StepsX > 1 then
      SX := 0.5
    else if StepsX = 1 then
      SX := Single(Src.Width * FinalX) / Step.Width;
    SY := 1;
    if StepsY > 1 then
      SY := 0.5
    else if StepsY = 1 then
      SY := Single(Src.Height * FinalY) / Step.Height;
    if StepsX > 0 then
      Dec(StepsX);
    if StepsY > 0 then
      Dec(StepsY);
    { the smaller picture }
    DstStep := AboutCenter(Step);
    DstPixels := SkFilterRoundOut(DstStep);
    { a row of empty pixels around it }
    Surface := TSkFilterSurface.Make(DstPixels, kSkBoundaryTransparent);
    if Surface = nil then
      Exit(Default(TSkFilterResult));
    M := RectToRect(Step, DstStep);
    Analysis := Result.Analyze(M, DstPixels, kSkScopeRescale);
    { the picture before, drawn smaller }
    Paint.Shader := Result.ShaderView(Result.FSampling, Analysis);
    Paint.BlendMode := kSkBlendSrc;
    InverseMapRect(M, TSkRect.Make(DstPixels), Sampled);
    Surface.Draw.CTM.PreConcat(M);
    Surface.Draw.DrawRect(Sampled, Paint);
    Result := Surface.Snap;
    Step := DstStep;
  until (StepsX = 0) and (StepsY = 0);
  { it is drawn larger again later, to fill the same place }
  Result.FTransform.PostConcat(RectToRect(Step, TSkRect.Make(Src)));
  Result.FLayerBounds := Visible;
end;

function TSkFilterResult.Blur(const Desired: TSkIRect; SigmaX, SigmaY: Single): TSkFilterResult;
var
  Output, Wanted, Most: TSkIRect;
  RadiusX, RadiusY: LongInt;
  ScaleX, ScaleY, LowX, LowY: Single;
  Low_: TSkFilterResult;
begin
  Result := Default(TSkFilterResult);
  { a blur reaches three times sigma }
  RadiusX := SkFilterCeil(3 * SigmaX);
  RadiusY := SkFilterCeil(3 * SigmaY);
  Output := Desired;
  if not Output.Intersect(FLayerBounds.MakeOutset(RadiusX, RadiusY)) or Output.IsEmpty then
    Exit;
  ScaleX := 1;
  ScaleY := 1;
  { too wide to be done exactly, so on a smaller picture }
  if SigmaX > kSkMaxBlurSigma then
    ScaleX := kSkMaxBlurSigma / SigmaX;
  if SigmaY > kSkMaxBlurSigma then
    ScaleY := kSkMaxBlurSigma / SigmaY;
  Low_ := Rescale(Output.MakeOutset(RadiusX, RadiusY), ScaleX, ScaleY);
  if Low_.IsEmpty then
    Exit;
  { how wide the blur is on the smaller picture }
  LowX := SkMin(SigmaX * Single(Single(1) / Low_.FTransform[0]), kSkMaxBlurSigma);
  LowY := SkMin(SigmaY * Single(Single(1) / Low_.FTransform[4]), kSkMaxBlurSigma);
  Most := TSkIRect.MakeWH(Low_.Width, Low_.Height);
  if not SkInverseMapFilterRect(Low_.FTransform, Output, Wanted) then
    Exit;
  { as far as something can be seen of it }
  Most.Outset(SkFilterCeil(3 * LowX), SkFilterCeil(3 * LowY));
  Wanted := SkRelevantSubset(Most, Wanted, kSkTileDecal);
  if Wanted.IsEmpty then
    Exit;
  { one more on every side, to mix pixels with }
  Wanted.Outset(1, 1);
  Result := TSkFilterResult.Make(SkBlurPixels(LowX, LowY, Low_.ImageOf(0).Pixmap, Wanted), Wanted.Left, Wanted.Top);
  if Result.IsEmpty then
    Exit;
  Result := Result.InsetByPixel;
  { and back to its size }
  Result.FTransform.PostConcat(Low_.FTransform);
  Output := Desired;
  if not Output.Intersect(SkMapFilterRect(TSkIRect.MakeWH(Result.Width, Result.Height), Result.FTransform)) then
    Output := TSkIRect.MakeEmpty;
  Result.FLayerBounds := Output;
  Result.FTileMode := kSkTileDecal;
end;

{ ---- from one to the next ---------------------------------------------------------- }

function TSkFilterCache.Find(Filter: Pointer; const Desired: TSkIRect; Source: LongInt;
  out R: TSkFilterResult): Boolean;
var
  I: LongInt;
begin
  { the same filter, the same source and the same place }
  for I := 0 to FCount - 1 do
    if (FEntries[I].Filter = Filter) and (FEntries[I].Source = Source) and (FEntries[I].Desired = Desired) then
    begin
      R := FEntries[I].Result_;
      Exit(True);
    end;
  Result := False;
end;

procedure TSkFilterCache.Add(Filter: Pointer; const Desired: TSkIRect; Source: LongInt; const R: TSkFilterResult);
begin
  { room for a few more }
  if FCount = Length(FEntries) then
    SetLength(FEntries, FCount * 2 + 8);
  FEntries[FCount].Filter := Filter;
  FEntries[FCount].Desired := Desired;
  FEntries[FCount].Source := Source;
  FEntries[FCount].Result_ := R;
  Inc(FCount);
end;

{ the same, but for another part of the layer }
function TSkFilterContext.WithDesired(const R: TSkIRect): TSkFilterContext;
begin
  Result := Self;
  Result.Desired := R;
end;

{ the same, but with another picture }
function TSkFilterContext.WithSource(const R: TSkFilterResult): TSkFilterContext;
begin
  Result := Self;
  Result.Source := R;
  if Cache <> nil then
  begin
    { another source, so earlier results don't fit any more }
    Inc(Cache.FSources);
    Result.SourceNumber := Cache.FSources;
  end;
end;

function SkFilterResultOfShader(const Context: TSkFilterContext; const Shader: ISkShader;
  Dither: Boolean): TSkFilterResult;
var
  Surface: TSkFilterSurface;
  Paint: TSkPaint;
  Layer: TSkMatrix;
begin
  Layer := Context.Mapping.ParamToLayer.AsM33;
  { dots would show at an edge that is put around }
  if Dither then
    Surface := TSkFilterSurface.Make(Context.Desired, kSkBoundaryUnknown, @Layer)
  else
    Surface := TSkFilterSurface.Make(Context.Desired, kSkBoundaryTransparent, @Layer);
  if Surface <> nil then
  begin
    Paint.Shader := Shader;
    Paint.Dither := Dither;
    Paint.BlendMode := kSkBlendSrc;
    Surface.Draw.DrawPaint(Paint);
  end;
  Result := Surface.Snap;
end;

function SkDrawFilterShader(const Shader: ISkShader; const Bounds: TSkIRect): TSkFilterResult;
var
  Surface: TSkFilterSurface;
  Paint: TSkPaint;
begin
  { no shader draws nothing }
  if Shader = nil then
    Exit(Default(TSkFilterResult));
  { pixel by pixel, without a matrix }
  Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryTransparent);
  if Surface <> nil then
  begin
    Paint.Shader := Shader;
    Paint.BlendMode := kSkBlendSrc;
    Surface.Draw.DrawPaint(Paint);
  end;
  Result := Surface.Snap;
end;

{ one picture over the other }
function SkMergeFilterResults(const Inputs: TSkFilterResults; const Desired: TSkIRect): TSkFilterResult;
var
  Bounds: TSkIRect;
  Surface: TSkFilterSurface;
  I: LongInt;
begin
  { a single one stays as it is }
  if Length(Inputs) = 1 then
    Exit(Inputs[0]);
  Bounds := TSkIRect.MakeEmpty;
  { large enough for all of them }
  for I := 0 to High(Inputs) do
    Bounds.Join(Inputs[I].FLayerBounds);
  if not Bounds.Intersect(Desired) then
    Exit(Default(TSkFilterResult));
  Surface := TSkFilterSurface.Make(Bounds, kSkBoundaryTransparent);
  if Surface <> nil then
    for I := 0 to High(Inputs) do
      Inputs[I].DrawOn(Surface.Draw, True, kSkBlendSrcOver, False);
  Result := Surface.Snap;
end;

end.
