{ blink.paint_property_nodes - where on the page something is drawn: how it is moved and turned, what it is cut off by,
  and whether it shines through. Each of the three is a tree, and what is drawn has a place in each. After Chromium
  150's third_party/blink/renderer/platform/graphics/paint/transform_paint_property_node.h,
  clip_paint_property_node.h, effect_paint_property_node.h, scroll_paint_property_node.h, property_tree_state.cc,
  geometry_mapper.cc and geometry_mapper_transform_cache.cc, and platform/graphics/compositing_reasons.h.
  Copyright 2015-2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A node does not change once it is made. A page that is drawn again gets new ones, and TPropertyTrees owns them all.
  - A scroller is known by the transform that moves what is in it.
  - There are no animations. }
unit blink.paint_property_nodes;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, gfx.transform, skia.blend_mode, skia.path, blink.compositor_filter_operations,
  blink.float_rounded_rect;

type
  { why something gets a layer of its own, whatever else is on the page }
  TCompositingReason = (k3DTransformReason, kTrivial3DTransformReason, k3DTranslateReason, k3DRotateReason,
    k3DScaleReason, kPerspectiveWith3DDescendantsReason, kPreserve3DWith3DDescendantsReason,
    kTransform3DSceneLeafReason, kFixedPositionReason, kFixedToBottomReason, kStickyPositionReason, kIFrameReason,
    kRootScrollerReason, kViewportReason, kBackdropFilterReason, kBackdropFilterMaskReason, kWillChangeTransformReason,
    kWillChangeTranslateReason, kWillChangeRotateReason, kWillChangeScaleReason, kWillChangeOpacityReason,
    kWillChangeFilterReason, kWillChangeBackdropFilterReason, kWillChangeMixBlendModeReason, kWillChangeClipPathReason,
    kWillChangeMaskReason, kWillChangeOtherReason);
  TCompositingReasons = set of TCompositingReason;

const
  { which of them go to which node of a box }
  kReasonsForOffset = [kFixedPositionReason, kFixedToBottomReason, kIFrameReason];
  kReasonsForTranslate = [k3DTranslateReason, kWillChangeTranslateReason];
  kReasonsForRotate = [k3DRotateReason, kWillChangeRotateReason];
  kReasonsForScale = [k3DScaleReason, kWillChangeScaleReason];
  kReasonsForTransform = [k3DTransformReason, kTrivial3DTransformReason, kWillChangeTransformReason,
    kWillChangeOtherReason, kPerspectiveWith3DDescendantsReason, kPreserve3DWith3DDescendantsReason];
  kReasonsForScrolling = [kRootScrollerReason];
  kReasonsForEffect = [kWillChangeOpacityReason, kBackdropFilterReason, kWillChangeBackdropFilterReason,
    kWillChangeMixBlendModeReason, kTransform3DSceneLeafReason];
  kReasonsForFilter = [kWillChangeFilterReason];
  { they do not make an effect, but one that is there gets a layer }
  kReasonsForEffectToo = [k3DTransformReason, kTrivial3DTransformReason, kWillChangeTransformReason];

type
  { a node of one of the three trees. How deep it is helps to find what two of them share }
  TPropertyNode = class
  private
    FDepth: LongInt;
  end;

  TClipNode = class;

  TBackfaceVisibility = (kBackfaceInherited, kBackfaceVisible, kBackfaceHidden);

  { what moves with a scroller }
  TScrollArea = class
  public
    { in the space around the scroller, and in its own }
    ContainerRect, ContentsRect: TRect;
    OverflowClip: TClipNode;
    { by the user }
    IsScrollable: Boolean;
    { it does not want a layer of its own }
    IsPlain: Boolean;
    { it wants one even if letters are drawn less well then }
    WantsLayer: Boolean;
  end;

  { of a box that stays in the window. Two such ones can share a layer if they agree }
  TStickyRule = record
    HasLeft, HasRight, HasTop, HasBottom: Boolean;
    Left, Right, Top, Bottom: Single;
    Shown, Box, Room: TRectF;
    { of the offset }
    SnapX, SnapY: Single;
    ScrollerX, ScrollerY: Pointer;
    ShiftsBox, ShiftsRoom: Pointer;
    function AgreesWith(const Other: TStickyRule): Boolean;
  end;

  { how something is moved, turned or made larger, seen from its parent }
  TTransformNode = class(TPropertyNode)
  private
    FParent: TTransformNode;
    FMatrix, FLocal: TTransform;
    FFlattens: Boolean;
    FContext: Pointer;
    FIsBackfaceHidden: Boolean;
    FReasons: TCompositingReasons;
    FScroll: TScrollArea;
    FStickyRule: ^TStickyRule;
    { up to where there are only plain moves }
    FRootOf2dTranslation: TTransformNode;
    FTo2dTranslationRoot: TVector2dF;
    { up to where all is in one plane. Unless FHasPlane it is the same node }
    FHasPlane: Boolean;
    FPlaneRoot: TTransformNode;
    FToPlaneRoot, FFromPlaneRoot: TTransform;
    FHasScreen, FScreenIsKnown, FIsFromScreenValid: Boolean;
    FToScreen, FFromScreen: TTransform;
    procedure ApplyToPlaneRoot(var M: TTransform);
    procedure ApplyFromPlaneRoot(var M: TTransform);
    procedure UpdateScreen;
  public
    constructor Create(AParent: TTransformNode; const AMatrix: TTransform; OriginX: Single = 0; OriginY: Single = 0;
      OriginZ: Single = 0; AFlattens: Boolean = True; AContext: Pointer = nil;
      ABackface: TBackfaceVisibility = kBackfaceInherited; AReasons: TCompositingReasons = []);
    { AScroll is freed with it }
    constructor CreateForScrolling(AParent: TTransformNode; const Offset: TVector2dF; AScroll: TScrollArea;
      AFlattens: Boolean; AContext: Pointer; AReasons: TCompositingReasons);
    destructor Destroy; override;
    procedure SetStickyRule(const Rule: TStickyRule);
    function IsIdentity: Boolean; inline;
    function IsIdentityOr2dTranslation: Boolean; inline;
    { itself or one around it; nil if there is none }
    function NearestComposited: TTransformNode;
    { itself or one around it, or the root }
    function NearestScroll: TTransformNode;
    { they can be drawn on the same layer, although each could be moved by itself }
    function CanMergeForFixedPosition(Other: TTransformNode): Boolean;
    function CanMergeForStickyPosition(Other: TTransformNode): Boolean;
    function FlattensAsParent: Boolean;
    function ShowsBackfaceAsParent: Boolean;
    { it is turned away, and then it is not to be seen }
    function IsBackfaceInvisible: Boolean;
    property Parent: TTransformNode read FParent;
    { about the origin }
    property Matrix: TTransform read FMatrix;
    { and about the corner }
    property MatrixWithOrigin: TTransform read FLocal;
    { those with the same one are in the same space; nil for flat ones }
    property RenderingContext: Pointer read FContext;
    property IsBackfaceHidden: Boolean read FIsBackfaceHidden;
    property Reasons: TCompositingReasons read FReasons;
    { nil: it is not for scrolling }
    property Scroll: TScrollArea read FScroll;
  end;

  TEffectNode = class;

  { something is cut off outside of a rectangle, with round corners or along a path }
  TClipNode = class(TPropertyNode)
  private
    FParent: TClipNode;
    FSpace: TTransformNode;
  public
    { for knowing what may be seen }
    LayoutRect: TRectF;
    { for drawing: at whole pixels }
    PaintRect: TFloatRoundedRect;
    HasPath: Boolean;
    Path: TSkPath;
    { not nil: does not cut anything off, but what is drawn moves as this one says }
    MovingFilter: TEffectNode;
    constructor Create(AParent: TClipNode; ASpace: TTransformNode; const ALayoutRect: TRectF;
      const APaintRect: TFloatRoundedRect);
    function NearestMovingFilterClip: TClipNode;
    property Parent: TClipNode read FParent;
    property Space: TTransformNode read FSpace;
  end;

  { opacity, a way of mixing, or a filter, for all in it together }
  TEffectNode = class(TPropertyNode)
  private
    FParent: TEffectNode;
    FSpace: TTransformNode;
    FOutputClip: TClipNode;
  public
    Opacity: Single;
    BlendMode: TSkBlendMode;
    { nil: none. A node with some has no other effects }
    Filters: ICompositorFilters;
    { how far they go if one of them is that of an svg }
    FilterReach: TRect;
    { not nil: what is behind BackdropBounds is seen through it }
    BackdropFilters: ICompositorFilters;
    BackdropBounds: TSkPath;
    Reasons: TCompositingReasons;
    { it is only there because its transform makes things smaller or larger, and does nothing by itself }
    IsForScale: Boolean;
    { OutputClip is nil if what is drawn is cut off in several ways }
    constructor Create(AParent: TEffectNode; ASpace: TTransformNode; AOutputClip: TClipNode; AOpacity: Single = 1;
      ABlendMode: TSkBlendMode = kSkBlendSrcOver);
    function HasReferenceFilter: Boolean;
    { it needs what is behind it }
    function MayHaveBackdropEffect: Boolean;
    { also if nothing is drawn with it }
    function DrawsContent: Boolean;
    function IsOpacityOnly: Boolean;
    { where something in R can be seen after the filters }
    function MapRect(const R: TRect): TRect;
    property Parent: TEffectNode read FParent;
    property Space: TTransformNode read FSpace;
    property OutputClip: TClipNode read FOutputClip;
  end;

  { a place in each of the trees: how something is drawn }
  TPropertyState = record
    Transform: TTransformNode;
    Clip: TClipNode;
    Effect: TEffectNode;
    class function Create(ATransform: TTransformNode; AClip: TClipNode; AEffect: TEffectNode): TPropertyState; static;
    class operator Equal(const A, B: TPropertyState): Boolean; inline;
    class operator NotEqual(const A, B: TPropertyState): Boolean; inline;
  end;

  { has a scroller a layer for what is in it? }
  TIsCompositedScroll = function(Node: TTransformNode): Boolean of object;

  { the trees of a page, and all nodes in them }
  TPropertyTrees = class
  private
    FNodes: array of TPropertyNode;
    FCount: LongInt;
    FRoot: TPropertyState;
  public
    constructor Create;
    destructor Destroy; override;
    { gives it back }
    function Own(Node: TTransformNode): TTransformNode; overload;
    function Own(Node: TClipNode): TClipNode; overload;
    function Own(Node: TEffectNode): TEffectNode; overload;
    property Root: TPropertyState read FRoot;
  end;

  { a rectangle that may be without limits }
  TClipBounds = record
    IsInfinite: Boolean;
    { nothing is lost by saying it as a rectangle }
    IsTight: Boolean;
    Rect: TRectF;
    class function Infinite: TClipBounds; static;
    class function Create(const R: TRectF): TClipBounds; static;
    procedure Intersect(const Other: TClipBounds);
    procedure Move(const By: TVector2dF);
    procedure Map(const M: TTransform);
  end;

function CommonAncestor(A, B: TTransformNode): TTransformNode; overload;
function CommonAncestor(A, B: TClipNode): TClipNode; overload;
function CommonAncestor(A, B: TEffectNode): TEffectNode; overload;

{ False: nothing of it can be seen from there }
function SourceToDestinationProjection(Source, Destination: TTransformNode; out Projection: TTransform): Boolean;
{ what the clips between them leave, for one with the transform of Ancestor }
function LocalToAncestorClipRect(Local, AncestorClip: TClipNode; AncestorTransform: TTransformNode): TClipBounds;
{ where something with the one state is, for one with the other. Clips make it smaller }
function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF): TRectF; overload;
{ IsTight: all of R can be seen there, and it is still a rectangle }
function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF; var IsTight: Boolean):
  TRectF; overload;
{ True: nothing with that state can be seen beyond Limit }
function VisibilityLimit(const State: TPropertyState; out Limit: TRectF): Boolean;
{ also if something is scrolled }
function MightOverlapForCompositing(const R1: TRectF; const State1: TPropertyState; const R2: TRectF;
  const State2: TPropertyState): Boolean;
{ something with the state Home, and something with the state Guest that has the same effect, can be drawn on one layer
  with the state Common }
function CanUpcastWith(const Home, Guest: TPropertyState; IsCompositedScroll: TIsCompositedScroll;
  out Common: TPropertyState): Boolean;

implementation

{ --- moving and turning --- }

{ what most often is asked for is found at once, as each node is asked many times }
constructor TTransformNode.Create(AParent: TTransformNode; const AMatrix: TTransform; OriginX, OriginY, OriginZ: Single;
  AFlattens: Boolean; AContext: Pointer; ABackface: TBackfaceVisibility; AReasons: TCompositingReasons);
var
  T: TVector2dF;
begin
  inherited Create;
  FReasons := AReasons;
  FParent := AParent;
  FMatrix := AMatrix;
  FFlattens := AFlattens;
  FContext := AContext;
  FLocal := FMatrix;
  if (OriginX <> 0) or (OriginY <> 0) or (OriginZ <> 0) then
    { it turns around its origin and not around the corner }
    FLocal.ApplyTransformOrigin(OriginX, OriginY, OriginZ);
  { the root is the screen itself }
  if FParent = nil then
  begin
    FRootOf2dTranslation := Self;
    FScreenIsKnown := True;
    Exit;
  end;
  FDepth := FParent.FDepth + 1;
  case ABackface of
    kBackfaceInherited: FIsBackfaceHidden := FParent.FIsBackfaceHidden;
    kBackfaceHidden: FIsBackfaceHidden := True;
  end;
  { a plain move is added to those before it }
  if FMatrix.IsIdentityOr2dTranslation then
  begin
    FRootOf2dTranslation := FParent.FRootOf2dTranslation;
    T := FMatrix.To2dTranslation;
    FTo2dTranslationRoot := FParent.FTo2dTranslationRoot + T;
    { the ways to and from the plane change by the same move }
    if FParent.FHasPlane then
    begin
      FHasPlane := True;
      FPlaneRoot := FParent.FPlaneRoot;
      FToPlaneRoot := FParent.FToPlaneRoot;
      FToPlaneRoot.Translate(T.X, T.Y);
      FFromPlaneRoot := FParent.FFromPlaneRoot;
      FFromPlaneRoot.PostTranslate(-T.X, -T.Y);
    end;
  end
  else
  begin
    FRootOf2dTranslation := Self;
    { it stays in its plane, so one matrix leads to it and another one back }
    if FLocal.IsFlat and FLocal.IsInvertible then
    begin
      FHasPlane := True;
      { the plane may begin further out }
      if FParent.FHasPlane then
        FPlaneRoot := FParent.FPlaneRoot
      else
        FPlaneRoot := FParent.FRootOf2dTranslation;
      FParent.ApplyToPlaneRoot(FToPlaneRoot);
      FToPlaneRoot.PreConcat(FLocal);
      FLocal.GetInverse(FFromPlaneRoot);
      FParent.ApplyFromPlaneRoot(FFromPlaneRoot);
    end;
  end;
  if not FHasPlane then
    FPlaneRoot := FRootOf2dTranslation;
  { up to the root there is only one plane, so the way to the screen is known }
  FScreenIsKnown := FPlaneRoot.FParent = nil;
end;

{ a scroller moves what is in it by a plain move }
constructor TTransformNode.CreateForScrolling(AParent: TTransformNode; const Offset: TVector2dF; AScroll: TScrollArea;
  AFlattens: Boolean; AContext: Pointer; AReasons: TCompositingReasons);
begin
  Create(AParent, TTransform.Translation(Offset), 0, 0, 0, AFlattens, AContext, kBackfaceInherited, AReasons);
  FScroll := AScroll;
end;

destructor TTransformNode.Destroy;
begin
  FScroll.Free;
  if FStickyRule <> nil then
    Dispose(FStickyRule);
  inherited;
end;

procedure TTransformNode.SetStickyRule(const Rule: TStickyRule);
begin
  if FStickyRule = nil then
    New(FStickyRule);
  FStickyRule^ := Rule;
end;

function TTransformNode.IsIdentityOr2dTranslation: Boolean;
begin
  Result := FMatrix.IsIdentityOr2dTranslation;
end;

{ looks outwards for a reason to have a layer }
function TTransformNode.NearestComposited: TTransformNode;
begin
  Result := Self;
  while (Result <> nil) and (Result.FReasons = []) do
    Result := Result.FParent;
end;

function TTransformNode.NearestScroll: TTransformNode;
begin
  Result := Self;
  while (Result.FScroll = nil) and (Result.FParent <> nil) do
    Result := Result.FParent;
end;

{ it is only there because it stays in the window }
function IsFixedOnly(const Reasons: TCompositingReasons): Boolean;
begin
  Result := (kFixedPositionReason in Reasons) and (Reasons - [kFixedPositionReason, kFixedToBottomReason] = []);
end;

{ all things that stay in the window move together, so they can be one layer }
function TTransformNode.CanMergeForFixedPosition(Other: TTransformNode): Boolean;
begin
  Result := IsFixedOnly(FReasons) and (FReasons = Other.FReasons) and (FParent = Other.FParent);
end;

{ two sticky ones must stick at the same place in the same scroller }
function TTransformNode.CanMergeForStickyPosition(Other: TTransformNode): Boolean;
begin
  if (FReasons <> [kStickyPositionReason]) or (Other.FReasons <> [kStickyPositionReason])
    or (FParent.NearestComposited <> Other.FParent.NearestComposited) then
    Exit(False);
  Result := (FStickyRule <> nil) and (Other.FStickyRule <> nil) and FStickyRule^.AgreesWith(Other.FStickyRule^);
end;

function TTransformNode.FlattensAsParent: Boolean;
begin
  Result := (FParent = nil) or (FFlattens = FParent.FFlattens);
end;

function TTransformNode.ShowsBackfaceAsParent: Boolean;
begin
  Result := (FParent = nil) or (FIsBackfaceHidden = FParent.FIsBackfaceHidden);
end;

{ all that may have an effect must be the same, but only in the directions in which it sticks }
function TStickyRule.AgreesWith(const Other: TStickyRule): Boolean;
begin
  if (HasLeft <> Other.HasLeft) or (HasRight <> Other.HasRight) or (HasTop <> Other.HasTop)
    or (HasBottom <> Other.HasBottom) or not (Shown = Other.Shown) or not (Room = Other.Room)
    or (ScrollerX <> Other.ScrollerX) or (ScrollerY <> Other.ScrollerY) or (ShiftsBox <> Other.ShiftsBox)
    or (ShiftsRoom <> Other.ShiftsRoom) then
    Exit(False);
  if (HasLeft or HasRight) and ((Left <> Other.Left) or (Right <> Other.Right) or (Box.X <> Other.Box.X)
    or (Box.Width <> Other.Box.Width) or (SnapX <> Other.SnapX)) then
    Exit(False);
  Result := not (HasTop or HasBottom) or (Top = Other.Top) and (Bottom = Other.Bottom) and (Box.Y = Other.Box.Y)
    and (Box.Height = Other.Box.Height) and (SnapY = Other.SnapY);
end;

{ M goes on to the root of the plane }
procedure TTransformNode.ApplyToPlaneRoot(var M: TTransform);
begin
  if FHasPlane then
    M.PreConcat(FToPlaneRoot)
  else
    M.Translate(FTo2dTranslationRoot.X, FTo2dTranslationRoot.Y);
end;

{ and back again }
procedure TTransformNode.ApplyFromPlaneRoot(var M: TTransform);
begin
  if FHasPlane then
    M.PreConcat(FFromPlaneRoot)
  else
    M.Translate(-FTo2dTranslationRoot.X, -FTo2dTranslationRoot.Y);
end;

{ for things in space: the whole way to the screen, and back. Found only when needed }
procedure TTransformNode.UpdateScreen;
var
  Flat: TTransform;
  T: TVector2dF;
begin
  if FScreenIsKnown then
    Exit;
  FScreenIsKnown := True;
  FHasScreen := True;
  { those around it come first }
  FParent.UpdateScreen;
  FToScreen := TTransform.Translation(0, 0);
  if FParent.FHasScreen then
    FToScreen := FParent.FToScreen
  else
    FParent.ApplyToPlaneRoot(FToScreen);
  { a flat box presses all in it onto its own plane }
  if FFlattens then
    FToScreen.Flatten;
  if FMatrix.IsIdentityOr2dTranslation then
  begin
    T := FMatrix.To2dTranslation;
    FToScreen.Translate(T.X, T.Y);
  end
  else
    FToScreen.PreConcat(FLocal);
  { the way back begins on the screen, which is flat }
  Flat := FToScreen;
  Flat.Flatten;
  FIsFromScreenValid := Flat.GetInverse(FFromScreen);
end;

function TTransformNode.IsIdentity: Boolean;
begin
  Result := FMatrix.IsIdentity;
end;

{ seen from the screen, does it show its back? }
function TTransformNode.IsBackfaceInvisible: Boolean;
var
  M: TTransform;
begin
  if not FIsBackfaceHidden then
    Exit(False);
  UpdateScreen;
  if FHasScreen then
    M := FToScreen
  else
    ApplyToPlaneRoot(M);
  Result := M.IsBackFaceVisible;
end;

{ looks for the simplest way that is right, and only then takes the long one over the screen }
function SourceToDestinationProjection(Source, Destination: TTransformNode; out Projection: TTransform): Boolean;
begin
  Result := True;
  Projection := TTransform.Translation(0, 0);
  if Source = Destination then
    Exit;
  { one step outwards }
  if (Source.FParent = Destination) and Source.FMatrix.IsIdentityOr2dTranslation then
  begin
    Projection := Source.FMatrix;
    Exit;
  end;
  { one step inwards }
  if (Destination.FParent = Source) and Destination.FMatrix.IsIdentityOr2dTranslation then
  begin
    Projection := TTransform.Translation(-Destination.FMatrix.To2dTranslation);
    Exit;
  end;
  { only plain moves between them }
  if Source.FRootOf2dTranslation = Destination.FRootOf2dTranslation then
  begin
    Projection := TTransform.Translation(Source.FTo2dTranslationRoot - Destination.FTo2dTranslationRoot);
    Exit;
  end;
  { both in the same plane }
  if Source.FPlaneRoot = Destination.FPlaneRoot then
  begin
    if Source = Destination.FPlaneRoot then
      Projection := Destination.FFromPlaneRoot
    else if Destination = Source.FPlaneRoot then
      Projection := Source.FToPlaneRoot
    else
    begin
      Destination.ApplyFromPlaneRoot(Projection);
      Source.ApplyToPlaneRoot(Projection);
    end;
    Exit;
  end;
  { at last from the one to the screen, and from there to the other }
  Source.UpdateScreen;
  Destination.UpdateScreen;
  if Destination.FHasScreen then
  begin
    { it is seen from the side, so there is no way back }
    if not Destination.FIsFromScreenValid then
      Exit(False);
    Projection := Destination.FFromScreen;
  end
  else
    Destination.ApplyFromPlaneRoot(Projection);
  if Source.FParent = nil then
    Exit;
  if Source.FHasScreen then
    Projection.PreConcat(Source.FToScreen)
  else
    Source.ApplyToPlaneRoot(Projection);
  { the result lies in a plane again }
  Projection.Flatten;
end;

{ --- cutting off, and shining through --- }

constructor TClipNode.Create(AParent: TClipNode; ASpace: TTransformNode; const ALayoutRect: TRectF;
  const APaintRect: TFloatRoundedRect);
begin
  inherited Create;
  FParent := AParent;
  FSpace := ASpace;
  LayoutRect := ALayoutRect;
  PaintRect := APaintRect;
  if FParent <> nil then
    FDepth := FParent.FDepth + 1;
end;

{ itself or one around it that stands for a filter which moves pixels }
function TClipNode.NearestMovingFilterClip: TClipNode;
begin
  Result := Self;
  while (Result <> nil) and (Result.MovingFilter = nil) do
    Result := Result.FParent;
end;

constructor TEffectNode.Create(AParent: TEffectNode; ASpace: TTransformNode; AOutputClip: TClipNode; AOpacity: Single;
  ABlendMode: TSkBlendMode);
begin
  inherited Create;
  FParent := AParent;
  FSpace := ASpace;
  FOutputClip := AOutputClip;
  Opacity := AOpacity;
  BlendMode := ABlendMode;
  if FParent <> nil then
    FDepth := FParent.FDepth + 1;
end;

function TEffectNode.HasReferenceFilter: Boolean;
begin
  Result := (Filters <> nil) and Filters.HasReferenceFilter;
end;

function TEffectNode.MayHaveBackdropEffect: Boolean;
begin
  Result := (BlendMode <> kSkBlendSrcOver) or (BackdropFilters <> nil)
    or (kWillChangeBackdropFilterReason in Reasons);
end;

{ something is seen although nothing was drawn, or it changes what is behind it }
function TEffectNode.DrawsContent: Boolean;
begin
  Result := (Filters <> nil) or (kWillChangeFilterReason in Reasons) or MayHaveBackdropEffect;
end;

function TEffectNode.IsOpacityOnly: Boolean;
begin
  Result := (Filters = nil) and not MayHaveBackdropEffect;
end;

{ one from an svg can reach anywhere, so its reach was found before }
function TEffectNode.MapRect(const R: TRect): TRect;
begin
  if Filters = nil then
    Result := R
  else if Filters.HasReferenceFilter then
    Result := FilterReach
  else
    Result := Filters.MapRect(R);
end;

{ --- all three --- }

class function TPropertyState.Create(ATransform: TTransformNode; AClip: TClipNode;
  AEffect: TEffectNode): TPropertyState;
begin
  Result.Transform := ATransform;
  Result.Clip := AClip;
  Result.Effect := AEffect;
end;

class operator TPropertyState.Equal(const A, B: TPropertyState): Boolean;
begin
  Result := (A.Transform = B.Transform) and (A.Clip = B.Clip) and (A.Effect = B.Effect);
end;

class operator TPropertyState.NotEqual(const A, B: TPropertyState): Boolean;
begin
  Result := not (A = B);
end;

{ begins with a node of each kind that does nothing }
constructor TPropertyTrees.Create;
begin
  inherited Create;
  FRoot.Transform := Own(TTransformNode.Create(nil, TTransform.Translation(0, 0)));
  FRoot.Clip := Own(TClipNode.Create(nil, FRoot.Transform, TRectF.Create(InfiniteIntRect), TFloatRoundedRect.Infinite));
  FRoot.Effect := Own(TEffectNode.Create(nil, FRoot.Transform, FRoot.Clip));
end;

{ those that were made last go first }
destructor TPropertyTrees.Destroy;
var
  I: LongInt;
begin
  for I := FCount - 1 downto 0 do
    FNodes[I].Free;
  inherited;
end;

function TPropertyTrees.Own(Node: TTransformNode): TTransformNode;
begin
  if FCount = Length(FNodes) then
    SetLength(FNodes, FCount * 2 + 16);
  FNodes[FCount] := Node;
  Inc(FCount);
  Result := Node;
end;

function TPropertyTrees.Own(Node: TClipNode): TClipNode;
begin
  if FCount = Length(FNodes) then
    SetLength(FNodes, FCount * 2 + 16);
  FNodes[FCount] := Node;
  Inc(FCount);
  Result := Node;
end;

function TPropertyTrees.Own(Node: TEffectNode): TEffectNode;
begin
  if FCount = Length(FNodes) then
    SetLength(FNodes, FCount * 2 + 16);
  FNodes[FCount] := Node;
  Inc(FCount);
  Result := Node;
end;

{ the deeper one goes up until both are at the same depth, and then they go together }
function CommonAncestor(A, B: TTransformNode): TTransformNode;
begin
  while A.FDepth > B.FDepth do
    A := A.FParent;
  while B.FDepth > A.FDepth do
    B := B.FParent;
  while A <> B do
  begin
    A := A.FParent;
    B := B.FParent;
  end;
  Result := A;
end;

function CommonAncestor(A, B: TClipNode): TClipNode;
begin
  while A.FDepth > B.FDepth do
    A := A.FParent;
  while B.FDepth > A.FDepth do
    B := B.FParent;
  while A <> B do
  begin
    A := A.FParent;
    B := B.FParent;
  end;
  Result := A;
end;

function CommonAncestor(A, B: TEffectNode): TEffectNode;
begin
  while A.FDepth > B.FDepth do
    A := A.FParent;
  while B.FDepth > A.FDepth do
    B := B.FParent;
  while A <> B do
  begin
    A := A.FParent;
    B := B.FParent;
  end;
  Result := A;
end;

{ --- what may be seen --- }

class function TClipBounds.Infinite: TClipBounds;
begin
  Result.IsInfinite := True;
  Result.IsTight := True;
  Result.Rect := TRectF.Create(InfiniteIntRect);
end;

class function TClipBounds.Create(const R: TRectF): TClipBounds;
begin
  Result.IsInfinite := False;
  Result.IsTight := True;
  Result.Rect := R;
end;

{ as small as both allow }
procedure TClipBounds.Intersect(const Other: TClipBounds);
begin
  if Other.IsInfinite then
    Exit;
  if IsInfinite then
    Rect := Other.Rect
  else
    Rect.Intersect(Other.Rect);
  IsInfinite := False;
  IsTight := IsTight and Other.IsTight;
end;

procedure TClipBounds.Move(const By: TVector2dF);
begin
  if not IsInfinite then
    Rect.Offset(By);
end;

procedure TClipBounds.Map(const M: TTransform);
begin
  if M.IsIdentityOr2dTranslation then
  begin
    Move(M.To2dTranslation);
    Exit;
  end;
  { it may lean now, and then the rectangle around it is larger }
  IsTight := False;
  if not IsInfinite then
    Rect := M.MapRect(Rect);
end;

{ may something with the one transform be anywhere for one with the other, since it stays in the window? }
function MovesWithScrolling(Source, Destination: TTransformNode): Boolean;
var
  Node: TTransformNode;
begin
  if Source = Destination then
    Exit(False);
  if (Source.FParent = Destination) and Source.IsIdentityOr2dTranslation then
    Exit(kStickyPositionReason in Source.FReasons);
  if (Destination.FParent = Source) and Destination.IsIdentityOr2dTranslation then
    Exit(False);
  { also something further out may stay in the window }
  Node := Source;
  while Node <> nil do
  begin
    if kStickyPositionReason in Node.FReasons then
      Exit(True);
    Node := Node.FParent;
  end;
  Result := False;
end;

{ ForOverlap: something may still be scrolled, so what stays in the window cuts off nothing }
function ClipRectFor(Local, AncestorClip: TClipNode; AncestorTransform: TTransformNode; ForOverlap: Boolean):
  TClipBounds;
var
  Mapped: TClipBounds;
  Projection: TTransform;
begin
  if (Local = AncestorClip) or (Local = nil) then
    Exit(TClipBounds.Infinite);
  Result := ClipRectFor(Local.FParent, AncestorClip, AncestorTransform, ForOverlap);
  { a filter's clip cuts nothing off }
  if Local.MovingFilter <> nil then
    Exit;
  { nothing of it can be seen }
  if not SourceToDestinationProjection(Local.FSpace, AncestorTransform, Projection) then
    Exit(TClipBounds.Create(TRectF.Create(0, 0, 0, 0)));
  if ForOverlap and MovesWithScrolling(Local.FSpace, AncestorTransform) then
    Exit;
  Mapped := TClipBounds.Create(Local.LayoutRect);
  { a rectangle says more than it should about a path or a round corner }
  Mapped.IsTight := not Local.HasPath and not Local.PaintRect.IsRounded;
  Mapped.Map(Projection);
  Result.Intersect(Mapped);
end;

function LocalToAncestorClipRect(Local, AncestorClip: TClipNode; AncestorTransform: TTransformNode): TClipBounds;
begin
  Result := ClipRectFor(Local, AncestorClip, AncestorTransform, False);
end;

{ for the way up to the next filter that moves pixels }
procedure MapWithoutFilters(const Local, Ancestor: TPropertyState; ForOverlap: Boolean; var Bounds: TClipBounds);
var
  Projection: TTransform;
begin
  { between them there are effects, so it may be fainter than it seems }
  if Local.Effect <> Ancestor.Effect then
    Bounds.IsTight := False;
  if (Local.Transform = Ancestor.Transform) and (Local.Clip = Ancestor.Clip) then
    Exit;
  if not SourceToDestinationProjection(Local.Transform, Ancestor.Transform, Projection) then
  begin
    Bounds := TClipBounds.Create(TRectF.Create(0, 0, 0, 0));
    Exit;
  end;
  { it could be anywhere }
  if ForOverlap and MovesWithScrolling(Local.Transform, Ancestor.Transform) then
  begin
    Bounds := TClipBounds.Infinite;
    Bounds.IsTight := False;
  end
  else
    Bounds.Map(Projection);
  Bounds.Intersect(ClipRectFor(Local.Clip, Ancestor.Clip, Ancestor.Transform, ForOverlap));
end;

{ from one filter to the next, as each may bring pixels further }
procedure MapToAncestor(const Local, Ancestor: TPropertyState; ForOverlap: Boolean; var Bounds: TClipBounds);
var
  Clip, Last: TClipNode;
  From, Next: TPropertyState;
begin
  From := Local;
  Clip := Local.Clip.NearestMovingFilterClip;
  Last := Ancestor.Clip.NearestMovingFilterClip;
  while Clip <> Last do
  begin
    { Ancestor lies in a filter in which Local is not, so nothing is known }
    if Clip = nil then
    begin
      Bounds := TClipBounds.Infinite;
      Bounds.IsTight := False;
      Exit;
    end;
    Next := TPropertyState.Create(Clip.Space, Clip, From.Effect);
    MapWithoutFilters(From, Next, ForOverlap, Bounds);
    if Bounds.Rect.IsEmpty then
    begin
      Bounds := TClipBounds.Create(TRectF.Create(0, 0, 0, 0));
      Exit;
    end;
    { how far the filter brings it }
    Bounds := TClipBounds.Create(TRectF.Create(Clip.MovingFilter.MapRect(ToEnclosingRect(Bounds.Rect))));
    Bounds.IsTight := False;
    From := Next;
    From.Clip := Clip.Parent;
    Clip := From.Clip.NearestMovingFilterClip;
  end;
  MapWithoutFilters(From, Ancestor, ForOverlap, Bounds);
end;

function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF; var IsTight: Boolean):
  TRectF;
var
  Bounds: TClipBounds;
begin
  Bounds := TClipBounds.Create(R);
  MapToAncestor(Local, Ancestor, False, Bounds);
  IsTight := Bounds.IsTight;
  Result := Bounds.Rect;
end;

function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF): TRectF;
var
  IsTight: Boolean;
begin
  Result := LocalToAncestorVisualRect(Local, Ancestor, R, IsTight);
end;

{ nothing can be seen outside of the clip, or beyond what can be scrolled to }
function VisibilityLimit(const State: TPropertyState; out Limit: TRectF): Boolean;
begin
  Result := True;
  if State.Clip.FSpace = State.Transform then
    Limit := State.Clip.PaintRect.Rect
  else if State.Transform.FScroll <> nil then
    Limit := TRectF.Create(State.Transform.FScroll.ContentsRect)
  else
    Result := False;
end;

{ --- may the one lie on the other? --- }

{ as large as it can be, however things are scrolled }
function RectForOverlap(const R: TRectF; const Local, Ancestor: TPropertyState): TRectF;
var
  Bounds: TClipBounds;
  Limit: TRectF;
begin
  Bounds := TClipBounds.Create(R);
  MapToAncestor(Local, Ancestor, True, Bounds);
  Result := Bounds.Rect;
  if VisibilityLimit(Ancestor, Limit) then
    Result.Intersect(Limit);
end;

{ to the space around the scroller Scrolling, with all places where it can be }
procedure MapAboveScroll(Scrolling: TTransformNode; const Root: TPropertyState; var R: TRectF;
  var State: TPropertyState);
var
  Area: TScrollArea;
  Inner: TPropertyState;
  Width, Height: Single;
begin
  Area := Scrolling.FScroll;
  Inner := TPropertyState.Create(Scrolling, Root.Clip, Root.Effect);
  if Area.OverflowClip <> nil then
    Inner.Clip := Area.OverflowClip;
  { first to the space in which things are scrolled }
  R := RectForOverlap(R, State, Inner);
  Width := Area.ContentsRect.Width - Area.ContainerRect.Width;
  Height := Area.ContentsRect.Height - Area.ContainerRect.Height;
  if Width < 0 then
    Width := 0;
  if Height < 0 then
    Height := 0;
  { then it can be as much further as there is room to scroll }
  R := TRectF.Create(R.X - Width, R.Y - Height, R.Width + Width, R.Height + Height);
  R.Intersect(TRectF.Create(Area.ContainerRect));
  { and now it is around the scroller }
  State := TPropertyState.Create(Scrolling.FParent, Root.Clip, Root.Effect);
  if Area.OverflowClip <> nil then
    State.Clip := Area.OverflowClip.FParent;
end;

function MightOverlapForCompositing(const R1: TRectF; const State1: TPropertyState; const R2: TRectF;
  const State2: TPropertyState): Boolean;
var
  Common, Root: TPropertyState;
  Scroll1, Scroll2, CommonScroll: TTransformNode;

  { a clip that is scrolled in another way does not count. True: nothing is known }
  function IgnoreClips(Scrolling: TTransformNode; var State: TPropertyState): Boolean;
  var
    Clip: TClipNode;
  begin
    Result := False;
    Clip := State.Clip;
    while Clip <> Common.Clip do
    begin
      if Clip.FSpace.NearestScroll <> Scrolling then
      begin
        if State.Clip.NearestMovingFilterClip <> Clip.NearestMovingFilterClip then
          Exit(True);
        State.Clip := Clip.FParent;
        Exit;
      end;
      Clip := Clip.FParent;
    end;
  end;

  { out of all scrollers up to the one that both share }
  procedure MoveOut(Scrolling: TTransformNode; var R: TRectF; var State: TPropertyState);
  begin
    while Scrolling <> CommonScroll do
    begin
      MapAboveScroll(Scrolling, Root, R, State);
      Scrolling := Scrolling.FParent.NearestScroll;
    end;
  end;

var
  Local1, Local2: TPropertyState;
  A, B: TRectF;
begin
  { both move together, so only the rectangles count }
  if (State1.Transform = State2.Transform) and (State1.Clip = State2.Clip) then
    Exit(R1.Intersects(R2));
  { what both have in common }
  Common := TPropertyState.Create(CommonAncestor(State1.Transform, State2.Transform),
    CommonAncestor(State1.Clip, State2.Clip), State1.Effect);
  { up to the roots, to have a state for each scroller }
  Root := Common;
  while Root.Transform.FParent <> nil do
    Root.Transform := Root.Transform.FParent;
  while Root.Clip.FParent <> nil do
    Root.Clip := Root.Clip.FParent;
  while Root.Effect.FParent <> nil do
    Root.Effect := Root.Effect.FParent;
  Common.Effect := Root.Effect;
  Scroll1 := State1.Transform.NearestScroll;
  Scroll2 := State2.Transform.NearestScroll;
  Local1 := State1;
  Local2 := State2;
  if IgnoreClips(Scroll1, Local1) or IgnoreClips(Scroll2, Local2) then
    Exit(True);
  { they are scrolled together }
  if Scroll1 = Scroll2 then
    Exit(RectForOverlap(R1, State1, Common).Intersects(RectForOverlap(R2, State2, Common)));
  A := R1;
  B := R2;
  CommonScroll := Common.Transform.NearestScroll;
  MoveOut(Scroll1, A, Local1);
  MoveOut(Scroll2, B, Local2);
  Result := RectForOverlap(A, Local1, Common).Intersects(RectForOverlap(B, Local2, Common));
end;

{ --- on one layer --- }

type
  { is there something between two transforms that makes them move apart? }
  TBoundary = (kOtherBoundary, kSameBoundary, kSameThroughMerging);

function BoundaryBetween(A, B: TTransformNode; IsCompositedScroll: TIsCompositedScroll): TBoundary;

  { the scroller with a layer that the node is in, if there is one }
  function NearestCompositedScroll(Node: TTransformNode): TTransformNode;
  begin
    Result := Node;
    while Result.FParent <> nil do
    begin
      if IsCompositedScroll(Result) then
        Exit;
      Result := Result.FParent.NearestScroll;
    end;
    Result := nil;
  end;

var
  CompositedA, CompositedB, ScrollA, ScrollB: TTransformNode;
begin
  CompositedA := A.NearestComposited;
  CompositedB := B.NearestComposited;
  { they move by themselves, unless they may share a layer }
  if CompositedA <> CompositedB then
  begin
    if (CompositedA <> nil) and (CompositedB <> nil) and (CompositedA.CanMergeForFixedPosition(CompositedB)
      or CompositedA.CanMergeForStickyPosition(CompositedB)) then
      Exit(kSameThroughMerging);
    Exit(kOtherBoundary);
  end;
  ScrollA := A.NearestScroll;
  ScrollB := B.NearestScroll;
  { scrollers without a layer are drawn as they are now, so they do not count }
  if (ScrollA = ScrollB) or (NearestCompositedScroll(ScrollA) = NearestCompositedScroll(ScrollB)) then
    Result := kSameBoundary
  else
    Result := kOtherBoundary;
end;

function CanUpcastWith(const Home, Guest: TPropertyState; IsCompositedScroll: TIsCompositedScroll;
  out Common: TPropertyState): Boolean;

  { none of the clips up to the common one may move apart from it }
  function ClipsAreWithin(Clip: TClipNode): Boolean;
  begin
    while Clip <> Common.Clip do
    begin
      if BoundaryBetween(Common.Transform, Clip.FSpace, IsCompositedScroll) = kOtherBoundary then
        Exit(False);
      Clip := Clip.FParent;
    end;
    Result := True;
  end;

var
  Boundary: TBoundary;
begin
  { the state that both can have together }
  Common := Home;
  if Home.Transform <> Guest.Transform then
  begin
    Boundary := BoundaryBetween(Home.Transform, Guest.Transform, IsCompositedScroll);
    if (Boundary = kOtherBoundary)
      { one of them would show its back, and the other not }
      or (Home.Transform.FIsBackfaceHidden <> Guest.Transform.FIsBackfaceHidden) then
      Exit(False);
    if Boundary = kSameBoundary then
      Common.Transform := CommonAncestor(Home.Transform, Guest.Transform)
    else
      Common.Transform := Home.Transform.NearestComposited;
  end;
  { clips up to the common one are done while drawing }
  if Home.Clip <> Guest.Clip then
  begin
    Common.Clip := CommonAncestor(Home.Clip, Guest.Clip);
    if not ClipsAreWithin(Home.Clip) or not ClipsAreWithin(Guest.Clip) then
      Exit(False);
  end;
  Result := True;
end;

end.
