{ blink.paint_property_nodes - where on the page something is drawn: how it is moved and turned, what it is cut off by,
  and whether it shines through. Each of the three is a tree, and what is drawn has a place in each. After Chromium
  150's third_party/blink/renderer/platform/graphics/paint/transform_paint_property_node.h,
  clip_paint_property_node.h, effect_paint_property_node.h, property_tree_state.h, geometry_mapper.cc and
  geometry_mapper_transform_cache.cc.
  Copyright 2015-2024 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - A node does not change once it is made. A page that is drawn again gets new ones, and TPropertyTrees owns them all.
  - There are no scrollers of their own, no layers and no animations. }
unit blink.paint_property_nodes;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  gfx.geometry, gfx.transform, skia.blend_mode, skia.path, blink.compositor_filter_operations,
  blink.float_rounded_rect;

type
  TPropertyNode = class
  private
    FDepth: LongInt;
  end;

  TBackfaceVisibility = (kBackfaceInherited, kBackfaceVisible, kBackfaceHidden);

  TTransformNode = class(TPropertyNode)
  private
    FParent: TTransformNode;
    FMatrix, FLocal: TTransform;
    FFlattens: Boolean;
    FContext: Pointer;
    FIsBackfaceHidden: Boolean;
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
      ABackface: TBackfaceVisibility = kBackfaceInherited);
    function IsIdentity: Boolean; inline;
    { it is turned away, and then it is not to be seen }
    function IsBackfaceInvisible: Boolean;
    property Parent: TTransformNode read FParent;
    { about the origin }
    property Matrix: TTransform read FMatrix;
    { and about the corner }
    property MatrixWithOrigin: TTransform read FLocal;
    { those with the same one are in the same space; nil for flat ones }
    property RenderingContext: Pointer read FContext;
  end;

  TEffectNode = class;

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
    { OutputClip is nil if what is drawn is cut off in several ways }
    constructor Create(AParent: TEffectNode; ASpace: TTransformNode; AOutputClip: TClipNode; AOpacity: Single = 1;
      ABlendMode: TSkBlendMode = kSkBlendSrcOver);
    function HasReferenceFilter: Boolean;
    { where something in R can be seen after the filters }
    function MapRect(const R: TRect): TRect;
    property Parent: TEffectNode read FParent;
    property Space: TTransformNode read FSpace;
    property OutputClip: TClipNode read FOutputClip;
  end;

  TPropertyState = record
    Transform: TTransformNode;
    Clip: TClipNode;
    Effect: TEffectNode;
    class function Create(ATransform: TTransformNode; AClip: TClipNode; AEffect: TEffectNode): TPropertyState; static;
    class operator Equal(const A, B: TPropertyState): Boolean; inline;
    class operator NotEqual(const A, B: TPropertyState): Boolean; inline;
  end;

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
function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF): TRectF;

implementation

{ --- moving and turning --- }

constructor TTransformNode.Create(AParent: TTransformNode; const AMatrix: TTransform; OriginX, OriginY, OriginZ: Single;
  AFlattens: Boolean; AContext: Pointer; ABackface: TBackfaceVisibility);
var
  T: TVector2dF;
begin
  inherited Create;
  FParent := AParent;
  FMatrix := AMatrix;
  FFlattens := AFlattens;
  FContext := AContext;
  FLocal := FMatrix;
  if (OriginX <> 0) or (OriginY <> 0) or (OriginZ <> 0) then
    FLocal.ApplyTransformOrigin(OriginX, OriginY, OriginZ);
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
  if FMatrix.IsIdentityOr2dTranslation then
  begin
    FRootOf2dTranslation := FParent.FRootOf2dTranslation;
    T := FMatrix.To2dTranslation;
    FTo2dTranslationRoot := FParent.FTo2dTranslationRoot + T;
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
    if FLocal.IsFlat and FLocal.IsInvertible then
    begin
      FHasPlane := True;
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
  FScreenIsKnown := FPlaneRoot.FParent = nil;
end;

procedure TTransformNode.ApplyToPlaneRoot(var M: TTransform);
begin
  if FHasPlane then
    M.PreConcat(FToPlaneRoot)
  else
    M.Translate(FTo2dTranslationRoot.X, FTo2dTranslationRoot.Y);
end;

procedure TTransformNode.ApplyFromPlaneRoot(var M: TTransform);
begin
  if FHasPlane then
    M.PreConcat(FFromPlaneRoot)
  else
    M.Translate(-FTo2dTranslationRoot.X, -FTo2dTranslationRoot.Y);
end;

procedure TTransformNode.UpdateScreen;
var
  Flat: TTransform;
  T: TVector2dF;
begin
  if FScreenIsKnown then
    Exit;
  FScreenIsKnown := True;
  FHasScreen := True;
  FParent.UpdateScreen;
  FToScreen := TTransform.Translation(0, 0);
  if FParent.FHasScreen then
    FToScreen := FParent.FToScreen
  else
    FParent.ApplyToPlaneRoot(FToScreen);
  if FFlattens then
    FToScreen.Flatten;
  if FMatrix.IsIdentityOr2dTranslation then
  begin
    T := FMatrix.To2dTranslation;
    FToScreen.Translate(T.X, T.Y);
  end
  else
    FToScreen.PreConcat(FLocal);
  Flat := FToScreen;
  Flat.Flatten;
  FIsFromScreenValid := Flat.GetInverse(FFromScreen);
end;

function TTransformNode.IsIdentity: Boolean;
begin
  Result := FMatrix.IsIdentity;
end;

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

function SourceToDestinationProjection(Source, Destination: TTransformNode; out Projection: TTransform): Boolean;
begin
  Result := True;
  Projection := TTransform.Translation(0, 0);
  if Source = Destination then
    Exit;
  if (Source.FParent = Destination) and Source.FMatrix.IsIdentityOr2dTranslation then
  begin
    Projection := Source.FMatrix;
    Exit;
  end;
  if (Destination.FParent = Source) and Destination.FMatrix.IsIdentityOr2dTranslation then
  begin
    Projection := TTransform.Translation(-Destination.FMatrix.To2dTranslation);
    Exit;
  end;
  if Source.FRootOf2dTranslation = Destination.FRootOf2dTranslation then
  begin
    Projection := TTransform.Translation(Source.FTo2dTranslationRoot - Destination.FTo2dTranslationRoot);
    Exit;
  end;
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
  Source.UpdateScreen;
  Destination.UpdateScreen;
  if Destination.FHasScreen then
  begin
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

constructor TPropertyTrees.Create;
begin
  inherited Create;
  FRoot.Transform := Own(TTransformNode.Create(nil, TTransform.Translation(0, 0)));
  FRoot.Clip := Own(TClipNode.Create(nil, FRoot.Transform, TRectF.Create(InfiniteIntRect), TFloatRoundedRect.Infinite));
  FRoot.Effect := Own(TEffectNode.Create(nil, FRoot.Transform, FRoot.Clip));
end;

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
  Result.Rect := TRectF.Create(InfiniteIntRect);
end;

class function TClipBounds.Create(const R: TRectF): TClipBounds;
begin
  Result.IsInfinite := False;
  Result.Rect := R;
end;

procedure TClipBounds.Intersect(const Other: TClipBounds);
begin
  if Other.IsInfinite then
    Exit;
  if IsInfinite then
    Self := Other
  else
    Rect.Intersect(Other.Rect);
end;

procedure TClipBounds.Move(const By: TVector2dF);
begin
  if not IsInfinite then
    Rect.Offset(By);
end;

procedure TClipBounds.Map(const M: TTransform);
begin
  if M.IsIdentityOr2dTranslation then
    Move(M.To2dTranslation)
  else if not IsInfinite then
    Rect := M.MapRect(Rect);
end;

function LocalToAncestorClipRect(Local, AncestorClip: TClipNode; AncestorTransform: TTransformNode): TClipBounds;
var
  Mapped: TClipBounds;
  Projection: TTransform;
begin
  if (Local = AncestorClip) or (Local = nil) then
    Exit(TClipBounds.Infinite);
  Result := LocalToAncestorClipRect(Local.FParent, AncestorClip, AncestorTransform);
  if Local.MovingFilter <> nil then
    Exit;
  if not SourceToDestinationProjection(Local.FSpace, AncestorTransform, Projection) then
    Exit(TClipBounds.Create(TRectF.Create(0, 0, 0, 0)));
  Mapped := TClipBounds.Create(Local.LayoutRect);
  Mapped.Map(Projection);
  Result.Intersect(Mapped);
end;

function VisualRectWithoutFilters(const Local, Ancestor: TPropertyState; const R: TRectF): TRectF;
var
  Bounds: TClipBounds;
  Projection: TTransform;
begin
  if (Local.Transform = Ancestor.Transform) and (Local.Clip = Ancestor.Clip) then
    Exit(R);
  if not SourceToDestinationProjection(Local.Transform, Ancestor.Transform, Projection) then
    Exit(TRectF.Create(0, 0, 0, 0));
  Bounds := TClipBounds.Create(R);
  Bounds.Map(Projection);
  Bounds.Intersect(LocalToAncestorClipRect(Local.Clip, Ancestor.Clip, Ancestor.Transform));
  Result := Bounds.Rect;
end;

function LocalToAncestorVisualRect(const Local, Ancestor: TPropertyState; const R: TRectF): TRectF;
var
  Clip, Last: TClipNode;
  From, Next: TPropertyState;
begin
  Result := R;
  From := Local;
  Clip := Local.Clip.NearestMovingFilterClip;
  Last := Ancestor.Clip.NearestMovingFilterClip;
  while Clip <> Last do
  begin
    if Clip = nil then
      Exit(TClipBounds.Infinite.Rect);
    Next := TPropertyState.Create(Clip.Space, Clip, From.Effect);
    Result := VisualRectWithoutFilters(From, Next, Result);
    if Result.IsEmpty then
      Exit(TRectF.Create(0, 0, 0, 0));
    Result := TRectF.Create(Clip.MovingFilter.MapRect(ToEnclosingRect(Result)));
    From := Next;
    From.Clip := Clip.Parent;
    Clip := From.Clip.NearestMovingFilterClip;
  end;
  Result := VisualRectWithoutFilters(From, Ancestor, Result);
end;

end.
