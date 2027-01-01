{ blink.layer_drawing - draws layers, each in tiles, and puts them together. After Chromium 150's
  cc/trees/draw_property_utils.cc, cc/layers/{picture_layer_impl,solid_color_layer_impl,render_surface_impl}.cc,
  cc/layers/tile_based_layer_impl.h, cc/tiles/{picture_layer_tiling,tile_size_calculator}.cc,
  cc/tiles/tiling_coverage_iterator.h, cc/base/tiling_data.cc, cc/raster/raster_source.cc and
  components/viz/service/display/software_renderer.cc. Copyright 2010-2026 The Chromium Authors. BSD licence, see
  LICENSE. Pascal version copyright (c) 2026 Andrew Christison.
  What is different here:
  - in Chromium layers become tiles that are kept, and lists of pieces that another process puts together. Here one
    layer after the other is drawn, tile by tile, on what is there already; tiles outside of the window are never made;
  - nothing is animated, and the page is as large as its author wants it;
  - a mask for what is seen through a filter has to be where it belongs by whole pixels;
  - a page in another process has no layer. There is a hole in the picture of the page around it, and the browser puts
    that of the other page behind it;
  - what lies in another plane is not sorted by its distance. }
unit blink.layer_drawing;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.matrix, skia.pixmap, blink.paint_artifact, blink.property_tree_manager;

type
  { A place in a picture for that of another process, which this one must not have. Nothing is drawn there but what lies
    above the other picture. So all comes out right if Behind is drawn first, then the other one, and then this. }
  TPictureHole = record
    { which frame }
    Id: Int64;
    { from the frame, which is Width times Height, to pixels }
    Matrix: TSkMatrix;
    Width, Height: Single;
    Opacity: Single;
    { the pixels that it can touch, and what was there before. Without Area nothing of it can be seen }
    Area: TRect;
    Behind: TSkBitmap;
  end;
  { in the order in which they were drawn }
  TPictureHoles = array of TPictureHole;
  PPictureHoles = ^TPictureHoles;

  { Keeps the tiles that were drawn, for the next picture of the same page. Then only those with something new in them
    are drawn again, and when the page is scrolled those that come into sight. What a tile shows is known by a number
    that stands for all steps that draw in it. }
  TTileCache = class
  private type
    TTile = record
      Key: QWord;
      Pixels: TSkBitmap;
      { in which picture it was used last }
      Used: LongWord;
    end;
  private
    FTiles: array of TTile;
    FCount: LongInt;
    { open addressing: the place of a tile in FTiles, plus 1; 0 is an empty slot. Its size is a power of two }
    FSlots: array of LongInt;
    FPicture: LongWord;
    FBytes: SizeInt;
    procedure Rehash;
    function Find(Key: QWord; out Pixels: TSkBitmap): Boolean;
    procedure Add(Key: QWord; const Pixels: TSkBitmap);
    { a picture is done: what is too much goes, that which was not used for longest first }
    procedure EndPicture;
  public
    { how much may be kept, in bytes. What the last picture needed stays in any case }
    Limit: SizeInt;
    { of the last picture: how many tiles were drawn, and how many were there already }
    Drawn, Found: LongInt;
    property Count: LongInt read FCount;
    constructor Create;
  end;

{ Target is as large as the window, or a part of it whose corner is at X and Y. Cache may be nil. Scale says how many
  pixels of Target one unit of the page has: 2 on most screens with small pixels. Letters and pictures are then drawn
  that much finer, not made larger afterwards }
procedure DrawLayers(Tree: TLayerTree; const Target: TSkPixmap; Cache: TTileCache = nil; Scale: Single = 1;
  Holes: PPictureHoles = nil; X: LongInt = 0; Y: LongInt = 0);
{ all from the beginning: finds the layers too }
procedure DrawArtifact(Artifact: TPaintArtifact; const Target: TSkPixmap; Cache: TTileCache = nil; Scale: Single = 1;
  Holes: PPictureHoles = nil; X: LongInt = 0; Y: LongInt = 0);

implementation

uses
  Math, base.content_hash, base.threading.worker_pool, cc.paint_image, cc.paint_op_buffer, gfx.transform,
  skia.blend_mode,
    skia.canvas, skia.color,
  skia.draw, skia.image, skia.image_filter_types, skia.image_shader, skia.m44, skia.paint, skia.path,
  skia.rect, skia.rrect, skia.shader, blink.compositor_filter_operations, blink.paint_property_nodes,
  blink.heap, blink.pending_layer;

type
  { what a tree of layers is drawn on. Its pixels are those of Content }
  TSurface = class
  private
    FEffect: TLayerEffect;
    FTarget: TSurface;
    { pixels of it for one of its transform }
    FScale: TVector2dF;
    FToTarget, FToScreen: TTransform;
    { what the pixels of the target are off by, so that letters keep their places between the pixels of the window }
    FShift: TVector2dF;
    FOpacity: Single;
    { in the space of the target }
    FIsClipped, FHasCorners: Boolean;
    FClipRect: TRect;
    FCorners: TSkRRect;
    { what is cut off by it is cut off from all that is drawn on it }
    FCommonClip: TClipNode;
    FContent: TRect;
    { only while it is drawn on }
    FPixels: TSkBitmap;
    FCanvas: TSkCanvas;
  public
    destructor Destroy; override;
  end;

  { how a layer is drawn on its surface }
  TPlacing = record
    Layer: TCompositedLayer;
    Surface: TSurface;
    IsShown, IsClipped, HasCorners: Boolean;
    ToTarget, ToScreen: TTransform;
    ClipRect, VisibleRect: TRect;
    Corners: TSkRRect;
    Opacity: Single;
    BlendMode: TSkBlendMode;
  end;
  PPlacing = ^TPlacing;

  { moving after making larger }
  TAxisTransform = record
    ScaleX, ScaleY, X, Y: Single;
    function MapRect(const R: TRectF): TRectF;
    function InverseMapRect(const R: TRectF): TRectF;
  end;

  { cuts something into pieces that overlap by a pixel on each side }
  TTiling = record
    Whole: TRect;
    { of the largest piece }
    Width, Height: LongInt;
    CountX, CountY: LongInt;
    procedure Init(const AWhole: TRect);
    { AWhole consists of whole tiles }
    procedure InitGrid(const AWhole: TRect);
    function BoundsWithBorder(I, J: LongInt): TRect;
  end;

  { does the work for one picture of the window. First it finds where all goes, then it draws }
  TLayerDrawing = class
  private
    FTree: TLayerTree;
    FCache: TTileCache;
    FWindow: TRect;
    { pixels of the window for one unit of the page }
    FWindowScale: Single;
    { the first is that of the window }
    FSurfaces: array of TSurface;
    FPlacings: array of TPlacing;
    { those that are drawn on, each the target of the next }
    FOpen: array of TSurface;
    { where to write down the places for others. nil: nobody wants to know }
    FHoles: PPictureHoles;
    FWindowPixels: TSkPixmap;
    function SurfaceOf(Effect: TLayerEffect): TSurface;
    function ToScreen(Node: TTransformNode): TTransform;
    function ToTarget(Node: TTransformNode; Surface: TSurface): TTransform;
    function AccumulatedClip(Clip: TClipNode; Surface: TSurface; out R: TRectF): Boolean;
    function ClipOnScreen(Clip: TClipNode): TRectF;
    function FindCorners(Effect: TLayerEffect; OfSurface: Boolean; Target: TSurface; out Corners: TSkRRect): Boolean;
    procedure FindScale(Surface: TSurface);
    procedure Leave(Surface: TSurface; Clip: TClipNode);
    procedure Place(Surface: TSurface);
    procedure PlaceLayer(var P: TPlacing);
    procedure FindContent(Surface: TSurface);
    { also if nothing is drawn on it }
    function IsShown(Surface: TSurface): Boolean;
    procedure SwitchTo(Surface: TSurface);
    procedure DrawSurface(Surface: TSurface);
    procedure DrawLayer(const P: TPlacing);
    procedure DrawSolid(const P: TPlacing);
    procedure DrawTiles(const P: TPlacing);
    procedure DrawWithHoles(const P: TPlacing);
    procedure MakeHole(const P: TPlacing; Canvas: TSkCanvas; Id: Int64; const Area: TSkRect);
    function DrawMask(Layer: TCompositedLayer; Surface: TSurface; out X, Y: LongInt): TSkBitmap;
  public
    constructor Create(ATree: TLayerTree; const ATarget: TSkPixmap; AScale: Single; X, Y: LongInt);
    destructor Destroy; override;
    procedure Draw;
  end;

const
  { how large a tile is that is kept, with the pixels that it shares with its neighbours }
  kGridTile = 256;
  { so much may be wrong because of rounding }
  kClipError: Single = 0.00001;

{ --- helpers --- }

{ a rectangle that is a tiny bit too large does not get another row of pixels }
function EnclosingClipRect(const R: TRectF): TRect; inline;
begin
  Result := ToEnclosingRectIgnoringError(R, kClipError);
end;

{ a filter spreads Inside over Around. What may spread into Inside? }
function SpreadBack(const Inside, Around: TRect): TRect;
begin
  Result := TRect.Bounds(Min(Inside.X, Inside.X + Inside.Right - Around.Right),
    Min(Inside.Y, Inside.Y + Inside.Bottom - Around.Bottom), Max(Inside.Right, Inside.Right + Inside.X - Around.X),
    Max(Inside.Bottom, Inside.Bottom + Inside.Y - Around.Y));
end;

{ the smallest whole rectangle that has all of R after M }
function MapEnclosing(const M: TTransform; const R: TRect): TRect;
begin
  Result := ToEnclosingRect(M.MapRect(TRectF.Create(R)));
end;

{ made larger or smaller, and then to whole pixels outwards }
function ScaleToEnclosing(const R: TRect; Scale: Single): TRect;
var
  F: TRectF;
begin
  if Scale = 1 then
    Exit(R);
  F := TRectF.Create(Single(R.X * Scale), Single(R.Y * Scale), Single(R.Width * Scale), Single(R.Height * Scale));
  Result := ToEnclosingRect(F);
end;

function SkRectOf(const R: TRect): TSkRect; overload; inline;
begin
  Result := TSkRect.MakeXYWH(R.X, R.Y, R.Width, R.Height);
end;

function SkRectOf(const R: TRectF): TSkRect; overload; inline;
begin
  Result := TSkRect.MakeXYWH(R.X, R.Y, R.Width, R.Height);
end;

{ something can be seen even if nothing is drawn with it }
function MakesContent(Effect: TLayerEffect): Boolean; inline;
begin
  Result := (Effect.Filters <> nil) and Effect.Filters.HasReferenceFilter;
end;

{ how much larger it makes things. False: that depends on the place }
function ScaleOf(const M: TTransform; out Scale: TVector2dF): Boolean;
var
  W: Single;

  { how long a step along this axis becomes }
  function OnAxis(Column: LongInt): Single;
  var
    A, B, C: Double;
  begin
    A := M.GetRC(0, Column);
    B := M.GetRC(1, Column);
    C := M.GetRC(2, Column);
    { most matrices only move along one axis; then no root is needed, and nothing is rounded }
    if (B = 0) and (C = 0) then
      Exit(Abs(A));
    if (A = 0) and (C = 0) then
      Exit(Abs(B));
    if (A = 0) and (B = 0) then
      Exit(Abs(C));
    Result := Sqrt(A * A + B * B + C * C);
  end;

begin
  Scale := TVector2dF.Create(1, 1);
  { with perspective each place has its own scale }
  if (M.GetRC(3, 0) <> 0) or (M.GetRC(3, 1) <> 0) then
    Exit(False);
  W := M.GetRC(3, 3);
  if not IsNormalSingle(W) then
    Exit(False);
  W := Single(1) / W;
  Scale := TVector2dF.Create(Single(OnAxis(0) * W), Single(OnAxis(1) * W));
  Result := True;
end;

{ both leave everything between the same pixels: then the place between them counts for one only }
function PixelAlignment(const Screen, Target: TTransform; out Shift: TVector2dF): Boolean;
const
  kScaleError: Single = 0.001 / 10000;
  kPixelError: Single = 0.001;
var
  A, B: TVector2dF;

  { only what is after the point; also right below 0 }
  function Part(F: Single): Single;
  begin
    Result := F - Floor(F);
  end;

begin
  Shift := TVector2dF.Create(0, 0);
  { one that turns something cannot have its pixels in the same places }
  if not Screen.IsScaleOrTranslation or not Target.IsScaleOrTranslation then
    Exit(False);
  A := Screen.To2dScale;
  B := Target.To2dScale;
  { the same size is needed }
  if (Abs(Single(A.X - B.X)) > kScaleError) or (Abs(Single(A.Y - B.Y)) > kScaleError) then
    Exit(False);
  A := Screen.To2dTranslation;
  B := Target.To2dTranslation;
  { and the same place between two pixels }
  if (Abs(Single(Part(A.X) - Part(B.X))) > kPixelError) or (Abs(Single(Part(A.Y) - Part(B.Y))) > kPixelError) then
    Exit(False);
  Shift := TVector2dF.Create(Part(A.X), Part(A.Y));
  Result := True;
end;

function TAxisTransform.MapRect(const R: TRectF): TRectF;
begin
  Result := TRectF.Create(Single(Single(R.X * ScaleX) + X), Single(Single(R.Y * ScaleY) + Y),
    Single(R.Width * ScaleX), Single(R.Height * ScaleY));
end;

{ the way back }
function TAxisTransform.InverseMapRect(const R: TRectF): TRectF;
begin
  Result := TRectF.Create(Single(Single(R.X - X) * Single(1 / ScaleX)), Single(Single(R.Y - Y) * Single(1 / ScaleY)),
    Single(R.Width * Single(1 / ScaleX)), Single(R.Height * Single(1 / ScaleY)));
end;

{ --- TTiling --- }

{ chooses the size of the tiles as Chromium does without a graphics card }
procedure TTiling.Init(const AWhole: TRect);
const
  { the usual tile, the one for small layers, and what sizes are rounded up to }
  kTile = 256;
  kUntiled = 512;
  kRoundUp = 64;

  { a small layer needs no full tile }
  function SizeFor(Size, Most: LongInt): LongInt;
  begin
    Result := Most;
    if Size < Most then
      Result := Min((Size + kRoundUp - 1) div kRoundUp * kRoundUp, Most);
  end;

  { two of its pixels are shared with its neighbours, so each further tile adds that much less }
  function CountFor(Size, Tile: LongInt): LongInt;
  begin
    if Tile <= 2 then
      Exit(Ord((Tile > 0) and (Size <= Tile)));
    Result := Max(1, 1 + (Size - 3) div (Tile - 2));
  end;

begin
  Whole := AWhole;
  Width := kTile;
  Height := kTile;
  { thin layers get longer tiles, as they need few of them }
  if Whole.Width < Width then
    Height := kUntiled;
  if Whole.Height < Height then
    Width := kUntiled;
  { and a small one is a single tile }
  if (Whole.Width < kUntiled) and (Whole.Height < kUntiled) then
  begin
    Width := kUntiled;
    Height := kUntiled;
  end;
  Width := SizeFor(Whole.Width, Width);
  Height := SizeFor(Whole.Height, Height);
  CountX := CountFor(Whole.Width, Width);
  CountY := CountFor(Whole.Height, Height);
end;

procedure TTiling.InitGrid(const AWhole: TRect);
begin
  Whole := AWhole;
  Width := kGridTile;
  Height := kGridTile;
  CountX := (Whole.Width - 2) div (Width - 2);
  CountY := (Whole.Height - 2) div (Height - 2);
end;

{ where the tile in column I and row J is, with the pixels that it shares }
function TTiling.BoundsWithBorder(I, J: LongInt): TRect;
var
  X, Y: LongInt;
begin
  X := (Width - 2) * I;
  Y := (Height - 2) * J;
  Result := TRect.Create(Whole.X + X, Whole.Y + Y, Min(Width, Whole.Width - X), Min(Height, Whole.Height - Y));
end;

{ --- TSurface --- }

destructor TSurface.Destroy;
begin
  FCanvas.Free;
  inherited;
end;

{ --- TLayerDrawing: where things are --- }

{ the first surface is the window itself, so its pixels are the ones that were given }
constructor TLayerDrawing.Create(ATree: TLayerTree; const ATarget: TSkPixmap; AScale: Single; X, Y: LongInt);
var
  S: TSurface;
begin
  inherited Create;
  FTree := ATree;
  FWindow := TRect.Create(X, Y, ATarget.Width, ATarget.Height);
  FWindowPixels := ATarget;
  FWindowScale := AScale;
  S := TSurface.Create;
  S.FEffect := ATree.Root;
  S.FScale := TVector2dF.Create(AScale, AScale);
  S.FToTarget := TTransform.Translation(0, 0);
  S.FToScreen := S.FToTarget;
  S.FShift := TVector2dF.Create(0, 0);
  S.FOpacity := 1;
  S.FCommonClip := ATree.Root.Clip;
  S.FContent := FWindow;
  S.FCanvas := TSkCanvas.Create(ATarget);
  FSurfaces := [S];
  FOpen := [S];
end;

destructor TLayerDrawing.Destroy;
var
  I: LongInt;
begin
  for I := 0 to High(FSurfaces) do
    FSurfaces[I].Free;
  inherited;
end;

{ from the space of Node to pixels of the window }
function TLayerDrawing.ToScreen(Node: TTransformNode): TTransform;
begin
  SourceToDestinationProjection(Node, FTree.Root.Transform, Result);
  if FWindowScale <> 1 then
    Result.PostScale(FWindowScale, FWindowScale);
end;

{ from the space of Node to pixels of Surface }
function TLayerDrawing.ToTarget(Node: TTransformNode; Surface: TSurface): TTransform;
begin
  SourceToDestinationProjection(Node, Surface.FEffect.Transform, Result);
  { a surface may have more or fewer pixels than its space has units }
  if (Surface.FScale.X <> 1) or (Surface.FScale.Y <> 1) then
    Result.PostScale(Surface.FScale.X, Surface.FScale.Y);
end;

{ finds how many pixels a surface should have, so that it is sharp in the window }
procedure TLayerDrawing.FindScale(Surface: TSurface);
begin
  Surface.FToScreen := ToScreen(Surface.FEffect.Transform);
  ScaleOf(Surface.FToScreen, Surface.FScale);
  { whole numbers only, since small steps would be seen when it grows }
  if Surface.FEffect.Reason = kScaleSurface then
    Surface.FScale := TVector2dF.Create(Ceil(Surface.FScale.X), Ceil(Surface.FScale.Y));
end;

{ the surface that something with Effect is drawn on }
function TLayerDrawing.SurfaceOf(Effect: TLayerEffect): TSurface;
var
  I: LongInt;
  Target: TSurface;
begin
  { effects without a surface are done together with what they are in }
  while not Effect.HasSurface do
    Effect := Effect.Parent;
  for I := High(FSurfaces) downto 0 do
    if FSurfaces[I].FEffect = Effect then
      Exit(FSurfaces[I]);
  Target := SurfaceOf(Effect.Parent);
  Result := TSurface.Create;
  Result.FEffect := Effect;
  Result.FTarget := Target;
  Result.FCommonClip := Effect.Clip;
  FindScale(Result);
  { the later ones lie on the earlier ones }
  SetLength(FSurfaces, Length(FSurfaces) + 1);
  FSurfaces[High(FSurfaces)] := Result;
end;

{ something with Clip is drawn on Surface, which may be cut off by more than that }
procedure TLayerDrawing.Leave(Surface: TSurface; Clip: TClipNode);
begin
  { the clip that all share is moved outwards as long as something is not in it }
  while Surface <> nil do
  begin
    Clip := CommonAncestor(Clip, Surface.FCommonClip);
    if Clip = Surface.FCommonClip then
      Exit;
    Surface.FCommonClip := Clip;
    Surface := Surface.FTarget;
  end;
end;

{ all that is not cut off from Surface as a whole. False: nothing is cut off }
function TLayerDrawing.AccumulatedClip(Clip: TClipNode; Surface: TSurface; out R: TRectF): Boolean;
var
  Around: TSurface;
  Last, Node: TClipNode;
  One: TRectF;
begin
  { goes out to a surface whose own clip still holds for this one }
  Around := Surface;
  while (Around.FTarget <> nil) and ((Around.FCommonClip <> Around.FEffect.Clip)
    or (CommonAncestor(Around.FEffect.Clip, Clip) <> Around.FEffect.Clip)) do
    Around := Around.FTarget;
  Last := Around.FEffect.Clip;
  R := TRectF.Create(0, 0, 0, 0);
  Result := False;
  { all clips between the two are put together }
  Node := Clip;
  while (Node <> nil) and (Node <> Last) do
  begin
    { one that only marks a filter cuts nothing off }
    if Node.MovingFilter = nil then
    begin
      One := ToTarget(Node.Space, Surface).MapRect(Node.PaintRect.Rect);
      if Result then
        R.Intersect(One)
      else
        R := One;
      Result := True;
    end;
    Node := Node.Parent;
  end;
  { nothing is left, and it should have no size below 0 }
  if R.IsEmpty then
    R := TRectF.Create(0, 0, 0, 0);
end;

{ in pixels of the window; more than that is never seen }
function TLayerDrawing.ClipOnScreen(Clip: TClipNode): TRectF;
var
  M: TTransform;
  Inside, Around: TRect;
begin
  { the outermost one is the window }
  if Clip.Parent = nil then
    Exit(TRectF.Create(FWindow));
  Result := ClipOnScreen(Clip.Parent);
  if Clip.MovingFilter = nil then
  begin
    M := ToScreen(Clip.Space);
    Result.Intersect(M.MapRect(Clip.PaintRect.Rect));
    Exit;
  end;
  { what the filter brings into it is needed too }
  if not SourceToDestinationProjection(FTree.Root.Transform, Clip.MovingFilter.Space, M) then
    Exit;
  { from pixels to units of the page comes before that }
  if FWindowScale <> 1 then
    M.Scale(1 / FWindowScale, 1 / FWindowScale);
  { the way back through the filter: what is needed around the part that can be seen }
  Inside := EnclosingClipRect(M.MapRect(Result));
  Around := SpreadBack(Inside, Clip.MovingFilter.MapRect(Inside));
  M := ToScreen(Clip.MovingFilter.Space);
  Result.Union(M.MapRect(TRectF.Create(Around)));
end;

{ the round corners for something with Effect, in pixels of Target. Those of a surface are for it as a whole }
function TLayerDrawing.FindCorners(Effect: TLayerEffect; OfSurface: Boolean; Target: TSurface; out Corners: TSkRRect):
  Boolean;
var
  E: TLayerEffect;
begin
  Result := False;
  E := Effect;
  { looks for the nearest effect with round corners, but not beyond the surface }
  while not E.HasCorners do
  begin
    if E.HasSurface and (not OfSurface or (E <> Effect)) then
      Exit;
    E := E.Parent;
    if (E = nil) or (E = Target.FEffect) and not E.HasCorners then
      Exit;
  end;
  if not OfSurface and Effect.HasSurface then
    Exit;
  Result := E.Corners.Transform(ToTarget(E.CornersSpace, Target).ToSkMatrix, Corners) and not Corners.Rect.IsEmpty;
end;

{ everything about how a surface is drawn on its target }
procedure TLayerDrawing.Place(Surface: TSurface);
var
  Node: TClipNode;
  E: TLayerEffect;
  R: TRectF;
begin
  Surface.FToTarget := ToTarget(Surface.FEffect.Transform, Surface.FTarget);
  { its pixels are taken back to the size that they stand for }
  Surface.FToTarget.Scale(1 / Surface.FScale.X, 1 / Surface.FScale.Y);
  Surface.FToTarget.PostTranslate(Surface.FTarget.FShift.X, Surface.FTarget.FShift.Y);
  Surface.FShift := TVector2dF.Create(0, 0);
  { if possible its pixels lie just on those of the target, so nothing is blurred }
  if (Surface.FEffect.Reason <> kScaleSurface)
    and PixelAlignment(Surface.FToScreen, Surface.FToTarget, Surface.FShift) then
    Surface.FToTarget.Translate(-Surface.FShift.X, -Surface.FShift.Y);

  { the opacity of all effects in between that have no surface themselves }
  Surface.FOpacity := Surface.FEffect.Opacity;
  E := Surface.FEffect.Parent;
  while not E.HasSurface do
  begin
    Surface.FOpacity := Surface.FOpacity * E.Opacity;
    E := E.Parent;
  end;

  Surface.FHasCorners := FindCorners(Surface.FEffect, True, Surface.FTarget, Surface.FCorners);
  if Surface.FHasCorners then
    Surface.FCorners.Offset(Surface.FTarget.FShift.X, Surface.FTarget.FShift.Y);

  { a clip that all share can be done once for the whole surface }
  Node := Surface.FCommonClip;
  while (Node <> nil) and (Node <> Surface.FTarget.FCommonClip) and (Node.MovingFilter <> nil) do
    Node := Node.Parent;
  Surface.FIsClipped := (Node <> nil) and (Node <> Surface.FTarget.FCommonClip)
    and AccumulatedClip(Surface.FCommonClip, Surface.FTarget, R);
  if Surface.FIsClipped then
  begin
    R.Offset(Surface.FTarget.FShift);
    Surface.FClipRect := EnclosingClipRect(R);
  end;
end;

{ the same for a layer: its place, its opacity, its corners and its clip }
procedure TLayerDrawing.PlaceLayer(var P: TPlacing);
var
  L: TCompositedLayer;
  R: TRectF;
  E: TLayerEffect;
  Back: TTransform;
  Shown: TRect;
begin
  L := P.Layer;
  P.ToTarget := ToTarget(L.Transform, P.Surface);
  P.ToTarget.Translate(L.Offset.X, L.Offset.Y);
  P.ToTarget.PostTranslate(P.Surface.FShift.X, P.Surface.FShift.Y);
  P.ToScreen := ToScreen(L.Transform);
  P.ToScreen.Translate(L.Offset.X, L.Offset.Y);

  P.Opacity := 1;
  P.BlendMode := kSkBlendSrcOver;
  E := L.Effect;
  if not E.HasSurface then
    { only its own effect can mix it with what is behind it; the others have a surface for that }
    P.BlendMode := E.BlendMode;
  while not E.HasSurface do
  begin
    P.Opacity := P.Opacity * E.Opacity;
    E := E.Parent;
  end;

  P.HasCorners := FindCorners(L.Effect, False, P.Surface, P.Corners);
  if P.HasCorners then
    P.Corners.Offset(P.Surface.FShift.X, P.Surface.FShift.Y);

  P.IsClipped := AccumulatedClip(L.Clip, P.Surface, R);
  if P.IsClipped then
  begin
    R.Offset(P.Surface.FShift);
    P.ClipRect := EnclosingClipRect(R);
  end;

  { at first all of it could be seen }
  P.VisibleRect := TRect.Create(0, 0, L.Size.Width, L.Size.Height);
  { without a way back it was pressed flat, and nothing of it is seen }
  P.IsShown := P.ToScreen.GetInverse(Back);
  if not P.IsShown then
    Exit;
  { with perspective the way back is not certain, so all of it is kept }
  if not P.ToScreen.HasPerspective then
    P.VisibleRect.Intersect(EnclosingClipRect(Back.MapRect(ClipOnScreen(L.Clip))));
  { it is turned away, and its back is not to be shown }
  if L.Transform.IsBackfaceHidden and P.ToScreen.IsBackFaceVisible then
    P.IsShown := False;
  if not P.IsShown or (P.Surface.FTarget = nil) then
    Exit;
  { the surface must have room for what can be seen of it }
  Shown := MapEnclosing(P.ToTarget, P.VisibleRect);
  if P.IsClipped then
    Shown.Intersect(P.ClipRect);
  P.Surface.FContent.Union(Shown);
end;

{ after all that is drawn on it is known }
procedure TLayerDrawing.FindContent(Surface: TSurface);
var
  Shown, Around: TRect;
  R: TRectF;
  Back: TTransform;

  { how far the filters bring the content }
  function OutputOf(const Content: TRect): TRect;
  var
    Mapping: TSkFilterMapping;
    Filter: ISkImageFilter;
    Known: TSkMaybeBounds;
  begin
    Result := Content;
    if Surface.FEffect.Filters = nil then
      Exit;
    Filter := Surface.FEffect.Filters.BuildImageFilter;
    if Filter = nil then
      Exit;
    Mapping.LayerToDevice := TSkM44.Identity;
    Mapping.DeviceToLayer := TSkM44.Identity;
    Mapping.ParamToLayer := TSkM44.Make(TSkMatrix.Scale(Surface.FScale.X, Surface.FScale.Y));
    Known := Filter.OutputLayerBounds(Mapping, TSkMaybeBounds.Of_(
      TSkIRect.MakeXYWH(Content.X, Content.Y, Content.Width, Content.Height)));
    if Known.IsKnown then
      Result := TRect.Create(Known.Rect.Left, Known.Rect.Top, Known.Rect.Width, Known.Rect.Height);
  end;

begin
  { pixels that are cut off later need not be made }
  if Surface.FIsClipped and not Surface.FContent.IsEmpty and Surface.FToTarget.GetInverse(Back) then
  begin
    Around := MapEnclosing(Surface.FToTarget, Surface.FContent);
    if not Surface.FClipRect.Contains(Around) then
    begin
      Shown := Surface.FClipRect;
      if (Surface.FEffect.Filters <> nil) and Surface.FEffect.Filters.MovesPixels then
      begin
        { as far as what is cut off may be brought back }
        Shown := MapEnclosing(Back, Shown);
        Shown := SpreadBack(Shown, OutputOf(Shown));
        Shown := MapEnclosing(Surface.FToTarget, Shown);
      end;
      Shown.Intersect(Around);
      if not Shown.IsEmpty then
        Shown := MapEnclosing(Back, Shown);
      Surface.FContent.Intersect(Shown);
    end;
  end;
  { the window has its size already, and does not grow }
  if Surface.FContent.IsEmpty and not MakesContent(Surface.FEffect) or (Surface.FTarget.FTarget = nil) then
    Exit;
  R := Surface.FToTarget.MapRect(TRectF.Create(OutputOf(Surface.FContent)));
  if Surface.FIsClipped then
    R.Intersect(TRectF.Create(Surface.FClipRect));
  { what it is drawn on needs room for it too }
  Surface.FTarget.FContent.Union(ToEnclosedRect(R));
end;

{ --- TLayerDrawing: drawing --- }

{ pieces are put down pixel by pixel }
function IsIntegerTranslate(const M: TSkMatrix): Boolean;
const
  kNear: Single = 1 / 4096;

  function IsWhole(X: Single): Boolean;
  begin
    Result := Abs(Single(X - Floor(Single(X + 0.5)))) <= kNear;
  end;

begin
  Result := IsWhole(M.TransX) and IsWhole(M.TransY) and (Abs(M.SkewX) <= kNear) and (Abs(M.SkewY) <= kNear)
    and not M.HasPerspective;
end;

{ the way from pixels of Surface to those that it has }
function DeviceMatrix(const M: TTransform; Surface: TSurface): TSkM44;
var
  D: TTransform;
begin
  D := M;
  D.PostTranslate(-Surface.FContent.X, -Surface.FContent.Y);
  Result := D.ToSkM44;
end;

{ cuts off what the clip and the round corners cut off, for the pixels that Surface has }
procedure SetClip(Surface: TSurface; IsClipped: Boolean; const ClipRect: TRect; HasCorners: Boolean;
  const Corners: TSkRRect);
var
  R: TRect;
begin
  if IsClipped then
  begin
    R := ClipRect;
    R.Offset(-Surface.FContent.X, -Surface.FContent.Y);
    Surface.FCanvas.ClipRect(SkRectOf(R));
  end;
  if HasCorners then
    Surface.FCanvas.ClipRRect(Corners.MakeOffset(-Surface.FContent.X, -Surface.FContent.Y), True);
end;

{ opacity in 256 steps, as Chromium's own drawing has it }
function AlphaOf(Opacity: Single): Single; inline;
begin
  Result := Single(Trunc(Opacity * 255)) * Single(1 / 255);
end;

{ what is drawn is a picture that is done already, so its colours are not changed again }
function OnCanvas(Canvas: TSkCanvas): TSkDraw;
begin
  Result := Canvas.Draw;
  Result.HasNoSpace := True;
end;

{ a layer of one colour needs no tiles }
procedure TLayerDrawing.DrawSolid(const P: TPlacing);
var
  Canvas: TSkCanvas;
  Paint: TSkPaint;
begin
  Canvas := P.Surface.FCanvas;
  Paint.Color := P.Layer.Background;
  Paint.Color.A := P.Opacity * P.Layer.Background.A;
  { too faint to be seen }
  if Paint.Color.A < 1.1920929e-7 then
    Exit;
  Canvas.Save;
  SetClip(P.Surface, P.IsClipped, P.ClipRect, P.HasCorners, P.Corners);
  Canvas.SetMatrix(DeviceMatrix(P.ToTarget, P.Surface));
  { smooth edges only if they are not at whole pixels }
  Paint.AntiAlias := not IsIntegerTranslate(Canvas.CTM.AsM33);
  { it hides all that is behind it, so nothing has to be mixed }
  if P.Layer.IsOpaque and (P.Opacity >= 1) and not P.HasCorners and (P.BlendMode = kSkBlendSrcOver) then
    Paint.BlendMode := kSkBlendSrc
  else
    Paint.BlendMode := P.BlendMode;
  OnCanvas(Canvas).DrawRect(TSkRect.MakeWH(P.Layer.Size.Width, P.Layer.Size.Height), Paint);
  Canvas.Restore;
end;

{ Raster: from the layer to the pixels of all tiles together }
procedure RasterTile(Layer: TCompositedLayer; const Raster: TAxisTransform; const Content: TRect;
  out Tile: TSkBitmap);
var
  Canvas: TSkCanvas;
  Paint: TSkPaint;
begin
  { a new tile is transparent }
  Tile.Allocate(Content.Width, Content.Height);
  Canvas := TSkCanvas.Create(Tile.Pixmap);
  if Layer.IsOpaque and ((Raster.X <> 0) or (Raster.Y <> 0) or (Raster.ScaleX <> 1) or (Raster.ScaleY <> 1)) then
  begin
    { its edges need not be at whole pixels, but nothing shines through }
    Paint.Color := Layer.Background;
    Paint.Color.A := 1;
    Canvas.DrawPaint(Paint);
  end;
  { the corner of the tile becomes the corner of its pixels }
  Canvas.Translate(-Content.X, -Content.Y);
  Canvas.ClipRect(SkRectOf(Content));
  { and from there on it is the space of the layer }
  Canvas.Translate(Raster.X, Raster.Y);
  if (Raster.ScaleX <> 1) or (Raster.ScaleY <> 1) then
    Canvas.Scale(Raster.ScaleX, Raster.ScaleY);
  Layer.List.Raster(Canvas);
  Canvas.Free;
end;

{ draws a layer tile by tile }
{ Makes R, the part of a layer that is to be cut into tiles, larger, so that its tiles have the same places in the page
  each time, whatever part of the page is in the layer. False if that cannot be. }
function SnapToGrid(var R: TRect; const Offset: TVector2dF; const Raster: TAxisTransform): Boolean;
const
  kStep = kGridTile - 2;
var
  X, Y: Double;
  DX, DY: LongInt;

  function Below(Value: LongInt): LongInt;
  begin
    Result := Floor(Value / kStep) * kStep;
  end;

  { where the last tile ends that begins on the grid and has Value, but for the two pixels that it shares }
  function Above(Value, First: LongInt): LongInt;
  begin
    Result := First + Max(1, Ceil((Value - First - 2) / kStep)) * kStep + 2;
  end;

begin
  { small ones are a single tile }
  if (R.Width < 2 * kGridTile) and (R.Height < 2 * kGridTile) then
    Exit(False);
  { from pixels of the layer to those of the page }
  X := Double(Offset.X) * Raster.ScaleX - Raster.X;
  Y := Double(Offset.Y) * Raster.ScaleY - Raster.Y;
  Result := (Abs(X) < 1e8) and (Abs(Y) < 1e8) and (Frac(X) = 0) and (Frac(Y) = 0);
  if not Result then
    Exit;
  DX := Round(X);
  DY := Round(Y);
  R := TRect.Bounds(R.X + DX, R.Y + DY, R.Right + DX, R.Bottom + DY);
  R := TRect.Bounds(Below(R.X), Below(R.Y), Above(R.Right, Below(R.X)), Above(R.Bottom, Below(R.Y)));
  R.Offset(-DX, -DY);
end;

{ stands for all that is seen in the pixels Content of a layer }
function KeyOfTile(Layer: TCompositedLayer; const Raster: TAxisTransform; const Content: TRect): QWord;
var
  Hash: TContentHash;
  Around: TRect;
  Place: array[0..1] of Double;
begin
  { some smooth edges reach a pixel further, as in TDisplayItemList.Raster }
  Around := TRect.Create(Content.X - 1, Content.Y - 1, Content.Width + 2, Content.Height + 2);
  Hash := TContentHash.Start;
  Hash.Add(Layer.List.HashOf(ToEnclosingRect(Raster.InverseMapRect(TRectF.Create(Around)))));
  Hash.Add(QWord(Content.Width) shl 32 or LongWord(Content.Height));
  Hash.AddSingle(Raster.ScaleX);
  Hash.AddSingle(Raster.ScaleY);
  { The steps have places in the page, and the layer begins at some other place each time. So what counts is where the
    tile is in the page. }
  Place[0] := Content.X - Raster.X + Double(Layer.Offset.X) * Raster.ScaleX;
  Place[1] := Content.Y - Raster.Y + Double(Layer.Offset.Y) * Raster.ScaleY;
  Hash.AddBytes(@Place, SizeOf(Place));
  if Layer.IsOpaque then
    Hash.AddBytes(@Layer.Background, SizeOf(Layer.Background));
  Result := Hash.Value;
end;

type
  { a tile whose pixels have to be made }
  TTileJob = record
    Key: QWord;
    Tile: TRect;
    Pixels: TSkBitmap;
    IsDone: Boolean;
  end;
  { all of them that a layer has }
  TTileJobs = record
    Layer: TCompositedLayer;
    Raster: TAxisTransform;
    Count: LongInt;
    Items: array of TTileJob;
  end;
  PTileJobs = ^TTileJobs;
  { something that is put on the target: a tile, or one colour }
  TTileStep = record
    { where it goes, and which part of the tile }
    Geometry: TRect;
    Part: TRectF;
    { the one that will have the pixels. -1: they are there. -2: it has only Color }
    Job: LongInt;
    Pixels: TSkBitmap;
    Color: TSkColor4f;
    IsAA: Boolean;
  end;

{ one tile, while others are drawn beside it by other cores }
procedure DrawJob(Data: Pointer; Index: LongInt);
var
  Jobs: PTileJobs;
  Job: ^TTileJob;
begin
  Jobs := PTileJobs(Data);
  Job := @Jobs.Items[Index];
  BeginSharedTile;
  RasterTile(Jobs.Layer, Jobs.Raster, Job.Tile, Job.Pixels);
  Job.IsDone := EndSharedTile;
end;

{ Makes the pixels of all of them. The result is the same however many cores there are. }
procedure DrawJobs(var Jobs: TTileJobs);
var
  I: LongInt;
begin
  if (Jobs.Count > 1) and (CoresToUse > 1) then
    ForAll(DrawJob, @Jobs, Jobs.Count);
  { Those that need pictures of the page in a size that is not there yet. The order in which such versions are made
    counts, as one can be made from another. }
  for I := 0 to Jobs.Count - 1 do
    with Jobs.Items[I] do
      if not IsDone then
      begin
        { pictures that are used in a tile stay ready until it is done. If there was no room for all, it is drawn
          again }
        BeginTileImages;
        RasterTile(Jobs.Layer, Jobs.Raster, Tile, Pixels);
        if not EndTileImages then
          RasterTile(Jobs.Layer, Jobs.Raster, Tile, Pixels);
      end;
end;

{ First it finds out which tiles are needed and which of them have to be drawn, then these are drawn, and then all are
  put where they belong. }
procedure TLayerDrawing.DrawTiles(const P: TPlacing);
const
  { edges are taken this much further, because of rounding }
  kEpsilon: Single = 1 / 1024;
  kSnap = 128;
  kMaxStepsOfLayer = 10;
  kMaxStepsOfTile = 5;
var
  Layer: TCompositedLayer;
  Canvas: TSkCanvas;
  Recorded, Bounds, Around, Visible, Covered, MaxCovered, Scaled, Tile, Geometry, Last, InLayer: TRect;
  Raster, ToContent: TAxisTransform;
  Tiling: TTiling;
  Scale: TVector2dF;
  Cover, Cap, Least: Single;
  M: TTransform;
  Extent, Texture: TRectF;
  Color: TSkColor4f;
  I, J: LongInt;
  IsNewRow, IsFirst, IsWhole, IsBlended, IsAA, IsSnapped: Boolean;
  Key: QWord;
  Pixels: TSkBitmap;
  Paint, Plain: TSkPaint;
  Jobs: TTileJobs;
  Steps: array of TTileStep;
  StepCount: LongInt;

  { the pixels for Key are to be made. Two tiles that look the same need them only once }
  function JobFor(Key: QWord; const Tile: TRect): LongInt;
  var
    I: LongInt;
  begin
    if FCache <> nil then
      for I := 0 to Jobs.Count - 1 do
        if Jobs.Items[I].Key = Key then
        begin
          Inc(FCache.Found);
          Exit(I);
        end;
    Result := Jobs.Count;
    if Result = Length(Jobs.Items) then
      SetLength(Jobs.Items, Result * 2 + 8);
    Jobs.Items[Result].Key := Key;
    Jobs.Items[Result].Tile := Tile;
    Jobs.Items[Result].IsDone := False;
    Inc(Jobs.Count);
  end;

begin
  Layer := P.Layer;
  { only where something was recorded }
  Bounds := TRect.Create(0, 0, Layer.Size.Width, Layer.Size.Height);
  Recorded := Layer.List.Bounds;
  Recorded.Intersect(Bounds);
  if Recorded.IsEmpty then
    Exit;
  { a layer that turns out to have one colour is drawn as such }
  if (Layer.List.AllStepCount <= kMaxStepsOfLayer) and Layer.List.HasOneColor(Bounds, kMaxStepsOfLayer, Color) then
  begin
    Layer.Background := Color;
    Layer.IsOpaque := Layer.IsOpaque and (Color.A = 1);
    DrawSolid(P);
    Exit;
  end;

  { how large its pixels are }
  if ScaleOf(P.ToScreen, Scale) then
  begin
    Cap := Min(Single(5 * Min(Scale.X, Scale.Y)), Max(Scale.X, Scale.Y));
    Scale := TVector2dF.Create(Min(Scale.X, Cap), Min(Scale.Y, Cap));
  end;
  { what will soon move or grow is not made again each time, so it is not made too small }
  if Layer.Transform.Reasons * [kWillChangeTransformReason, kWillChangeScaleReason] <> [] then
  begin
    Least := 1;
    Cap := Max(Scale.X, Scale.Y);
    if Cap < 0.25 then
      Least := Cap * 0.25;
    Scale := TVector2dF.Create(Max(Scale.X, Least), Max(Scale.Y, Least));
  end;
  { at least one pixel in each direction }
  Least := Single(1) / Min(Recorded.Width, Recorded.Height);
  Raster.ScaleX := Max(Scale.X, Least);
  Raster.ScaleY := Max(Scale.Y, Least);
  Raster.X := 0;
  Raster.Y := 0;
  { letters look best if their tiles lie just as the window's pixels do }
  if Layer.HasText and (Abs(Single(P.ToTarget.To2dScale.X - Raster.ScaleX)) <= 1e-7)
    and (Abs(Single(P.ToTarget.To2dScale.Y - Raster.ScaleY)) <= 1e-7)
    and PixelAlignment(P.ToScreen, P.ToTarget, Scale) then
  begin
    Raster.X := Scale.X;
    Raster.Y := Scale.Y;
  end;

  { which tiles there are }
  Around := ToEnclosingRect(Raster.MapRect(TRectF.Create(Recorded)));
  { what is recorded is only a part, so its edges are taken outwards to steps of 128 pixels }
  if Recorded <> Bounds then
  begin
    InLayer := ToEnclosingRect(Raster.MapRect(TRectF.Create(Bounds)));
    Around := TRect.Bounds(Floor(Around.X / kSnap) * kSnap, Floor(Around.Y / kSnap) * kSnap,
      IfThen(Around.Right + kSnap > InLayer.Right, InLayer.Right, Around.Right),
      IfThen(Around.Bottom + kSnap > InLayer.Bottom, InLayer.Bottom, Around.Bottom));
  end;
  IsSnapped := (FCache <> nil) and SnapToGrid(Around, Layer.Offset, Raster);
  if IsSnapped then
    Tiling.InitGrid(Around)
  else
    Tiling.Init(Around);

  { what they are to cover, in a space in which the more precise direction has the size of the pixels }
  Cover := Max(Raster.ScaleX, Raster.ScaleY);
  ToContent := Raster;
  ToContent.ScaleX := Raster.ScaleX * Single(1 / Cover);
  ToContent.ScaleY := Raster.ScaleY * Single(1 / Cover);
  Scaled := TRect.Create(0, 0, Ceil(Single(Bounds.Width * Cover)), Ceil(Single(Bounds.Height * Cover)));
  Visible := ScaleToEnclosing(P.VisibleRect, Cover);
  Visible.Intersect(Scaled);
  MaxCovered := ToEnclosingRect(Raster.InverseMapRect(TRectF.Create(Around)));
  MaxCovered.Intersect(Bounds);
  MaxCovered := ScaleToEnclosing(MaxCovered, Cover);
  Covered := Visible;
  Covered.Intersect(MaxCovered);
  { nothing of it can be seen }
  if Covered.IsEmpty then
    Exit;
  M := P.ToTarget;
  M.Scale(1 / Cover, 1 / Cover);
  { the numbers get smaller and more precise if it begins at the corner that is seen }
  if M.IsScaleOrTranslation then
    M.Translate(Visible.X, Visible.Y)
  else
  begin
    Visible.X := 0;
    Visible.Y := 0;
  end;

  { from here on it is drawn }
  Canvas := P.Surface.FCanvas;
  Canvas.Save;
  SetClip(P.Surface, P.IsClipped, P.ClipRect, P.HasCorners, P.Corners);
  Canvas.SetMatrix(DeviceMatrix(M, P.Surface));
  IsWhole := IsIntegerTranslate(Canvas.CTM.AsM33);
  { without that a tile simply replaces what was there }
  IsBlended := not Layer.IsOpaque or (P.Opacity < 1) or P.HasCorners or (P.BlendMode <> kSkBlendSrcOver);
  Paint.BlendMode := kSkBlendSrc;
  if IsBlended then
  begin
    Paint.BlendMode := P.BlendMode;
    Paint.Color := TSkColor4f.Create(0, 0, 0, AlphaOf(P.Opacity));
  end;

  Jobs.Layer := Layer;
  Jobs.Raster := Raster;
  Jobs.Count := 0;
  Jobs.Items := nil;
  SetLength(Steps, Tiling.CountX * Tiling.CountY);
  StepCount := 0;
  IsFirst := True;
  Last := TRect.Create(0, 0, 0, 0);
  { row by row, and in each row from left to right }
  for J := 0 to Tiling.CountY - 1 do
  begin
    IsNewRow := True;
    for I := 0 to Tiling.CountX - 1 do
    begin
      Tile := Tiling.BoundsWithBorder(I, J);
      { a tile counts up to the middle of its outer pixels, as those can still be mixed with their
        neighbours }
      Extent := TRectF.Create(Tile);
      Extent := TRectF.Create(Extent.X + 0.5 - kEpsilon, Extent.Y + 0.5 - kEpsilon, Extent.Width - 1 + 2 * kEpsilon,
        Extent.Height - 1 + 2 * kEpsilon);
      Geometry := ToEnclosedRect(ToContent.InverseMapRect(Extent));
      { those at the edge go as far as the layer does }
      Geometry := TRect.Bounds(IfThen(I = 0, MaxCovered.X, Geometry.X), IfThen(J = 0, MaxCovered.Y, Geometry.Y),
        IfThen(I = Tiling.CountX - 1, MaxCovered.Right, Geometry.Right),
        IfThen(J = Tiling.CountY - 1, MaxCovered.Bottom, Geometry.Bottom));
      Geometry.Intersect(Covered);
      if Geometry.IsEmpty then
        Continue;
      { each begins where the last one ended, so that no pixel is drawn twice }
      if not IsFirst then
        if IsNewRow then
          Geometry := TRect.Bounds(Max(Geometry.X, Covered.X), Max(Geometry.Y, Last.Bottom), Geometry.Right,
            Geometry.Bottom)
        else
          Geometry := TRect.Bounds(Max(Geometry.X, Last.Right), Max(Geometry.Y, Last.Y), Geometry.Right,
            Geometry.Bottom);
      IsFirst := False;
      IsNewRow := False;
      Last := Geometry;
      InLayer := ToEnclosingRect(Raster.InverseMapRect(TRectF.Create(Tile)));
      { there is nothing in it }
      if Geometry.IsEmpty or not InLayer.Intersects(Recorded) then
        Continue;

      Texture := ToContent.MapRect(TRectF.Create(Geometry));
      Texture.Offset(-Tile.X, -Tile.Y);
      { only the edge of the whole layer is smooth. Between two tiles a line would be seen }
      IsAA := not IsWhole and (Geometry.X = 0) and (Geometry.Y = 0) and (Geometry.Right = Scaled.Right)
        and (Geometry.Bottom = Scaled.Bottom);
      Geometry.Offset(-Visible.X, -Visible.Y);
      InLayer.Intersect(Bounds);
      { a tile of one colour needs no pixels }
      if Layer.List.HasOneColor(InLayer, kMaxStepsOfTile, Color) then
      begin
        Plain.Color := Color;
        Plain.Color.A := P.Opacity * Color.A;
        if Plain.Color.A < 1.1920929e-7 then
          Continue;
        Steps[StepCount].Job := -2;
        Steps[StepCount].Color := Plain.Color;
        Steps[StepCount].Geometry := Geometry;
        Steps[StepCount].IsAA := IsAA;
        Inc(StepCount);
        Continue;
      end;
      { the last tiles are as large as the others, also where nothing is left to be drawn }
      Tile := TRect.Create(Tile.X, Tile.Y, Tiling.Width, Tiling.Height);
      Key := 0;
      if FCache <> nil then
        Key := KeyOfTile(Layer, Raster, Tile);
      Steps[StepCount].Job := -1;
      if (FCache <> nil) and FCache.Find(Key, Pixels) then
        Steps[StepCount].Pixels := Pixels
      else
        Steps[StepCount].Job := JobFor(Key, Tile);
      Steps[StepCount].Geometry := Geometry;
      Steps[StepCount].Part := Texture;
      Steps[StepCount].IsAA := IsAA;
      Inc(StepCount);
    end;
  end;

  DrawJobs(Jobs);
  if FCache <> nil then
    for I := 0 to Jobs.Count - 1 do
      FCache.Add(Jobs.Items[I].Key, Jobs.Items[I].Pixels);

  for I := 0 to StepCount - 1 do
  begin
    if Steps[I].Job = -2 then
    begin
      Plain.Color := Steps[I].Color;
      Plain.BlendMode := Paint.BlendMode;
      Plain.AntiAlias := Steps[I].IsAA;
      OnCanvas(Canvas).DrawRect(SkRectOf(Steps[I].Geometry), Plain);
      Continue;
    end;
    if Steps[I].Job >= 0 then
      Steps[I].Pixels := Jobs.Items[Steps[I].Job].Pixels;
    Paint.AntiAlias := Steps[I].IsAA;
    OnCanvas(Canvas).DrawImageRect(SkMakeImage(Steps[I].Pixels), SkRectOf(Steps[I].Part), SkRectOf(Steps[I].Geometry),
      TSkSampling.Make(kSkFilterLinear, kSkMipmapNone), Paint, True);
  end;
  Canvas.Restore;
end;

var
  { those that are at work just now, for OnHole }
  Driller: TLayerDrawing;
  DrilledPlacing: PPlacing;

procedure HoleIsDrawn(Canvas: TSkCanvas; Id: Int64; const Area: TSkRect);
begin
  Driller.MakeHole(DrilledPlacing^, Canvas, Id, Area);
end;

{ Draws a layer without tiles, straight to where it belongs. On a tile a hole would only show the layers below. }
procedure TLayerDrawing.DrawWithHoles(const P: TPlacing);
var
  Canvas: TSkCanvas;
begin
  Canvas := P.Surface.FCanvas;
  Canvas.Save;
  SetClip(P.Surface, P.IsClipped, P.ClipRect, P.HasCorners, P.Corners);
  Canvas.SetMatrix(DeviceMatrix(P.ToTarget, P.Surface));
  Driller := Self;
  DrilledPlacing := @P;
  if FHoles <> nil then
    OnHole := HoleIsDrawn;
  try
    P.Layer.List.Raster(Canvas);
  finally
    OnHole := nil;
  end;
  Canvas.Restore;
end;

{ Takes out what is there already, all the way down to the window: also from the targets of the surface, which have
  what lies behind it on them by now. What was in the window is kept in Behind. What comes later is drawn into the
  hole, and so lies above the other picture. }
procedure TLayerDrawing.MakeHole(const P: TPlacing; Canvas: TSkCanvas; Id: Int64; const Area: TSkRect);
var
  Hole: TPictureHole;
  Nothing: TSkPaint;
  Below: TSkCanvas;
  M: TTransform;
  ToWindow: TSkM44;
  Clip: TRect;
  Bounds: TSkIRect;
  S: TSurface;
  Opacity: Single;

  procedure CopyBehind;
  var
    I: LongInt;
  begin
    Hole.Behind.Allocate(Hole.Area.Width, Hole.Area.Height);
    for I := 0 to Hole.Area.Height - 1 do
      Move(FWindowPixels.Addr32(Hole.Area.X, Hole.Area.Y + I)^, Hole.Behind.Pixmap.Addr32(0, I)^,
        Hole.Area.Width * 4);
  end;

  { the whole pixels that R has a part in }
  function Around(const R: TSkRect): TRect;
  begin
    Result := ToEnclosingRect(TRectF.Create(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top));
  end;

begin
  Nothing.BlendMode := kSkBlendClear;
  Nothing.AntiAlias := True;
  { first where it is on the surface, and which part of that the clips have left }
  ToWindow := Canvas.CTM;
  Bounds := Canvas.DeviceClipBounds;
  Clip := TRect.Create(Bounds.Left, Bounds.Top, Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top);
  Clip.Intersect(Around(ToWindow.AsM33.MapRect(Area)));
  Hole := Default(TPictureHole);
  Hole.Id := Id;
  Hole.Width := Area.Right - Area.Left;
  Hole.Height := Area.Bottom - Area.Top;
  Opacity := P.Opacity;
  { then from surface to surface }
  S := P.Surface;
  while S.FTarget <> nil do
  begin
    M := S.FToTarget;
    ToWindow := TSkM44.Concat(DeviceMatrix(M, S.FTarget),
      TSkM44.Concat(TSkM44.Make(TSkMatrix.Translate(S.FContent.X, S.FContent.Y)),
      ToWindow));
    Clip := MapEnclosing(M, TRect.Create(Clip.X + S.FContent.X, Clip.Y + S.FContent.Y, Clip.Width, Clip.Height));
    if S.FIsClipped then
      Clip.Intersect(S.FClipRect);
    Clip := TRect.Create(Clip.X - S.FTarget.FContent.X, Clip.Y - S.FTarget.FContent.Y, Clip.Width, Clip.Height);
    Opacity := Opacity * S.FOpacity;
    S := S.FTarget;
  end;
  Clip.Intersect(TRect.Create(0, 0, FWindow.Width, FWindow.Height));
  Hole.Area := Clip;
  Hole.Opacity := Opacity;
  Hole.Matrix := ToWindow.AsM33;
  if not Clip.IsEmpty then
    CopyBehind;
  { now it is made, in each of them }
  Canvas.DrawRect(Area, Nothing);
  ToWindow := Canvas.CTM;
  S := P.Surface;
  if Canvas.IsOnLayer then
  begin
    { something in the list is drawn on pixels of its own, which will come onto those of the surface later }
    if S.FTarget = nil then
      Below := TSkCanvas.Create(FWindowPixels)
    else
      Below := TSkCanvas.Create(S.FPixels.Pixmap);
    Below.ClipRect(TSkRect.MakeXYWH(Bounds.Left, Bounds.Top, Bounds.Right - Bounds.Left, Bounds.Bottom - Bounds.Top));
    Below.SetMatrix(ToWindow);
    Below.DrawRect(Area, Nothing);
    Below.Free;
  end;
  while S.FTarget <> nil do
  begin
    ToWindow := TSkM44.Concat(DeviceMatrix(S.FToTarget, S.FTarget), TSkM44.Concat(TSkM44.Make(TSkMatrix.Translate(
      S.FContent.X, S.FContent.Y)), ToWindow));
    with S.FTarget.FCanvas do
    begin
      Save;
      SetClip(S.FTarget, S.FIsClipped, S.FClipRect, S.FHasCorners, S.FCorners);
      SetMatrix(ToWindow);
      DrawRect(Area, Nothing);
      Restore;
    end;
    S := S.FTarget;
  end;
  Insert(Hole, FHoles^, Length(FHoles^));
end;

{ the part that can be seen may be empty }
procedure TLayerDrawing.DrawLayer(const P: TPlacing);
begin
  if P.IsClipped and P.ClipRect.IsEmpty or P.VisibleRect.IsEmpty then
    Exit;
  if P.Layer.HasHoles then
    DrawWithHoles(P)
  else if P.Layer.IsSolid then
    DrawSolid(P)
  else
    DrawTiles(P);
end;

{ in pixels of Surface }
function TLayerDrawing.DrawMask(Layer: TCompositedLayer; Surface: TSurface; out X, Y: LongInt): TSkBitmap;
var
  Raster: TAxisTransform;
  M: TTransform;
  Shift: TVector2dF;
begin
  Raster.ScaleX := Surface.FScale.X;
  Raster.ScaleY := Surface.FScale.Y;
  M := ToTarget(Layer.Transform, Surface);
  M.Translate(Layer.Offset.X, Layer.Offset.Y);
  M.PostTranslate(Surface.FShift.X, Surface.FShift.Y);
  { it is put at whole pixels, as was said at the beginning }
  Shift := M.To2dTranslation;
  X := Floor(Single(Shift.X + 0.5));
  Y := Floor(Single(Shift.Y + 0.5));
  Raster.X := 0;
  Raster.Y := 0;
  RasterTile(Layer, Raster, TRect.Create(0, 0, Ceil(Layer.Size.Width * Raster.ScaleX),
    Ceil(Layer.Size.Height * Raster.ScaleY)), Result);
end;

{ all is drawn on it: now it is drawn on its target }
procedure TLayerDrawing.DrawSurface(Surface: TSurface);
var
  Canvas, Own: TSkCanvas;
  Paint, Plain: TSkPaint;
  M: TTransform;
  R: TRect;
  Pixels, Mask: TSkBitmap;
  Filter: ISkImageFilter;
  Mapping: TSkFilterMapping;
  Known: TSkMaybeBounds;
  MaskX, MaskY: LongInt;
  HasMask, IsWhole: Boolean;
  Sampling: TSkSampling;
  At: TPointF;
begin
  Pixels := Surface.FPixels;
  R := Surface.FContent;
  Canvas := Surface.FTarget.FCanvas;
  { first the filters, which make a new picture out of the old }
  if Surface.FEffect.Filters <> nil then
    Filter := Surface.FEffect.Filters.BuildImageFilter
  else
    Filter := nil;
  if Filter <> nil then
  begin
    Mapping.LayerToDevice := TSkM44.Identity;
    Mapping.DeviceToLayer := TSkM44.Identity;
    Mapping.ParamToLayer := TSkM44.Make(TSkMatrix.Scale(Surface.FScale.X, Surface.FScale.Y));
    Known := Filter.OutputLayerBounds(Mapping, TSkMaybeBounds.Of_(TSkIRect.MakeXYWH(R.X, R.Y, R.Width, R.Height)));
    { nothing is left after the filter }
    if Known.IsKnown and Known.Rect.IsEmpty then
      Exit;
    if Known.IsKnown then
      R := TRect.Create(Known.Rect.Left, Known.Rect.Top, Known.Rect.Width, Known.Rect.Height);
    Pixels := Default(TSkBitmap);
    Pixels.Allocate(R.Width, R.Height);
    Own := TSkCanvas.Create(Pixels.Pixmap);
    Own.Translate(-R.X, -R.Y);
    { the filter counts in units of the page, but the pixels are drawn one to one }
    Own.Scale(Surface.FScale.X, Surface.FScale.Y);
    Own.SaveLayer(nil, Plain, Filter);
    Own.Scale(1 / Surface.FScale.X, 1 / Surface.FScale.Y);
    if not Surface.FContent.IsEmpty then
      Own.DrawImageRect(SkMakeImage(Surface.FPixels), TSkRect.MakeWH(Surface.FContent.Width, Surface.FContent.Height),
        SkRectOf(Surface.FContent), TSkSampling.Make(kSkFilterNearest, kSkMipmapNone), Plain, True);
    Own.Restore;
    Own.Free;
  end;

  { then its place on the target }
  M := Surface.FToTarget;
  Canvas.Save;
  SetClip(Surface.FTarget, Surface.FIsClipped, Surface.FClipRect, Surface.FHasCorners, Surface.FCorners);
  Canvas.SetMatrix(DeviceMatrix(M, Surface.FTarget));
  IsWhole := IsIntegerTranslate(Canvas.CTM.AsM33);
  Sampling := TSkSampling.Make(kSkFilterNearest, kSkMipmapNone);
  { between the pixels it is mixed from its neighbours }
  if not IsWhole then
    Sampling := TSkSampling.Make(kSkFilterLinear, kSkMipmapNone);

  { a mask leaves only what is under it }
  HasMask := Surface.FEffect.BackdropMask <> nil;
  if HasMask then
  begin
    Mask := DrawMask(Surface.FEffect.BackdropMask, Surface, MaskX, MaskY);
    Own := TSkCanvas.Create(Pixels.Pixmap);
    { what is there stays as much as the mask is opaque }
    Plain.BlendMode := kSkBlendDstIn;
    Own.SaveLayer(nil, Plain);
    Plain.BlendMode := kSkBlendSrcOver;
    Own.Draw.DrawLayer(SkMakeImage(Mask), MaskX - R.X, MaskY - R.Y, Plain);
    Own.Restore;
    Own.Free;
  end;
  { what is behind it is changed before it is drawn itself }
  if (Surface.FEffect.BackdropFilters <> nil) and (Surface.FOpacity > 0) then
  begin
    Filter := Surface.FEffect.BackdropFilters.BuildImageFilter;
    if Filter <> nil then
    begin
      Canvas.Save;
      Canvas.Scale(Surface.FScale.X, Surface.FScale.Y);
      if HasMask then
      begin
        At := M.MapPoint(TPointF.Create(MaskX, MaskY));
        Canvas.DrawFilteredBackdrop(Surface.FEffect.BackdropBounds, Filter, Surface.FOpacity, @Mask,
          Round(At.X) - Surface.FTarget.FContent.X, Round(At.Y) - Surface.FTarget.FContent.Y);
      end
      else
        Canvas.DrawFilteredBackdrop(Surface.FEffect.BackdropBounds, Filter, Surface.FOpacity, nil, 0, 0);
      Canvas.Restore;
    end;
  end;
  { and at last its own pixels, with its opacity and in its way of mixing }
  Paint.Color := TSkColor4f.Create(0, 0, 0, AlphaOf(Surface.FOpacity));
  Paint.BlendMode := Surface.FEffect.BlendMode;
  Paint.AntiAlias := not IsWhole;
  Paint.Shader := SkMakeImageShader(SkMakeImage(Pixels), kSkTileClamp, kSkTileClamp, Sampling,
    TSkMatrix.Translate(R.X, R.Y));
  OnCanvas(Canvas).DrawRect(SkRectOf(R), Paint);
  Canvas.Restore;
end;

{ False as soon as one of its targets has no pixels }
function TLayerDrawing.IsShown(Surface: TSurface): Boolean;
begin
  while Surface <> nil do
  begin
    if Surface.FContent.IsEmpty and not MakesContent(Surface.FEffect) then
      Exit(False);
    Surface := Surface.FTarget;
  end;
  Result := True;
end;

{ what comes next is drawn on Surface }
procedure TLayerDrawing.SwitchTo(Surface: TSurface);
var
  S: TSurface;

  { is the last one that was begun on the way to the window? }
  function IsOpen: Boolean;
  var
    T: TSurface;
  begin
    T := Surface;
    while T <> nil do
    begin
      if T = FOpen[High(FOpen)] then
        Exit(True);
      T := T.FTarget;
    end;
    Result := False;
  end;

  { begins all targets on the way first }
  procedure Open(T: TSurface);
  begin
    if T = FOpen[High(FOpen)] then
      Exit;
    Open(T.FTarget);
    T.FPixels.Allocate(T.FContent.Width, T.FContent.Height);
    T.FCanvas := TSkCanvas.Create(T.FPixels.Pixmap);
    SetLength(FOpen, Length(FOpen) + 1);
    FOpen[High(FOpen)] := T;
  end;

begin
  { those that are done are put down on their targets }
  while not IsOpen do
  begin
    S := FOpen[High(FOpen)];
    SetLength(FOpen, High(FOpen));
    DrawSurface(S);
    S.FCanvas.Free;
    S.FCanvas := nil;
    S.FPixels := Default(TSkBitmap);
  end;
  Open(Surface);
end;

{ finds all layers that can be seen, gives each its place, and then draws them in order }
procedure TLayerDrawing.Draw;
var
  I, N: LongInt;
  L: TCompositedLayer;
  E: TLayerEffect;
  IsHidden: Boolean;
begin
  N := 0;
  SetLength(FPlacings, FTree.Count);
  for I := 0 to FTree.Count - 1 do
  begin
    L := FTree[I];
    E := L.Effect;
    { nothing to draw, only a mask, or no size }
    IsHidden := not L.DrawsContent or L.IsBackdropMask
      or ((L.Size.Width <= 0) or (L.Size.Height <= 0)) and not MakesContent(L.Effect);
    { something around it is fully transparent }
    while (E <> nil) and not IsHidden do
    begin
      IsHidden := E.Opacity = 0;
      E := E.Parent;
    end;
    if IsHidden then
      Continue;
    FPlacings[N].Layer := L;
    FPlacings[N].Surface := SurfaceOf(L.Effect);
    Leave(FPlacings[N].Surface, L.Clip);
    Inc(N);
  end;
  SetLength(FPlacings, N);
  { targets come before what is drawn on them }
  for I := 1 to High(FSurfaces) do
    Place(FSurfaces[I]);
  for I := 0 to High(FPlacings) do
    PlaceLayer(FPlacings[I]);
  { now the other way round, as each may make its target larger }
  for I := High(FSurfaces) downto 1 do
    FindContent(FSurfaces[I]);
  for I := 0 to High(FPlacings) do
  begin
    if not FPlacings[I].IsShown or not IsShown(FPlacings[I].Surface) then
      Continue;
    SwitchTo(FPlacings[I].Surface);
    DrawLayer(FPlacings[I]);
  end;
  { what is still open is finished }
  SwitchTo(FSurfaces[0]);
end;

{ --- TTileCache --- }

constructor TTileCache.Create;
begin
  inherited Create;
  Limit := RoomForStore;
  Rehash;
end;

{ Finds a place for each tile again. There are at least twice as many slots as tiles. }
procedure TTileCache.Rehash;
var
  I, Slot, Size: LongInt;
begin
  Size := 256;
  while Size < (FCount + 1) * 2 do
    Size := Size * 2;
  FSlots := nil;
  SetLength(FSlots, Size);
  for I := 0 to FCount - 1 do
  begin
    Slot := FTiles[I].Key and (Size - 1);
    while FSlots[Slot] <> 0 do
      Slot := (Slot + 1) and (Size - 1);
    FSlots[Slot] := I + 1;
  end;
end;

function TTileCache.Find(Key: QWord; out Pixels: TSkBitmap): Boolean;
var
  Slot: LongInt;
begin
  Slot := Key and High(FSlots);
  while FSlots[Slot] <> 0 do
  begin
    if FTiles[FSlots[Slot] - 1].Key = Key then
    begin
      FTiles[FSlots[Slot] - 1].Used := FPicture;
      Pixels := FTiles[FSlots[Slot] - 1].Pixels;
      Inc(Found);
      Exit(True);
    end;
    Slot := (Slot + 1) and High(FSlots);
  end;
  Result := False;
end;

procedure TTileCache.Add(Key: QWord; const Pixels: TSkBitmap);
var
  Slot: LongInt;
begin
  if FCount = Length(FTiles) then
    SetLength(FTiles, FCount * 2 + 32);
  FTiles[FCount].Key := Key;
  FTiles[FCount].Pixels := Pixels;
  FTiles[FCount].Used := FPicture;
  Inc(FCount);
  Inc(FBytes, SizeInt(Pixels.Pixmap.Width) * Pixels.Pixmap.Height * 4);
  Inc(Drawn);
  if (FCount + 1) * 2 > Length(FSlots) then
    Rehash
  else
  begin
    Slot := Key and High(FSlots);
    while FSlots[Slot] <> 0 do
      Slot := (Slot + 1) and High(FSlots);
    FSlots[Slot] := FCount;
  end;
end;

procedure TTileCache.EndPicture;
var
  I, Count: LongInt;
  Age, Oldest: LongWord;
begin
  if FBytes > Limit then
  begin
    { the age at which there are few enough is found by halving it }
    Oldest := 0;
    for I := 0 to FCount - 1 do
      Oldest := Max(Oldest, FPicture - FTiles[I].Used);
    Age := Oldest;
    while (FBytes > Limit) and (Age > 0) do
    begin
      Age := Age div 2;
      Count := 0;
      for I := 0 to FCount - 1 do
        if FPicture - FTiles[I].Used <= Age then
        begin
          if Count < I then
            FTiles[Count] := FTiles[I];
          Inc(Count);
        end
        else
          Dec(FBytes, SizeInt(FTiles[I].Pixels.Pixmap.Width) * FTiles[I].Pixels.Pixmap.Height * 4);
      { the pixels of what is left over are given back }
      for I := Count to FCount - 1 do
        FTiles[I].Pixels := Default(TSkBitmap);
      FCount := Count;
    end;
    Rehash;
  end;
  Inc(FPicture);
end;

procedure DrawLayers(Tree: TLayerTree; const Target: TSkPixmap; Cache: TTileCache; Scale: Single;
  Holes: PPictureHoles; X, Y: LongInt);
var
  Drawing: TLayerDrawing;
begin
  Drawing := TLayerDrawing.Create(Tree, Target, Scale, X, Y);
  Drawing.FCache := Cache;
  Drawing.FHoles := Holes;
  if Cache <> nil then
  begin
    Cache.Drawn := 0;
    Cache.Found := 0;
  end;
  try
    Drawing.Draw;
    if Cache <> nil then
      Cache.EndPicture;
  finally
    Drawing.Free;
  end;
end;

{ for tests and for pages that are drawn only once }
procedure DrawArtifact(Artifact: TPaintArtifact; const Target: TSkPixmap; Cache: TTileCache; Scale: Single;
  Holes: PPictureHoles; X, Y: LongInt);
var
  Pending: TPendingLayers;
  Tree: TLayerTree;
  I: LongInt;
begin
  Pending := Layerize(Artifact);
  Tree := TLayerTree.Create(Pending, Artifact.Trees.Root);
  try
    DrawLayers(Tree, Target, Cache, Scale, Holes, X, Y);
  finally
    Tree.Free;
    for I := 0 to High(Pending) do
      Pending[I].Free;
  end;
end;

end.
